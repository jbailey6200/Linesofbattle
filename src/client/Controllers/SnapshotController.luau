--!strict
--[[
	SnapshotController (bible 4.3, 6.2): receives the battle from the server.
	Keeps the roster from BattleStart, the last 3 snapshots, and every regiment's alive mask (set from
	FullState and keyframes, updated by Death events in between). Snapshots and events for any other
	battle id are ignored. On start it asks for the full state, so a client that joins mid-battle
	catches up.

	It owns the client's one RenderStepped loop (4.3): each frame it samples the regiments 200 ms
	behind the newest snapshot (Net/Interpolation) and calls CameraController, SoldierRenderer and
	VfxController in that order. Volleys and cannon shots from BattleEvent go to VfxController. For
	checks, the latest tick, counts and the battle id are mirrored as attributes on the LocalPlayer.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

ReplicatedStorage:WaitForChild("Shared", 10)
local EventCodec = require(ReplicatedStorage.Shared.Net.EventCodec)
local Battery = require(ReplicatedStorage.Shared.Sim.Battery)
local Formations = require(ReplicatedStorage.Shared.Sim.Formations)
local GunClips = require(script.Parent.Parent.Render.Anim.GunClips)
local GunState = require(script.Parent.Parent.Render.GunState)
local Interpolation = require(ReplicatedStorage.Shared.Net.Interpolation)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local OfficerHorse = require(script.Parent.Parent.Render.OfficerHorse)
local OfficerPose = require(script.Parent.Parent.Render.OfficerPose)
local SnapshotCodec = require(ReplicatedStorage.Shared.Net.SnapshotCodec)
local SnapshotOrder = require(ReplicatedStorage.Shared.Net.SnapshotOrder)

local SnapshotController = {}

local KEEP = 14 -- (the newest few, and what a slow beat still has to show)
local SLOW, BACK = 0.4, 0.2 -- a slow beat's speed; how much faster it is caught up after it

local info: { [string]: any }? = nil
local history: { SnapshotCodec.Snapshot } = {}
local clockOffset: number? = nil -- local clock minus battle time (Interpolation.clockOffset)
local masks: { [number]: { boolean } } = {}
local diedAt: { [number]: { [number]: number } } = {} -- regiment -> slot -> the tick of his Death record
local stats = { snapshots = 0, rejected = 0, deaths = 0, events = 0 }
local controllers: { [string]: any } = {}
local lag, slowTill = 0, 0 -- seconds the drawing is behind for a slow beat (slow)
local lastPoses: { [number]: Interpolation.Pose } = {}

function SnapshotController.info(): { [string]: any }?
	return info
end

function SnapshotController.latest(): SnapshotCodec.Snapshot?
	return history[#history]
end

function SnapshotController.history(): { SnapshotCodec.Snapshot }
	return history
end

-- The regiments as drawn this frame (200 ms behind), in the snapshot frame (relative to the origin).
function SnapshotController.poses(): { [number]: Interpolation.Pose }
	return lastPoses
end

function SnapshotController.alive(regimentId: number): { boolean }?
	return masks[regimentId]
end

-- Draws the battle slower for so many seconds, then a little faster until it has caught up (a great moment of a
-- campaign battle). For this player only: the battle itself goes on.
function SnapshotController.slow(seconds: number)
	slowTill = os.clock() + seconds
end

-- A regiment's officer, if a player is one, gives the order it is seen to carry out (OfficerPose). My own does it
-- as I order it (ordered): a new formation is only seen seconds later, and one standing is never seen to halt.
local function gesture(id: number, order: OfficerPose.Order)
	for _, player in Players:GetPlayers() do
		local mine = player == Players.LocalPlayer and order ~= "fire"
		if player.Character and player:GetAttribute("RegimentId") == id and not mine then
			OfficerPose.point(player.Character, order)
		end
	end
end

-- What each regiment was last seen doing, for the above.
local doing: { [number]: { marching: boolean, formation: number, volleyAt: number } } = {}
local function gestures(snap: SnapshotCodec.Snapshot)
	for _, r in snap.regiments do
		local marching = r.speed > 0
		local was = doing[r.id]
		if was == nil then
			doing[r.id] = { marching = marching, formation = r.formation, volleyAt = -math.huge }
			continue
		end
		local free = not bit32.btest(r.flags, SnapshotCodec.FLAGS.charging) and r.strength > 0
		if free and r.formation ~= was.formation then
			gesture(r.id, "form")
		elseif free and marching ~= was.marching then
			gesture(r.id, if marching then "march" else "halt")
		end
		was.marching, was.formation = marching, r.formation
	end
end

local FIRE_AGAIN = 8 -- seconds between two of an officer's signs to fire

local signs = 0
local function ordered(order: { [string]: any })
	local me = Players.LocalPlayer
	local id = me:GetAttribute("RegimentId")
	local pose = if type(id) == "number" then lastPoses[id] else nil
	if me.Character == nil or pose == nil then
		return
	end
	local sign = OfficerPose.signFor(order.kind, bit32.btest(pose.flags, SnapshotCodec.FLAGS.following))
	if sign then
		OfficerPose.point(me.Character, sign)
		signs += 1
		me:SetAttribute("LastSign", `{signs} {sign}`) -- (for checks in Studio, beside LastOrder)
		local was = doing[id :: number]
		if sign == "fire" and was then
			was.volleyAt = os.clock() -- (the volley itself isn't signed again)
		end
	end
end

local function mirror(snap: SnapshotCodec.Snapshot?)
	local player = Players.LocalPlayer
	player:SetAttribute("BattleId", if info then info.battleId else -1)
	player:SetAttribute("SnapshotsReceived", stats.snapshots)
	player:SetAttribute("SnapshotsRejected", stats.rejected)
	player:SetAttribute("DeathsReceived", stats.deaths)
	local rs = controllers.SoldierRenderer and controllers.SoldierRenderer.ragdollStats()
	if rs then
		player:SetAttribute("RagdollsActive", rs.active)
		player:SetAttribute("RagdollsStarted", rs.started)
	end
	if snap then
		local alive = 0
		for _, m in masks do
			for _, a in m do
				if a then
					alive += 1
				end
			end
		end
		player:SetAttribute("AliveSlots", alive)
		local parts = {}
		for _, r in snap.regiments do
			table.insert(parts, string.format("%d:%.2f,%.2f,%d", r.id, r.x, r.z, r.strength))
		end
		player:SetAttribute("SnapSummary", table.concat(parts, " "))
		-- After the summary: NetCheck reads the summary when SnapTick changes.
		player:SetAttribute("SnapTick", snap.tick)
	end
end

local function applyMasks(snap: SnapshotCodec.Snapshot)
	if snap.masks then
		for i, r in snap.regiments do
			local died = diedAt[r.id] or {}
			diedAt[r.id] = died
			masks[r.id] = SnapshotOrder.mask(snap.masks[i], snap.tick, died)
		end
	end
end

local function onSnapshot(b: buffer, full: boolean)
	if info == nil then
		return
	end
	local snap = SnapshotCodec.decode(b, #info.regiments, full)
	if snap == nil or snap.battleId ~= info.battleId then
		stats.rejected += 1
		return
	end
	local last = history[#history]
	if last and not SnapshotOrder.newer(snap.tick, last.tick) then
		-- Overtaken on the way: a late one would move everyone back. A FullState (reliable, in step with the
		-- deaths) still says who is alive.
		if full then
			applyMasks(snap)
		end
		return
	end
	stats.snapshots += 1
	applyMasks(snap)
	controllers.LabelController.snapshot(snap)
	table.insert(history, snap)
	clockOffset = Interpolation.clockOffset(clockOffset, os.clock(), snap.serverTime)
	while #history > KEEP do
		table.remove(history, 1)
	end
	mirror(snap)
	gestures(snap)
	for _, r in snap.regiments do
		GunState.update(
			r.id,
			SnapshotCodec.FORMATIONS[r.formation] or "Line",
			bit32.btest(r.flags, SnapshotCodec.FLAGS.changingFormation),
			os.clock()
		)
	end
end

-- A gun fired: its crew's clip starts now, and the match comes down first, so what is seen and heard of
-- the shot comes GunClips.SHOT later (`show`).
local function gunFired(id: number, gx: number, gz: number, show: (muzzle: Vector3?) -> ())
	local p = lastPoses[id]
	local k = if p then Battery.gunAt(p.x, p.z, p.facing, p.files or 2, gx, gz) else 1
	GunState.fired(id, k, os.clock())
	task.delay(GunClips.SHOT, function()
		show(controllers.SoldierRenderer.muzzle(id, k))
	end)
end

local bursts: { { x: number, z: number, at: number } } = {} -- where and when bombs in the air come down
local function onEvents(b: buffer)
	local batch = EventCodec.decode(b)
	local meta = info
	if batch == nil or meta == nil or batch.battleId ~= meta.battleId then
		return
	end
	stats.events += 1
	-- Ball deaths come before their RoundShot record in a batch; collect them per target regiment.
	local ballDeaths: { [number]: { number } } = {}
	local canisterDeaths: { [number]: { number } } = {}
	local shellDeaths: { [number]: { number } } = {}
	local volleyDeaths: { [number]: { number } } = {} -- item 9: each falls as his ball reaches him
	for _, rec in batch.records do
		if rec.kind == "Death" then
			local m = masks[rec.regiment]
			if m then
				m[rec.slot] = false
			end
			local died = diedAt[rec.regiment] or {}
			died[rec.slot] = batch.tick
			diedAt[rec.regiment] = died
			stats.deaths += 1
			-- Dec 24: a man of another regiment killed by mine gets a kill marker (SoldierRenderer).
			-- (With several regiments, any of mine: a campaign battle.)
			local by = rec.by
			local mine = Players.LocalPlayer:GetAttribute("RegimentId")
			if
				by ~= nil
				and (by == mine or table.find(controllers.BrigadeController.ids(), by))
				and rec.regiment ~= mine
			then
				controllers.SoldierRenderer.markKill(rec.regiment, rec.slot, rec.cause)
			end
			if rec.cause == "ball" then
				local list = ballDeaths[rec.regiment] or {}
				table.insert(list, rec.slot)
				ballDeaths[rec.regiment] = list
			elseif rec.cause == "shell" then
				local list = shellDeaths[rec.regiment] or {}
				table.insert(list, rec.slot)
				shellDeaths[rec.regiment] = list
			elseif rec.cause == "canister" then
				local list = canisterDeaths[rec.regiment] or {}
				table.insert(list, rec.slot)
				canisterDeaths[rec.regiment] = list
			elseif rec.cause == "volley" then
				local list = volleyDeaths[rec.regiment] or {}
				table.insert(list, rec.slot)
				volleyDeaths[rec.regiment] = list
			end
		elseif rec.kind == "Volley" then
			controllers.LabelController.fire(rec.from, rec.to, rec.band, rec.cover, false)
			controllers.SoldierRenderer.volleyed(rec.from)
			local was = doing[rec.from]
			if was and os.clock() - was.volleyAt > FIRE_AGAIN then
				was.volleyAt = os.clock()
				gesture(rec.from, "fire") -- (not at each few shots of a skirmish line)
			end
			local p = lastPoses[rec.from]
			local victims = volleyDeaths[rec.to] or {}
			volleyDeaths[rec.to] = nil
			local tp = lastPoses[rec.to]
			if p and tp then
				-- Each killed man stays up until his ball comes (the rolling volley takes about a
				-- second, the ball a fraction more); a trail times it exactly when one is drawn.
				local d = math.sqrt((tp.x - p.x) ^ 2 + (tp.z - p.z) ^ 2)
				controllers.SoldierRenderer.holdShots(rec.to, victims, 1.0 + d / 380)
			end
			controllers.VfxController.armVolley(rec.from, rec.to, victims, rec.spread or 0.1, rec.seed or 0)
			if p and SnapshotCodec.FORMATIONS[p.formation] == "Loose" and rec.shooters then
				-- Aimed shots from a skirmish screen: a few men, a small puff somewhere along it
				-- (the seed places it, so every client agrees).
				local files = math.ceil(p.strength / 2)
				local along = ((rec.seed or 0) % 1000 / 999 - 0.5) * (files - 1) * Formations.LOOSE_FILE
				local rx, rz = math.cos(p.facing), -math.sin(p.facing)
				controllers.VfxController.volley(
					p.x + meta.originX + rx * along,
					p.z + meta.originZ + rz * along,
					p.facing,
					rec.shooters * Formations.LOOSE_FILE,
					rec.shooters
				)
			elseif p then
				local files = math.ceil(p.strength / 2)
				controllers.VfxController.volley(
					p.x + meta.originX,
					p.z + meta.originZ,
					p.facing,
					files * Formations.FILE_SPACING * (p.spacing or 1) * Formations.DRAW_SPREAD, -- as drawn
					rec.shooters or p.strength,
					controllers.SoldierRenderer.mounted(rec.from)
				)
			end
		elseif rec.kind == "RoundShot" then
			controllers.LabelController.fire(rec.from, rec.to, nil, nil, rec.raking)
			local gx, gz = rec.gx + meta.originX, rec.gz + meta.originZ
			local sx, sz, heading = rec.sx + meta.originX, rec.sz + meta.originZ, rec.heading
			gunFired(rec.from, rec.gx, rec.gz, function(muzzle: Vector3?)
				controllers.VfxController.cannon(gx, gz, sx, sz, muzzle)
				controllers.VfxController.ball(gx, gz, sx, sz, heading, muzzle)
			end)
			local victims = ballDeaths[rec.to]
			if victims then
				ballDeaths[rec.to] = nil
				controllers.SoldierRenderer.ballKills(
					rec.to,
					victims,
					gx,
					gz,
					rec.heading,
					controllers.VfxController.BALL_SPEED,
					GunClips.SHOT
				)
			end
		elseif rec.kind == "Shell" then
			-- A mortar's bomb (Jeremy Dec 24): up in a high arc, and it bursts when the server says.
			local gx, gz = rec.gx + meta.originX, rec.gz + meta.originZ
			local bx, bz = rec.bx + meta.originX, rec.bz + meta.originZ
			table.insert(bursts, { x = bx, z = bz, at = os.clock() + rec.flight })
			gunFired(rec.from, rec.gx, rec.gz, function(muzzle: Vector3?)
				controllers.VfxController.cannon(gx, gz, bx, bz, muzzle, true, "mortar")
				controllers.VfxController.bomb(gx, gz, bx, bz, math.max(rec.flight - GunClips.SHOT, 0.1), muzzle)
			end)
		elseif rec.kind == "Canister" then
			local t = lastPoses[rec.to]
			if t then
				-- A flash and a cone of smoke toward the target; canister kills fall, no ragdoll.
				local gx, gz = rec.gx + meta.originX, rec.gz + meta.originZ
				local tx, tz = t.x + meta.originX, t.z + meta.originZ
				gunFired(rec.from, rec.gx, rec.gz, function(muzzle: Vector3?)
					controllers.VfxController.cannon(gx, gz, tx, tz, muzzle, false, "canister")
				end)
				local flight = math.sqrt((tx - gx) ^ 2 + (tz - gz) ^ 2) / controllers.VfxController.BALL_SPEED
				controllers.SoldierRenderer.holdShots(
					rec.to,
					canisterDeaths[rec.to] or {},
					GunClips.SHOT + flight,
					Vector3.new(gx, 0, gz)
				)
				canisterDeaths[rec.to] = nil
			end
		elseif rec.kind == "Charge" then
			controllers.LabelController.charge(rec)
			if rec.what == "start" then
				controllers.InputController.chargeStarted(rec.regiment)
			end
			local c, foe = lastPoses[rec.regiment], lastPoses[rec.target]
			if c then
				local mounted = false
				for _, r in meta.regiments do
					if r.id == rec.regiment then
						mounted = r.role == "Cavalry"
					end
				end
				local to = foe or c
				controllers.VfxController.charge(
					rec.what,
					mounted,
					c.x + meta.originX,
					c.z + meta.originZ,
					to.x + meta.originX,
					to.z + meta.originZ,
					math.ceil(c.strength / 2) * Formations.FILE_SPACING * (c.spacing or 1) * Formations.DRAW_SPREAD
				)
			end
			if rec.what == "start" then
				for _, player in Players:GetPlayers() do
					if player.Character and player:GetAttribute("RegimentId") == rec.regiment then
						OfficerPose.point(player.Character)
					end
				end
			end
		elseif rec.kind == "MoraleState" then
			controllers.LabelController.morale(rec.regiment, rec.state)
		end
	end
	-- Killed by a bomb: thrown away from the one that is just bursting.
	local now = os.clock()
	for id, slots in shellDeaths do
		local best, off = nil, 1.5
		for _, came in bursts do
			if math.abs(came.at - now) < off then
				best, off = came, math.abs(came.at - now)
			end
		end
		if best then
			controllers.SoldierRenderer.blast(id, slots, best.x, best.z)
		end
	end
	for i = #bursts, 1, -1 do
		if now - bursts[i].at > 2 then
			table.remove(bursts, i)
		end
	end
end

function SnapshotController.init(c: { [string]: any })
	controllers = c
end

function SnapshotController.start()
	controllers.InputController.onOrder(ordered)
	Remotes.event("BattleStart").OnClientEvent:Connect(function(payload: { [string]: any })
		if type(payload) ~= "table" or type(payload.regiments) ~= "table" then
			return
		end
		info = payload
		table.clear(history)
		table.clear(doing)
		GunState.reset()
		clockOffset, lag = nil, 0
		table.clear(masks)
		table.clear(diedAt)
		mirror(nil)
		local p = payload :: any
		-- Center the camera between the regiments, and snap to my regiment (RegimentId, set by the server).
		local sx, sz, n = 0, 0, 0
		for _, r in p.regiments do
			if r.x and r.z then
				sx += r.x
				sz += r.z
				n += 1
			end
		end
		controllers.CameraController.setBattle(if n > 0 then sx / n else 0, if n > 0 then sz / n else 0)
		controllers.CameraController.setSnapTarget(function(): Vector2?
			local own = Players.LocalPlayer:GetAttribute("RegimentId")
			local pose = lastPoses[if type(own) == "number" then own else 1]
			return if pose then Vector2.new(pose.x + p.originX, pose.z + p.originZ) else nil
		end)
		task.spawn(controllers.SoldierRenderer.battleStarted, p.regiments)
		controllers.LabelController.battleStarted(p.regiments, p.owners)
	end)
	Remotes.event("FullState").OnClientEvent:Connect(function(b: buffer)
		onSnapshot(b, true)
	end)
	Remotes.unreliable("Snapshot").OnClientEvent:Connect(function(b: buffer)
		onSnapshot(b, false)
	end)
	Remotes.event("BattleEvent").OnClientEvent:Connect(onEvents)
	Remotes.event("RequestFullState"):FireServer()

	RunService.PreSimulation:Connect(function(dt: number) -- over the frame's animations
		local officers: { Model } = {}
		for _, player in Players:GetPlayers() do
			if player.Character then
				table.insert(officers, player.Character)
			end
		end
		OfficerPose.step(officers)
		OfficerHorse.step(
			officers,
			dt,
			if controllers.SpyglassController.isUp() then Players.LocalPlayer.Character else nil
		)
	end)
	RunService.RenderStepped:Connect(function(dt: number)
		controllers.SpyglassController.update()
		controllers.CameraController.update(dt)
		local offset = clockOffset
		if info ~= nil and #history > 0 and offset ~= nil then
			if os.clock() < slowTill then
				lag = math.min(lag + dt * (1 - SLOW), 1)
			else
				lag = math.max(0, lag - dt * BACK)
			end
			local renderTime = os.clock() - offset - Interpolation.DELAY - lag
			local poses = Interpolation.sample(history, renderTime)
			if poses then
				lastPoses = poses
				controllers.SoldierRenderer.update(dt, poses, masks, info)
				controllers.LabelController.update(poses, info)
			end
		end
		controllers.InputController.update(dt)
		controllers.VfxController.update(dt)
	end)
end

return SnapshotController
