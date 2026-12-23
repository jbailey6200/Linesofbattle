--!strict
--[[
	LookRules (bible 9B.5, docs/lobby-panels.md "Unit designer"): what a regiment's look is, the default
	look per unit type, ownership, and the check the server runs on every save. Pure (Lune and Roblox):
	the designer uses the same code to show what is locked, so the panel and the server agree.

	A look (saved per unit type in the profile, sent in the battle roster):
	{
		hat = "hat_shako",                                   -- Catalog hat for that unit type
		dyes = { coat = 1, facings = 9, trousers = 20, hat = 23, plume = 9 }, -- palette indices; only
		                                                     -- the slots that hat's uniform really has
		flag = { pattern = "pat_hoist", colours = { 1, 9, 19 }, emblem = "emb_muskets", emblemColour = 7 },
	}
	The server never trusts the client's table: `clean` builds a fresh look from known fields only.
]]

local Catalog = require("../Config/Catalog")
local FlagRules = require("./FlagRules")
local Lobby = require("../Config/Economy")
local Palette = require("../Config/Palette")

export type Flag = { pattern: string, colours: { number }, emblem: string, emblemColour: number }
export type Look = { hat: string, dyes: { [string]: number }, flag: Flag }

local LookRules = {}

-- Defaults: the colours each unit wears today (SoldierFactory FLAT_LOOKS[1], FLAT_LIGHT_LOOKS[1]).
local DEFAULTS: { [string]: Look } = {
	Line = {
		hat = "hat_shako",
		dyes = { coat = 1, facings = 9, trousers = 20, hat = 23, plume = 9 },
		flag = { pattern = "pat_hoist", colours = { 1, 9, 19 }, emblem = "emb_muskets", emblemColour = 7 },
	},
	Light = {
		hat = "hat_shako",
		dyes = { coat = 10, facings = 1, trousers = 21, hat = 23, plume = 10 },
		flag = { pattern = "pat_hoist", colours = { 10, 1, 19 }, emblem = "emb_muskets", emblemColour = 7 },
	},
	Cavalry = {
		hat = "hat_cav_shako",
		dyes = {},
		flag = { pattern = "pat_hoist", colours = { 1, 15, 19 }, emblem = "emb_muskets", emblemColour = 7 },
	},
}

local function copyLook(l: Look): Look
	return {
		hat = l.hat,
		dyes = table.clone(l.dyes),
		flag = {
			pattern = l.flag.pattern,
			colours = table.clone(l.flag.colours),
			emblem = l.flag.emblem,
			emblemColour = l.flag.emblemColour,
		},
	}
end

function LookRules.default(unit: string): Look
	return copyLook(DEFAULTS[unit] or DEFAULTS.Line)
end

-- The dye slots this look's hat really has (empty for cavalry's pack uniforms).
function LookRules.slots(hatId: string): { string }
	local hat = Catalog.get(hatId)
	return if hat and hat.slots then hat.slots else {}
end

-- Owned: free, in the profile's owned set, or (units) open while ALL_UNITS_OPEN.
function LookRules.owns(owned: { [string]: any }?, id: string, allOpen: boolean?): boolean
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
	return owned ~= nil and owned[id] == true
end

function LookRules.unitOpen(owned: { [string]: any }?, unit: string, allOpen: boolean?): boolean
	local def = Catalog.UNITS[unit]
	if def == nil then
		return false
	end
	return def.item == nil or LookRules.owns(owned, def.item, allOpen)
end

-- Every catalog id a look uses (hat, dyes, pattern, emblem, flag colours).
function LookRules.itemsOf(look: Look): { string }
	local ids: { string } = { look.hat, look.flag.pattern, look.flag.emblem }
	local seen: { [string]: boolean } = {}
	local function dye(n: number)
		local id = Palette.itemId(n)
		if not seen[id] then
			seen[id] = true
			table.insert(ids, id)
		end
	end
	for _, slot in LookRules.slots(look.hat) do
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
	return ids
end

-- The items of a look the player doesn't own (what "Try on" shows with a price).
function LookRules.missing(look: Look, owned: { [string]: any }?): { string }
	local out = {}
	for _, id in LookRules.itemsOf(look) do
		if not LookRules.owns(owned, id) then
			table.insert(out, id)
		end
	end
	return out
end

--[[
	A clean copy of a look read from the client or from old saves: only the known fields, the hat's
	own slots, and everything else from the unit's default. Returns nil and a reason if a field is
	there but wrong (an unknown id, a colour out of range, a hat for another unit): the server refuses
	rather than saving something different from what the player sees.
]]
function LookRules.clean(raw: any, unit: string): (Look?, string?)
	if not Catalog.isUnit(unit) then
		return nil, "unit"
	end
	if type(raw) ~= "table" then
		return nil, "shape"
	end
	local base = LookRules.default(unit)
	local hat = raw.hat
	if type(hat) ~= "string" or not Catalog.hatFits(hat, unit) then
		return nil, "hat"
	end
	local look: Look = { hat = hat, dyes = {}, flag = base.flag }
	local dyes = raw.dyes
	if type(dyes) ~= "table" then
		return nil, "shape"
	end
	for _, slot in LookRules.slots(hat) do
		local v = dyes[slot]
		if v == nil then
			look.dyes[slot] = base.dyes[slot] or 1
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
	return look, nil
end

--[[
	The server's check on a save (bible 9B.5): clean, then every piece owned or free, the unit open,
	and the flag not blocked. Returns the look to store, or nil and the reason.
]]
function LookRules.validate(raw: any, unit: string, owned: { [string]: any }?, allOpen: boolean?): (Look?, string?)
	local look, reason = LookRules.clean(raw, unit)
	if look == nil then
		return nil, reason
	end
	if not LookRules.unitOpen(owned, unit, allOpen) then
		return nil, "unitLocked"
	end
	for _, id in LookRules.itemsOf(look) do
		if not LookRules.owns(owned, id, allOpen) then
			return nil, "notOwned"
		end
	end
	local blocked = FlagRules.blocked(look.flag)
	if blocked then
		return nil, "flagBlocked"
	end
	return look, nil
end

-- A stored look, repaired against today's catalog (a load never fails on an old or bad look).
function LookRules.repair(raw: any, unit: string): Look
	local look = LookRules.clean(raw, unit)
	return look or LookRules.default(unit)
end

-- Randomise (owned only): pick(n) returns 1..n (the caller's random source).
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
	local dyes = {}
	for n = 1, Palette.COUNT do
		if LookRules.owns(owned, Palette.itemId(n)) then
			table.insert(dyes, n)
		end
	end
	look.dyes = {}
	for _, slot in LookRules.slots(look.hat) do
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
