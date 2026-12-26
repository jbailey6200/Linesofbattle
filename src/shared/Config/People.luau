--!strict
--[[
	People: the campaign's characters (docs/campaigns.md, "Characters"): how each is called, his look (a
	Looks/LookRules look, from pieces already in the game) and his face. UI/Speaker shows him while he speaks.
	Pure config; tests/Scenes.spec.luau checks that every look can really be worn.
]]

local LookRules = require("../Looks/LookRules")

export type Face = {
	skin: { number },
	hair: { number },
	moustache: "large" | "curled" | "none",
	hairy: boolean, -- hair at the sides and the back of his head, under the hat
}
-- view: how wide his frame looks, in degrees (a tall plume needs more).
export type Person = { name: string, look: LookRules.Look, face: Face, view: number }

local function look(hat: string, coat: string, extras: { string }, dyes: { [string]: number }): LookRules.Look
	local l = LookRules.default("Line")
	l.hat, l.coat, l.extras = hat, coat, extras
	for slot, dye in dyes do
		l.dyes[slot] = dye
	end
	return l
end

-- Fair, clean-shaven, white lapels and a crested helmet: nobody else in the ranks has any of them.
local WARD_FACE: Face = { skin = { 240, 204, 174 }, hair = { 176, 122, 58 }, moustache = "none", hairy = true }

local People = {}

People.LIST = {
	hale = {
		name = "General Hale",
		look = look(
			"hat_bicorne",
			"coat_closed_double",
			{ "kit_double_sash" },
			{ coat = 2, facings = 15, trousers = 19, hat = 23, cord = 7, plume = 19, sash = 3, sash_under = 7 }
		),
		face = { skin = { 234, 192, 158 }, hair = { 176, 172, 166 }, moustache = "large", hairy = true },
		view = 27,
	},
	pike = {
		name = "Sergeant Pike",
		look = look(
			"hat_shako",
			"coat_lapelled",
			{ "kit_belts", "kit_sash" },
			{ coat = 1, facings = 9, trousers = 20, hat = 23, cord = 19, plume = 9, belts = 19, sash = 3 }
		),
		face = { skin = { 165, 115, 80 }, hair = { 40, 30, 24 }, moustache = "large", hairy = false },
		view = 23,
	},
	ward = {
		name = "Ensign Ward",
		look = look(
			"hat_crested",
			"coat_lapelled",
			{ "kit_sash" },
			{ coat = 1, facings = 19, trousers = 19, hat = 23, plume = 19, sash = 3 }
		),
		face = WARD_FACE,
		view = 23,
	},
	-- One battle later: a second sash, of gold, and a red plume.
	ward2 = {
		name = "Lieutenant Ward",
		look = look(
			"hat_crested",
			"coat_lapelled",
			{ "kit_double_sash" },
			{ coat = 1, facings = 19, trousers = 19, hat = 23, plume = 1, sash = 3, sash_under = 7 }
		),
		face = WARD_FACE,
		view = 23,
	},
} :: { [string]: Person }

-- By the name a line gives its speaker.
function People.named(name: string): Person?
	for _, p in People.LIST do
		if p.name == name then
			return p
		end
	end
	return nil
end

return People
