--!strict
--[[
	Respawn (Jeremy Dec 22, Standard mode): a regiment is out of the battle only when every man of it
	is down, and SECONDS later it comes back whole at one of its side's camps; its commander may pull it
	back whenever he likes. Losses are what counts (Battle takes each death off the side's tickets, the
	Standard mode's loss limit), and fresh men never give any back.
	Fresh men (Jeremy Dec 25: "a number of men spawned back per x seconds. Much cleaner"): with state.refill,
	REFILL.share of a regiment's men join it every REFILL.every seconds while it is at its own camp (inside its
	circle, SpawnZone) with men missing, whether it stands or marches. Not in a fight hand to hand. They come up
	from behind.
	In Take and Hold it may also come back at a node its side holds with no enemy near (Objectives).
	Off unless the battle is given camps (tests, the tutorial and the tools fight to the end).
]]

local GunNames = require("../Config/GunNames")
local Locomotion = require("./Locomotion")
local Objectives = require("./Objectives")
local Ordnance = require("./Ordnance")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")
local SpawnZone = require("./SpawnZone")
local Steer = require("./Steer")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState

-- What a regiment comes back as. arms, armTiers: what it carries now (nil with the same role: as before).
export type As = {
	role: string,
	strength: number,
	stats: any?,
	arms: { [string]: string }?,
	armTiers: { [string]: number }?,
}

local Respawn = {}

Respawn.SECONDS = 20
Respawn.CAMP_ROOM = 70 -- studs: a camp with one of its own standing this near is taken last

-- Fresh men at a camp (BattleMode hands these to every match; Campaign/Scenario uses them at its own places).
Respawn.REFILL = table.freeze({
	near = 60, -- studs from a place without a circle (a campaign's lodge); at a camp, anywhere in its circle
	every = 3, -- seconds
	share = 0.05, -- of its full strength each time: 2 men of 40, 1 of 20
	behind = 10, -- studs behind his place each comes up from
})

local function seconds(state: BattleState): number
	return if state.hold then state.hold.rules.respawnSeconds else Respawn.SECONDS
end

-- When a regiment comes back (battle time), or nil if it isn't down.
function Respawn.backAt(state: BattleState, r: Regiment): number?
	local gone = r.goneAt
	return if gone and state.camps then gone + seconds(state) else nil
end

-- The camp of this side farthest from every enemy, one with room before one without.
function Respawn.camp(state: BattleState, r: Regiment): SimTypes.Camp?
	local camps = state.camps and state.camps[r.side]
	local best: SimTypes.Camp? = nil
	local bestScore = -math.huge
	for _, camp in camps or {} do
		local score = 1e6
		for _, o in state.regiments do
			if o ~= r and RegimentSim.isAlive(o) then
				local d = RegimentSim.distance(camp.x, camp.z, o.x, o.z)
				if o.side ~= r.side then
					score = math.min(score, d)
				elseif d < Respawn.CAMP_ROOM then
					score -= 1e4
				end
			end
		end
		if score > bestScore then
			best, bestScore = camp, score
		end
	end
	return best
end

-- Nobody goes on aiming at, or hunting, a regiment that is gone (it comes back far away).
local function forget(state: BattleState, id: number)
	for _, o in state.regiments do
		if o.targetId == id then
			o.targetId = nil
		end
		if o.assignedTargetId == id then
			o.assignedTargetId = nil
		end
		-- A charge at it is over too: a locked one would follow it to its camp, across the map.
		if o.chargeTargetId == id or (o.charge and o.charge.targetId == id) then
			o.charge = nil
			o.charging = false
			o.chargeTargetId = nil
		end
	end
end

local function comeBack(state: BattleState, r: Regiment, camp: SimTypes.Camp, as: As?)
	local changed = as ~= nil and as.role ~= r.role
	local given = as ~= nil and as.arms ~= nil
	local arms: any = if given then (as :: As).arms elseif changed then nil else r.arms
	local clear = if state.spawnZone then state.spawnZone + SpawnZone.EDGE else nil
	local x, z = Ordnance.site(if arms then arms.gun else nil, camp.x, camp.z, state.balance, state.grid, clear)
	local fresh = RegimentSim.new({
		id = r.id,
		side = r.side,
		role = (if as then as.role else r.role) :: any,
		weapon = if changed or given then nil else r.weapon, -- (a new type takes its own weapon)
		arms = arms,
		armTiers = if given then (as :: As).armTiers elseif changed then nil else r.armTiers,
		gunType = if changed or given then nil else r.gunType, -- (its arms name its gun)
		guns = if not changed and #r.gunReload > 0 then #r.gunReload else nil,
		formation = if (if as then as.role else r.role) == "Artillery"
				and not (if given then GunNames.isMortar((as :: any).arms.gun) else r.gunType == "mortar")
			then "Limbered"
			else nil, -- (on the road)
		strength = if as then as.strength else r.startingStrength,
		x = x,
		z = z,
		facing = camp.facing,
	}, state.balance.morale.start)
	if as and as.stats then
		fresh.stats = as.stats -- a joining player's own experience
	elseif not changed then
		fresh.stats = r.stats -- its tiers stay what they were at the battle's start
	end
	fresh.autoCountercharge = r.autoCountercharge
	-- The same table: everyone who holds this regiment keeps holding it.
	table.clear(r :: any)
	for k, v in fresh :: any do
		(r :: any)[k] = v
	end
	for i = #state.orders, 1, -1 do
		if state.orders[i].regimentId == r.id then
			table.remove(state.orders, i) -- orders given to the dead
		end
	end
	table.insert(state.events, { kind = "Respawn", regiment = r.id } :: any)
end

-- A fresh regiment now, whole, at its side's camp (the field camp's Play: a player takes over a bot
-- with a new regiment, so joining never inherits a beaten one). False with no camp.
-- as: the unit type and men of a late joiner's own pick (Jeremy Dec 23); nil keeps the regiment's.
function Respawn.fresh(state: BattleState, r: Regiment, as: As?): boolean
	local camp = Respawn.camp(state, r)
	if camp == nil then
		return false
	end
	forget(state, r.id)
	comeBack(state, r, camp, as)
	return true
end

-- One more man for r, in its first empty place, coming up from behind it.
local function join(state: BattleState, r: Regiment): boolean
	for slot = 1, r.startingStrength do
		if not r.alive[slot] then
			r.alive[slot] = true
			r.strength += 1
			local q = RegimentSim.layout(r)[slot]
			local men = r.men
			if men and q then
				local x, z = RegimentSim.toWorld(r, q.x, q.z + Respawn.REFILL.behind)
				if state.steer then
					x, z = Steer.freeNear(state.steer, x, z)
				end
				men[slot] = Locomotion.new(x, z, r.facing, r.role == "Cavalry")
			end
			return true
		end
	end
	return false
end

--[[
	Every tick for a regiment that may get fresh men (spots: its camps; Campaign/Scenario adds places, with
	a `near` of their own). r.refillAt is when the next ones join; nil: none are coming.
]]
function Respawn.freshMen(state: BattleState, r: Regiment, spots: { any })
	local rules = Respawn.REFILL
	local open = r.strength > 0
		and r.strength < r.startingStrength
		and r.charge == nil
		and r.brawl == nil
		and not state.inMelee[r.id]
		and r.moraleState ~= "Broken"
		and r.moraleState ~= "Spent"
	if open then
		local cx, cz = RegimentSim.center(r)
		open = false
		for _, spot in spots do
			open = open or RegimentSim.distance(cx, cz, spot.x, spot.z) <= (spot.near or state.spawnZone or rules.near)
		end
	end
	if not open then
		r.refillAt = nil
	elseif r.refillAt == nil then
		r.refillAt = state.time + rules.every
	elseif state.time >= r.refillAt then
		r.refillAt += rules.every
		for _ = 1, math.max(1, math.floor(rules.share * r.startingStrength + 0.5)) do
			join(state, r)
		end
		table.insert(state.events, { kind = "FreshMen", regiment = r.id } :: any)
		if r.strength >= r.startingStrength then
			r.refillAt = nil
		end
	end
end

-- Every tick: note the regiments wiped out, bring back those whose time has come.
function Respawn.step(state: BattleState)
	if state.camps == nil then
		return
	end
	for _, r in state.regiments do
		if state.refill then
			Respawn.freshMen(state, r, (state.camps :: any)[r.side] or {})
		end
		if r.goneAt == nil then
			if r.strength <= 0 then
				-- The colour party goes down with the last soldier: alone it is no regiment, and
				-- nobody aims at it, so waiting for it would leave the regiment out for good.
				for slot = 1, #r.alive do
					if RegimentSim.kill(r, slot) then
						table.insert(
							state.events,
							{ kind = "Death", regiment = r.id, slot = slot, cause = "melee" } :: any
						)
					end
				end
				r.goneAt = state.time
				forget(state, r.id)
			end
		elseif state.time >= (r.goneAt :: number) + seconds(state) then
			local camp = Objectives.respawnSpot(state, r, Respawn.CAMP_ROOM) or Respawn.camp(state, r)
			if camp then
				comeBack(state, r, camp, if state.respawnAs then state.respawnAs(state, r) else nil)
			end
		end
	end
end

return Respawn
