--!strict
--[[
	PacksView: the shop's Packs tab (docs/lobby-panels.md "Packs"; Config/Packs has what is in them). ShopPanel owns it.
	- card: one pack: its picture, how near its guarantee is, an Odds button and its price. Two taps buy, as in the
	  rest of the shop.
	- odds: every single thing in it and its chance, before he buys (Roblox's rule for paid random items: gold can be
	  bought). The numbers are the very ones the server rolls with.
	- reveal: what came out (the server has already put it in his profile): the cards turn over one by one, edged in
	  their tier's colour. A tap turns them all.
	- restricted: what a player sees whom Roblox doesn't let us offer packs.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arms = require(ReplicatedStorage.Shared.Config.Arms)
local ArmsView = require(script.Parent.ArmsView)
local Catalog = require(ReplicatedStorage.Shared.Config.Catalog)
local FlagView = require(script.Parent.FlagView)
local Kit = require(script.Parent.Kit)
local Motion = require(script.Parent.Parent.Motion)
local PackRules = require(ReplicatedStorage.Shared.Lobby.PackRules)
local Packs = require(ReplicatedStorage.Shared.Config.Packs)
local Palette = require(ReplicatedStorage.Shared.Config.Palette)
local ShopModel = require(script.Parent.ShopModel)
local Strings = require(ReplicatedStorage.Shared.Strings)
local UiSound = require(script.Parent.Parent.Parent.Sound.UiSound)
local WeaponStats = require(ReplicatedStorage.Shared.Config.WeaponStats)

local PacksView = {}

local S: any = (Strings :: any).Shop
local L = ShopModel.LAYOUT
local FACES: { [string]: { string } } = { -- the weapons on a pack's card
	pack_foot = { "wpn_rifle", "wpn_musket_line", "side_sword_bayonet" },
	pack_horse = { "side_sabre_french", "pist_brass", "wpn_short_paget" },
}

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

local function words(
	parent: Instance,
	text: string,
	px: number,
	colour: Color3,
	x: number,
	y: number,
	w: number,
	h: number
)
	local l = Kit.label(parent, text, px, colour)
	l.Position, l.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h)
	return l
end

-- One thing out of a pack, filling a frame: a weapon, a finish on a musket, a dye, or a flag.
local function draw(into: Frame, id: string)
	local arm = Arms.get(id)
	if arm then
		if arm.slot == "finish" then
			ArmsView.picture(into, "wpn_musket_line", id)
		else
			ArmsView.picture(into, id, nil)
		end
		return
	end
	local item = Catalog.get(id)
	if item == nil then
		return
	end
	if item.kind == "dye" then
		local d = Palette.get(item.dye or 1)
		into.BackgroundTransparency = 0
		into.BackgroundColor3 = if d then Color3.fromRGB(d.rgb[1], d.rgb[2], d.rgb[3]) else Kit.RED
	else
		FlagView.draw(into, {
			pattern = if item.kind == "pattern" then item.id else "pat_plain",
			colours = { 15, 19, 1 },
			emblem = if item.kind == "emblem" then item.id else "emb_none",
			emblemColour = 19,
		})
	end
end

function PacksView.pityWords(pity: any, pack: Packs.Pack): string
	local n = PackRules.until_(pity, pack)
	if n == nil then
		return pack.blurb
	end
	return if n == 1 then S.PityNow else Strings.format(S.Pity, { n = n })
end

-- A pack in the shop's grid. c: the shop's card; priceButton(x, w) puts the price on it.
function PacksView.card(
	c: Frame,
	p: Frame,
	pack: Packs.Pack,
	pity: any,
	onOdds: () -> (),
	priceButton: (number, number) -> ()
)
	local faces = FACES[pack.id]
	local w = L.card.w - 16
	if faces then
		for i, id in faces do
			ArmsView.picture(box(p, "Face", 8, 6 + (i - 1) * 33, w - 16, 30), id, nil)
		end
	else
		-- Four of its pieces. (Not a weapon finish: that is drawn on a musket, and the crate has no muskets.)
		local plain: { string } = {}
		for _, item in pack.items do
			if Arms.get(item.id) == nil then
				table.insert(plain, item.id)
			end
		end
		for i = 1, 4 do
			local at = plain[1 + (i * 5) % #plain]
			draw(box(p, "Face", 10 + ((i - 1) % 2) * (w / 2 - 4), 8 + ((i - 1) // 2) * 47, w / 2 - 16, 42), at)
		end
	end
	local line = Kit.label(c, PacksView.pityWords(pity, pack), 14, Kit.INK, pack.weapons)
	line.Size, line.Position = UDim2.new(1, -12, 0, 18), UDim2.fromOffset(6, 137)
	local n = PackRules.until_(pity, pack)
	if n then
		local bar = box(c, "Pity", 10, 155, L.card.w - 20, 5, Color3.fromRGB(70, 52, 34))
		local fill = box(bar, "Fill", 0, 0, 0, 5, Kit.GOLD_ICON)
		fill.Size = UDim2.fromScale((Packs.GUARANTEE - n) / (Packs.GUARANTEE - 1), 1)
	end
	local odds = Kit.button(c, S.Odds, "navy", UDim2.fromOffset(L.odds.w, L.button.h), UDim2.fromOffset(8, L.button.y))
	odds.Name = "Odds"
	odds.Activated:Connect(function()
		onOdds()
	end)
	local at = 8 + L.odds.w + 4
	priceButton(at, L.card.w - 8 - at)
end

-- Where the words at the top begin: on a phone Roblox's menu and chat buttons lie over the corner.
local LEFT = 112

-- Everything over the shop, until it is closed.
local function sheet(frame: Frame): (Frame, () -> ())
	local veil = Instance.new("TextButton")
	veil.Name = "PackSheet"
	veil.Text = ""
	veil.AutoButtonColor = false
	veil.BackgroundColor3 = Color3.fromRGB(12, 16, 28)
	veil.BorderSizePixel = 0
	veil.Position = UDim2.fromOffset(4, 4)
	veil.Size = UDim2.new(1, -8, 1, -8)
	veil.ZIndex = 30
	veil.Selectable = false
	veil.Parent = frame
	local inner = box(veil, "Inner", 0, 0, 712, 412)
	return inner, function()
		veil:Destroy()
	end
end

-- Each thing in a pack and its chance. Weapons: a row each, a column a condition.
function PacksView.odds(frame: Frame, pack: Packs.Pack, onClose: () -> ()): () -> ()
	local f, close = sheet(frame)
	local title = words(f, `{pack.name}: odds`, 24, Kit.TEXT, LEFT, 8, 470, 34)
	title.FontFace = Kit.FONT_BOLD
	title.TextXAlignment = Enum.TextXAlignment.Left
	local back = Kit.button(f, S.Back, "navy", UDim2.fromOffset(110, 52), UDim2.fromOffset(588, 8))
	back.Activated:Connect(function()
		close()
		onClose()
	end)
	local intro = words(
		f,
		if pack.weapons
			then Strings.format(S.OddsWeapons, { n = pack.cards })
			else Strings.format(S.OddsLooks, { n = pack.repeatGold or 0 }),
		16,
		Kit.DIM,
		LEFT,
		40,
		470,
		22
	)
	intro.TextXAlignment = Enum.TextXAlignment.Left
	local top, rowH = 66, 26
	-- A column a tier there is in the pack (Masterwork isn't).
	local cols = if pack.weapons then #Packs.odds(pack) // #pack.items else 1
	local first, cw = 270, 100
	if pack.weapons then
		for t = 1, cols do
			words(f, WeaponStats.tierName(t), 15, ArmsView.EDGE[t], first + (t - 1) * cw, top, cw, 22)
		end
		top += 24
	end
	local foot = if pack.weapons then 50 else 6
	local list = Kit.scroller(f, UDim2.fromOffset(684, 412 - top - foot), UDim2.fromOffset(14, top))
	local odds = Packs.odds(pack)
	for i = 1, #odds, cols do
		local row = (i - 1) / cols
		local r = box(list, "Row", 0, row * rowH, 674, rowH - 2, if row % 2 == 0 then Kit.NAVY else Kit.NAVY_DARK)
		local name = words(r, odds[i].name, 15, Kit.TEXT, 8, 0, 240, rowH - 2)
		name.TextXAlignment = Enum.TextXAlignment.Left
		for k = 0, cols - 1 do
			words(r, Packs.percent(odds[i + k].odds), 15, Kit.TEXT, first - 14 + k * cw, 0, cw, rowH - 2)
		end
	end
	if pack.weapons then
		local sure = words(f, Strings.format(S.OddsSure, { n = Packs.GUARANTEE - 1 }), 15, Kit.DIM, 18, 366, 676, 40)
		sure.TextXAlignment = Enum.TextXAlignment.Left
	end
	return close
end

-- What came out. again: opens another (nil: he hasn't the gold). Returns the way to close it.
function PacksView.reveal(
	frame: Frame,
	pack: Packs.Pack,
	cards: { any },
	again: (() -> ())?,
	onClose: () -> ()
): () -> ()
	UiSound.play("crate")
	local f, close = sheet(frame)
	local title = words(f, pack.name, 26, Kit.TEXT, 106, 10, 500, 36)
	title.FontFace = Kit.FONT_BOLD
	local cw, ch, gap = 200, 250, 18
	local left = (712 - #cards * cw - (#cards - 1) * gap) / 2
	local turned: { [number]: boolean } = {}
	local function turn(i: number)
		if turned[i] or f.Parent == nil then
			return
		end
		turned[i] = true
		local card = cards[i]
		local item = (Arms.get(card.id) or Catalog.get(card.id)) :: any
		local edge = if card.tier then ArmsView.EDGE[card.tier] else Kit.BRASS
		local at = UDim2.fromOffset(left + (i - 1) * (cw + gap) + cw / 2, 56 + ch / 2)
		local c = box(f, "Card" .. i, 0, 0, 4, ch, Kit.NAVY)
		c.AnchorPoint, c.Position = Vector2.new(0.5, 0.5), at
		c.ClipsDescendants = true
		c.ZIndex = 3
		Kit.corner(c, 6)
		Kit.stroke(c, edge, if card.tier and card.tier >= WeaponStats.FINE then 5 else 2)
		local face = box(c, "Face", 0, 0, cw, ch)
		face.AnchorPoint, face.Position = Vector2.new(0.5, 0), UDim2.fromScale(0.5, 0)
		draw(box(face, "Picture", 12, 24, cw - 24, 116), card.id)
		local name = words(face, if item then item.name else card.id, 19, Kit.TEXT, 8, 150, cw - 16, 28)
		name.FontFace = Kit.FONT_BOLD
		if card.tier then
			words(face, WeaponStats.tierName(card.tier), 19, edge, 8, 180, cw - 16, 28).FontFace = Kit.FONT_BOLD
		elseif card.gold then
			words(face, S.AlreadyYours, 17, Kit.DIM, 8, 180, cw - 16, 24)
			words(face, Strings.format(S.GoldBack, { n = card.gold }), 19, Kit.GOLD_ICON, 8, 206, cw - 16, 28)
		end
		Motion.to(c, 0.22, { Size = UDim2.fromOffset(cw, ch) })
		if card.tier and card.tier >= WeaponStats.FINE then -- the best a pack holds
			local flash = box(f, "Flash", 0, 0, cw + 60, ch + 60, edge)
			flash.AnchorPoint, flash.Position, flash.ZIndex = Vector2.new(0.5, 0.5), at, 2
			flash.BackgroundTransparency = 0.25
			Kit.corner(flash, 14)
			Motion.to(flash, 1.6, { BackgroundTransparency = 1 })
			UiSound.play("star")
		else
			UiSound.play(if card.gold then "coin" else "confirm")
		end
	end
	for i in cards do -- face down
		local b = box(f, "Back" .. i, left + (i - 1) * (cw + gap), 56, cw, ch, Color3.fromRGB(70, 50, 32))
		Kit.corner(b, 6)
		Kit.stroke(b, Kit.BRASS, 2)
		for k = 1, 4 do -- the crate's planks
			box(b, "Plank", 6, k * ch / 5, cw - 12, 3, Color3.fromRGB(46, 32, 20))
		end
	end
	local done =
		Kit.button(f, S.Done, "navy", UDim2.fromOffset(200, 56), UDim2.fromOffset(if again then 148 else 256, 340))
	done.Name = "Done"
	done:SetAttribute("First", true)
	done.Activated:Connect(function()
		close()
		onClose()
	end)
	if again then
		local more = Kit.button(f, S.OpenAnother, "red", UDim2.fromOffset(200, 56), UDim2.fromOffset(364, 340))
		more.Name = "Another"
		more.Activated:Connect(function()
			again()
		end)
	end
	local veil = f.Parent
	if veil and veil:IsA("TextButton") then
		veil.Activated:Connect(function() -- all at once
			for i in cards do
				turn(i)
			end
		end)
	end
	task.spawn(function()
		for i in cards do
			task.wait(0.45)
			turn(i)
		end
	end)
	return close
end

-- For a player packs can't be offered to: where to get weapons instead.
function PacksView.restricted(frame: GuiObject, order: number, onArms: () -> ())
	local c = Kit.panel(frame, "panelParchment", UDim2.fromOffset(L.set.w, L.set.h))
	c.LayoutOrder = order
	local l = words(c, S.NoPacks, 18, Kit.INK, 18, 16, L.set.w - 36, 130)
	l.TextYAlignment = Enum.TextYAlignment.Top
	local b =
		Kit.button(c, S.ToArms, "red", UDim2.fromOffset(L.set.w - 16, L.button.h), UDim2.fromOffset(8, L.button.y))
	b.Activated:Connect(function()
		onArms()
	end)
end

return PacksView
