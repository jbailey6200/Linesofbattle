--!strict
--[[
	BrawlSim: the Sim's side of the free-for-all hand to hand (Brawl, Jeremy Dec 22).
	- join: a regiment's block dissolves into fighters (its men's own positions); the charger's men
	  run at the charge speed, the defenders surge. A third regiment charging into a brawl joins it.
	- step (each tick, before the men's walk): steps every brawl, turns landed blows into kill rolls
	  (balance.melee.brawlKill × the attacker's Bayonet × the charge bonus in the first seconds),
	  drops the dead (nobody refills anything), and keeps each regiment's x, z on its men's mean
	  (camera, labels, Follow) facing the enemy.
	- A brawl ends for a regiment when no enemy is left in it: it re-forms where its colours stand,
	  facing the way the enemy was, and closes its gaps as usual (Men walks the men to their spots).
	- leave: falling back by order (after 3 s of fighting, Orders): the block re-forms at the men's
	  mean and marches off; the men run to their places.
	- A battery (Jeremy Dec 24): its riders fight from the saddle, its guards as foot, and its gun crews
	  with whatever is at hand (balance.melee.brawlCrew). Nobody serves the guns meanwhile.
]]

local Arcs = require("./Arcs")
local Arsenal = require("./Arsenal")
local Battery = require("./Battery")
local Brawl = require("./Brawl")
local Melee = require("./Melee")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState

local BrawlSim = {}

-- Soldiers who stay by the colours: the GUARD whose spots are nearest the bearers.
local function colourGuard(r: Regiment, riders: { [number]: boolean }): { [number]: boolean }
	local out: { [number]: boolean } = {}
	local positions = RegimentSim.worldPositions(r)
	local bx, bz, n = 0, 0, 0
	for slot, p in positions do
		if RegimentSim.isBearer(r, slot) then
			bx += p.x
			bz += p.z
			n += 1
			out[slot] = true
		end
	end
	if n == 0 then
		return out
	end
	bx, bz = bx / n, bz / n
	local near: { { slot: number, d: number } } = {}
	for slot, p in positions do
		if not RegimentSim.isBearer(r, slot) and not riders[slot] then
			table.insert(near, { slot = slot, d = (p.x - bx) ^ 2 + (p.z - bz) ^ 2 })
		end
	end
	table.sort(near, function(a: { slot: number, d: number }, b: { slot: number, d: number }): boolean
		if a.d == b.d then
			return a.slot < b.slot
		end
		return a.d < b.d
	end)
	for k = 1, math.min(Brawl.GUARD, #near) do
		out[near[k].slot] = true
	end
	return out
end

-- Puts a regiment into brawl `id` (a no-op if it is already in one).
-- The kill chance of r's men's impact on `enemy` (0 for none).
function BrawlSim.impactChance(state: BattleState, r: Regiment, enemy: Regiment, charging: boolean): number
	local c = state.balance.charge
	local tiers = r.stats.tiers
	local tier = tiers.Bayonet or tiers.Charge or 1
	local horse = r.role == "Cavalry"
	local kill = if horse then c.impactKillHorse else c.impactKill
	local base = kill[math.clamp(tier, 1, #kill)]
	if charging then
		-- Horse gets up speed over the last studs too (it may charge from cavalryMinRunup).
		local run = (if r.charge then r.charge.runup else 0) + (if horse then state.balance.melee.brawlAt else 0)
		if run < c.impactMinRun then
			return 0
		end
	else
		for _, o in state.regiments do
			if o.charge and o.charge.targetId == r.id and o.charge.caught == "march" then
				return 0 -- caught on the march: no surge to meet it
			end
		end
		base *= c.impactDefenderShare
	end
	local et = enemy.stats.tiers
	local enemyTier = et.Bayonet or et.Charge or 1
	base *= 1 - c.impactDefenderBayonet * (math.clamp(enemyTier, 1, 5) - 1) / 4
	if charging then
		local band = Arcs.band(enemy, r.x, r.z, state.balance)
		if band ~= "Front" then
			base *= c.impactFlank
		elseif horse and enemy.braced then
			-- A steady line facing it, bayonets out; a wedge's point forces its way in all the same.
			base *= if r.formation == "Wedge" then c.impactBracedWedge else c.impactBraced
		end
		local caught = if r.charge then r.charge.caught else nil
		if caught == "march" then
			base *= c.impactMarching
		elseif caught == "reload" then
			base *= c.impactUnready
		end
		-- Skirmishers caught scattered (Jeremy Dec 23: light infantry "susceptible to cavalry and
		-- infantry charges"): no ranks to meet it, each man alone.
		if enemy.formation == "Loose" then
			base *= c.impactLoose or 1
		end
	end
	base *= Arsenal.impact(r, state.balance) * Arsenal.reachEdge(r, enemy, state.balance)
	if r.formation == "Loose" then
		base *= state.balance.melee.loose or 1 -- scattered men strike weakly, charging or meeting one
	end
	return math.clamp(base, 0, 0.9)
end

function BrawlSim.join(state: BattleState, r: Regiment, id: number, charging: boolean, enemy: Regiment?)
	if r.brawl ~= nil then
		return
	end
	local men = r.men
	if men == nil then
		return
	end
	r.brawl = id
	r.brawlSince = state.time
	r.brawlFacing = r.facing
	local horse = r.role == "Cavalry"
	local speed = if horse
		then (if charging then state.balance.charge.cavalrySpeed else Brawl.CANTER)
		else (if charging then state.balance.charge.infantrySpeed else Brawl.SURGE)
	local riders: { [number]: boolean }, crew: { [number]: boolean } = {}, {}
	if r.role == "Artillery" then
		riders, crew = Battery.riders(r.alive, r.startingStrength, #r.gunReload)
		if r.gunType == "mortar" then
			riders = {} -- (no team)
		end
	end
	r.gunners = crew
	local guard = colourGuard(r, riders)
	local fighters: { [number]: Brawl.Fighter } = {}
	for slot = 1, #r.alive do
		local m = men[slot]
		if r.alive[slot] and m then
			local mounted = horse or riders[slot] == true
			if riders[slot] then
				m.mounted = true
			end
			fighters[slot] = Brawl.newFighter(
				r.id,
				slot,
				r.side,
				m,
				if riders[slot] then Brawl.CANTER else speed,
				guard[slot] == true,
				state.time,
				mounted
			)
			if horse and charging and r.charge then
				-- The ranks are at the gallop already.
				m.vx, m.vz = math.sin(m.yaw) * speed, math.cos(m.yaw) * speed
			end
		end
	end
	r.fighters = fighters
	r.impactTaken = 0
	local cap = if r.formation == "Loose"
		then (state.balance.charge.impactCapLoose or state.balance.charge.impactCap)
		else state.balance.charge.impactCap
	r.impactCapMen = math.floor(cap * r.strength)
	if enemy then
		local p = BrawlSim.impactChance(state, r, enemy, charging)
		for _, f in fighters do
			if not f.colours then
				f.impact = p
				f.impactUntil = state.time + state.balance.charge.impactWindow
			end
		end
	end
	r.move = nil
	table.clear(r.waypoints)
end

-- Two regiments already touching go at each other man to man, with no run-up and so no impact (Clash,
-- and a charge ordered in contact). False when they can't (already in two different brawls).
function BrawlSim.clash(state: BattleState, a: Regiment, b: Regiment): boolean
	if a.men == nil or b.men == nil or (a.brawl ~= nil and b.brawl ~= nil) then
		return false
	end
	local id = a.brawl or b.brawl or a.id
	for _, r in { a, b } do
		if r.brawl == nil then
			r.disorderedUntil = math.max(r.disorderedUntil, state.time + state.balance.charge.contactDisorder)
		end
		r.following = false
		BrawlSim.join(state, r, id, false, nil)
	end
	return true
end

-- Out of the brawl: the block stands where the men are (or the colours), facing the enemy.
function BrawlSim.leave(r: Regiment, atColours: boolean)
	local men = r.men
	if men and r.fighters and r.role ~= "Artillery" then -- (a battery is where its guns are)
		local sx, sz, n = 0, 0, 0
		local cx, cz, cn = 0, 0, 0
		for slot, m in men do
			if r.alive[slot] then
				sx += m.x
				sz += m.z
				n += 1
				if RegimentSim.isBearer(r, slot) then
					cx += m.x
					cz += m.z
					cn += 1
				end
			end
		end
		if atColours and cn > 0 then
			-- The colours stand in the middle of the front rank: the block's front centre.
			r.x, r.z = cx / cn, cz / cn
		elseif n > 0 then
			r.x, r.z = sx / n, sz / n
		end
	end
	if men and r.role == "Artillery" then
		for _, m in men do
			m.mounted = nil -- the riders bring the horses back to the team
		end
	end
	if r.brawlFacing then
		r.facing = r.brawlFacing
	end
	r.brawl = nil
	r.brawlSince = nil
	r.fighters = nil
end

-- Falling back out of a brawl by order: each man turning away next to an enemy risks a parting
-- blow (balance.melee.partingBlow) from him.
function BrawlSim.partingBlows(state: BattleState, r: Regiment, applyHits: Melee.ApplyHits)
	local id = r.brawl
	local own = r.fighters
	if id == nil or own == nil then
		return
	end
	local enemies: { { reg: Regiment, f: Brawl.Fighter } } = {}
	for _, e in state.regiments do
		if e.brawl == id and e.side ~= r.side and e.fighters then
			for slot = 1, #e.alive do
				local f = e.fighters[slot]
				if f then
					table.insert(enemies, { reg = e, f = f })
				end
			end
		end
	end
	local reach2 = ((if r.role == "Cavalry" then Brawl.HORSE_REACH else Brawl.REACH) + 0.6) ^ 2
	for slot = 1, #r.alive do
		local f = own[slot]
		if f and r.alive[slot] then
			for _, e in enemies do
				local dx, dz = f.pos.x - e.f.pos.x, f.pos.z - e.f.pos.z
				if dx * dx + dz * dz <= reach2 and e.reg.alive[e.f.key - e.reg.id * 1000] then
					if state.rng:next() < state.balance.melee.partingBlow then
						local d = math.max(math.sqrt(dx * dx + dz * dz), 1e-6)
						applyHits(
							state,
							e.reg,
							r,
							{ slot },
							{ kills = 1, band = "Rear", cause = "melee" },
							dx / d,
							dz / d
						)
					end
					break
				end
			end
		end
	end
end

-- Every tick, before the men walk: every brawl.
function BrawlSim.step(state: BattleState, dt: number, applyHits: Melee.ApplyHits)
	local brawls: { [number]: { Regiment } } = {}
	local ids: { number } = {}
	for _, r in state.regiments do
		local id = r.brawl
		if id then
			if brawls[id] == nil then
				brawls[id] = {}
				table.insert(ids, id)
			end
			table.insert(brawls[id], r)
		end
	end
	table.sort(ids)
	local balance = state.balance
	for _, id in ids do
		local regs = brawls[id]
		-- Drop the dead and anyone no longer fighting (spent, gone).
		local fighters: { Brawl.Fighter } = {}
		local sides: { [number]: number } = {}
		local byGroup: { [number]: Regiment } = {}
		for _, r in regs do
			byGroup[r.id] = r
			local fs = r.fighters
			if fs then
				for slot = 1, #r.alive do
					local f = fs[slot]
					if f then
						if not r.alive[slot] then
							fs[slot] = nil
						else
							table.insert(fighters, f)
							sides[r.side] = (sides[r.side] or 0) + 1
						end
					end
				end
			end
		end
		local sideCount = 0
		for _ in sides do
			sideCount += 1
		end
		if sideCount < 2 then
			-- No enemy left in it: the winners re-form round their colours.
			for _, r in regs do
				BrawlSim.leave(r, true)
				if r.charge then
					r.charge = nil
					r.charging = false
					r.chargeTargetId = nil
				end
			end
			continue
		end
		-- Colour parties go in when few of their own are left fighting, or late.
		local join: { [number]: boolean } = {}
		for _, r in regs do
			local own = 0
			for _, f in r.fighters or {} do
				if not f.colours then
					own += 1
				end
			end
			join[r.id] = own <= 0.25 * r.startingStrength
				or state.time - (r.brawlSince or state.time) >= Brawl.JOIN_LATE
		end
		local worth: { [Regiment]: number } = {} -- each regiment's weapon, worked out once a step
		local function blowOf(r: Regiment): number
			local known = worth[r]
			if known == nil then
				known = Arsenal.blow(r, balance)
				worth[r] = known
			end
			return known
		end
		local blows = Brawl.step(fighters, dt, state.time, join, nil, state.grid)
		for _, b in blows do
			local ar, dr = byGroup[b.attacker.group], byGroup[b.defender.group]
			local slot = b.defender.key - dr.id * 1000
			if ar and dr and dr.alive[slot] then
				local p: number
				local cause = "melee"
				if b.impact then
					p = b.impact
					if (dr.impactTaken or 0) >= (dr.impactCapMen or math.huge) then
						p = 0
					end
				else
					-- A move a second: Bayonet mostly decides; a man struck from behind does worse.
					p = balance.melee.brawlKill * ar.stats.bayonet / math.max(dr.stats.bayonet, 0.1)
					if b.attacker.mounted == (ar.role == "Cavalry") then
						p *= blowOf(ar) -- (his weapon's Kill and Speed)
						if
							state.time - math.max(ar.brawlSince or 0, dr.brawlSince or 0) < balance.arsenal.reachSeconds
						then
							p *= Arsenal.reachEdge(ar, dr, balance)
						end
					end
					if b.attacker.mounted then
						p *= balance.melee.brawlHorse
					elseif b.defender.mounted then
						p *= balance.melee.brawlAtHorse
					end
					if ar.gunners and ar.gunners[b.attacker.key - ar.id * 1000] then
						p *= balance.melee.brawlCrew or 1
					end
					if b.behind then
						p *= balance.melee.brawlBehind
					end
					-- Loose order in the melee (Jeremy Dec 23): a skirmisher strikes weakly and, with
					-- nobody beside him, is struck down more easily.
					if ar.formation == "Loose" then
						p *= balance.melee.loose or 1
					end
					if dr.formation == "Loose" then
						p *= balance.melee.looseTaken or 1
					end
				end
				if state.rng:next() < math.clamp(p, 0, 0.9) then
					if b.impact then
						dr.impactTaken = (dr.impactTaken or 0) + 1
						cause = "charge"
					end
					local dx, dz = b.defender.pos.x - b.attacker.pos.x, b.defender.pos.z - b.attacker.pos.z
					local d = math.max(math.sqrt(dx * dx + dz * dz), 1e-6)
					applyHits(
						state,
						ar,
						dr,
						{ slot },
						{ kills = 1, band = "Front", cause = cause :: any },
						dx / d,
						dz / d
					)
				end
			end
		end
		-- Each regiment's x, z on its men's mean, facing the enemy's mean.
		local mean: { [number]: { x: number, z: number } } = {}
		for _, r in regs do
			local sx, sz, n = 0, 0, 0
			for _, f in r.fighters or {} do
				sx += f.pos.x
				sz += f.pos.z
				n += 1
			end
			if n > 0 then
				mean[r.id] = { x = sx / n, z = sz / n }
			end
		end
		for _, r in regs do
			local m = mean[r.id]
			if m and r.role ~= "Artillery" then -- (its guns stay where they stand, and so does it)
				r.x, r.z = m.x, m.z
				local ex, ez, en = 0, 0, 0
				for _, o in regs do
					local om = mean[o.id]
					if o.side ~= r.side and om then
						ex += om.x
						ez += om.z
						en += 1
					end
				end
				if en > 0 then
					r.brawlFacing = RegimentSim.headingTo(m.x, m.z, ex / en, ez / en)
					r.facing = r.brawlFacing :: number
				end
			end
		end
	end
end

return BrawlSim
