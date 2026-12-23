--!strict
--[[
	HorsePlan: how the AI general uses its horse. The cavalry list of the AI decision tree
	(docs/ai-decision-tree.md, Dec 23); each second the first line that fits:
	1. In hand to hand 6-10 s: ride out (ai.horse.rideOut) toward the partner and rest. It stays to
	   finish an enemy under finishUnder of our men, or when down to lastMen (AIPolicy's Withdraw,
	   HorsePlan.rideOut).
	2. Stamina under restBelow: rest behind the partner until back to restUntil.
	3. Enemy horse charging our partner or round its flank: counter-charge it with counterShare of
	   its men or more; if not, the partner forms square (p.guardSquare, below).
	4. An opening, by the pair's band (HorsePlan.opening). Always: guns, foot already in hand to hand
	   with our foot, foot in column or on the march within colDistance. Ahead: also a flank or rear
	   of foot worn to wornAhead, foot down to headOnShare of our men head-on, the flank of a fresh
	   line our foot's fire holds in place within pinnedWithin. Even: the same with wornEven.
	   Behind or Swamped: only the "always" ones.
	5. Never a square or a fresh line facing it; prey that forms square in time is left squareLeave s.
	6. Otherwise it waits waitOff off its partner's open flank, at least waitClear from enemy foot
	   (as far back as BACK[2] for that).
	It goes to nodes only with its pair (HoldPlanner decides node trips for the pair): never on its own.
	AIPlanner calls `plan` last, once the foot has its slots; AIPolicy asks `opening`.
	What it reads from the planner (all optional, safe defaults):
	  p.partners[horseId] = footId     the foot regiment this horse works with
	  p.roles[regimentId] = "fire" | "move" | "charge"   what each member of a pair is doing now
	  p.bands[regimentId] = "Ahead" | "Even" | "Behind" | "Swamped"   its pair's Odds band (nil: Even)
	  p.pairTarget[regimentId] = enemy id   the pair's shared target (the horse likes it best)
	What it writes, besides p.slots and p.horse:
	  p.guardSquare[footId] = true    an enemy horse is charging this partner or round its flank and
	                                  our horse can't meet it (too few men, resting, blown): the foot
	                                  list should form square. false: our horse is meeting it, no
	                                  square needed. nil: no such threat. Rebuilt every plan.
	A partner that is down or missing is replaced by the nearest of its own foot (the other pair).
	Deterministic: regiments in id order, no random draws.
]]

local Arcs = require("./Arcs")
local Charge = require("./Charge")
local Grid = require("./Grid")
local Melee = require("./Melee")
local Path = require("./Path")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")
local Stakes = require("./Stakes")
local Visibility = require("./Visibility")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState
type Balance = SimTypes.Balance
type Slot = { x: number, z: number, facing: number }

local HorsePlan = {}

-- What the general remembers of each horse regiment.
export type Memory = {
	resting: boolean, -- back behind the foot until it has its wind
	ward: number?, -- its partner: the foot regiment it works with
	prey: number?, -- riding round to charge this one
	preySince: number,
	waiting: Slot?, -- the waiting place it has
	foughtAt: number, -- last seen in hand to hand
	band: string, -- its pair's Odds band when last planned
	left: { [number]: number }, -- enemies it gave up on (they formed square), until when
}

-- The part of AIPlanner.Planner this uses.
type Planner = {
	side: number,
	slots: { [number]: Slot },
	horse: { [number]: Memory }?,
	partners: { [number]: number }?, -- horse id to the foot regiment it works with
	roles: { [number]: string }?, -- regiment id to "fire", "move" or "charge"
	bands: { [number]: string }?, -- regiment id to its pair's band
	pairTarget: { [number]: number }?, -- regiment id to its pair's shared target
	guardSquare: { [number]: boolean }?, -- written here: partner id to "form square" (see above)
}

-- The cavalry list's numbers when a Balance has no ai.horse (test fixtures): the same as Balance's.
HorsePlan.DEFAULTS = {
	rideOutAfter = { 6, 10 },
	rideOut = 130,
	finishUnder = 0.35,
	lastMen = 8,
	restBelow = 65,
	restUntil = 95,
	counterShare = 0.6,
	colDistance = 90,
	wornAhead = 0.7,
	wornEven = 0.6,
	headOnShare = 0.5,
	pinnedWithin = 120,
	squareLeave = 40,
	waitOff = 60,
	waitClear = 190,
}

-- How close it keeps to its partner (studs, from the partner's nearest end; out is ai.horse.waitOff).
HorsePlan.BACK = { 30, 150 } -- this far back: as near as is clear of enemy muskets, never farther
HorsePlan.STRAYS = 170 -- a place this far from the partner's end is no place to keep
HorsePlan.REACH = 200 -- it strikes enemies this near its partner, and no others

-- The partner it last planned with, if any.
function HorsePlan.wardOf(p: Planner, r: Regiment): number?
	local m = if p.horse then p.horse[r.id] else nil
	return if m then m.ward else nil
end

-- The cavalry list's numbers.
function HorsePlan.tune(balance: Balance): typeof(HorsePlan.DEFAULTS)
	local ai = balance.ai :: any
	return (ai and ai.horse) or HorsePlan.DEFAULTS
end

-- Its pair's Odds band: the planner's (its own, else its partner's), else Even.
function HorsePlan.band(p: Planner, r: Regiment, wardId: number?): string
	local bands = p.bands
	local b = if bands then bands[r.id] or (if wardId then bands[wardId] else nil) else nil
	return b or "Even"
end

local function isFoot(r: Regiment): boolean
	return r.role == "Line" or r.role == "Light"
end

local function active(r: Regiment): boolean
	return r.strength > 0 and r.moraleState ~= "Spent"
end

local function apart(a: Regiment, b: Regiment): number
	local ax, az = RegimentSim.center(a)
	local bx, bz = RegimentSim.center(b)
	return RegimentSim.distance(ax, az, bx, bz)
end

-- Is this enemy horse after our foot: charging it, in among it, or close off its flank?
local function threatens(e: Regiment, friends: { Regiment }, balance: Balance): boolean
	local c = balance.charge
	for _, f in friends do
		if isFoot(f) and active(f) then
			if (e.charge and e.charge.targetId == f.id) or (e.brawl ~= nil and e.brawl == f.brawl) then
				return true
			end
			if f.formation ~= "Square" and apart(e, f) <= c.horseGuards + 100 then
				local near = Charge.gap(e, f)
				if near <= c.horseGuards and Arcs.band(f, e.x, e.z, balance) ~= "Front" then
					return true
				end
			end
		end
	end
	return false
end

-- Is this enemy foot held where it faces by ours, close in front of it? Then it can't turn to horse on
-- its flank without showing the flank to our muskets.
local function pinned(e: Regiment, friends: { Regiment }, balance: Balance): boolean
	for _, f in friends do
		-- (Our foot must be shooting at it: Dec 23, the cavalry list's "our partner's fire holds it".)
		local firing = f.targetId == e.id and not f.holdFire
		if isFoot(f) and active(f) and firing and apart(f, e) <= balance.weapons[e.weapon].effectiveRange + 20 then
			local cx, cz = RegimentSim.center(f)
			if Arcs.band(e, cx, cz, balance) == "Front" then
				return true
			end
		end
	end
	return false
end

-- The wind it wants before it goes looking for a fight. The last handful of a regiment don't save
-- themselves: they go in at any opening (and the regiment comes back whole).
local function windToCharge(r: Regiment, balance: Balance): number
	local t = HorsePlan.tune(balance)
	return if r.strength <= t.lastMen then balance.stamina.minRun else t.restBelow
end

--[[
	What horse r would gain by charging e now, wherever it stands: 0 for nothing, else how good the
	opening is. `friends` are the regiments of r's side; `band` its pair's Odds band (nil: Even).
	(`post`, where r is posted, is no longer used: it meets enemy horse only to guard our foot.)
]]
function HorsePlan.opening(
	r: Regiment,
	e: Regiment,
	friends: { Regiment },
	_post: Slot?,
	now: number,
	balance: Balance,
	band: string?
): number
	local c = balance.charge
	local t = HorsePlan.tune(balance)
	if not active(e) or e.formation == "Square" or Stakes.between(e, r.x, r.z) ~= nil then
		return 0
	end
	if now - (r.chargeStartedAt or -math.huge) < c.cooldown then
		return 0 -- (the charge would be refused, and it would sit there asking)
	end
	if e.role == "Cavalry" then
		-- 3. Horse meets horse only to keep it off our foot, with counterShare of its men or more,
		-- and not a handful of men or horse resting (then our foot squares: p.guardSquare). That is
		-- how both ended at 10 and 5 men (Dec 22).
		if
			r.strength <= t.lastMen
			or r.stamina < windToCharge(r, balance)
			or r.strength < t.counterShare * e.strength
			or not threatens(e, friends, balance)
		then
			return 0
		end
		return 1.1
	end
	if now - (r.chargeStartedAt or -math.huge) < c.horseBetween then
		return 0
	end
	-- 2. For the rest it wants wind for the charge and to ride out again.
	if r.stamina < windToCharge(r, balance) then
		return 0
	end
	-- 4. Always: guns, foot in hand to hand with ours, foot on the march close.
	if e.role == "Artillery" then
		return 1.1 -- guns can't stand a charge from any side
	end
	local gap = Charge.gap(r, e)
	if e.formingTo == "Square" and (e.formingUntil or 0) - now < gap / c.cavalrySpeed + 0.5 then
		return 0 -- the square would be ready first
	end
	if e.brawl ~= nil then
		-- Pinned by our own foot: the best moment there is, unless our foot has all but won.
		for _, f in friends do
			if f.brawl == e.brawl and e.strength < 0.25 * f.strength then
				return 0
			end
		end
		return 1.2
	end
	if (e.formation == "Column" or e.marching) and gap <= t.colDistance then
		return 1.1 -- on the march, and too near to halt and form up for it (it doesn't ride across for one)
	end
	band = band or "Even"
	if band ~= "Ahead" and band ~= "Even" then
		return 0 -- Behind or Swamped: only those
	end
	local shaken = e.moraleState == "Shaken" or e.moraleState == "Broken"
	local arc = Arcs.band(e, r.x, r.z, balance)
	local worn = if band == "Ahead" then t.wornAhead else t.wornEven
	if arc ~= "Front" then
		if shaken or e.strength <= worn * e.startingStrength then
			return if shaken then 1.2 else 1.15 -- the muskets opened the door, the horse goes through it
		elseif gap <= t.pinnedWithin and pinned(e, friends, balance) then
			return 1.0 -- a fresh line held in place by our foot's fire: pin and hit
		end
	elseif shaken then
		return 0 -- never into a shaken line's volleys head-on
	end
	if e.strength <= t.headOnShare * r.strength then
		return 1.05 -- too few muskets left to stop it
	end
	return 0 -- 5. a formed line that faces us: no
end

-- Can it charge, and is the opening still there? (The order takes up to 1.5 s to arrive: a column
-- has halted by then.)
function HorsePlan.still(state: BattleState, r: Regiment, targetId: number?, band: string?): boolean
	local friends: { Regiment } = {}
	local target: Regiment? = nil
	for _, o in state.regiments do
		if o.id == targetId then
			target = o
		elseif o.side == r.side and active(o) then
			table.insert(friends, o)
		end
	end
	if target == nil or not Charge.check(state, r, target) then
		return false
	end
	return HorsePlan.opening(r, target, friends, nil, state.time, state.balance, band) > 0
end

-- (x, z), or the nearest spot toward (tx, tz) that horse can stand on.
local function passable(state: BattleState, x: number, z: number, tx: number, tz: number): (number, number)
	local grid = state.grid :: Grid.Grid?
	if grid == nil then
		return x, z
	end
	for k = 0, 10 do
		local px, pz = x + (tx - x) * k / 10, z + (tz - z) * k / 10
		if Path.passableAt(grid, px, pz, state.balance) then
			return px, pz
		end
	end
	return x, z
end

-- How far the nearest of the enemy's foot is from a spot (`but` and foot in hand to hand don't count).
local function musketsFrom(enemies: { Regiment }, x: number, z: number, but: Regiment?): number
	local best = math.huge
	for _, e in enemies do
		if isFoot(e) and e ~= but and e.brawl == nil then
			local cx, cz = RegimentSim.center(e)
			best = math.min(best, RegimentSim.distance(cx, cz, x, z))
		end
	end
	return best
end

local function nearestFoot(list: { Regiment }, to: Regiment): (Regiment?, number)
	local best: Regiment? = nil
	local bestD = math.huge
	for _, e in list do
		if isFoot(e) then
			local d = apart(e, to)
			if d < bestD then
				best, bestD = e, d
			end
		end
	end
	return best, bestD
end

--[[
	Its place beside its partner `f`, facing `h` (toward the enemy): off the end of f's line on the
	side `side` (1 right, -1 left), `beside` out and between BACK[1] and BACK[2] back, the nearest of
	those at least `clear` studs from all enemy foot (`enemies`). Pure: no grid.
]]
function HorsePlan.place(
	f: Regiment,
	h: number,
	side: number,
	enemies: { Regiment },
	clear: number,
	beside: number?
): Slot
	local wx, wz = RegimentSim.center(f)
	local fx, fz = RegimentSim.forward(h)
	local rx, rz = RegimentSim.right(h)
	local out = Visibility.footprint(f).halfWidth + (beside or HorsePlan.DEFAULTS.waitOff)
	local lo, hi = HorsePlan.BACK[1], HorsePlan.BACK[2]
	local best: Slot? = nil
	for back = lo, hi, 10 do
		local x, z = wx + rx * side * out - fx * back, wz + rz * side * out - fz * back
		best = { x = x, z = z, facing = h }
		if musketsFrom(enemies, x, z) >= clear then
			break
		end
	end
	return best :: Slot
end

-- The open side of its partner: away from the rest of our foot, else the side the horse is on.
function HorsePlan.openSide(f: Regiment, h: number, r: Regiment, friends: { Regiment }): number
	local wx, wz = RegimentSim.center(f)
	local rx, rz = RegimentSim.right(h)
	local lean = 0
	for _, o in friends do
		if o ~= f and isFoot(o) and active(o) and apart(o, f) <= 400 then
			local ox, oz = RegimentSim.center(o)
			lean += (ox - wx) * rx + (oz - wz) * rz
		end
	end
	if math.abs(lean) > 1 then
		return if lean > 0 then -1 else 1
	end
	return if (r.x - wx) * rx + (r.z - wz) * rz >= 0 then 1 else -1
end

-- Is this enemy one for its partner's fight: near the partner, or coming at it?
function HorsePlan.near(e: Regiment, f: Regiment): boolean
	return apart(e, f) <= HorsePlan.REACH
		or e.targetId == f.id
		or (e.charge ~= nil and e.charge.targetId == f.id)
		or (e.brawl ~= nil and e.brawl == f.brawl)
end

-- Its partner: the caller's, else the one it had, else the nearest of its own foot.
local function partnerOf(p: Planner, m: Memory, r: Regiment, friends: { Regiment }): Regiment?
	local want = if p.partners then p.partners[r.id] else nil
	want = want or m.ward
	local nearest: Regiment? = nil
	for _, f in friends do
		if isFoot(f) and active(f) then
			if f.id == want then
				return f
			end
			if nearest == nil or apart(f, r) < apart(nearest, r) then
				nearest = f
			end
		end
	end
	return nearest
end

-- The waiting place beside its partner, facing the enemy foot nearest that one. Resting: as far
-- back as it goes (behind the partner, out of everybody's way).
local function wait(
	r: Regiment,
	ward: Regiment,
	friends: { Regiment },
	enemies: { Regiment },
	balance: Balance,
	resting: boolean
): Slot
	local wx, wz = RegimentSim.center(ward)
	local enemy = nearestFoot(enemies, ward) or enemies[1]
	local h = ward.facing
	if enemy and apart(enemy, ward) <= 600 then
		local ex, ez = RegimentSim.center(enemy)
		h = RegimentSim.headingTo(wx, wz, ex, ez)
	end
	local t = HorsePlan.tune(balance)
	local clear = if resting then math.huge else t.waitClear
	return HorsePlan.place(ward, h, HorsePlan.openSide(ward, h, r, friends), enemies, clear, t.waitOff)
end

-- Where it rides to be in reach of its prey: off the open flank, or straight up to it when the
-- way it faces doesn't matter (it is fighting, marching, worn down, or horse).
local function approach(state: BattleState, r: Regiment, e: Regiment, round: boolean): Slot
	local c = state.balance.charge
	local ex, ez = RegimentSim.center(e)
	local x, z
	if round then
		local rx, rz = RegimentSim.right(e.facing)
		local side = if (r.x - ex) * rx + (r.z - ez) * rz >= 0 then 1 else -1
		local d = Visibility.footprint(e).halfWidth + c.horseStrikes
		x, z = ex + rx * side * d, ez + rz * side * d
	else
		local gap, ax, az = Charge.gap(r, e)
		local step = math.max(0, gap - c.horseStrikes)
		local fx, fz = RegimentSim.forward(RegimentSim.headingTo(r.x, r.z, ax, az))
		x, z = r.x + fx * step, r.z + fz * step
	end
	x, z = passable(state, x, z, r.x, r.z)
	return { x = x, z = z, facing = RegimentSim.headingTo(x, z, ex, ez) }
end

-- The enemy worth riding out at now, and where to ride.
local function hunt(
	state: BattleState,
	m: Memory,
	r: Regiment,
	friends: { Regiment },
	enemies: { Regiment },
	ward: Regiment?,
	marching: boolean,
	band: string,
	shared: number?, -- the pair's shared target
	guardOnly: boolean -- resting: only enemy horse coming at its partner
): (Regiment?, Slot?)
	local balance, c = state.balance, state.balance.charge
	local bold = band == "Ahead" or band == "Even"
	local best: Regiment?, bestSlot: Slot? = nil, nil
	local bestScore = 0
	for _, e in enemies do
		local gap = Charge.gap(r, e)
		if gap > c.horseSees or (m.left[e.id] or 0) > state.time then
			continue
		end
		-- Only its partner's fight; on the march, only what comes at the partner.
		if ward and not HorsePlan.near(e, ward) then
			continue
		end
		if ward and marching and not (e.role == "Cavalry" or (e.charge ~= nil and e.charge.targetId == ward.id)) then
			continue
		end
		if guardOnly and e.role ~= "Cavalry" then
			continue
		end
		local s = HorsePlan.opening(r, e, friends, nil, state.time, balance, band)
		local round = false
		if s == 0 and bold and isFoot(e) and e.formation == "Line" and e.formingTo == nil then
			local ready = state.time - (r.chargeStartedAt or -math.huge) >= c.horseBetween
			-- Facing us now, but held by our foot's fire: its flank is there to be ridden round to.
			if ready and r.stamina >= windToCharge(r, balance) and pinned(e, friends, balance) then
				s, round = 1, true
			end
		end
		if s > 0 and e.id == shared then
			s += 0.15 -- fire and ride: the one its partner is shooting
		end
		if s > 0 then
			local slot = approach(state, r, e, round)
			-- Not under another regiment's muskets to get at this one.
			if
				e.role == "Cavalry"
				or musketsFrom(enemies, slot.x, slot.z, e) >= c.horseSafe - (if m.prey == e.id then 20 else 0)
			then
				s += (if m.prey == e.id then 0.2 else 0) - gap / 500
				if s > bestScore then
					best, bestSlot, bestScore = e, slot, s
				end
			end
		end
	end
	return best, bestSlot
end

-- Can r meet enemy horse e that is after its partner? (Rule 3; the same tests as `opening`.)
local function canMeet(r: Regiment, e: Regiment, resting: boolean, now: number, balance: Balance): boolean
	local t = HorsePlan.tune(balance)
	return not resting
		and r.strength > t.lastMen
		and r.stamina >= windToCharge(r, balance)
		and r.strength >= t.counterShare * e.strength
		and now - (r.chargeStartedAt or -math.huge) >= balance.charge.cooldown
end

-- Fills the slots of this side's horse, after everybody else's.
function HorsePlan.plan(p: Planner, state: BattleState)
	local friends: { Regiment }, enemies: { Regiment } = {}, {}
	for _, r in state.regiments do
		if active(r) then
			table.insert(if r.side == p.side then friends else enemies, r)
		end
	end
	local horse = p.horse or {}
	p.horse = horse
	local guard: { [number]: boolean } = {}
	p.guardSquare = guard
	local t = HorsePlan.tune(state.balance)
	local c = state.balance.charge
	for _, r in friends do
		if r.role ~= "Cavalry" then
			continue
		end
		local m = horse[r.id]
		if m == nil then
			local fresh: Memory = {
				resting = false,
				ward = nil,
				prey = nil,
				preySince = 0,
				waiting = nil,
				foughtAt = -math.huge,
				band = "Even",
				left = {},
			}
			horse[r.id] = fresh
			m = fresh
		end
		if r.brawl ~= nil then
			m.foughtAt = state.time
		end
		-- 1-2. Out of a fight, or short of wind: it rests behind its partner until it has it back.
		if r.brawl ~= nil or r.stamina < windToCharge(r, state.balance) then
			m.resting = true -- whatever comes of this fight, it re-forms behind the foot after it
		elseif r.stamina >= t.restUntil or r.strength <= t.lastMen then
			m.resting = false
		end
		local ward = partnerOf(p, m, r, friends)
		local band = HorsePlan.band(p, r, if ward then ward.id else nil)
		m.band = band
		local wardRole = if ward and p.roles then p.roles[ward.id] else nil
		-- 3. Enemy horse after its partner: it meets it, or the partner squares.
		if ward then
			for _, e in enemies do
				if e.role == "Cavalry" and threatens(e, { ward }, state.balance) then
					local meets = canMeet(r, e, m.resting, state.time, state.balance)
					guard[ward.id] = (guard[ward.id] == true) or not meets
				end
			end
		end
		local prey: Regiment?, slot: Slot? = nil, nil
		for _, e in enemies do
			local gone = e.formation == "Square" or e.formingTo == "Square"
			if e.id == m.prey then
				if gone then
					m.left[e.id] = state.time + t.squareLeave -- 5. it formed square in time
				elseif state.time - m.preySince > c.horsePatience then
					m.left[e.id] = state.time + c.horseLeaves
				end
			end
		end
		local shared = if ward and p.pairTarget then p.pairTarget[ward.id] or p.pairTarget[r.id] else nil
		prey, slot = hunt(state, m, r, friends, enemies, ward, wardRole == "move", band, shared, m.resting)
		local id = if prey then prey.id else nil
		if id ~= m.prey then
			if m.prey and id == nil then
				-- The opening closed before it got there: it doesn't turn round for that one again at once.
				m.left[m.prey] = math.max(m.left[m.prey] or 0, state.time + c.horseLeaves / 2)
			end
			m.prey, m.preySince = id, state.time
		end
		local old = m.waiting
		local oldWard = m.ward
		m.waiting = nil
		m.ward = if ward then ward.id else nil
		-- 6. Otherwise it waits off its partner's open flank (and goes to nodes only with it).
		if slot == nil and ward then
			local spot = wait(r, ward, friends, enemies, state.balance, m.resting) :: Slot
			local wx, wz = RegimentSim.center(ward)
			local x, z = passable(state, spot.x, spot.z, wx, wz)
			slot = { x = x, z = z, facing = spot.facing }
			-- It keeps the place it has while that still does: no shuffling after every step of the
			-- foot. But never one that has drifted away from its partner.
			if old and m.ward == oldWard and musketsFrom(enemies, old.x, old.z) >= t.waitClear then
				local shift = RegimentSim.distance(old.x, old.z, x, z)
				local fromWard = RegimentSim.distance(old.x, old.z, wx, wz) - Visibility.footprint(ward).halfWidth
				if shift < c.horseShifts * 0.5 and fromWard <= HorsePlan.STRAYS then
					slot = old
				end
			end
			m.waiting = slot
		end
		p.slots[r.id] = slot or p.slots[r.id]
	end
end

-- Where horse rides out of a fight: straight away from it, bearing toward its partner (`wardId`),
-- else the nearest of its own foot.
function HorsePlan.rideOut(state: BattleState, r: Regiment, wardId: number?): (number, number, number)
	local ex, ez, en = 0, 0, 0
	local home: Regiment? = nil
	local homeD = math.huge
	for _, o in state.regiments do
		if active(o) then
			if
				o.side ~= r.side and ((r.brawl ~= nil and o.brawl == r.brawl) or Melee.inContact(o, r, state.balance))
			then
				local cx, cz = RegimentSim.center(o)
				ex, ez, en = ex + cx, ez + cz, en + 1
			elseif o.side == r.side and isFoot(o) and o.brawl == nil and (o.id == wardId or apart(o, r) < homeD) then
				home, homeD = o, if o.id == wardId then -math.huge else apart(o, r)
			end
		end
	end
	local away = if en > 0 then RegimentSim.headingTo(ex / en, ez / en, r.x, r.z) else r.facing + math.pi
	if home then
		local hx, hz = RegimentSim.center(home)
		local fx, fz = RegimentSim.forward(home.facing)
		local toward = RegimentSim.headingTo(r.x, r.z, hx - fx * 60, hz - fz * 60)
		-- (Not back through the men it is leaving: Orders holds a move that goes toward them.)
		away += math.clamp(RegimentSim.angleDiff(toward, away), -math.rad(70), math.rad(70))
	end
	local fx, fz = RegimentSim.forward(away)
	local back = HorsePlan.tune(state.balance).rideOut
	local x, z = passable(state, r.x + fx * back, r.z + fz * back, r.x, r.z)
	return x, z, away + math.pi
end

-- Walk or run: it runs to get at its prey, and out of a fight; on a long ride it keeps enough wind
-- to charge at the end of it.
function HorsePlan.wantsRun(p: Planner, state: BattleState, r: Regiment, slot: Slot?): boolean
	if r.lockedSince ~= nil then
		return r.running -- an order now would only be held until the fight is over
	elseif r.move == nil or r.charge ~= nil then
		return false
	end
	local s = state.balance.stamina
	local m = if p.horse then p.horse[r.id] else nil
	if m and m.resting then
		-- At the run out of the fight, then at the walk: that is where its wind comes back.
		return state.time - m.foughtAt < 8 and (r.running or r.stamina >= s.minRun)
	end
	local keep = HorsePlan.tune(state.balance).restBelow + (if r.running then 5 else 15)
	if m and m.prey then
		return r.stamina >= keep
	end
	local far = slot ~= nil and RegimentSim.distance(r.x, r.z, slot.x, slot.z) > s.aiRunBeyond
	return far and r.stamina >= keep
end

return HorsePlan
