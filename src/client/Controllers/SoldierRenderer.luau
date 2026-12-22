--!strict
--[[
	SoldierRenderer (bible 8.2, 9B.4): draws every regiment from the interpolated poses.
	- One RegimentView per regiment, rigs from SoldierFactory's pool (warmed at BattleStart).
	- LOD tiers by distance from the camera: near (< 120 studs) every frame and posed, up to the near
	  budget (PC 300, phone 120); mid (120 to 350) at 10 Hz; far (> 350) at 5 Hz. Regiments off screen
	  are not updated. Far soldiers are simple blocks: one coat-colour block and a faction cap each,
	  the rigs parked out of sight (RegimentView, 8.2).
	- One workspace:BulkMoveTo per frame for every moved root.
	SnapshotController calls update(dt) from the one RenderStepped loop (4.3).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

ReplicatedStorage:WaitForChild("Shared", 10)
local HillField = require(ReplicatedStorage.Shared.Maps.HillField)
local SnapshotCodec = require(ReplicatedStorage.Shared.Net.SnapshotCodec)
local Poses = require(script.Parent.Parent.Render.Poses)
local Ragdoll = require(script.Parent.Parent.Render.Ragdoll)
local RegimentView = require(script.Parent.Parent.Render.RegimentView)
local SoldierFactory = require(script.Parent.SoldierFactory)

local SoldierRenderer = {}
local controllers: { [string]: any } = {}

local NEAR, MID = 120, 1400 -- one regiment a side in this scene: no far blocks within sight
local NEAR_EAGLE = 400 -- from the eagle view (~280 high) the men still walk, within the pose budget
local MID_INTERVAL, FAR_INTERVAL = 0.1, 0.2
-- Faction colours for the far band (until sides pick theirs, 9B.2).
local FACTION = { Color3.fromRGB(230, 60, 50), Color3.fromRGB(60, 110, 230) }
local NEAR_BUDGET_PC, NEAR_BUDGET_PHONE = 300, 120
local RELOAD_SECONDS = 20 -- musket reload (display copy of Balance.weapons.musket.reload)
-- Cannonball ragdolls (cosmetic): near/mid LOD only, at most 16 at once on PC (8 on phones), frozen
-- after 6 s or when a newer one needs the slot, oldest first.
local RAGDOLL_CAP_PC, RAGDOLL_CAP_PHONE = 16, 8
local RAGDOLL_SECONDS = 6

type Pending = { view: RegimentView.View, slot: number, at: number, dirX: number, dirZ: number }
type Active = { rig: any, endsAt: number }
local pendingBalls: { Pending } = {}
local activeRagdolls: { Active } = {}
local ragdollStats = { started = 0, frozen = 0, skipped = 0 }

local views: { RegimentView.View } = {}
local byId: { [number]: RegimentView.View } = {}
local clock = 0
local partsList: { BasePart } = {}
local cframeList: { CFrame } = {}
local stats = { moved = 0, regiments = 0 }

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
	ballSpeed: number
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
		table.insert(pendingBalls, { view = v, slot = slot, at = clock + dist / ballSpeed, dirX = dirX, dirZ = dirZ })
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

local function stepRagdolls(camPos: Vector3)
	local cap = if isPhone() then RAGDOLL_CAP_PHONE else RAGDOLL_CAP_PC
	local i = 1
	while i <= #pendingBalls do
		local p = pendingBalls[i]
		if clock >= p.at then
			table.remove(pendingBalls, i)
			local v, slot = p.view, p.slot
			v.pending[slot] = false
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
end

function SoldierRenderer.clear()
	table.clear(pendingBalls)
	table.clear(activeRagdolls)
	for _, v in views do
		RegimentView.destroy(v)
	end
	table.clear(views)
	table.clear(byId)
end

-- Bumped on every start: warm() yields, and a second BattleStart (a join right at the start gets
-- the broadcast and its own copy) must not let the first one add its views too.
local generation = 0

-- Builds the views for a new battle's roster ({ id, side, slots }).
function SoldierRenderer.battleStarted(roster: { { id: number, side: number, slots: number } })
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
		local v = RegimentView.new(r.id, r.side, r.slots)
		table.insert(views, v)
		byId[r.id] = v
	end
end

function SoldierRenderer.stats(): { moved: number, regiments: number }
	return stats
end

-- poses: interpolated regiment poses (x, z relative to the map origin); masks: alive per regiment.
function SoldierRenderer.update(dt: number, poses: { [number]: any }, masks: { [number]: { boolean } }, info: any)
	clock += dt
	table.clear(partsList)
	table.clear(cframeList)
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
			if pose.speed > 0 and pose.strength > 0 then
				local d = (Vector3.new(x, camPos.Y, z) - camPos).Magnitude
				if d < marchDist then
					marchDist = d
					marchAt = Vector3.new(x, HillField.height(x, z) + 3, z)
				end
			end
			local mask = masks[v.id]
			local formation = SnapshotCodec.FORMATIONS[pose.formation] or "Line"
			if mask then
				local files = pose.files or 0
				local changed = formation ~= v.formation or files ~= v.files
				for i = 1, v.slots do
					if mask[i] ~= v.mask[i] then
						changed = true
						break
					end
				end
				if changed then
					RegimentView.relayout(v, formation, mask, clock, files)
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
			local near = if camera0 and camera0.isOverhead() then NEAR_EAGLE else NEAR
			local visible = onScreen or dist < near
			local interval = if dist < near then 0 elseif dist < MID then MID_INTERVAL else FAR_INTERVAL
			local far = dist >= MID
			if far ~= v.far then
				local look = SoldierFactory.sideLook(v.side)
				moved += RegimentView.setFar(v, far, look.coat, FACTION[v.side] or look.coat, partsList, cframeList)
			end
			if far then
				if visible and clock >= v.nextUpdate then
					v.nextUpdate = clock + interval
					moved += RegimentView.updateFar(v, x, z, pose.facing, partsList, cframeList)
				end
			elseif visible and clock >= v.nextUpdate then
				v.nextUpdate = clock + interval
				local F = SnapshotCodec.FLAGS
				if bit32.btest(pose.flags, F.firing) then
					v.firedAt = clock
				end
				local poseName = Poses.choose({
					charging = bit32.btest(pose.flags, F.charging),
					firedAgo = clock - v.firedAt,
					reloadPhase = pose.reloadPhase or 255,
					marching = pose.speed > 0,
					holdFire = bit32.btest(pose.flags, F.holdFire),
					hasTarget = pose.targetId ~= 0,
				})
				local span = if poseName == "reload" then RELOAD_SECONDS else nil
				-- The reload runs from the volley, not the game clock (audit fix 16).
				local poseTime = if poseName == "reload" then clock - v.firedAt else clock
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
					controllers.VfxController and controllers.VfxController.shot,
					pose.speed
				)
				moved += m
			end
		end
	end
	local march: ((Vector3?) -> ())? = controllers.VfxController and (controllers.VfxController :: any).march
	if march then
		march(marchAt)
	end
	stepRagdolls(camPos)
	if #partsList > 0 then
		workspace:BulkMoveTo(partsList, cframeList, Enum.BulkMoveMode.FireCFrameChanged)
	end
	stats.moved = moved
	stats.regiments = #views
end

function SoldierRenderer.init(c: { [string]: any })
	controllers = c
end

function SoldierRenderer.start() end

return SoldierRenderer
