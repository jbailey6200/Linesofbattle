--!strict
--[[
	Clash (Dec 24, the audit: two regiments that bumped with no charge ordered stood locked together,
	unable to fire or charge, for up to ten minutes, mostly in the town square).
	- Two enemy regiments touching for balance.melee.clashAfter seconds go at each other hand to hand,
	  both of them, with no impact (nobody ran in). One marching off has until clashLate.
	- A regiment whose men stand among an enemy's who are fighting someone else is drawn in likewise.
	- Horse standing against a square is thrown back as by a charge.
	Only real contact counts (Melee.inContact), so nobody charges who was not already there. Guns too:
	their guards, riders and crews fight for them.
]]

local BrawlSim = require("./BrawlSim")
local Charge = require("./Charge")
local Melee = require("./Melee")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState

local Clash = {}

Clash.GRACE = 0.6 -- seconds: contact lost for less than this is the same contact
Clash.NEAR = 150 -- studs between two regiments' fronts beyond which their men are not compared

local function able(r: Regiment): boolean
	return r.strength > 0
		and not r.sheltered
		and r.charge == nil
		and r.moraleState ~= "Broken"
		and r.moraleState ~= "Spent"
end

-- Do any two of their men stand within reach studs?
local function among(a: Regiment, b: Regiment, reach: number): boolean
	if a.men == nil or b.men == nil or RegimentSim.distance(a.x, a.z, b.x, b.z) > Clash.NEAR then
		return false
	end
	for i, p in a.men do
		if a.alive[i] then
			for j, q in b.men do
				if b.alive[j] and (p.x - q.x) ^ 2 + (p.z - q.z) ^ 2 <= reach * reach then
					return true
				end
			end
		end
	end
	return false
end

-- Is r marching off, away from e (a withdrawal, or a line that brushes it as it turns about)?
local function leaving(r: Regiment, e: Regiment): boolean
	local move = r.move
	if move == nil then
		return false
	end
	local ex, ez = RegimentSim.center(e)
	return (move.x - r.x) * (ex - r.x) + (move.z - r.z) * (ez - r.z) <= 0
end

-- Every tick, after contact is marked.
function Clash.step(state: BattleState)
	local melee = state.balance.melee
	local list = state.regiments
	for i = 1, #list do
		for j = i + 1, #list do
			local a, b = list[i], list[j]
			-- (One in a brawl is taken for its men only: its charge, if any, is that brawl's.)
			local fightA, fightB = a.brawl ~= nil, b.brawl ~= nil
			if a.side == b.side or (fightA and fightB) or not (fightA or able(a)) or not (fightB or able(b)) then
				continue
			end
			local touching = if fightA or fightB
				then state.tick % 5 == 0 and among(a, b, melee.clashReach)
				else state.inMelee[a.id] and state.inMelee[b.id] and Melee.inContact(a, b, state.balance)
			local key = math.min(a.id, b.id) * 1000 + math.max(a.id, b.id)
			local since = state.contacts[key]
			if since and state.time - since.last > Clash.GRACE then
				since = nil
				state.contacts[key] = nil :: any
			end
			if not touching then
				continue
			end
			if since == nil then
				state.contacts[key] = { since = state.time, last = state.time }
				continue
			end
			since.last = state.time
			if
				state.time - since.since
				< (if leaving(a, b) or leaving(b, a) then melee.clashLate else melee.clashAfter)
			then
				continue
			end
			state.contacts[key] = nil :: any
			local horse = if a.role == "Cavalry" then a elseif b.role == "Cavalry" then b else nil
			local other = if horse == a then b else a
			if horse and horse.brawl == nil and other.brawl == nil and other.formation == "Square" then
				Charge.turnAway(state, horse, other)
			elseif BrawlSim.clash(state, a, b) then
				local e: SimTypes.Event = { kind = "Charge", regiment = a.id, target = b.id, what = "clash" }
				table.insert(state.events, e)
			end
		end
	end
end

return Clash
