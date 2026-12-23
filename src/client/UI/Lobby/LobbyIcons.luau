--!strict
--[[
	LobbyIcons: the lobby's icon sheet (docs/ui/forge/lobby/lobby_icons.png, 1024 x 1024 in cells of
	256, cut from Jeremy's ForgeGUI sheet; uploaded private with his yes, Dec 23). LobbyIcons.put
	draws one icon into a frame as an ImageLabel; with no sheet (UIConfig.LOBBY_ICONS empty) it
	returns nil and the caller keeps its plain-frame icon.
]]

local UIConfig = require(script.Parent.Parent.UIConfig)

local LobbyIcons = {}

local CELL = 256
-- Left to right, top down (the README beside the picture).
local ORDER = {
	"regiment",
	"shop",
	"reward",
	"kills",
	"coin",
	"coins",
	"lock",
	"claimed",
	"coat",
	"trousers",
	"facings",
	"plume",
	"map",
}
local INDEX: { [string]: number } = {}
for i, name in ORDER do
	INDEX[name] = i - 1
end

function LobbyIcons.has(name: string): boolean
	return (UIConfig :: any).LOBBY_ICONS ~= "" and INDEX[name] ~= nil
end

-- An icon filling parent (or the size/position given); nil when the sheet or the icon is missing.
function LobbyIcons.put(parent: Instance, name: string, size: UDim2?, pos: UDim2?): ImageLabel?
	local sheet = (UIConfig :: any).LOBBY_ICONS :: string
	local i = INDEX[name]
	if sheet == nil or sheet == "" or i == nil then
		return nil
	end
	local img = Instance.new("ImageLabel")
	img.Name = "Icon"
	img.BackgroundTransparency = 1
	img.Image = sheet
	img.ImageRectOffset = Vector2.new((i % 4) * CELL, (i // 4) * CELL)
	img.ImageRectSize = Vector2.new(CELL, CELL)
	img.ScaleType = Enum.ScaleType.Fit
	img.Size = size or UDim2.fromScale(1, 1)
	img.Position = pos or UDim2.new()
	img.Parent = parent
	return img
end

return LobbyIcons
