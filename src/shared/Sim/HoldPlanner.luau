--!strict
--[[
	HoldPlanner: the AI general's plan in Take and Hold. AIPlanner calls it in place of its own line
	of battle; it only fills the planner's slots, and the regiments still engage, charge and form
	square by AIPolicy.
	Jeremy, Dec 22: "they just move erratically around doing whatever". So the general thinks in
	brigades, not in regiments:
	- The foot is one brigade (up to ai.brigadeFoot regiments; a bigger side has more), and every horse
	  regiment is a group of its own. A regiment stays with its brigade all match, also after coming back.
	- A group has one objective at a time: a node to take or to defend. It keeps it until that is done
	  or clearly lost; before ai.commitSeconds nothing changes its mind, and after that only a much
	  better one does.
	- The brigade is a line of battle: side by side in the left-to-right order they stand in, facing
	  one way. It marches, forms up out of musket range of the enemy, goes in together, and when the
	  enemy is in range the whole line halts and fires. One that gets ahead waits for the others.
	- A player's regiment near a brigade is in its line: when he halts the others form on him.
	- Horse takes nodes with no enemy foot at them. With none it stands off the brigade's flank, and
	  rides for the enemy's once the brigade's fire has thinned a regiment there.
	A place in the line is worked out once and then stands until something real changes (the enemy
	moved, a regiment fell or came up), never every plan: that was the wandering.
	Deterministic: brigades, regiments and nodes in order; the only draws are from the planner's Rng.
]]

local Formations = require("./Formations")
local Grid = require("./Grid")
local Objectives = require("./Objectives")
local Path = require("./Path")
local RegimentSim = require("./RegimentSim")
local Rng = require("./Rng")
local SimTypes = require("./SimTypes")
local Targeting = require("./Targeting")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState
type HoldNode = SimTypes.HoldNode
type Slot = { x: number, z: number, facing: number }

local HoldPlanner = {}

export type Objective = {
	kind: "take" | "defend" | "cover", -- cover: horse, on the flank of the foot
	node: number?, -- the node's id (nil for cover)
	x: number, -- where it is, for an arrow on the map
	z: number,
}
export type Phase =
	"march" -- to its objective
	| "form" -- forming up out of range, or waiting there for the rest
	| "attack" -- going in, in line
	| "fight" -- halted, firing
	| "hold" -- standing at its objective

--[[
	A group of regiments with one aim. For a client: members are left to right as the line faces,
	line is its middle and which way it faces, and slots[id] is each one's place in it (a player's
	regiment has a place too, when it is near enough to belong to the line).
]]
export type Brigade = {
	id: number,
	kind: "foot" | "horse",
	members: { number },
	objective: Objective?,
	phase: Phase,
	line: Slot?,
	slots: { [number]: Slot },
	since: number, -- when it was given this objective
	-- The general's own notes from here on.
	phaseAt: number,
	laidAt: number, -- when the line was last worked out
	laidFor: string, -- ... and for whom: its members present
	enemyX: number, -- ... and where the enemy was
	enemyZ: number,
	contactAt: number, -- last time an enemy was in range
	quietAt: number, -- last time an enemy was near its node
	restUntil: number, -- horse: drawn off from a fight that went nowhere
	idleSince: number, -- horse: last time there was a node for it to go to
	taste: { [number]: number }, -- node id -> a little worth of its own
	waiting: { [number]: boolean },
	size: number, -- its regiments, the fallen ones too (they come back)
	least: number, -- with fewer men than this it can't move a banner: no objective for it
	body: { [number]: boolean }, -- who was in the line last time
}

-- The part of AIPlanner.Planner this uses (AIPlanner requires this module).
type Planner = {
	side: number,
	rng: Rng.Rng,
	nextPlanAt: number,
	slots: { [number]: Slot },
	memory: { [number]: any },
	skip: ((regimentId: number) -> boolean)?,
	nodes: { [number]: number }?, -- regiment id -> the node its brigade is on
	brigades: { Brigade }?,
	homes: { [number]: number }?, -- regiment id -> its brigade's id
	run: { [number]: boolean }?, -- who should run now
}

local HORSE_IDS = 100 -- a horse regiment's group is this + the regiment's id

local function rulesOfMode(state: BattleState): any
	return (state.hold :: SimTypes.Hold).rules
end

local function rulesOf(state: BattleState): any
	return (state.hold :: SimTypes.Hold).rules.ai
end

local function isFoot(r: Regiment): boolean
	return r.role == "Line" or r.role == "Light"
end

local function skipped(p: Planner, r: Regiment): boolean
	local skip = p.skip
	return skip ~= nil and skip(r.id)
end

local function distanceTo(r: Regiment, x: number, z: number): number
	local cx, cz = RegimentSim.center(r)
	return RegimentSim.distance(cx, cz, x, z)
end

local function nearest(list: { Regiment }, x: number, z: number): (Regiment?, number)
	local best: Regiment? = nil
	local bestD = math.huge
	for _, e in list do
		local d = distanceTo(e, x, z)
		if d < bestD then
			best, bestD = e, d
		end
	end
	return best, bestD
end

local function middle(list: { Regiment }): (number, number)
	local sx, sz = 0, 0
	for _, r in list do
		local cx, cz = RegimentSim.center(r)
		sx += cx
		sz += cz
	end
	return sx / #list, sz / #list
end

local function men(list: { Regiment }): number
	local total = 0
	for _, r in list do
		total += r.strength
	end
	return total
end

local function within(list: { Regiment }, x: number, z: number, range: number): { Regiment }
	local out: { Regiment } = {}
	for _, r in list do
		if distanceTo(r, x, z) <= range then
			table.insert(out, r)
		end
	end
	return out
end

local function lineWidth(r: Regiment): number
	local files = Formations.defaultFiles("Line", r.startingStrength)
	return Formations.width(Formations.layout("Line", files, Formations.fullMask(r.startingStrength)), #r.alive)
end

-- A passable spot: (x, z) or the nearest cell toward (tx, tz) that men can stand in.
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

-- How much of a line `width` long standing at (x, z) would be in a wall or off the map: 0 clear .. 7.
local function blocked(state: BattleState, x: number, z: number, facing: number, width: number): number
	local grid = state.grid :: Grid.Grid?
	if grid == nil then
		return 0
	end
	local rx, rz = RegimentSim.right(facing)
	local bad = 0
	for k = -3, 3 do
		local l = k / 6 * width
		bad += if Path.passableAt(grid, x + rx * l, z + rz * l, state.balance) then 0 else 1
	end
	return bad
end

-- Left to right as they stand, facing `facing`, so nobody crosses anybody.
local function inOrder(list: { Regiment }, facing: number): { Regiment }
	local rx, rz = RegimentSim.right(facing)
	local out = table.clone(list)
	table.sort(out, function(a: Regiment, b: Regiment): boolean
		local la, lb = a.x * rx + a.z * rz, b.x * rx + b.z * rz
		return if la == lb then a.id < b.id else la < lb
	end)
	return out
end

local function setLine(b: Brigade, order: { Regiment }, slots: { [number]: Slot }, line: Slot)
	b.members = {}
	for _, r in order do
		table.insert(b.members, r.id)
	end
	b.slots = slots
	b.line = line
end

--[[
	A line of battle with its middle at (x, z). Among houses it shifts and turns a little, as a whole,
	until every regiment has clear ground; the least change wins. With `circle`, one regiment's middle
	must stay within that many studs of (x, z): only then does it move the banner.
]]
local function lay(
	state: BattleState,
	b: Brigade,
	list: { Regiment },
	x: number,
	z: number,
	facing: number,
	circle: number?
)
	local gap = state.balance.ai.lineGap
	local order = inOrder(list, facing)
	local offsets: { number }, widths: { number } = {}, {}
	local total = -gap
	for _, r in order do
		total += lineWidth(r) + gap
	end
	local at = -total / 2
	for _, r in order do
		local w = lineWidth(r)
		table.insert(offsets, at + w / 2)
		table.insert(widths, w)
		at += w + gap
	end
	local bestCost, bx, bz, bf = math.huge, x, z, facing
	for _, turn in { 0, -20, 20, -40, 40 } do
		local f = facing + math.rad(turn)
		local fx, fz = RegimentSim.forward(f)
		local rx, rz = RegimentSim.right(f)
		for _, back in { 0, 20, -20, 40, -40, 60, -60 } do
			for _, along in { 0, 25, -25, 50, -50 } do
				local cost = math.abs(turn) / 2 + math.abs(back) / 2 + math.abs(along) / 3
				if cost >= bestCost then
					continue
				end
				local cx, cz = x - fx * back + rx * along, z - fz * back + rz * along
				local closest = math.huge
				for i, w in widths do
					local sx, sz = cx + rx * offsets[i], cz + rz * offsets[i]
					closest = math.min(closest, RegimentSim.distance(sx, sz, x, z))
					cost += 25 * blocked(state, sx, sz, f, w)
				end
				if circle and closest > circle then
					cost += 1000
				end
				if cost < bestCost then
					bestCost, bx, bz, bf = cost, cx, cz, f
				end
			end
		end
	end
	local rx, rz = RegimentSim.right(bf)
	local slots: { [number]: Slot } = {}
	for i, r in order do
		local sx, sz = passable(state, bx + rx * offsets[i], bz + rz * offsets[i], bx, bz)
		slots[r.id] = { x = sx, z = sz, facing = bf % (2 * math.pi) }
	end
	setLine(b, order, slots, { x = bx, z = bz, facing = bf % (2 * math.pi) })
end

-- The nearest enemy foot (or guns) in range and in sight of a regiment.
local function inRange(state: BattleState, r: Regiment, enemies: { Regiment }, range: number): (Regiment?, number)
	local best: Regiment? = nil
	local bestD = range
	for _, e in enemies do
		local d = distanceTo(e, r.x, r.z)
		if d <= bestD and Targeting.sight(state, r, e) ~= "blocked" then
			best, bestD = e, d
		end
	end
	return best, bestD
end

-- Would a march from (x, z) to (tx, tz) pass within `range` of one of them?
local function passes(list: { Regiment }, x: number, z: number, tx: number, tz: number, range: number): boolean
	local dx, dz = tx - x, tz - z
	local long = dx * dx + dz * dz
	for _, e in list do
		local t = if long > 0 then math.clamp(((e.x - x) * dx + (e.z - z) * dz) / long, 0, 1) else 0
		if RegimentSim.distance(e.x, e.z, x + dx * t, z + dz * t) <= range then
			return true
		end
	end
	return false
end

--[[
	The line forms on one regiment that stays where it is: a player's, or the one nearest the enemy.
	The others come up level with it, close the gaps or make room. One that would be out of range of
	every enemy steps on until it isn't (a line of three against one is bent round it a little), and
	none is sent in among them. In a fight, one that can fire from where it stands stays put: men on
	the move don't load.
]]
local function dress(
	state: BattleState,
	b: Brigade,
	list: { Regiment },
	pivot: Regiment,
	facing: number,
	enemies: { Regiment }?
)
	local ai = rulesOf(state)
	local gap = state.balance.ai.lineGap
	local order = inOrder(list, facing)
	local fx, fz = RegimentSim.forward(facing)
	local rx, rz = RegimentSim.right(facing)
	local slots: { [number]: Slot } = { [pivot.id] = { x = pivot.x, z = pivot.z, facing = facing } }
	local at = table.find(order, pivot) or 1
	for _, way in { 1, -1 } do
		local lat = 0
		local i = at + way
		while order[i] do
			local r = order[i]
			local least = (lineWidth(r) + lineWidth(order[i - way])) / 2 + gap
			local now = ((r.x - pivot.x) * rx + (r.z - pivot.z) * rz) * way
			local before = lat
			lat = math.clamp(now, lat + least, lat + least + 3)
			local x, z = pivot.x + rx * lat * way, pivot.z + rz * lat * way
			if enemies then
				local e, off = inRange(state, r, enemies, ai.wingRange)
				-- (unless the man beside it has fallen: then they close up)
				if e and off >= ai.closest * 0.6 and now <= before + least + ai.closeUp then
					slots[r.id] = { x = r.x, z = r.z, facing = facing }
					lat = math.max(now, before + least)
					i += way
					continue
				end
				for _ = 1, 8 do
					local _, d = nearest(enemies, x, z)
					local step = if d < ai.closest then -10 elseif d > ai.wingRange then 10 else 0
					local _, d2 = nearest(enemies, x + fx * step, z + fz * step)
					if step == 0 or (step > 0 and (d2 >= d or d2 < ai.closest)) then
						break
					end
					x, z = x + fx * step, z + fz * step
				end
			end
			x, z = passable(state, x, z, pivot.x, pivot.z)
			local old = b.slots[r.id]
			if enemies and old and RegimentSim.distance(old.x, old.z, x, z) <= ai.enemyMoved then
				local _, d = nearest(enemies, old.x, old.z)
				if d >= ai.closest and d <= ai.wingRange then
					x, z = old.x, old.z -- on its way to a place that will still do
				end
			end
			if enemies and passes(enemies, r.x, r.z, x, z, ai.closest * 0.7) then
				-- The way to its place goes past their muskets: it comes on at the nearest of them instead.
				local e, d = nearest(enemies, r.x, r.z)
				local ex, ez = RegimentSim.center(e :: Regiment)
				local share = math.min(1, ai.attackRange / math.max(d, 1))
				x, z = passable(state, ex + (r.x - ex) * share, ez + (r.z - ez) * share, r.x, r.z)
			end
			slots[r.id] = { x = x, z = z, facing = facing }
			i += way
		end
	end
	local sx, sz = 0, 0
	for _, r in order do
		sx += slots[r.id].x
		sz += slots[r.id].z
	end
	setLine(b, order, slots, { x = sx / #order, z = sz / #order, facing = facing })
end

type Job = {
	node: HoldNode,
	value: number, -- 0: nothing to do there
	enemy: number, -- enemy men near it
	enemyFoot: number, -- ... of them on foot
}

-- What each node is worth to this side now, and the enemy's men near it.
local function jobs(state: BattleState, side: number, enemies: { Regiment }): { Job }
	local ai = rulesOf(state)
	local out: { Job } = {}
	for _, n in (state.hold :: SimTypes.Hold).nodes do
		local near = within(enemies, n.x, n.z, ai.threatRange)
		local foot = 0
		for _, e in near do
			foot += if e.role == "Cavalry" then 0 else e.strength
		end
		local holder = Objectives.holder(n)
		local value = 0
		if holder ~= side then
			value = n.worth * (if holder == 0 then 1 else 2) -- taking theirs swings twice its worth
		elseif #near > 0 or n.up < 1 then
			value = n.worth * 1.5
		end
		table.insert(out, { node = n, value = value, enemy = men(near), enemyFoot = foot })
	end
	return out
end

local function jobOf(list: { Job }, nodeId: number?): Job?
	for _, job in list do
		if job.node.id == nodeId then
			return job
		end
	end
	return nil
end

type Field = { -- what every group looks at this plan
	jobs: { Job },
	enemies: { Regiment },
	enemyFoot: { Regiment }, -- and guns: what a line halts for
	players: { Regiment },
	taken: { [number]: number }, -- node id -> the group already on it
}

--[[
	How good a node is for a group: its worth times the chance of winning it, less the march, more
	when a player is there or going there (working with him), less when another group is on it.
]]
local function score(state: BattleState, f: Field, b: Brigade, job: Job, own: number, x: number, z: number): number
	if job.value <= 0 or own < b.least then
		return 0
	end
	local ai = rulesOf(state)
	local n = job.node
	local with = 0
	for _, r in f.players do
		local move = r.move
		if
			RegimentSim.distance(if move then move.x else r.x, if move then move.z else r.z, n.x, n.z) <= ai.withRange
		then
			with += r.strength
		end
	end
	local chance = (own + with) / math.max(own + with + job.enemy, 1)
	local speed = state.balance.movement.speeds[(if b.kind == "horse" then "Cavalry" else "Line") :: SimTypes.Role]
	local seconds = RegimentSim.distance(x, z, n.x, n.z) / (speed * state.balance.stamina.walk)
	local s = job.value * chance - seconds / ai.travelSeconds + (if with > 0 then ai.withPlayer else 0)
	local other = f.taken[n.id]
	if other and other ~= b.id then
		s -= ai.sameNode
	end
	if b.kind == "horse" and (job.enemyFoot > 0 or passes(f.enemyFoot, x, z, n.x, n.z, ai.standRange)) then
		s -= ai.horseAvoids
	end
	if b.kind == "horse" and job.enemy >= own then
		s -= ai.horseMeets
	end
	return s + (b.taste[n.id] or 0)
end

local function give(b: Brigade, state: BattleState, objective: Objective)
	local was = b.objective
	if was == nil or was.node ~= objective.node or was.kind ~= objective.kind then
		if was == nil or was.node ~= objective.node then
			b.since = state.time
			b.phase, b.phaseAt = "march", state.time
			b.laidAt = -math.huge
			b.quietAt = state.time
		end
		b.objective = objective
	end
end

-- Does the group keep its objective? If not, the best node there is (nil: nothing to do anywhere).
local function review(state: BattleState, p: Planner, f: Field, b: Brigade, own: number, x: number, z: number)
	local ai = rulesOf(state)
	local objective = b.objective
	local current = if objective then jobOf(f.jobs, objective.node) else nil
	local done, lost = true, false
	if objective and current then
		if current.enemy > 0 then
			b.quietAt = state.time
		end
		-- A banner taken: it is done once no enemy has been near for a moment.
		local ours = Objectives.holder(current.node) == p.side and current.node.up >= 1
		done = ours and state.time - b.quietAt >= ai.quietSeconds
		lost = own < ai.lostShare * current.enemy
	end
	local best: Job?, bestScore = nil, if b.kind == "horse" then ai.horseLeast else ai.leastGain
	for _, job in f.jobs do
		local s = score(state, f, b, job, own, x, z)
		if s > bestScore then
			best, bestScore = job, s
		end
	end
	local change = done or lost
	if not change and current and best and state.time - b.since >= ai.commitSeconds then
		change = bestScore > score(state, f, b, current, own, x, z) + ai.sticky
	end
	if change and best then
		local n = best.node
		give(b, state, {
			kind = if Objectives.holder(n) == p.side then "defend" else "take",
			node = n.id,
			x = n.x,
			z = n.z,
		})
	elseif objective and current then
		objective.kind = if Objectives.holder(current.node) == p.side then "defend" else "take"
	end
	return best ~= nil
end

local function setPhase(b: Brigade, state: BattleState, phase: Phase)
	if b.phase ~= phase then
		b.phase, b.phaseAt = phase, state.time
	end
end

-- The strongest body of the brigade standing together, and the rest: those coming up from the camp,
-- or a few last men the others have left behind. Last time's body is preferred a little, so that two
-- halves of about the same strength don't take turns at being the line.
-- A player among them counts: he may be the link between the two ends of the line.
local function gathered(
	b: Brigade,
	own: { Regiment },
	guests: { Regiment },
	range: number
): ({ Regiment }, { Regiment })
	local list = table.clone(own)
	table.move(guests, 1, #guests, #list + 1, list)
	local best: { Regiment }, bestMen = {}, 0
	for _, r in list do
		local near = within(list, r.x, r.z, range)
		local total = 0
		for _, o in near do
			total += o.strength * (if b.body[o.id] then 1.4 else 1)
		end
		if total > bestMen then
			best, bestMen = near, total
		end
	end
	b.body = {}
	local together: { Regiment } = {}
	for _, r in best do
		b.body[r.id] = true
		if table.find(own, r) then
			table.insert(together, r)
		end
	end
	if #together == 0 then
		together = table.clone(own)
	end
	local away: { Regiment } = {}
	for _, r in own do
		if not table.find(together, r) then
			table.insert(away, r)
		end
	end
	return together, away
end

-- A regiment that came through a gap may still stand in column, and a column hardly fires.
local function deploy(state: BattleState, r: Regiment)
	if r.formation == "Column" and r.formingTo == nil and not state.inMelee[r.id] then
		table.insert(
			state.orders,
			{ regimentId = r.id, kind = "Formation", order = { kind = "Formation", formation = "Line" } }
		)
	end
end

local function halt(p: Planner, state: BattleState, r: Regiment)
	deploy(state, r)
	if r.move ~= nil and r.charge == nil and r.lockedSince == nil then
		local m = p.memory[r.id]
		if m then
			m.issuedSlot = nil -- so AIPlanner sends it on again when it should
		end
		table.insert(state.orders, { regimentId = r.id, kind = "Halt", order = { kind = "Halt" } })
	end
end

local function here(r: Regiment, facing: number?): Slot
	return { x = r.x, z = r.z, facing = facing or r.facing }
end

-- One foot brigade, once a plan: its objective, its line, and every regiment's slot.
local function foot(p: Planner, state: BattleState, f: Field, b: Brigade, own: { Regiment }, guests: { Regiment })
	local ai = rulesOf(state)
	local run = p.run :: { [number]: boolean }
	local together, away = gathered(b, own, guests, ai.together)
	local px, pz = middle(together)
	local line = table.clone(together) -- the regiments with a place in it now
	for _, r in guests do
		table.insert(line, r)
	end
	local strength = men(line)
	-- He halts among them: they form on him.
	local pivotGuest: Regiment? = nil
	for _, r in guests do
		if r.move == nil and r.charge == nil and r.formation == "Line" then
			pivotGuest = pivotGuest or r
		end
	end
	-- (who the line is for: when this changes it is worked out again)
	local present = ""
	for _, r in line do
		present ..= r.id .. ","
	end
	if pivotGuest then
		present ..= `on {pivotGuest.id} at {pivotGuest.x // 40} {pivotGuest.z // 40}`
	end
	local member: { [number]: Slot } = {}

	-- 1. In range: the whole line halts and fires.
	local contact: Regiment?, contactD, lead = nil, math.huge, nil :: Regiment?
	for _, r in together do
		local range = if b.phase == "fight" then ai.leaveRange else ai.standRange
		local e, d = inRange(state, r, f.enemyFoot, range)
		if e and d < contactD then
			contact, contactD, lead = e, d, r
		end
	end
	local fighting = false
	if contact and lead then
		local group = within(f.enemyFoot, contact.x, contact.z, ai.meetRange)
		local gx, gz = middle(group)
		local facing = RegimentSim.headingTo(px, pz, gx, gz)
		local fresh = b.phase ~= "fight"
		setPhase(b, state, "fight")
		b.contactAt = state.time
		fighting = true
		local turned = b.line and math.abs(RegimentSim.angleDiff(facing, b.line.facing)) > math.rad(ai.faceDeg)
		local moved = RegimentSim.distance(gx, gz, b.enemyX, b.enemyZ) > ai.enemyMoved
		if fresh or (state.time - b.laidAt >= ai.dressSeconds and (turned or moved or present ~= b.laidFor)) then
			-- (keeping its front if that is near enough: a small turn moves the wings a long way)
			dress(state, b, line, pivotGuest or lead, if turned or b.line == nil then facing else b.line.facing, group)
			b.laidAt, b.laidFor, b.enemyX, b.enemyZ = state.time, present, gx, gz
			if fresh then
				for _, r in together do
					-- They all stop dead; AIPlanner sends one on again if its place is far off.
					halt(p, state, r)
				end
			end
		end
	elseif b.phase == "fight" then
		-- (smoke, a house in between, the last man down: wait a little before marching off)
		if state.time - b.contactAt < ai.quietSeconds then
			fighting = true
		else
			setPhase(b, state, "march")
			b.laidAt = -math.huge
		end
	end

	-- 2. Otherwise: on to the objective.
	if not fighting then
		b.least = rulesOfMode(state).minStrength * together[1].startingStrength
		review(state, p, f, b, strength, px, pz)
		local objective = b.objective
		if objective == nil then
			-- Nothing to do anywhere: stand at the node of ours nearest the enemy, in line.
			local ex, ez = px, pz
			if #f.enemies > 0 then
				ex, ez = middle(f.enemies)
			end
			local post, postD = nil :: HoldNode?, math.huge
			for _, job in f.jobs do
				local other = f.taken[job.node.id]
				local d = RegimentSim.distance(job.node.x, job.node.z, ex, ez)
					+ (if other and other ~= b.id then 1e4 else 0) -- (two lines in one place get tangled)
				if d < postD then
					post, postD = job.node, d
				end
			end
			local n = post :: HoldNode
			give(b, state, { kind = "defend", node = n.id, x = n.x, z = n.z })
			objective = b.objective
		end
		local o = objective :: Objective
		local job = jobOf(f.jobs, o.node) :: Job
		local n = job.node
		-- The enemy to beat: the foot at the node, nearest to us first, or any close by.
		local there = within(f.enemyFoot, n.x, n.z, ai.threatRange)
		local foe = nearest(if #there > 0 then there else within(f.enemyFoot, px, pz, ai.meetRange), px, pz)
		local group = if foe then within(f.enemyFoot, foe.x, foe.z, ai.together) else {}
		local arrived = b.phase == "hold"
		-- At its node and nobody in the circle: it stands and lets them come.
		local stands = arrived and not n.contested
		local sinceLaid = state.time - b.laidAt
		-- (they answer a player sooner: he is looking at them)
		local joined = present ~= b.laidFor and sinceLaid >= (if #guests > 0 then ai.guestSeconds else ai.dressSeconds)
		local ready = true
		for _, r in together do
			local s = b.slots[r.id]
			ready = ready and s ~= nil and RegimentSim.distance(r.x, r.z, s.x, s.z) <= ai.readyWithin
		end
		if #group > 0 and not stands then
			local gx, gz = middle(group)
			local back = RegimentSim.headingTo(gx, gz, px, pz)
			local bx, bz = RegimentSim.forward(back)
			local moved = RegimentSim.distance(gx, gz, b.enemyX, b.enemyZ) > ai.enemyMoved
				and sinceLaid >= ai.dressSeconds
			local outnumbered = strength < ai.waitShare * men(group) and #line < b.size
			if b.phase ~= "form" and b.phase ~= "attack" then
				setPhase(b, state, if RegimentSim.distance(px, pz, gx, gz) > ai.formUp then "form" else "attack")
				moved = true
			elseif b.phase == "form" and sinceLaid > 0 and not moved then
				local waited = state.time - b.phaseAt
				if
					(ready and not outnumbered)
					or waited >= (if outnumbered then ai.waitSeconds else ai.formSeconds)
				then
					setPhase(b, state, "attack")
					moved = true
				end
			end
			-- In its place and still nobody in sight (a house in between): closer.
			local press = b.phase == "attack" and ready and sinceLaid >= ai.dressSeconds
			if moved or joined or press then
				-- Going in, the line's middle is on theirs; close enough that the wings are in range.
				local off = ai.formUp
				if b.phase == "attack" then
					local half = math.max(#line - #group, 0) * 55
					off = math.clamp(math.sqrt(math.max(ai.wingRange ^ 2 - half ^ 2, 0)), ai.closest, ai.attackRange)
					off = if press then ai.closest * 0.8 else off
				end
				lay(state, b, line, gx + bx * off, gz + bz * off, back + math.pi)
				b.laidAt, b.laidFor, b.enemyX, b.enemyZ = state.time, present, gx, gz
			end
		else
			if b.phase == "form" or b.phase == "attack" then
				setPhase(b, state, "march")
				b.laidAt = -math.huge
				sinceLaid = math.huge
			end
			-- Which way to face there: the nearest enemy foot, or the way we came.
			local e, d = nearest(f.enemyFoot, n.x, n.z)
			local facing: number
			if e and d <= ai.faceRange then
				local ex, ez = RegimentSim.center(e)
				facing = RegimentSim.headingTo(n.x, n.z, ex, ez)
			elseif pivotGuest then
				facing = pivotGuest.facing
			elseif not arrived and RegimentSim.distance(px, pz, n.x, n.z) > 60 then
				facing = RegimentSim.headingTo(px, pz, n.x, n.z)
			else
				facing = if b.line then b.line.facing else if p.side == 1 then 0 else math.pi
			end
			local turned = arrived
				and b.line ~= nil
				and sinceLaid >= ai.dressSeconds
				and e ~= nil
				and d <= ai.meetRange
				and math.abs(RegimentSim.angleDiff(facing, (b.line :: Slot).facing)) > math.rad(ai.faceDeg)
			if sinceLaid == math.huge or joined or turned then
				local guest = pivotGuest
				if guest and distanceTo(guest, n.x, n.z) <= ai.guestCircle then
					dress(state, b, line, guest, facing)
				else
					lay(state, b, line, n.x, n.z, facing, ai.circle)
				end
				b.laidAt, b.laidFor = state.time, present
				ready = false
			end
			if ready then
				setPhase(b, state, "hold")
			end
		end
	end

	if fighting or b.phase == "hold" then
		for _, r in together do
			if r.move == nil then
				deploy(state, r)
			end
		end
	end

	-- 3. Everyone's slot. One well ahead of the line stands until the others are level again; one
	-- that is behind steps out. (Straight-line distance left to go: near enough.)
	local least, most = math.huge, 0
	for _, r in together do
		local s = b.slots[r.id]
		if s then
			member[r.id] = s
			local left = RegimentSim.distance(r.x, r.z, s.x, s.z)
			least = math.min(least, left)
			most = math.max(most, if r.move == nil and r.formation == "Square" then 0 else left)
		end
	end
	-- With a player among them they keep his pace, and wait for him while he is coming along.
	local fresh = true
	for _, r in guests do
		local s = b.slots[r.id]
		if r.move and s then
			most = math.max(most, RegimentSim.distance(r.x, r.z, s.x, s.z))
		end
		fresh = fresh and (r.running or r.move == nil) -- (one standing still doesn't hold them to the walk)
	end
	for _, r in together do
		fresh = fresh
			and r.stamina >= (if r.running then state.balance.stamina.minRun else state.balance.stamina.aiRunAbove)
	end
	for _, r in together do
		local s = member[r.id]
		if s == nil then
			continue
		end
		local left = RegimentSim.distance(r.x, r.z, s.x, s.z)
		local ahead = most - left
		local marching = not fighting and b.phase ~= "hold"
		if marching and left > state.balance.ai.atSlot then
			if ahead > ai.waitAhead then
				b.waiting[r.id] = true
			elseif ahead < ai.waitAhead * 0.4 then
				b.waiting[r.id] = nil
			end
		else
			b.waiting[r.id] = nil
		end
		if b.waiting[r.id] then
			halt(p, state, r)
			p.slots[r.id] = here(r)
		else
			p.slots[r.id] = s
		end
		-- A long march is run by all of them or by none; whoever is behind may always run.
		run[r.id] = (fresh and least > state.balance.stamina.aiRunBeyond)
			or (left > least + ai.behind and left > most - ai.behind)
	end

	-- 4. Those coming up (from the camp, mostly) go to the nearer end of the line. On the way one
	-- stands and fires at an enemy in range rather than march past it.
	local ln = b.line
	for _, r in away do
		local m = p.memory[r.id]
		local e = inRange(state, r, f.enemyFoot, ai.standRange)
		if e then
			local ex, ez = RegimentSim.center(e)
			if m == nil or m.stoodAt == nil then
				halt(p, state, r)
				p.slots[r.id] = here(r, RegimentSim.headingTo(r.x, r.z, ex, ez))
			end
			if m then
				m.stoodAt = state.time
			end
		elseif not (m and m.stoodAt and state.time - m.stoodAt < ai.quietSeconds) and ln then
			local rx, rz = RegimentSim.right(ln.facing)
			local way = if (r.x - ln.x) * rx + (r.z - ln.z) * rz >= 0 then 1 else -1
			local out = lineWidth(r) / 2 + state.balance.ai.lineGap
			for _, o in line do
				local s = b.slots[o.id]
				if s then
					local l = ((s.x - ln.x) * rx + (s.z - ln.z) * rz) * way
					out = math.max(out, l + (lineWidth(o) + lineWidth(r)) / 2 + state.balance.ai.lineGap)
				end
			end
			local x, z = passable(state, ln.x + rx * way * out, ln.z + rz * way * out, ln.x, ln.z)
			local was = p.slots[r.id]
			if was == nil or (m and m.stoodAt) or RegimentSim.distance(was.x, was.z, x, z) > ai.enemyMoved then
				p.slots[r.id] = { x = x, z = z, facing = ln.facing }
			end
			if m then
				m.stoodAt = nil
			end
			run[r.id] = distanceTo(r, x, z) > state.balance.stamina.aiRunBeyond
		end
		local s = p.slots[r.id]
		if s then
			b.slots[r.id] = s
			if not table.find(b.members, r.id) then
				table.insert(b.members, r.id)
			end
		end
	end
end

-- One horse regiment: an empty node, or the flank.
local function horse(p: Planner, state: BattleState, f: Field, b: Brigade, r: Regiment, escort: Brigade?)
	local ai = rulesOf(state)
	local cx, cz = RegimentSim.center(r)
	b.members = { r.id }
	if state.time < b.restUntil then
		return
	end
	local objective = b.objective
	local job = if objective then jobOf(f.jobs, objective.node) else nil
	-- Enemy foot at its node: no place for horse, unless its own foot is there too.
	if job and job.enemyFoot > 0 and state.time - b.since > ai.quietSeconds then
		b.objective, job = nil, nil
	end
	b.least = rulesOfMode(state).minStrength * r.startingStrength
	if r.strength < b.least and objective and objective.kind ~= "cover" then
		b.objective = nil
	end
	-- On cover it stays with the foot a while before it rides off again.
	local covering = objective ~= nil and objective.kind == "cover" and state.time - b.since < ai.coverSeconds
	local some = not covering and review(state, p, f, b, r.strength, cx, cz)
	objective = b.objective
	if some then
		b.idleSince = state.time
	elseif objective and objective.kind ~= "cover" and state.time - b.idleSince < ai.dressSeconds then
		return -- its node is safe and nothing else wants it: it breathes, and lets something come up
	end
	if objective and objective.kind ~= "cover" then
		local n = (jobOf(f.jobs, objective.node) :: Job).node
		if some or Objectives.holder(n) ~= p.side or n.up < 1 then
			local s = b.line
			if s == nil or b.laidAt == -math.huge then
				b.laidAt = state.time
				b.line = { x = n.x, z = n.z, facing = RegimentSim.headingTo(cx, cz, n.x, n.z) }
				b.slots = { [r.id] = b.line :: Slot }
				p.slots[r.id] = b.line :: Slot
			end
			setPhase(b, state, if distanceTo(r, n.x, n.z) <= ai.circle then "hold" else "march")
			return
		end
	end
	-- Cover: off the brigade's flank; once it is firing and has thinned one of them, off that one's.
	local line = if escort then escort.line else nil
	local x, z, facing: number
	-- (Near a full line it only makes them form square, which no horse can break.)
	local foe: Regiment? = nil
	if escort and line and escort.phase == "fight" then
		for _, e in within(f.enemyFoot, line.x, line.z, ai.meetRange) do
			if
				e.formation ~= "Square"
				and e.formingTo ~= "Square"
				and e.strength <= ai.horseStrikes * e.startingStrength
			then
				foe = if foe == nil or e.strength < foe.strength then e else foe
			end
		end
	end
	if foe then
		local ex, ez = RegimentSim.center(foe)
		local erx, erz = RegimentSim.right(foe.facing)
		local side = if (r.x - ex) * erx + (r.z - ez) * erz >= 0 then 1 else -1
		x, z = passable(state, ex + erx * side * ai.flankOut, ez + erz * side * ai.flankOut, r.x, r.z)
		facing = RegimentSim.headingTo(x, z, ex, ez)
	elseif escort and line then
		local rx, rz = RegimentSim.right(line.facing)
		local fx, fz = RegimentSim.forward(line.facing)
		local half = 0
		for _, s in escort.slots do
			half = math.max(half, math.abs((s.x - line.x) * rx + (s.z - line.z) * rz))
		end
		local side = if (r.x - line.x) * rx + (r.z - line.z) * rz >= 0 then 1 else -1
		local out, back = side * (half + ai.coverOut), ai.coverBack
		x, z = passable(state, line.x + rx * out - fx * back, line.z + rz * out - fz * back, line.x, line.z)
		facing = line.facing
	else
		return
	end
	local was = b.line
	local stale = was == nil or RegimentSim.distance(was.x, was.z, x, z) > ai.enemyMoved
	local resumes = b.laidAt == -math.huge
	if
		objective == nil
		or objective.kind ~= "cover"
		or resumes
		or (stale and state.time - b.laidAt >= ai.dressSeconds)
	then
		if objective == nil or objective.kind ~= "cover" then
			b.since = state.time
		end
		b.objective = { kind = "cover", node = nil, x = x, z = z }
		b.laidAt = state.time
		b.line = { x = x, z = z, facing = facing }
		b.slots = { [r.id] = b.line :: Slot }
		p.slots[r.id] = b.line :: Slot
	end
	setPhase(b, state, if distanceTo(r, x, z) <= 30 then "hold" else "march")
end

local function newBrigade(p: Planner, state: BattleState, id: number, kind: "foot" | "horse"): Brigade
	-- The map is a mirror, so without this both generals would always want the same node, and meet
	-- there every time.
	local ai = rulesOf(state)
	local taste: { [number]: number } = {}
	for _, n in (state.hold :: SimTypes.Hold).nodes do
		taste[n.id] = p.rng:range(0, if kind == "horse" then ai.horseTaste else ai.taste)
	end
	return {
		taste = taste,
		id = id,
		kind = kind,
		members = {},
		objective = nil,
		phase = "march",
		line = nil,
		slots = {},
		since = state.time,
		phaseAt = state.time,
		laidAt = -math.huge,
		laidFor = "",
		enemyX = 0,
		enemyZ = 0,
		contactAt = -math.huge,
		quietAt = state.time,
		restUntil = -math.huge,
		idleSince = state.time,
		waiting = {},
		size = 0,
		least = 0,
		body = {},
	}
end

local function brigade(list: { Brigade }, id: number): Brigade?
	for _, b in list do
		if b.id == id then
			return b
		end
	end
	return nil
end

--[[
	Which brigade each regiment belongs to, for good: at the start the foot is cut from left to right
	into as few brigades as hold it. One a player gives up goes to the smallest.
]]
local function enlist(p: Planner, state: BattleState, all: { Regiment })
	local ai = rulesOf(state)
	local homes = p.homes or {}
	local list = p.brigades or {}
	p.homes, p.brigades = homes, list
	local walkers: { Regiment } = {}
	for _, r in all do
		if r.role == "Cavalry" then
			if homes[r.id] == nil then
				homes[r.id] = HORSE_IDS + r.id
				table.insert(list, newBrigade(p, state, HORSE_IDS + r.id, "horse"))
			end
		else
			table.insert(walkers, r)
		end
	end
	if #walkers == 0 then
		return
	end
	if brigade(list, 1) == nil then
		local count = math.ceil(#walkers / ai.brigadeFoot)
		local order = inOrder(walkers, if p.side == 1 then 0 else math.pi)
		for i, r in order do
			homes[r.id] = math.ceil(i * count / #order)
		end
		for id = 1, count do
			table.insert(list, id, newBrigade(p, state, id, "foot"))
		end
	end
	for _, r in walkers do
		if homes[r.id] == nil then
			local sizes: { [number]: number } = {}
			for _, o in walkers do
				local h = homes[o.id]
				if h then
					sizes[h] = (sizes[h] or 0) + 1
				end
			end
			local best = 1
			for _, b in list do
				if b.kind == "foot" and (sizes[b.id] or 0) < (sizes[best] or 0) then
					best = b.id
				end
			end
			homes[r.id] = best
		end
	end
end

-- A player's regiment is in the line of the nearest brigade while it is near it.
local function guestsOf(p: Planner, state: BattleState, players: { Regiment }, own: { [number]: { Regiment } })
	local ai = rulesOf(state)
	local homes = p.homes :: { [number]: number }
	local guests: { [number]: { Regiment } } = {}
	for _, r in players do
		local best, bestD = nil :: number?, math.huge
		for _, b in p.brigades :: { Brigade } do
			if b.kind == "foot" and own[b.id] and isFoot(r) then
				local _, d = nearest(own[b.id], r.x, r.z)
				-- (once in, he may stray a little farther before they give up his place)
				if d <= (if homes[r.id] == b.id then ai.guestLeaves else ai.guestJoins) and d < bestD then
					best, bestD = b.id, d
				end
			end
		end
		homes[r.id] = best :: any
		if best then
			guests[best] = guests[best] or {}
			table.insert(guests[best], r)
		end
	end
	return guests
end

-- In contact but neither charging nor in a brawl: two lines whose ends touch. After a few seconds
-- it steps back, facing the enemy, and is free again.
local function drawApart(p: Planner, state: BattleState, b: Brigade, r: Regiment, m: any, enemies: { Regiment })
	local ai = rulesOf(state)
	if not state.inMelee[r.id] or r.brawl ~= nil or r.charge ~= nil or r.lockedSince ~= nil then
		m.touchingSince = nil
		return
	end
	m.touchingSince = m.touchingSince or state.time
	local enemy = nearest(enemies, r.x, r.z)
	if enemy and state.time - m.touchingSince >= ai.touchSeconds then
		m.touchingSince = nil
		local ex, ez = RegimentSim.center(enemy)
		local h = RegimentSim.headingTo(ex, ez, r.x, r.z)
		local fx, fz = RegimentSim.forward(h)
		local x, z = passable(state, r.x + fx * ai.drawApart, r.z + fz * ai.drawApart, r.x, r.z)
		m.issuedSlot = nil
		if b.kind == "horse" then
			-- It breathes there, and may charge again, before it rides on.
			b.restUntil = state.time + ai.restSeconds
			p.slots[r.id] = { x = x, z = z, facing = h + math.pi }
			b.laidAt = -math.huge
		elseif b.phase == "fight" then
			-- That is its place now: sent back to the old one it would walk straight into them again.
			local slot = { x = x, z = z, facing = h + math.pi }
			p.slots[r.id], b.slots[r.id] = slot, slot
			m.issuedSlot, m.issuedAt = slot, state.time
		end
		table.insert(
			state.orders,
			{ regimentId = r.id, kind = "Move", order = { kind = "Move", x = x, z = z, facing = h + math.pi } }
		)
	end
end

function HoldPlanner.plan(p: Planner, state: BattleState)
	local hold = state.hold :: SimTypes.Hold
	local ai = hold.rules.ai
	p.nextPlanAt = state.time + ai.planSeconds
	local all: { Regiment }, players: { Regiment } = {}, {}
	local enemies: { Regiment }, enemyFoot: { Regiment } = {}, {}
	for _, r in state.regiments do
		if r.side == p.side then
			if skipped(p, r) then
				if r.strength > 0 and r.moraleState ~= "Spent" then
					table.insert(players, r)
				end
				p.slots[r.id] = nil
			else
				table.insert(all, r) -- the fallen too: they come back to their brigade
			end
		elseif r.strength > 0 and r.moraleState ~= "Spent" then
			table.insert(enemies, r)
			if r.role ~= "Cavalry" then
				table.insert(enemyFoot, r)
			end
		end
	end
	-- (the battle turns its list round every other tick, so neither side always goes first)
	for _, list in { all, players, enemies, enemyFoot } do
		table.sort(list, function(a: Regiment, b: Regiment): boolean
			return a.id < b.id
		end)
	end
	enlist(p, state, all)
	local homes = p.homes :: { [number]: number }
	local list = p.brigades :: { Brigade }
	local own: { [number]: { Regiment } } = {}
	for _, r in all do
		if r.strength > 0 and r.moraleState ~= "Spent" then
			local home = homes[r.id]
			own[home] = own[home] or {}
			table.insert(own[home], r)
		else
			p.slots[r.id] = nil
			local m = p.memory[r.id]
			if m then
				m.issuedSlot, m.stoodAt = nil, nil
			end
		end
	end
	local guests = guestsOf(p, state, players, own)
	local field: Field = {
		jobs = jobs(state, p.side, enemies),
		enemies = enemies,
		enemyFoot = enemyFoot,
		players = players,
		taken = {},
	}
	p.run = {}
	for _, b in list do
		local o = b.objective
		if o and o.node and own[b.id] then
			field.taken[o.node] = field.taken[o.node] or b.id
		end
	end
	for _, b in list do
		b.size = #(guests[b.id] or {})
		for _, r in all do
			b.size += if homes[r.id] == b.id then 1 else 0
		end
	end
	for _, b in list do
		local mine = own[b.id]
		if mine == nil then
			-- All down: when they come back they start afresh.
			b.members, b.slots, b.line, b.objective = {}, {}, nil, nil
			b.phase, b.laidAt = "march", -math.huge
		elseif b.kind == "foot" then
			foot(p, state, field, b, mine, guests[b.id] or {})
		else
			local escort: Brigade?, escortD = nil, math.huge
			for _, o in list do
				local line = o.line
				if o.kind == "foot" and line then
					local d = distanceTo(mine[1], line.x, line.z)
					if d < escortD then
						escort, escortD = o, d
					end
				end
			end
			horse(p, state, field, b, mine[1], escort)
		end
		local o = b.objective
		if o and o.node then
			field.taken[o.node] = b.id
		end
	end
	local nodes: { [number]: number } = {}
	for _, b in list do
		for _, r in own[b.id] or {} do
			nodes[r.id] = if b.objective and b.objective.node then b.objective.node else 0
			local m = p.memory[r.id]
			if m then
				drawApart(p, state, b, r, m, enemies)
			end
		end
	end
	p.nodes = nodes
end

return HoldPlanner
