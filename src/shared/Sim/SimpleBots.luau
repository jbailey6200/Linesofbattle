--!strict
--[[
	SimpleBots (docs/lobby-design.md, step 1): the bots of the field camp's 5 v 5, not the shelved AI
	tree: line infantry, one light infantry regiment a side (campRoles, respawnRole; Dec 24, so horse has
	someone to hunt). Once a second each bot (a regiment no player commands):
	- an enemy within ENGAGE studs by man (Targeting.reach): targets it (a Target order), closes to about CLOSE studs of it by
	  man, facing it, and halts once half its firing men can reach it (Fire.reachShare); the Sim's
	  own targeting then faces it and fires until it is gone. Its auto-fire waits for the same half
	  (r.cautiousFire, Dec 24: a bot off on a flank stood at 135 studs and hit nothing);
	- else walks in line to the nearest point its side doesn't hold, the bots of a side spread over
	  those points (each point taken costs the next bot `spread` studs), and stands in its circle;
	- every point held: walks at the nearest enemy and closes in the same way.
	- Dec 24: it runs to a goal over bots.runBeyond studs off while it has the wind (pace), and now and
	  then charges an opening close by (opening): foot caught loading, worn down or from the flank.
	- Light infantry keeps its distance (light): shoots from its own longer range, steps back from foot
	  that comes near and runs from horse, toward its friends.
	- Dec 25 (Jeremy, Dec 22: "you and the AI didn't work together"): every player's regiment has one line bot of its
	  side as its mate (mates): it stands and marches beside him and goes for the enemy he goes for.
	- Dec 25: line foot forms square for horse that charges it or rides at it (square, AIPolicy.cavalryThreat).
	The numbers are Balance.bots. No pairs. Morale is the Sim's own (a broken bot runs as anyone's does).
]]

local AIPolicy = require("./AIPolicy")
local Arcs = require("./Arcs")
local Artillery = require("./Artillery")
local Battery = require("./Battery")
local Battle = require("./Battle")
local Charge = require("./Charge")
local Fire = require("./Fire")
local Formations = require("./Formations")
local Grid = require("./Grid")
local Objectives = require("./Objectives")
local Ordnance = require("./Ordnance")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")
local Stakes = require("./Stakes")
local Targeting = require("./Targeting")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState

local SimpleBots = {}

SimpleBots.EVERY = 10 -- ticks between looks (1 s at 10 Hz)
SimpleBots.ENGAGE = 170 -- studs by man: an enemy this near, the bot goes for it
SimpleBots.CLOSE = 100 -- studs by man: it closes to about this
SimpleBots.REMNANT = 12 -- men: two regiments of which one has no more than this finish it from REMNANT_CLOSE studs ...
SimpleBots.REMNANT_CLOSE = 55 -- ... (Dec 25: a dozen men a side stared at 99 studs for minutes, hitting nobody)
SimpleBots.STEP = 35 -- studs: the least it steps in when it can't yet reach (so it turns and moves)
SimpleBots.SPREAD = 400 -- studs a point already sent a bot costs the next one
SimpleBots.KEEP = 15 -- studs: it keeps the enemy it shoots at unless another is this much nearer
SimpleBots.AGAIN = 25 -- studs: a goal this near the last one is the same, no new order
SimpleBots.RETRY = 10 -- seconds: a bot standing short of its goal is sent again after this
SimpleBots.ARRIVED = 30 -- studs from its goal: there
SimpleBots.FOOT_BESIDE_GUNS = 3 -- a side with fewer line bots than this (the guns' own place counted) brings no guns
SimpleBots.GUNS_REACH = 0.8 -- of the guns' range: an enemy in sight this near, they unlimber
SimpleBots.GUNS_BEHIND = 80 -- studs a battery on the road keeps behind the foremost foot
SimpleBots.GUNS_WAIT = 12 -- seconds with nobody in range and sight before they limber up and go on

SimpleBots.MATE_WITHIN = 420 -- studs: a line bot this near a player's regiment may become its mate
SimpleBots.MATE_LEAVES = 650 -- ... and stays it until he is this far off
SimpleBots.MATE_GAP = 62 -- studs between their middles, side by side
SimpleBots.MATE_NEAR = 45 -- studs from its place beside him: near enough
SimpleBots.HORSE_NEAR = 230 -- studs: horse riding straight at it from this near is feared (a square takes 6 s to form)
SimpleBots.SQUARE_FOR = 5 -- seconds without a threat before a square opens again

export type Bots = {
	mates: { [number]: number }, -- by a player's regiment: the bot that goes with it
	squared: { [number]: number }, -- when each bot in square last had horse to fear
	isHuman: (number) -> boolean, -- not the bots' (a player's, or one a campaign battle keeps)
	leads: (number) -> boolean, -- a person commands it, so a bot goes with it
	goals: { [number]: { x: number, z: number, at: number, back: boolean? } }, -- last move sent, by regiment (back: falling back)
	seen: { [number]: number }, -- when each battery last had an enemy to fire on
	resting: { [number]: boolean }, -- worn, and gone back to camp for fresh men (goBack)
	charged: { [number]: number }, -- when each regiment last charged an opening (it outlives a wipe-out)
}

function SimpleBots.new(isHuman: (number) -> boolean, leads: ((number) -> boolean)?): Bots
	return {
		leads = leads or isHuman,
		mates = {},
		squared = {},
		isHuman = isHuman,
		goals = {},
		seen = {},
		resting = {},
		charged = {},
	}
end

-- The camp's unit types: each player's own pick (roles, by regiment id), and on each side one bot, the
-- last regiment no player has, light infantry. The rest have no entry: line.
function SimpleBots.campRoles(roles: { [number]: string }?, regimentsPerSide: number): { [number]: string }
	local out: { [number]: string } = if roles then table.clone(roles) else {}
	for side = 1, 2 do
		for k = regimentsPerSide, 1, -1 do
			local id = (k - 1) * 2 + side
			if out[id] == nil then
				out[id] = "Light"
				break
			end
		end
		-- ... and the next one guns (Jeremy, Dec 25), unless a player of its side brings some or few bots are left.
		local free, last, guns = 0, nil :: number?, false
		for k = 1, regimentsPerSide do
			local id = (k - 1) * 2 + side
			if out[id] == nil then
				free += 1
				last = id
			elseif out[id] == "Artillery" then
				guns = true
			end
		end
		if last and not guns and free >= SimpleBots.FOOT_BESIDE_GUNS then
			out[last] = "Artillery"
		end
	end
	return out
end

-- What a wiped-out regiment comes back as: a player's as it was (nil); a bot's line, or light when no
-- other bot of its side is (a player may have left his horse, or taken the light bot's place).
function SimpleBots.respawnRole(state: BattleState, r: Regiment, isHuman: (number) -> boolean): string?
	if isHuman(r.id) then
		return nil
	end
	local light, guns, foot = false, false, 0
	for _, o in state.regiments do
		if o ~= r and o.side == r.side then
			local bot = not isHuman(o.id)
			light = light or (bot and o.role == "Light")
			guns = guns or o.role == "Artillery"
			foot += if bot and o.role == "Line" then 1 else 0
		end
	end
	if not light then
		return "Light"
	end
	return if not guns and foot + 1 >= SimpleBots.FOOT_BESIDE_GUNS then "Artillery" else "Line"
end

-- What a bot carries, by its unit type, the same every time it comes back: line infantry one of the full-length
-- muskets (equals, but for the ball), light infantry a military rifle, horse a sabre and pistols. All Standard. Ids
-- alternate between the sides (LobbyRules.roster), so the k-th regiment of each side carries the same.
local BOT_LINE = { "wpn_musket_line", "wpn_musket_long", "wpn_line_springfield", "wpn_line_potsdam" }
local BOT_LIGHT = { "wpn_rifle", "wpn_rifle_harpers" }
local BOT_GUNS = { "gun_british", "gun_french", "gun_nine", "gun_royal" }
function SimpleBots.arms(id: number, role: string): { [string]: string }?
	if role == "Line" then
		return { musket = BOT_LINE[(id - 1) // 2 % #BOT_LINE + 1], blade = "side_bayonet" }
	elseif role == "Light" then
		return { musket = BOT_LIGHT[(id - 1) // 2 % #BOT_LIGHT + 1], blade = "side_bayonet" }
	elseif role == "Cavalry" then
		return { blade = "side_sabre", pistol = "pist_american" }
	elseif role == "Artillery" then
		return { gun = BOT_GUNS[(id - 1) // 2 % #BOT_GUNS + 1] }
	end
	return nil
end

local function able(r: Regiment): boolean
	return RegimentSim.isAlive(r) and r.goneAt == nil and r.moraleState ~= "Broken" and r.moraleState ~= "Spent"
end

-- The nearest enemy (horseOnly: horse only) and how far off by man. One within `engage`
-- studs counts only in sight.
local function nearestEnemy(
	state: BattleState,
	r: Regiment,
	engage: number,
	only: ((Regiment, number) -> boolean)?
): (Regiment?, number)
	local best: Regiment? = nil
	local bestD = math.huge
	for _, e in state.regiments do
		if
			e.side ~= r.side
			and able(e)
			and Targeting.canBeTargeted(e)
			and not Targeting.inFriendlyMelee(state, r.side, e)
		then
			local d = Targeting.reach(r, e)
			if
				d < bestD
				and (only == nil or only(e, d))
				and (d > engage or Targeting.sight(state, r, e) ~= "blocked")
			then
				best, bestD = e, d
			end
		end
	end
	return best, bestD
end

-- The one it is told to shoot at already, unless another is KEEP studs nearer: between two enemies about as
-- near, a remnant swung from one to the other at every look and never fired (Dec 25).
local function keepTarget(state: BattleState, r: Regiment, enemy: Regiment?, d: number): (Regiment?, number)
	local id = r.assignedTargetId
	if enemy == nil or id == nil or id == enemy.id then
		return enemy, d
	end
	local old = Battle.regiment(state, id)
	if
		old == nil
		or not able(old)
		or not Targeting.canBeTargeted(old)
		or Targeting.inFriendlyMelee(state, r.side, old)
	then
		return enemy, d
	end
	local od = Targeting.reach(r, old)
	if od > d + SimpleBots.KEEP or od > SimpleBots.ENGAGE or Targeting.sight(state, r, old) == "blocked" then
		return enemy, d
	end
	return old, od
end

local function send(bots: Bots, state: BattleState, r: Regiment, x: number, z: number)
	local goal = bots.goals[r.id]
	local far = RegimentSim.distance(r.x, r.z, x, z)
	if far <= SimpleBots.ARRIVED then
		return -- there
	end
	local same = goal ~= nil and RegimentSim.distance(goal.x, goal.z, x, z) <= SimpleBots.AGAIN
	if same and (r.move ~= nil or state.time - (goal :: any).at < SimpleBots.RETRY) then
		return -- on its way (or just told)
	end
	bots.goals[r.id] = { x = x, z = z, at = state.time }
	Battle.order(state, r.id, { kind = "Move", x = x, z = z, facing = math.atan2(x - r.x, z - r.z) })
end

-- Closes on `enemy` (d studs off by man) to about CLOSE studs, straight at its centre and facing
-- it, so a bot off on its flank comes round in front of it; at least STEP studs a time, so a bot
-- near enough but facing badly still turns and steps in.
-- Where r steps to, closing on `enemy` (d studs off by man), and the facing (toward its centre).
function SimpleBots.stepToward(r: Regiment, enemy: Regiment, d: number, close: number?): (number, number, number)
	local cx, cz = RegimentSim.center(enemy)
	local away = math.max(RegimentSim.distance(r.x, r.z, cx, cz), 1)
	local step = math.min(math.max(d - (close or SimpleBots.CLOSE) * 0.95, SimpleBots.STEP), math.max(away - 40, 0))
	return r.x + (cx - r.x) * step / away, r.z + (cz - r.z) * step / away, math.atan2(cx - r.x, cz - r.z)
end

--[[
	Is r, standing loaded, waiting on a target it can't yet hit (Dec 24)? The target within ENGAGE
	studs by man, beyond CLOSE_ANYWAY, and beyond effective range or with under half its firing men
	able to reach it. The AI generals (AIPlanner) step their foot in on this too.
]]
function SimpleBots.outOfReach(state: BattleState, r: Regiment, t: Regiment): (boolean, number)
	local d = Targeting.reach(r, t)
	local weapon = state.balance.weapons[r.weapon]
	local waiting = d <= SimpleBots.ENGAGE
		and d > Fire.CLOSE_ANYWAY
		and (d > weapon.effectiveRange or Fire.reachShare(state, r, t) < 0.5)
	return waiting, d
end

local function approach(bots: Bots, state: BattleState, r: Regiment, enemy: Regiment, d: number, close: number?)
	local x, z, facing = SimpleBots.stepToward(r, enemy, d, close)
	local ground = if state.grid then Grid.terrainAt(state.grid, x, z) else "open"
	if ground == "river" or ground == "building" then
		-- Nobody can be sent there (Dec 25: at Rivercross both sides stood on their own bank for a whole
		-- deathmatch). By the way round to where the enemy stands: over a crossing.
		x, z = RegimentSim.center(enemy)
	end
	local goal = bots.goals[r.id]
	if goal and RegimentSim.distance(goal.x, goal.z, x, z) <= SimpleBots.AGAIN and r.move ~= nil then
		return -- on its way
	end
	bots.goals[r.id] = { x = x, z = z, at = state.time }
	Battle.order(state, r.id, { kind = "Move", x = x, z = z, facing = facing })
end

--[[
	Walk or run (Dec 24: they walked everywhere, 90 s to the first shot and again after each wipe-out).
	With the wind for it a bot runs to a goal a good way off, as the older AI's foot did, and drops to
	the walk near it, so it arrives with some left.
]]
local function pace(bots: Bots, state: BattleState, r: Regiment)
	local b = state.balance.bots
	local goal = bots.goals[r.id]
	local run = false
	if goal and r.move ~= nil then
		local far = RegimentSim.distance(r.x, r.z, goal.x, goal.z)
		local wind = if r.running then r.stamina > b.runUntil else r.stamina > b.runAbove
		run = wind and (goal.back == true or far > b.runBeyond)
	end
	if run ~= r.running then
		Battle.order(state, r.id, { kind = "Pace", run = run })
	end
end

-- Is `enemy` an opening for a bayonet charge by bot r now (Balance.bots.charge)? Rare on purpose.
function SimpleBots.opening(bots: Bots, state: BattleState, r: Regiment, enemy: Regiment, d: number): boolean
	local c = state.balance.bots.charge
	if
		r.role ~= "Line"
		or enemy.role == "Cavalry"
		or enemy.formation == "Square"
		or d > c.within
		or state.time - (bots.charged[r.id] or -math.huge) < c.every
		or r.strength < c.own * enemy.strength
	then
		return false
	end
	for _, o in state.regiments do
		if o.side == r.side and state.time - (bots.charged[o.id] or -math.huge) < c.sideEvery then
			return false
		end
	end
	local loading = enemy.reload >= c.reloading
	local worn = enemy.strength <= c.worn * enemy.startingStrength
	local flank = Arcs.band(enemy, r.x, r.z, state.balance) ~= "Front"
	return (loading or worn or flank) and (Charge.check(state, r, enemy))
end

-- Falls back `far` studs from `threat`: of eight ways, the one that ends farthest from every enemy and
-- nearest a friend's line, on open ground inside the field.
local function fallBack(bots: Bots, state: BattleState, r: Regiment, threat: Regiment, far: number)
	local goal = bots.goals[r.id]
	if goal and goal.back and r.move ~= nil and state.time - goal.at < state.balance.bots.light.again then
		return -- on its way
	end
	local grid = state.grid
	local tx, tz = RegimentSim.center(threat)
	local ux, uz = RegimentSim.forward(RegimentSim.headingTo(r.x, r.z, tx, tz))
	local bx, bz, best = r.x, r.z, -math.huge
	for k = 0, 7 do
		local fx, fz = RegimentSim.forward(k * math.pi / 4)
		if fx * ux + fz * uz > 0.1 then
			continue -- not toward it
		end
		local x, z = r.x + fx * far, r.z + fz * far
		if grid then
			local i = Grid.cellAt(grid, x + fx * 30, z + fz * 30)
			local ground = Grid.terrainAt(grid, x, z)
			if i == nil or ground == "building" or ground == "river" then
				continue
			end
		end
		local enemy, friend = 400, 400
		for _, o in state.regiments do
			if o ~= r and able(o) then
				local d = RegimentSim.distance(x, z, o.x, o.z)
				if o.side ~= r.side then
					enemy = math.min(enemy, d)
				elseif o.role == "Line" then
					friend = math.min(friend, d)
				end
			end
		end
		local score = enemy - 0.4 * friend
		if score > best then
			bx, bz, best = x, z, score
		end
	end
	if best == -math.huge then
		return
	end
	bots.goals[r.id] = { x = bx, z = bz, at = state.time, back = true }
	Battle.order(state, r.id, { kind = "Move", x = bx, z = bz, facing = math.atan2(tx - bx, tz - bz) })
end

-- How near a bot must be to shoot: a little inside its gun's effective range.
local function reachOf(state: BattleState, r: Regiment): number
	return state.balance.weapons[r.weapon].effectiveRange * 0.9
end

-- Behind its own planted stakes: it stands where it planted them.
local function atStakes(r: Regiment): boolean
	local s = r.stakes
	if s == nil then
		return false
	end
	local fx, fz = RegimentSim.forward(s.facing)
	return RegimentSim.distance(r.x, r.z, s.x - fx * Stakes.AHEAD, s.z - fz * Stakes.AHEAD) <= Stakes.LEFT
end

-- Need it not run from `horse`, d studs off? Its stakes stand between them, or will before the horse is there.
local function safeFrom(state: BattleState, r: Regiment, horse: Regiment, d: number): boolean
	local work = r.staking
	if work and work.on then
		return (work.doneAt - state.time) * state.balance.movement.speeds.Cavalry * 1.2 < d
	end
	return Stakes.between(r, horse.x, horse.z) ~= nil
end

-- Standing to shoot, against a side that has horse, it plants its stakes (Jeremy, Dec 25: "make them able to deploy
-- stakes"), taking up the row it left somewhere else first.
local function plant(state: BattleState, r: Regiment)
	if r.staking ~= nil or r.move ~= nil or r.marching or atStakes(r) then
		return
	end
	for _, o in state.regiments do
		if o.side ~= r.side and o.role == "Cavalry" then
			Battle.order(state, r.id, { kind = "Stakes", on = r.stakes == nil })
			return
		end
	end
end

-- Light infantry with an enemy about: runs from horse, steps back from foot that comes near, else shoots
-- from its own range, behind stakes if the enemy has horse (plant). Returns whether that is what it does this look.
local function light(bots: Bots, state: BattleState, r: Regiment): boolean
	local l = state.balance.bots.light
	-- From its own gun's range, if that is shorter (a player may have left it with a musket).
	local close = math.min(l.close, reachOf(state, r))
	local tooNear = math.min(l.tooNear, close * 0.65)
	local horse, hd = nearestEnemy(state, r, l.horse, function(e, d)
		return e.role == "Cavalry" and not safeFrom(state, r, e, d)
	end)
	if horse and hd <= l.horse then
		fallBack(bots, state, r, horse, l.horseBack)
		return true
	end
	local enemy, d = nearestEnemy(state, r, l.engage)
	if enemy == nil or d > l.engage then
		return false
	end
	-- Foot that comes near, also when horse its stakes hold off is nearer still (Dec 25: it stood at them, shot at
	-- from 20 studs, until it was wiped out).
	local foot, fd = nearestEnemy(state, r, tooNear, function(e)
		return e.role ~= "Cavalry"
	end)
	if foot and fd < tooNear then
		fallBack(bots, state, r, foot, l.back)
		return true
	end
	local goal = bots.goals[r.id]
	if goal and goal.back and r.move ~= nil then
		return true -- still falling back
	end
	if r.assignedTargetId ~= enemy.id then
		Battle.order(state, r.id, { kind = "Target", targetId = enemy.id })
	end
	local dug = atStakes(r) or r.staking ~= nil -- it doesn't leave its stakes for a better shot
	local far = if dug then math.max(close, reachOf(state, r)) else close + SimpleBots.AGAIN / 2
	if d <= far and Fire.reachShare(state, r, enemy) >= 0.5 then
		if r.move ~= nil then
			Battle.order(state, r.id, { kind = "Halt" })
		end
		bots.goals[r.id] = nil
		plant(state, r)
	else
		approach(bots, state, r, enemy, d, close)
	end
	return true
end

-- A battery: goes along behind the foot until an enemy is in sight and range, unlimbers there and fires (the Sim lays
-- the guns and picks the load) until nobody has been for GUNS_WAIT seconds; then limbers up and goes on. Returns
-- whether it is staying where it is.
local function battery(bots: Bots, state: BattleState, r: Regiment): boolean
	if Battery.fixed(r) then
		return true -- (one a player left: it never moves, and fires by itself)
	end
	local reach = Ordnance.of(r, state.balance).range
	local limbered = r.formation == "Limbered"
	local engage = reach * (if limbered then SimpleBots.GUNS_REACH else 1)
	local enemy, d = nearestEnemy(state, r, engage)
	if r.gunType == "mortar" and (limbered or enemy == nil or d > engage) then
		-- It throws at whoever its side sees, so it is set down for any of those (but not for one too near to hit).
		local mark = Artillery.marks(state, r)[1]
		enemy, d = if mark then mark.target else nil, if mark then mark.d else math.huge
	end
	if enemy and d <= engage and not r.sheltered then
		bots.seen[r.id] = state.time
		if limbered then
			bots.goals[r.id] = nil
			Battle.order(state, r.id, { kind = "Formation", formation = "Unlimbered" })
		end
		return true
	end
	if not limbered then
		if state.time - (bots.seen[r.id] or -math.huge) < SimpleBots.GUNS_WAIT then
			return true
		end
		Battle.order(state, r.id, { kind = "Formation", formation = "Limbered" })
	end
	if r.formingTo ~= nil then
		return true
	end
	-- On the road it keeps behind the foot nearest the enemy, never ahead of them (Dec 25: at Rivercross a battery
	-- went over the bridge alone and died on the far bank). With no foot on the field it goes for the points itself.
	local front: Regiment? = nil
	local frontGap = math.huge
	for _, f in state.regiments do
		if f.side == r.side and (f.role == "Line" or f.role == "Light") and able(f) then
			for _, e in state.regiments do
				if e.side ~= r.side and able(e) then
					local gap = RegimentSim.distance(f.x, f.z, e.x, e.z)
					if gap < frontGap then
						front, frontGap = f, gap
					end
				end
			end
		end
	end
	if front == nil then
		return false
	end
	local far = RegimentSim.distance(r.x, r.z, front.x, front.z)
	if far > SimpleBots.GUNS_BEHIND then
		local k = (far - SimpleBots.GUNS_BEHIND) / far
		send(bots, state, r, r.x + (front.x - r.x) * k, r.z + (front.z - r.z) * k)
	elseif r.move ~= nil then
		bots.goals[r.id] = nil
		Battle.order(state, r.id, { kind = "Halt" })
	end
	return true
end

-- Worn, and nobody on it: back to the nearest camp for fresh men (Balance.bots.refill, Respawn.REFILL), a little apart
-- from the others there, and stays, firing at whoever comes, until it is nearly whole. Returns whether that is what it does.
local function goBack(bots: Bots, state: BattleState, r: Regiment): boolean
	local b = state.balance.bots.refill
	local share = r.strength / r.startingStrength
	if not state.refill or state.camps == nil or share >= b.till or Battery.fixed(r) then
		bots.resting[r.id] = nil
		return false
	end
	if share >= b.own and not bots.resting[r.id] then
		return false
	end
	if r.refillAt and bots.resting[r.id] and r.move == nil then
		return true -- fresh men are joining it
	end
	local enemy, d = nearestEnemy(state, r, b.away)
	if enemy and d <= b.away and r.refillAt == nil then
		bots.resting[r.id] = nil
		return false
	end
	bots.resting[r.id] = true
	local best: SimTypes.Camp? = nil
	local bestD = math.huge
	for _, camp in (state.camps :: any)[r.side] do
		local far = RegimentSim.distance(r.x, r.z, camp.x, camp.z)
		if far < bestD then
			best, bestD = camp, far
		end
	end
	if best == nil then
		return false
	end
	if r.role == "Artillery" and r.formation ~= "Limbered" then
		if r.formingTo == nil then
			Battle.order(state, r.id, { kind = "Formation", formation = "Limbered" })
		end
		return true
	end
	send(bots, state, r, best.x + ((r.id - 1) // 2 % 3 - 1) * 28, best.z)
	return true
end

-- What a player left it with that a bot never uses: hold fire, Square, Follow, a kept facing
-- (Dec 24: a regiment left holding its fire stood silent for the rest of the battle).
local function takeOver(bots: Bots, state: BattleState, r: Regiment)
	r.following = false
	r.holdFacing = false
	r.shot = nil -- (bots' guns choose their load)
	if r.holdFire then
		Battle.order(state, r.id, { kind = "FireMode", holdFire = false })
	end
	if (r.formingTo or r.formation) == "Square" and bots.squared[r.id] == nil then
		Battle.order(state, r.id, { kind = "Formation", formation = Formations.openFor(r.role) })
	end
end

-- Is this horse riding straight at r, near enough that a square has to begin now?
local function ridesAt(e: Regiment, r: Regiment): boolean
	local move = e.move
	if move == nil or e.brawl ~= nil then
		return false
	end
	local cx, cz = RegimentSim.center(r)
	local going = RegimentSim.headingTo(e.x, e.z, move.x, move.z)
	local at = RegimentSim.headingTo(e.x, e.z, cx, cz)
	return RegimentSim.distance(e.x, e.z, cx, cz) <= SimpleBots.HORSE_NEAR
		and math.abs(RegimentSim.angleDiff(going, at)) <= math.rad(20)
end

-- Line foot with horse coming at it: into square, and out of it when none has for a while. Returns whether it stays
-- in (or goes into) one. Not with enemy foot close by, unless the horse is charging already: a square is a big mark.
local function square(bots: Bots, state: BattleState, r: Regiment): boolean
	if r.role ~= "Line" then
		return false
	end
	local inSquare = (r.formingTo or r.formation) == "Square"
	local threat, charging = false, false
	for _, e in state.regiments do
		if e.side ~= r.side and e.role == "Cavalry" and able(e) and not e.sheltered then
			if AIPolicy.cavalryThreat(r, e, state.balance) or ridesAt(e, r) then
				threat = true
				charging = charging or e.charge ~= nil
			end
		end
	end
	if inSquare then
		if threat then
			bots.squared[r.id] = state.time
		elseif state.time - (bots.squared[r.id] or -math.huge) >= SimpleBots.SQUARE_FOR then
			bots.squared[r.id] = nil
			Battle.order(state, r.id, { kind = "Formation", formation = "Line" })
			return false
		end
		return true
	end
	if not threat or r.sheltered then
		return false
	end
	if not charging then
		local foot, d = nearestEnemy(state, r, SimpleBots.CLOSE, function(e)
			return e.role ~= "Cavalry"
		end)
		if foot and d <= SimpleBots.CLOSE then
			return false
		end
	end
	bots.goals[r.id] = nil
	bots.squared[r.id] = state.time
	Battle.order(state, r.id, { kind = "Formation", formation = "Square" })
	return true
end

-- Who goes with whom: each player's regiment of this side keeps its line bot, or gets the nearest free one.
-- Returns bot id -> the player's regiment.
local function mates(bots: Bots, state: BattleState, side: number, list: { Regiment }): { [number]: Regiment }
	local out: { [number]: Regiment } = {}
	local leaders: { Regiment } = {}
	for _, h in state.regiments do
		if h.side == side and bots.leads(h.id) and able(h) and not h.sheltered then
			table.insert(leaders, h)
		elseif h.side == side then
			bots.mates[h.id] = nil
		end
	end
	local function free(b: Regiment): boolean
		return b.role == "Line" and out[b.id] == nil and not bots.resting[b.id]
	end
	for _, h in leaders do
		for _, b in list do
			if b.id == bots.mates[h.id] then
				if free(b) and RegimentSim.distance(b.x, b.z, h.x, h.z) <= SimpleBots.MATE_LEAVES then
					out[b.id] = h
				else
					bots.mates[h.id] = nil
				end
			end
		end
	end
	for _, h in leaders do
		local id = bots.mates[h.id]
		if id == nil or out[id] ~= h then
			local best: Regiment?, bestD = nil, SimpleBots.MATE_WITHIN
			for _, b in list do
				local d = RegimentSim.distance(b.x, b.z, h.x, h.z)
				if free(b) and not b.sheltered and d < bestD then
					best, bestD = b, d
				end
			end
			bots.mates[h.id] = if best then best.id else nil
			if best then
				out[best.id] = h
			end
		end
	end
	return out
end

-- The mate's place: beside where he stands, or where he is marching to, on the side it is on already, facing his way.
local function beside(bots: Bots, state: BattleState, r: Regiment, h: Regiment)
	local hx, hz, facing = h.x, h.z, h.facing
	if h.move then
		hx, hz = h.move.x, h.move.z
		facing = h.move.facing or RegimentSim.headingTo(h.x, h.z, hx, hz)
	end
	local rx, rz = RegimentSim.right(facing)
	local on = if (r.x - hx) * rx + (r.z - hz) * rz >= 0 then 1 else -1
	local gap = SimpleBots.MATE_GAP * (if h.role == "Line" then 1 else 1.3)
	local bestX, bestZ: number? = nil, nil
	for _, s in { on, -on } do
		local x, z = hx + rx * gap * s, hz + rz * gap * s
		local grid = state.grid
		local ground = if grid then Grid.terrainAt(grid, x, z) else "open"
		if ground ~= "river" and ground ~= "building" then
			bestX, bestZ = x, z
			break
		end
	end
	if bestX == nil or bestZ == nil then
		return
	end
	local goal = bots.goals[r.id]
	local far = RegimentSim.distance(r.x, r.z, bestX, bestZ)
	if r.move == nil and far <= SimpleBots.MATE_NEAR then
		return -- beside him
	elseif goal and r.move ~= nil and RegimentSim.distance(goal.x, goal.z, bestX, bestZ) <= SimpleBots.AGAIN then
		return -- on its way
	elseif goal and r.move == nil and state.time - goal.at < 3 then
		return -- just told
	end
	bots.goals[r.id] = { x = bestX, z = bestZ, at = state.time }
	Battle.order(state, r.id, { kind = "Move", x = bestX, z = bestZ, facing = facing })
end

-- One side's bots: who goes to which point.
local function plan(bots: Bots, state: BattleState, side: number, list: { Regiment })
	local hold = state.hold
	local sent: { [number]: number } = {} -- node id -> bots sent there this look
	local with = mates(bots, state, side, list)
	for _, r in list do
		if square(bots, state, r) then
			continue
		end
		if goBack(bots, state, r) then
			continue
		end
		if r.role == "Light" and light(bots, state, r) then
			continue
		end
		if r.role == "Artillery" and battery(bots, state, r) then
			continue
		end
		local enemy, d = nearestEnemy(state, r, SimpleBots.ENGAGE)
		enemy, d = keepTarget(state, r, enemy, d)
		local leader = with[r.id]
		if leader then
			-- The one he shoots at or charges, if it is near enough: two regiments on one.
			local id = leader.assignedTargetId or leader.chargeTargetId or leader.targetId
			local his = if id then Battle.regiment(state, id) else nil
			if his and his.side ~= side and able(his) and Targeting.canBeTargeted(his) then
				local hd = Targeting.reach(r, his)
				if
					hd <= SimpleBots.ENGAGE
					and (enemy == nil or d > Fire.CLOSE_ANYWAY)
					and not Targeting.inFriendlyMelee(state, side, his)
					and Targeting.sight(state, r, his) ~= "blocked"
				then
					enemy, d = his, hd
				end
			end
		end
		if enemy and d <= SimpleBots.ENGAGE and r.role ~= "Artillery" then
			if SimpleBots.opening(bots, state, r, enemy, d) then
				bots.goals[r.id] = nil
				bots.charged[r.id] = state.time
				Battle.order(state, r.id, { kind = "Charge", targetId = enemy.id })
				continue
			end
			-- It shoots at the one it closes on (Dec 24, the stare: a bot halted for its nearest
			-- enemy while its sticky target stood 190 studs off, out of range, and never fired).
			if r.assignedTargetId ~= enemy.id then
				Battle.order(state, r.id, { kind = "Target", targetId = enemy.id })
			end
			-- Horse a player left can't shoot: in reach it charges, or it would stand there (Dec 24).
			if r.role == "Cavalry" and Charge.check(state, r, enemy) then
				bots.goals[r.id] = nil
				Battle.order(state, r.id, { kind = "Charge", targetId = enemy.id })
				continue
			end
			local close = SimpleBots.CLOSE
			if math.min(r.strength, enemy.strength) <= SimpleBots.REMNANT then
				close = SimpleBots.REMNANT_CLOSE
			end
			local near = d <= Fire.CLOSE_ANYWAY -- this close it fires anyway; no closer (no walking into them)
			if d <= close and (near or Fire.reachShare(state, r, enemy) >= 0.5) then
				if r.move ~= nil then
					Battle.order(state, r.id, { kind = "Halt" })
				end
				bots.goals[r.id] = nil
			else
				approach(bots, state, r, enemy, d, close)
			end
			continue
		end
		if leader then
			beside(bots, state, r, leader)
			continue
		end
		local best, bestCost = nil :: any, math.huge
		for _, n in if hold then hold.nodes else {} do
			if Objectives.holder(n) ~= side then
				local cost = RegimentSim.distance(r.x, r.z, n.x, n.z) + (sent[n.id] or 0) * SimpleBots.SPREAD
				if cost < bestCost then
					best, bestCost = n, cost
				end
			end
		end
		if best then
			local k = sent[best.id] or 0
			sent[best.id] = k + 1
			-- Two at one point stand side by side in its circle.
			local off = if k == 0 then 0 else (if k % 2 == 1 then 1 else -1) * 30
			send(bots, state, r, best.x + off, best.z)
		elseif enemy then
			approach(bots, state, r, enemy, d) -- every point is ours: at the nearest enemy
		end
	end
end

function SimpleBots.step(bots: Bots, state: BattleState)
	if state.tick % SimpleBots.EVERY ~= 0 then
		return
	end
	local sides: { { Regiment } } = { {}, {} }
	for _, r in state.regiments do
		local list = sides[r.side]
		r.cautiousFire = not bots.isHuman(r.id) or nil
		if not bots.isHuman(r.id) then
			-- A player's facing order holds for 10 s against turning to the enemy; a bot's march is no such order (Dec 26:
			-- halted with an enemy close on its flank or behind it, it stood loaded, facing away, for those 10 s).
			r.lastFacingOrderAt = -math.huge
		end
		if list and not bots.isHuman(r.id) and able(r) and r.charge == nil and r.brawl == nil then
			takeOver(bots, state, r)
			table.insert(list, r)
		elseif not able(r) or bots.isHuman(r.id) then
			bots.goals[r.id] = nil -- a player has it, or it is down: forget its march
			bots.resting[r.id] = nil
			bots.squared[r.id] = nil
		end
	end
	for side = 1, 2 do
		plan(bots, state, side, sides[side])
		for _, r in sides[side] do
			pace(bots, state, r)
		end
	end
end

-- The Sim's ai hook (Battle config.ai).
function SimpleBots.hook(bots: Bots): (state: BattleState) -> ()
	return function(state: BattleState)
		SimpleBots.step(bots, state)
	end
end

return SimpleBots
