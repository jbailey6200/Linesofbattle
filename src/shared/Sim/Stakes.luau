--!strict
--[[
	Stakes (Jeremy Dec 22: light infantry's own formation plate, "Deploy Stakes"): a row of sharpened
	stakes planted in front of the line. Horse that charges into the row from the front is stopped
	by it, loses the riders who ride onto it and turns away; from the flank or rear, or once the
	regiment has left its stakes, they do nothing. Men on foot walk between them.
	Planting takes SECONDS standing still, taking them up again TAKE_SECONDS; a regiment has one row.
]]

local Formations = require("./Formations")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState

local Stakes = {}

Stakes.SECONDS = 8
Stakes.TAKE_SECONDS = 4
Stakes.AHEAD = 6 -- studs in front of the front rank
Stakes.LEFT = 8 -- studs: a regiment farther than this from its place behind them has left them
Stakes.STOP = 5 -- studs: horse is stopped this close to the row (a horse's neck and head)
Stakes.LOSS = 0.2 -- the share of the horse that rides onto them

-- Orders the row planted (on) or taken up. The regiment halts for it.
function Stakes.order(r: Regiment, on: boolean, now: number): boolean
	if r.role ~= "Light" or r.charge ~= nil or r.brawl ~= nil or r.formation == "Square" then
		return false
	end
	if r.staking ~= nil then
		r.staking = nil -- pressed again while at it: they stop
		return false
	end
	if on == (r.stakes ~= nil) then
		return false
	end
	r.staking = { on = on, doneAt = now + (if on then Stakes.SECONDS else Stakes.TAKE_SECONDS) * r.stats.discipline }
	return true
end

function Stakes.step(state: BattleState)
	for _, r in state.regiments do
		local work = r.staking
		if work then
			if r.marching or r.move ~= nil or r.charge ~= nil or r.brawl ~= nil or state.inMelee[r.id] then
				r.staking = nil -- marched off or attacked before they were done
			elseif state.time >= work.doneAt then
				r.staking = nil
				if work.on then
					local fx, fz = RegimentSim.forward(r.facing)
					local width = Formations.width(RegimentSim.layout(r), #r.alive)
					r.stakes = {
						x = r.x + fx * Stakes.AHEAD,
						z = r.z + fz * Stakes.AHEAD,
						facing = r.facing,
						half = width / 2 + Formations.FILE_SPACING,
					}
				else
					r.stakes = nil
				end
			end
		end
	end
end

-- Is `target` behind its stakes, with (x, z) in front of them and the way to it across the row?
-- Returns how far in front of the row (x, z) is, else nil.
function Stakes.between(target: Regiment, x: number, z: number): number?
	local s = target.stakes
	if s == nil or target.brawl ~= nil then
		return nil
	end
	local fx, fz = RegimentSim.forward(s.facing)
	local rx, rz = RegimentSim.right(s.facing)
	local homeX, homeZ = s.x - fx * Stakes.AHEAD, s.z - fz * Stakes.AHEAD
	if RegimentSim.distance(target.x, target.z, homeX, homeZ) > Stakes.LEFT then
		return nil
	end
	local ahead = (x - s.x) * fx + (z - s.z) * fz
	if ahead <= 0 then
		return nil
	end
	-- Where the straight way to the regiment's front crosses the row.
	local side = (x - s.x) * rx + (z - s.z) * rz
	local cross = side * Stakes.AHEAD / (ahead + Stakes.AHEAD)
	return if math.abs(cross) <= s.half then ahead else nil
end

-- The riders who go onto the row: the living nearest the front.
function Stakes.victims(horse: Regiment): { number }
	local layout = RegimentSim.layout(horse)
	local riders: { { slot: number, z: number } } = {}
	for slot = 1, #horse.alive do
		local p = layout[slot]
		if p and not RegimentSim.isBearer(horse, slot) then
			table.insert(riders, { slot = slot, z = p.z })
		end
	end
	table.sort(riders, function(a: { slot: number, z: number }, b: { slot: number, z: number }): boolean
		if a.z == b.z then
			return a.slot < b.slot
		end
		return a.z < b.z
	end)
	local out: { number } = {}
	for k = 1, math.min(#riders, math.ceil(#riders * Stakes.LOSS)) do
		table.insert(out, riders[k].slot)
	end
	return out
end

return Stakes
