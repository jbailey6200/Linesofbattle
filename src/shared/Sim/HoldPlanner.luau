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
	Since Dec 23 the foot pairs go by the pair list of docs/ai-decision-tree.md (HoldPlanner.choose,
	Balance.ai.tree): close up, fighting retreat, hold ground, help, fight, take a free node, walk
	toward the enemy. A player's pair follows him ("With you as the partner": withPlayer).
	A place in the line is worked out once and then stands until something real changes (the enemy
	moved, a regiment fell or came up), never every plan: that was the wandering.
	Deterministic: brigades, regiments and nodes in order; the only draws are from the planner's Rng.
]]

local Charge = require("./Charge")
local Formations = require("./Formations")
local Grid = require("./Grid")
local Objectives = require("./Objectives")
local Odds = require("./Odds")
local Path = require("./Path")
local RegimentSim = require("./RegimentSim")
local Rng = require("./Rng")
local SimTypes = require("./SimTypes")
local Targeting = require("./Targeting")
local Visibility = require("./Visibility")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState
type HoldNode = SimTypes.HoldNode
type Slot = { x: number, z: number, facing: number }
type Band = Odds.Band

local HoldPlanner = {}

export type Objective = {
	kind: "take" | "defend" | "cover" | "attack", -- cover: horse, on the flank of the foot; attack: an enemy pair
	node: number?, -- the node's id (nil for cover and attack)
	x: number, -- where it is, for an arrow on the map
	z: number,
}
export type Phase =
	"march" -- to its objective
	| "form" -- forming up out of range, or waiting there for the rest
	| "attack" -- going in, in line
	| "fight" -- halted, firing
	| "hold" -- standing at its objective
	| "follow" -- a player's pair: going with him where he goes
	| "stand" -- holding ground, Behind (line 3 of the pair list)
	| "retreat" -- a fighting retreat, Swamped (line 2)
export type Role =
	"fire" -- foot standing (and firing when anything is in range)
	| "move" -- on the march
	| "charge"
	| "cover" -- horse standing off its partner's flank
	| "down" -- waiting to come back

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
	partners: { number }, -- the whole pair: members, its partner horse, and those down
	roles: { [number]: Role }, -- what each of them is doing now
	partnerOf: number?, -- horse: the foot pair it rides with (nil: on its own)
	waitingFor: number?, -- a player its regiments stand and wait for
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
	waited: number, -- seconds it has waited for its player since he was last with it
	follow: boolean, -- its player went off: it goes with him
	pivotId: number?, -- a player the line was last formed on
	gapAt: { [number]: Slot }, -- a player's last place in the gap
	-- The pair list (docs/ai-decision-tree.md, Step 2), chosen every plan:
	odds: number, -- our power / theirs within ai.odds.radius (math.huge: no enemy near)
	band: Band,
	step: number, -- the line of the list it is on, 1 to 7 (0: a player leads it)
	why: string, -- ... in plain words: "fighting the 4th", "taking the windmill"
	doing: { key: string, who: string }, -- ... as a Strings.Hold.Doing key and the name in it
	helping: number?, -- the pair it is going to help
	calling: boolean, -- Behind or Swamped: it calls for help
	retreating: boolean, -- on a fighting retreat
	-- (and the general's notes for them)
	stepWas: number,
	mid: { x: number, z: number }, -- its foot's middle (and its player's)
	enemyD: number, -- studs to the nearest enemy foot
	player: number?, -- the player who leads it
	friendId: number?, -- the nearest friendly pair
	freeNode: HoldNode?, -- line 6: the free node it is the nearest pair to
	retreat: Retreat?,
	retreatAt: number, -- when its last fighting retreat began
	openSide: number, -- with a player: 1 his right, -1 his left (0: not chosen yet)
	joined: number?, -- with a player: the regiment he charges that it charged with him
	closedUntil: number, -- closed up (each in its place) until then, even with a gap
	stepAt: number, -- when it went on to its line of the list (steadiness)
	closedGap: number?, -- the widest gap it last closed up to (a house between them)
	bandPending: { band: Band, since: number }?, -- the band it is about to take, and since when
}

type Retreat = { done: number, stepping: boolean, stepAt: number, arrivedAt: number }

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
	pairOf: { [number]: number }?, -- a player's regiment -> his pair (brigade id)
	startAt: { [number]: Slot }?, -- where a player's regiment was first seen
	partners: { [number]: number }?, -- horse regiment id -> the foot regiment it rides with (HorsePlan)
	roles: { [number]: Role }?, -- regiment id -> what it does now in its pair (HorsePlan)
	bands: { [number]: Band }?, -- regiment id -> its pair's Odds band (AIPolicy, HorsePlan)
	pairTarget: { [number]: number }?, -- regiment id -> its pair's shared target (AIPolicy, HorsePlan)
	answers: { [number]: number }?, -- the last plan's help answers, helper pair -> caller (steadiness)
	light: { [number]: any }?, -- light regiment id -> its skirmish memo (lightPlace: why, at, since, urgentUntil)
}

local pairList: (...any) -> ()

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
	A player's place in a line whose AI regiments stand at `placed` (their places and widths): the gap
	between two of them wide enough for him, or off one end, never on top of one. Of those, the one
	nearest his last place `prev`, or nearest him at (x, z) when he has none, so it doesn't hop about.
	(In Studio, Dec 22, his place came out 7 studs from an ally that stood firing where it was.)
]]
function HoldPlanner.gapSlot(
	line: Slot,
	placed: { { x: number, z: number, width: number } },
	width: number,
	gap: number,
	x: number,
	z: number,
	prev: Slot?
): Slot
	local fx, fz = RegimentSim.forward(line.facing)
	local rx, rz = RegimentSim.right(line.facing)
	local items: { { lat: number, ahead: number, width: number } } = {}
	for _, s in placed do
		local dx, dz = s.x - line.x, s.z - line.z
		table.insert(items, { lat = dx * rx + dz * rz, ahead = dx * fx + dz * fz, width = s.width })
	end
	if #items == 0 then
		return { x = line.x, z = line.z, facing = line.facing }
	end
	table.sort(items, function(a, b): boolean
		return a.lat < b.lat
	end)
	local spots: { { lat: number, ahead: number } } = {}
	local first, last = items[1], items[#items]
	table.insert(spots, { lat = first.lat - (first.width + width) / 2 - gap, ahead = first.ahead })
	table.insert(spots, { lat = last.lat + (last.width + width) / 2 + gap, ahead = last.ahead })
	for i = 1, #items - 1 do
		local a, b = items[i], items[i + 1]
		local left, right = a.lat + a.width / 2, b.lat - b.width / 2
		if right - left >= width + gap then
			table.insert(spots, { lat = (left + right) / 2, ahead = (a.ahead + b.ahead) / 2 })
		end
	end
	local tx, tz = x, z
	if prev then
		tx, tz = prev.x, prev.z
	end
	local best: Slot, bestD = { x = line.x, z = line.z, facing = line.facing }, math.huge
	for _, s in spots do
		local sx, sz = line.x + rx * s.lat + fx * s.ahead, line.z + rz * s.lat + fz * s.ahead
		local d = RegimentSim.distance(sx, sz, tx, tz)
		if d < bestD then
			best, bestD = { x = sx, z = sz, facing = line.facing }, d
		end
	end
	return best
end

-- At the start a player's pair waits for him (up to ai.startWait s of the battle) until he moves off.
function HoldPlanner.startWaits(time: number, ai: any, movedOff: boolean): boolean
	return time < ai.startWait and not movedOff
end

-- He is `off` studs from the nearest regiment of his pair, and it has waited `waited` s for him
-- already: does it stand and wait (true), or carry on and go to him?
function HoldPlanner.catchUp(off: number, waited: number, ai: any): boolean
	return off > ai.catchFar and waited < ai.catchSeconds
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
				local cx, cz = x - fx * back + rx * along, z - fz * back + rz * along
				-- (Ties go the same way on the map for both sides, not the same way round for each:
				-- Millfield is a mirror, and the two generals must lay mirror images.)
				local cost = math.abs(turn) / 2 + math.abs(back) / 2 + math.abs(along) / 3 + 1e-4 * (cx + math.sin(f))
				if cost >= bestCost then
					continue
				end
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

-- Behind on points, and not gaining on them: the banners bring in no more than theirs.
function HoldPlanner.behind(state: BattleState, side: number): boolean
	local hold = state.hold :: SimTypes.Hold
	local a, b = Objectives.worth(hold)
	local mine, theirs = if side == 1 then a else b, if side == 1 then b else a
	return hold.points[side] < hold.points[3 - side] and mine <= theirs
end

-- Neither ahead on points nor bringing in more with its banners.
function HoldPlanner.notAhead(state: BattleState, side: number): boolean
	local hold = state.hold :: SimTypes.Hold
	local a, b = Objectives.worth(hold)
	local mine, theirs = if side == 1 then a else b, if side == 1 then b else a
	return hold.points[side] <= hold.points[3 - side] and mine <= theirs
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
	side: number,
	jobs: { Job },
	enemies: { Regiment },
	enemyFoot: { Regiment }, -- and guns: what a line halts for
	players: { Regiment },
	taken: { [number]: number }, -- node id -> the group already on it
	pairs: { [number]: Brigade }, -- foot pairs by id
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
	if b.kind == "foot" then
		-- A march past enemy foot that isn't at the node would end in a fight on the way, side on.
		local others: { Regiment } = {}
		for _, e in f.enemyFoot do
			if distanceTo(e, n.x, n.z) > ai.threatRange then
				table.insert(others, e)
			end
		end
		if passes(others, x, z, n.x, n.z, ai.standRange) then
			s -= ai.pathCost
		end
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
	-- Behind on points and on what the banners bring in: the general acts sooner, and for less.
	local behind = HoldPlanner.behind(state, p.side)
	local commit = if behind then ai.commitSeconds * ai.behindCommit else ai.commitSeconds
	if not change and current and best and state.time - b.since >= commit then
		change = bestScore > score(state, f, b, current, own, x, z) + (if behind then ai.behindSticky else ai.sticky)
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
	-- (An auto-column opens into line by itself, a few seconds after it stops: Movement. A formation
	-- order would stand it still 6 s, and the march on through a village would form column again.)
	if r.formation == "Column" and not r.autoColumn and r.formingTo == nil and not state.inMelee[r.id] then
		-- (light infantry opens into its own open order, Balance.ai.light.formation)
		local light = (state.balance.ai :: any).light
		local open = if r.role == "Light" and light then light.formation else "Line"
		table.insert(
			state.orders,
			{ regimentId = r.id, kind = "Formation", order = { kind = "Formation", formation = open } }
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

local function treeOf(state: BattleState): any
	return (state.balance.ai :: any).tree
end

-- How far from the enemy's middle a line goes in, by its Odds.
local function standOff(state: BattleState, band: Band): number
	local t = treeOf(state)
	return t.standOff[band] or t.standOff.Even
end

-- "the 4th": what a regiment is called in the pair's words (regiments have no other names yet).
function HoldPlanner.ordinal(id: number): string
	local tens, ones = id % 100, id % 10
	local suffix = if tens >= 11 and tens <= 13
		then "th"
		elseif ones == 1 then "st"
		elseif ones == 2 then "nd"
		elseif ones == 3 then "rd"
		else "th"
	return `{id}{suffix}`
end

-- What a pair is doing, in plain words (p.brigades[].why, and the player's HUD line through
-- Strings.Hold.Doing, which has the same keys).
HoldPlanner.WORDS = table.freeze({
	CloseUp = "closing up on the {who}",
	Retreat = "retreating to the {who}",
	Hold = "holding ground, calling for help",
	Help = "going to help the {who}",
	Fight = "fighting the {who}",
	Take = "taking the {who}",
	Advance = "marching on the {who}",
	Stand = "standing",
	Wait = "waiting for you",
	Firing = "firing on the {who}",
	Charging = "charging the {who}",
	Marching = "marching with you",
	With = "standing with you",
})

--[[
	The player's HUD line about his pair, "With the 3rd: Even, firing on the 4th", from a pair `b`
	and the words (Strings.Hold: PairLine, Band, Doing). Nil when he has no partner in it.
]]
function HoldPlanner.pairWords(b: any, playerId: number, words: any): string?
	local partner: number? = nil
	for _, id in b.members or {} do
		if id ~= playerId and partner == nil then
			partner = id
		end
	end
	if partner == nil or b.doing == nil then
		return nil
	end
	local doing = string.gsub(words.Doing[b.doing.key] or b.doing.key, "{who}", b.doing.who)
	local text = string.gsub(words.PairLine, "{partner}", HoldPlanner.ordinal(partner))
	text = string.gsub(text, "{band}", words.Band[b.band] or b.band)
	return (string.gsub(text, "{doing}", doing))
end

local function say(b: Brigade, step: number, key: string, who: string?)
	b.step = step
	b.doing = { key = key, who = who or "" }
	b.why = (string.gsub(HoldPlanner.WORDS[key] or key, "{who}", who or ""))
end

--[[
	Step 2 of docs/ai-decision-tree.md: which line of the list a pair is on, top first (1 to 7).
	Pure, for the specs: everything it looks at is in `v`, the numbers in `t` (Balance.ai.tree).
	- gap: the widest gap between its foot (nearest men; 0 with one regiment)
	- band: its Odds' band; friendD: studs to the nearest friendly pair's middle
	- retreating: a fighting retreat under way, retreatLeft studs of it left; retreatReady: none
	  begun in the last retreatEvery s
	- helping: it is the free pair answering a call; enemyD: studs to the nearest enemy foot
	- losing: on points; freeNode: it is the pair nearest a free node
]]
export type View = {
	gap: number,
	band: Band,
	friendD: number,
	retreating: boolean,
	retreatLeft: number,
	retreatReady: boolean,
	helping: boolean,
	enemyD: number,
	losing: boolean,
	freeNode: boolean,
	-- Steadiness (Balance.ai.steady, optional): the line it was on and for how many seconds.
	was: number?,
	age: number?,
}

-- Which lines a pair may stay on a while longer, when nothing has called it elsewhere: those that
-- need nothing the pair may have lost since (a friend to retreat to, a caller, a free node).
local function stays(v: View, step: number): boolean
	if step == 3 or step == 7 then
		return true
	elseif step == 5 then
		return v.enemyD < math.huge
	elseif step == 4 then
		return v.helping
	elseif step == 6 then
		return v.losing and v.freeNode
	end
	return false
end

--[[
	Steadiness: a pair stays on its line at least `s.stepSeconds`, unless danger calls (its band went
	Behind or Swamped: lines 2 and 3, the band itself is steadied), or an enemy came near a pair on
	the march (line 5 from 6 or 7). Closing up goes on until the gap is well closed, and a fight until
	the enemy foot is well off, so neither flickers at its edge.
]]
function HoldPlanner.choose(v: View, t: any, s: any?): number
	local was, age = v.was, v.age or math.huge
	local raw = HoldPlanner.chooseNow(v, t, s)
	if s == nil or was == nil or raw == was or age >= s.stepSeconds then
		return raw
	end
	local urgent = raw == 2 or raw == 3 or (raw == 5 and (was == 6 or was == 7))
	if urgent or not stays(v, was) then
		return raw
	end
	return was
end

function HoldPlanner.chooseNow(v: View, t: any, s: any?): number
	local was = if s then v.was else nil
	local closeAt = if was == 1 then t.closeUp * (s :: any).closeUpEnd else t.closeUp
	if v.gap > closeAt then
		return 1
	end
	local meet = if was == 5 or was == 4 then t.meetRadius + (s :: any).meetLeave else t.meetRadius
	local low = v.band == "Swamped" or v.band == "Behind"
	if v.band == "Swamped" or (v.retreating and low) then
		-- (stops once Even, at its friends, or 100 studs back; with no friends near it stands as Behind)
		local room = if v.retreating then v.retreatLeft > 0 else v.retreatReady
		if room and v.friendD <= t.retreatFriends and v.friendD > t.retreatAt then
			return 2
		end
	end
	if low then
		return 3
	end
	if v.helping then
		return 4
	end
	if v.enemyD <= meet then
		return 5
	end
	if v.losing and v.freeNode then
		return 6
	end
	return 7
end

--[[
	Steadiness: a pair's band with hysteresis. It leaves band `prev` only once its Odds are past the
	edge by `s.bandMargin` (a share of the edge) for `s.bandSeconds`, or at once when they are past
	it by `s.bandAtOnce` (a real turn of the fight: a regiment came up, or one broke). `pending` is
	the band it is about to take and since when ({ band, since }); returns the band and the new
	pending. `o` holds the limits (Balance.ai.odds' ahead, even, behind).
]]
local RANK = { Swamped = 1, Behind = 2, Even = 3, Ahead = 4 }
local LOWER = { "behind", "even", "ahead" } -- the lower edge of ranks 2, 3, 4 in `o`
function HoldPlanner.steadyBand(
	prev: Band?,
	pending: { band: Band, since: number }?,
	ratio: number,
	now: number,
	o: any,
	s: any?
): (Band, { band: Band, since: number }?)
	local raw = Odds.band(ratio)
	if o then
		raw = if ratio >= o.ahead
			then "Ahead"
			elseif ratio >= o.even then "Even"
			elseif ratio >= o.behind then "Behind"
			else "Swamped"
	end
	if s == nil or prev == nil or raw == prev then
		return raw, nil
	end
	local from, to = RANK[prev :: Band], RANK[raw]
	-- the edge crossed next to the band it is in
	local edge = if to > from then o[LOWER[from]] else o[LOWER[from - 1]]
	local past = if to > from then ratio / edge - 1 else 1 - ratio / edge
	if past >= s.bandAtOnce then
		return raw, nil
	end
	if past < s.bandMargin then
		return prev :: Band, nil
	end
	if pending and pending.band == raw then
		if now - pending.since >= s.bandSeconds then
			return raw, nil
		end
		return prev :: Band, pending
	end
	return prev :: Band, { band = raw, since = now }
end

--[[
	Steadiness: should a regiment be sent to `slot` now? Once it has set off it keeps on to its place
	for `s.commitSeconds` unless something real happens (`urgent`), and a place within `s.deadZone`
	studs and `s.faceDeadDeg` of the one it was sent to is the same place. A regiment standing still
	is sent to a new place, or back to its own once it is a dead zone off it and the commitment is out.
	`m` is its AIPlanner memory (issuedSlot, issuedAt); with no `s` it is always sent.
]]
function HoldPlanner.keepsOn(m: any, r: any, slot: Slot, now: number, s: any?, urgent: boolean?): boolean
	if s == nil or urgent or m == nil or m.issuedSlot == nil then
		return true
	end
	local i = m.issuedSlot :: Slot
	local far = RegimentSim.distance(i.x, i.z, slot.x, slot.z) > s.deadZone
		or math.abs(RegimentSim.angleDiff(i.facing, slot.facing)) > math.rad(s.faceDeadDeg)
	local since = now - (m.issuedAt or -math.huge)
	if r.move ~= nil then
		return far and since >= s.commitSeconds
	end
	if far then
		return true
	end
	return since >= s.commitSeconds and RegimentSim.distance(r.x, r.z, slot.x, slot.z) > s.deadZone
end

-- The steadiness numbers (Balance.ai.steady), nil when off.
function HoldPlanner.steadyOf(state: BattleState): any?
	local s = (state.balance.ai :: any).steady
	return if s and s.on then s else nil
end

-- What a regiment's move was sent for: its pair's line of the list and who the line was laid for.
local function sentFor(p: Planner, r: Regiment): string
	local home = (p.homes or {})[r.id]
	for _, b in p.brigades or {} do
		if b.id == home then
			return `{b.step}|{b.laidFor}|{b.player or 0}`
		end
	end
	return ""
end

-- Studs from a regiment to the nearest enemy foot.
local function enemyFootD(state: BattleState, r: Regiment): number
	local best = math.huge
	for _, e in state.regiments do
		if e.side ~= r.side and e.strength > 0 and isFoot(e) then
			best = math.min(best, distanceTo(e, r.x, r.z))
		end
	end
	return best
end

-- Note a move order sent (for keepsOn and urgent).
function HoldPlanner.issued(p: Planner, state: BattleState, r: Regiment, m: any, slot: Slot)
	m.issuedSlot, m.issuedAt = slot, state.time
	m.issuedFor = sentFor(p, r)
	m.issuedNear = enemyFootD(state, r)
end

--[[
	Something real happened since the regiment was last sent (it may change its march at once): it is
	charged; enemy foot came into musket range; its pair is on another line of the list, or its line
	was laid for other regiments (a partner fell or came back, a player joined); or a player leads
	its pair (his partner keeps to him; only the dead zone holds it).
]]
function HoldPlanner.urgent(p: Planner, state: BattleState, r: Regiment): boolean
	local m = p.memory[r.id]
	if m == nil or m.issuedSlot == nil then
		return true
	end
	for _, o in state.regiments do
		if o.side ~= r.side and o.charge and o.charge.targetId == r.id then
			return true
		end
	end
	local home = (p.homes or {})[r.id]
	for _, b in p.brigades or {} do
		if b.id == home and b.player then
			return true
		end
	end
	-- Horse: HorsePlan marks a real change (enemy horse after its partner, a new partner, prey that
	-- formed square: it reins in).
	local hm = ((p :: any).horse or {})[r.id]
	if hm and (hm.urgentUntil or -math.huge) > state.time then
		return true
	end
	-- Light: a move back from horse or foot goes at once.
	local lm = (p.light or {})[r.id]
	if lm and (lm.urgentUntil or -math.huge) > state.time then
		return true
	end
	if m.issuedFor ~= sentFor(p, r) then
		return true
	end
	local range = state.balance.weapons[r.weapon].effectiveRange
	return (m.issuedNear or 0) > range and enemyFootD(state, r) <= range
end

export type Call = {
	id: number,
	x: number,
	z: number,
	calling: boolean, -- Behind or Swamped, with the enemy near
	free: boolean, -- Even or better, not calling, not guarding a node with an enemy near it, no player leads it
}

-- Who answers whom: each call (in id order) gets the nearest free pair within `radius`, one call a
-- pair. Returns helper id -> caller id. With `prev` (last time's answers) and `keep`, a pair already
-- going to help keeps on while its caller still calls and it is still free, within radius × keep.
function HoldPlanner.answer(
	list: { Call },
	radius: number,
	prev: { [number]: number }?,
	keep: number?
): { [number]: number }
	local out: { [number]: number } = {}
	local byId: { [number]: Call } = {}
	for _, c in list do
		byId[c.id] = c
	end
	local served: { [number]: boolean } = {}
	if prev and keep then
		for helper, caller in prev do
			local h, c = byId[helper], byId[caller]
			if h and c and h.free and c.calling and RegimentSim.distance(c.x, c.z, h.x, h.z) <= radius * keep then
				out[helper], served[caller] = caller, true
			end
		end
	end
	for _, c in list do
		if served[c.id] then
			continue
		end
		if c.calling then
			local best: Call?, bestD = nil, radius
			for _, h in list do
				if h ~= c and h.free and out[h.id] == nil then
					local d = RegimentSim.distance(c.x, c.z, h.x, h.z)
					if d <= bestD then
						best, bestD = h, d
					end
				end
			end
			if best then
				out[best.id] = c.id
			end
		end
	end
	return out
end

-- The widest gap between the foot of a pair: each one's nearest men to the nearest other one's.
function HoldPlanner.widestGap(list: { Regiment }): number
	local worst = 0
	for _, r in list do
		local closest = math.huge
		for _, o in list do
			if o ~= r then
				closest = math.min(closest, (Charge.gap(r, o)))
			end
		end
		if closest < math.huge then
			worst = math.max(worst, closest)
		end
	end
	return worst
end

-- A move order of the general's own (not through AIPlanner.position): it walks there, facing `facing`.
local function send(p: Planner, state: BattleState, b: Brigade, r: Regiment, slot: Slot)
	local m = p.memory[r.id]
	p.slots[r.id], b.slots[r.id] = slot, slot
	if
		not HoldPlanner.keepsOn(m, r, slot, state.time, HoldPlanner.steadyOf(state), HoldPlanner.urgent(p, state, r))
	then
		return -- (still on its way to a place that will do)
	end
	if m then
		HoldPlanner.issued(p, state, r, m, slot)
	end
	table.insert(
		state.orders,
		{ regimentId = r.id, kind = "Move", order = { kind = "Move", x = slot.x, z = slot.z, facing = slot.facing } }
	)
end

-- Line 1: close up. In a fight the one behind moves up; on a march the one ahead waits. The one
-- nearest the enemy stays where it is and the others form on it.
local function closeUp(p: Planner, state: BattleState, f: Field, b: Brigade, list: { Regiment }, present: string)
	local ai = rulesOf(state)
	local t = treeOf(state)
	local px, pz = middle(list)
	local ex, ez = px, pz
	if #f.enemies > 0 then
		ex, ez = middle(f.enemies)
	end
	local pivot = nearest(list, ex, ez) :: Regiment
	local foe, foeD = nearest(f.enemyFoot, pivot.x, pivot.z)
	-- (its own front: the line's may be a hair off a mirror image of the other side's, Mirror.spec)
	local facing = pivot.facing
	if foe and foeD <= t.meetRadius then
		local fx, fz = RegimentSim.center(foe)
		facing = RegimentSim.headingTo(pivot.x, pivot.z, fx, fz)
	end
	local others = {}
	for _, r in list do
		if r ~= pivot then
			table.insert(others, HoldPlanner.ordinal(r.id))
		end
	end
	say(b, 1, "CloseUp", others[1])
	if
		b.laidAt == -math.huge
		or (
			state.time - b.laidAt >= ai.guestSeconds
			and RegimentSim.distance(pivot.x, pivot.z, b.enemyX, b.enemyZ) > ai.readyWithin
		)
	then
		dress(state, b, list, pivot, facing, nil)
		b.laidAt, b.laidFor, b.enemyX, b.enemyZ = state.time, present, pivot.x, pivot.z
	end
	if pivot.move ~= nil and not state.inMelee[pivot.id] then
		halt(p, state, pivot)
	end
	-- The others are sent up themselves: one with a target in range would stand where it is
	-- (AIPlanner holds a regiment that is firing near its slot).
	local done = true
	for _, r in list do
		local slot = b.slots[r.id]
		if r ~= pivot and slot then
			local off = RegimentSim.distance(r.x, r.z, slot.x, slot.z)
			local m = p.memory[r.id]
			local sent = m and m.issuedSlot
			done = done and off <= ai.readyWithin
			if
				off > state.balance.ai.atSlot
				and r.charge == nil
				and r.lockedSince == nil
				and not state.inMelee[r.id]
				and (sent == nil or RegimentSim.distance(sent.x, sent.z, slot.x, slot.z) > 1 or r.move == nil)
				and (m == nil or state.time - (m.issuedAt or -math.huge) >= 3)
			then
				send(p, state, b, r, slot)
			end
		end
	end
	-- In its place, it counts as closed up for a while even if a house keeps them apart.
	if done then
		b.closedUntil = state.time + ai.dressSeconds
		-- (steadiness: closed up as far as the ground lets them; it is closed until they drift farther apart)
		b.closedGap = if HoldPlanner.steadyOf(state) then HoldPlanner.widestGap(list) else nil
	end
	setPhase(b, state, if foe and foeD <= t.meetRadius then "fight" else "form")
end

-- Line 2: a fighting retreat toward the friendly pair at (tx, tz): steps back facing the enemy,
-- stands and fires, steps again; at most retreatMax studs in all. (A move ending facing back the way
-- it came is walked backwards, at movement.backwardsMult of the pace.)
local function retreat(p: Planner, state: BattleState, f: Field, b: Brigade, list: { Regiment }, tx: number, tz: number)
	local t = treeOf(state)
	local px, pz = middle(list)
	local rt = b.retreat
	if rt == nil then
		rt = { done = 0, stepping = false, stepAt = -math.huge, arrivedAt = -math.huge }
		b.retreat = rt
		b.retreatAt = state.time
	end
	local r0 = rt :: Retreat
	local group = within(f.enemies, px, pz, t.meetRadius)
	local gx, gz = px, pz
	if #group > 0 then
		gx, gz = middle(group)
	end
	if r0.stepping then
		local still = true
		for _, r in list do
			still = still and r.move == nil
		end
		if still or state.time - r0.stepAt > 30 then
			r0.stepping, r0.arrivedAt = false, state.time
		end
	end
	if not r0.stepping and state.time - r0.arrivedAt >= t.retreatPause and r0.done < t.retreatMax - 1 then
		local s = math.min(t.retreatStep, t.retreatMax - r0.done)
		local fx, fz = RegimentSim.forward(RegimentSim.headingTo(px, pz, tx, tz))
		for _, r in list do
			if not state.inMelee[r.id] and r.charge == nil and r.lockedSince == nil then
				local x, z = passable(state, r.x + fx * s, r.z + fz * s, r.x, r.z)
				send(p, state, b, r, { x = x, z = z, facing = RegimentSim.headingTo(r.x, r.z, gx, gz) })
			end
		end
		r0.done += s
		r0.stepping, r0.stepAt = true, state.time
	end
	b.line = { x = px, z = pz, facing = RegimentSim.headingTo(px, pz, gx, gz) % (2 * math.pi) }
	setPhase(b, state, "retreat")
end

-- Line 3: hold ground. Each stands where it is, facing the enemy, and fires; no charges (AIPolicy
-- reads p.bands); the pair calls for help.
local function holdGround(p: Planner, state: BattleState, f: Field, b: Brigade, list: { Regiment }, fresh: boolean)
	local ai = rulesOf(state)
	local t = treeOf(state)
	local px, pz = middle(list)
	local group = within(f.enemies, px, pz, t.meetRadius)
	local gx, gz = px, pz
	if #group > 0 then
		gx, gz = middle(group)
	end
	for _, r in list do
		if fresh or b.slots[r.id] == nil then
			halt(p, state, r)
			local h = RegimentSim.headingTo(r.x, r.z, gx, gz)
			local turn = math.abs(RegimentSim.angleDiff(h, r.facing)) > math.rad(ai.faceDeg)
			local slot = { x = r.x, z = r.z, facing = if turn then h else r.facing }
			if turn and r.charge == nil and r.lockedSince == nil and not state.inMelee[r.id] then
				send(p, state, b, r, slot) -- (a move to where it stands only turns it)
			else
				b.slots[r.id] = slot
			end
		end
	end
	b.line = { x = px, z = pz, facing = RegimentSim.headingTo(px, pz, gx, gz) % (2 * math.pi) }
	setPhase(b, state, "stand")
end

--[[
	Lines 4 and 5: meet `group`. In range of one of them, the whole line halts and fires (it forms on
	the one nearest the enemy, and steps in when it stands farther off than its Odds' stand-off);
	otherwise it goes in, in line, to the stand-off from their middle. True while it is fighting.
]]
local function engage(
	p: Planner,
	state: BattleState,
	f: Field,
	b: Brigade,
	together: { Regiment },
	line: { Regiment },
	group: { Regiment },
	present: string,
	pivotGuest: Regiment?,
	guests: number
): boolean
	local ai = rulesOf(state)
	local off = standOff(state, b.band)
	local px, pz = middle(together)
	local contact: Regiment?, contactD, lead = nil, math.huge, nil :: Regiment?
	for _, r in together do
		local range = if b.phase == "fight" then ai.leaveRange else ai.standRange
		local e, d = inRange(state, r, f.enemyFoot, range)
		if e and d < contactD then
			contact, contactD, lead = e, d, r
		end
	end
	if contact and lead then
		local near = within(f.enemyFoot, contact.x, contact.z, ai.meetRange)
		local gx, gz = middle(near)
		local facing = RegimentSim.headingTo(px, pz, gx, gz)
		local fresh = b.phase ~= "fight"
		setPhase(b, state, "fight")
		b.contactAt = state.time
		local turned = b.line and math.abs(RegimentSim.angleDiff(facing, b.line.facing)) > math.rad(ai.faceDeg)
		local moved = RegimentSim.distance(gx, gz, b.enemyX, b.enemyZ) > ai.enemyMoved
		-- Standing farther off than its Odds' stand-off (both lines halted out of range): it steps in.
		local short = pivotGuest == nil and contactD > off + ai.readyWithin
		if
			fresh
			or (state.time - b.laidAt >= ai.dressSeconds and (turned or moved or short or present ~= b.laidFor))
		then
			local pivot: Regiment = pivotGuest or lead
			local list = line
			if short then
				local ex, ez = RegimentSim.center(contact)
				local share = (contactD - off) / contactD
				local closer = table.clone(lead)
				closer.x, closer.z =
					passable(state, lead.x + (ex - lead.x) * share, lead.z + (ez - lead.z) * share, lead.x, lead.z)
				list = {}
				for _, r in line do
					table.insert(list, if r == lead then closer else r)
				end
				pivot = closer
			end
			-- (keeping its front if that is near enough: a small turn moves the wings a long way)
			dress(state, b, list, pivot, if turned or b.line == nil then facing else b.line.facing, near)
			b.laidAt, b.laidFor, b.enemyX, b.enemyZ = state.time, present, gx, gz
			b.pivotId = if pivotGuest then pivotGuest.id else nil
			if fresh then
				for _, r in together do
					-- They all stop dead; AIPlanner sends one on again if its place is far off.
					halt(p, state, r)
				end
			end
		end
		return true
	elseif b.phase == "fight" and state.time - b.contactAt < ai.quietSeconds then
		-- (smoke, a house in between, the last man down: wait a little before marching off)
		return true
	end
	if #group == 0 then
		return false
	end
	local gx, gz = middle(group)
	local sinceLaid = state.time - b.laidAt
	local moved = RegimentSim.distance(gx, gz, b.enemyX, b.enemyZ) > ai.enemyMoved and sinceLaid >= ai.dressSeconds
	-- Which side of them to stand: where the pair is, but once the attack is under way the side
	-- turns at most steady.approachSwing degrees from the line already laid each time it is laid
	-- afresh (Dec 23 Studio watch: a regiment walked round a house for 30 s; its path round the house
	-- moved the pair's middle, the line was laid afresh round the enemy from there, and its new place
	-- sent it back round the house).
	local back = RegimentSim.headingTo(gx, gz, px, pz)
	local steady = HoldPlanner.steadyOf(state)
	if b.phase ~= "attack" then
		setPhase(b, state, "attack")
		moved = true
	elseif b.line and steady and steady.approachSwing then
		local was = RegimentSim.headingTo(gx, gz, b.line.x, b.line.z)
		local swing = math.rad(steady.approachSwing)
		back = was + math.clamp(RegimentSim.angleDiff(back, was), -swing, swing)
	end
	local bx, bz = RegimentSim.forward(back)
	local joined = present ~= b.laidFor and sinceLaid >= (if guests > 0 then ai.guestSeconds else ai.dressSeconds)
	local ready = true
	for _, r in together do
		local s = b.slots[r.id]
		ready = ready and s ~= nil and RegimentSim.distance(r.x, r.z, s.x, s.z) <= ai.readyWithin
	end
	-- In its place and still nobody in sight (a house in between): closer.
	local press = ready and sinceLaid >= ai.dressSeconds
	if moved or joined or press then
		-- The line's middle on theirs; close enough that the wings are in range.
		local half = math.max(#line - #group, 0) * 55
		local o = math.clamp(math.sqrt(math.max(ai.wingRange ^ 2 - half ^ 2, 0)), off * 0.6, off)
		o = if press then math.min(o, ai.closest * 0.8) else o
		lay(state, b, line, gx + bx * o, gz + bz * o, back + math.pi)
		b.laidAt, b.laidFor, b.enemyX, b.enemyZ = state.time, present, gx, gz
		b.pivotId = nil
	end
	return false
end

-- Lines 6 and 7: on to a node (and stand at it until its banner is up), or toward an enemy pair at
-- (x, z), in line. True once it stands at its node.
local function march(
	p: Planner,
	state: BattleState,
	f: Field,
	b: Brigade,
	together: { Regiment },
	line: { Regiment },
	present: string,
	pivotGuest: Regiment?,
	guests: number,
	node: HoldNode?,
	x: number,
	z: number
)
	local ai = rulesOf(state)
	local t = treeOf(state)
	local px, pz = middle(together)
	if b.phase ~= "march" and b.phase ~= "hold" then
		setPhase(b, state, "march")
		b.laidAt = -math.huge
	end
	local sinceLaid = state.time - b.laidAt
	local joined = present ~= b.laidFor and sinceLaid >= (if guests > 0 then ai.guestSeconds else ai.dressSeconds)
	local ready = true
	for _, r in together do
		local s = b.slots[r.id]
		ready = ready and s ~= nil and RegimentSim.distance(r.x, r.z, s.x, s.z) <= ai.readyWithin
	end
	if node == nil then
		-- Toward them, to where they will be within meetRadius: line 5 takes over from there.
		local h = RegimentSim.headingTo(px, pz, x, z)
		local fx, fz = RegimentSim.forward(h)
		local d = RegimentSim.distance(px, pz, x, z)
		local stop = math.max(d - (t.meetRadius - 40), 0)
		local moved = RegimentSim.distance(x, z, b.enemyX, b.enemyZ) > 2 * ai.enemyMoved
			and sinceLaid >= ai.dressSeconds
		if sinceLaid == math.huge or joined or moved then
			lay(state, b, line, px + fx * stop, pz + fz * stop, h)
			b.laidAt, b.laidFor, b.enemyX, b.enemyZ = state.time, present, x, z
			b.pivotId = nil
		end
		setPhase(b, state, "march")
		return
	end
	local n = node :: HoldNode
	local arrived = b.phase == "hold"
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
			b.pivotId = guest.id
		else
			lay(state, b, line, n.x, n.z, facing, ai.circle)
			b.pivotId = nil
		end
		b.laidAt, b.laidFor = state.time, present
		ready = false
	end
	if ready then
		setPhase(b, state, "hold")
	end
end

-- The enemy as pairs: their regiments in bodies (within ai.together of each other), each with its
-- middle and the Odds of our `power` against it.
local function enemyPairs(state: BattleState, f: Field): { { x: number, z: number, power: number, list: { Regiment } } }
	local ai = rulesOf(state)
	local list = if #f.enemyFoot > 0 then f.enemyFoot else f.enemies
	local seen: { [Regiment]: boolean } = {}
	local out = {}
	for _, r in list do
		if not seen[r] then
			local body, i = { r }, 1
			seen[r] = true
			while body[i] do
				for _, o in list do
					if not seen[o] and RegimentSim.distance(o.x, o.z, body[i].x, body[i].z) <= ai.together then
						seen[o] = true
						table.insert(body, o)
					end
				end
				i += 1
			end
			local x, z = middle(body)
			local power = 0
			for _, o in body do
				power += o.strength * (if o.role == "Cavalry" then 1.5 else 1)
			end
			table.insert(out, { x = x, z = z, power = power, list = body })
		end
	end
	return out
end

-- Line 7's way: the nearest enemy pair (of two about as near, the one with the best Odds for us),
-- and the nearest node not ours on the way there. Nil, nil with no enemy and nothing to take.
local function wayOf(
	state: BattleState,
	f: Field,
	px: number,
	pz: number,
	ours: number,
	was: number?
): ({ x: number, z: number, list: { Regiment } }?, HoldNode?)
	local t = treeOf(state)
	local bodies = enemyPairs(state, f)
	local nearD = math.huge
	for _, e in bodies do
		nearD = math.min(nearD, RegimentSim.distance(px, pz, e.x, e.z))
	end
	local best, bestOdds = nil, -1
	for _, e in bodies do
		if RegimentSim.distance(px, pz, e.x, e.z) <= nearD + t.tieDistance then
			local odds = ours / math.max(e.power, 1)
			if odds > bestOdds then
				best, bestOdds = e, odds
			end
		end
	end
	local to: HoldNode?, toD = nil, math.huge
	for _, n in (state.hold :: SimTypes.Hold).nodes do
		local held = Objectives.holder(n) == f.side and n.up >= 1
		local d = RegimentSim.distance(px, pz, n.x, n.z)
		local onWay = true
		if best then
			-- (the node it is already going for stays on its way a little longer: no hopping as they move)
			local keep = if n.id == was then 2 else 1
			onWay = d < RegimentSim.distance(px, pz, best.x, best.z) + (keep - 1) * t.tieDistance
				and passes({ n :: any }, px, pz, best.x, best.z, t.wayWidth * keep)
			if onWay and n.id == was then
				d = -1 -- it carries on to it
			end
		end
		if not held and onWay and d < toD then
			to, toD = n, d
		end
	end
	return best, to
end

-- One AI foot pair, once a second: the line of the list it is on (b.step, chosen in plan), and every
-- regiment's slot.
local function foot(p: Planner, state: BattleState, f: Field, b: Brigade, own: { Regiment }, guests: { Regiment })
	local ai = rulesOf(state)
	local run = p.run :: { [number]: boolean }
	local step = b.step
	local together, away = gathered(b, own, guests, ai.together)
	if step == 1 then
		together, away = table.clone(own), {} -- closing up: every one of them forms on the front one
	end
	local px, pz = middle(together)
	local line = table.clone(together) -- the regiments with a place in it now
	for _, r in guests do
		table.insert(line, r)
	end
	-- A player whose partner is down halts among them: they form on him.
	local pivotGuest: Regiment? = nil
	for _, r in guests do
		local _, d = nearest(together, r.x, r.z)
		if r.move == nil and r.charge == nil and r.formation == "Line" and d <= ai.guestJoins then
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
	local fresh = b.stepWas ~= step
	if fresh then
		b.laidAt = -math.huge
	end
	b.stepWas = step
	-- (who is in the line, left to right; a branch that lays the line sets it again)
	local front = if b.line then (b.line :: Slot).facing else together[1].facing
	b.members = {}
	for _, r in inOrder(line, front) do
		table.insert(b.members, r.id)
	end
	local fighting = false
	local still = false -- standing or stepping back: no march, no waiting, no running
	if step ~= 2 then
		b.retreat = nil
	end
	if step == 1 then
		closeUp(p, state, f, b, together, present)
	elseif step == 2 then
		local friend = f.pairs[b.friendId :: number]
		say(b, 2, "Retreat", HoldPlanner.ordinal(friend.members[1] or 0))
		retreat(p, state, f, b, together, friend.mid.x, friend.mid.z)
		fighting, still = true, true
	elseif step == 3 then
		say(b, 3, "Hold")
		holdGround(p, state, f, b, together, fresh)
		fighting, still = true, true
	elseif step == 4 or step == 5 then
		local t = treeOf(state)
		local group: { Regiment }
		if step == 4 then
			local caller = f.pairs[b.helping :: number]
			local cl = caller.mid
			group = within(f.enemyFoot, cl.x, cl.z, t.meetRadius)
			if #group == 0 then
				group = within(f.enemies, cl.x, cl.z, t.meetRadius)
			end
			say(b, 4, "Help", HoldPlanner.ordinal(caller.members[1] or 0))
		else
			local foe = nearest(f.enemyFoot, px, pz) :: Regiment
			group = within(f.enemyFoot, foe.x, foe.z, ai.together)
			say(b, 5, "Fight", HoldPlanner.ordinal(foe.id))
		end
		fighting = engage(p, state, f, b, together, line, group, present, pivotGuest, #guests)
		if step == 4 and #group > 0 then
			local g = nearest(group, px, pz) :: Regiment
			b.objective = { kind = "attack", node = nil, x = g.x, z = g.z }
		end
	else
		local node: HoldNode? = nil
		local x, z = px, pz
		if step == 6 then
			node = b.freeNode
			say(b, 6, "Take", string.lower((node :: HoldNode).name))
		else
			local enemy, on = wayOf(state, f, px, pz, men(line), if b.objective then b.objective.node else nil)
			node = on
			if node then
				say(b, 7, "Take", string.lower((node :: HoldNode).name))
			elseif enemy then
				x, z = enemy.x, enemy.z
				say(b, 7, "Advance", HoldPlanner.ordinal(enemy.list[1].id))
				b.objective = { kind = "attack", node = nil, x = x, z = z }
			else
				say(b, 7, "Stand")
				still = true
			end
		end
		if node then
			local n = node :: HoldNode
			give(b, state, {
				kind = if Objectives.holder(n) == p.side then "defend" else "take",
				node = n.id,
				x = n.x,
				z = n.z,
			})
		end
		if not still then
			march(p, state, f, b, together, line, present, pivotGuest, #guests, node, x, z)
		end
	end

	if fighting or b.phase == "hold" then
		for _, r in together do
			if r.move == nil and step ~= 2 then
				deploy(state, r)
			end
		end
	end

	-- A player's place is the gap they left him, or off an end: never on top of one of them.
	local placed: { { x: number, z: number, width: number } } = {}
	for _, r in together do
		local s = b.slots[r.id]
		if s then
			table.insert(placed, { x = s.x, z = s.z, width = lineWidth(r) })
		end
	end
	for _, g in guests do
		local ln = b.line
		if g.id ~= b.pivotId and ln and #placed > 0 then
			local s = HoldPlanner.gapSlot(ln, placed, lineWidth(g), state.balance.ai.lineGap, g.x, g.z, b.gapAt[g.id])
			s.x, s.z = passable(state, s.x, s.z, ln.x, ln.z)
			b.slots[g.id], b.gapAt[g.id] = s, s
		else
			b.gapAt[g.id] = nil
		end
	end

	-- Everyone's slot. One well ahead of the line stands until the others are level again; one that
	-- is behind steps out. (Straight-line distance left to go: near enough.)
	local least, most = math.huge, 0
	local member: { [number]: Slot } = {}
	for _, r in together do
		local s = b.slots[r.id]
		if s then
			member[r.id] = s
			local left = RegimentSim.distance(r.x, r.z, s.x, s.z)
			least = math.min(least, left)
			most = math.max(most, if r.move == nil and r.formation == "Square" then 0 else left)
		end
	end
	local fit, guestRuns = true, false
	for _, r in guests do
		local s = b.slots[r.id]
		local _, d = nearest(together, r.x, r.z)
		if r.move and s and d <= ai.catchFar then
			most = math.max(most, RegimentSim.distance(r.x, r.z, s.x, s.z))
		end
		fit = fit and (r.running or r.move == nil)
		guestRuns = guestRuns or r.running
	end
	for _, r in together do
		fit = fit
			and r.stamina >= (if r.running then state.balance.stamina.minRun else state.balance.stamina.aiRunAbove)
	end
	for _, r in together do
		local s = member[r.id]
		if s == nil then
			p.slots[r.id] = here(r)
			run[r.id] = false
			continue
		end
		if still then
			b.waiting[r.id] = nil
			p.slots[r.id] = s
			run[r.id] = false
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
		-- A long march is run by all of them or by none; whoever is behind may run. With a player
		-- among them they walk unless he runs (Jeremy: "they need to walk unless they are told to run").
		run[r.id] = (fit and least > state.balance.stamina.aiRunBeyond)
			or (left > least + ai.behind and left > most - ai.behind and (#guests == 0 or guestRuns))
	end

	-- Those coming up (from the camp, mostly) go to the nearer end of the line. On the way one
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

--[[
	A pair with its player in it ("With you as the partner", docs/ai-decision-tree.md): he leads. The
	AI regiment stands on his open side, partnerGap studs off, facing his way, beside where he is
	going; it uses his pair's Odds, fires at what he fires at (p.pairTarget), charges when he charges
	if its own Odds allow, and falls back when he falls back. At the start it waits for him until he
	moves off, and when he is far off it waits a while and then comes to him. His place is beside it,
	on its open side toward him: never out at the pair's objective.
]]
local function withPlayer(p: Planner, state: BattleState, f: Field, b: Brigade, own: { Regiment }, g: Regiment)
	local ai = rulesOf(state)
	local t = treeOf(state)
	local run = p.run :: { [number]: boolean }
	b.waitingFor = nil
	b.step, b.stepWas = 0, 0
	local _, d = nearest(own, g.x, g.z)
	local first = (p.startAt or {})[g.id]
	local movedOff = g.move ~= nil or (first ~= nil and RegimentSim.distance(g.x, g.z, first.x, first.z) > ai.movedOff)
	local stand = false
	if HoldPlanner.startWaits(state.time, ai, movedOff) then
		stand = true
	elseif d > ai.catchFar and not b.follow then
		if HoldPlanner.catchUp(d, b.waited, ai) then
			stand = true
			b.waited += ai.planSeconds
		else
			b.follow = true
		end
	elseif d <= ai.catchFar then
		b.waited = 0
		if b.follow and g.move == nil then
			b.follow = false
		end
	end
	if stand then
		b.waitingFor = g.id
	end
	-- Where he is going (or stands), and which way he will face there.
	local mv = g.move
	local gx, gz = if mv then mv.x else g.x, if mv then mv.z else g.z
	local facing = g.facing
	if mv and mv.facing then
		facing = mv.facing :: number
	elseif mv and RegimentSim.distance(g.x, g.z, gx, gz) > 20 then
		facing = RegimentSim.headingTo(g.x, g.z, gx, gz)
	end
	-- His own partner first, then any that joined (the last of the other pair): a fixed order, so
	-- nobody swaps sides and walks through him.
	local homes = p.homes or {}
	local order = table.clone(own)
	table.sort(order, function(a: Regiment, c: Regiment): boolean
		local ha, hc = homes[a.id] == b.id, homes[c.id] == b.id
		return if ha ~= hc then ha else a.id < c.id
	end)
	local partner = order[1]
	-- His open side: the one its partner is on now, unless another friend stands in the way there.
	local rx, rz = RegimentSim.right(facing)
	if b.openSide == 0 then
		b.openSide = if (partner.x - g.x) * rx + (partner.z - g.z) * rz >= 0 then 1 else -1
	end
	local wg = lineWidth(g)
	-- (Two AI regiments with him: the second takes his other side, and so on, out from him.)
	local function spots(side: number): { Slot }
		local out: { Slot } = {}
		local lat = { [1] = wg / 2, [-1] = wg / 2 }
		for i, r in order do
			local way = if i % 2 == 1 then side else -side
			local w = lineWidth(r)
			lat[way] += t.partnerGap + w / 2
			local l = lat[way] * way
			local x, z = passable(state, gx + rx * l, gz + rz * l, gx, gz)
			table.insert(out, { x = x, z = z, facing = facing % (2 * math.pi) })
			lat[way] += w / 2
		end
		return out
	end
	local function crowded(list: { Slot }): number
		local bad = 0
		for _, s in list do
			for _, o in state.regiments do
				if
					o.side == p.side
					and o ~= g
					and not table.find(own, o)
					and o.strength > 0
					and RegimentSim.distance(o.x, o.z, s.x, s.z) < 60
				then
					bad += 1
				end
			end
			bad += blocked(state, s.x, s.z, facing, 80) / 7
		end
		return bad
	end
	local side = b.openSide
	local mine = spots(side)
	if crowded(mine) > 0 then
		local other = spots(-side)
		if crowded(other) < crowded(mine) then
			side, mine = -side, other
		end
	end
	b.openSide = side
	b.slots = {}
	for i, r in order do
		local s = if stand then here(r) else mine[i]
		if stand then
			halt(p, state, r)
		elseif s then
			-- A long way back to him (he lags behind): march there facing the way it goes, not 300
			-- studs backwards facing the enemy; it faces his way again once it is near (Dec 23).
			local far = RegimentSim.distance(r.x, r.z, s.x, s.z)
			local way = RegimentSim.headingTo(r.x, r.z, s.x, s.z)
			local off = math.abs((way - s.facing + math.pi) % (2 * math.pi) - math.pi)
			if far > 120 and off > math.rad(100) then
				s = { x = s.x, z = s.z, facing = way % (2 * math.pi) }
			end
		end
		b.slots[r.id] = s
		p.slots[r.id] = s
		-- With him they walk unless he runs.
		run[r.id] = g.running and RegimentSim.distance(r.x, r.z, s.x, s.z) > state.balance.stamina.aiRunBeyond
	end
	-- His place: beside his partner (where it stands or is going), on its side toward him.
	local ps = b.slots[partner.id]
	local prx, prz = RegimentSim.right(ps.facing)
	local off = lineWidth(partner) / 2 + t.partnerGap + wg / 2
	local place = { x = ps.x - prx * side * off, z = ps.z - prz * side * off, facing = ps.facing }
	if stand then
		-- (waiting, it stands as it was: his place is off its end nearer him)
		local way = if (g.x - ps.x) * prx + (g.z - ps.z) * prz >= 0 then 1 else -1
		place = { x = ps.x + prx * way * off, z = ps.z + prz * way * off, facing = ps.facing }
	end
	place.x, place.z = passable(state, place.x, place.z, ps.x, ps.z)
	b.slots[g.id], b.gapAt[g.id] = place, place
	local all = table.clone(own)
	table.insert(all, g)
	local sx, sz = 0, 0
	for _, r in all do
		sx += b.slots[r.id].x
		sz += b.slots[r.id].z
	end
	b.line = { x = sx / #all, z = sz / #all, facing = ps.facing }
	b.members = {}
	for _, r in inOrder(all, ps.facing) do
		table.insert(b.members, r.id)
	end
	-- Fires at what he fires at; charges when he charges, if its own Odds allow.
	local pairTarget = p.pairTarget :: { [number]: number }
	local target = if g.charge then g.charge.targetId else g.targetId
	local bold = b.band == "Ahead" or b.band == "Even"
	for _, r in own do
		pairTarget[r.id] = target
		local c = g.charge
		if c and bold and r.charge == nil and r.lockedSince == nil and not state.inMelee[r.id] then
			local foe: Regiment? = nil
			for _, e in f.enemies do
				if e.id == c.targetId then
					foe = e
				end
			end
			if
				foe
				and foe.role ~= "Cavalry"
				and foe.formation ~= "Square"
				and r.stamina >= state.balance.stamina.minRun
				and Charge.gap(r, foe) <= state.balance.charge.infantryRange
				and b.joined ~= c.targetId
			then
				b.joined = c.targetId
				table.insert(
					state.orders,
					{ regimentId = r.id, kind = "Charge", order = { kind = "Charge", targetId = c.targetId } }
				)
			end
		end
	end
	if g.charge == nil then
		b.joined = nil
	end
	-- His node: one he is at or going to.
	local n: HoldNode? = nil
	for _, node in (state.hold :: SimTypes.Hold).nodes do
		if RegimentSim.distance(gx, gz, node.x, node.z) <= ai.withRange then
			n = node
		end
	end
	if n then
		local nn = n :: HoldNode
		give(b, state, {
			kind = if Objectives.holder(nn) == p.side then "defend" else "take",
			node = nn.id,
			x = nn.x,
			z = nn.z,
		})
	else
		b.objective = nil
	end
	local foeName = if target then HoldPlanner.ordinal(target) else nil
	if g.charge and target then
		say(b, 0, "Charging", foeName)
		setPhase(b, state, "fight")
	elseif target then
		say(b, 0, "Firing", foeName)
		setPhase(b, state, "fight")
	elseif stand then
		say(b, 0, "Wait")
		setPhase(b, state, "form")
	elseif mv then
		say(b, 0, "Marching")
		setPhase(b, state, "follow")
	else
		say(b, 0, "With")
		setPhase(b, state, "hold")
	end
end

-- One horse regiment: an empty node, or the flank. Paired with foot, only the flank: it rides with
-- its partner and takes the charge while the foot fires (HorsePlan picks the moment).
local function horse(
	p: Planner,
	state: BattleState,
	f: Field,
	b: Brigade,
	r: Regiment,
	escort: Brigade?,
	paired: boolean
)
	local ai = rulesOf(state)
	local cx, cz = RegimentSim.center(r)
	b.members = { r.id }
	if state.time < b.restUntil then
		return
	end
	if paired then
		-- Paired, it stays near its foot: it raises a banner nobody is near only close by its line.
		local line = if escort then escort.line else nil
		local best: HoldNode?, bestD = nil, math.huge
		for _, job in f.jobs do
			local n = job.node
			local other = f.taken[n.id]
			if
				line
				and job.value > 0
				and job.enemy == 0
				and (Objectives.holder(n) ~= p.side or n.up < 1)
				and (other == nil or other == b.id)
			then
				local d = RegimentSim.distance(n.x, n.z, line.x, line.z)
				if d <= ai.horseReach and d < bestD then
					best, bestD = n, d
				end
			end
		end
		if best then
			local n = best :: HoldNode
			give(b, state, { kind = "take", node = n.id, x = n.x, z = n.z })
			if b.laidAt == -math.huge or b.line == nil then
				b.laidAt = state.time
				b.line = { x = n.x, z = n.z, facing = RegimentSim.headingTo(cx, cz, n.x, n.z) }
				b.slots = { [r.id] = b.line :: Slot }
			end
			p.slots[r.id] = b.line :: Slot
			setPhase(b, state, if distanceTo(r, n.x, n.z) <= ai.circle then "hold" else "march")
			return
		elseif b.objective and b.objective.kind ~= "cover" then
			b.objective = nil
		end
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
	local some = not covering and not paired and review(state, p, f, b, r.strength, cx, cz)
	objective = b.objective
	if some or paired then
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
		partners = {},
		roles = {},
		partnerOf = nil,
		waitingFor = nil,
		waited = 0,
		follow = false,
		pivotId = nil,
		gapAt = {},
		odds = math.huge,
		band = "Ahead",
		step = 7,
		why = "",
		doing = { key = "Stand", who = "" },
		helping = nil,
		calling = false,
		retreating = false,
		stepWas = -1,
		mid = { x = 0, z = 0 },
		enemyD = math.huge,
		player = nil,
		friendId = nil,
		freeNode = nil,
		retreat = nil,
		retreatAt = -math.huge,
		openSide = 0,
		joined = nil,
		closedUntil = -math.huge,
		stepAt = -math.huge,
		bandPending = nil,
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
	Which pair each regiment belongs to, for good (Jeremy Dec 22: "minimum 2 ai regiments move and act
	together", "well it could be AI + human"). At the start a player's regiment gets the AI foot
	nearest it as his partner; the rest of the foot is paired from left to right; one left over rides
	with the horse (the horse covers its flank and takes the charge), else joins the pair beside it.
	One a player gives up goes to the smallest.
]]
local function enlist(p: Planner, state: BattleState, all: { Regiment }, players: { Regiment })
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
		local order = inOrder(walkers, if p.side == 1 then 0 else math.pi)
		local groups: { { Regiment } } = {}
		local pairOf = p.pairOf or {}
		p.pairOf = pairOf
		local mine = 0 -- the player's pair
		for _, pl in players do
			if isFoot(pl) and #order > 0 then
				local partner = nearest(order, pl.x, pl.z) :: Regiment
				table.remove(order, table.find(order, partner) :: number)
				table.insert(groups, { partner })
				pairOf[pl.id] = #groups
				mine = #groups
				break
			end
		end
		local size = ai.brigadeFoot
		local spare: Brigade? = nil
		for _, b in list do
			if b.kind == "horse" and b.partnerOf == nil then
				spare = spare or b
			end
		end
		-- An odd one out rides with the horse: the foot nearest it, so they needn't cross the field.
		local single: Regiment? = nil
		local mount: Regiment? = nil
		for _, r in all do
			if spare and r.id == spare.id - HORSE_IDS then
				mount = r
			end
		end
		if #order % size == 1 and mount then
			single = nearest(order, mount.x, mount.z)
			-- (light infantry rides with the horse: it screens, the horse guards it, Jeremy Dec 23)
			local lights: { Regiment } = {}
			for _, r in order do
				if r.role == "Light" then
					table.insert(lights, r)
				end
			end
			if #lights > 0 then
				single = nearest(lights, mount.x, mount.z)
			end
			table.remove(order, table.find(order, single) :: number)
		end
		for i = 1, #order, size do
			table.insert(groups, table.move(order, i, math.min(i + size - 1, #order), 1, {}))
		end
		if single and spare then
			table.insert(groups, { single })
			spare.partnerOf = #groups
		end
		local last = groups[#groups]
		if #last == 1 and #groups ~= mine and not single and #groups > 1 then
			table.insert(groups[#groups - 1], last[1])
			table.remove(groups)
		end
		for id, g in groups do
			for _, r in g do
				homes[r.id] = id
			end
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

-- A player's regiment is in his pair while he is anywhere near the fight (his partner goes with him);
-- with his partner down, in the line of the nearest brigade while it is near it.
local function guestsOf(p: Planner, state: BattleState, players: { Regiment }, own: { [number]: { Regiment } })
	local ai = rulesOf(state)
	local homes = p.homes :: { [number]: number }
	local guests: { [number]: { Regiment } } = {}
	local pairOf = p.pairOf or {}
	for _, r in players do
		local best, bestD = nil :: number?, math.huge
		local pair = pairOf[r.id]
		if pair and own[pair] and isFoot(r) then
			local _, d = nearest(own[pair], r.x, r.z)
			if d <= ai.partnerLets then
				best, bestD = pair, -1
			end
		end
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

-- The regiment the pair's fire should land on: the one most of them already fire at (the lower id
-- on a tie), else the nearest enemy within musket reach of their middle. Nil: none.
local function sharedTarget(state: BattleState, list: { Regiment }, enemies: { Regiment }): number?
	local count: { [number]: number } = {}
	local best: number?, bestN = nil, 0
	for _, r in list do
		local id = r.targetId
		if id then
			count[id] = (count[id] or 0) + 1
			if count[id] > bestN or (count[id] == bestN and id < (best :: number)) then
				best, bestN = id, count[id]
			end
		end
	end
	if best then
		return best
	end
	local mx, mz = middle(list)
	local e, d = nearest(enemies, mx, mz)
	if e and d <= state.balance.weapons.musket.maxRange then
		return e.id
	end
	return nil
end

-- Steadiness: a pair that closed up as far as the ground let it (a house between them) counts as
-- closed until they are a dead zone farther apart than that.
local function closedGap(b: Brigade, gap: number, steady: any?): number
	local was = b.closedGap
	if steady and was and gap <= was + steady.deadZone then
		return 0
	end
	return gap
end

-- Steadiness: in a fight, one of the pair charging, in hand to hand, or back from a charge within
-- the commitment is apart for a reason; the other doesn't run after it to close up (it fires on).
local function apartInFight(state: BattleState, b: Brigade, list: { Regiment }, steady: any?): boolean
	if steady == nil or b.step ~= 5 then
		return false
	end
	for _, r in list do
		local since = state.time - (r.chargeStartedAt or -math.huge)
		if r.charge or r.brawl or state.inMelee[r.id] or since < 20 then
			return true
		end
	end
	return false
end

--[[
	The pair list, for the whole side (docs/ai-decision-tree.md): every pair's Odds first, then who
	calls for help and who answers it, which free node the pair nearest it takes, and then the line
	each AI pair is on (b.step). Also p.bands, and clears p.pairTarget for this plan.
]]
pairList = function(
	p: Planner,
	state: BattleState,
	f: Field,
	list: { Brigade },
	own: { [number]: { Regiment } },
	guests: { [number]: { Regiment } },
	horseWith: { [number]: number },
	byId: { [number]: Regiment }
)
	local t = treeOf(state)
	local ai = rulesOf(state)
	local steady = HoldPlanner.steadyOf(state)
	local hold = state.hold :: SimTypes.Hold
	local bands: { [number]: Band } = {}
	p.bands, p.pairTarget = bands, {}
	local pairOf = p.pairOf or {}
	local calls: { Call } = {}
	local foots: { Brigade } = {}
	for _, b in list do
		b.helping, b.calling, b.retreating, b.player = nil, false, false, nil
		local mine = own[b.id]
		if b.kind == "foot" and mine then
			f.pairs[b.id] = b
			local members = table.clone(mine)
			local body = table.clone(mine)
			if horseWith[b.id] then
				table.insert(members, byId[horseWith[b.id]])
			end
			for _, g in guests[b.id] or {} do
				if pairOf[g.id] == b.id then
					b.player = g.id
					table.insert(members, g)
					table.insert(body, g)
				end
			end
			local ratio, band = Odds.compute(state, members, p.side)
			if steady then
				band, b.bandPending = HoldPlanner.steadyBand(
					b.band,
					b.bandPending,
					ratio,
					state.time,
					(state.balance.ai :: any).odds,
					steady
				)
			end
			b.odds, b.band = ratio, band
			local mx, mz = middle(body)
			b.mid = { x = mx, z = mz }
			local _, enemyD = nearest(f.enemyFoot, mx, mz)
			b.enemyD = enemyD
			-- Guarding a node of ours with an enemy near it: it doesn't leave to help.
			local guarding = false
			for _, n in hold.nodes do
				if Objectives.holder(n) == p.side and RegimentSim.distance(mx, mz, n.x, n.z) <= t.holdNodeEnemy then
					local _, ed = nearest(f.enemies, n.x, n.z)
					guarding = guarding or ed <= t.holdNodeEnemy
				end
			end
			local low = band == "Behind" or band == "Swamped"
			b.calling = low
			table.insert(
				calls,
				{ id = b.id, x = mx, z = mz, calling = low, free = not low and not guarding and b.player == nil }
			)
			table.insert(foots, b)
			for _, r in members do
				bands[r.id] = band
			end
		end
	end
	local answers = HoldPlanner.answer(calls, t.helpRadius, p.answers, if steady then steady.helpKeep else nil)
	p.answers = answers
	-- Line 6: losing on points, the pair nearest a free node (not ours, no enemy near) takes it.
	-- (takeLevel 1: also when level, not only behind: a quiet pair goes for a free node; 2: always)
	local losing = HoldPlanner.behind(state, p.side)
		or (t.takeLevel == 1 and HoldPlanner.notAhead(state, p.side))
		or (t.takeLevel or 0) >= 2
	local freeFor: { [number]: HoldNode } = {}
	if losing then
		local open: { HoldNode } = {}
		for _, n in hold.nodes do
			local _, ed = nearest(f.enemies, n.x, n.z)
			if not (Objectives.holder(n) == p.side and n.up >= 1) and ed > ai.threatRange then
				table.insert(open, n)
			end
		end
		local gone: { [HoldNode]: boolean } = {}
		while true do
			local bb: Brigade?, bn: HoldNode?, bd = nil, nil, math.huge
			for _, b in foots do
				if b.player == nil and freeFor[b.id] == nil and b.enemyD > t.meetRadius and answers[b.id] == nil then
					for _, n in open do
						local d = RegimentSim.distance(b.mid.x, b.mid.z, n.x, n.z)
						if not gone[n] and d < bd then
							bb, bn, bd = b, n, d
						end
					end
				end
			end
			if bb == nil or bn == nil then
				break
			end
			freeFor[(bb :: Brigade).id] = bn :: HoldNode
			gone[bn :: HoldNode] = true
		end
	end
	for _, b in foots do
		if b.player == nil then
			local friend: Brigade?, friendD = nil, math.huge
			for _, o in foots do
				local d = RegimentSim.distance(b.mid.x, b.mid.z, o.mid.x, o.mid.z)
				if o ~= b and d < friendD then
					friend, friendD = o, d
				end
			end
			local rt = b.retreat
			local v: View = {
				gap = if state.time < b.closedUntil or apartInFight(state, b, own[b.id], steady)
					then 0
					else closedGap(b, HoldPlanner.widestGap(own[b.id]), steady),
				band = b.band,
				friendD = friendD,
				retreating = rt ~= nil,
				retreatLeft = if rt then (if rt.stepping then 1 else t.retreatMax - rt.done) else 0,
				retreatReady = state.time - b.retreatAt >= t.retreatEvery,
				helping = answers[b.id] ~= nil,
				enemyD = b.enemyD,
				losing = losing,
				freeNode = freeFor[b.id] ~= nil,
				was = b.step,
				age = state.time - b.stepAt,
			}
			local step = HoldPlanner.choose(v, t, steady)
			if step ~= b.step then
				b.stepAt = state.time
			end
			b.step = step
			b.friendId = if friend then friend.id else nil
			b.helping = answers[b.id]
			b.freeNode = freeFor[b.id]
			b.retreating = b.step == 2
		end
	end
end

--[[
	Light infantry (Jeremy Dec 23: "light infantry, which are susceptible to cavalry and infantry charges
	but have a further range and spread out.. it'll give cav a Job?"; Balance.ai.light). Where an AI light
	regiment goes, from what it sees; the first that fits:
	1. Enemy horse coming at it (charging it, riding at it within horseSees, or within horseAt): back on
	   the nearest friendly line foot or its own horse, `behind` studs behind that one, away from the horse.
	2. Charged by foot, or formed enemy line foot within stepBack: one clear move back toward its friends
	   to `keep` studs from that foot.
	3. Enemy foot within `sees`: farther than keepFar + 20 (out of rifle reach) it closes to `keep`;
	   otherwise it stands where it is and shoots ("keep").
	Nil with no enemy foot within `sees`: it goes with its pair. It never charges (AIPolicy), never
	squares, and never stands as a line's or a node's anchor in a fight.
	`friends`: its own side, alive; `horse`: its own pair's horse, if any. Returns the slot and why:
	"horse", "back", "close", "keep" or "none".
]]
function HoldPlanner.lightPlace(
	state: BattleState,
	r: Regiment,
	friends: { Regiment },
	enemies: { Regiment },
	ownHorse: Regiment?,
	reach: number? -- enemy foot this near counts (default L.sees)
): (Slot?, string)
	local L = (state.balance.ai :: any).light
	if L == nil then
		return nil, "none"
	end
	local cx, cz = RegimentSim.center(r)
	local function fights(e: Regiment): boolean
		return e.strength > 0 and e.moraleState ~= "Broken" and e.moraleState ~= "Spent"
	end
	-- The friend it falls back on: the nearest friendly line foot not in hand to hand, or its own horse.
	local function friendOf(): Regiment?
		local best: Regiment?, bestD = nil, math.huge
		for _, f in friends do
			if f ~= r and fights(f) and f.brawl == nil and (f.role == "Line" or f == ownHorse) then
				local d = distanceTo(f, cx, cz)
				if d < bestD and d <= L.fallFar then
					best, bestD = f, d
				end
			end
		end
		return best
	end
	-- 1. Horse coming.
	local foe: Regiment?, foeGap = nil, math.huge
	for _, e in enemies do
		if e.role == "Cavalry" and fights(e) and e.brawl == nil then
			local gap, mx, mz = Charge.gap(e, r)
			local coming = (e.charge ~= nil and e.charge.targetId == r.id) or gap <= L.horseAt
			local mv = e.move
			if not coming and mv and gap <= L.horseSees then
				local going = RegimentSim.headingTo(e.x, e.z, mv.x, mv.z)
				local at = RegimentSim.headingTo(e.x, e.z, mx, mz)
				coming = math.abs(RegimentSim.angleDiff(going, at)) <= math.rad(35)
					and RegimentSim.distance(mv.x, mv.z, mx, mz) <= L.horseSees * 0.6
			end
			if coming and gap < foeGap then
				foe, foeGap = e, gap
			end
		end
	end
	if foe then
		local hx, hz = RegimentSim.center(foe)
		local f = friendOf()
		if f then
			local fx, fz = RegimentSim.center(f)
			local h = RegimentSim.headingTo(hx, hz, fx, fz) -- from the horse through the friend
			local ax, az = RegimentSim.forward(h)
			local back = L.behind + (if f.role == "Line" then Visibility.footprint(f).halfDepth else 10)
			local x, z = passable(state, fx + ax * back, fz + az * back, fx, fz)
			-- (facing the way it goes: walked backwards it would go at under half pace; it turns there)
			return { x = x, z = z, facing = RegimentSim.headingTo(r.x, r.z, x, z) % (2 * math.pi) }, "horse"
		end
		local away = RegimentSim.headingTo(hx, hz, cx, cz)
		local ax, az = RegimentSim.forward(away)
		local x, z = passable(state, r.x + ax * L.keep / 2, r.z + az * L.keep / 2, r.x, r.z)
		return { x = x, z = z, facing = away % (2 * math.pi) }, "horse"
	end
	-- 2. Formed enemy foot close, or a charge at it.
	local near: Regiment?, nearD = nil, math.huge
	local close: Regiment?, closeD = nil, math.huge
	for _, e in enemies do
		if isFoot(e) and fights(e) then
			local d = distanceTo(e, cx, cz)
			if d < nearD then
				near, nearD = e, d
			end
			local charging = e.charge ~= nil and e.charge.targetId == r.id
			local formed = e.role == "Line" and e.brawl == nil and e.formation ~= "Square" and e.formingTo ~= "Square"
			if (charging or (formed and d <= L.stepBack)) and d < closeD then
				close, closeD = e, d
			end
		end
	end
	if near == nil or nearD > (reach or L.sees) then
		return nil, "none"
	end
	local e = close or near :: Regiment
	local ex, ez = RegimentSim.center(e)
	local face = RegimentSim.headingTo(cx, cz, ex, ez)
	if close then
		-- Away from it, bent toward its friends (not past them), to `keep` from it.
		local ux, uz = cx - ex, cz - ez
		local ul = math.max(math.sqrt(ux * ux + uz * uz), 1)
		ux, uz = ux / ul, uz / ul
		local f = friendOf()
		if f then
			local fx, fz = RegimentSim.center(f)
			local vx, vz = fx - cx, fz - cz
			local vl = math.sqrt(vx * vx + vz * vz)
			if vl > 1 and (vx * ux + vz * uz) / vl > -0.3 then
				ux, uz = ux + 0.7 * vx / vl, uz + 0.7 * vz / vl
				local l = math.max(math.sqrt(ux * ux + uz * uz), 1e-3)
				ux, uz = ux / l, uz / l
			end
		end
		-- |c + u s - e| = keep: s = -b + sqrt(b^2 - (|c - e|^2 - keep^2)), b = u . (c - e)
		local wx, wz = cx - ex, cz - ez
		local b = ux * wx + uz * wz
		local q = b * b - (wx * wx + wz * wz - L.keep * L.keep)
		local step = if q > 0 then -b + math.sqrt(q) else L.keep - closeD
		step = math.max(step, 20)
		local x, z = passable(state, r.x + ux * step, r.z + uz * step, r.x, r.z)
		-- (facing the way it goes, at its full pace: it turns to them once there)
		return { x = x, z = z, facing = RegimentSim.headingTo(r.x, r.z, x, z) % (2 * math.pi) }, "back"
	end
	if nearD > L.keepFar + 20 then
		local share = L.keep / math.max(nearD, 1)
		local x, z = passable(state, ex + (cx - ex) * share, ez + (cz - ez) * share, r.x, r.z)
		return { x = x, z = z, facing = RegimentSim.headingTo(x, z, ex, ez) }, "close"
	end
	return { x = r.x, z = r.z, facing = face }, "keep"
end

-- The AI light regiments of a pair: where lightPlace puts them, steadily. A move back (horse, foot)
-- goes at once and at the run, and is carried through; a close in goes by the usual commitment; in
-- its band it halts where it is and turns only when the enemy is well off its front.
local function skirmish(
	p: Planner,
	state: BattleState,
	b: Brigade,
	list: { Regiment },
	friends: { Regiment },
	enemies: { Regiment },
	ownHorse: Regiment?,
	reach: number?
)
	local ai = rulesOf(state)
	local L = (state.balance.ai :: any).light
	local memo = p.light or {}
	p.light = memo
	local run = p.run or {}
	for _, r in list do
		if r.role ~= "Light" or skipped(p, r) then
			continue
		end
		local m = memo[r.id]
		if m == nil then
			m = { why = "none", at = nil, urgentUntil = -math.huge, since = -math.huge, backAt = -math.huge }
			memo[r.id] = m
		end
		-- (once skirmishing it keeps on until the enemy foot is seesLeave farther off: no edge flicker)
		local near = if state.time - (m.seenAt or -math.huge) < L.seesKeep then L.sees + L.seesLeave else nil
		local slot, why = HoldPlanner.lightPlace(state, r, friends, enemies, ownHorse, reach or near)
		if slot then
			m.seenAt = state.time
		end
		-- (after a move back it stands a while where it got to before it closes in again: no dance)
		if slot and why == "close" and state.time - m.backAt < L.settle then
			slot, why = { x = r.x, z = r.z, facing = (slot :: Slot).facing }, "keep"
		end
		-- (a move back under way is carried through while it is still needed, not laid afresh each second)
		local was = m.why
		if
			slot
			and (was == "back" or was == "horse")
			and m.at
			and r.move ~= nil
			and (why == "back" or why == "horse" or why == "keep")
			and state.time - m.since < 15
		then
			slot, why = m.at, was
		end
		if why ~= was then
			m.since = state.time
		end
		m.why, m.at = why, slot
		if slot == nil or state.inMelee[r.id] or r.lockedSince ~= nil then
			continue
		end
		local s = slot :: Slot
		p.slots[r.id], b.slots[r.id] = s, s
		if why == "horse" or why == "back" then
			if was ~= why then
				m.urgentUntil = state.time + 2
			end
			m.backAt = state.time
			run[r.id] = r.stamina >= state.balance.stamina.minRun
			local pm = p.memory[r.id]
			local sent = pm and pm.issuedSlot
			if not (r.move ~= nil and sent and RegimentSim.distance(sent.x, sent.z, s.x, s.z) < 2) then
				send(p, state, b, r, s)
			end
		elseif why == "keep" then
			run[r.id] = false
			local mv = r.move
			if mv and was ~= "close" and RegimentSim.distance(r.x, r.z, mv.x, mv.z) > state.balance.ai.atSlot then
				halt(p, state, r) -- (not a turn where it stands)
			end
			if r.move == nil and math.abs(RegimentSim.angleDiff(s.facing, r.facing)) > math.rad(ai.faceDeg) then
				send(p, state, b, r, s) -- (a move to where it stands only turns it)
			end
		else
			run[r.id] = false
		end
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
	local startAt = p.startAt or {}
	p.startAt = startAt
	for _, r in players do
		startAt[r.id] = startAt[r.id] or here(r)
	end
	enlist(p, state, all, players)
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
	-- A standing column opens into line (Dec 23 Studio watch: foot stood in column with no orders
	-- 70 studs from enemy foot for a minute; a column hardly fires and reads as lost).
	for _, r in all do
		if r.strength > 0 and r.role ~= "Cavalry" and r.role ~= "Artillery" and r.move == nil then
			deploy(state, r)
		end
	end
	local guests = guestsOf(p, state, players, own)
	-- Nobody acts alone: the last of a pair (no player with it, no horse beside it) goes to the other.
	local horseWith: { [number]: number } = {} -- foot pair -> its live partner horse
	for _, b in list do
		if b.kind == "horse" and b.partnerOf and own[b.id] then
			horseWith[b.partnerOf :: number] = own[b.id][1].id
		end
	end
	for _, b in list do
		local mine = own[b.id]
		if b.kind == "foot" and mine and #mine == 1 and guests[b.id] == nil and horseWith[b.id] == nil then
			local best: Brigade?, bestD = nil, math.huge
			for _, o in list do
				if o ~= b and o.kind == "foot" and own[o.id] then
					local _, d = nearest(own[o.id], mine[1].x, mine[1].z)
					if d < bestD then
						best, bestD = o, d
					end
				end
			end
			if best then
				table.insert(own[best.id], mine[1])
				own[b.id] = nil
			end
		end
	end
	local field: Field = {
		side = p.side,
		jobs = jobs(state, p.side, enemies),
		enemies = enemies,
		enemyFoot = enemyFoot,
		players = players,
		taken = {},
		pairs = {},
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
	local byId: { [number]: Regiment } = {}
	for _, r in state.regiments do
		byId[r.id] = r
	end
	pairList(p, state, field, list, own, guests, horseWith, byId)
	local friendsAll: { Regiment } = {}
	for _, r in state.regiments do
		if r.side == p.side and r.strength > 0 and r.moraleState ~= "Spent" then
			table.insert(friendsAll, r)
		end
	end
	local partners: { [number]: number } = {}
	local escortOf: { [number]: { number } } = {}
	for _, b in list do
		local mine = own[b.id]
		if mine == nil then
			-- All down: when they come back they start afresh.
			b.members, b.slots, b.line, b.objective = {}, {}, nil, nil
			b.phase, b.laidAt = "march", -math.huge
		elseif b.kind == "foot" and b.player then
			withPlayer(p, state, field, b, mine, byId[b.player :: number])
			skirmish(p, state, b, mine, friendsAll, enemies, nil)
		elseif b.kind == "foot" then
			local mount = if horseWith[b.id] then byId[horseWith[b.id]] else nil
			-- A pair of light alone (with its horse) skirmishes on its own once enemy foot is near: it
			-- holds no line and anchors no node (Jeremy Dec 23); the pair list leads it otherwise.
			-- (on the pair list's fighting lines, 2 to 5, it never takes up a line: it skirmishes with
			-- the nearest enemy foot wherever that is)
			local fightLine = b.step >= 2 and b.step <= 5
			local reach = if fightLine then math.huge else nil
			local skirmishing = #(guests[b.id] or {}) == 0
			for _, r in mine do
				local lm = (p.light or {})[r.id]
				local L = (state.balance.ai :: any).light
				local keep = L and lm and state.time - (lm.seenAt or -math.huge) < L.seesKeep
				skirmishing = skirmishing
					and r.role == "Light"
					and HoldPlanner.lightPlace(
							state,
							r,
							friendsAll,
							enemies,
							mount,
							reach or (if keep then L.sees + L.seesLeave else nil)
						)
						~= nil
			end
			if skirmishing then
				local foe = nearest(field.enemyFoot, b.mid.x, b.mid.z)
				say(b, math.max(b.step, 2), "Fight", if foe then HoldPlanner.ordinal(foe.id) else "")
				setPhase(b, state, "fight")
				b.members = {}
				for _, r in mine do
					table.insert(b.members, r.id)
				end
				b.stepWas = b.step
			else
				foot(p, state, field, b, mine, guests[b.id] or {})
			end
			skirmish(p, state, b, mine, friendsAll, enemies, mount, if skirmishing then reach else nil)
			if skirmishing then
				local first = b.slots[mine[1].id]
				b.line = if first then { x = first.x, z = first.z, facing = first.facing } else b.line
			end
			local shared = sharedTarget(state, mine, enemies)
			local pairTarget = p.pairTarget :: { [number]: number }
			for _, r in mine do
				pairTarget[r.id] = shared :: number
			end
			local h = horseWith[b.id]
			if h then
				pairTarget[h] = shared :: number
			end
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
			-- Its partner's flank; with its partner down, the nearest pair's.
			local partner = if b.partnerOf then brigade(list, b.partnerOf :: number) else nil
			if partner and own[partner.id] and partner.line then
				escort = partner
			end
			local paired = b.partnerOf ~= nil and escort ~= nil and own[(escort :: Brigade).id] ~= nil
			if paired then
				partners[mine[1].id] = own[(escort :: Brigade).id][1].id
				escortOf[(escort :: Brigade).id] = escortOf[(escort :: Brigade).id] or {}
				table.insert(escortOf[(escort :: Brigade).id], mine[1].id)
			end
			horse(p, state, field, b, mine[1], escort, paired)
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
	p.partners = partners
	-- The pairs as a client would show them: who is in each and what each is doing.
	local roles: { [number]: Role } = {}
	p.roles = roles
	for _, b in list do
		local ids = table.clone(b.members)
		for _, id in escortOf[b.id] or {} do
			table.insert(ids, id)
		end
		for _, r in all do
			if homes[r.id] == b.id and not table.find(ids, r.id) and not nodes[r.id] then
				table.insert(ids, r.id) -- down
			end
		end
		b.partners = ids
		b.roles = {}
		for _, id in ids do
			local r = byId[id]
			local role: Role = "fire"
			if r == nil or r.strength <= 0 or r.moraleState == "Spent" then
				role = "down"
			elseif r.charge then
				role = "charge"
			elseif r.move then
				role = "move"
			elseif r.role == "Cavalry" then
				role = "cover"
			end
			b.roles[id] = role
			roles[id] = role
		end
	end
end

return HoldPlanner
