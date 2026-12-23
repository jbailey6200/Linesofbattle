--!strict
--[[
	HorsePlan: how the AI general uses its horse (Jeremy Dec 22: "everyone charges a ton"). Until
	then the two horse regiments rode at each other on sight, eight times a match, and hardly ever
	touched the foot. Now horse is a threat that waits:
	- It covers one of its own foot regiments (the player's too): off its end and a little back, out
	  of the enemy foot's muskets. In Take and Hold it still takes a node nobody is near.
	- It rides out when there is an opening (HorsePlan.opening): foot already in hand to hand with
	  ours, a flank left open by facing our foot, foot on the march or in column, a regiment worn
	  down, guns. If the prey forms square in time, it goes back and leaves that one alone a while.
	- It meets enemy horse only when that charges our foot, fights it, works round its flank, or
	  comes at the horse's own post. It never goes looking for it.
	- A few seconds of hand to hand and it rides out again, winning or losing (AIPolicy's Withdraw),
	  back behind its foot, and rests there until it has its wind back.
	AIPlanner and HoldPlanner call `plan` last, once the foot has its slots; AIPolicy asks `opening`.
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
	ward: number?, -- the foot regiment it covers
	prey: number?, -- riding round to charge this one
	preySince: number,
	waiting: Slot?, -- the waiting place it has
	shutUntil: number, -- it leaves the nodes alone until then
	foughtAt: number, -- last seen in hand to hand
	left: { [number]: number }, -- enemies it gave up on (they formed square), until when
}

-- The part of AIPlanner.Planner this uses.
type Planner = {
	side: number,
	slots: { [number]: Slot },
	nodes: { [number]: number }?,
	horse: { [number]: Memory }?,
	partners: { [number]: number }?, -- Take and Hold: horse id -> the foot regiment it pairs with
}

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
		-- Horse meets horse only to keep it off our foot, or off its own post.
		if r.strength < c.horseOdds * e.strength then
			return 0
		end
		if threatens(e, friends, balance) then
			return 1.1
		end
		local atPost = post ~= nil
			and RegimentSim.distance(r.x, r.z, post.x, post.z) <= 40
			and RegimentSim.distance(e.x, e.z, post.x, post.z) <= c.horsePost
		return if atPost then 1.05 else 0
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
	elseif e.formation == "Column" or (e.marching and gap <= c.horseStrikes + 10) then
		return 1.1 -- on the march, and too near to halt and form up for it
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

-- The waiting place: off the end of the foot regiment nearest the enemy (or nearest us), and back
-- until no enemy musket reaches it.
-- In Take and Hold a horse paired with foot (HoldPlanner, p.partners) covers its partner.
local function wait(
	state: BattleState,
	m: Memory,
	r: Regiment,
	friends: { Regiment },
	enemies: { Regiment },
	partner: number?
): Slot?
	local c = state.balance.charge
	local ward: Regiment? = nil
	local bestScore = math.huge
	for _, f in friends do
		if f.id == partner and isFoot(f) then
			ward, bestScore = f, -math.huge
		end
	end
	for _, f in friends do
		if isFoot(f) and active(f) and bestScore > -math.huge then
			local _, d = nearestFoot(enemies, f)
			local score = math.min(d, 600) + 0.7 * apart(f, r) - (if m.ward == f.id then 200 else 0)
			if score < bestScore then
				ward, bestScore = f, score
			end
		end
	end
	if ward == nil then
		m.ward = nil
		return nil
	end
	m.ward = ward.id
	local wx, wz = RegimentSim.center(ward)
	local enemy = nearestFoot(enemies, ward) or enemies[1]
	local h = ward.facing
	if enemy then
		local ex, ez = RegimentSim.center(enemy)
		h = RegimentSim.headingTo(wx, wz, ex, ez)
	end
	local fx, fz = RegimentSim.forward(h)
	local rx, rz = RegimentSim.right(h)
	local side = if (r.x - wx) * rx + (r.z - wz) * rz >= 0 then 1 else -1
	local out = Visibility.footprint(ward).halfWidth + c.horseBeside
	local best: Slot? = nil
	for back = 40, 200, 20 do
		local x, z = passable(state, wx + rx * side * out - fx * back, wz + rz * side * out - fz * back, wx, wz)
		best = { x = x, z = z, facing = h }
		if musketsFrom(enemies, x, z) >= c.horseClear then
			break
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
	enemies: { Regiment }
): (Regiment?, Slot?)
	local balance, c = state.balance, state.balance.charge
	local best: Regiment?, bestSlot: Slot? = nil, nil
	local bestScore = 0
	for _, e in enemies do
		local gap = Charge.gap(r, e)
		if gap > c.horseSees or (m.left[e.id] or 0) > state.time then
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

-- Is the node this horse was sent to still its to take: no enemy foot near, nor horse nearer than it?
local function nodeOpen(
	state: BattleState,
	r: Regiment,
	nodeId: number?,
	enemies: { Regiment },
	resting: boolean
): boolean
	local hold = state.hold
	if hold == nil or nodeId == nil then
		return false
	end
	for _, n in hold.nodes do
		if n.id == nodeId then
			local own = RegimentSim.distance(r.x, r.z, n.x, n.z)
			if own > (if resting then 150 else 450) then
				return false -- it stays by its foot rather than set off across the field, tired horse above all
			end
			for _, e in enemies do
				local d = RegimentSim.distance(e.x, e.z, n.x, n.z)
				if d <= state.balance.charge.horseClear and (isFoot(e) or d <= own) then
					return false
				end
			end
			return true
		end
	end
	return false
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
				shutUntil = 0,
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
		local prey: Regiment?, slot: Slot? = nil, nil
		if not m.resting then
			for _, e in enemies do
				local gone = e.formation == "Square" or e.formingTo == "Square"
				if e.id == m.prey and (gone or state.time - m.preySince > state.balance.charge.horsePatience) then
					m.left[e.id] = state.time + state.balance.charge.horseLeaves
				end
			end
			prey, slot = hunt(state, m, r, friends, enemies)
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
		m.waiting = nil
		if slot == nil and state.time >= m.shutUntil then
			if nodeOpen(state, r, if p.nodes then p.nodes[r.id] else nil, enemies, m.resting) then
				slot = p.slots[r.id]
			else
				m.shutUntil = state.time + 15 -- (not there and back as the enemy comes and goes)
			end
		end
		if slot == nil then
			local ward = m.ward
			slot = wait(state, m, r, friends, enemies, if p.partners then p.partners[r.id] else nil)
			-- It keeps the place it has while that still does: no shuffling after every step of the
			-- foot, and tired horse stays put as long as it is safe and its foot not far.
			local c = state.balance.charge
			if slot and old and m.ward == ward and musketsFrom(enemies, old.x, old.z) >= c.horseClear then
				local shift = RegimentSim.distance(old.x, old.z, slot.x, slot.z)
				if shift < c.horseShifts * (if m.resting then 2.5 else 1) then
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
