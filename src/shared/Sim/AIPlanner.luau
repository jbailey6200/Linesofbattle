--!strict
--[[
	AIPlanner (bible 7.8): the AI general for one side. It plays by the same rules as players: it
	only queues orders (Battle.order), sees what clients see, and has a reaction delay.
	- Side planner (every 5 s): a line of foot regiments facing the enemy at about 0.8 × effective
	  musket range from the enemy's center, 15 studs apart; guns off the left flank (behind the
	  center needs high ground: M2 maps); the horse by HorsePlan, out of musket range beside the
	  foot until there is an opening. (Sectors, objectives and high ground come with M2 maps.)
	- Regiment utility (every 1 s, staggered): AIPolicy scores × Balance.ai weights; it switches
	  only when a new action beats the current one by 0.15, at most once per 3 s, and acts after a
	  0.5 to 1.5 s reaction delay. Positioning runs alongside: a regiment that isn't charging,
	  withdrawing or in square keeps walking to its slot.
	Deterministic: its own Rng seeded from the battle seed and the side; regiments in id order.
]]

local AIPolicy = require("./AIPolicy")
local Battle = require("./Battle")
local Charge = require("./Charge")
local Formations = require("./Formations")
local HoldPlanner = require("./HoldPlanner")
local HorsePlan = require("./HorsePlan")
local Melee = require("./Melee")
local Odds = require("./Odds")
local Rng = require("./Rng")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")
local SimpleBots = require("./SimpleBots")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState

local AIPlanner = {}

type Memory = {
	action: AIPolicy.Action?,
	targetId: number?,
	lastSwitchAt: number,
	nextThinkAt: number,
	pending: { action: AIPolicy.Action, targetId: number?, at: number }?,
	cavalryClearSince: number,
	issuedSlot: AIPolicy.Slot?,
	issuedAt: number?,
	issuedTargetId: number?,
	stoodAt: number?, -- Take and Hold: last saw an enemy in range on its way to its brigade
	meleeSince: number?, -- in hand to hand since (Dec 22)
	meleeHold: number?, -- its own 6-10 s before giving up a losing fight
	band: AIPolicy.Band?, -- its pair's Odds band at its last think
	retargetAt: number?, -- when it last took another target (steadiness)
	issuedFor: string?, -- what its last move was sent for (HoldPlanner.issued)
	waitSince: number?, -- standing loaded on a target out of its reach since (Dec 24)
	stepInAt: number?, -- when it last stepped in for it
	issuedNear: number?, -- ... and how near the enemy foot was then
}

export type Planner = {
	side: number,
	rng: Rng.Rng,
	nextPlanAt: number,
	slots: { [number]: AIPolicy.Slot },
	memory: { [number]: Memory },
	log: { string }?, -- set to a table to record decisions (specs, battlesim)
	skip: ((regimentId: number) -> boolean)?, -- regiments a player commands (left alone)
	-- Take and Hold (HoldPlanner): the general's groups, their objectives and lines, for whoever
	-- wants to show the plan; which node each regiment is for (0: none); who should run.
	brigades: { HoldPlanner.Brigade }?,
	homes: { [number]: number }?,
	nodes: { [number]: number }?,
	run: { [number]: boolean }?,
	-- The pairs (HoldPlanner, docs/ai-decision-tree.md): each regiment's Odds band, the pair's shared
	-- target, and a player's regiment -> his pair. Without them every regiment fights as Even.
	bands: { [number]: AIPolicy.Band }?,
	pairTarget: { [number]: number? }?,
	pairOf: { [number]: number }?,
	-- Standard: where the line of battle was last put, and for whom.
	battleLine: { x: number, z: number, facing: number, who: string }?,
}

function AIPlanner.new(side: number, seed: number): Planner
	return {
		side = side,
		rng = Rng.new((seed * 31 + side * 7919) % 4294967296),
		nextPlanAt = 0,
		slots = {},
		memory = {},
		log = nil,
		skip = nil,
	}
end

local function active(r: Regiment): boolean
	return RegimentSim.isAlive(r) and r.moraleState ~= "Spent"
end

local function centroid(list: { Regiment }): (number, number)
	local sx, sz = 0, 0
	for _, r in list do
		local cx, cz = RegimentSim.center(r)
		sx += cx
		sz += cz
	end
	return sx / #list, sz / #list
end

local function lineWidth(r: Regiment): number
	local files = Formations.defaultFiles("Line", r.startingStrength)
	return Formations.width(Formations.layout("Line", files, Formations.fullMask(r.startingStrength)), #r.alive)
end

-- The side plan: a slot for every regiment of the side.
function AIPlanner.plan(p: Planner, state: BattleState)
	if state.hold then
		HoldPlanner.plan(p :: any, state) -- Take and Hold: slots at the nodes
		HorsePlan.plan(p :: any, state)
		return
	end
	local own: { Regiment }, enemies: { Regiment } = {}, {}
	for _, r in state.regiments do
		if active(r) then
			table.insert(if r.side == p.side then own else enemies, r)
		end
	end
	if #own == 0 or #enemies == 0 then
		return
	end
	-- Lines face lines: measure from the enemy's foot (and our own) when there is any, so a horse
	-- riding about or guns standing back don't drag the whole line around.
	local function feet(list: { Regiment }): { Regiment }
		local out: { Regiment } = {}
		for _, r in list do
			if r.role == "Line" or r.role == "Light" then
				table.insert(out, r)
			end
		end
		return if #out > 0 then out else list
	end
	local ex, ez = centroid(feet(enemies))
	local ox, oz = centroid(feet(own))
	local f = RegimentSim.headingTo(ox, oz, ex, ez)
	local fx, fz = RegimentSim.forward(f)
	local rx, rz = RegimentSim.right(f)
	local ai = state.balance.ai
	local foot: { Regiment }, _horse: { Regiment }, guns: { Regiment } = {}, {}, {}
	local standoff = 0
	for _, r in own do
		if r.role == "Cavalry" then
			table.insert(_horse, r)
		elseif r.role == "Artillery" then
			table.insert(guns, r)
		else
			table.insert(foot, r)
			standoff = math.max(standoff, state.balance.weapons[r.weapon].effectiveRange * ai.standoffShare)
		end
	end
	if standoff == 0 then
		standoff = state.balance.weapons.musket.effectiveRange * ai.standoffShare
	end
	-- Keep the line's left-to-right order as it stands, so regiments don't cross each other.
	table.sort(foot, function(a: Regiment, b: Regiment): boolean
		local la, lb = a.x * rx + a.z * rz, b.x * rx + b.z * rz
		if la == lb then
			return a.id < b.id
		end
		return la < lb
	end)
	local total = 0
	for i, r in foot do
		total += lineWidth(r) + (if i > 1 then ai.lineGap else 0)
	end
	local px, pz = ex - fx * standoff, ez - fz * standoff
	-- A line that would only shift a little stays where it is (Jeremy Dec 22: no moving about for
	-- nothing), unless somebody fell or came up.
	local who = ""
	for _, r in foot do
		who ..= r.id .. ","
	end
	local was = p.battleLine
	local same = was ~= nil
		and was.who == who
		and RegimentSim.distance(was.x, was.z, px, pz) <= ai.lineShift
		and math.abs(RegimentSim.angleDiff(was.facing, f)) <= math.rad(ai.lineTurnDeg)
	if not same then
		p.battleLine = { x = px, z = pz, facing = f, who = who }
		local lat = -total / 2
		for _, r in foot do
			local w = lineWidth(r)
			local l = lat + w / 2
			p.slots[r.id] = { x = px + rx * l, z = pz + rz * l, facing = f }
			lat += w + ai.lineGap
		end
	end
	-- Guns: on flat ground a battery behind its own line can't fire through it (7B.3), so it stands
	-- off the line's left flank, a little back (the horse takes the right). High ground behind the
	-- center comes with the M2 maps' crest cells.
	for k, r in guns do
		local battery = 4 * 12 -- 5 guns, 12 studs apart
		local l = -(total / 2 + ai.gunsOut + battery / 2 + (k - 1) * (battery + ai.gunSpread))
		p.slots[r.id] = { x = px + rx * l - fx * ai.gunsBack, z = pz + rz * l - fz * ai.gunsBack, facing = f }
	end
	HorsePlan.plan(p :: any, state) -- the horse waits by the foot for an opening
end

local function note(p: Planner, state: BattleState, text: string)
	local log = p.log
	if log then
		table.insert(log, string.format("%.1f %s", state.time, text))
	end
end

local function retreatPoint(state: BattleState, r: Regiment, enemies: { Regiment }): (number, number, number)
	local spawn = state.spawns and state.spawns[r.side]
	local ex, ez = centroid(enemies)
	if spawn then
		return spawn.x, spawn.z, RegimentSim.headingTo(spawn.x, spawn.z, ex, ez)
	end
	local away = RegimentSim.headingTo(ex, ez, r.x, r.z)
	local fx, fz = RegimentSim.forward(away)
	local d = state.balance.ai.withdrawDistance
	return r.x + fx * d, r.z + fz * d, away + math.pi
end

-- A charge order, or (out of reach, item 19) a march straight at the target's nearest man.
local function issueCharge(state: BattleState, r: Regiment, targetId: number?)
	local target = if targetId then Battle.regiment(state, targetId) else nil
	local reach = Charge.distances(r, state.balance)
	local gap, ax, az = 0, r.x, r.z
	if target then
		gap, ax, az = Charge.gap(r, target)
	end
	if target and gap > reach then
		-- Out of reach (item 19): march straight at the nearest man until he is inside it.
		local h = RegimentSim.headingTo(r.x, r.z, ax, az)
		local fx, fz = RegimentSim.forward(h)
		local step = gap - reach + 8
		Battle.order(state, r.id, { kind = "Move", x = r.x + fx * step, z = r.z + fz * step, facing = h })
	else
		Battle.order(state, r.id, { kind = "Charge", targetId = targetId })
	end
end

local function act(
	p: Planner,
	state: BattleState,
	r: Regiment,
	m: Memory,
	action: AIPolicy.Action,
	targetId: number?,
	enemies: { Regiment }
)
	if action == "FormSquare" and not AIPolicy.underThreat(r, enemies, state.balance) then
		return -- the horse turned away while the order was on its way: it carries on as it was
	end
	m.action = action
	m.targetId = targetId
	note(p, state, `r{r.id} {action}{if targetId then " " .. targetId else ""}`)
	if action == "FormSquare" then
		Battle.order(state, r.id, { kind = "Formation", formation = "Square" })
	elseif action == "LeaveSquare" then
		Battle.order(state, r.id, { kind = "Formation", formation = "Line" })
		m.issuedSlot = nil
	elseif
		action == "Charge"
		and r.role == "Cavalry"
		and not HorsePlan.still(state, r, targetId, HorsePlan.band(p :: any, r))
	then
		m.action = nil -- the opening closed while the order was on its way
	elseif action == "Charge" then
		issueCharge(state, r, targetId)
	elseif action == "Withdraw" then
		local x, z, facing = retreatPoint(state, r, enemies)
		if r.role == "Cavalry" then
			local hm = ((p :: any).horse or {})[r.id]
			x, z, facing = HorsePlan.rideOut(state, r, HorsePlan.wardOf(p :: any, r), hm and hm.waiting)
		end
		Battle.order(state, r.id, { kind = "Move", x = x, z = z, facing = facing })
	elseif action == "EngageTarget" and targetId ~= m.issuedTargetId then
		m.issuedTargetId = targetId
		m.retargetAt = state.time
		Battle.order(state, r.id, { kind = "Target", targetId = targetId })
	end
end

local function isFoot(r: Regiment): boolean
	return r.role == "Line" or r.role == "Light"
end

-- Its partner foot regiment in its pair (Take and Hold: the same brigade, a player's regiment too),
-- alive, the nearest if there are more; and whether a person commands it.
local function partnerOf(p: Planner, state: BattleState, r: Regiment): (Regiment?, boolean)
	local homes = p.homes
	if homes == nil or not isFoot(r) then
		return nil, false
	end
	local home = homes[r.id]
	if home == nil then
		return nil, false
	end
	local pairOf = p.pairOf or {}
	local best: Regiment?, bestD = nil, math.huge
	for _, o in state.regiments do
		if
			o ~= r
			and o.side == r.side
			and isFoot(o)
			and active(o)
			and (homes[o.id] == home or pairOf[o.id] == home)
		then
			local d = RegimentSim.distance(r.x, r.z, o.x, o.z)
			if d < bestD then
				best, bestD = o, d
			end
		end
	end
	local skip = p.skip
	return best, best ~= nil and skip ~= nil and skip(best.id)
end

-- Can it fire at this one from where it stands (by distance)? Guns: always, they reach far.
local function inReach(state: BattleState, r: Regiment, target: Regiment): boolean
	if r.role == "Artillery" then
		return true
	end
	local x, z = RegimentSim.center(target)
	return RegimentSim.distance(r.x, r.z, x, z) <= state.balance.weapons[r.weapon].effectiveRange
end

local function think(
	p: Planner,
	state: BattleState,
	r: Regiment,
	m: Memory,
	enemies: { Regiment },
	friends: { Regiment }
)
	local balance = state.balance
	local ai = balance.ai
	if AIPolicy.underThreat(r, enemies, balance) then
		m.cavalryClearSince = state.time -- (it leaves square once no horse has threatened it a while)
	elseif r.formation == "Square" and ai.foot.squareStayWithin > 0 then
		-- (the spec's leave rule: also while any enemy horse is within squareStayWithin)
		for _, e in enemies do
			if e.role == "Cavalry" and e.strength > 0 and Charge.gap(e, r) <= ai.foot.squareStayWithin then
				m.cavalryClearSince = state.time
			end
		end
	end
	local inMelee = state.inMelee[r.id] == true
	local contact = 0
	if inMelee then
		m.meleeSince = m.meleeSince or state.time
		if m.meleeHold == nil then
			local hold = if r.role == "Cavalry" then HorsePlan.tune(balance).rideOutAfter else nil
			m.meleeHold = p.rng:range(hold and hold[1] or ai.meleeHoldMin, hold and hold[2] or ai.meleeHoldMax)
		end
		for _, e in enemies do
			local inBrawl = r.brawl ~= nil and e.brawl == r.brawl
			if inBrawl or Melee.inContact(e, r, balance) then
				contact += e.strength
			end
		end
	else
		m.meleeSince, m.meleeHold = nil, nil
	end
	local ctx: AIPolicy.Context = {
		r = r,
		now = state.time,
		slot = p.slots[r.id],
		enemies = enemies,
		friends = friends,
		inMelee = inMelee,
		meleeSeconds = if m.meleeSince then state.time - m.meleeSince else 0,
		contactStrength = contact,
		meleeHoldSeconds = m.meleeHold,
		cavalryClearSince = m.cavalryClearSince,
		band = HorsePlan.band(p :: any, r) :: any,
		balance = balance,
		lastChargeAt = r.chargeStartedAt,
	}
	-- The pair: its partner, and the one regiment the pair's fire should land on (infantry line 6).
	-- With you as the partner it fires at what you fire at; then the general's shared target; then
	-- what its partner is firing at.
	local partner, isPlayer = partnerOf(p, state, r)
	ctx.partner, ctx.partnerIsPlayer = partner, isPlayer
	-- Its band: the general's (HoldPlanner's p.bands); with none, in Take and Hold, the pair's own
	-- Odds (with your regiment as the partner, yours); otherwise Even.
	local band: AIPolicy.Band? = if p.bands then p.bands[r.id] else nil
	if p.bands == nil and state.hold and isFoot(r) and (state.balance.ai :: any).odds then
		local _, b = Odds.compute(state, if partner then { r, partner } else { r }, r.side)
		band = b
	end
	ctx.band, m.band = band, band
	local sharedId = if p.pairTarget then p.pairTarget[r.id] else nil
	if partner and (isPlayer or sharedId == nil) then
		sharedId = partner.assignedTargetId or partner.targetId or sharedId
	end
	if sharedId then
		for _, e in enemies do
			if e.id == sharedId then
				ctx.pairTarget = e
			end
		end
	end
	local bestAction: AIPolicy.Action? = nil
	local bestScore, bestTarget = 0, nil :: Regiment?
	local currentScore = 0
	for _, action in AIPolicy.ACTIONS do
		local s, target = AIPolicy.score(action, ctx)
		s *= ai.weights[action] or 1
		if action == m.action then
			currentScore = s
			if
				action == "Charge"
				and target
				and r.charge == nil
				and r.move == nil
				and not ctx.inMelee
				and target.id == m.targetId
			then
				-- Marched up into reach (or the charge missed): charge (or close in) again.
				if r.role == "Cavalry" and not HorsePlan.still(state, r, target.id, ctx.band) then
					m.action = nil -- back to riding for a better place
				else
					issueCharge(state, r, target.id)
				end
			end
			-- (Take and Hold, steadiness: it keeps on at one regiment a while, unless that one is
			-- gone or out of reach)
			local steady = if state.hold then HoldPlanner.steadyOf(state) else nil
			local current = if m.targetId then Battle.regiment(state, m.targetId) else nil
			local holds = steady ~= nil
				and current ~= nil
				and current.strength > 0
				and inReach(state, r, current)
				and state.time - (m.retargetAt or -math.huge) < steady.retargetSeconds
			if target and m.targetId and target.id ~= m.targetId and action == "EngageTarget" and not holds then
				m.retargetAt = state.time
				-- Same action, a better target: retarget without counting a switch.
				m.targetId = target.id
				m.issuedTargetId = target.id
				note(p, state, `r{r.id} retarget {target.id}`)
				Battle.order(state, r.id, { kind = "Target", targetId = target.id })
			end
		end
		if s > bestScore then
			bestAction, bestScore, bestTarget = action, s, target
		end
	end
	if bestAction == nil or bestAction == m.action or m.pending then
		return
	end
	local fresh = m.action == nil
	if not fresh and bestScore < currentScore + ai.switchMargin then
		return
	end
	-- (Horse riding in doesn't wait out the 3 s: a square takes 6 s to form as it is. The wait holds
	-- also after a charge whose opening closed.)
	if state.time - m.lastSwitchAt < ai.switchSeconds and bestAction ~= "FormSquare" then
		return
	end
	m.pending = {
		action = bestAction,
		targetId = if bestTarget then bestTarget.id else nil,
		at = state.time + p.rng:range(ai.reactionMin, ai.reactionMax),
	}
end

-- Keep walking to the slot (unless charging, withdrawing or in square).
local function position(
	p: Planner,
	state: BattleState,
	r: Regiment,
	m: Memory,
	slot: AIPolicy.Slot?,
	band: AIPolicy.Band?
)
	if slot == nil or r.charge ~= nil or r.formation == "Square" or state.inMelee[r.id] then
		return -- (in hand to hand it stays in the fight: only Withdraw takes it out)
	end
	if m.action == "Withdraw" or m.action == "Charge" or m.action == "FormSquare" then
		return
	end
	-- Charged (Dec 22): it stands and meets it with its volley rather than walking off to its slot
	-- (the charge would run it down on the march, and chase it across the field).
	for _, o in state.regiments do
		if o.side ~= r.side and o.charge and o.charge.targetId == r.id then
			if r.move ~= nil then
				Battle.order(state, r.id, { kind = "Halt" })
				m.issuedSlot = nil
			end
			return
		end
	end
	local ai = state.balance.ai
	-- Engaged and close to the slot: stand and fire rather than shuffle (marching men don't fire).
	-- (Only if it can fire: out of its musket's effective range it comes on.)
	local target = Battle.regiment(state, r.targetId or m.targetId or 0)
	local engaged = m.action == "EngageTarget" and target ~= nil and inReach(state, r, target)
	-- How close it stands, by its pair's band (infantry line 5): Ahead it goes in to standAhead of
	-- the one it fires at; Behind it comes no nearer than standBehind (the general's line is Even's).
	local stand = AIPolicy.standOff(band, state.balance)
	if stand and target and isFoot(r) and m.action == "EngageTarget" then
		local tx, tz = RegimentSim.center(target)
		local d = RegimentSim.distance(r.x, r.z, tx, tz)
		local nearer = RegimentSim.distance(slot.x, slot.z, tx, tz) < d
		if stand < state.balance.ai.foot.standEven and engaged then
			if d <= stand + ai.atSlot then
				if r.move ~= nil then
					Battle.order(state, r.id, { kind = "Halt" })
					m.issuedSlot = nil
				end
				return
			end
			-- In to stand from it, facing it.
			local h = RegimentSim.headingTo(r.x, r.z, tx, tz)
			local fx, fz = RegimentSim.forward(h)
			slot = { x = tx - fx * stand, z = tz - fz * stand, facing = h }
		elseif stand > state.balance.ai.foot.standEven and nearer and d <= stand + ai.atSlot then
			if r.move ~= nil then
				Battle.order(state, r.id, { kind = "Halt" })
				m.issuedSlot = nil
			end
			return -- it holds here, at the edge of its muskets' reach, waiting for help
		end
	end
	slot = slot :: AIPolicy.Slot
	if engaged and RegimentSim.distance(r.x, r.z, slot.x, slot.z) <= ai.holdWhenEngaged then
		return
	end
	local issued = m.issuedSlot
	local moved = issued == nil or RegimentSim.distance(issued.x, issued.z, slot.x, slot.z) > ai.atSlot
	local off = RegimentSim.distance(r.x, r.z, slot.x, slot.z)
	-- A fight took it off its march, or shoved it out of its place: sent again, but not every second.
	local astray = r.move == nil and off > ai.astray and state.time - (m.issuedAt or -math.huge) >= ai.resendSeconds
	if (moved and off > ai.atSlot) or astray then
		-- Take and Hold, steadiness: once it set off it keeps on to its place unless something real
		-- happens, and a place that moved a little is the same place.
		local steady = if state.hold then HoldPlanner.steadyOf(state) else nil
		if
			steady
			and not HoldPlanner.keepsOn(m, r, slot, state.time, steady, HoldPlanner.urgent(p :: any, state, r))
		then
			return
		end
		m.issuedSlot = slot
		m.issuedAt = state.time
		if steady then
			HoldPlanner.issued(p :: any, state, r, m, slot)
		end
		Battle.order(state, r.id, { kind = "Move", x = slot.x, z = slot.z, facing = slot.facing })
	end
end

-- Walk or run (Stamina, Dec 22): the general's men walk, like a player's. It runs them only on a
-- long march with wind to spare, and drops to the walk near its place so they arrive able to fight.
-- In Take and Hold the brigade decides (run): a line runs together or not at all.
local function pace(p: Planner, state: BattleState, r: Regiment, slot: AIPolicy.Slot?, run: boolean?)
	local s = state.balance.stamina
	local far = slot ~= nil
		and r.move ~= nil
		and r.charge == nil
		and RegimentSim.distance(r.x, r.z, slot.x, slot.z) > s.aiRunBeyond
	if run ~= nil then
		far = run and r.move ~= nil and r.charge == nil
	end
	local want = far and (if r.running then r.stamina > s.minRun else r.stamina >= s.aiRunAbove)
	if r.role == "Cavalry" then
		want = HorsePlan.wantsRun(p :: any, state, r, slot :: any)
	end
	if want ~= r.running then
		Battle.order(state, r.id, { kind = "Pace", run = want })
	end
end

AIPlanner.STEP_IN_AFTER = 3 -- s standing loaded on a target out of reach before it steps in
AIPlanner.STEP_IN_EVERY = 5 -- s between steps

--[[
	Dec 24 (Studio: two pairs stood 100-118 studs apart for minutes without firing): AI foot fires
	only once half its firing men can reach its target (r.cautiousFire, as the bots), and one that
	stands loaded on a target out of its reach for STEP_IN_AFTER seconds steps in toward it,
	facing it (SimpleBots.stepToward), until it can. Horse and guns are left to the planner.
]]
local function stepIn(state: BattleState, r: Regiment, mem: Memory)
	if r.role == "Cavalry" or r.role == "Artillery" then
		return
	end
	r.cautiousFire = true
	local t: Regiment? = nil
	for _, e in state.regiments do
		if e.id == r.targetId then
			t = e
		end
	end
	local waiting, d = false, 0
	if t and r.move == nil and r.reload <= 0 and r.charge == nil and not state.inMelee[r.id] then
		waiting, d = SimpleBots.outOfReach(state, r, t)
	end
	if not waiting or t == nil then
		mem.waitSince = nil
		return
	end
	mem.waitSince = mem.waitSince or state.time
	if
		state.time - (mem.waitSince :: number) >= AIPlanner.STEP_IN_AFTER
		and state.time - (mem.stepInAt or -math.huge) >= AIPlanner.STEP_IN_EVERY
	then
		mem.stepInAt = state.time
		local x, z, facing = SimpleBots.stepToward(r, t, d)
		Battle.order(state, r.id, { kind = "Move", x = x, z = z, facing = facing })
	end
end

-- Called every tick (Battle's ai hook).
function AIPlanner.step(p: Planner, state: BattleState)
	local ai = state.balance.ai
	if state.time >= p.nextPlanAt then
		p.nextPlanAt = state.time + ai.planSeconds
		AIPlanner.plan(p, state)
	end
	local enemies: { Regiment }, friends: { Regiment } = {}, {}
	for _, r in state.regiments do
		if active(r) then
			table.insert(if r.side == p.side then friends else enemies, r)
		end
	end
	local k = 0
	for _, r in state.regiments do
		local skip = p.skip
		if r.side == p.side and skip and skip(r.id) then
			r.cautiousFire = nil -- a player's: his own range and Fire now
		end
		if r.side == p.side and active(r) and r.moraleState ~= "Broken" and not (skip and skip(r.id)) then
			k += 1
			if r.holdFire then
				-- The AI always fires at will: one it takes over from a player on Hold fire opens fire.
				Battle.order(state, r.id, { kind = "FireMode", holdFire = false })
			end
			local m = p.memory[r.id]
			if m == nil then
				local fresh: Memory = {
					action = nil,
					targetId = nil,
					lastSwitchAt = -math.huge,
					nextThinkAt = state.time + (k - 1) * ai.stagger,
					pending = nil,
					cavalryClearSince = -math.huge,
					issuedSlot = nil,
					issuedTargetId = nil,
				}
				p.memory[r.id] = fresh
				m = fresh
			end
			local mem = m :: Memory
			local pending = mem.pending
			if pending and state.time >= pending.at then
				mem.pending = nil
				mem.lastSwitchAt = state.time
				act(p, state, r, mem, pending.action, pending.targetId, enemies)
			end
			if #enemies > 0 and state.time >= mem.nextThinkAt then
				mem.nextThinkAt = state.time + ai.thinkSeconds
				think(p, state, r, mem, enemies, friends)
				position(p, state, r, mem, p.slots[r.id], mem.band)
				local run = p.run
				pace(p, state, r, p.slots[r.id], if run then run[r.id] == true else nil)
			end
			stepIn(state, r, mem)
		end
	end
end

-- A Battle ai hook that runs a planner for each listed side.
function AIPlanner.hook(planners: { Planner }): (state: BattleState) -> ()
	return function(state: BattleState)
		local turned = Battle.turned(state) -- (Take and Hold: the sides take turns going first)
		for i = 1, #planners do
			AIPlanner.step(planners[if turned then #planners + 1 - i else i], state)
		end
	end
end

-- The action a regiment is on (for specs and the debug overlay).
function AIPlanner.actionOf(p: Planner, regimentId: number): AIPolicy.Action?
	local m = p.memory[regimentId]
	return if m then m.action else nil
end

return AIPlanner
