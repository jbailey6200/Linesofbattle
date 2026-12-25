--!strict
--[[
	camptest (Dec 24): whole battles exactly as the field camp runs them with nobody but bots, 5 v 5
	SimpleBots on Millfield or another map (BattleService, HoldMode, MatchService), without a server.
	  lune run tools/camptest [hold | standard] [seeds = 3] [first seed = 1]
	  CAMP_MAP=Ridge (or another) for another map than Millfield.
	  CAMP_HORSE=1 for a horse regiment a side (bots ride it as they do one its player left).
	  CAMP_GUNS=british (or another of Config/GunNames) for a battery a side.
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
local GunNames = require("../src/shared/Config/GunNames")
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
	if GUNS then -- a battery a side, the same way
		roles = roles or {}
		roles[3], roles[4] = "Artillery", "Artillery"
	end
	local specs = LobbyRules.roster(Map.STARTS, 40, { 1, 1 }, Lobby :: any, roles, 20)
	for _, spec in specs :: { any } do -- (HoldMode.roster)
		spec.arms = SimpleBots.arms(spec.id, spec.role)
		if spec.role == "Artillery" then
			spec.arms = { gun = GUNS }
			spec.gunType = if GunNames.isMortar(GUNS) then "mortar" else nil
		end
	end
	for _, spec in specs do
		spec.strength = if spec.role == "Artillery" then 20 else Catalog.UNITS[spec.role].men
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
				if r.role == "Cavalry" or r.role == "Artillery" then
					return nil
				end
				local as = bots.respawnRole(state, r, nobody)
				return if as then { role = as, strength = Catalog.UNITS[as].men, arms = bots.arms(r.id, as) } else nil
			end
			else nil,
	}
	BattleMode.apply(config, Map, rules, HOLD)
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
	local o: any = nil
	while o == nil do
		for _, r in s.regiments do
			role[r.id] = r.role
			places[r.role] = (places[r.role] or 0) + B.tickSeconds
		end
		for _, e in Battle.step(s) :: { any } do
			if e.kind == "Volley" then
				firstShot = firstShot or s.time
			elseif e.kind == "Death" then
				dead += 1
				if e.cause == "volley" then
					volleyDead += 1
				end
				if e.by then
					kills[role[e.by]] = (kills[role[e.by]] or 0) + 1
				end
				lost[role[e.regiment]] = (lost[role[e.regiment]] or 0) + 1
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
			"seed %d: side %d by %s at %d:%02d, %s; lost %d-%d; first shot %d s; charges foot %d horse %d, clashes %d; volleys %d%%; frozen %d, longest %d s; ran %d%%; kills/lost %s (%d s)",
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
			table.concat(by, ", "),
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
	add("lost", (s.lost[1] + s.lost[2]) / 2)
	add("volley", 100 * volleyDead / math.max(dead, 1))
	sum.longest = math.max(sum.longest or 0, longest)
end
local function avg(k: string): number
	return (sum[k] or 0) / SEEDS
end
print(
	string.format(
		"AVERAGE of %d: %.1f min, wins %d-%d, %d to the clock, lost %.0f a side, first shot %.0f s, charges foot %.1f horse %.1f, clashes %.1f, volleys %.0f%%, frozen %.1f (longest %d s)",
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
		sum.longest or 0
	)
)
for _, name in ROLES do
	if (sum["p" .. name] or 0) > 0 then
		print(string.format("  a place of %s kills %.0f a battle", name, sum["k" .. name] / sum["p" .. name]))
	end
end
