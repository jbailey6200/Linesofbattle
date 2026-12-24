--!strict
--[[
	FlagEmblems: the flag emblems that are pictures, all on one sheet (docs/ui/forge/flags/flag_emblems.png,
	1024 x 1024, 4 x 4 cells of 256). White with a black edge, so a dye tints them.
	With no SHEET the picture emblems aren't offered, and muskets and sabres are built from parts.
]]

local FlagEmblems = {}

FlagEmblems.SHEET = "" -- the uploaded sheet
FlagEmblems.CELL = 256
FlagEmblems.ACROSS = 4
FlagEmblems.SIZE = 1.45 -- the cell's side on the flag (3 wide, 1.95 tall)

-- Emblem id -> column, row (from 0).
FlagEmblems.CELLS = table.freeze({
	emb_muskets = table.freeze({ 0, 0 }),
	emb_swords = table.freeze({ 1, 0 }),
	emb_grenade = table.freeze({ 2, 0 }),
	emb_lion = table.freeze({ 3, 0 }),
	emb_horse = table.freeze({ 0, 1 }),
	emb_stag = table.freeze({ 1, 1 }),
	emb_crown = table.freeze({ 2, 1 }),
	emb_sun = table.freeze({ 3, 1 }),
	emb_star = table.freeze({ 0, 2 }),
	emb_anchor = table.freeze({ 1, 2 }),
	emb_laurel = table.freeze({ 2, 2 }),
	emb_oak = table.freeze({ 3, 2 }),
	emb_tower = table.freeze({ 0, 3 }),
	emb_horn = table.freeze({ 1, 3 }),
	emb_cannon = table.freeze({ 2, 3 }),
}) :: { [string]: { number } }

-- The cell of an emblem drawn from the sheet, or nil (no sheet, or not a picture).
function FlagEmblems.cell(id: string): { number }?
	return if FlagEmblems.SHEET ~= "" then FlagEmblems.CELLS[id] else nil
end

return FlagEmblems
