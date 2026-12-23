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
	   Whatever the band (Jeremy Dec 23), foot only if it can't simply square against it: engaged with
	   our foot (hand to hand, a firefight, pinned), in column or on the march, shaken or disordered, or
	   too near to form square before the horse is on it (HorsePlan.fairPrey). Guns and horse as above.
	5. Never a square or a fresh line facing it; prey that forms square in time is left squareLeave s.
	   After a ride out (a charge over, a fight left, a ride given up) it rests restAfter s at its waiting
	   place by its partner: only enemy horse after its partner, or an opening within restStrike, takes
	   it out again before that.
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
local Disorder = require("./Disorder")
local Grid = require("./Grid")
local Melee = require("./Melee")
local Orders = require("./Orders")
local Path = require("./Path")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")
local Stakes = require("./Stakes")
local Visibility = require("./Visibility")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState
type Balance = SimTypes.Balance
-- (rest and base: a waiting place's, for resting or not, and the front the line gave it)
type Slot = { x: number, z: number, facing: number, rest: boolean?, base: number? }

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
	side: number?, -- the side of its partner it waits on (1 right, -1 left), kept while that stays open
	preyRound: boolean?, -- riding round its prey's flank (not straight at it)
	watch: { id: number, till: number, at: Slot }?, -- a square it keeps in sight from where it reined in
	urgentUntil: number?, -- till then its next order goes at once (a real change: HoldPlanner.urgent)
	newWhy: string?, -- why it took a new waiting place (for tools)
	why: string?, -- what its slot is for now: "prey", "rest", "wait" (a new place), "keep" (for tools)
	restTill: number?, -- after a ride out it rests by its partner till then (rule 5, restAfter)
	inAction: boolean?, -- charging or in hand to hand when last planned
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
	guardDead = 40,
	guardTurnDeg = 40,
	faceReach = 200,
	faceOffDeg = 60,
	rideCommit = 8,
	lead = 150,
	wardSwap = 200,
	watchSquare = 20,
	restAfter = 25,
	restStrike = 120,
	lightCover = 100,
	lightReach = 350,
	lightBetween = 60,
	guardLight = 300,
	guardBetween = 70,
	engagedPrey = false,
}

-- How close it keeps to its partner (studs, from the partner's nearest end; out is ai.horse.waitOff).
HorsePlan.BACK = { 30, 150 } -- this far back: as near as is clear of enemy muskets, never farther
HorsePlan.STRAYS = 170 -- a place this far from the partner's end is no place to keep
HorsePlan.REACH = 200 -- it strikes enemies this near its partner, and no others
HorsePlan.REST_BACK = 90 -- resting, it waits at least this far back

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
			-- Light infantry can't stand a charge from any side: horse riding at it is after it.
			if f.role == "Light" and e.move and e.brawl == nil then
				local gap, mx, mz = Charge.gap(e, f)
				local going = RegimentSim.headingTo(e.x, e.z, e.move.x, e.move.z)
				local at = RegimentSim.headingTo(e.x, e.z, mx, mz)
				if gap <= c.horseSees * 0.8 and math.abs(RegimentSim.angleDiff(going, at)) <= math.rad(35) then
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

--[[
	Is this enemy light covered (Jeremy Dec 23: the horse's first job is enemy light "in the open")?
	Covered: formed enemy line foot (`foes`: the light's own side) within lightCover of it (nearest men),
	or standing between the horse r and it. Then the horse leaves it alone: the line would shoot it down
	or meet it. Pure.
]]
function HorsePlan.covered(r: Regiment, e: Regiment, foes: { Regiment }, balance: Balance): boolean
	local t = HorsePlan.tune(balance)
	local cover = t.lightCover or HorsePlan.DEFAULTS.lightCover
	local ex, ez = RegimentSim.center(e)
	local dx, dz = ex - r.x, ez - r.z
	local long = dx * dx + dz * dz
	for _, o in foes do
		if
			o ~= e
			and o.role == "Line"
			and active(o)
			and o.brawl == nil
			and o.moraleState ~= "Broken"
			and o.formation ~= "Column"
			and not o.marching
		then
			if Charge.gap(o, e) <= cover then
				return true
			end
			local ox, oz = RegimentSim.center(o)
			local k = if long > 0 then ((ox - r.x) * dx + (oz - r.z) * dz) / long else 0
			if k > 0 and k < 1 then
				local px, pz = r.x + dx * k, r.z + dz * k
				if RegimentSim.distance(px, pz, ox, oz) <= Visibility.footprint(o).halfWidth + 20 then
					return true
				end
			end
		end
	end
	return false
end

-- Is this enemy foot engaged with ours: in hand to hand, in a firefight with our foot (shooting at it
-- or shot at by it, in musket range), or held where it faces by our fire?
function HorsePlan.engaged(e: Regiment, friends: { Regiment }, balance: Balance): boolean
	if e.brawl ~= nil then
		return true
	end
	local range = balance.weapons[e.weapon].maxRange
	for _, f in friends do
		if isFoot(f) and active(f) and f.brawl == nil then
			local firing = (f.targetId == e.id and not f.holdFire) or e.targetId == f.id
			if firing and apart(f, e) <= range then
				return true
			end
		end
	end
	return pinned(e, friends, balance)
end

-- The seconds enemy foot needs to stand in square, from what it is doing now (0: in square already).
function HorsePlan.squareSeconds(e: Regiment, now: number): number
	if e.formation == "Square" then
		return 0
	elseif e.formingTo == "Square" then
		return math.max(0, (e.formingUntil or now) - now)
	end
	local discipline = if e.stats then e.stats.discipline else 1
	return Orders.formationSeconds(e.formation, "Square") * (discipline or 1)
end

-- Could this enemy foot be in square before horse r, charging from where it is, reached it?
function HorsePlan.squaresInTime(r: Regiment, e: Regiment, now: number, balance: Balance): boolean
	return HorsePlan.squareSeconds(e, now) <= HorsePlan.reachSeconds(r, e, balance)
end

-- The seconds horse r needs to be on enemy e from where it stands: at the charge (cavalrySpeed) from
-- charge range (cavalryRange), and at the run (movement.speeds.Cavalry) to get within it.
function HorsePlan.reachSeconds(r: Regiment, e: Regiment, balance: Balance): number
	local c = balance.charge
	local gap = Charge.gap(r, e)
	local run = balance.movement.speeds.Cavalry
	return math.max(0, gap - c.cavalryRange) / run + math.min(gap, c.cavalryRange) / c.cavalrySpeed
end

--[[
	The cavalry list's first test for foot (Jeremy Dec 23: the horse rode at a line about once a minute
	and it formed square, again and again): ride at it only if it can't just form square. It is engaged
	with our foot, in column or on the march, shaken or disordered, or too near to square before the
	horse is on it. Foot in square or forming it never is.
]]
function HorsePlan.fairPrey(r: Regiment, e: Regiment, friends: { Regiment }, now: number, balance: Balance): boolean
	if e.formation == "Square" or e.formingTo == "Square" then
		return false
	end
	-- (Dec 23, light infantry: a steady line in a firefight that can square in time is no longer prey,
	-- unless ai.horse.engagedPrey; in hand to hand it can't square.)
	local engaged = if HorsePlan.tune(balance).engagedPrey
		then HorsePlan.engaged(e, friends, balance)
		else e.brawl ~= nil
	return e.formation == "Column"
		or e.marching
		or e.moraleState == "Shaken"
		or e.moraleState == "Broken"
		or Disorder.active(e, now)
		or engaged
		or not HorsePlan.squaresInTime(r, e, now, balance)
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
	band: string?,
	foes: { Regiment }? -- e's side, for whether enemy light is covered (nil: it isn't)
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
	-- 1. Enemy light in the open, not covered by a formed line: the horse's first job (Jeremy Dec 23).
	-- Any band: it can't stand a charge and can't square.
	if e.role == "Light" then
		if
			now - (r.chargeStartedAt or -math.huge) < (t.lightBetween or c.horseBetween)
			or r.stamina < windToCharge(r, balance)
			or e.brawl ~= nil
			or (foes ~= nil and HorsePlan.covered(r, e, foes, balance))
		then
			return 0
		end
		return 1.4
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
	if not HorsePlan.fairPrey(r, e, friends, now, balance) then
		return 0 -- it would only make them form square (Jeremy Dec 23)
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
	local friends: { Regiment }, foes: { Regiment } = {}, {}
	local target: Regiment? = nil
	for _, o in state.regiments do
		if o.id == targetId then
			target = o
		end
		if o.side == r.side and active(o) and o.id ~= targetId then
			table.insert(friends, o)
		elseif o.side ~= r.side and active(o) then
			table.insert(foes, o)
		end
	end
	if target == nil or not Charge.check(state, r, target) then
		return false
	end
	return HorsePlan.opening(r, target, friends, nil, state.time, state.balance, band, foes) > 0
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
	beside: number?,
	at: { x: number, z: number }?, -- where the partner will stand (default: where it stands)
	low: number? -- at least this far back (default BACK[1])
): Slot
	local wx, wz = RegimentSim.center(f)
	if at then
		wx, wz = at.x, at.z
	end
	local fx, fz = RegimentSim.forward(h)
	local rx, rz = RegimentSim.right(h)
	local out = Visibility.footprint(f).halfWidth + (beside or HorsePlan.DEFAULTS.waitOff)
	local lo, hi = low or HorsePlan.BACK[1], HorsePlan.BACK[2]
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

-- The open side of its partner: away from the rest of our foot, else the side the horse is on. Also
-- whether the rest of our foot says so (not just where the horse happens to be).
function HorsePlan.openSide(f: Regiment, h: number, r: Regiment, friends: { Regiment }): (number, boolean)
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
		return (if lean > 0 then -1 else 1), math.abs(lean) > 30
	end
	return (if (r.x - wx) * rx + (r.z - wz) * rz >= 0 then 1 else -1), false
end

-- Is this enemy one for its partner's fight: near the partner, or coming at it?
function HorsePlan.near(e: Regiment, f: Regiment): boolean
	return apart(e, f) <= HorsePlan.REACH
		or e.targetId == f.id
		or (e.charge ~= nil and e.charge.targetId == f.id)
		or (e.brawl ~= nil and e.brawl == f.brawl)
end

-- Its partner: the caller's, else the one it had, else the nearest of its own foot.
-- One coming back from the camp takes it back only once within wardSwap of the one it guards: the
-- horse doesn't leave the fight to ride to the camp and back.
local function partnerOf(p: Planner, m: Memory, r: Regiment, friends: { Regiment }, balance: Balance): Regiment?
	local want = if p.partners then p.partners[r.id] else nil
	want = want or m.ward
	local nearest: Regiment?, wanted: Regiment?, had: Regiment? = nil, nil, nil
	for _, f in friends do
		if isFoot(f) and active(f) then
			if f.id == want then
				wanted = f
			end
			if f.id == m.ward then
				had = f
			end
			if nearest == nil or apart(f, r) < apart(nearest, r) then
				nearest = f
			end
		end
	end
	if wanted and had and wanted ~= had and apart(wanted, had) > HorsePlan.tune(balance).wardSwap then
		return had
	end
	return wanted or nearest
end

--[[
	Where its partner will stand, and which way: where it was sent (its march's end, facing as it was
	told to face, else the way it goes), or `lead` studs along its way there when that is far; standing,
	where it stands, facing its front. (Dec 23: from the planner's slots, which move every second, and
	from the enemy's every step, the waiting place slid and swung all the time.)
]]
function HorsePlan.wardAt(ward: Regiment, lead: number): (number, number, number)
	local wx, wz = RegimentSim.center(ward)
	local mv = ward.move
	if mv and ward.charge == nil then
		local d = RegimentSim.distance(wx, wz, mv.x, mv.z)
		local h = mv.facing or RegimentSim.headingTo(wx, wz, mv.x, mv.z)
		if d <= lead then
			return mv.x, mv.z, h
		end
		local k = lead / d
		return wx + (mv.x - wx) * k, wz + (mv.z - wz) * k, h
	end
	return wx, wz, ward.facing
end

-- The waiting place beside where its partner will stand, facing as it will. Resting: as far back as
-- it goes (behind the partner, out of everybody's way). It keeps to the side it waits on while that
-- is open (the rest of our foot doesn't stand there).
local function wait(
	p: Planner,
	m: Memory,
	r: Regiment,
	ward: Regiment,
	friends: { Regiment },
	enemies: { Regiment },
	balance: Balance,
	resting: boolean
): Slot
	local t = HorsePlan.tune(balance)
	local x, z, h = HorsePlan.wardAt(ward, t.lead)
	local clear = t.waitClear
	local low = if resting then HorsePlan.REST_BACK else nil
	local side = HorsePlan.openSide(ward, h, r, friends)
	if m.side and m.ward == ward.id and side ~= m.side then
		-- It keeps to its side unless the rest of our foot stands there now (it would be in their way).
		local there = HorsePlan.place(ward, h, m.side :: number, enemies, clear, t.waitOff, { x = x, z = z }, low)
		local blocked = false
		for _, o in friends do
			if o ~= ward and isFoot(o) and active(o) then
				local ox, oz = RegimentSim.center(o)
				blocked = blocked
					or RegimentSim.distance(ox, oz, there.x, there.z) <= Visibility.footprint(o).halfWidth + 40
			end
		end
		if not blocked then
			side = m.side :: number
		end
	end
	m.side = side
	return HorsePlan.place(ward, h, side, enemies, clear, t.waitOff, { x = x, z = z }, low)
end

-- Has enemy foot come so near its waiting place (`oldClear` studs off) that it should go to the new
-- one (`newClear`)? Only within effective musket range and a good bit (40 studs) safer there.
function HorsePlan.underMuskets(oldClear: number, newClear: number, balance: Balance): boolean
	local t = HorsePlan.tune(balance)
	return oldClear < t.waitClear - 30 and newClear > oldClear + 40
end

-- Is its partner marching off somewhere (not stepping a little way)?
function HorsePlan.marching(ward: Regiment, lead: number): boolean
	local mv = ward.move
	if mv == nil or ward.charge ~= nil then
		return false
	end
	local wx, wz = RegimentSim.center(ward)
	return RegimentSim.distance(wx, wz, mv.x, mv.z) > lead / 2
end

--[[
	Guard dead zone: does the waiting place it has (`old`) still do, given the one it would pick now
	(`new`)? It stands still while its partner shuffles and turns: the old place is kept while it is
	within guardDead studs and guardTurnDeg of the new one, or else while it is still a fair place by
	its partner: no farther than STRAYS from where the partner will stand (`fromWard`, from the end of
	its line), not out in front of that line (`ahead`, studs forward of it), and no nearer enemy
	muskets than the new one but for a little (`oldClear`, `newClear`: studs to the nearest enemy foot).
	(Dec 23: the place was picked off the partner's front, so every turn of the foot swung the horse
	round it; a quarter turn moved the place over 150 studs.) Pure.
]]
function HorsePlan.keeps(
	old: Slot,
	new: Slot,
	oldClear: number,
	newClear: number,
	fromWard: number,
	ahead: number,
	balance: Balance,
	resting: boolean?,
	marching: boolean?
): boolean
	local t = HorsePlan.tune(balance)
	if fromWard > HorsePlan.STRAYS or HorsePlan.underMuskets(oldClear, newClear, balance) then
		return false
	end
	-- Fallen behind: its partner went forward (toward the enemy) and the new place is guardDead ahead.
	local fx, fz = RegimentSim.forward(new.facing)
	if (new.x - old.x) * fx + (new.z - old.z) * fz > t.guardDead then
		return false
	end
	if resting and ahead > -HorsePlan.BACK[1] - 10 then
		return false -- resting, it goes back behind its partner (a place already behind its line will do)
	end
	local near = RegimentSim.distance(old.x, old.z, new.x, new.z) < t.guardDead
		and math.abs(RegimentSim.angleDiff(old.base or old.facing, new.facing)) < math.rad(t.guardTurnDeg)
	-- (With `marching`, only a place a little off is the same place. plan doesn't use it: following
	-- a march a place at a time was the very churn this is against (48 matches: 4.1 against 3.7 horse
	-- moves a minute); it goes once its place has strayed, to a place `lead` along its partner's way.)
	return near or (ahead <= 20 and not marching)
end

-- A standing horse turns only to an enemy within faceReach that is well off its front; then to the
-- nearest such. Returns the new front, or nil to keep it.
function HorsePlan.turnTo(at: Slot, enemies: { Regiment }, balance: Balance): number?
	local t = HorsePlan.tune(balance)
	local best: number?, bestD = nil, t.faceReach
	for _, e in enemies do
		local ex, ez = RegimentSim.center(e)
		local d = RegimentSim.distance(at.x, at.z, ex, ez)
		if d <= bestD then
			local h = RegimentSim.headingTo(at.x, at.z, ex, ez)
			if math.abs(RegimentSim.angleDiff(h, at.facing)) > math.rad(t.faceOffDeg) then
				best, bestD = h, d
			else
				best, bestD = nil, d -- the nearest is before it: it already faces the danger
			end
		end
	end
	return best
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
	guardOnly: boolean, -- resting: only enemy horse coming at its partner
	near: number? -- resting after a ride out: foot and guns only this near (gap)
): (Regiment?, Slot?, boolean)
	local balance, c = state.balance, state.balance.charge
	local bold = band == "Ahead" or band == "Even"
	local best: Regiment?, bestSlot: Slot? = nil, nil
	local bestScore, bestRound = 0, false
	for _, e in enemies do
		local gap = Charge.gap(r, e)
		if gap > c.horseSees or (m.left[e.id] or 0) > state.time then
			continue
		end
		-- Only its partner's fight (enemy light: within lightReach of it); on the march, only what comes
		-- at the partner.
		local lightPrey = e.role == "Light"
			and ward ~= nil
			and apart(e, ward) <= (HorsePlan.tune(balance).lightReach or 0)
		if ward and not HorsePlan.near(e, ward) and not lightPrey then
			continue
		end
		if ward and marching and not (e.role == "Cavalry" or (e.charge ~= nil and e.charge.targetId == ward.id)) then
			continue
		end
		if guardOnly and e.role ~= "Cavalry" then
			continue
		end
		if near and e.role ~= "Cavalry" and gap > near then
			continue
		end
		local s = HorsePlan.opening(r, e, friends, nil, state.time, balance, band, enemies)
		local round = false
		if
			s == 0
			and bold
			and HorsePlan.tune(balance).engagedPrey
			and isFoot(e)
			and e.formation == "Line"
			and e.formingTo == nil
		then
			local ready = state.time - (r.chargeStartedAt or -math.huge) >= c.horseBetween
			-- Facing us now, but held by our foot's fire: its flank is there to be ridden round to.
			if
				ready
				and r.stamina >= windToCharge(r, balance)
				and pinned(e, friends, balance)
				and Stakes.between(e, r.x, r.z) == nil
			then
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
					best, bestSlot, bestScore, bestRound = e, slot, s, round
				end
			end
		end
	end
	return best, bestSlot, bestRound
end

--[[
	Ride commitment: is a ride begun at `e` still to be carried on, though another target or none
	now looks better? For rideCommit s from its start, while `e` is up, not square nor forming it, in
	sight (horseSees) and not given up on, and the horse is fresh and out of any fight. (A real threat,
	enemy horse after its partner, still cuts in: the caller checks that.)
]]
function HorsePlan.carriesOn(m: Memory, r: Regiment, e: Regiment?, now: number, balance: Balance): boolean
	if e == nil or m.prey ~= e.id or m.resting or r.brawl ~= nil then
		return false
	end
	if now - m.preySince >= HorsePlan.tune(balance).rideCommit then
		return false
	end
	return active(e)
		and e.formation ~= "Square"
		and e.formingTo ~= "Square"
		and (m.left[e.id] or 0) <= now
		and Charge.gap(r, e) <= balance.charge.horseSees
		and r.stamina >= balance.stamina.minRun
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
		-- 5. A charge over or a fight left: it rests by its partner a while before it goes again.
		local inAction = r.brawl ~= nil or r.charge ~= nil
		if m.inAction and not inAction then
			m.restTill = state.time + t.restAfter
		end
		m.inAction = inAction
		-- 1-2. Out of a fight, or short of wind: it rests behind its partner until it has it back.
		if r.brawl ~= nil or r.stamina < windToCharge(r, state.balance) then
			m.resting = true -- whatever comes of this fight, it re-forms behind the foot after it
		elseif r.stamina >= t.restUntil or r.strength <= t.lastMen then
			m.resting = false
		end
		local ward = partnerOf(p, m, r, friends, state.balance)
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
					m.restTill = state.time + t.restAfter
					-- Square trap: it reins in where it is and stays in sight, keeping them in square for
					-- our muskets, rather than turning straight round (if no other enemy foot is near).
					if musketsFrom(enemies, r.x, r.z, e) >= c.horseSafe and Charge.gap(r, e) >= 60 then
						local ex, ez = RegimentSim.center(e)
						m.watch = {
							id = e.id,
							till = state.time + t.watchSquare,
							at = { x = r.x, z = r.z, facing = RegimentSim.headingTo(r.x, r.z, ex, ez) },
						}
						m.urgentUntil = state.time + 2
					end
				elseif state.time - m.preySince > c.horsePatience then
					m.left[e.id] = state.time + c.horseLeaves
				end
			end
		end
		local shared = if ward and p.pairTarget then p.pairTarget[ward.id] or p.pairTarget[r.id] else nil
		local round
		local calm = (m.restTill or -math.huge) > state.time
		prey, slot, round = hunt(
			state,
			m,
			r,
			friends,
			enemies,
			ward,
			wardRole == "move",
			band,
			shared,
			m.resting,
			if calm then t.restStrike else nil
		)
		-- A ride begun is carried on (unless enemy horse is after its partner: that is met at once).
		local guarding = prey ~= nil
			and prey.role == "Cavalry"
			and ward ~= nil
			and threatens(prey, { ward }, state.balance)
		if guarding or (ward and m.ward and ward.id ~= m.ward) then
			m.urgentUntil = state.time + 2 -- enemy horse after its partner, or a new partner: at once
		end
		if m.prey and (prey == nil or prey.id ~= m.prey) and not guarding then
			for _, e in enemies do
				if e.id == m.prey and HorsePlan.carriesOn(m, r, e, state.time, state.balance) then
					prey, round = e, m.preyRound == true
					slot = approach(state, r, e, round)
				end
			end
		end
		m.preyRound = round
		local id = if prey then prey.id else nil
		if id ~= m.prey then
			if m.prey and id == nil then
				-- The opening closed before it got there: it doesn't turn round for that one again at once,
				-- and it rests by its partner a while (5).
				m.left[m.prey] = math.max(m.left[m.prey] or 0, state.time + c.horseLeaves / 2)
				if r.charge == nil then
					m.restTill = math.max(m.restTill or -math.huge, state.time + t.restAfter)
				end
			end
			m.prey, m.preySince = id, state.time
		end
		local old = m.waiting
		local oldWard = m.ward
		-- (Out on a ride it remembers its waiting place, to come back to it if that still does.)
		m.waiting = if slot ~= nil and ward and old and oldWard == ward.id then old else nil
		m.ward = if ward then ward.id else nil
		-- 6. Otherwise it waits off its partner's open flank (and goes to nodes only with it).
		-- Square trap: watching a square, it stays put while the square stands, nobody else's muskets
		-- come near, and its partner is still near.
		local watch = m.watch
		if watch and slot == nil then
			local sq: Regiment? = nil
			for _, e in enemies do
				if e.id == watch.id and (e.formation == "Square" or e.formingTo == "Square") then
					sq = e
				end
			end
			local wx, wz = if ward then HorsePlan.wardAt(ward, t.lead) else watch.at.x, watch.at.z
			if
				sq
				and state.time < watch.till
				and not m.resting
				and musketsFrom(enemies, watch.at.x, watch.at.z, sq) >= c.horseSafe
				and RegimentSim.distance(watch.at.x, watch.at.z, wx, wz) <= 2 * HorsePlan.STRAYS
			then
				slot = watch.at
			else
				m.watch = nil
			end
		end
		-- 2. Guard our light (Jeremy Dec 23): enemy horse near it, ours stands between them, facing it,
		-- and meets it if it rides at the light (opening: threatens).
		local guardSlot: Slot? = nil
		local gl = t.guardLight
		if slot == nil and ward and ward.role == "Light" and not m.resting and gl then
			local foe: Regiment?, foeD = nil, gl
			for _, e in enemies do
				if e.role == "Cavalry" and e.brawl == nil then
					local d = apart(e, ward)
					if d <= foeD then
						foe, foeD = e, d
					end
				end
			end
			if foe then
				local wx, wz = RegimentSim.center(ward)
				local ex, ez = RegimentSim.center(foe)
				local h = RegimentSim.headingTo(wx, wz, ex, ez)
				local fx, fz = RegimentSim.forward(h)
				local out = Visibility.footprint(ward).halfWidth + (t.guardBetween or 70)
				local x, z = passable(state, wx + fx * out, wz + fz * out, wx, wz)
				local g: Slot = { x = x, z = z, facing = h }
				if old and m.why == "guard" and RegimentSim.distance(old.x, old.z, x, z) < t.guardDead then
					g = old -- (it stands while the place moves a little)
				elseif m.why ~= "guard" then
					m.urgentUntil = state.time + 2
				end
				guardSlot, slot = g, g
				m.waiting = g
			end
		end
		if slot == nil and ward then
			local oldSide = m.side
			m.ward = oldWard -- (wait keeps its side only with the same partner)
			local spot = wait(p, m, r, ward, friends, enemies, state.balance, m.resting) :: Slot
			m.ward = ward.id
			local wx, wz = HorsePlan.wardAt(ward, t.lead)
			local x, z = passable(state, spot.x, spot.z, wx, wz)
			slot = { x = x, z = z, facing = spot.facing, base = spot.facing, rest = m.resting }
			-- Guard dead zone: it keeps the place it has while that still does, standing still while
			-- its partner shuffles; it turns only to an enemy coming within its reach.
			m.newWhy = if old == nil
				then "none"
				elseif oldWard ~= ward.id then "ward"
				elseif oldSide ~= m.side then "side"
				else "moved"
			if old and oldWard == ward.id and oldSide == m.side then
				local fromWard = RegimentSim.distance(old.x, old.z, wx, wz) - Visibility.footprint(ward).halfWidth
				local oldClear = musketsFrom(enemies, old.x, old.z)
				local newClear = musketsFrom(enemies, x, z)
				local fx, fz = RegimentSim.forward(spot.facing)
				local ahead = (old.x - wx) * fx + (old.z - wz) * fz
				m.newWhy = if fromWard > HorsePlan.STRAYS
					then "strays"
					elseif HorsePlan.underMuskets(oldClear, newClear, state.balance) then "clear"
					elseif m.resting and ahead > -HorsePlan.BACK[1] - 10 then "rest"
					elseif (x - old.x) * fx + (z - old.z) * fz > t.guardDead then "behind"
					else "ahead"
				if
					HorsePlan.keeps(old, slot :: Slot, oldClear, newClear, fromWard, ahead, state.balance, m.resting)
				then
					slot = old
					local h = HorsePlan.turnTo(old, enemies, state.balance)
					if h then
						slot = { x = old.x, z = old.z, facing = h, rest = old.rest, base = old.base }
					end
				end
			end
			m.waiting = slot
		end
		m.why = if prey
			then "prey"
			elseif guardSlot and slot == guardSlot then "guard"
			elseif m.watch and slot == m.watch.at then "watch"
			elseif m.waiting == nil then nil
			elseif m.waiting == old then "keep"
			elseif m.resting then "rest"
			else "wait"
		p.slots[r.id] = slot or p.slots[r.id]
	end
end

-- Where horse rides out of a fight: straight away from it, bearing toward its partner (`wardId`),
-- else the nearest of its own foot. Its waiting place (`rest`), if that lies away from the fight and
-- not too far, is where it rides: one ride out, not one out and another back to its place.
function HorsePlan.rideOut(state: BattleState, r: Regiment, wardId: number?, rest: Slot?): (number, number, number)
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
	if rest then
		local d = RegimentSim.distance(r.x, r.z, rest.x, rest.z)
		local toward = RegimentSim.headingTo(r.x, r.z, rest.x, rest.z)
		if
			d >= 60
			and d <= 2.5 * HorsePlan.tune(state.balance).rideOut
			and math.abs(RegimentSim.angleDiff(toward, away)) <= math.rad(70)
		then
			return rest.x, rest.z, rest.facing
		end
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
