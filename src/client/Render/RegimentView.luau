--!strict
--[[
	RegimentView: one regiment's soldiers on screen. Slot positions come from the same
	Sim/Formations.layout the server uses, so closing ranks match the sim; men ease to new slots over
	1.5 s (bible 7.2). The dead fall where they stood and stay as bodies.
	World placement uses the Sim's convention: forward (sin f, cos f), right (cos f, -sin f), slot z
	toward the rear (RegimentSim.toWorld).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

ReplicatedStorage:WaitForChild("Shared", 10)
local Formations = require(ReplicatedStorage.Shared.Sim.Formations)
local Poses = require(script.Parent.Poses)
local Ragdoll = require(script.Parent.Ragdoll)
local SoldierFactory = require(script.Parent.Parent.Controllers.SoldierFactory)

local RegimentView = {}

local EASE = 1.5
local TORSO_Y = 3
local FALL = CFrame.new(0, -2.5, 0) * CFrame.Angles(math.pi / 2, 0, 0)

export type View = {
	id: number,
	side: number,
	slots: number,
	rigs: { SoldierFactory.Rig },
	mask: { boolean },
	fallen: { boolean },
	pending: { boolean }, -- killed by a ball that hasn't reached him yet: don't play the plain fall
	ragdolled: { boolean },
	lastX: number,
	lastZ: number,
	lastFacing: number,
	firedAt: number, -- client clock of the last volley seen in the snapshot flags
	from: { Vector2 },
	to: { Vector2 },
	easeStart: number,
	formation: string,
	nextUpdate: number,
}

function RegimentView.new(id: number, side: number, slots: number): View
	local look = SoldierFactory.sideLook(side)
	local strength = slots - Formations.BEARERS
	local rigs: { SoldierFactory.Rig } = {}
	for slot = 1, slots do
		local rig = SoldierFactory.acquire()
		SoldierFactory.dress(rig, look, slot, slot > strength, side)
		rigs[slot] = rig
	end
	local view: View = {
		id = id,
		side = side,
		slots = slots,
		rigs = rigs,
		mask = Formations.fullMask(strength),
		fallen = table.create(slots, false),
		pending = table.create(slots, false),
		ragdolled = table.create(slots, false),
		lastX = 0,
		lastZ = 0,
		lastFacing = 0,
		firedAt = -math.huge,
		from = {},
		to = {},
		easeStart = -math.huge,
		formation = "Line",
		nextUpdate = 0,
	}
	RegimentView.relayout(view, "Line", view.mask, 0)
	view.from = table.clone(view.to)
	return view
end

-- New target slots for a formation and alive mask; men ease there from where they stand now.
function RegimentView.relayout(view: View, formation: string, mask: { boolean }, now: number)
	local strength = view.slots - Formations.BEARERS
	local name = if formation == "Column" then "Column" else "Line"
	local files = Formations.defaultFiles(name, strength)
	local layout = Formations.layout(name, files, mask)
	local alpha = math.clamp((now - view.easeStart) / EASE, 0, 1)
	for i = 1, view.slots do
		local current = if view.from[i] and view.to[i] then view.from[i]:Lerp(view.to[i], alpha) else nil
		local p = layout[i]
		local target = if p then Vector2.new(p.x, p.z) else (current or Vector2.zero)
		view.from[i] = current or target
		view.to[i] = target
	end
	view.easeStart = now
	view.formation = formation
	view.mask = table.clone(mask)
end

local function slotCFrame(x: number, z: number, facing: number, lx: number, lz: number, y: number): CFrame
	local fx, fz = math.sin(facing), math.cos(facing)
	local rx, rz = math.cos(facing), -math.sin(facing)
	local wx, wz = x + rx * lx - fx * lz, z + rz * lx - fz * lz
	local pos = Vector3.new(wx, y, wz)
	return CFrame.lookAt(pos, pos + Vector3.new(fx, 0, fz))
end

--[[
	Queues this regiment's soldiers for the frame's BulkMoveTo. (x, z) is the front center in world
	studs. pose names the pose for near soldiers (nil: not posed this frame), span stretches it (the
	reload time); nearLeft is how many more may be posed.
	Returns (rigs moved, nearLeft).
]]
function RegimentView.update(
	view: View,
	x: number,
	z: number,
	facing: number,
	now: number,
	pose: string?,
	span: number?,
	nearLeft: number,
	parts: { BasePart },
	cframes: { CFrame }
): (number, number)
	view.lastX, view.lastZ, view.lastFacing = x, z, facing
	local alpha = math.clamp((now - view.easeStart) / EASE, 0, 1)
	local moved = 0
	for i = 1, view.slots do
		local rig = view.rigs[i]
		local local2 = view.from[i]:Lerp(view.to[i], alpha)
		local cf = slotCFrame(x, z, facing, local2.X, local2.Y, TORSO_Y)
		if view.mask[i] then
			if view.fallen[i] then
				view.fallen[i] = false -- back from the dead (a refill or a corrected mask)
				if view.ragdolled[i] then
					view.ragdolled[i] = false
					Ragdoll.restore(rig)
				end
			end
			view.pending[i] = false
			table.insert(parts, rig.root)
			table.insert(cframes, cf)
			moved += 1
			if pose ~= nil and nearLeft > 0 then
				nearLeft -= 1
				local a = Poses.sample(pose, now, i, span)
				rig.joints[1].Transform = CFrame.Angles(0, 0, a.rs)
				rig.joints[2].Transform = CFrame.Angles(0, 0, a.ls)
				rig.joints[3].Transform = CFrame.Angles(0, 0, a.rh)
				rig.joints[4].Transform = CFrame.Angles(0, 0, a.lh)
			end
		elseif not view.fallen[i] and not view.pending[i] then
			view.fallen[i] = true
			table.insert(parts, rig.root)
			table.insert(cframes, cf * FALL)
			moved += 1
		end
	end
	return moved, nearLeft
end

-- World position of a slot's man as last drawn (for timing a ball's arrival).
function RegimentView.slotPosition(view: View, slot: number): Vector3
	local p = view.to[slot] or Vector2.zero
	return slotCFrame(view.lastX, view.lastZ, view.lastFacing, p.X, p.Y, TORSO_Y).Position
end

function RegimentView.destroy(view: View)
	for i, rig in view.rigs do
		if view.ragdolled[i] then
			Ragdoll.restore(rig)
		end
		SoldierFactory.release(rig)
	end
	table.clear(view.rigs)
end

return RegimentView
