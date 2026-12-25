--!strict
--[[
	Wardrobe: the look a player really wears, from the one he saved. A look is only saved when he had
	every piece (Looks/LookRules.validate), but a tester has everything for nothing (Util/Tester) and may
	stop being one, and the flag blocklist can grow. So whatever he doesn't own now is worn as the unit's
	free default piece, and a flag that is no longer allowed as the default flag. The saved look itself
	is never changed: the pieces come back if he does. Pure (Lune and Roblox).
]]

local Armoury = require("./Armoury")
local Experience = require("./Experience")
local FlagRules = require("../Looks/FlagRules")
local LookRules = require("../Looks/LookRules")
local Palette = require("../Config/Palette")

local Wardrobe = {}

function Wardrobe.stars(regiments: { [string]: Experience.Regiment }?, unit: string): number
	local reg = regiments and regiments[unit]
	return if reg then (Experience.earned(reg.xp, unit)) else 0
end

-- stars: how many this unit type has earned, for the finishes that are earned (LookRules.owns). stock: his weapons
-- (Lobby/Armoury); a slot whose weapon he hasn't a copy of carries what the unit type is issued.
function Wardrobe.wearable(
	saved: any,
	unit: string,
	owned: { [string]: any }?,
	stars: number?,
	stock: Armoury.Stock?
): LookRules.Look
	local look = LookRules.repair(saved, unit)
	local s: Armoury.Stock = stock or { armoury = {}, looks = {} }
	local short = false
	for slot, id in look.arms do
		short = short or (slot ~= "finish" and not Armoury.carries(s, unit, id, Armoury.tierOf(look, slot)))
	end
	local blocked = FlagRules.blocked(look.flag) ~= nil
	if #LookRules.missing(look, owned, stars) == 0 and not blocked and not short then
		return look
	end
	local base = LookRules.default(unit)
	local function dyed(n: number): boolean
		return LookRules.owns(owned, Palette.itemId(n))
	end
	local raw: any = { hat = look.hat, coat = look.coat, extras = {}, dyes = {}, flag = look.flag }
	if not LookRules.owns(owned, look.hat) then
		raw.hat = base.hat
	end
	if look.coat and not LookRules.owns(owned, look.coat) then
		raw.coat = base.coat
	end
	for _, id in look.extras do
		if LookRules.owns(owned, id) then
			table.insert(raw.extras, id)
		end
	end
	for slot, n in look.dyes do
		raw.dyes[slot] = if dyed(n) then n else nil -- (LookRules.clean fills the default in)
	end
	raw.arms, raw.tiers = {}, {}
	for slot, id in look.arms do
		local tier = Armoury.tierOf(look, slot)
		local his = if slot == "finish"
			then LookRules.owns(owned, id, nil, stars)
			else Armoury.carries(s, unit, id, tier)
		if his then
			raw.arms[slot] = id
			raw.tiers[slot] = if slot == "finish" then nil else tier
		end
	end
	local f = look.flag
	raw.flag = {
		pattern = if LookRules.owns(owned, f.pattern) then f.pattern else base.flag.pattern,
		colours = {},
		emblem = if LookRules.owns(owned, f.emblem) then f.emblem else base.flag.emblem,
		emblemColour = if dyed(f.emblemColour) then f.emblemColour else base.flag.emblemColour,
	}
	for i, n in f.colours do
		raw.flag.colours[i] = if dyed(n) then n else base.flag.colours[i]
	end
	if blocked or FlagRules.blocked(raw.flag) then
		raw.flag = base.flag
	end
	return LookRules.repair(raw, unit)
end

-- All three, by unit type (the Player attribute Looks and ProfileView). regiments: the profile's, for the stars.
function Wardrobe.all(
	looks: { [string]: any },
	owned: { [string]: any }?,
	regiments: { [string]: Experience.Regiment }?,
	stock: Armoury.Stock?
): { [string]: LookRules.Look }
	local out = {}
	for unit, look in looks do
		out[unit] = Wardrobe.wearable(look, unit, owned, Wardrobe.stars(regiments, unit), stock)
	end
	return out
end

return table.freeze(Wardrobe)
