--!strict
--[[
	camptest (Dec 24): whole battles exactly as the field camp runs them with nobody but bots, 5 v 5
	SimpleBots on Millfield or another map (BattleService, HoldMode, MatchService), without a server.
	  lune run tools/camptest [hold | standard] [seeds = 3] [first seed = 1]
	  CAMP_MAP=Ridge (or another) for another map than Millfield.
	  CAMP_HORSE=1 for a horse regiment a side (bots ride it as they do one its player left).
	  CAMP_GUNS=twelve (or another of Config/GunNames): that gun for the batteries, which come back with it.
	  CAMP_REFILL=off: no fresh men at camp; "every=5,share=0.1": other numbers (Respawn.REFILL).
	  CAMP_ZONE=off: no circles of spawn protection; 150: another size (SpawnZone.RADIUS).
	  CAMP_ONE=Cavalry (or another unit type): regiment 1 is a player's of that type, who never goes back for men, or
	  with CAMP_YOYO=1 does under half every time; the line ends with its kills and losses.
	  CAMP_BACK=1 (or 2): only that side's bots go back to be filled up; 0: neither.
	  CAMP_SIT=siege: side 1's first two line regiments do nothing but stand 130 studs before the enemy's middle camp
	  and shoot; home: its three line regiments stand at their own three camps.
	  CAMP_TUNE="tick=3,melee.brawlHorse=2" tries numbers without editing them (tick: the scoring tick).
	Split the seeds over two processes: a match takes 10 to 20 s of real time.
	A line a match, then the average: how it ended and when, men lost, first shot, charges by foot and
	horse, share of the dead that fell to volleys, frozen pairs (two enemy regiments touching, neither
	in a hand to hand fight, for over 10 s, and the longest), share of bots' marching time spent at a
	run, and by role: kills and losses. The average gives the kills of one regiment's place a battle by
	role, which is what Economy.PAY.perKill is set from.
]]

local process = require("@lune/process")

local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local BattleMode = require("../src/shared/Sim/BattleMode")
local Catalog = require("../src/shared/Config/Catalog")
local Lobby = require("../src/shared/Config/Lobby")
local LobbyRules = require("../src/shared/Sim/LobbyRules")
local MatchRules = require("../src/shared/Sim/MatchRules")
local Melee = require("../src/shared/Sim/Melee")
local Maps = {
	Millfield = require("../src/shared/Maps/Millfield") :: any,
	Rivercross = require("../src/shared/Maps/Rivercross") :: any,
	Ridge = require("../src/shared/Maps/Ridge") :: any,
	Pinewood = require("../src/shared/Maps/Pinewood") :: any,
	FrozenLake = require("../src/shared/Maps/FrozenLake") :: any,
}
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local Respawn = require("../src/shared/Sim/Respawn")
local SimpleBots = require("../src/shared/Sim/SimpleBots")
local StatTiers = require("../src/shared/Config/StatTiers")
local TakeAndHold = require("../src/shared/Config/TakeAndHold")

local function copy(t: any): any
	local out = {}
	for k, v in t do
		out[k] = if type(v) == "table" then copy(v) else v
	end
	return out
end

local B = copy(Balance)
local rules = copy(TakeAndHold)
for path, value in string.gmatch(process.env.CAMP_TUNE or "", "([%w%.]+)=([^,]+)") do
	if path == "tick" then
		rules.tickSeconds = tonumber(value)
	else
		local keys = string.split(path, ".")
		local t = B
		for i = 1, #keys - 1 do
			t = t[tonumber(keys[i]) or keys[i]]
		end
		t[tonumber(keys[#keys]) or keys[#keys]] = if value == "true"
			then true
			elseif value == "false" then false
			else tonumber(value)
	end
end

local Map = Maps[process.env.CAMP_MAP or "Millfield"]
local HOLD = (process.args[1] or "hold") ~= "standard"
local SEEDS = tonumber(process.args[2]) or 3
local FIRST = tonumber(process.args[3]) or 1
local HORSE = process.env.CAMP_HORSE == "1"
local GUNS = process.env.CAMP_GUNS
local BACK = tonumber(process.env.CAMP_BACK)
local ONE = process.env.CAMP_ONE
local YOYO = process.env.CAMP_YOYO == "1"
local SIT = process.env.CAMP_SIT
local ROLES = { "Line", "Light", "Cavalry", "Artillery" }

local function nobody(_: number): boolean
	return false
end

local sum: { [string]: number } = {}
local function add(k: string, v: number)
	sum[k] = (sum[k] or 0) + v
end

for seed = FIRST, FIRST + SEEDS - 1 do
	local clock = os.clock()
	local bots: any = SimpleBots
	local roles = if bots.campRoles then bots.campRoles(nil, Lobby.regimentsPerSide) else nil
	if HORSE then -- a horse regiment a side, as a player's that a bot has taken over
		roles = roles or {}
		roles[1], roles[2] = "Cavalry", "Cavalry"
	end
	if ONE then
		roles = bots.campRoles({ [1] = ONE }, Lobby.regimentsPerSide)
	end
	local specs = LobbyRules.roster(Map.STARTS, 40, { 1, 1 }, Lobby :: any, roles, 20)
	for _, spec in specs :: { any } do -- (HoldMode.roster)
		spec.arms = SimpleBots.arms(spec.id, spec.role)
		if GUNS and spec.role == "Artillery" then
			spec.arms = { gun = "gun_" .. GUNS }
		end
	end
	for _, spec in specs do
		spec.strength = Catalog.UNITS[spec.role].men
	end
	local match: any = MatchRules
	local config: any = {
		seed = seed * 7919,
		balance = B,
		regiments = specs,
		ai = SimpleBots.hook(SimpleBots.new(nobody)),
		isHuman = nobody,
		obstacles = Map.obstacles(),
		statTiers = StatTiers,
		tickets = if match.campLosses then match.campLosses(Lobby.regimentsPerSide, Catalog.UNITS.Line.men) else 1000,
		camps = Map.CAMPS,
		respawnAs = if bots.respawnRole
			then function(state: any, r: any): any
				if ONE and r.id == 1 or HORSE and r.role == "Cavalry" or GUNS and r.role == "Artillery" then
					return nil
				end
				local as = bots.respawnRole(state, r, nobody)
				return if as then { role = as, strength = Catalog.UNITS[as].men, arms = bots.arms(r.id, as) } else nil
			end
			else nil,
	}
	BattleMode.apply(config, Map, rules, HOLD)
	local refill = process.env.CAMP_REFILL
	if refill == "off" then
		config.refill = nil
	elseif refill then
		(Respawn :: any).REFILL = table.clone(Respawn.REFILL)
		for k, v in string.gmatch(refill, "(%w+)=([%d%.]+)") do
			(Respawn :: any).REFILL[k] = tonumber(v)
		end
	end
	if process.env.CAMP_ZONE == "off" then
		config.spawnZone = nil
	elseif process.env.CAMP_ZONE then
		config.spawnZone = tonumber(process.env.CAMP_ZONE)
	end
	-- Where regiment `id` stands all battle long (CAMP_SIT), or nil.
	local function post(id: number): any
		local k = if id % 2 == 1 then (id + 1) // 2 else 0
		if SIT == "siege" and (k == 1 or k == 2) then
			local c = Map.CAMPS[2][1]
			return { x = c.x + (k * 2 - 3) * 45, z = c.z - 130 * math.sign(c.z), facing = c.facing + math.pi }
		elseif SIT == "home" and k >= 1 and k <= 3 then
			return Map.CAMPS[1][k]
		end
		return nil
	end
	if BACK or ONE or SIT then -- groups of bots on their own: some fall back to be filled up, some don't
		local groups: { { bots: any, own: number, away: number } } = {}
		local function group(has: (number) -> boolean, own: number, away: number)
			table.insert(groups, {
				bots = SimpleBots.new(function(id: number): boolean
					return not has(id)
				end),
				own = own,
				away = away,
			})
		end
		local usual = B.bots.refill
		for side = 1, 2 do
			group(function(id: number): boolean
				return (id - 1) % 2 + 1 == side and not (ONE and id == 1) and post(id) == nil
			end, if BACK and side ~= BACK then 0 else usual.own, usual.away)
		end
		if ONE then
			group(function(id: number): boolean
				return id == 1
			end, if YOYO then 0.5 else 0, 60)
		end
		config.ai = function(state: any)
			for _, g in groups do
				B.bots.refill = { own = g.own, away = g.away, till = usual.till }
				SimpleBots.step(g.bots, state)
			end
			B.bots.refill = usual
			for _, r in state.regiments do
				local at = post(r.id)
				r.cautiousFire = if at then nil else true
				if at and state.tick % 10 == 0 and r.strength > 0 and r.charge == nil and r.brawl == nil then
					local home = RegimentSim.distance(r.x, r.z, at.x, at.z) <= 15
					if not home and r.move == nil then
						Battle.order(state, r.id, { kind = "Move", x = at.x, z = at.z, facing = at.facing })
					end
				end
			end
		end
	end
	local s = Battle.new(config)
	local watch = MatchRules.newWatch()
	watch.battleSeconds = BattleMode.seconds(if HOLD then "TakeAndHold" else "Standard", TakeAndHold.battleSeconds)
	local firstShot: number? = nil
	local foot, horse, volleyDead, dead, clashes = 0, 0, 0, 0, 0
	local touching: { [number]: number } = {}
	local frozen, longest = 0, 0
	local ran, marched = 0, 0
	local places: { [string]: number } = {} -- regiment-seconds by role
	local kills: { [string]: number }, lost: { [string]: number } = {}, {}
	local role: { [number]: string } = {}
	local ownKills, ownLost = 0, 0
	local filled, fresh, away = 0, 0, 0 -- regiments filled up, the men that joined them, seconds waited at camp
	local o: any = nil
	while o == nil do
		for _, r in s.regiments do
			role[r.id] = r.role
			places[r.role] = (places[r.role] or 0) + B.tickSeconds
		end
		local before: { [number]: number } = {}
		for _, r in s.regiments do
			before[r.id] = r.strength
			away += if r.refillAt then B.tickSeconds else 0
		end
		for _, e in Battle.step(s) :: { any } do
			if e.kind == "Volley" then
				firstShot = firstShot or s.time
			elseif e.kind == "Death" then
				dead += 1
				if e.cause == "volley" then
					volleyDead += 1
				end
				ownLost += if e.regiment == 1 then 1 else 0
				if e.by then
					ownKills += if e.by == 1 then 1 else 0
					kills[role[e.by]] = (kills[role[e.by]] or 0) + 1
				end
				lost[role[e.regiment]] = (lost[role[e.regiment]] or 0) + 1
			elseif e.kind == "FreshMen" then
				local r = Battle.regiment(s, e.regiment) :: any
				filled += if r.strength == r.startingStrength then 1 else 0
				fresh += r.strength - before[e.regiment]
			elseif e.kind == "Charge" then
				if e.what == "start" then
					if role[e.regiment] == "Cavalry" then
						horse += 1
					else
						foot += 1
					end
				elseif e.what == "clash" then
					clashes += 1
				end
			end
		end
		if s.tick % 10 == 0 then
			for i, a in s.regiments do
				if a.marching then
					marched += 1
					ran += if a.running then 1 else 0
				end
				for j = i + 1, #s.regiments do
					local b = s.regiments[j]
					if a.side ~= b.side then
						local key = i * 100 + j
						if
							a.brawl == nil
							and b.brawl == nil
							and RegimentSim.distance(a.x, a.z, b.x, b.z) < 250
							and Melee.inContact(a, b, s.balance)
						then
							touching[key] = (touching[key] or 0) + 1
							longest = math.max(longest, touching[key])
							if touching[key] == 11 then
								frozen += 1
								if process.env.CAMP_FROZEN then
									for _, r in { a, b } :: { any } do
										local c = r.charge
										print(
											string.format(
												"  %d s: %d %s %s %d men at %.0f, %.0f, move %s, charge %s, withdrawing %s, forming %s",
												s.time,
												r.id,
												r.role,
												r.formation,
												r.strength,
												r.x,
												r.z,
												tostring(r.move ~= nil),
												if c then `{c.phase} at {c.targetId}` else "none",
												tostring(r.withdrawing),
												tostring(r.formingTo)
											)
										)
									end
								end
							end
						else
							touching[key] = nil
						end
					end
				end
			end
		end
		o = MatchRules.outcome(s, watch)
	end
	local by = {}
	for _, name in ROLES do
		if kills[name] or lost[name] then
			table.insert(by, `{name} {kills[name] or 0}/{lost[name] or 0}`)
			add("k" .. name, kills[name] or 0)
			add("l" .. name, lost[name] or 0)
			add("p" .. name, (places[name] or 0) / s.time)
		end
	end
	print(
		string.format(
			"seed %d: side %d by %s at %d:%02d, %s; lost %d-%d; first shot %d s; charges foot %d horse %d, clashes %d; volleys %d%%; frozen %d, longest %d s; ran %d%%; filled up %d (%d men, waited %d s); kills/lost %s; regiment 1 %d/%d (%d s)",
			seed,
			o.winner,
			o.reason,
			s.time // 60,
			s.time % 60,
			if s.hold then `{s.hold.points[1]}-{s.hold.points[2]}` else "no points",
			s.lost[1],
			s.lost[2],
			firstShot or -1,
			foot,
			horse,
			clashes,
			100 * volleyDead / math.max(dead, 1),
			frozen,
			longest,
			100 * ran / math.max(marched, 1),
			filled,
			fresh,
			away,
			table.concat(by, ", "),
			ownKills,
			ownLost,
			os.clock() - clock
		)
	)
	add("minutes", s.time / 60)
	add("won" .. o.winner, 1)
	add(o.reason, 1)
	add("first", firstShot or 0)
	add("foot", foot)
	add("horse", horse)
	add("clashes", clashes)
	add("frozen", frozen)
	add("filled", filled)
	add("fresh", fresh)
	add("lost", (s.lost[1] + s.lost[2]) / 2)
	add("volley", 100 * volleyDead / math.max(dead, 1))
	sum.longest = math.max(sum.longest or 0, longest)
end
local function avg(k: string): number
	return (sum[k] or 0) / SEEDS
end
print(
	string.format(
		"AVERAGE of %d: %.1f min, wins %d-%d, %d to the clock, lost %.0f a side, first shot %.0f s, charges foot %.1f horse %.1f, clashes %.1f, volleys %.0f%%, frozen %.1f (longest %d s), filled up %.1f (%.0f men)",
		SEEDS,
		avg("minutes"),
		sum.won1 or 0,
		sum.won2 or 0,
		sum.time or 0,
		avg("lost"),
		avg("first"),
		avg("foot"),
		avg("horse"),
		avg("clashes"),
		avg("volley"),
		avg("frozen"),
		sum.longest or 0,
		avg("filled"),
		avg("fresh")
	)
)
for _, name in ROLES do
	if (sum["p" .. name] or 0) > 0 then
		print(string.format("  a place of %s kills %.0f a battle", name, sum["k" .. name] / sum["p" .. name]))
	end
end
