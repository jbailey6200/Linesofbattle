--!strict
--[[
	ArmsView: the regiment window's Arms tab (docs/lobby-panels.md "Arms"). First one big holder a slot, with
	what is carried now; a tap opens that slot's list, his own first. A red "!" stands on a holder with something
	new in it, and on the new item in the list, until the list has been looked at. With a list of weapons open,
	paintCard draws the picked one over the experience panel: its bars against what is carried now, its four
	conditions, Combine and Sell. The words and numbers are Lobby/ArmsModel's.
	It draws and reports taps; DesignerPanel keeps what is worn, seen and tried on.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arms = require(ReplicatedStorage.Shared.Config.Arms)
local ArmsModel = require(ReplicatedStorage.Shared.Lobby.ArmsModel)
local ArmsKit = require(script.Parent.Parent.Parent.Render.ArmsKit)
local Experience = require(ReplicatedStorage.Shared.Config.Experience)
local GunNames = require(ReplicatedStorage.Shared.Config.GunNames)
local Guns = require(script.Parent.Parent.Parent.Render.Guns)
local Kit = require(script.Parent.Kit)
local Meshes = require(ReplicatedStorage.Shared.Config.ArmsKit)

local ArmsView = {}

export type State = {
	unit: string,
	open: string?, -- the slot whose list is open
	arms: ArmsModel.State,
	stars: number,
	owned: { [string]: boolean },
	seen: { [string]: boolean },
	fresh: { [string]: boolean }, -- weapons out of a pack
	tap: number?, -- on a phone: how tall a button must be for a finger
	pickSlot: (string?) -> (),
	pickItem: (string) -> (), -- an item id, or ArmsModel.NONE
	pickTier: (number) -> (),
	combine: () -> (),
	sell: () -> (),
}

local DARK = Color3.fromRGB(12, 16, 28)
local LENS = 10 -- degrees: long and narrow, so a weapon looks flat like a drawing
local NEW = Color3.fromRGB(200, 38, 34)
-- A tile's edge by the weapon's tier. Always with the tier's name in words beside it.
local EDGE = {
	Color3.fromRGB(176, 158, 142), -- Cracked: dull iron, light enough to read on navy
	Kit.BRASS,
	Color3.fromRGB(196, 214, 236), -- Fine: bright steel
	Color3.fromRGB(255, 206, 74), -- Masterwork: polished gold
}
local BETTER, WORSE = Color3.fromRGB(26, 104, 48), Color3.fromRGB(158, 30, 24)
ArmsView.EDGE = EDGE

local function place(o: GuiObject, x: number, y: number, w: number, h: number)
	o.Position = UDim2.fromOffset(x, y)
	o.Size = UDim2.fromOffset(w, h)
end

function ArmsView.badge(parent: GuiObject, px: number)
	local b = Instance.new("Frame")
	b.Name = "New"
	b.AnchorPoint = Vector2.new(0.5, 0.5)
	b.Position = UDim2.new(1, -px * 0.35, 0, px * 0.35)
	b.Size = UDim2.fromOffset(px, px)
	b.BackgroundColor3 = NEW
	b.BorderSizePixel = 0
	b.ZIndex = 6
	Kit.corner(b, math.ceil(px / 2))
	Kit.stroke(b, Kit.TEXT, 2)
	local l = Kit.label(b, "!", px, Kit.TEXT, true)
	l.Size = UDim2.fromScale(1, 1)
	l.ZIndex = 7
	b.Parent = parent
end

-- A battery's gun, whole, from the side and a little ahead.
local function gunPicture(parent: GuiObject, name: string)
	local view = Instance.new("ViewportFrame")
	view.Name = name
	view.Size = UDim2.fromScale(1, 1)
	view.BackgroundTransparency = 1
	view.Ambient = Color3.fromRGB(176, 172, 166)
	view.LightColor = Color3.fromRGB(255, 246, 232)
	view.LightDirection = Vector3.new(-1, -1, 0.5)
	view.Parent = parent
	local frame = parent.Size
	local function show(): boolean
		local model = Guns.still(name)
		if model == nil then
			return false
		end
		model.Parent = view
		local cf, size = model:GetBoundingBox()
		local tall = math.max(size.Y * 1.25, (size.Z + size.X * 0.5) * frame.Y.Offset / math.max(1, frame.X.Offset))
		local camera = Instance.new("Camera")
		camera.FieldOfView = LENS
		local eye = Vector3.new(1, 0.32, -0.45).Unit * (tall / 2 / math.tan(math.rad(LENS / 2)) + size.X)
		camera.CFrame = CFrame.lookAt(cf.Position + eye, cf.Position)
		camera.Parent = view
		view.CurrentCamera = camera
		return true
	end
	if show() then
		return
	end
	task.spawn(function() -- its meshes are still on the way
		for _ = 1, 40 do
			task.wait(0.25)
			if view.Parent == nil or show() then
				return
			end
		end
	end)
end

-- The item itself, side on, the very mesh the men carry (Render/ArmsKit). beside: the list it stands in, drawn
-- so that a long musket looks longer than a short one; without it the item fills its frame.
local function picture(parent: GuiObject, id: string, finish: string?, beside: { string }?)
	local gun = GunNames.of(id)
	if gun then
		gunPicture(parent, gun)
		return
	end
	local view = Instance.new("ViewportFrame")
	view.Name = id
	view.Size = UDim2.fromScale(1, 1)
	view.BackgroundTransparency = 1
	view.Ambient = Color3.fromRGB(176, 172, 166)
	view.LightColor = Color3.fromRGB(255, 246, 232)
	view.LightDirection = Vector3.new(-1, -1, 0.5)
	view:SetAttribute("Finish", finish)
	view.Parent = parent
	local size = Meshes.items[id].size
	local wide = size.Z
	for _, other in beside or {} do
		local mesh = Meshes.items[other]
		wide = if mesh then math.max(wide, mesh.size.Z) else wide
	end
	-- How many studs the frame is tall, so that its width shows the whole item, and a lance's pennon fits too.
	-- (Eased: beside a lance at one true scale a sabre is a sliver.)
	local frame = parent.Size
	local across = math.sqrt(wide * size.Z) * 1.06
	local tall = math.max(across * frame.Y.Offset / math.max(1, frame.X.Offset), size.Y * 1.08)
	local distance = tall / 2 / math.tan(math.rad(LENS / 2))
	local camera = Instance.new("Camera")
	camera.FieldOfView = LENS
	camera.CFrame = CFrame.lookAt(Vector3.new(1, 0.18, 0).Unit * distance, Vector3.zero)
	camera.Parent = view
	view.CurrentCamera = camera
	local part = ArmsKit.copy(id, finish)
	if part then
		part.CFrame = CFrame.new()
		part.Parent = view
		return
	end
	task.spawn(function() -- its mesh is still on the way (the first seconds after joining)
		for _ = 1, 40 do
			task.wait(0.25)
			local late = if view.Parent then ArmsKit.copy(id, finish) else nil
			if late then
				late.CFrame = CFrame.new()
				late.Parent = view
			end
			if late or view.Parent == nil then
				return
			end
		end
	end)
end

ArmsView.picture = picture

function ArmsView.rankName(stars: number): string
	local name = ""
	for _, t in Experience.titles do
		if t.stars <= stars then
			name = t.name
		end
	end
	return name
end

local function button(parent: Instance, name: string): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Text = ""
	b.AutoButtonColor = false
	b.BackgroundColor3 = DARK
	b.BorderSizePixel = 0
	b.Parent = parent
	return b
end

local function words(parent: Instance, text: string, px: number, colour: Color3, bold: boolean?): TextLabel
	local l = Kit.label(parent, text, px, colour, bold)
	l.TextXAlignment = Enum.TextXAlignment.Left
	return l
end

local function isNew(s: State, item: Arms.Item): boolean
	if item.slot == "finish" then
		return Arms.isNew(item, s.stars, s.seen)
	end
	return s.fresh[item.id] == true
end

local function slotIsNew(s: State, slot: string): boolean
	for _, item in Arms.list(s.unit, slot) do
		if isNew(s, item) then
			return true
		end
	end
	return false
end

-- The weapon a finish is shown on.
local function shown(s: State): string
	return s.arms.worn.musket or s.arms.worn.blade
end

-- Is anything new in any slot (the tab's own "!")?
function ArmsView.anyNew(s: State): boolean
	for _, slot in Arms.slots(s.unit) do
		if slotIsNew(s, slot) then
			return true
		end
	end
	return false
end

local function paintSlots(into: GuiObject, s: State, w: number, h: number)
	local slots = Arms.slots(s.unit)
	local gap = 10
	local each = math.min(if #slots == 1 then 210 else 150, math.floor((h - gap * (#slots - 1)) / #slots))
	for i, slot in slots do
		local item = Arms.get(s.arms.worn[slot])
		local fresh = slotIsNew(s, slot)
		local b = button(into, "Slot_" .. slot)
		place(b, 3, (i - 1) * (each + gap) + 3, w - 8, each - 4)
		Kit.stroke(b, Kit.BRASS, 2)
		place(words(b, string.upper(Arms.SLOT_NAMES[slot]), Kit.SMALL, Kit.GOLD_ICON, true), 10, 5, 110, 18)
		local change = Kit.label(b, "Change", Kit.SMALL, Kit.DIM)
		change.TextXAlignment = Enum.TextXAlignment.Right
		place(change, w - 8 - 118, 5, if fresh then 84 else 108, 18)
		-- Four holders (horse) are lower: the name and the words share one line, so the picture keeps its height.
		local low = each < 100
		local half = math.floor((w - 28) / 2)
		local function caption(title: string, text: string)
			place(
				words(b, title, 17, Kit.TEXT, true),
				10,
				each - (if low then 27 else 45),
				if low then half else w - 28,
				20
			)
			local l = words(b, text, Kit.SMALL, Kit.DIM)
			if low then
				l.TextXAlignment = Enum.TextXAlignment.Right
				place(l, 10 + half, each - 26, half, 18)
			else
				place(l, 10, each - 25, w - 28, 18)
			end
		end
		if item then
			local p = Instance.new("Frame")
			p.Name = "Picture"
			p.BackgroundTransparency = 1
			place(p, 10, 24, w - 28, each - 4 - 24 - (if low then 24 else 42))
			p.Parent = b
			if slot == "finish" then
				picture(p, shown(s), item.id)
			else
				picture(p, item.id, s.arms.worn.finish)
			end
			local tile = if slot == "finish" then nil else ArmsModel.tile(s.arms, slot, item.id)
			caption(item.name, if tile then tile.words else item.does)
		else
			caption("None", "Sword and pistol only")
		end
		if fresh then
			ArmsView.badge(b, 24)
		end
		b.Activated:Connect(function()
			s.pickSlot(slot)
		end)
	end
end

local keptKey, keptAt = "", 0 -- the list on show and how far it is scrolled

local function paintList(into: GuiObject, s: State, slot: string, w: number, h: number)
	local top = if s.tap then s.tap + 6 else 42
	local bw = if s.tap then 90 else 74
	local back = Kit.button(into, "Back", "navy", UDim2.fromOffset(bw, top - 6), UDim2.fromOffset(2, 0))
	back.Name = "Back_arms"
	back.Activated:Connect(function()
		s.pickSlot(nil)
	end)
	place(words(into, Arms.SLOT_NAMES[slot], 20, Kit.GOLD_ICON, true), bw + 12, (top - 32) / 2, w - bw - 16, 26)
	local finish = slot == "finish"
	local list: { string } = {}
	if finish then
		-- His own first, then what opens soonest.
		local rank: { [string]: number } = {}
		for i, item in Arms.list(s.unit, slot) do
			rank[item.id] = (if Arms.hasFinish(item, s.stars, s.owned) then 0 else 1e6 + (item.stars or 0) * 1000) + i
			table.insert(list, item.id)
		end
		table.sort(list, function(x, y)
			return rank[x] < rank[y]
		end)
	else
		list = ArmsModel.list(s.unit, slot, s.arms.stock)
	end
	-- Two across. A short list is seen at once; a long one scrolls, and stays where it was when it is drawn again.
	local gap = 7
	local rows = math.ceil(#list / 2)
	local cw = math.floor((w - 16 - gap) / 2)
	local room = h - top
	local ch = math.clamp(math.floor((room - gap * (rows - 1)) / rows), 92, 110)
	local tall = rows * ch + (rows - 1) * gap
	local scroll = Kit.scroller(into, UDim2.fromOffset(w, room), UDim2.fromOffset(0, top))
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.None
	scroll.CanvasSize = UDim2.fromOffset(0, tall + 6)
	scroll.ScrollingEnabled = tall + 6 > room
	local key = `{s.unit}:{slot}`
	if keptKey ~= key then
		keptKey, keptAt = key, 0
	end
	scroll.CanvasPosition = Vector2.new(0, keptAt)
	scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		if scroll.Parent and keptKey == key then
			keptAt = scroll.CanvasPosition.Y
		end
	end)
	for i, id in list do
		local item = Arms.get(id)
		local tile = if finish then nil else ArmsModel.tile(s.arms, slot, id)
		local mine = if tile then tile.mine else Arms.hasFinish(item :: Arms.Item, s.stars, s.owned)
		local worn = if tile then tile.worn else s.arms.worn[slot] == id
		local fresh = item ~= nil and isNew(s, item)
		local b = button(scroll, "Item_" .. id)
		place(b, 4 + ((i - 1) % 2) * (cw + gap), 3 + math.floor((i - 1) / 2) * (ch + gap), cw, ch - 2)
		local edge = if tile and tile.tier then EDGE[tile.tier] else Kit.BRASS
		Kit.stroke(b, if worn and not (tile and tile.tier) then Kit.GOLD_ICON else edge, if worn then 4 else 2)
		place(words(b, if item then item.name else "None", 16, Kit.TEXT, true), 8, 3, cw - 14, 20)
		if item then
			local p = Instance.new("Frame")
			p.Name = "Picture"
			p.BackgroundTransparency = 1
			place(p, 7, 23, cw - 14, ch - 2 - 23 - 21)
			p.Parent = b
			if finish then
				picture(p, shown(s), id) -- the same weapon in each
			else
				picture(p, id, s.arms.worn.finish, list)
			end
		end
		local state = words(b, "", Kit.SMALL, if worn then Kit.GOLD_ICON else Kit.DIM)
		place(state, 8, ch - 22, cw - (if mine then 14 else 34), 18)
		if tile then
			state.Text = tile.words
		elseif worn then
			state.Text = if s.arms.saved[slot] == id then "In use" else "Trying"
		elseif fresh then
			state.Text = "New"
		elseif mine then
			state.Text = "Yours"
		elseif item and item.stars then
			state.Text = `At {ArmsView.rankName(item.stars)}`
		elseif item then
			state.Text = `{Kit.comma(item.price or 0)} gold`
		end
		if not mine then
			Kit.lock(b, 16)
		end
		if fresh then
			ArmsView.badge(b, 22)
		end
		b.Activated:Connect(function()
			s.pickItem(id)
		end)
	end
end

-- The picked weapon, on the parchment over the experience: w wide, h tall.
function ArmsView.paintCard(into: GuiObject, s: State, w: number, h: number)
	Kit.clear(into)
	local slot = s.open
	local card = if slot then ArmsModel.card(s.arms, slot) else nil
	if card == nil then
		local l = words(into, "Nothing in this slot.", 17, Kit.INK)
		place(l, 14, 12, w - 28, 24)
		return
	end
	local x, cw = 14, w - 28
	place(words(into, card.name, 23, Kit.INK, true), x, 8, cw, 28)
	local y = 36
	for _, line in { card.load, card.note or "" } do
		if line ~= "" then
			place(words(into, line, 15, Kit.INK), x, y, cw, 19)
			y += 19
		end
	end
	y += 5
	-- The four conditions, each a button, with how many he has.
	local th = if s.tap then s.tap - 2 else 40
	local tw = (cw - 6) / 2
	for i, t in card.tiers do
		local b = button(into, "Tier_" .. t.name)
		place(b, x + ((i - 1) % 2) * (tw + 6), y + ((i - 1) // 2) * (th + 6), tw, th)
		b.BackgroundColor3 = DARK
		Kit.corner(b, 5)
		Kit.stroke(b, EDGE[t.tier], if t.chosen then 4 else 1)
		place(words(b, t.name, 15, if t.mine then Kit.TEXT else Kit.DIM, true), 7, 2, tw - 12, th / 2)
		place(words(b, t.count, 14, if t.mine then Kit.GOLD_ICON else Kit.DIM), 7, th / 2, tw - 12, th / 2 - 3)
		b.Activated:Connect(function()
			s.pickTier(t.tier)
		end)
	end
	y += math.ceil(#card.tiers / 2) * (th + 6) + 4
	-- The bars, 1 to 100, and the change from what the regiment carries now.
	local buttons = if card.combine or card.sell then (s.tap or 44) + 12 else 6
	local step = math.clamp((h - y - buttons) / math.max(1, #card.bars), 17, 25)
	local name, number, change = 76, 27, 34
	for i, bar in card.bars do
		local by = y + (i - 1) * step
		place(words(into, bar.name, 15, Kit.INK), x, by, name, step)
		local back = Instance.new("Frame")
		back.Name = "Bar_" .. bar.name
		back.BackgroundColor3 = Color3.fromRGB(70, 52, 34)
		back.BorderSizePixel = 0
		place(back, x + name + 2, by + step / 2 - 4, cw - name - number - change - 6, 8)
		Kit.corner(back, 4)
		back.Parent = into
		local fill = Instance.new("Frame")
		fill.BackgroundColor3 = Color3.fromRGB(196, 140, 34)
		fill.BorderSizePixel = 0
		fill.Size = UDim2.fromScale(bar.score / 100, 1)
		Kit.corner(fill, 4)
		fill.Parent = back
		local score = words(into, tostring(bar.score), 15, Kit.INK, true)
		score.TextXAlignment = Enum.TextXAlignment.Right
		place(score, x + cw - number - change, by, number, step)
		local d = bar.delta
		if d and d ~= 0 then
			local l = words(into, if d > 0 then `+{d}` else tostring(d), 14, if d > 0 then BETTER else WORSE, true)
			l.TextXAlignment = Enum.TextXAlignment.Right
			place(l, x + cw - change, by, change, step)
		end
	end
	local both = card.combine ~= nil and card.sell ~= nil
	local bh = s.tap or 44
	local bw = if both then (cw - 6) / 2 else cw
	if card.combine then
		local b =
			Kit.button(into, card.combine.text, "navy", UDim2.fromOffset(bw, bh), UDim2.fromOffset(x, h - bh - 10))
		b.Name = "Combine"
		b.Activated:Connect(function()
			s.combine()
		end)
	end
	if card.sell then
		local b = Kit.button(
			into,
			card.sell.text,
			"navy",
			UDim2.fromOffset(bw, bh),
			UDim2.fromOffset(if both then x + bw + 6 else x, h - bh - 10)
		)
		b.Name = "Sell"
		b.Activated:Connect(function()
			s.sell()
		end)
	end
end

function ArmsView.paint(into: GuiObject, s: State, w: number, h: number)
	Kit.clear(into)
	if s.open then
		paintList(into, s, s.open, w, h)
	else
		paintSlots(into, s, w, h)
	end
end

return ArmsView
