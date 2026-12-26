--!strict
--[[
	SideColors: the two sides' colours on every screen, in one place. Blue is always side 2; side 1 is
	red, or orange while the player's setting SettingSideColors is on (red and green look alike to many
	colour-blind players, orange and blue don't). Every use has its own shade, set here:
	  bar (score and strength bars), text (names over regiments), map (dots), badge (node badges),
	  strong (chips and swatches).
	SideColors.pick is pure and tested; get, name and changed read the player's setting.
	Not covered here: the soldiers' coats, flags and the banners on the poles (Render and Looks).
]]

local SideColors = {}

export type Kind = "bar" | "text" | "map" | "badge" | "strong"

local RED: { [string]: { string } } = {
	bar = { "C8433B", "4A6FB5" },
	text = { "F2867A", "93B4F2" },
	map = { "D33A2C", "2E5BE0" },
	badge = { "B3261E", "2446A8" },
	strong = { "B3261E", "2446A8" },
}
local ORANGE: { [string]: { string } } = {
	bar = { "E8871E", "3F74D1" },
	text = { "FFB45C", "93B4F2" },
	map = { "F28C1B", "2E5BE0" },
	badge = { "D9730D", "2446A8" },
	strong = { "D9730D", "2446A8" },
}

-- The shade of a side as hex ("" for no side).
function SideColors.pick(orange: boolean, kind: Kind, side: number): string
	return (if orange then ORANGE else RED)[kind][side] or ""
end

--[[
	A regiment's name plate, by whose it is to me (Lobby/RegimentNames.whose; Jeremy, Dec 26: "a different color
	for your troop's nameplate to make it super easy"): my own gold, my friends' green, or white with the
	colour-blind setting on, the enemy's and everybody's while I only watch in their side's.
	My own also stand on a plaque, so it isn't the colour alone.
]]
function SideColors.plate(orange: boolean, whose: string, side: number): string
	if whose == "own" then
		return "FFD45E"
	elseif whose == "friend" then
		return if orange then "F7F3E8" else "86E07E"
	end
	return SideColors.pick(orange, "text", side)
end

local ATTRIBUTE = "SettingSideColors"

local function me(): any
	return (game :: any):GetService("Players").LocalPlayer
end

function SideColors.orange(): boolean
	local p = me()
	return p ~= nil and p:GetAttribute(ATTRIBUTE) == true
end

function SideColors.get(kind: Kind, side: number, other: Color3?): Color3
	local hex = SideColors.pick(SideColors.orange(), kind, side)
	return if hex == "" then other or Color3.fromHex("241C15") else Color3.fromHex(hex)
end

-- "Red" or "Orange", "Blue". names: Strings.Lobby.Sides and .SidesOrange.
function SideColors.name(side: any, strings: any): string
	local list = if SideColors.orange() then strings.Lobby.SidesOrange else strings.Lobby.Sides
	return list[side] or ""
end

function SideColors.changed(fn: () -> ())
	local p = me()
	if p then
		p:GetAttributeChangedSignal(ATTRIBUTE):Connect(fn)
	end
end

return SideColors
