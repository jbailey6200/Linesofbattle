--!strict
--[[
	SoldierRenderer (bible 8.2, 9B.4): draws every regiment from the interpolated poses.
	- One RegimentView per regiment, rigs from SoldierFactory's pool (warmed at BattleStart).
	- LOD tiers by distance from the camera: near (< 120 studs) every frame and posed, up to the near
	  budget (PC 300, phone 120); mid (120 to 350) at 10 Hz; far (> 350) at 5 Hz. Regiments off screen
	  are not updated. Far soldiers are simple blocks: one coat-colour block and a faction cap each,
	  the rigs parked out of sight (RegimentView, 8.2).
	- A campaign's characters stand with their regiments (Render/NamedMan).
	- One workspace:BulkMoveTo per frame for every moved root.
	SnapshotController calls update(dt) from the one RenderStepped loop (4.3).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

ReplicatedStorage:WaitForChild("Shared", 10)
local Catalog = require(ReplicatedStorage.Shared.Config.Catalog)
local Current = require(ReplicatedStorage.Shared.Maps.Current)
local SnapshotCodec = require(ReplicatedStorage.Shared.Net.SnapshotCodec)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Poses = require(script.Parent.Parent.Render.Poses)
local Horses = require(script.Parent.Parent.Render.Horses)
local Ragdoll = require(script.Parent.Parent.Render.Ragdoll)
local Battery = require(ReplicatedStorage.Shared.Sim.Battery)
local Brawl = require(ReplicatedStorage.Shared.Sim.Brawl)
local Formations = require(ReplicatedStorage.Shared.Sim.Formations)
local Stakes = require(ReplicatedStorage.Shared.Sim.Stakes)
local ArmsKit = require(script.Parent.Parent.Render.ArmsKit)
local BatteryView = require(script.Parent.Parent.Render.BatteryView)
local Bouts = require(script.Parent.Parent.Render.Anim.Bouts)
local BrawlClips = require(script.Parent.Parent.Render.Anim.BrawlClips)
local RideScenes = require(script.Parent.Parent.Render.Anim.RideScenes)
local HorseHit = require(script.Parent.Parent.Render.Anim.HorseHit)
local RiderFall = require(script.Parent.Parent.Render.Anim.RiderFall)
local SceneShow = require(script.Parent.Parent.Render.Anim.SceneShow)
local StakeRows = require(script.Parent.Parent.Render.StakeRows)
local AnimConfig = require(script.Parent.Parent.Render.Anim.AnimConfig)
local RegimentView = require(script.Parent.Parent.Render.RegimentView)
local NamedMan = require(script.Parent.Parent.Render.NamedMan)
local KillMarkers = require(script.Parent.Parent.Render.KillMarkers)
local StepLog = require(script.Parent.Parent.Render.StepLog)
local SoldierFactory = require(script.Parent.SoldierFactory)
local BattleSound = require(script.Parent.Parent.Sound.BattleSound)

local SoldierRenderer = {}
local controllers: { [string]: any } = {}

local NEAR, MID = 120, 1400 -- one regiment a side in this scene: no far blocks within sight
local NEAR_EAGLE = 400 -- from the eagle view (~280 high) the men still walk, within the pose budget
local MID_INTERVAL, FAR_INTERVAL = 0.1, 0.2
local OFF_SCREEN_INTERVAL = 0.7 -- seconds between moves of a regiment nobody is looking at
-- Hand to hand this near, men run about at 18 to 32 studs/s: 10 moves a second show as hops, so a PC moves them
-- every frame (Dec 25).
local BRAWL_SMOOTH = 260
-- Faction colours for the far band (until sides pick theirs, 9B.2).
local FACTION = { Color3.fromRGB(230, 60, 50), Color3.fromRGB(60, 110, 230) }
local NEAR_BUDGET_PC, NEAR_BUDGET_PHONE = 300, 120
local RELOAD_SECONDS = 20 -- the loading drill as it was made, a musket's; other guns play it slower or faster
--[[
	Every death ragdolls (Jeremy Dec 21; cosmetic, the server sim is unchanged): a cannonball throws
	him, a musket ball or bayonet pushes him and he crumples, and he drops his musket. At most 30 move
	at once on PC (12 on phones), the oldest frozen early; men further than RAGDOLL_RANGE use the
	plain fall. Each settles and freezes after about 3 s (no physics after that), lies about 20 s,
	fades over 3 s and leaves; at most 80 bodies lie at once on PC (30 on phones), the oldest fading
	first. No blood or gore.
]]
local RAGDOLL_CAP_PC, RAGDOLL_CAP_PHONE = 30, 12
local RAGDOLL_SECONDS = 3
local RAGDOLL_RANGE = 160
local BODY_LIE, BODY_FADE = 45, 3 -- seconds a body lies (frozen and anchored after 3 s), then fades
local BODY_CAP_PC, BODY_CAP_PHONE = 80, 30
local MUSKET_PUSH = 0.15 -- a musket ball's push, against a cannonball's 1
type Body = { view: any, slot: number, rig: any, at: number, fadeFrom: number?, saved: { [BasePart]: number }? }
local bodies: { Body } = {}

type Pending = { view: RegimentView.View, slot: number, at: number, dirX: number, dirZ: number, near: number? }
type Active = { rig: any, endsAt: number }
local pendingBalls: { Pending } = {}
-- Item 9: men killed by a volley stand until their ball reaches them (ShotTrails / VfxController).
local pendingShots: { [string]: { view: RegimentView.View, slot: number, at: number } } = {}
local activeRagdolls: { Active } = {}
local ragdollStats = { started = 0, frozen = 0, skipped = 0 }

local views: { RegimentView.View } = {}
local brawlSince: { [number]: number } = {} -- client clock each regiment's current brawl began
local rides = RideScenes.new() -- ... and cavalry's
local everyone: { any } = {} -- every living fighter of every brawl drawn
local bouts = Bouts.new() -- the paired scenes of every brawl (Dec 25)
local byId: { [number]: RegimentView.View } = {}
local named: { [number]: NamedMan.Named } = {} -- the campaign's characters, by their regiment
local namedFor: any = nil -- the campaign battle they were made for (Workspace CampaignBattle)
local clock = 0
local partsList: { BasePart } = {}
local cframeList: { CFrame } = {}
local stats = { moved = 0, regiments = 0 }
local sought: { [number]: { at: number, seen: boolean } } = {} -- menInSight
local steps: StepLog.Log? = nil -- Studio checks (DevSteps)

local function nearBudget(): number
	return if UserInputService.PreferredInput == Enum.PreferredInput.Touch then NEAR_BUDGET_PHONE else NEAR_BUDGET_PC
end

local function isPhone(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

local function freezeOldest()
	local a = table.remove(activeRagdolls, 1)
	if a then
		Ragdoll.freeze(a.rig)
		ragdollStats.frozen += 1
	end
end

--[[
	A cannonball from (gx, gz) moving along heading will kill these slots of a regiment: each man
	ragdolls when the ball reaches him (ballSpeed studs/s), if he is within the near/mid LOD.
]]
function SoldierRenderer.ballKills(
	regimentId: number,
	slots: { number },
	gx: number,
	gz: number,
	heading: number,
	ballSpeed: number,
	after: number? -- seconds until the gun goes off
)
	local v = byId[regimentId]
	if v == nil then
		return
	end
	local dirX, dirZ = math.sin(heading), math.cos(heading)
	for _, slot in slots do
		local pos = RegimentView.slotPosition(v, slot)
		local dist = (Vector3.new(pos.X, 0, pos.Z) - Vector3.new(gx, 0, gz)).Magnitude
		v.pending[slot] = true
		table.insert(
			pendingBalls,
			{ view = v, slot = slot, at = clock + (after or 0) + dist / ballSpeed, dirX = dirX, dirZ = dirZ }
		)
	end
end

function SoldierRenderer.ragdollStats(): { active: number, started: number, frozen: number, skipped: number }
	return {
		active = #activeRagdolls,
		started = ragdollStats.started,
		frozen = ragdollStats.frozen,
		skipped = ragdollStats.skipped,
	}
end

local function bodyOf(view: any, slot: number): (number?, Body?)
	for k, b in bodies do
		if b.view == view and b.slot == slot then
			return k, b
		end
	end
	return nil, nil
end

local function showAll(b: Body)
	if b.saved then
		for part, t in b.saved :: { [BasePart]: number } do
			part.Transparency = t
		end
		b.saved = nil
	end
end

-- Steps the bodies: fades the old ones (or the oldest past the cap) and puts faded rigs away.
local function stepBodies()
	local cap = if isPhone() then BODY_CAP_PHONE else BODY_CAP_PC
	local lying = 0
	for _, b in bodies do
		if b.fadeFrom == nil then
			lying += 1
		end
	end
	local k = 1
	while k <= #bodies do
		local b = bodies[k]
		if b.fadeFrom == nil and (clock - b.at >= BODY_LIE or lying > cap) then
			b.fadeFrom = clock
			lying -= 1
			local saved: { [BasePart]: number } = {}
			for _, d in b.rig.model:GetDescendants() do
				if d:IsA("BasePart") then
					saved[d] = d.Transparency
				end
			end
			b.saved = saved
		end
		local done = false
		if b.fadeFrom then
			local u = math.clamp((clock - (b.fadeFrom :: number)) / BODY_FADE, 0, 1)
			for part, t in b.saved :: { [BasePart]: number } do
				part.Transparency = t + (1 - t) * u
			end
			done = u >= 1
		end
		if done then
			-- Gone: the rig is put out of sight, ready to be shown again if the slot revives.
			table.remove(bodies, k)
			if b.view.ragdolled[b.slot] then
				b.view.ragdolled[b.slot] = false
				Ragdoll.restore(b.rig)
			end
			b.rig.root.CFrame = CFrame.new(0, -500, 0)
			showAll(b)
		else
			k += 1
		end
	end
end

-- This regiment's men are about to go back to the pool (it is rebuilt as another unit type): nothing may
-- go on moving, fading or freezing them there, where they are another regiment's living men.
local function forget(view: RegimentView.View)
	for k = #bodies, 1, -1 do
		if bodies[k].view == view then
			showAll(bodies[k])
			table.remove(bodies, k)
		end
	end
	for k = #pendingBalls, 1, -1 do
		if pendingBalls[k].view == view then
			table.remove(pendingBalls, k)
		end
	end
	for key, p in pendingShots do
		if p.view == view then
			pendingShots[key] = nil
		end
	end
	for k = #activeRagdolls, 1, -1 do
		if table.find(view.rigs, activeRagdolls[k].rig) then
			table.remove(activeRagdolls, k)
		end
	end
	for slot in view.dying do
		Bouts.forget(bouts, view.id * 1000 + slot)
		RideScenes.forget(rides, view.id * 1000 + slot)
	end
end

local function addBody(view: any, slot: number)
	if bodyOf(view, slot) == nil then
		table.insert(
			bodies,
			{ view = view, slot = slot, rig = view.rigs[slot], at = clock, fadeFrom = nil, saved = nil }
		)
	end
end

local function onHorse(v: RegimentView.View, slot: number): boolean
	return v.horses ~= nil or v.saddled[slot] ~= nil
end

-- Where he was last drawn (a gunner isn't at his place in the ranks, nor anyone in a brawl).
local function manAt(v: RegimentView.View, slot: number): Vector3
	local cf = v.drawn[slot]
	return if cf then cf.Position else RegimentView.slotPosition(v, slot)
end

local function stepRagdolls(camPos: Vector3)
	local cap = if isPhone() then RAGDOLL_CAP_PHONE else RAGDOLL_CAP_PC
	local i = 1
	while i <= #pendingBalls do
		local p = pendingBalls[i]
		if clock >= p.at then
			table.remove(pendingBalls, i)
			local v, slot = p.view, p.slot
			v.pending[slot] = false
			if onHorse(v, slot) then
				-- On horseback: RegimentView takes horse and man apart (HorseHit), on its next step.
				local cause: "ball" | "shell" = if p.near then "shell" else "ball"
				v.hits[slot] = { cause = cause, dirX = p.dirX, dirZ = p.dirZ, near = p.near or 0 }
				continue
			end
			local pos = RegimentView.slotPosition(v, slot)
			if not v.mask[slot] and not v.fallen[slot] and (pos - camPos).Magnitude < MID then
				while #activeRagdolls >= cap do
					freezeOldest()
				end
				v.fallen[slot] = true
				v.ragdolled[slot] = true
				Ragdoll.start(v.rigs[slot], p.dirX, p.dirZ, slot)
				table.insert(activeRagdolls, { rig = v.rigs[slot], endsAt = clock + RAGDOLL_SECONDS })
				ragdollStats.started += 1
				addBody(v, slot)
			else
				ragdollStats.skipped += 1 -- too far: the plain fall plays on the next update
			end
		else
			i += 1
		end
	end
	while activeRagdolls[1] and clock >= activeRagdolls[1].endsAt do
		freezeOldest()
	end
	stepBodies()
end

-- A man of a view has fallen (RegimentView): ragdoll him near the camera when there's room.
RegimentView.onDeath = function(view: any, slot: number, where: CFrame, thrown: Vector3?): boolean
	local camera = workspace.CurrentCamera
	addBody(view, slot)
	BattleSound.fell(where.Position, view.horses ~= nil)
	local range = if thrown then RiderFall.RANGE else RAGDOLL_RANGE
	if camera == nil or (where.Position - camera.CFrame.Position).Magnitude > range then
		ragdollStats.skipped += 1
		return false
	end
	local cap = if isPhone() then RAGDOLL_CAP_PHONE else RAGDOLL_CAP_PC
	while #activeRagdolls >= cap do
		freezeOldest()
	end
	-- Hit from the front as a rule: pushed back the way he faced away from.
	local look = where.LookVector
	view.ragdolled[slot] = true
	Ragdoll.start(view.rigs[slot], -look.X, -look.Z, slot, MUSKET_PUSH, thrown)
	table.insert(activeRagdolls, { rig = view.rigs[slot], endsAt = clock + RAGDOLL_SECONDS })
	ragdollStats.started += 1
	return true
end

-- A man killed hand to hand near the camera: his opponent's scene shows it, if he has one (Bouts), and
-- his skull waits for the blow.
RegimentView.onSlain = function(view: any, slot: number): boolean
	local key = view.id * 1000 + slot
	local taken, seconds = Bouts.slay(bouts, key, clock)
	if not taken then
		taken, seconds = RideScenes.slay(rides, key, everyone, clock) -- (a horseman about to reach him, or on him)
	end
	if taken then
		KillMarkers.timed(`{view.id}:{slot}`, seconds)
	end
	return taken
end
RegimentView.onDown = function(view: any, slot: number, where: CFrame)
	addBody(view, slot)
	BattleSound.fell(where.Position, false)
end

local revived: { [string]: number } = {} -- "regiment:slot" -> when he was last shown alive again (DevHorses)
RegimentView.onRevive = function(view: any, slot: number)
	revived[`{view.id}:{slot}`] = clock
	local k, b = bodyOf(view, slot)
	if k and b then
		table.remove(bodies, k)
		showAll(b)
	end
	-- He is up: freezing him later as a body would pin his limbs where he fell while his horse rode on.
	for j = #activeRagdolls, 1, -1 do
		if activeRagdolls[j].rig == view.rigs[slot] then
			table.remove(activeRagdolls, j)
		end
	end
end

-- The gap from (x, z) to a regiment's nearest living man, as the charge measures it (item 19).
function SoldierRenderer.gapTo(regimentId: number, x: number, z: number): number
	for _, v in views do
		if v.id == regimentId then
			local best = math.huge
			for slot, alive in v.mask do
				if alive and not v.fallen[slot] then
					local p = RegimentView.slotPosition(v, slot)
					local d = math.sqrt((p.X - x) ^ 2 + (p.Z - z) ^ 2)
					if d < best then
						best = d
					end
				end
			end
			return best
		end
	end
	return math.huge
end

-- These men were killed by a bomb that burst at (x, z): thrown away from it.
function SoldierRenderer.blast(regimentId: number, slots: { number }, x: number, z: number)
	local v = byId[regimentId]
	if v == nil then
		return
	end
	for _, slot in slots do
		local pos = manAt(v, slot)
		local d = Vector3.new(pos.X - x, 0, pos.Z - z)
		local dir = if d.Magnitude > 0.1 then d.Unit else Vector3.zAxis
		v.pending[slot] = true
		local near = 1 - math.clamp(d.Magnitude / HorseHit.REACH, 0, 1)
		table.insert(pendingBalls, { view = v, slot = slot, at = clock, dirX = dir.X, dirZ = dir.Z, near = near })
	end
end

-- Where a regiment's standing men are now, at chest height, as drawn (picking a target on screen
-- and the target marker, Dec 24). Empty when it isn't drawn.
function SoldierRenderer.menOf(regimentId: number): { Vector3 }
	local out: { Vector3 } = {}
	local v = byId[regimentId]
	if v == nil then
		return out
	end
	for slot, alive in v.mask do
		if alive and not v.fallen[slot] then
			table.insert(out, RegimentView.slotPosition(v, slot))
		end
	end
	return out
end

-- Item 9: these men of a regiment were killed by a volley; each stays up until his ball arrives
-- (`seconds` from now unless a trail times it with shotArrives).
-- from: the gun, when it was canister.
function SoldierRenderer.holdShots(regimentId: number, slots: { number }, seconds: number, from: Vector3?)
	local v = byId[regimentId]
	if v == nil then
		return
	end
	for _, slot in slots do
		v.pending[slot] = true
		if from and onHorse(v, slot) then
			local d = (manAt(v, slot) - from) * Vector3.new(1, 0, 1)
			local dir = if d.Magnitude > 0.1 then d.Unit else Vector3.zAxis
			v.hits[slot] = { cause = "canister", dirX = dir.X, dirZ = dir.Z, near = 0 }
		end
		pendingShots[`{regimentId}:{slot}`] = { view = v, slot = slot, at = clock + seconds }
		KillMarkers.timed(`{regimentId}:{slot}`, seconds)
	end
end

--[[
	Dec 24: the player's own regiment killed this man: one skull over him (KillQueue). A volley's
	man gets it as his ball reaches him (holdShots / shotArrives time it); a man killed in melee
	or a charge at once.
]]
function SoldierRenderer.markKill(regimentId: number, slot: number, _cause: string)
	local v = byId[regimentId]
	KillMarkers.mark(`{regimentId}:{slot}`, if v then RegimentView.slotPosition(v, slot) else nil)
	-- In a paired scene the skull waits for the blow (onSlain times it exactly).
	local key = regimentId * 1000 + slot
	local dying: { blow: number }? = bouts.dying[key] or rides.dying[key]
	if dying then
		KillMarkers.timed(`{regimentId}:{slot}`, math.max(dying.blow - clock, 0))
	elseif bouts.of[key] or rides.of[key] then
		KillMarkers.timed(`{regimentId}:{slot}`, Bouts.BLOW_WITHIN)
	end
end

-- Kill markers so far (for a Studio check): men marked, skulls popped, waiting.
function SoldierRenderer.killStats(): (number, number, number)
	local q = KillMarkers.queue
	return q.marked, q.popped, #q.marks
end

-- Where a marked man stands as drawn (he falls from there).
KillMarkers.where = function(key: string): Vector3?
	local id, slot = string.match(key, "^(%d+):(%d+)$")
	local v = if id then byId[tonumber(id) :: number] else nil
	if v and slot then
		return RegimentView.slotPosition(v, tonumber(slot) :: number)
	end
	return nil
end

-- The ball that killed this man reaches him in `seconds`.
function SoldierRenderer.shotArrives(regimentId: number, slot: number, seconds: number)
	local p = pendingShots[`{regimentId}:{slot}`]
	if p then
		p.at = clock + seconds
		KillMarkers.timed(`{regimentId}:{slot}`, seconds)
	end
end

-- Whether a regiment rides (its pistols go off, and smoke, higher than muskets).
function SoldierRenderer.mounted(regimentId: number): boolean
	local v = byId[regimentId]
	return v ~= nil and v.role == "Cavalry"
end

-- Where a regiment's man stands as drawn (world), or nil.
function SoldierRenderer.slotWorld(regimentId: number, slot: number): Vector3?
	local v = byId[regimentId]
	if v == nil then
		return nil
	end
	return RegimentView.slotPosition(v, slot)
end

--[[
	The clash (Jeremy Dec 22): regiments the server has in a brawl (snapshot flag) are drawn as one:
	every drawn man becomes a Brawl fighter (his own Locomotion state is his position) and the same
	Brawl rules move him, pick his man and time his moves; RegimentView plays his clip from it
	(BrawlClips). Who dies comes from the server's Death records, as always.
]]
local BRAWL_NEAR = 150 -- studs: brawling regiments this close are one brawl
local function stepBrawls(poses: { [number]: any }, dt: number)
	local F = SnapshotCodec.FLAGS
	local brawling: { RegimentView.View } = {}
	for _, v in views do
		local pose = poses[v.id]
		local on = pose ~= nil and bit32.btest(pose.flags, F.brawl)
		if not on then
			v.regroup = v.regroup or v.brawl ~= nil
			v.brawl = nil
			v.struck = nil
			brawlSince[v.id] = nil
		else
			brawlSince[v.id] = brawlSince[v.id] or clock
			if v.brawl == nil then
				-- Every drawn man becomes a fighter; the colour party hangs back.
				local fighters = {}
				local charging = bit32.btest(pose.flags, F.charging)
				local mounted = v.horses ~= nil
				local riders: { [number]: boolean } = {}
				if v.role == "Artillery" and not BatteryView.mortar(v.gun) then
					riders = Battery.riders(v.mask, v.slots - Formations.BEARERS, math.max(pose.files or 2, 1))
				end
				local speed = if mounted
					then (if charging then Brawl.GALLOP else Brawl.CANTER)
					else (if charging then 18 else Brawl.SURGE)
				local bearers: { [number]: boolean } = {}
				local bx, bz, bn = 0, 0, 0
				for slot = v.slots - Formations.BEARERS + 1, v.slots do
					local st = v.loco[slot]
					if st and v.mask[slot] then
						bearers[slot] = true
						bx += st.x
						bz += st.z
						bn += 1
					end
				end
				local near = {}
				for slot = 1, v.slots - Formations.BEARERS do
					local st = v.loco[slot]
					if st and v.mask[slot] and bn > 0 and not riders[slot] then
						table.insert(near, { slot = slot, d = (st.x - bx / bn) ^ 2 + (st.z - bz / bn) ^ 2 })
					end
				end
				table.sort(near, function(a: any, b: any): boolean
					return a.d < b.d
				end)
				for k = 1, math.min(Brawl.GUARD, #near) do
					bearers[near[k].slot] = true
				end
				for slot = 1, v.slots do
					local st = v.loco[slot]
					if st and v.mask[slot] then
						local riding = riders[slot] == true
						st.mounted = mounted or riding
						local pace = if riding then Brawl.CANTER else speed
						local f = Brawl.newFighter(
							v.id,
							slot,
							v.side,
							st,
							pace,
							bearers[slot] == true,
							clock,
							mounted or riding
						)
						-- Men in the ranks fight in paired scenes; bearers and a battery's men don't.
						f.alone = v.role == "Artillery" or slot > v.slots - Formations.BEARERS
						f.blade = ArmsKit.hand(v.rigs[slot].model) ~= nil
						local carried = v.rigs[slot].carried
						f.lance = carried ~= nil and string.sub(carried.blade or "", 1, 6) == "lance_"
						if charging and not bearers[slot] then
							f.impact = 1 -- a move the moment he reaches a man (the server says who dies)
							f.impactUntil = clock + 3
						end
						fighters[slot] = f
					end
				end
				v.brawl = fighters
			end
			local fs = v.brawl :: { [number]: any }
			for slot, _ in fs do
				if not v.mask[slot] then
					fs[slot] = nil
				end
			end
			table.insert(brawling, v)
		end
	end
	-- One drawn brawl per cluster of brawling regiments with both sides in it.
	local done: { [number]: boolean } = {}
	everyone = {}
	for _, v in brawling do
		v.bouts = bouts
		v.rides = rides
		for _, f in v.brawl :: any do
			table.insert(everyone, f)
		end
	end
	Bouts.step(bouts, everyone, dt, clock)
	RideScenes.step(rides, everyone, dt, clock)
	for _, v in brawling do
		if not done[v.id] then
			local group = { v }
			done[v.id] = true
			local k = 1
			while k <= #group do
				local g = group[k]
				for _, o in brawling do
					if not done[o.id] and math.abs(o.lastX - g.lastX) + math.abs(o.lastZ - g.lastZ) < BRAWL_NEAR then
						done[o.id] = true
						table.insert(group, o)
					end
				end
				k += 1
			end
			local fighters = {}
			local join: { [number]: boolean } = {}
			for _, g in group do
				local own, total = 0, 0
				for slot = 1, g.slots do
					local f = (g.brawl :: any)[slot]
					if f then
						table.insert(fighters, f)
						total += 1
						if not f.colours then
							own += 1
						end
					end
				end
				join[g.id] = own <= 0.25 * (g.slots - Formations.BEARERS)
					or clock - (brawlSince[g.id] or clock) >= Brawl.JOIN_LATE
			end
			Brawl.step(fighters, dt, clock, join, Bouts.REACH, RegimentView.grid())
			local at, kind = BattleSound.blows(fighters, clock, dt)
			if at then
				controllers.VfxController.blow(at, kind)
			end
			local struck = BrawlClips.struck(fighters :: any)
			BrawlClips.aim(fighters :: any)
			for _, g in group do
				g.struck = struck
			end
		end
	end
end

-- The guns of each battery on the field, and when its guards' muskets last fired.
local batteries: { [number]: BatteryView.Drawn } = {}
local guardsFired: { [number]: number } = {}

local function battery(v: RegimentView.View): BatteryView.Drawn?
	if v.role ~= "Artillery" then
		return nil
	end
	local b = batteries[v.id]
	if b and b.kind ~= BatteryView.kindOf(v.gun) then
		BatteryView.destroy(b) -- a player took the place over with guns of his own
		b = nil
	end
	if b == nil then
		local look = SoldierFactory.sideLook(v.side)
		b = BatteryView.new(v.id, look.coat, look.facings, v.gun)
		batteries[v.id] = b
	end
	return b
end

-- A volley's event (a battery's snapshot flag is its guns' fire, not its guards').
function SoldierRenderer.volleyed(regimentId: number)
	guardsFired[regimentId] = clock
end

-- The muzzle of a battery's gun k as drawn, or nil.
function SoldierRenderer.muzzle(regimentId: number, k: number): Vector3?
	local b = batteries[regimentId]
	local m = b and b.muzzles[k]
	return if m then m.Position else nil
end

function SoldierRenderer.clear()
	table.clear(pendingShots)
	table.clear(pendingBalls)
	table.clear(activeRagdolls)
	for _, b in bodies do
		showAll(b) -- a restart: no faded body comes back half-transparent
	end
	table.clear(bodies)
	for _, b in batteries do
		BatteryView.destroy(b)
	end
	table.clear(batteries)
	table.clear(guardsFired)
	table.clear(sought)
	for _, v in views do
		RegimentView.destroy(v)
	end
	table.clear(views)
	table.clear(byId)
	for _, n in named do
		NamedMan.destroy(n)
	end
	table.clear(named)
	namedFor = nil
	bouts = Bouts.new()
	rides = RideScenes.new()
	everyone = {}
end

-- Bumped on every start: warm() yields, and a second BattleStart (a join right at the start gets
-- the broadcast and its own copy) must not let the first one add its views too.
local generation = 0

-- Builds the views for a new battle's roster ({ id, side, slots }).
-- A regiment a player commands carries his look (.look, Looks/LookRules; ReplicationService).
function SoldierRenderer.battleStarted(roster: {
	{
		id: number,
		side: number,
		slots: number,
		role: string?,
		look: any?,
		arms: any?,
		armTiers: any?,
	}
})
	generation += 1
	local mine = generation
	SoldierRenderer.clear()
	local total = 0
	for _, r in roster do
		total += r.slots
	end
	SoldierFactory.warm(total)
	if mine ~= generation then
		return -- a newer start took over while the rigs were warming
	end
	SoldierRenderer.clear()
	for _, r in roster do
		local v = RegimentView.new(r.id, r.side, r.slots, r.role, r.look, r.arms, r.armTiers)
		table.insert(views, v)
		byId[r.id] = v
	end
end

-- A campaign scene draws a regiment elsewhere than the Sim has it (Render/SceneCast): takes the frame's poses and
-- gives the ones to draw.
SoldierRenderer.staged = nil :: ((poses: { [number]: any }, info: any) -> { [number]: any })?

function SoldierRenderer.view(regimentId: number): RegimentView.View?
	return byId[regimentId]
end

-- A regiment cheers for so many seconds (a place taken back: UI/CampaignMood).
local cheering: { [number]: number } = {}
function SoldierRenderer.cheer(regimentId: number, seconds: number)
	cheering[regimentId] = os.clock() + seconds
end

function SoldierRenderer.stats(): { moved: number, regiments: number }
	return stats
end

-- poses: interpolated regiment poses (x, z relative to the map origin); masks: alive per regiment.
-- Whether any living man of it is in sight. A brawl, or the walk back from one, takes men far from where the
-- regiment itself is said to stand, so its centre and ends alone would leave men in full view unmoved. Asked
-- again every MID_INTERVAL.
local function menInSight(v: RegimentView.View, camera: Camera): boolean
	local last = sought[v.id]
	if last and clock - last.at < MID_INTERVAL then
		return last.seen
	end
	local seen = false
	for slot, alive in v.mask do
		local st = v.loco[slot]
		if alive and st then
			local _, on = camera:WorldToViewportPoint(Vector3.new(st.x, Current.height(st.x, st.z) + 3, st.z))
			if on then
				seen = true
				break
			end
		end
	end
	sought[v.id] = { at = clock, seen = seen }
	return seen
end

-- Where a regiment's target stands (its drawn front centre), for its men to turn toward as they fire.
local function aimOf(targetId: number?): Vector3?
	local t = if targetId and targetId ~= 0 then byId[targetId] else nil
	return if t then Vector3.new(t.lastX, 0, t.lastZ) else nil
end

-- The character who stands with a regiment, if any.
function SoldierRenderer.named(regimentId: number): NamedMan.Named?
	return named[regimentId]
end

-- The campaign's characters, each with his regiment (Render/NamedMan), after its men.
local function stepNamed(poses: { [number]: any }, info: any, dt: number)
	local battle = workspace:GetAttribute("CampaignBattle")
	if battle ~= namedFor then
		namedFor = battle
		for _, n in named do
			NamedMan.destroy(n)
		end
		table.clear(named)
		for _, v in views do
			named[v.id] = NamedMan.of(battle, v.id, v.side) :: any
		end
	end
	for id, n in named do
		local v, pose = byId[id], poses[id]
		if v and pose then
			local F = SnapshotCodec.FLAGS
			NamedMan.step(n, v, pose.x + info.originX, pose.z + info.originZ, pose.facing, pose.speed, pose.strength, {
				pose = Poses.choose({
					inMelee = bit32.btest(pose.flags, F.inMelee),
					charging = bit32.btest(pose.flags, F.charging),
					firedAgo = clock - v.firedAt,
					reloadPhase = pose.reloadPhase or 255,
					marching = pose.speed > 0,
					holdFire = bit32.btest(pose.flags, F.holdFire),
					hasTarget = pose.targetId ~= 0,
				}),
				loaded = (pose.reloadPhase or 255) / 255,
				won = v.cheerAt ~= nil,
			}, everyone, RegimentView.world(), clock, dt, partsList, cframeList)
		end
	end
end

function SoldierRenderer.update(dt: number, poses: { [number]: any }, masks: { [number]: { boolean } }, info: any)
	clock += dt
	table.clear(partsList)
	table.clear(cframeList)
	if SoldierRenderer.staged then
		poses = SoldierRenderer.staged(poses, info)
	end
	-- Item 21: the officers are circles the drawn men step aside from as he walks through them.
	local movers = {}
	for _, player in game:GetService("Players"):GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			table.insert(movers, { x = root.Position.X, z = root.Position.Z, r = 1.4 })
		end
	end
	RegimentView.setMovers(movers)
	stepBrawls(poses, dt)
	local camera = workspace.CurrentCamera
	local camPos = camera.CFrame.Position
	local nearLeft = nearBudget()
	local moved = 0
	local marchAt: Vector3? = nil
	local marchDist = 160
	for _, v in views do
		local pose = poses[v.id]
		if pose then
			local x, z = pose.x + info.originX, pose.z + info.originZ
			-- The drum and the marching feet are the foot's; horse and the guns' teams have their hooves.
			local hooves = v.role == "Cavalry" or (v.role == "Artillery" and not BatteryView.mortar(v.gun))
			if pose.speed > 0 and pose.strength > 0 and hooves then
				controllers.VfxController.hooves(v.id, Vector3.new(x, Current.height(x, z) + 2, z), pose.speed)
			end
			if pose.speed > 0 and pose.strength > 0 and not hooves then
				local d = (Vector3.new(x, camPos.Y, z) - camPos).Magnitude
				if d < marchDist then
					marchDist = d
					marchAt = Vector3.new(x, Current.height(x, z) + 3, z)
				end
			end
			local mask = masks[v.id]
			local glad = workspace:GetAttribute("MatchWinner") == v.side or clock < (cheering[v.id] or 0)
			v.cheerAt = if glad then v.cheerAt or clock else nil
			local formation = SnapshotCodec.FORMATIONS[pose.formation] or "Line"
			-- (Rebuilt as another unit type, its men stand whole until the new list of who is alive comes.)
			if mask and #mask == v.slots then
				local files = pose.files or 0
				local spacing = pose.spacing or 1
				local risen = false
				local changed = formation ~= v.formation or files ~= v.files or spacing ~= v.spacing
				for i = 1, v.slots do
					if mask[i] ~= v.mask[i] then
						changed = true
						risen = risen or mask[i]
					end
				end
				-- (Who is alive comes at once, the regiments 0.2 s behind: one that comes back at its camp is still
				-- drawn where it was wiped out, and its men don't get up there.)
				if changed and not (risen and pose.strength == 0) then
					RegimentView.relayout(v, formation, mask, clock, files, spacing)
				end
			end
			local center = Vector3.new(x, 3, z)
			local dist = (center - camPos).Magnitude
			local _, onScreen = camera:WorldToViewportPoint(center)
			if not onScreen then
				-- A line is wide: count it on screen when either end is, not only its center.
				local half = v.slots * 1.25 -- about half the frontage of a line of slots / 2 files
				local rx, rz = math.cos(pose.facing), -math.sin(pose.facing)
				local _, leftOn = camera:WorldToViewportPoint(center - Vector3.new(rx, 0, rz) * half)
				local _, rightOn = camera:WorldToViewportPoint(center + Vector3.new(rx, 0, rz) * half)
				onScreen = leftOn or rightOn
			end
			local camera0 = controllers.CameraController
			local near = if camera0
					and (camera0.isOverhead() or camera0.filming() or controllers.SpyglassController.isUp())
				then NEAR_EAGLE
				else NEAR
			if not onScreen and dist >= near and dist < MID then
				onScreen = menInSight(v, camera)
			end
			-- Out of sight it is still moved now and then: a regiment left where it was last seen
			-- stood there frozen when the camera came back to that spot (Dec 22, the horse).
			local visible = onScreen or dist < near or clock >= v.nextUpdate + OFF_SCREEN_INTERVAL
			local smooth = v.brawl ~= nil and onScreen and dist < BRAWL_SMOOTH and not isPhone()
			local interval = if dist < near or smooth then 0 elseif dist < MID then MID_INTERVAL else FAR_INTERVAL
			local far = dist >= MID
			if far ~= v.far then
				local look = SoldierFactory.sideLook(v.side)
				moved += RegimentView.setFar(v, far, look.coat, FACTION[v.side] or look.coat, partsList, cframeList)
			end
			local guns = battery(v)
			if guns and visible and clock >= v.nextUpdate then
				-- (Before the men: it says where those at the guns are.)
				v.serving = BatteryView.step(
					guns,
					x,
					z,
					pose.facing,
					v.mask,
					math.max(pose.files or 2, 1),
					bit32.btest(pose.flags, SnapshotCodec.FLAGS.canister),
					partsList,
					cframeList,
					v.loco :: any,
					v.brawl,
					SnapshotCodec.MORALE_STATES[pose.moraleState] == "Broken"
				)
			end
			if far then
				if visible and clock >= v.nextUpdate then
					v.nextUpdate = clock + interval
					moved += RegimentView.updateFar(v, x, z, pose.facing, partsList, cframeList)
				end
			elseif visible and clock >= v.nextUpdate then
				v.nextUpdate = clock + interval
				local F = SnapshotCodec.FLAGS
				local loaded = (pose.reloadPhase or 255) / 255
				if guns then
					-- The guards' own muskets: the snapshot's firing and loading are the guns'.
					local at = guardsFired[v.id] or -math.huge
					v.firedAt = at
					loaded = math.clamp((clock - at) / RELOAD_SECONDS, 0, 1)
				elseif bit32.btest(pose.flags, F.firing) then
					v.firedAt = clock
				end
				local poseName = Poses.choose({
					inMelee = bit32.btest(pose.flags, F.inMelee),
					charging = bit32.btest(pose.flags, F.charging),
					firedAgo = clock - v.firedAt,
					reloadPhase = math.floor(loaded * 255),
					marching = pose.speed > 0,
					holdFire = bit32.btest(pose.flags, F.holdFire),
					hasTarget = pose.targetId ~= 0,
				})
				local span = if poseName == "reload" then RELOAD_SECONDS else nil
				if span and pose.speed == 0 and dist < 60 then
					BattleSound.reload(center)
				end
				-- The loading drill goes by how far the regiment has really loaded (the server's reload
				-- phase, kept smooth between snapshots): it waits while they march (Dec 22).
				local loadedTo = loaded * RELOAD_SECONDS
				local step = if pose.speed > 0
					then 0
					else math.clamp(clock - v.loadAt, 0, 1) * RELOAD_SECONDS / Catalog.reloadSeconds(
						v.role,
						v.arms
					)
				v.loadAt = clock
				v.loadTime = math.clamp(v.loadTime + step, loadedTo - 0.3, loadedTo + 0.3)
				local poseTime = if poseName == "reload" then math.max(v.loadTime, 0) else clock
				local m
				m, nearLeft = RegimentView.update(
					v,
					x,
					z,
					pose.facing,
					clock,
					if dist < near then poseName else nil,
					span,
					poseTime,
					nearLeft,
					partsList,
					cframeList,
					v.firedAt,
					controllers.VfxController
						and function(pos: Vector3, facing: number, snapped: boolean)
							if snapped then
								controllers.VfxController.pan(pos, facing)
								return
							end
							controllers.VfxController.shot(pos, facing)
							controllers.VfxController.streak(v.id, pos, facing)
						end,
					pose.speed,
					aimOf(pose.targetId),
					-- Dec 24: through the spyglass the men it shows play the real clips (beyond 120
					-- studs they had the old far poses: an arm thrown up while reloading).
					-- The overhead view on a PC: further out than on the ground (AnimConfig.OVERHEAD).
					if controllers.SpyglassController.isUp() or (camera0 and camera0.filming())
						then near
						elseif
							camera0
							and camera0.isOverhead()
							and UserInputService.PreferredInput ~= Enum.PreferredInput.Touch
						then AnimConfig.OVERHEAD
						else nil
				)
				moved += m
			end
		end
	end
	local march: ((Vector3?) -> ())? = controllers.VfxController and (controllers.VfxController :: any).march
	if march then
		march(marchAt)
	end
	stepNamed(poses, info, dt)
	stepRagdolls(camPos)
	Horses.stepFalls(dt, camPos, partsList, cframeList)
	for key, p in pendingShots do
		if clock >= p.at then
			p.view.pending[p.slot] = false -- he falls on the next update
			pendingShots[key] = nil
		end
	end
	SceneShow.step(dt, clock, partsList, cframeList)
	if #partsList > 0 then
		workspace:BulkMoveTo(partsList, cframeList, Enum.BulkMoveMode.FireCFrameChanged)
	end
	if steps then
		StepLog.frame(steps, views, clock, function(at: Vector3): boolean
			local _, on = camera:WorldToViewportPoint(at)
			return on
		end)
	end
	stats.moved = moved
	stats.regiments = #views
end

function SoldierRenderer.init(c: { [string]: any })
	controllers = c
end

-- Studio checks only: setting workspace DevHorses (on the client) lists, in DevHorsesOut, every cavalry horse
-- in sight without its rider in the saddle, and what the drawing believes of that man.
local function riderless(): string
	local lines = {}
	for _, v in views do
		local count: { [any]: number } = {}
		for _, h in v.horses or {} do
			count[h] = (count[h] or 0) + 1
		end
		for slot, h in v.horses or {} do
			local at, rig = h.root.Position, v.rigs[slot]
			local off = (rig.root.Position - at).Magnitude
			if at.Y > -100 and off > 6 then
				local key = `{v.id}:{slot}`
				local fall, back = h.fall, revived[key]
				table.insert(
					lines,
					string.format(
						"%s horse %.0f,%.0f rider %.0f,%.0f,%.0f mask %s fallen %s dying %s dieAt %s pending %s limp %s brawl %s "
							.. "fall %s back %s same horse %d clock %.1f",
						key,
						at.X,
						at.Z,
						rig.root.Position.X,
						rig.root.Position.Y,
						rig.root.Position.Z,
						tostring(v.mask[slot]),
						tostring(v.fallen[slot]),
						tostring(v.dying[slot]),
						tostring(v.dieAt[slot]),
						tostring(v.pending[slot]),
						tostring(v.ragdolled[slot]),
						tostring(v.brawl ~= nil),
						if fall then string.format("%s %.1f s", if fall.bolt then "bolt" else "down", fall.t) else "nil",
						if back then string.format("%.1f s ago", clock - back) else "never",
						count[h],
						clock
					)
				)
			end
		end
	end
	return if #lines > 0 then table.concat(lines, "\n") else "none"
end

function SoldierRenderer.start()
	if game:GetService("RunService"):IsStudio() then
		workspace:GetAttributeChangedSignal("DevHorses"):Connect(function()
			workspace:SetAttribute("DevHorsesOut", riderless())
		end)
		-- DevSteps = 3 (studs) starts a log of every longer step of a living man in one frame; 0 ends it and
		-- puts what it saw in DevStepsOut.
		workspace:GetAttributeChangedSignal("DevSteps"):Connect(function()
			local least = workspace:GetAttribute("DevSteps")
			if steps then
				workspace:SetAttribute("DevStepsOut", StepLog.report(steps))
			end
			steps = if type(least) == "number" and least > 0 then StepLog.new(least) else nil
		end)
	end
	-- A regiment changed hands mid-battle (the march out, a late joiner, a leaver): its new look.
	-- With a role: it was rebuilt as another unit type (a late joiner's own pick), so its men are too.
	Remotes.event("RegimentLook").OnClientEvent
		:Connect(function(regimentId: any, look: any, role: any, slots: any, arms: any, tiers: any)
			local v = if type(regimentId) == "number" then byId[regimentId] else nil
			if v == nil then
				return
			end
			arms = if type(arms) == "table" and next(arms) ~= nil then arms else nil
			local info = controllers.SnapshotController and controllers.SnapshotController.info()
			for _, r in (info and info.regiments) or {} do
				if r.id == regimentId and arms ~= nil then
					r.arms, r.armTiers = arms, tiers -- (the HUD's loading countdown)
				end
			end
			if type(role) == "string" and type(slots) == "number" and (role ~= v.role or slots ~= #v.rigs) then
				local b = batteries[regimentId]
				if b then
					BatteryView.destroy(b)
					batteries[regimentId] = nil
				end
				local side = v.side
				forget(v)
				RegimentView.destroy(v)
				local fresh = RegimentView.new(regimentId, side, slots, role, look, arms, tiers)
				for i, w in views do
					if w == v then
						views[i] = fresh
					end
				end
				byId[regimentId] = fresh
				for _, r in (info and info.regiments) or {} do
					if r.id == regimentId then
						r.role, r.slots = role, slots
					end
				end
			else
				RegimentView.redress(v, look, arms, tiers)
			end
		end)
	-- Light infantry's stakes, as the server lists them.
	local function row(key: string)
		if string.match(key, "^Stakes%d+$") then
			StakeRows.set(key, workspace:GetAttribute(key), Current.height)
		end
		local id = string.match(key, "^Staking(%d+)$")
		local v = if id then byId[tonumber(id) :: number] else nil
		if id and v then
			-- Its men are at them (FieldClips): the row goes in under their mauls (Sim Stakes puts it there when done).
			local doing = workspace:GetAttribute(key)
			v.staking = if doing == "on" or doing == "off" then doing :: any else nil
			local name = `Stakes{id}`
			if doing == "on" and workspace:GetAttribute(name) == nil then
				local wide = 0
				for _, p in v.to do
					wide = math.max(wide, math.abs(p.X))
				end
				local x = v.lastX + math.sin(v.lastFacing) * Stakes.AHEAD
				local z = v.lastZ + math.cos(v.lastFacing) * Stakes.AHEAD
				local half = wide + Formations.FILE_SPACING
				StakeRows.set(name, `{x},{z},{v.lastFacing},{half}`, Current.height, Stakes.SECONDS)
			elseif doing == nil then
				task.delay(0.6, function() -- (the finished row may come a moment later)
					if workspace:GetAttribute(name) == nil and workspace:GetAttribute(key) == nil then
						StakeRows.cancel(name)
					end
				end)
			end
		end
	end
	workspace.AttributeChanged:Connect(row)
	for key in workspace:GetAttributes() do
		row(key)
	end
end

return SoldierRenderer
