--!strict
--[[
	LookRules (bible 9B.5, docs/lobby-panels.md "Unit designer"): what a regiment's look is, the default
	look per unit type, ownership, and the check the server runs on every save. Pure (Lune and Roblox):
	the designer uses the same code to show what is locked, so the panel and the server agree.

	A look (saved per unit type in the profile, sent in the battle roster):
	{
		coat = "coat_lapelled",                              -- Catalog coat cut
		hat = "hat_shako",                                   -- Catalog hat for that unit type
		extras = { "kit_belts", "kit_knapsack" },            -- Catalog worn kit, in Catalog.UNITS order
		dyes = { coat = 1, facings = 9, trousers = 20, hat = 23, plume = 9, cord = 19, belts = 19, ... },
		                                                     -- palette indices; only the slots the
		                                                     -- worn pieces really have (LookRules.slots)
		flag = { pattern = "pat_hoist", colours = { 1, 9, 19 }, emblem = "emb_muskets", emblemColour = 7 },
		arms = { musket = "wpn_musket_line", blade = "side_bayonet", finish = "fin_plain" }, -- Config/Arms,
		                                                     -- one a slot (cavalry: blade, pistol, carbine, finish)
		tiers = { musket = 3 },                              -- each weapon's tier (Config/WeaponStats)
	}
	The server never trusts the client's table: `clean` builds a fresh look from known fields only.
]]

local Armoury = require("../Lobby/Armoury")
local Arms = require("../Config/Arms")
local Catalog = require("../Config/Catalog")
local FlagRules = require("./FlagRules")
local Lobby = require("../Config/Economy")
local Palette = require("../Config/Palette")
local WeaponStats = require("../Config/WeaponStats")

export type Flag = { pattern: string, colours: { number }, emblem: string, emblemColour: number }
export type Look = {
	coat: string?,
	hat: string,
	extras: { string },
	dyes: { [string]: number },
	flag: Flag,
	arms: { [string]: string },
	tiers: { [string]: number },
}

local LookRules = {}

-- Defaults: the colours each unit wears today (SoldierFactory FLAT_LOOKS[1], FLAT_LIGHT_LOOKS[1]).
-- New foot slots (cords, belts...) take these when a look has no colour for them yet.
local SLOT_DEFAULTS: { [string]: number } = {
	coat = 1,
	facings = 9,
	trousers = 20,
	hat = 23,
	plume = 9,
	cord = 19, -- white
	belts = 19, -- pipeclay white
	blanket = 21, -- grey
	sash = 1,
	sash_under = 6, -- buff
	tartan = 9,
	tartan_2 = 15,
}
LookRules.SLOT_DEFAULTS = table.freeze(SLOT_DEFAULTS)
LookRules.FOOT_EXTRAS = table.freeze({ "kit_belts", "kit_knapsack" }) -- what every foot look starts with

local DEFAULTS: { [string]: any } = {
	Line = {
		coat = "coat_lapelled",
		hat = "hat_shako",
		extras = { "kit_belts", "kit_knapsack" },
		dyes = { coat = 1, facings = 9, trousers = 20, hat = 23, plume = 9, cord = 19, belts = 19, blanket = 21 },
		flag = { pattern = "pat_hoist", colours = { 1, 9, 19 }, emblem = "emb_muskets", emblemColour = 7 },
	},
	Light = {
		coat = "coat_lapelled",
		hat = "hat_shako",
		extras = { "kit_belts", "kit_knapsack" },
		dyes = { coat = 10, facings = 1, trousers = 21, hat = 23, plume = 10, cord = 23, belts = 23, blanket = 21 },
		flag = { pattern = "pat_hoist", colours = { 10, 1, 19 }, emblem = "emb_muskets", emblemColour = 7 },
	},
	Artillery = { -- blue with red, as gunners wore in most armies
		coat = "coat_lapelled",
		hat = "hat_shako",
		extras = { "kit_belts", "kit_knapsack" },
		dyes = { coat = 15, facings = 1, trousers = 21, hat = 23, plume = 1, cord = 19, belts = 19, blanket = 21 },
		flag = { pattern = "pat_hoist", colours = { 15, 1, 19 }, emblem = "emb_muskets", emblemColour = 7 },
	},
	Cavalry = {
		coat = "coat_lapelled",
		hat = "hat_shako",
		extras = { "kit_belts" }, -- (a rider's pack is on his saddle)
		dyes = { coat = 1, facings = 9, trousers = 20, hat = 23, plume = 9, cord = 19, belts = 19 },
		flag = { pattern = "pat_hoist", colours = { 1, 15, 19 }, emblem = "emb_muskets", emblemColour = 7 },
	},
}

--[[
	The bots' dress (UIConfig.NEW_UNIFORMS): every regiment no player commands wears the new set
	in its side's colours (SoldierFactory.FLAT_LOOKS, FLAT_LIGHT_LOOKS in palette dyes): side 1 red
	coats, green facings and a flared shako; side 2 blue coats, red facings and a straight shako;
	cavalry the same as the line; light infantry rifle green with the side's colour on the facings. Not bought: never saved.
]]
local SIDE_DYES: { [string]: { { [string]: number } } } = {
	Line = {
		{ coat = 1, facings = 9, trousers = 20, hat = 23, plume = 9, cord = 19, belts = 19, blanket = 21 },
		{ coat = 15, facings = 1, trousers = 19, hat = 23, plume = 1, cord = 1, belts = 19, blanket = 21 },
	},
	Cavalry = {
		{ coat = 1, facings = 9, trousers = 20, hat = 23, plume = 9, cord = 19, belts = 19 },
		{ coat = 15, facings = 1, trousers = 19, hat = 23, plume = 1, cord = 1, belts = 19 },
	},
	Light = {
		{ coat = 10, facings = 1, trousers = 21, hat = 23, plume = 9, cord = 1, belts = 23, blanket = 21 },
		{ coat = 10, facings = 15, trousers = 21, hat = 23, plume = 9, cord = 15, belts = 23, blanket = 21 },
	},
}
local SIDE_HATS = { "hat_shako", "hat_shako_straight" }

local function copyLook(l: any, unit: string): Look
	return {
		coat = l.coat,
		hat = l.hat,
		extras = table.clone(l.extras),
		dyes = table.clone(l.dyes),
		flag = {
			pattern = l.flag.pattern,
			colours = table.clone(l.flag.colours),
			emblem = l.flag.emblem,
			emblemColour = l.flag.emblemColour,
		},
		arms = Arms.default(unit),
		tiers = {},
	}
end

function LookRules.default(unit: string): Look
	local known = if DEFAULTS[unit] then unit else "Line"
	return copyLook(DEFAULTS[known], known)
end

-- A regiment's dress when no player commands it (side 1 or 2; nil for an unknown unit type).
function LookRules.sideLook(side: number, unit: string): Look?
	local dyes = SIDE_DYES[unit]
	if dyes == nil then
		return nil
	end
	local i = if side == 2 then 2 else 1
	local look = LookRules.default(unit)
	look.hat = SIDE_HATS[i]
	look.dyes = table.clone(dyes[i])
	return look
end

-- The worn items of a look, as Catalog items: its coat, hat and extras (unknown ids left out).
function LookRules.worn(look: any): { Catalog.Item }
	local out = {}
	if type(look) ~= "table" then
		return out
	end
	for _, id in { look.coat, look.hat } do
		local item = Catalog.get(id)
		if item then
			table.insert(out, item)
		end
	end
	if type(look.extras) == "table" then
		for _, id in look.extras do
			local item = Catalog.get(id)
			if item and item.kind == "extra" then
				table.insert(out, item)
			end
		end
	end
	return out
end

--[[
	The dye slots this look really has, in Catalog.SLOTS order: the body's three and one per dyed piece of the coat cut, hat and extras (Catalog.PIECE_SLOT).
	Takes a look, or a hat id alone (that hat with the lapelled coat and no extras).
]]
function LookRules.slots(look: any): { string }
	if type(look) == "string" then
		look = { hat = look, coat = nil, extras = {} }
	end
	local hat = if type(look) == "table" then Catalog.get(look.hat) else nil
	if hat == nil or hat.kind ~= "hat" then
		return {}
	end
	local has: { [string]: boolean } = {}
	for _, s in Catalog.BODY_SLOTS do
		has[s] = true
	end
	for _, item in LookRules.worn(look) do
		for _, piece in item.pieces or {} do
			local s = Catalog.PIECE_SLOT[piece]
			if s then
				has[s] = true
			end
		end
	end
	local out = {}
	for _, s in Catalog.SLOTS do
		if has[s] then
			table.insert(out, s)
		end
	end
	return out
end

-- Owned: free, in the profile's owned set, (units) open while ALL_UNITS_OPEN, or (arms) earned: stars is
-- how many this unit type has earned (Lobby/Experience.earned).
function LookRules.owns(owned: { [string]: any }?, id: string, allOpen: boolean?, stars: number?): boolean
	local item = Catalog.get(id)
	if item == nil then
		return false
	end
	if item.free then
		return true
	end
	if item.kind == "unit" and (if allOpen == nil then Lobby.ALL_UNITS_OPEN else allOpen) then
		return true
	end
	if item.stars and stars and stars >= item.stars then
		return true
	end
	return owned ~= nil and owned[id] == true
end

function LookRules.unitOpen(owned: { [string]: any }?, unit: string, allOpen: boolean?): boolean
	local def = Catalog.UNITS[unit]
	if def == nil then
		return false
	end
	return def.item == nil or LookRules.owns(owned, def.item, allOpen)
end

-- Every catalog id a look uses (coat, hat, extras, dyes, pattern, emblem, flag colours, finish). Its weapons are
-- asked of the armoury instead (missingArms).
function LookRules.itemsOf(look: Look): { string }
	local ids: { string } = { look.hat, look.flag.pattern, look.flag.emblem }
	if look.coat then
		table.insert(ids, look.coat)
	end
	for _, id in look.extras or {} do
		table.insert(ids, id)
	end
	local seen: { [string]: boolean } = {}
	local function dye(n: number)
		local id = Palette.itemId(n)
		if not seen[id] then
			seen[id] = true
			table.insert(ids, id)
		end
	end
	for _, slot in LookRules.slots(look) do
		if look.dyes[slot] then
			dye(look.dyes[slot])
		end
	end
	local pattern = Catalog.get(look.flag.pattern)
	for i = 1, if pattern and pattern.colours then pattern.colours else 1 do
		if look.flag.colours[i] then
			dye(look.flag.colours[i])
		end
	end
	if look.flag.emblem ~= "emb_none" then
		dye(look.flag.emblemColour)
	end
	if look.arms.finish then
		table.insert(ids, look.arms.finish)
	end
	return ids
end

-- The slots of a look whose weapon this unit type can't be given (Lobby/Armoury). stock nil: only what is issued.
function LookRules.missingArms(look: Look, unit: string, stock: Armoury.Stock?): { string }
	local out = {}
	local s: Armoury.Stock = stock or { armoury = {}, looks = {} }
	for _, slot in Arms.slots(unit) do
		local id = look.arms[slot]
		if id and slot ~= "finish" and not Armoury.mayCarry(s, unit, id, Armoury.tierOf(look, slot)) then
			table.insert(out, slot)
		end
	end
	return out
end

-- The items of a look the player doesn't own (what "Try on" shows with a price).
function LookRules.missing(look: Look, owned: { [string]: any }?, stars: number?): { string }
	local out = {}
	for _, id in LookRules.itemsOf(look) do
		if not LookRules.owns(owned, id, nil, stars) then
			table.insert(out, id)
		end
	end
	return out
end

--[[
	A clean copy of a look read from the client or from old saves: only the known fields, the worn
	pieces' own slots, and everything else from the unit's default (a missing coat or extras list, as
	in a version 2 save, is the default's). Returns nil and a reason if a field is there but wrong:
	"hat", "coat", "extra" (unknown, for another unit, or a repeat), "combo" (sash with double sash),
	"colour", "arms" (unknown, or for another slot or unit), "shape". The server refuses rather than saving something different from what the player
	sees. Extras come back in Catalog.UNITS order.
]]
function LookRules.clean(raw: any, unit: string): (Look?, string?)
	if not Catalog.isUnit(unit) then
		return nil, "unit"
	end
	if type(raw) ~= "table" then
		return nil, "shape"
	end
	local base = LookRules.default(unit)
	local hat = Catalog.OLD_HATS[raw.hat] or raw.hat
	if type(hat) ~= "string" or not Catalog.hatFits(hat, unit) then
		return nil, "hat"
	end
	local def = Catalog.UNITS[unit]
	local coat = raw.coat
	if coat == nil then
		coat = base.coat
	elseif not Catalog.fits(coat, "coat", unit) then
		return nil, "coat"
	end
	local extras: { string } = {}
	local rawExtras = if Catalog.OLD_HATS[raw.hat] then nil else raw.extras -- (the old riders had none to pick)
	if rawExtras == nil then
		extras = table.clone(base.extras)
	elseif type(rawExtras) ~= "table" or #rawExtras > #def.extras then
		return nil, "extra"
	else
		local wanted: { [string]: boolean } = {}
		local n = 0
		for _, id in rawExtras do
			if not Catalog.fits(id, "extra", unit) or wanted[id] then
				return nil, "extra"
			end
			wanted[id] = true
			n += 1
		end
		if n ~= #rawExtras then
			return nil, "extra" -- holes or keys that aren't a list
		end
		for _, id in def.extras do
			if wanted[id] then
				for _, other in extras do
					if Catalog.clash(id, other) then
						return nil, "combo"
					end
				end
				table.insert(extras, id)
			end
		end
	end
	local look: Look =
		{ coat = coat, hat = hat, extras = extras, dyes = {}, flag = base.flag, arms = base.arms, tiers = {} }
	local dyes = raw.dyes
	if type(dyes) ~= "table" then
		return nil, "shape"
	end
	for _, slot in LookRules.slots(look) do
		local v = dyes[slot]
		if v == nil then
			look.dyes[slot] = base.dyes[slot] or SLOT_DEFAULTS[slot] or 1
		elseif Palette.valid(v) then
			look.dyes[slot] = v
		else
			return nil, "colour"
		end
	end
	local flag, reason = FlagRules.clean(raw.flag)
	if flag == nil then
		return nil, reason
	end
	look.flag = flag
	local arms = raw.arms
	if arms ~= nil then -- (nil: a look saved before there were any)
		if type(arms) ~= "table" then
			return nil, "arms"
		end
		for _, slot in Arms.slots(unit) do
			local id = arms[slot]
			if id ~= nil then
				if not Arms.fits(id, slot, unit) then
					return nil, "arms"
				end
				look.arms[slot] = id
				local tier = if type(raw.tiers) == "table" then raw.tiers[slot] else nil
				if slot ~= "finish" and tier ~= nil then
					if not WeaponStats.isTier(tier) then
						return nil, "arms"
					end
					look.tiers[slot] = tier
				end
			end
		end
	end
	return look, nil
end

--[[
	The server's check on a save (bible 9B.5): clean, then every piece owned or free, the unit open,
	and the flag not blocked. Returns the look to store, or nil and the reason. stars: how many the unit type
	has earned (finishes that are earned, not sold); left out, only the owned set opens them. stock: his weapons;
	left out, only the pieces the unit type is issued pass.
]]
function LookRules.validate(
	raw: any,
	unit: string,
	owned: { [string]: any }?,
	allOpen: boolean?,
	stars: number?,
	stock: Armoury.Stock?
): (Look?, string?)
	local look, reason = LookRules.clean(raw, unit)
	if look == nil then
		return nil, reason
	end
	if not LookRules.unitOpen(owned, unit, allOpen) then
		return nil, "unitLocked"
	end
	for _, id in LookRules.itemsOf(look) do
		if not LookRules.owns(owned, id, allOpen, stars) then
			return nil, "notOwned"
		end
	end
	if #LookRules.missingArms(look, unit, stock) > 0 then
		return nil, "noCopy"
	end
	local blocked = FlagRules.blocked(look.flag)
	if blocked then
		return nil, "flagBlocked"
	end
	return look, nil
end

-- A stored look, repaired against today's catalog (a load never fails on an old or bad look).
function LookRules.repair(raw: any, unit: string): Look
	local look, why = LookRules.clean(raw, unit)
	if look == nil and why == "arms" then -- a weapon that is gone costs him the weapon, not his uniform
		local rest, arms = table.clone(raw), {}
		for _, slot in Arms.slots(unit) do
			local id = if type(raw.arms) == "table" then raw.arms[slot] else nil
			arms[slot] = if Arms.fits(id, slot, unit) then id else nil
		end
		rest.arms = arms
		if type(raw.tiers) == "table" then
			rest.tiers = {}
			for slot in arms do
				rest.tiers[slot] = if WeaponStats.isTier(raw.tiers[slot]) then raw.tiers[slot] else nil
			end
		else
			rest.tiers = nil
		end
		look = LookRules.clean(rest, unit)
	end
	return look or LookRules.default(unit)
end

-- Randomise the dress and the flag (owned only; the arms are the unit's first): pick(n) returns 1..n (the caller's random source).
function LookRules.randomise(unit: string, owned: { [string]: any }?, pick: (n: number) -> number): Look
	local look = LookRules.default(unit)
	local def = Catalog.UNITS[unit] or Catalog.UNITS.Line
	local hats = {}
	for _, h in def.hats do
		if LookRules.owns(owned, h) then
			table.insert(hats, h)
		end
	end
	look.hat = hats[pick(#hats)]
	if #def.coats > 0 then
		local coats: { string } = {}
		for _, c in def.coats do
			if LookRules.owns(owned, c) then
				table.insert(coats, c)
			end
		end
		look.coat = coats[pick(#coats)]
		look.extras = {}
		for _, e in def.extras do
			local clashes = false
			for _, other in look.extras do
				clashes = clashes or Catalog.clash(e, other)
			end
			if LookRules.owns(owned, e) and not clashes and pick(2) == 1 then
				table.insert(look.extras, e)
			end
		end
	end
	local dyes = {}
	for n = 1, Palette.COUNT do
		if LookRules.owns(owned, Palette.itemId(n)) then
			table.insert(dyes, n)
		end
	end
	look.dyes = {}
	for _, slot in LookRules.slots(look) do
		look.dyes[slot] = dyes[pick(#dyes)]
	end
	local patterns, emblems = {}, {}
	for _, item in Catalog.ofKind("pattern") do
		if LookRules.owns(owned, item.id) then
			table.insert(patterns, item.id)
		end
	end
	for _, item in Catalog.ofKind("emblem") do
		if LookRules.owns(owned, item.id) then
			table.insert(emblems, item.id)
		end
	end
	for _ = 1, 20 do -- a few tries for a flag that isn't blocked and whose colours differ
		local flag: Flag = {
			pattern = patterns[pick(#patterns)],
			colours = { dyes[pick(#dyes)], dyes[pick(#dyes)], dyes[pick(#dyes)] },
			emblem = emblems[pick(#emblems)],
			emblemColour = dyes[pick(#dyes)],
		}
		local c = flag.colours
		if not FlagRules.blocked(flag) and c[1] ~= c[2] and c[2] ~= c[3] and flag.emblemColour ~= c[1] then
			look.flag = flag
			break
		end
	end
	return look
end

return LookRules
