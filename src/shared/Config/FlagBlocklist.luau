--!strict
--[[
	FlagBlocklist (bible 9C.5, docs/lobby-panels.md "Block flag combinations that look like hate symbols
	or real extremist flags"). Rules match colour FAMILIES (Palette family), not palette indices, since
	the palette has several reds. A flag matching any rule is refused by Looks/FlagRules on the server
	and shown as not allowed in the designer. First list; a person reviews it before launch, and every
	new rule gets a spec.

	A rule: pattern (or "*"), the field colour families in order (nil = any), emblem (or "*"), the
	emblem's family (nil = any).
]]

export type Rule = {
	why: string,
	pattern: string,
	fields: { string? }?,
	emblem: string,
	emblemFamily: string?,
}

local RULES: { Rule } = {
	-- A white disc on red: the frame of the Nazi flag. No emblem of ours is a hate symbol, but a
	-- white roundel on red with anything inside reads as it, so the roundel can't be white on red.
	{ why = "white disc on red", pattern = "*", fields = { "red" }, emblem = "emb_roundel", emblemFamily = "white" },
	-- A rayed red sun on white: the Rising Sun flag.
	{ why = "red sun on white", pattern = "*", fields = { "white" }, emblem = "emb_sun", emblemFamily = "red" },
	-- A white rayed sun on blue: a real party's and country's emblem.
	{ why = "white sun on blue", pattern = "*", fields = { "blue" }, emblem = "emb_sun", emblemFamily = "white" },
	-- A black eagle or a black cross-shaped medal on red or white: too near the Nazi and imperial ones.
	{ why = "black eagle on red", pattern = "*", fields = { "red" }, emblem = "emb_eagle", emblemFamily = "black" },
	{ why = "black eagle on white", pattern = "*", fields = { "white" }, emblem = "emb_eagle", emblemFamily = "black" },
	{ why = "black medal on red", pattern = "*", fields = { "red" }, emblem = "emb_medal", emblemFamily = "black" },
	{ why = "black medal on white", pattern = "*", fields = { "white" }, emblem = "emb_medal", emblemFamily = "black" },
	-- The Confederate battle flag: a blue saltire on red.
	{ why = "blue saltire on red", pattern = "pat_saltire", fields = { "red", "blue" }, emblem = "*" },
	-- The black-white-red imperial tricolour, used as a stand-in for banned flags.
	{ why = "black, white, red bands", pattern = "pat_bands", fields = { "black", "white", "red" }, emblem = "*" },
	-- Real countries' flags stay out (the ruling "no real nations"): blue, white and red thirds side by
	-- side, and the same flag seen from its other side. An emblem on top doesn't hide it.
	{ why = "blue, white, red thirds", pattern = "pat_pales", fields = { "blue", "white", "red" }, emblem = "*" },
	{ why = "red, white, blue thirds", pattern = "pat_pales", fields = { "red", "white", "blue" }, emblem = "*" },
	-- A black cross on red: the colours and cross of the Nazi-era war ensign.
	{ why = "black cross on red", pattern = "pat_cross", fields = { "red", "black" }, emblem = "*" },
}

for _, r in RULES do
	table.freeze(r)
end

return table.freeze(RULES)
