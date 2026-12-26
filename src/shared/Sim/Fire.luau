--!strict
--[[
	Fire: step 5 of the tick (bible 7.1), infantry volleys (artillery is Artillery.luau). Deaths, morale and
	tickets are applied through Battle's hook so effects happen in the same order every run (arrays
	only, regiments in id order, guns in gun order).

	Infantry:
	- Auto-fire goes as soon as the regiment is loaded and its target is within effective range
	  (150 musket); "Fire now" allows max range. A bot (r.cautiousFire, SimpleBots) also waits
	  until half its firing men can reach the target (Fire.reachShare, Dec 24). Hold fire keeps the target and stops auto volleys.
	- Fire by command (7B.21): holding, loaded for 5 s and with a target, "Fire now" starts "Make
	  ready" (0.8 s) and "Present" (0.6 s), then a full volley; within command.closeRange studs (100) it aims ×1.25 and costs
	  the target an extra -5 morale.
	- Every volley uses cover (7B.4), partial sight ×0.75 (7B.23) and smoke on the line (7B.6), and
	  leaves its own smoke cloud.
	- Loose order (light infantry, Jeremy Dec 23) fires no volleys: aimed shots man by man, a few
	  men at a time (Balance volley.skirmishGroup) going round the regiment, each man still once a
	  reload. Each group is a Volley event with its few shooters and a small puff of smoke.
	  Fire by command still gives a full volley.
	- Every shot may misfire (Combat). Plug bayonets go in when an enemy is close and stop the regiment firing.
	- Horse with pistols or a carbine (Dec 24; the gun's own range and load): once halted for `draw` seconds
	  with an enemy in front in range, the front rank fires one volley, then loads,
	  halted like foot. Never on the move, in a charge or hand to hand. Horse without either never fires.
]]

local Arcs = require("./Arcs")
local Arsenal = require("./Arsenal")
local Battery = require("./Battery")

local Ballistics = require("./Ballistics")
local Combat = require("./Combat")
local Cover = require("./Cover")
local Disorder = require("./Disorder")
local Formations = require("./Formations")
local LineOfSight = require("./LineOfSight")
local Men = require("./Men")
local Morale = require("./Morale")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")
local Smoke = require("./Smoke")
local Targeting = require("./Targeting")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState

local Fire = {}

export type Hooks = {
	-- Applies victims from `attacker` to `target` and the morale loss; returns kills.
	applyHits: (
		state: BattleState,
		attacker: Regiment,
		target: Regiment,
		victims: { number },
		loss: Morale.FireLoss,
		dirX: number,
		dirZ: number
	) -> number,
}

Fire.CLOSE_ANYWAY = 60 -- studs (by man): a bot this close fires however few of its men bear

--[[
	The share of r's firing men who could hit `target` now (Dec 24): each has some of its men within
	±45° of his front and within effective range (Arcs.aimPoint). Bots (r.cautiousFire) only open
	fire once this is at least half: an enemy off on a flank 135 studs away used to stand and shoot
	with hardly anyone able to hit.
]]
-- Looked up at most every REACH_CACHE seconds per regiment and target (it walks every man's line).
Fire.REACH_CACHE = 0.5
local reachCache: { [Regiment]: { target: number, at: number, share: number } } = setmetatable({}, { __mode = "k" }) :: any

function Fire.reachShare(state: BattleState, r: Regiment, target: Regiment): number
	local c = reachCache[r]
	if c and c.target == target.id and state.time >= c.at and state.time - c.at < Fire.REACH_CACHE then
		return c.share
	end
	local share = Fire.reachShareNow(state, r, target)
	reachCache[r] = { target = target.id, at = state.time, share = share }
	return share
end

function Fire.reachShareNow(state: BattleState, r: Regiment, target: Regiment): number
	local balance = state.balance
	local range = Arsenal.gun(r, balance).effectiveRange
	local slots = Arcs.firingSlots(r, balance)
	if #slots == 0 or r.sheltered then
		return 0
	end
	local men: { Arcs.Mark } = {}
	local enemies = Men.positions(target)
	for _, slot in RegimentSim.hittableSlots(target) do
		local p = enemies[slot]
		if p then
			table.insert(men, { slot = slot, x = p.x, z = p.z, down = false })
		end
	end
	local positions = Men.positions(r)
	local half = Arcs.manHalfAngle(r, balance)
	local n = 0
	for _, slot in slots do
		local from = positions[slot]
		local ax, az = nil, nil
		if from then
			ax, az = Arcs.aimPoint(from, r.facing, half, range, men)
		end
		-- (Dec 24) a man with a building in his way can't reach.
		if from and ax and az and not LineOfSight.wallBetween(state.grid, from.x, from.z, ax, az) then
			n += 1
		end
	end
	return n / #slots
end

-- Horse fires only with pistols or a carbine (weapons with a `draw`).
local function canFire(r: Regiment, balance: SimTypes.Balance): boolean
	return (r.role ~= "Cavalry" or Arsenal.gun(r, balance).draw ~= nil)
		and r.moraleState ~= "Broken"
		and r.moraleState ~= "Spent"
		and r.strength > 0
end

-- Do men with plug bayonets have them in the muzzles now: fighting, charging, or an enemy right upon them?
local function closeEnough(state: BattleState, r: Regiment): boolean
	if state.inMelee[r.id] or r.brawl ~= nil or r.charge ~= nil then
		return true
	end
	for _, e in state.regiments do
		if e.side ~= r.side and RegimentSim.isAlive(e) then
			if (e.charge and e.charge.targetId == r.id) or Targeting.reach(r, e) <= state.balance.arsenal.plugRange then
				return true
			end
		end
	end
	return false
end

-- Marching, or still turning or wheeling on a move order: nobody loads.
function Fire.onTheMove(r: Regiment): boolean
	return r.marching or r.move ~= nil
end

-- Is the regiment ready for fire by command right now?
function Fire.canCommand(state: BattleState, r: Regiment): boolean
	return r.holdFire
		and r.reload <= 0
		and r.loadedSince ~= nil
		and state.time - (r.loadedSince :: number) >= state.balance.command.holdSeconds
		and r.targetId ~= nil
end

-- Starts a fire-by-command volley (Make ready, Present, Fire). Returns false if not ready.
function Fire.command(state: BattleState, r: Regiment): boolean
	if not Fire.canCommand(state, r) or r.commandFireAt ~= nil then
		return false
	end
	local c = state.balance.command
	r.commandFireAt = state.time + c.makeReady + c.present
	return true
end

-- Height (7B.5): firing down 6+ studs hits +10%, up 6+ studs -10%.
function Fire.heightMult(state: BattleState, shooter: Regiment, target: Regiment): number
	local h = state.balance.height
	local cx, cz = RegimentSim.center(target)
	local drop = Targeting.ground(state, shooter.x, shooter.z) - Targeting.ground(state, cx, cz)
	return if drop >= h.hill then h.downhill elseif drop <= -h.hill then h.uphill else 1
end

-- Aims a volley now and returns how to land it. Fire.infantry lands every volley of the tick after
-- all of them are aimed, so volleys in the same tick are simultaneous (no edge to the lower id).
--[[
	The next few men of a Loose regiment to fire: Balance volley.skirmishGroup of its firing men,
	going round from where the last shots left off. Returns them and the share of the regiment's
	firing men they are (so the next shots come that share of a reload later).
]]
function Fire.skirmishers(state: BattleState, r: Regiment): ({ number }, number)
	local all = Arcs.firingSlots(r, state.balance)
	local n = #all
	if n == 0 then
		return all, 1
	end
	local group = math.clamp(state.balance.volley.skirmishGroup or 4, 1, n)
	local start = ((r.skirmishNext or 0) % n)
	local out: { number } = {}
	for k = 0, group - 1 do
		table.insert(out, all[(start + k) % n + 1])
	end
	r.skirmishNext = (start + group) % n
	return out, group / n
end

local function volley(
	state: BattleState,
	r: Regiment,
	target: Regiment,
	commanded: boolean,
	hooks: Hooks,
	group: { number }?,
	share: number?
): (() -> ())?
	local balance = state.balance
	local cx, cz = RegimentSim.center(target)
	local d = math.max(RegimentSim.distance(r.x, r.z, cx, cz), 1e-6)
	local close = commanded and d <= balance.command.closeRange
	local cover, coveredShare =
		Cover.forRegiment(state.grid, RegimentSim.worldPositions(target), target.startingStrength, r.x, r.z, balance)
	-- Per-man partial defilade (7B.23): the hidden share of the front rank takes ×0.75.
	local hiddenShare = Targeting.partialShare(state, r, target)
	local partial = 1 - hiddenShare * (1 - balance.los.partialTaken)
	local hill = Fire.heightMult(state, r, target)
	local smoke = Smoke.factor(state.clouds, r.x, r.z, cx, cz, balance)
	local result = Combat.volley(r, target, state.rng, balance, {
		cover = cover,
		defense = partial * smoke * Disorder.taken(target, state.time, balance),
		offense = hill * (if close then balance.command.closeAim else 1) * Disorder.fire(r, state.time, balance),
		longShot = r.fireNow == true,
		slots = group,
		grid = state.grid,
	})
	if result.shooters == 0 and result.walled > 0 then
		-- Every man who would fire has a building in his way: no volley, no reload spent (a look
		-- again in a second, not every tick).
		r.reload = math.max(r.reload, 1)
		return nil
	end
	if result.shooters == 0 and group and share == nil then
		-- None of a battery's guards bears on him: they stay loaded, and look again in a second.
		r.reload = math.max(r.reload, 1)
		return nil
	end
	if result.shooters == 0 and group and not commanded then
		-- Not one of these skirmishers bears on it: no shot, so no smoke and no bang (Dec 24, the
		-- audit's blanks). Their turn passes as if they had fired, so the pace of fire is the same.
		r.reload = Arsenal.gun(r, balance).reload * r.stats.reload * (share or 1)
		return nil
	end
	local dirX, dirZ = (cx - r.x) / d, (cz - r.z) / d
	local crossfire = Morale.inCrossfire(target, r.id, dirX, dirZ, state.time, balance)
	-- A little spread in every reload (Balance volley.reloadJitter): two lines don't stay locked in
	-- step, so a regiment that reloads 1% faster doesn't simply fire first every time.
	local jitter = balance.volley.reloadJitter
	-- Discipline (Dec 22): drilled men fumble less, so their reloads keep closer to the regiment's
	-- best pace: the spread above the fastest shrinks with the Discipline stat (to 0.8 of it maxed).
	local spreadUp = 2 * jitter * (1 - (1 - r.stats.discipline) * 0.5)
	local reload = Arsenal.gun(r, balance).reload * r.stats.reload * (1 - jitter + state.rng:range(0, spreadUp))
	if r.moraleState == "Shaken" then
		reload *= balance.volley.shakenReload
	end
	r.reload = reload * (share or 1)
	r.fireNow = false
	r.loadedSince = nil
	return function()
		local kills = hooks.applyHits(state, r, target, result.victims, {
			kills = #result.victims,
			band = result.band,
			crossfire = crossfire,
			moraleMult = Cover.moraleMult(coveredShare, balance),
			extra = if close then balance.command.closeMorale else nil,
		}, dirX, dirZ)
		Fire.record(state, r, target, kills, result.shooters, result.band, coveredShare, group)
	end
end

--[[
	A volley's Volley event (sound, words, muzzle flash on clients) and its smoke bank, for every
	volley: aimed ones, a charge's reaction volley and a square's volley at bouncing horse. The bank
	is as wide as the files that fired: a column's 8, a square's face, a line's front.
]]
function Fire.record(
	state: BattleState,
	r: Regiment,
	target: Regiment,
	kills: number,
	shooters: number,
	band: SimTypes.Band,
	coveredShare: number?,
	group: { number }? -- Loose: the few men who fired (their puff of smoke is theirs only)
)
	local event: SimTypes.Event = {
		kind = "Volley",
		from = r.id,
		to = target.id,
		hits = kills,
		shooters = shooters,
		band = band,
		cover = coveredShare or 0,
		-- Item 9: the ball spread (veterans shoot tighter) and a seed, so every client draws the
		-- same misses without the server sending them.
		spread = Ballistics.spread(r, state.balance),
		seed = state.rng:int(0, 65535),
	}
	table.insert(state.events, event)
	if group then
		-- Aimed shots: a small puff where those men stand, not a bank along the front.
		local positions = RegimentSim.worldPositions(r)
		local sx, sz, n = 0, 0, 0
		for _, slot in group do
			local p = positions[slot]
			if p then
				sx, sz, n = sx + p.x, sz + p.z, n + 1
			end
		end
		if n > 0 then
			Smoke.add(
				state.clouds,
				sx / n,
				sz / n,
				r.facing,
				n * Formations.LOOSE_FILE,
				state.time,
				state.weather,
				state.balance
			)
		end
		return
	end
	local files = math.min(RegimentSim.liveFiles(r), math.ceil(r.strength / 2))
	if r.formation ~= "Square" then
		-- Only part fired (men out of their cone, or behind a building): a narrower bank.
		local firing = #Arcs.firingSlots(r, state.balance)
		if firing > 0 then
			files = math.max(1, math.ceil(files * math.clamp(shooters / firing, 0.25, 1)))
		end
	end
	local facing = r.facing
	if r.formation == "Square" then
		local cx, cz = RegimentSim.center(target)
		facing = RegimentSim.headingTo(r.x, r.z, cx, cz) -- the face toward the target
	end
	Smoke.add(
		state.clouds,
		r.x,
		r.z,
		facing,
		files * Formations.FILE_SPACING * r.spacing,
		state.time,
		state.weather,
		state.balance
	)
end

function Fire.infantry(state: BattleState, dt: number, hooks: Hooks)
	local balance = state.balance
	local landing: { () -> () } = {}
	for _, r in state.regiments do
		local draw = if r.role == "Cavalry" then Arsenal.gun(r, balance).draw else nil
		if draw and (Fire.onTheMove(r) or state.inMelee[r.id] or r.charge ~= nil) then
			r.drawnAt = state.time + draw
		end
		if Arsenal.hasPlug(r, balance) and closeEnough(state, r) then
			r.pluggedUntil = state.time + balance.arsenal.plugSeconds
		end
		if
			r.role ~= "Artillery"
			and canFire(r, balance)
			and not state.inMelee[r.id]
			and r.charge == nil
			and not Arsenal.plugged(r, state.time)
		then
			-- They only load standing still (Jeremy Dec 22: "run and shoot, run and shoot" was the best
			-- way to fight). On the move the reload waits where it was and goes on at the halt.
			if not Fire.onTheMove(r) then
				-- Their officer beside them: they load faster (Dec 24, Balance.officer).
				r.reload = math.max(0, r.reload - (if r.officerNear then dt / balance.officer.reload else dt))
			end
			if r.reload <= 0 and r.holdFire then
				r.loadedSince = r.loadedSince or state.time
			elseif not r.holdFire then
				r.loadedSince = nil
			end

			local weapon = Arsenal.gun(r, balance)
			local found, inArc = Targeting.update(state, r, weapon.maxRange)
			if not inArc or (found and Targeting.beyondCone(r, found, balance)) then
				Targeting.autoFace(state, r, weapon.maxRange, dt, found)
			end
			local target = if inArc and not r.sheltered then found else nil -- (nobody shoots out of a camp)

			if r.commandFireAt ~= nil and state.time >= (r.commandFireAt :: number) then
				r.commandFireAt = nil
				if target then
					local land = volley(state, r, target, true, hooks)
					if land then
						table.insert(landing, land)
					end
				end
			elseif
				target
				and r.reload <= 0
				and not r.holdFire
				and not r.marching
				and state.time >= (r.settleUntil or -math.huge) -- still facing round (Dec 23)
				and state.time >= (r.drawnAt or -math.huge) -- pistols still in the holsters
			then
				-- Range by man: enemy men within effective range of its men (Targeting.reach).
				local reach = Targeting.reach(r, target)
				local ready = reach <= weapon.effectiveRange or r.fireNow
				if
					ready
					and r.cautiousFire
					and not r.fireNow
					and reach > Fire.CLOSE_ANYWAY
					and Fire.reachShare(state, r, target) < 0.5
				then
					ready = false -- a bot waits until half its men can reach (it closes in)
				end
				if ready then
					if r.formation == "Loose" then
						local group, share = Fire.skirmishers(state, r)
						local land = volley(state, r, target, false, hooks, group, share)
						if land then
							table.insert(landing, land)
						end
					else
						local land = volley(state, r, target, false, hooks)
						if land then
							table.insert(landing, land)
						end
					end
				end
			end
		end
	end
	-- A battery's guards (Jeremy Dec 24) fire their muskets at what comes near while the guns are in action.
	for _, r in state.regiments do
		if
			r.role == "Artillery"
			and canFire(r, balance)
			and Battery.inAction(r)
			and not state.inMelee[r.id]
			and not Fire.onTheMove(r)
		then
			r.reload = math.max(0, r.reload - dt)
			if r.reload <= 0 and not r.holdFire then
				local weapon = Arsenal.gun(r, balance)
				local found, inArc = Targeting.update(state, r, weapon.maxRange)
				local guards = Battery.guards(r)
				if found and inArc and #guards > 0 and Targeting.reach(r, found) <= weapon.effectiveRange then
					local land = volley(state, r, found, false, hooks, guards)
					if land then
						table.insert(landing, land)
					end
				end
			end
		end
	end
	for _, land in landing do
		land()
	end
end

return Fire
