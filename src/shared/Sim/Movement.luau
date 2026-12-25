--!strict
--[[
	Movement (bible 7.3)
	- Speeds: line 8, light 10, cavalry walk 12, artillery limbered 6 studs/s; Column ×1.3.
	  (Guns move only limbered up, Battery; a limbered battery steers and turns as a Column does.)
	  Terrain: woods ×0.5, ford ×0.5, road in Column ×1.25, uphill over 10° ×0.8.
	- Paths: with a grid, a move follows an A* path (Path.luau); without one it goes straight.
	- Wheeling: a Line that must turn more than 30° swings about one end at 15°/s (the end on the
	  inside of the turn stays put), then steps off. Smaller turns are made while marching. A Column
	  turns freely (90°/s).
	- Auto-column: a Line turns to Column on its own when the next 25 studs of its way (round the
	  path's bends) hold a gap narrower than its front (a bridge, a lane between woods, a village
	  street), and back to Line once the whole column is through, no other gap lies within
	  paths.stretchAhead studs along the rest of its way (a village is one stretch, not house by
	  house) and the way has stayed clear for paths.autoColumnHold seconds (no flicking in and out).
	  Arrived, it opens into line at once; halted on the way, after paths.autoColumnStand seconds.
	  Instant for now; the 6 s change of 7B.19 comes with formation timings.
	Collisions are Collisions.luau.
	Weight (Jeremy Dec 23: "Super fast, turn on a dime. Like the terminator"): a regiment has a pace
	(regiment.pace) that picks up over movement.accelSeconds and slows over brakeSeconds, braking to
	a stop on its spot rather than halting dead; a standing regiment waits for the word of command
	(stepOffSeconds, a little different for each regiment, longer for poor drill) before it steps off.
]]

local Formations = require("./Formations")
local Grid = require("./Grid")
local Ordnance = require("./Ordnance")
local Path = require("./Path")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")

type Regiment = SimTypes.Regiment
type Balance = SimTypes.Balance
type Event = SimTypes.Event

local Movement = {}

--[[
	Direction of travel against the way the regiment faces (Jeremy Dec 21): forwards at full speed,
	sideways about 0.6 of it, backwards about 0.45, smoothly in between.
]]
function Movement.directionMult(facing: number, heading: number, balance: Balance): number
	local mv = balance.movement
	local off = math.abs(RegimentSim.angleDiff(heading, facing)) / math.pi -- 0 forwards .. 1 backwards
	if off <= 0.5 then
		return 1 + (mv.sidewaysMult - 1) * (off / 0.5)
	end
	return mv.sidewaysMult + (mv.backwardsMult - mv.sidewaysMult) * ((off - 0.5) / 0.5)
end

function Movement.speed(regiment: Regiment, balance: Balance): number
	local mv = balance.movement
	local speed = mv.speeds[regiment.role]
	if regiment.gun then
		speed *= Ordnance.of(regiment, balance).pace
	end
	if regiment.formation == "Column" then
		speed *= mv.columnSpeedMult
	elseif regiment.formation == "Square" then
		speed *= mv.squareSpeedMult
	end
	-- The walk, unless it has been told to run (Stamina, Dec 22). A routing regiment runs.
	if not regiment.running and regiment.moraleState ~= "Broken" then
		speed *= balance.stamina.walk
	end
	return speed
end

-- Terrain speed multiplier where the regiment stands, heading as given.
function Movement.terrainMult(grid: Grid.Grid?, regiment: Regiment, heading: number, balance: Balance): number
	if grid == nil then
		return 1
	end
	local t = balance.movement.terrain
	local kind = Grid.terrainAt(grid, regiment.x, regiment.z)
	local mult = 1
	if kind == "wood" then
		mult = t.wood
	elseif kind == "ford" then
		mult = t.ford
	elseif kind == "road" and (regiment.formation == "Column" or regiment.formation == "Limbered") then
		mult = t.roadColumn
	end
	local fx, fz = RegimentSim.forward(heading)
	local rise = Grid.heightAt(grid, regiment.x + fx * 5, regiment.z + fz * 5)
		- Grid.heightAt(grid, regiment.x, regiment.z)
	if rise / 5 > math.tan(balance.paths.uphillDeg * math.pi / 180) then
		mult *= t.uphill
	end
	return mult
end

-- Marches in depth, following its head round the bends: a column, or guns behind their teams.
local function inColumn(regiment: Regiment): boolean
	return regiment.formation == "Column" or regiment.formation == "Limbered"
end

local function turnRate(regiment: Regiment, balance: Balance): number
	local deg = if regiment.formation == "Limbered"
		then balance.movement.gunTurnDegPerSec
		elseif inColumn(regiment) then balance.movement.columnTurnDegPerSec
		elseif regiment.role == "Cavalry" then balance.movement.horseTurnDegPerSec
		else balance.movement.wheelDegPerSec
	-- Discipline turns them faster (Config/StatTiers: lower Discipline multiplier, quicker drill).
	return deg * math.pi / 180 / regiment.stats.discipline
end

--[[
	The word-of-command delay for an order to (x, z): 0.6 .. 1.4 of stepOffSeconds, x Discipline. It
	varies from order to order by where it is sent, never by the Rng or the regiment's id, so two
	generals sending mirror-image orders get the same delays (Mirror.spec).
]]
function Movement.stepOffDelay(regiment: Regiment, x: number, z: number, balance: Balance): number
	local a, b = math.floor(x / 7) % 1009, math.floor(math.abs(z) / 7) % 1009
	local h = ((a * 7919 + b * 104729 + 13) % 101) / 100
	return balance.movement.stepOffSeconds * (0.6 + 0.8 * h) * regiment.stats.discipline
end

--[[
	Moves the regiment's pace toward `want` (studs/s): up over accelSeconds, down over brakeSeconds,
	and never faster than lets it stop within `toStop` studs (nil: no stop ahead). Returns the pace.
]]
function Movement.pick(regiment: Regiment, want: number, toStop: number?, dt: number, balance: Balance): number
	local mv = balance.movement
	local pace = regiment.pace or 0
	local brake = want / mv.brakeSeconds
	if toStop then
		want = math.min(want, math.max(math.sqrt(2 * math.max(brake, 1e-6) * toStop), mv.creep))
	end
	if pace < want then
		pace = math.min(want, pace + want / mv.accelSeconds * dt)
	else
		pace = math.max(want, pace - math.max(brake, pace / mv.brakeSeconds) * dt)
	end
	regiment.pace = pace
	return pace
end

-- Turns toward a heading by at most maxStep. Returns the angle still to turn (radians, >= 0).
local function turnToward(regiment: Regiment, heading: number, maxStep: number): number
	local diff = RegimentSim.angleDiff(heading, regiment.facing)
	local step = math.clamp(diff, -maxStep, maxStep)
	regiment.facing = (regiment.facing + step) % (2 * math.pi)
	return math.abs(diff - step)
end

-- Swings a Line about the end on the inside of the turn (that end stays where it is).
local function wheel(regiment: Regiment, heading: number, maxStep: number)
	local diff = RegimentSim.angleDiff(heading, regiment.facing)
	local step = math.clamp(diff, -maxStep, maxStep)
	local half = Formations.width(RegimentSim.layout(regiment), #regiment.alive) / 2
	local side = if step >= 0 then 1 else -1 -- turning right pivots on the right end
	local rx, rz = RegimentSim.right(regiment.facing)
	local px, pz = regiment.x + rx * half * side, regiment.z + rz * half * side
	local vx, vz = regiment.x - px, regiment.z - pz
	local c, s = math.cos(step), math.sin(step)
	regiment.x = px + vx * c + vz * s
	regiment.z = pz - vx * s + vz * c
	regiment.facing = (regiment.facing + step) % (2 * math.pi)
end

-- With both ends on the grid and no path (across a river with no ford, into a building), there is
-- no way there: the move is dropped rather than walked straight across (audit fix 14). Off the grid
-- the regiment still walks straight.
local function unreachable(grid: Grid.Grid, sx: number, sz: number, tx: number, tz: number): boolean
	local si = Grid.cellAt(grid, sx, sz)
	local ti = Grid.cellAt(grid, tx, tz)
	return si ~= nil and ti ~= nil
end

-- Studs to the end of the move along the path from here (nil while a long path still has bends
-- ahead beyond the next waypoint: no braking yet).
function Movement.toStop(regiment: Regiment, dist: number, finalLeg: boolean): number?
	if finalLeg then
		return dist
	end
	local path = regiment.path
	if path == nil then
		return nil
	end
	local total = dist
	local i = regiment.pathIndex
	while i < #path do
		total += RegimentSim.distance(path[i].x, path[i].z, path[i + 1].x, path[i + 1].z)
		i += 1
		if total > 60 then
			return nil
		end
	end
	return total
end

local HORSE_BACKS = 30 -- studs a horse regiment will back

function Movement.order(regiment: Regiment, x: number, z: number, facing: number?, grid: Grid.Grid?, balance: Balance?)
	-- A long move turns and marches forwards, unless it is asked to end facing back the way it
	-- came (falling back facing the enemy): that is walked backwards, at the backwards pace.
	-- Horse only backs a few steps: any farther it turns, rides there and turns about again (Dec 22;
	-- it used to back 130 studs out of a fight at 5 studs/s).
	local heading = RegimentSim.headingTo(regiment.x, regiment.z, x, z)
	local endFacing = facing or regiment.facing
	local studs = RegimentSim.distance(regiment.x, regiment.z, x, z)
	local far = balance ~= nil
		and studs > (balance :: any).movement.shortMove
		and (
			math.abs(RegimentSim.angleDiff(endFacing, heading)) <= math.pi / 2
			or (regiment.role == "Cavalry" and studs > HORSE_BACKS)
		)
	-- A long move marches facing the way it goes; with no facing asked it turns back to the front
	-- it had when it arrives (an AI move into a slot beside it mustn't end up facing sideways).
	-- The word of command: a standing regiment takes a moment to step off. A fresh order to one
	-- still waiting keeps what is left of its wait (the AI re-plans every second); one already on
	-- the move goes on at once.
	local wait: number? = nil
	if balance ~= nil then
		local old = regiment.move
		if old ~= nil and old.wait ~= nil then
			wait = old.wait
		elseif old == nil and (regiment.pace or 0) < 0.5 and not regiment.withdrawing and regiment.brawl == nil then
			-- (Getting out of a fight is no time for drill: no wait.)
			wait = Movement.stepOffDelay(regiment, x, z, balance :: Balance)
		end
	end
	regiment.move = {
		x = x,
		z = z,
		facing = facing or (if far then regiment.facing else nil),
		marchForward = far or nil,
		wait = wait,
		-- Charge (turning away, faltering) orders without a Balance: horse bolts, men break back.
		brisk = balance == nil or nil,
	}
	regiment.pathIndex = 1
	regiment.path = if grid and balance then Path.find(grid, regiment.x, regiment.z, x, z, balance) else nil
	if grid and regiment.path == nil and unreachable(grid, regiment.x, regiment.z, x, z) then
		Movement.halt(regiment)
	end
end

function Movement.halt(regiment: Regiment)
	regiment.pace = 0
	regiment.move = nil
	regiment.path = nil
	regiment.marching = false
end

local function setFormation(regiment: Regiment, formation: SimTypes.SimFormation, auto: boolean): Event
	regiment.formation = formation
	regiment.files = Formations.defaultFiles(formation, regiment.startingStrength)
	regiment.ranks = nil
	regiment.autoColumn = auto and formation == "Column"
	return { kind = "Formation", regiment = regiment.id, formation = formation, auto = auto }
end

-- Is there a gap narrower than `width` from `back` studs behind to `ahead` studs in front?
local function narrowAround(
	grid: Grid.Grid,
	r: Regiment,
	heading: number,
	width: number,
	back: number,
	ahead: number,
	balance: Balance
): boolean
	local fx, fz = RegimentSim.forward(heading)
	local step = 5
	local d = -back
	while d <= ahead do
		local x, z = r.x + fx * d, r.z + fz * d
		if Path.passableAt(grid, x, z, balance) and Path.width(grid, x, z, fx, fz, width / 2 + 5, balance) < width then
			return true
		end
		d += step
	end
	return false
end

-- Is there a gap narrower than `width` along the rest of the way, up to `ahead` studs on (following
-- the path's bends, not just the present heading)?
local function narrowAlong(grid: Grid.Grid, r: Regiment, width: number, ahead: number, balance: Balance): boolean
	local points: { { x: number, z: number } } = { { x = r.x, z = r.z } }
	local path = r.path
	if path then
		for i = r.pathIndex, #path do
			table.insert(points, path[i])
		end
	elseif r.move then
		table.insert(points, { x = (r.move :: any).x, z = (r.move :: any).z })
	end
	local step = 5
	local went = 0
	for i = 2, #points do
		local a, b = points[i - 1], points[i]
		local len = RegimentSim.distance(a.x, a.z, b.x, b.z)
		if len > 1e-6 then
			local fx, fz = (b.x - a.x) / len, (b.z - a.z) / len
			local d = 0
			while d <= len and went + d <= ahead do
				local x, z = a.x + fx * d, a.z + fz * d
				if
					Path.passableAt(grid, x, z, balance)
					and Path.width(grid, x, z, fx, fz, width / 2 + 5, balance) < width
				then
					return true
				end
				d += step
			end
			went += len
			if went > ahead then
				break
			end
		end
	end
	return false
end

-- Auto-column in and out. Returns an event when the formation changed.
local function autoColumn(
	r: Regiment,
	heading: number,
	remaining: number,
	grid: Grid.Grid?,
	balance: Balance,
	arrived: boolean?,
	dt: number?
): Event?
	if grid == nil or r.role == "Artillery" then
		return nil
	end
	-- Light infantry opens back into Loose, not Line (Jeremy Dec 23).
	local open = Formations.openFor(r.role)
	local lineFront = Formations.defaultFiles(open, r.startingStrength)
		* Formations.fileSpacing(open)
		* (if open == "Loose" then 1 else r.spacing)
	local need = lineFront + balance.paths.widthMargin
	if r.formation == open then
		-- The next lookAhead studs of the way, round its bends (it ends at the move's end: the map
		-- edge beyond is not a gap).
		if narrowAlong(grid, r, need, math.min(balance.paths.lookAhead, remaining), balance) then
			r.autoClear = 0
			return setFormation(r, "Column", true)
		end
	elseif r.autoColumn then
		-- Marching, the whole column must be clear of the gap; arrived, only the line it opens into
		-- (Dec 22: a column that squeezed past a building stayed a column at the end of its move,
		-- because the building was still beside its long tail).
		local lineRanks = math.ceil(r.startingStrength / Formations.defaultFiles(open, r.startingStrength))
		local depth = if arrived
			then lineRanks * Formations.rankStep(open, r.spacing)
			else (r.startingStrength / r.files) * Formations.RANK_SPACING * r.spacing
		if arrived then
			-- Arrived, it opens into line even beside a building (Dec 23 Studio watch: a regiment that
			-- halted in a gap stood in column for over a minute 70 studs from enemy foot, because a
			-- standing regiment never looks again). A line brushing a wall reads better than that.
			r.autoClear = 0
			return setFormation(r, open, false)
		elseif
			narrowAround(grid, r, heading, need, depth + 5, 0, balance)
			or narrowAlong(grid, r, need, balance.paths.stretchAhead, balance)
		then
			-- Through a village (Dec 23 Studio watch: foot flicked line, column, line, column as they
			-- passed one house after another): it stays in column while the tail is still in a gap or
			-- another gap lies within stretchAhead studs along its way, and opens into line once,
			-- clear of the whole built-up stretch.
			r.autoClear = 0
		else
			-- Hysteresis (Dec 23: a regiment flicking into column and back reads as erratic): on the
			-- march it stays in column until the way has been clear for autoColumnHold seconds.
			r.autoClear = (r.autoClear or 0) + (dt or 0)
			if (r.autoClear :: number) >= balance.paths.autoColumnHold then
				r.autoClear = 0
				return setFormation(r, open, false)
			end
		end
	end
	return nil
end

-- One tick of movement. Returns an auto-formation event if one happened.
function Movement.step(regiment: Regiment, dt: number, balance: Balance, grid: Grid.Grid?): Event?
	local move = regiment.move
	regiment.marching = false
	if not move then
		regiment.pace = 0
		if regiment.autoColumn and regiment.formingTo == nil then
			-- Halted on the way (the AI stops its foot when a fight starts and sends them on a moment
			-- later): it stays in column for autoColumnStand s, so going on through the village needs
			-- no line and column again, then opens into line where it stands.
			regiment.autoClear = (regiment.autoClear or 0) + dt
			if (regiment.autoClear :: number) >= balance.paths.autoColumnStand then
				regiment.autoClear = 0
				return setFormation(regiment, Formations.openFor(regiment.role), false)
			end
		end
		return nil
	end
	if move.wait ~= nil then
		local left = (move.wait :: number) - dt
		move.wait = if left > 0 then left else nil
		if left > 0 then
			return nil
		end
	end
	local rate = turnRate(regiment, balance) * dt
	local path = regiment.path
	local wx, wz = move.x, move.z
	if path then
		local p = path[regiment.pathIndex]
		while p and regiment.pathIndex < #path and RegimentSim.distance(regiment.x, regiment.z, p.x, p.z) <= 1 do
			regiment.pathIndex += 1
			p = path[regiment.pathIndex]
		end
		if p then
			wx, wz = p.x, p.z
		end
	end
	local dist = RegimentSim.distance(regiment.x, regiment.z, wx, wz)
	local finalLeg = path == nil or regiment.pathIndex >= #path

	-- A line (anything but a column) goes straight for the spot, turning to the asked facing on the
	-- way: no wheel to face the march, no wheel back at the end (Jeremy Dec 21: stepping back or
	-- sideways cost two long turns). Follow (8.7) drifts the same way, keeping its facing, a little
	-- slower. A narrow gap still makes it form column (autoColumn) and march the old way.
	local straight = move.slide or (not inColumn(regiment) and not regiment.autoColumn)
	if straight and (dist > balance.movement.arriveDistance or not finalLeg) then
		local heading = RegimentSim.headingTo(regiment.x, regiment.z, wx, wz)
		if not move.slide then
			local remaining = RegimentSim.distance(regiment.x, regiment.z, move.x, move.z)
			local event = autoColumn(regiment, heading, remaining, grid, balance, nil, dt)
			if event then
				return event
			end
			-- A long way: face the march and walk forwards; the last stretch (or a short move) is
			-- walked facing the new front.
			local marching = move.marchForward and remaining > balance.movement.shortMove * 0.5
			turnToward(regiment, if marching then heading else (move.facing or regiment.facing), rate)
		end
		local speed = Movement.speed(regiment, balance)
			* Movement.terrainMult(grid, regiment, heading, balance)
			* Movement.directionMult(regiment.facing, heading, balance)
		if move.slide then
			speed *= balance.follow.slide
		end
		speed = if move.brisk
			then speed / (if regiment.running then 1 else balance.stamina.walk) -- at the run
			else Movement.pick(regiment, speed, Movement.toStop(regiment, dist, finalLeg), dt, balance)
		regiment.pace = speed
		local stepLen = math.min(speed * dt, dist)
		local fx, fz = RegimentSim.forward(heading)
		regiment.x += fx * stepLen
		regiment.z += fz * stepLen
		regiment.marching = true
		return nil
	end

	if dist > balance.movement.arriveDistance or not finalLeg then
		local heading = RegimentSim.headingTo(regiment.x, regiment.z, wx, wz)
		local remaining = RegimentSim.distance(regiment.x, regiment.z, move.x, move.z)
		local event = autoColumn(regiment, heading, remaining, grid, balance, nil, dt)
		local offDeg = math.abs(RegimentSim.angleDiff(heading, regiment.facing)) * 180 / math.pi
		if not inColumn(regiment) and offDeg > balance.movement.wheelThresholdDeg then
			-- A point nearer than the frontage can't be reached by wheeling (the front center would
			-- orbit it): turn about the center instead.
			local width = Formations.width(RegimentSim.layout(regiment), #regiment.alive)
			regiment.pace = 0
			if dist < width then
				turnToward(regiment, heading, rate)
				return event
			end
			wheel(regiment, heading, rate)
			regiment.needsRepath = path ~= nil
			return event
		end
		if regiment.needsRepath and grid then
			-- Wheeling swung the front center sideways: plan again from where it now stands.
			regiment.needsRepath = false
			regiment.path = Path.find(grid, regiment.x, regiment.z, move.x, move.z, balance)
			regiment.pathIndex = 1
			if regiment.path == nil and unreachable(grid, regiment.x, regiment.z, move.x, move.z) then
				Movement.halt(regiment)
			end
			return event
		end
		turnToward(regiment, heading, rate)
		local speed = Movement.speed(regiment, balance) * Movement.terrainMult(grid, regiment, heading, balance)
		speed = if move.brisk
			then speed / (if regiment.running then 1 else balance.stamina.walk) -- at the run
			else Movement.pick(regiment, speed, Movement.toStop(regiment, dist, finalLeg), dt, balance)
		regiment.pace = speed
		local stepLen = math.min(speed * dt, dist)
		local fx, fz = RegimentSim.forward(heading)
		regiment.x += fx * stepLen
		regiment.z += fz * stepLen
		regiment.marching = true
		return event
	end

	regiment.x, regiment.z = move.x, move.z
	regiment.pace = 0
	local event: Event? = nil
	if regiment.autoColumn then
		event = autoColumn(regiment, regiment.facing, 0, grid, balance, true)
	end
	if move.facing == nil or turnToward(regiment, move.facing, rate) <= 1e-6 then
		regiment.move = nil
		regiment.path = nil
	end
	return event
end

return Movement
