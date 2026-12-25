--!strict
--[[
	Melee (bible 7.4, 7B.11, 7B.12): close combat between regiments in contact.
	- Contact: one regiment's footprint comes within 3 studs of the other's.
	- Every 0.5 s each contacting pair exchanges: casualties to B =
	    engagedA × meleeA × 0.012 × chargeMult × flankMult × formationDefB
	  engagedA = A's front-rank men facing B's footprint; if A is wider, up to a quarter of its files
	  wrap round at the flank multiplier. chargeMult ×2 in the first 3 s of a charge with enough
	  run-up. Shaken attackers ×0.8. A Square takes ×0.25 from cavalry. Broken regiments don't fight
	  back and take ×1.5.
	- Fractions are carried by a seeded roll (0.4 casualties is 1 death with chance 0.4).
	Deaths, morale and tickets go through Battle's hook, like fire.
]]

local Arsenal = require("./Arsenal")
local Collisions = require("./Collisions")
local Disorder = require("./Disorder")
local Formations = require("./Formations")
local LineOfSight = require("./LineOfSight")
local Morale = require("./Morale")
local Men = require("./Men")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")
local Visibility = require("./Visibility")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState
type Balance = SimTypes.Balance

local Melee = {}

export type ApplyHits = (
	state: BattleState,
	attacker: Regiment,
	target: Regiment,
	victims: { number },
	loss: Morale.FireLoss,
	dirX: number,
	dirZ: number
) -> number

local function grown(box: any, by: number): any
	return {
		cx = box.cx,
		cz = box.cz,
		halfWidth = box.halfWidth + by,
		halfDepth = box.halfDepth + by,
		facing = box.facing,
	}
end

function Melee.inContact(a: Regiment, b: Regiment, balance: Balance): boolean
	if not (RegimentSim.isAlive(a) and RegimentSim.isAlive(b)) then
		return false
	end
	local depth = Collisions.overlap(grown(Visibility.footprint(a), balance.melee.contact), Visibility.footprint(b))
	return depth > 0
end

-- The band of B that A attacks from (squares have no flanks).
local function bandMult(a: Regiment, b: Regiment, balance: Balance): (number, SimTypes.Band)
	if b.formation == "Square" then
		return 1, "Front"
	end
	local cx, cz = RegimentSim.center(b)
	local heading = RegimentSim.headingTo(cx, cz, a.x, a.z)
	local off = math.abs(RegimentSim.angleDiff(heading, b.facing)) * 180 / math.pi
	if off < balance.arcs.frontBandDeg then
		return 1, "Front"
	elseif off <= balance.arcs.flankBandDeg then
		return balance.melee.flank, "Flank"
	end
	return balance.melee.rear, "Rear"
end

-- A's front-rank men facing B (direct), and how many more wrap round the flank.
function Melee.engaged(a: Regiment, b: Regiment, balance: Balance): (number, number)
	local layout = RegimentSim.layout(a)
	local positions = Men.positions(a)
	local box = grown(Visibility.footprint(b), balance.melee.contact + 1)
	local front, direct = 0, 0
	for i = 1, a.startingStrength do
		local p = layout[i]
		if p and p.z < Formations.rankStep(a.formation, a.spacing) / 2 then
			front += 1
			local w = positions[i]
			-- A man engages if the line from him straight ahead meets B's box within reach.
			local fx, fz = RegimentSim.forward(a.facing)
			local reach = balance.melee.contact + 2
			if LineOfSight.segmentHitsBox(w.x, w.z, w.x + fx * reach, w.z + fz * reach, box) then
				direct += 1
			end
		end
	end
	local wrap = math.min(math.floor(RegimentSim.liveFiles(a) * balance.melee.wrapShare), front - direct)
	return direct, math.max(0, wrap)
end

local function meleeValue(a: Regiment, now: number, balance: Balance): number
	if a.role == "Cavalry" then
		local c = a.charge
		local charging = c ~= nil and c.contactAt ~= nil and now - (c.contactAt :: number) < balance.charge.bonusSeconds
		return if charging then balance.melee.cavalryCharging else balance.melee.values.Cavalry
	end
	return balance.melee.values[a.role] or 1
end

-- The charge multiplier for A this exchange (×2 in the first 3 s after contact with enough run-up).
function Melee.chargeMult(a: Regiment, now: number, balance: Balance): number
	local c = a.charge
	if c == nil or c.contactAt == nil then
		return 1
	end
	local need = if a.role == "Cavalry" then balance.charge.runupCavalry else balance.charge.runupInfantry
	if c.runup >= need and now - (c.contactAt :: number) < balance.charge.bonusSeconds then
		return balance.charge.bonusMult
	end
	return 1
end

-- Expected casualties A inflicts on B in one exchange (before the roll).
function Melee.expected(a: Regiment, b: Regiment, now: number, balance: Balance, extraMult: number?): number
	if a.moraleState == "Broken" or a.moraleState == "Spent" or a.strength <= 0 then
		return 0
	end
	local direct, wrap = Melee.engaged(a, b, balance)
	-- Wrapping (7B.11) is the wider attacker's extra files bending round; a regiment that is itself
	-- hit in the flank or rear fights only with the men who face the enemy, and none wrap.
	local _, ownBand = bandMult(b, a, balance)
	if ownBand ~= "Front" then
		wrap = 0
	end
	local flank = bandMult(a, b, balance)
	local m = balance.melee
	local def = if b.formation == "Square" and a.role == "Cavalry" then m.squareVsCavalry else 1
	if b.moraleState == "Broken" then
		def *= m.routedTaken
	end
	if b.role == "Artillery" then
		def *= m.overrun -- the battery is overrun (7B.15)
	end
	if b.formation == "Loose" then
		def *= m.looseTaken or 1 -- skirmishers have no rank beside them
	end
	def *= Disorder.taken(b, now, balance)
	local value = meleeValue(a, now, balance) * (if a.moraleState == "Shaken" then m.shaken else 1)
	local base = value
		* m.rate
		* Melee.chargeMult(a, now, balance)
		* def
		* (extraMult or 1)
		* a.stats.bayonet
		* Arsenal.blow(a, balance)
	return (direct * flank + wrap * m.flank) * base
end

local function roll(expected: number, rng: any): number
	local whole = math.floor(expected)
	return whole + (if rng:next() < expected - whole then 1 else 0)
end

local function pick(target: Regiment, count: number, rng: any): { number }
	local pool = RegimentSim.hittableSlots(target)
	local out: { number } = {}
	for _ = 1, math.min(count, #pool) do
		local i = rng:int(1, #pool)
		table.insert(out, pool[i])
		pool[i] = pool[#pool]
		pool[#pool] = nil
	end
	return out
end

-- One exchange from A onto B. extraMult covers pursuit (×2). Returns kills.
function Melee.strike(state: BattleState, a: Regiment, b: Regiment, applyHits: ApplyHits, extraMult: number?): number
	local n = roll(Melee.expected(a, b, state.time, state.balance, extraMult), state.rng)
	if n <= 0 then
		return 0
	end
	local _, band = bandMult(a, b, state.balance)
	local cx, cz = RegimentSim.center(b)
	local d = math.max(RegimentSim.distance(a.x, a.z, cx, cz), 1e-6)
	-- cause "melee" (Dec 24): it went out as "volley" with no Volley record, so clients held these
	-- men up for a ball that never came and the kill marker missed them.
	return applyHits(
		state,
		a,
		b,
		pick(b, n, state.rng),
		{ kills = n, band = band, cause = "melee" },
		(cx - a.x) / d,
		(cz - a.z) / d
	)
end

-- Every 0.5 s: every pair in contact strikes both ways (in id order, so it is deterministic).
function Melee.step(state: BattleState, applyHits: ApplyHits)
	local balance = state.balance
	local every = math.max(1, math.round(balance.melee.interval / balance.tickSeconds))
	if state.tick % every ~= 0 then
		return
	end
	local list = state.regiments
	for i = 1, #list do
		local a = list[i]
		for j = i + 1, #list do
			local b = list[j]
			local spent = a.moraleState == "Spent"
				or b.moraleState == "Spent" -- out of the fight
				or a.brawl ~= nil
				or b.brawl ~= nil -- a brawl fights man to man (BrawlSim)
			if not spent and a.side ~= b.side and Melee.inContact(a, b, balance) then
				-- A pursuing cavalry regiment strikes in Charge.step instead (at ×2).
				local function pursuing(r: Regiment): boolean
					return r.charge ~= nil and (r.charge :: SimTypes.ChargeState).phase == "Pursuit"
				end
				if not pursuing(a) then
					Melee.strike(state, a, b, applyHits)
				end
				if not pursuing(b) then
					Melee.strike(state, b, a, applyHits)
				end
			end
		end
	end
end

return Melee
