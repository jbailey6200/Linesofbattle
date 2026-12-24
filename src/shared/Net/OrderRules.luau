--!strict
--[[
	OrderRules (bible 6.1 Order, 7B.18, 8.7): turns a decoded wire order into a Sim order, or says
	why not. Pure, so it is tested in Lune. The checks run in the skill's order (schema and types
	are OrderCodec's job; the rate limit and ownership are OrderService's): then state, ranges,
	enums and targets.
	The wire arg means, by kind:
	- Move: bit 0 = append as a waypoint; bits 1-7 = files (the width dragged out; 0 = keep).
	- Charge, Target: an enemy regiment id (0 = nearest for Charge, clear for Target).
	- Follow, HoldFacing, AutoCountercharge: 0 off, 1 on.
	- FireMode: 1 hold fire, 0 fire at will.
	- Shot (guns): 1 canister, 0 round shot.
	- Formation: an index into SnapshotCodec.FORMATIONS.
	Refill, Garrison and AutoSkirmish come with their systems; until then they are refused.
]]

local Formations = require("../Sim/Formations")
local Grid = require("../Sim/Grid")
local SnapshotCodec = require("./SnapshotCodec")

local OrderRules = {}

export type Context = {
	state: any, -- Sim BattleState
	regimentId: number, -- the regiment this player commands
	originX: number,
	originZ: number,
	halfSize: number, -- the map runs ±halfSize studs on x and z
	edge: number?, -- the ground ends here: a move past it goes to the edge instead
	deployLine: number?, -- in Deploy: side 1 stays at z ≤ -deployLine, side 2 at z ≥ deployLine
}

export type Reason =
	"noBattle"
	| "noRegiment"
	| "cannotOrder"
	| "outOfBounds"
	| "impassable"
	| "badEnum"
	| "badTarget"
	| "unsupported"
	| "outsideDeployZone"

local FORMATIONS_BY_ROLE: { [string]: { string } } = {
	Line = { "Line", "Column", "Square" },
	Light = { "Loose", "Column" }, -- Jeremy Dec 23: skirmishers, no square (stakes instead)
	Cavalry = { "Line", "Column", "Wedge" },
	Artillery = { "Limbered", "Unlimbered" },
}

local function regiment(state: any, id: number): any
	for _, r in state.regiments do
		if r.id == id then
			return r
		end
	end
	return nil
end

local function toggle(arg: number): boolean?
	if arg == 0 then
		return false
	elseif arg == 1 then
		return true
	end
	return nil
end

-- The order for Battle.order, or nil and the reason it was refused.
function OrderRules.toSim(wire: any, ctx: Context): (any?, Reason?)
	local state = ctx.state
	if state == nil then
		return nil, "noBattle"
	end
	local r = regiment(state, ctx.regimentId)
	if r == nil or r.strength <= 0 then
		return nil, "noRegiment"
	end
	if r.moraleState == "Broken" or r.moraleState == "Spent" then
		return nil, "cannotOrder"
	end
	local kind = wire.kind
	local arg = wire.arg
	if kind == "Move" then
		local x, z = wire.x + ctx.originX, wire.z + ctx.originZ
		if math.abs(x) > ctx.halfSize or math.abs(z) > ctx.halfSize then
			return nil, "outOfBounds"
		end
		if ctx.edge then
			x, z = math.clamp(x, -ctx.edge, ctx.edge), math.clamp(z, -ctx.edge, ctx.edge)
		end
		local line = ctx.deployLine
		if line and ((r.side == 1 and z > -line) or (r.side == 2 and z < line)) then
			return nil, "outsideDeployZone" -- Deploy (10.4): your own side only
		end
		if state.grid then
			local terrain = Grid.terrainAt(state.grid, x, z)
			if terrain == "river" or terrain == "building" then
				return nil, "impassable"
			end
		end
		local append = bit32.band(arg, 1) == 1
		local files: number? = nil
		local asked = bit32.rshift(arg, 1)
		if asked > 0 then
			-- Width from the drag (Jeremy Dec 21): never trusted, clamped to 2 files (a column)
			-- up to a double line of the living men.
			local living = math.max(1, r.strength)
			files = math.clamp(asked, math.min(2, living), math.max(2, math.ceil(living / 2)))
		end
		-- Open order from the drag's wheel (item 10): clamped to normal .. MAX_SPACING; nil keeps
		-- the regiment's own (a plain click).
		local spacing: number? = if wire.spacing then math.clamp(wire.spacing, 1, Formations.MAX_SPACING) else nil
		return {
			kind = "Move",
			x = x,
			z = z,
			facing = wire.facing,
			append = append,
			files = files,
			keepFacing = true,
			spacing = spacing,
		}
	elseif kind == "Halt" then
		return { kind = "Halt" }
	elseif kind == "FireNow" then
		return { kind = "FireNow" }
	elseif kind == "Charge" or kind == "Target" then
		local targetId: number? = if arg == 0 then nil else arg
		if targetId ~= nil then
			local t = regiment(state, targetId)
			if t == nil or t.side == r.side or t.strength <= 0 then
				return nil, "badTarget"
			end
		end
		if kind == "Charge" then
			if r.role == "Artillery" then
				return nil, "cannotOrder"
			end
			return { kind = "Charge", targetId = targetId }
		end
		return { kind = "Target", targetId = targetId }
	elseif kind == "Formation" then
		local name = SnapshotCodec.FORMATIONS[arg]
		local allowed = FORMATIONS_BY_ROLE[r.role] or {}
		if name == nil or table.find(allowed, name) == nil then
			return nil, "badEnum"
		end
		return { kind = "Formation", formation = name }
	elseif
		kind == "FireMode"
		or kind == "Follow"
		or kind == "HoldFacing"
		or kind == "AutoCountercharge"
		or kind == "Stakes"
		or kind == "Pace"
		or kind == "Shot"
	then
		local on = toggle(arg)
		if on == nil then
			return nil, "badEnum"
		end
		if kind == "FireMode" then
			return { kind = "FireMode", holdFire = on }
		elseif kind == "Pace" then
			return { kind = "Pace", run = on }
		elseif kind == "Follow" then
			return { kind = "Follow", on = on }
		elseif kind == "HoldFacing" then
			return { kind = "HoldFacing", on = on }
		elseif kind == "Shot" then
			if r.role ~= "Artillery" then
				return nil, "cannotOrder"
			end
			return { kind = "Shot", shot = if on then "canister" else "round" }
		elseif kind == "Stakes" then
			if r.role ~= "Light" then
				return nil, "cannotOrder"
			end
			return { kind = "Stakes", on = on }
		end
		if r.role ~= "Cavalry" then
			return nil, "cannotOrder"
		end
		return { kind = "AutoCountercharge", on = on }
	end
	return nil, "unsupported"
end

-- The wire arg for an order the client builds (the inverse of toSim's reading).
function OrderRules.formationArg(name: string): number
	return table.find(SnapshotCodec.FORMATIONS, name) or 0
end

return OrderRules
