--!strict
--[[
	FlagRules (bible 9C.5): a regiment flag's shape check and the blocklist (Config/FlagBlocklist).
	Curated pieces only: a field pattern, up to three field colours, one emblem and its colour. No
	text, no uploads, no rotation. Pure (Lune and Roblox).
]]

local Blocklist = require("../Config/FlagBlocklist")
local Catalog = require("../Config/Catalog")
local Palette = require("../Config/Palette")

export type Flag = { pattern: string, colours: { number }, emblem: string, emblemColour: number }

local FlagRules = {}

-- A fresh flag from a client or saved table, or nil and a reason.
function FlagRules.clean(raw: any): (Flag?, string?)
	if type(raw) ~= "table" then
		return nil, "shape"
	end
	local pattern = Catalog.get(raw.pattern)
	if pattern == nil or pattern.kind ~= "pattern" then
		return nil, "pattern"
	end
	local emblem = Catalog.get(raw.emblem)
	if emblem == nil or emblem.kind ~= "emblem" then
		return nil, "emblem"
	end
	local colours = raw.colours
	if type(colours) ~= "table" then
		return nil, "shape"
	end
	local out = {}
	for i = 1, 3 do
		local c = colours[i]
		if not Palette.valid(c) then
			return nil, "colour"
		end
		out[i] = c
	end
	if not Palette.valid(raw.emblemColour) then
		return nil, "colour"
	end
	return { pattern = pattern.id, colours = out, emblem = emblem.id, emblemColour = raw.emblemColour }, nil
end

-- The blocklist rule a flag matches, or nil. Only the colours its pattern really shows count.
function FlagRules.blocked(flag: Flag): string?
	local pattern = Catalog.get(flag.pattern)
	local used = if pattern and pattern.colours then pattern.colours else 1
	for _, rule in Blocklist do
		local ok = rule.pattern == "*" or rule.pattern == flag.pattern
		ok = ok and (rule.emblem == "*" or rule.emblem == flag.emblem)
		if ok and rule.emblemFamily then
			ok = flag.emblem ~= "emb_none" and Palette.family(flag.emblemColour) == rule.emblemFamily
		end
		if ok and rule.fields then
			for i, family in rule.fields do
				if i > used or Palette.family(flag.colours[i]) ~= family then
					ok = false
					break
				end
			end
		end
		if ok then
			return rule.why
		end
	end
	return nil
end

return FlagRules
