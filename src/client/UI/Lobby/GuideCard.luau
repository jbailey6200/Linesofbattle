--!strict
--[[
	GuideCard: how weapons work, in three steps with a picture each: open a pack, combine two alike, arm the
	regiment. It lies over the shop's Packs tab and the Regiment window's Arms tab the first time each is
	opened (Lobby/Seen keeps that in the profile), and comes back from their own button. parent: the open
	panel's frame, in its design pixels. Returns the way to close it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArmsView = require(script.Parent.ArmsView)
local Kit = require(script.Parent.Kit)
local Packs = require(ReplicatedStorage.Shared.Config.Packs)
local Strings = require(ReplicatedStorage.Shared.Strings)
local WeaponStats = require(ReplicatedStorage.Shared.Config.WeaponStats)

local GuideCard = {}

local G: any = (Strings :: any).Guide
local W, H = 680, 380 -- fits both panels, with the shop's 720 x 420 the smaller
local COL, GAP = 204, 16
local MUSKET = "wpn_musket_line"

local function box(parent: Instance, name: string, x: number, y: number, w: number, h: number, colour: Color3?): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.BorderSizePixel = 0
	f.Position, f.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h)
	if colour then
		f.BackgroundColor3 = colour
	else
		f.BackgroundTransparency = 1
	end
	f.Parent = parent
	return f
end

local function words(parent: Instance, text: string, px: number, colour: Color3, y: number, h: number, bold: boolean?)
	local l = Kit.label(parent, text, px, colour, bold)
	l.Position, l.Size = UDim2.fromOffset(10, y), UDim2.fromOffset(COL - 20, h)
	return l
end

-- A weapon on a small plate with its condition under it.
local function plate(parent: Instance, x: number, y: number, w: number, tier: number)
	local p = box(parent, "Weapon", x, y, w, 44, Kit.NAVY)
	Kit.stroke(p, ArmsView.EDGE[tier], 2)
	ArmsView.picture(box(p, "Picture", 4, 2, w - 8, 24), MUSKET, nil)
	local name = Kit.label(p, WeaponStats.tierName(tier), 13, ArmsView.EDGE[tier], true)
	name.Position, name.Size = UDim2.fromOffset(2, 26), UDim2.fromOffset(w - 4, 17)
end

local PICTURES: { (Frame) -> () } = {
	function(p: Frame) -- a crate
		local crate = box(p, "Crate", 42, 16, 100, 72, Color3.fromRGB(92, 66, 42))
		Kit.stroke(crate, Kit.BRASS, 2)
		for k = 1, 2 do
			box(crate, "Plank", 4, k * 24, 92, 3, Color3.fromRGB(46, 32, 20))
		end
		Kit.coin(p, 30, UDim2.fromOffset(18, 62))
	end,
	function(p: Frame) -- two alike, and what they make
		plate(p, 8, 6, 80, WeaponStats.STANDARD)
		plate(p, 96, 6, 80, WeaponStats.STANDARD)
		plate(p, 42, 57, 100, WeaponStats.FINE)
	end,
	function(p: Frame)
		ArmsView.picture(box(p, "Picture", 8, 10, 168, 44), MUSKET, nil)
		local tab = Kit.button(p, G.Tab, "red", UDim2.fromOffset(84, 36), UDim2.fromOffset(50, 62))
		tab.Active, tab.Selectable, tab.AutoButtonColor = false, false, false
	end,
}

function GuideCard.show(parent: GuiObject, onClose: () -> ()): () -> ()
	local veil = Instance.new("TextButton")
	veil.Name = "Guide"
	veil.Text = ""
	veil.AutoButtonColor = false
	veil.BackgroundColor3 = Color3.fromRGB(12, 16, 28)
	veil.BackgroundTransparency = 0.15
	veil.BorderSizePixel = 0
	veil.Position = UDim2.fromOffset(4, 4)
	veil.Size = UDim2.new(1, -8, 1, -8)
	veil.ZIndex = 32
	veil.Selectable = false
	veil.Parent = parent
	local card = Kit.panel(veil, "panelNavy", UDim2.fromOffset(W, H), UDim2.fromScale(0.5, 0.5))
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	box(card, "Back", 3, 3, W - 6, H - 6, Kit.NAVY).ZIndex = -1
	local title = Kit.label(card, G.Title, 26, Kit.TEXT, true)
	title.Position, title.Size = UDim2.fromOffset(120, 14), UDim2.fromOffset(W - 240, 34)
	local left = (W - 3 * COL - 2 * GAP) / 2
	for i, step in G.Steps do
		local c = Kit.panel(
			card,
			"panelParchment",
			UDim2.fromOffset(COL, 246),
			UDim2.fromOffset(left + (i - 1) * (COL + GAP), 58)
		)
		PICTURES[i](box(c, "Picture", 10, 10, COL - 20, 106, Kit.NAVY_DARK))
		words(c, `{i}. {step.name}`, 18, Kit.INK, 120, 26, true)
		local text = Strings.format(step.words, { n = (Packs.get("pack_foot") :: Packs.Pack).cards })
		words(c, text, 16, Kit.INK, 146, 92).TextYAlignment = Enum.TextYAlignment.Top
	end
	local close = function()
		veil:Destroy()
	end
	local ok = Kit.button(card, G.Done, "red", UDim2.fromOffset(200, 58), UDim2.fromOffset(W / 2 - 100, H - 70))
	ok.Name = "GotIt"
	ok:SetAttribute("First", true)
	ok.Activated:Connect(function()
		close()
		onClose()
	end)
	return close
end

return GuideCard
