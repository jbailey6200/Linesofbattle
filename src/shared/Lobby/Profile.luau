--!strict
--[[
	Profile (docs/schema.md): the saved data of one player, its version and its migrations. Pure
	(Lune and Roblox). DataService stores it; only the server's services change it.

	Version 7 (Dec 26): as version 6, with campaigns, fresh and seen:
	{
		dataVersion = 7,
		gold = 0,                               -- whole number, never negative (EconomyService)
		owned = { [itemId] = true },            -- bought or earned items (Config/Catalog ids)
		armoury = { [weaponId] = { n, n, n, n } }, -- copies by tier, Cracked to Masterwork (Lobby/Armoury)
		pity = { [packId] = 0 },                -- packs in a row with nothing Fine or better (Lobby/PackRules)
		unit = "Line",                          -- chosen unit type
		looks = { Line = Look, Light = Look, Cavalry = Look }, -- Looks/LookRules
		regiments = { Line = { xp = 0, stars = { Aim = 1, ... } }, ... }, -- Lobby/Experience
		calendar = { day = 0, lastClaim = -1 }, -- login reward: last day claimed (0..7), UTC day number
		kills = { total = 0, week = 0, weekId = 0 }, -- enemy soldiers killed by my regiment
		purchases = { recent = { [purchaseId] = unixTime }, count = 0 }, -- Robux receipts granted
		battles = { [battleKey] = unixTime },   -- battles already paid (idempotent pay)
		trials = { unit_light = 3, unit_cavalry = 3 }, -- free battles left with a locked unit type
		firstWin = -1,                          -- UTC day of the last first-win-of-the-day bonus
		settings = { [key] = value },           -- Config/Settings, only what he changed
		onboarding = 0,                         -- last step of the first-session funnel logged (Util/Funnel)
		campaigns = { [campaignId] = { [battleId] = { won = true, stars = 2 } } }, -- best result of each (Campaign/CampaignRules)
		fresh = { [weaponId] = true },          -- weapons out of a pack he hasn't looked at yet
		seen = { [id] = true },                 -- earned finishes looked at, and guides shown (Lobby/Seen)
		createdAt = 0, lastSeen = 0,
	}
	Version 6 (Dec 25, weapons from packs) gave armoury and pity, and looks with tiers. Version 5 (Dec 24) gave trials, firstWin, settings and onboarding; weapons were in `owned`, looks only. Version 4 (Dec 24) gave each unit type its experience and stars. Version 3 (Dec 24) gave foot looks a coat cut, worn kit and dyes for the new pieces. Version 2
	(Dec 23, the lobby) had foot looks of a hat and five dyes only. Version 1 was the plan's draft (bible 5.2): gold, owned, activeRole, calendar = { day, lastClaim
	= "YYYY-MM-DD" }, stats = { kills }, purchases.
]]

local Armoury = require("./Armoury")
local Arms = require("../Config/Arms")
local CampaignRules = require("../Campaign/CampaignRules")
local Campaigns = require("../Config/Campaigns")
local Catalog = require("../Config/Catalog")
local Experience = require("./Experience")
local Lobby = require("../Config/Economy")
local LookRules = require("../Looks/LookRules")
local Packs = require("../Config/Packs")
local Seen = require("./Seen")
local Settings = require("../Config/Settings")

export type Data = {
	dataVersion: number,
	gold: number,
	owned: { [string]: boolean },
	armoury: Armoury.Counts,
	pity: { [string]: number },
	unit: string,
	looks: { [string]: LookRules.Look },
	regiments: { [string]: Experience.Regiment },
	calendar: { day: number, lastClaim: number },
	kills: { total: number, week: number, weekId: number },
	purchases: { recent: { [string]: number }, count: number },
	battles: { [string]: number },
	trials: { [string]: number },
	firstWin: number,
	settings: { [string]: number | boolean },
	onboarding: number,
	campaigns: CampaignRules.Record,
	fresh: Seen.Set,
	seen: Seen.Set,
	createdAt: number,
	lastSeen: number,
}

local Profile = {}

Profile.VERSION = 7
Profile.ONBOARDING_DONE = 7 -- Util/Funnel's last step

-- The unit types that must be unlocked, by item id.
local function lockedUnits(): { string }
	local out = {}
	for _, unit in Catalog.UNIT_TYPES do
		local id = Catalog.UNITS[unit].item
		if id then
			table.insert(out, id)
		end
	end
	return out
end

-- A brand new player's profile: the defaults and the starter gold (once: only when nothing is stored).
function Profile.fresh(now: number?): Data
	local data = Profile.default(now)
	data.gold = Lobby.STARTER_GOLD
	return data
end

function Profile.default(now: number?): Data
	local looks, regiments = {}, {}
	for _, unit in Catalog.UNIT_TYPES do
		looks[unit] = LookRules.default(unit)
		regiments[unit] = Experience.new(unit)
	end
	local trials = {}
	for _, id in lockedUnits() do
		trials[id] = Lobby.TRIALS
	end
	return {
		dataVersion = Profile.VERSION,
		gold = 0,
		owned = {},
		armoury = {},
		pity = {},
		unit = "Line",
		looks = looks,
		regiments = regiments,
		calendar = { day = 0, lastClaim = -1 },
		kills = { total = 0, week = 0, weekId = 0 },
		purchases = { recent = {}, count = 0 },
		battles = {},
		trials = trials,
		firstWin = -1,
		settings = {},
		onboarding = 0,
		campaigns = {},
		fresh = {},
		seen = {},
		createdAt = now or 0,
		lastSeen = now or 0,
	}
end

-- "2026-12-21" -> days since 1970-01-01 (UTC), or -1.
local function dayOf(s: any): number
	if type(s) ~= "string" then
		return -1
	end
	local y, m, d = string.match(s, "^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
	if y == nil then
		return -1
	end
	-- Days from civil (Howard Hinnant's algorithm).
	local yy, mm, dd = tonumber(y) :: number, tonumber(m) :: number, tonumber(d) :: number
	if mm <= 2 then
		yy -= 1
	end
	local era = math.floor(yy / 400)
	local yoe = yy - era * 400
	local mp = (mm + 9) % 12
	local doy = math.floor((153 * mp + 2) / 5) + dd - 1
	local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
	return era * 146097 + doe - 719468
end
Profile.dayOf = dayOf

-- migrations[n] turns version n into n + 1 (datastore-persistence.md "Data Migration").
local migrations: { [number]: (any) -> any } = {
	[1] = function(old: any): any
		local new: any = Profile.default(if type(old.createdAt) == "number" then old.createdAt else 0)
		new.gold = old.gold
		new.owned = old.owned
		if type(old.activeRole) == "string" then
			new.unit = old.activeRole
		end
		if type(old.calendar) == "table" then
			new.calendar = { day = old.calendar.day, lastClaim = dayOf(old.calendar.lastClaim) }
		end
		if type(old.stats) == "table" and type(old.stats.kills) == "number" then
			new.kills.total = old.stats.kills
		end
		if type(old.purchases) == "table" then
			new.purchases = old.purchases
		end
		new.dataVersion = 2
		return new
	end,
	-- 2 -> 3: the new uniform set. Every foot look keeps its hat (hat_shako is now the flared shako,
	-- hat_bicorne and hat_tricorne the new bicorne and tricorne, so bought hats stay bought) and its
	-- dyes, and puts on the lapelled coat with cross-belts and knapsack, as the old flat uniform had
	-- its belts painted on. New slots get LookRules.SLOT_DEFAULTS when the look is repaired.
	[2] = function(old: any): any
		if type(old.looks) == "table" then
			for unit, look in old.looks do
				local def = Catalog.UNITS[unit]
				if type(look) == "table" and def and unit ~= "Cavalry" then
					if look.coat == nil then
						look.coat = "coat_lapelled"
					end
					if look.extras == nil then
						look.extras = table.clone(LookRules.FOOT_EXTRAS)
					end
				end
			end
		end
		old.dataVersion = 3
		return old
	end,
	-- 3 -> 4: experience. Every regiment starts new (the repair below fills it in).
	[3] = function(old: any): any
		old.dataVersion = 4
		return old
	end,
	-- 4 -> 5: the new fields get their defaults in the repair below. Stars a player had put on
	-- cavalry's Aim or Reload come back to place again (nothing a rider does reads them). Someone who
	-- has already fought is past the first-session funnel.
	[4] = function(old: any): any
		local horse = if type(old.regiments) == "table" then old.regiments.Cavalry else nil
		if type(horse) == "table" and type(horse.stars) == "table" then
			horse.stars.Aim, horse.stars.Reload = 1, 1
		end
		if type(old.battles) == "table" and next(old.battles) ~= nil then
			old.onboarding = Profile.ONBOARDING_DONE
		end
		old.dataVersion = 5
		return old
	end,
	-- 5 -> 6: weapons are kept by the copy. One bought, or earned with stars, becomes Standard copies: as many as
	-- the unit types it could arm (the bayonets: line and light), so every regiment keeps what it carries.
	[5] = function(old: any): any
		local armoury: Armoury.Counts = {}
		local function give(id: string)
			Armoury.add(armoury, id, 2, if string.find(id, "bayonet") then 2 else 1)
		end
		if type(old.owned) == "table" then
			for id, v in old.owned do
				if v == true and Arms.isWeapon(id) then
					give(id)
				end
			end
		end
		-- (The experience these asked for then: 4, 9 and 14 stars at 100, 150, 200...)
		local EARNED = {
			{ "Line", 700, "wpn_musket_short" },
			{ "Light", 700, "wpn_musket_light" },
			{ "Cavalry", 700, "pist_french" },
			{ "Cavalry", 2700, "lance_french" },
			{ "Cavalry", 2700, "pist_sea" },
			{ "Cavalry", 5950, "lance_british" },
			{ "Cavalry", 5950, "pist_duelling" },
		}
		for _, e: any in EARNED do
			local reg = if type(old.regiments) == "table" then old.regiments[e[1]] else nil
			if type(reg) == "table" and type(reg.xp) == "number" and reg.xp >= e[2] and armoury[e[3]] == nil then
				give(e[3])
			end
		end
		old.armoury = armoury
		old.dataVersion = 6
		return old
	end,
	-- 6 -> 7: the campaign record and what he has looked at start empty (the repair below).
	[6] = function(old: any): any
		old.dataVersion = 7
		return old
	end,
}

local function whole(v: any, fallback: number): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return fallback
	end
	return math.max(0, math.floor(v))
end

--[[
	Brings any stored value to the current version and repairs it field by field (Reconcile): a field
	missing or of the wrong type gets its default; looks are re-checked against today's catalog.
	Returns (data, ok). ok is false if the data is from a newer version of the game: the caller keeps
	it untouched and must not save over it.
]]
function Profile.migrate(raw: any, now: number?): (Data, boolean)
	if type(raw) ~= "table" then
		return Profile.fresh(now), true
	end
	local version = if type(raw.dataVersion) == "number" then raw.dataVersion else 1
	if version > Profile.VERSION then
		return raw :: Data, false
	end
	local data: any = raw
	while version < Profile.VERSION do
		local step = migrations[version]
		if step == nil then
			break
		end
		data = step(data)
		version += 1
	end
	local out = Profile.default(now)
	out.gold = whole(data.gold, 0)
	if type(data.owned) == "table" then
		for id, v in data.owned do
			id = Catalog.OLD_HATS[id] or id
			if v == true and Catalog.get(id) and not Arms.isWeapon(id) then
				out.owned[id] = true
			end
		end
	end
	out.armoury = Armoury.repair(data.armoury)
	if type(data.pity) == "table" then
		for _, pack in Packs.LIST do
			local dry = whole(data.pity[pack.id], 0)
			out.pity[pack.id] = if dry > 0 then math.min(dry, Packs.GUARANTEE) else nil
		end
	end
	out.unit = if Catalog.isUnit(data.unit) then data.unit else "Line"
	for _, unit in Catalog.UNIT_TYPES do
		local looks = if type(data.looks) == "table" then data.looks else {}
		out.looks[unit] = LookRules.repair(looks[unit], unit)
		local regiments = if type(data.regiments) == "table" then data.regiments else {}
		out.regiments[unit] = Experience.repair(regiments[unit], unit)
	end
	if type(data.calendar) == "table" then
		out.calendar.day = math.clamp(whole(data.calendar.day, 0), 0, 7)
		local last = data.calendar.lastClaim
		out.calendar.lastClaim = if type(last) == "number" and last == last then math.floor(last) else -1
	end
	if type(data.kills) == "table" then
		out.kills.total = whole(data.kills.total, 0)
		out.kills.week = whole(data.kills.week, 0)
		out.kills.weekId = whole(data.kills.weekId, 0)
	end
	if type(data.purchases) == "table" then
		if type(data.purchases.recent) == "table" then
			for id, t in data.purchases.recent do
				if type(id) == "string" and type(t) == "number" then
					out.purchases.recent[id] = t
				end
			end
		end
		out.purchases.count = whole(data.purchases.count, 0)
	end
	if type(data.battles) == "table" then
		for id, t in data.battles do
			if type(id) == "string" and type(t) == "number" then
				out.battles[id] = t
			end
		end
	end
	if type(data.trials) == "table" then
		for id, max in out.trials do
			out.trials[id] = math.min(max, whole(data.trials[id], max))
		end
	end
	local win = data.firstWin
	out.firstWin = if type(win) == "number" and win == win and math.abs(win) < math.huge then math.floor(win) else -1
	if type(data.settings) == "table" then
		for _, def in Settings.LIST do
			out.settings[def.key] = Settings.clean(def.key, data.settings[def.key])
		end
	end
	out.onboarding = math.min(Profile.ONBOARDING_DONE, whole(data.onboarding, 0))
	out.campaigns = CampaignRules.repair(data.campaigns, Campaigns.LIST)
	out.fresh, out.seen = Seen.repair(data.fresh, data.seen)
	out.createdAt = whole(data.createdAt, now or 0)
	out.lastSeen = whole(data.lastSeen, now or 0)
	out.dataVersion = Profile.VERSION
	return out, true
end

-- Keeps the newest `keep` entries of an id -> time map (receipts, paid battles).
function Profile.trim(map: { [string]: number }, keep: number)
	local list: { { id: string, t: number } } = {}
	for id, t in map do
		table.insert(list, { id = id, t = t })
	end
	if #list <= keep then
		return
	end
	table.sort(list, function(a: { id: string, t: number }, b: { id: string, t: number }): boolean
		return a.t > b.t
	end)
	for i = keep + 1, #list do
		map[list[i].id] = nil
	end
end

-- Adds a battle's kills: all time, and this week (a new week id starts the week's count at 0).
function Profile.addKills(data: any, kills: number, weekId: number)
	if data.kills.weekId ~= weekId then
		data.kills.week, data.kills.weekId = 0, weekId
	end
	local k = math.max(0, math.floor(kills))
	data.kills.total += k
	data.kills.week += k
end

-- Is it safe to write? (bible 5.2: gold a whole number >= 0, no NaN.)
function Profile.valid(data: any): boolean
	return type(data) == "table"
		and type(data.gold) == "number"
		and data.gold == data.gold
		and data.gold >= 0
		and data.gold == math.floor(data.gold)
		and data.dataVersion == Profile.VERSION
end

return Profile
