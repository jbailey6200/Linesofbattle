--!strict
--[[
	FlagView: a regiment flag drawn with frames, the same geometry as the bearers' flag in battle
	(SoldierFactory drawPattern / drawEmblem: three segments, the pole on the left). Used by the
	designer's flag tab and the shop's flag piece cards. Patterns are frames, emblems come from the sheet
	(Config/FlagEmblems) or are frames too.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FlagEmblems = require(ReplicatedStorage.Shared.Config.FlagEmblems)
local Palette = require(ReplicatedStorage.Shared.Config.Palette)

local FlagView = {}

local GOLD = Color3.fromRGB(212, 178, 92)
local ASPECT = 3 / 1.95

local function dye(n: number): Color3
	local d = Palette.get(n)
	return if d then Color3.fromRGB(d.rgb[1], d.rgb[2], d.rgb[3]) else Color3.new(1, 1, 1)
end

-- x, y, w, h in flag units (3 wide, 1.95 tall, y up from the middle); rot in degrees.
local function box(
	parent: Instance,
	x: number,
	y: number,
	w: number,
	h: number,
	colour: Color3,
	rot: number?,
	z: number?
): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale((x + 1.5) / 3, (0.975 - y) / 1.95)
	f.Size = UDim2.fromScale(w / 3, h / 1.95)
	f.BackgroundColor3 = colour
	f.BorderSizePixel = 0
	f.Rotation = rot or 0
	f.ZIndex = z or 2
	f.Parent = parent
	return f
end

-- Draws flag (a Looks/LookRules flag) into `into`, replacing what was there. Keeps the 3 : 1.95 shape.
function FlagView.draw(into: GuiObject, flag: any)
	local old = into:FindFirstChild("Flag")
	if old then
		old:Destroy()
	end
	local cloth = Instance.new("Frame")
	cloth.Name = "Flag"
	cloth.BackgroundTransparency = 1
	cloth.ClipsDescendants = true
	cloth.AnchorPoint = Vector2.new(0.5, 0.5)
	cloth.Position = UDim2.fromScale(0.5, 0.5)
	cloth.Size = UDim2.fromScale(1, 1)
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = ASPECT
	aspect.Parent = cloth
	cloth.Parent = into
	local c = { dye(flag.colours[1]), dye(flag.colours[2]), dye(flag.colours[3]) }
	local p = flag.pattern
	for k = 1, 3 do
		local x = k - 2
		local colour = c[1]
		if p == "pat_hoist" and k == 1 then
			colour = c[2]
		elseif p == "pat_pales" then
			colour = c[k]
		end
		box(cloth, x, 0, 1.02, 1.95, colour, 0, 1)
	end
	if p == "pat_bands" then
		box(cloth, 0, 0, 3, 0.65, c[2])
		box(cloth, 0, -0.65, 3, 0.65, c[3])
	elseif p == "pat_cross" then
		box(cloth, 0, 0, 3, 0.4, c[2])
		box(cloth, 0, 0, 0.4, 1.95, c[2])
	elseif p == "pat_canton" then
		box(cloth, -1, 0.4875, 1, 0.975, c[2])
	elseif p == "pat_saltire" then
		local angle = math.deg(math.atan(1.95 / 3))
		local len = math.sqrt(9 + 1.95 * 1.95)
		box(cloth, 0, 0, len, 0.3, c[2], angle)
		box(cloth, 0, 0, len, 0.3, c[2], -angle)
	end
	-- The gold edge along the top and bottom, as in battle.
	box(cloth, 0, 0.93, 3, 0.1, GOLD, 0, 3)
	box(cloth, 0, -0.93, 3, 0.1, GOLD, 0, 3)
	local e = flag.emblem
	local ec = dye(flag.emblemColour)
	local cell = FlagEmblems.cell(e)
	if cell then
		local px = FlagEmblems.CELL
		local i = Instance.new("ImageLabel")
		i.Name = "Emblem"
		i.BackgroundTransparency = 1
		i.AnchorPoint = Vector2.new(0.5, 0.5)
		i.Position = UDim2.fromScale(0.5, 0.5)
		i.Size = UDim2.fromScale(FlagEmblems.SIZE / 3, FlagEmblems.SIZE / 1.95)
		i.Image = FlagEmblems.SHEET
		i.ImageRectOffset = Vector2.new(cell[1] * px, cell[2] * px)
		i.ImageRectSize = Vector2.new(px, px)
		i.ImageColor3 = ec
		i.ZIndex = 4
		i.Parent = cloth
	elseif e == "emb_muskets" or e == "emb_swords" then
		for _, side in { -1, 1 } do
			local w = if e == "emb_swords" then 0.06 else 0.09
			box(cloth, 0, 0, w, 1.45, ec, -side * 32, 4)
		end
	elseif e == "emb_diamond" then
		box(cloth, 0, 0, 0.62, 0.62, ec, 45, 4)
	elseif e == "emb_roundel" then
		local disc = box(cloth, 0, 0, 0.85, 0.85, ec, 0, 4)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = disc
	end
end

return FlagView
