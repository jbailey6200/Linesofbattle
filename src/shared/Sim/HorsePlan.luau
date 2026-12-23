--!strict
--[[
	HorsePlan: how the AI general uses its horse (Jeremy Dec 22: "everyone charges a ton"). Until
	then the two horse regiments rode at each other on sight, eight times a match, and hardly ever
	touched the foot. Now horse is a threat that waits:
	- It works with one foot regiment, its partner (the player's too): it rides close off that one's
	  open flank, a little back (HorsePlan.place), and never idles out on its own. The partner fires,
	  the horse charges: it strikes the enemy its partner is wearing down or holding, or one that
	  turns on its partner (HorsePlan.near). With its partner it may run ahead to the node they are
	  both going to, when no enemy foot is there; never to a node on its own.
	  Dec 22 (Studio: both horse waited 170-300 studs out on a flank for four minutes, then fought
	  each other down to 10 and 5 men).
	- It rides out when there is an opening (HorsePlan.opening): foot already in hand to hand with
	  ours, a flank left open by facing our foot, foot on the march or in column, a regiment worn
	  down, guns. If the prey forms square in time, it goes back and leaves that one alone a while.
	- It meets enemy horse only when that charges our foot, fights it, or works round its flank; or
	  when it comes at the horse's own post and the horse clearly outnumbers it. It never goes
	  looking for it, and a handful of men, or blown horse, leaves horse alone.
	- A few seconds of hand to hand and it rides out again, winning or losing (AIPolicy's Withdraw),
	  back behind its foot, and rests there until it has its wind back.
	AIPlanner calls `plan` last, once the foot has its slots; AIPolicy asks `opening`.
	Who its partner is and what that pair is doing come from the caller, in the planner (all optional):
	  p.partners[horseId] = footId     the foot regiment this horse works with
	  p.roles[regimentId] = "fire" | "move" | "charge"   what each member of a pair is doing now
	A partner that is down or missing is replaced by the nearest of its own foot (the other pair).
	Deterministic: regiments in id order, no random draws.
]]

local Arcs = require("./Arcs")
local Charge = require("./Charge")
local Grid = require("./Grid")
local Melee = require("./Melee")
local Objectives = require("./Objectives")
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
	left: { [number]: number }, -- enemies it gave up on (they formed square), until when
}

-- The part of AIPlanner.Planner this uses.
type Planner = {
	side: number,
	slots: { [number]: Slot },
	nodes: { [number]: number }?, -- each regiment's objective node, 0 for none (HoldPlanner)
	horse: { [number]: Memory }?,
	partners: { [number]: number }?, -- horse id to the foot regiment it works with
	roles: { [number]: string }?, -- regiment id to "fire", "move" or "charge"
}

-- How close it keeps to its partner (studs, from the partner's nearest end).
HorsePlan.BESIDE = 30 -- off the end of the partner's line
HorsePlan.BACK = { 30, 100 } -- ... and this far back: as near as is safe from enemy muskets, never farther
HorsePlan.STRAYS = 110 -- a place this far from the partner's end is no place to keep
HorsePlan.REACH = 200 -- it strikes enemies this near its partner, and no others
HorsePlan.NODE = 220 -- it runs ahead to its pair's node only when the partner is this near it
HorsePlan.SIDE = 280 -- ... or to another empty node this near its partner
HorsePlan.LOSING = 380 -- ... this near when its side is behind on points
HorsePlan.OUTWEIGHS = 1.4 -- horse that is no threat to our foot is met only with this many times its men
HorsePlan.MEETS = 0.8 -- ... and horse after our foot with this share of its men or more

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
		if isFoot(f) and active(f) and apart(f, e) <= balance.weapons[e.weapon].effectiveRange + 20 then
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
	return if r.strength <= balance.charge.horseRemnant
		then balance.stamina.minRun
		else balance.stamina.horse.aiChargeAbove
end

--[[
	What horse r would gain by charging e now, wherever it stands: 0 for nothing, else how good the
	opening is. `friends` are the regiments of r's side; `post` is where r is posted.
]]
function HorsePlan.opening(
	r: Regiment,
	e: Regiment,
	friends: { Regiment },
	post: Slot?,
	now: number,
	balance: Balance
): number
	local c = balance.charge
	if not active(e) or e.formation == "Square" or Stakes.between(e, r.x, r.z) ~= nil then
		return 0
	end
	if now - (r.chargeStartedAt or -math.huge) < c.cooldown then
		return 0 -- (the charge would be refused, and it would sit there asking)
	end
	if e.role == "Cavalry" then
		-- Horse meets horse only to keep it off our foot, or off its own post when clearly the
		-- stronger. Never with a handful of men or blown horse: that is how both ended at 10 and 5.
		if
			r.strength < c.horseOdds * e.strength
			or r.strength <= c.horseRemnant
			or r.stamina < balance.stamina.minRun
		then
			return 0
		end
		if threatens(e, friends, balance) then
			return if r.strength >= HorsePlan.MEETS * e.strength then 1.1 else 0
		end
		local atPost = post ~= nil
			and RegimentSim.distance(r.x, r.z, post.x, post.z) <= 40
			and RegimentSim.distance(e.x, e.z, post.x, post.z) <= c.horsePost
		return if atPost and r.strength >= HorsePlan.OUTWEIGHS * e.strength then 1.05 else 0
	end
	if now - (r.chargeStartedAt or -math.huge) < c.horseBetween then
		return 0
	end
	-- For the rest it wants wind for the charge and to ride out again.
	if r.stamina < windToCharge(r, balance) then
		return 0
	end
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
	local shaken = e.moraleState == "Shaken" or e.moraleState == "Broken"
	local band = Arcs.band(e, r.x, r.z, balance)
	-- (Fresh foot is left to the muskets first: they open the door, the horse goes through it.)
	local bled = shaken or e.strength <= c.horseBled * e.startingStrength
	if bled and (band == "Rear" or (band == "Flank" and (shaken or e.marching or pinned(e, friends, balance)))) then
		return if shaken then 1.2 else 1.15
	elseif band == "Front" and shaken then
		return 0 -- never into a shaken line's volleys head-on
	elseif (e.formation == "Column" or e.marching) and gap <= c.horseStrikes + 10 then
		return 1.1 -- on the march, and too near to halt and form up for it (it doesn't ride across for one)
	elseif e.strength <= c.horseWorn * r.strength then
		return 1.05 -- too few muskets left to stop it
	end
	return 0 -- a formed line that faces us, or can turn to: no
end

-- Can it charge, and is the opening still there? (The order takes up to 1.5 s to arrive: a column
-- has halted by then.)
function HorsePlan.still(state: BattleState, r: Regiment, targetId: number?): boolean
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
	return HorsePlan.opening(r, target, friends, { x = r.x, z = r.z, facing = 0 }, state.time, state.balance) > 0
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
	side `side` (1 right, -1 left), BESIDE out and between BACK[1] and BACK[2] back, the nearest of
	those no enemy foot (`enemies`) reaches with its muskets (`clear` studs). Pure: no grid.
]]
function HorsePlan.place(f: Regiment, h: number, side: number, enemies: { Regiment }, clear: number): Slot
	local wx, wz = RegimentSim.center(f)
	local fx, fz = RegimentSim.forward(h)
	local rx, rz = RegimentSim.right(h)
	local out = Visibility.footprint(f).halfWidth + HorsePlan.BESIDE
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

-- The waiting place beside its partner, facing the enemy foot nearest that one.
local function wait(r: Regiment, ward: Regiment, friends: { Regiment }, enemies: { Regiment }, balance: Balance): Slot
	local wx, wz = RegimentSim.center(ward)
	local enemy = nearestFoot(enemies, ward) or enemies[1]
	local h = ward.facing
	if enemy and apart(enemy, ward) <= 600 then
		local ex, ez = RegimentSim.center(enemy)
		h = RegimentSim.headingTo(wx, wz, ex, ez)
	end
	return HorsePlan.place(ward, h, HorsePlan.openSide(ward, h, r, friends), enemies, balance.charge.horseClear)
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
	marching: boolean
): (Regiment?, Slot?)
	local balance, c = state.balance, state.balance.charge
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
		local s = HorsePlan.opening(r, e, friends, nil, state.time, balance)
		local round = false
		if s == 0 and isFoot(e) and e.formation == "Line" and e.formingTo == nil then
			local ready = e.strength <= c.horseBled * e.startingStrength
				and state.time - (r.chargeStartedAt or -math.huge) >= c.horseBetween
			-- Facing us now, but busy with our foot: its flank is there to be ridden round to.
			if ready and r.stamina >= windToCharge(r, balance) and pinned(e, friends, balance) then
				s, round = 1, true
			end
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

-- An empty node the horse may run to and take, near its partner: the node its pair is going to
-- (NODE studs from the partner), else any other (SIDE studs; LOSING when its side is behind on
-- points). Not ours yet, no enemy foot near it, nor enemy horse nearer than ours. Its middle, or nil.
function HorsePlan.nodeFor(
	state: BattleState,
	r: Regiment,
	pairNode: number?,
	enemies: { Regiment },
	ward: Regiment
): (number?, number?)
	local hold = state.hold
	if hold == nil then
		return nil, nil
	end
	local wx, wz = RegimentSim.center(ward)
	local behind = hold.points[r.side] < hold.points[3 - r.side]
	local bestX: number?, bestZ: number?, bestD = nil, nil, math.huge
	for _, n in hold.nodes do
		local fromWard = RegimentSim.distance(wx, wz, n.x, n.z)
		local reach = if n.id == pairNode then HorsePlan.NODE elseif behind then HorsePlan.LOSING else HorsePlan.SIDE
		if fromWard > reach or fromWard >= bestD then
			continue
		end
		if Objectives.holder(n) == r.side and n.up >= 1 then
			continue -- ours already: back to the partner's flank, not sitting out there
		end
		local own = RegimentSim.distance(r.x, r.z, n.x, n.z)
		local open = true
		for _, e in enemies do
			local d = RegimentSim.distance(e.x, e.z, n.x, n.z)
			if d <= state.balance.charge.horseClear and (isFoot(e) or d <= own + 10) then -- (+10: an even race is no race)
				open = false
				break
			end
		end
		if open then
			bestX, bestZ, bestD = n.x, n.z, fromWard
		end
	end
	return bestX, bestZ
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
	local wind = state.balance.stamina.horse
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
				left = {},
			}
			horse[r.id] = fresh
			m = fresh
		end
		if r.brawl ~= nil then
			m.foughtAt = state.time
		end
		if r.brawl ~= nil or r.stamina < windToCharge(r, state.balance) then
			m.resting = true -- whatever comes of this fight, it re-forms behind the foot after it
		elseif r.stamina >= wind.aiRested or r.strength <= state.balance.charge.horseRemnant then
			m.resting = false
		end
		local ward = partnerOf(p, m, r, friends)
		local wardRole = if ward and p.roles then p.roles[ward.id] else nil
		local prey: Regiment?, slot: Slot? = nil, nil
		if not m.resting then
			for _, e in enemies do
				local gone = e.formation == "Square" or e.formingTo == "Square"
				if e.id == m.prey and (gone or state.time - m.preySince > state.balance.charge.horsePatience) then
					m.left[e.id] = state.time + state.balance.charge.horseLeaves
				end
			end
			prey, slot = hunt(state, m, r, friends, enemies, ward, wardRole == "move")
		end
		local id = if prey then prey.id else nil
		if id ~= m.prey then
			if m.prey and id == nil then
				-- The opening closed before it got there: it doesn't turn round for that one again at once.
				m.left[m.prey] = math.max(m.left[m.prey] or 0, state.time + state.balance.charge.horseLeaves / 2)
			end
			m.prey, m.preySince = id, state.time
		end
		local old = m.waiting
		local oldWard = m.ward
		m.waiting = nil
		m.ward = if ward then ward.id else nil
		if slot == nil and ward and not m.resting then
			local nx, nz = HorsePlan.nodeFor(state, r, if p.nodes then p.nodes[ward.id] else nil, enemies, ward)
			if nx and nz then
				slot = { x = nx, z = nz, facing = RegimentSim.headingTo(r.x, r.z, nx, nz) }
			end
		end
		if slot == nil and ward then
			local spot = wait(r, ward, friends, enemies, state.balance) :: Slot
			local wx, wz = RegimentSim.center(ward)
			local x, z = passable(state, spot.x, spot.z, wx, wz)
			slot = { x = x, z = z, facing = spot.facing }
			-- It keeps the place it has while that still does: no shuffling after every step of the
			-- foot. But never one that has drifted away from its partner.
			local c = state.balance.charge
			if old and m.ward == oldWard and musketsFrom(enemies, old.x, old.z) >= c.horseClear then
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

-- Where horse rides out of a fight: straight away from it, bearing toward its own foot.
function HorsePlan.rideOut(state: BattleState, r: Regiment): (number, number, number)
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
			elseif o.side == r.side and isFoot(o) and o.brawl == nil and apart(o, r) < homeD then
				home, homeD = o, apart(o, r)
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
	local back = state.balance.charge.horseRidesOut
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
	local keep = s.horse.aiChargeAbove + (if r.running then 5 else 15)
	if m and m.prey then
		return r.stamina >= keep
	end
	local far = slot ~= nil and RegimentSim.distance(r.x, r.z, slot.x, slot.z) > s.aiRunBeyond
	return far and r.stamina >= keep
end

return HorsePlan
