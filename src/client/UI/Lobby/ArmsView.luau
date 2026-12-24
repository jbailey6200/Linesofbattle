--!strict
--[[
	ArmsView: the regiment window's Arms tab (docs/lobby-panels.md "Arms"). First one big holder a slot, with
	what is carried now; a tap opens that slot's list, the regiment's own items first. A red "!" stands on a
	holder with something new in it, and on the new item in the list, until the list has been looked at.
	It draws and reports taps; DesignerPanel keeps what is worn, seen and tried on.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arms = require(ReplicatedStorage.Shared.Config.Arms)
local Experience = require(ReplicatedStorage.Shared.Config.Experience)
local Kit = require(script.Parent.Kit)

local ArmsView = {}

export type State = {
	unit: string,
	open: string?, -- the slot whose list is open
	worn: { [string]: string }, -- slot -> item id, tried on or saved
	saved: { [string]: string }, -- slot -> item id the regiment really carries
	stars: number,
	owned: { [string]: boolean },
	seen: { [string]: boolean },
	pickSlot: (string?) -> (),
	pickItem: (Arms.Item) -> (),
}

local DARK = Color3.fromRGB(12, 16, 28)
local NEW = Color3.fromRGB(200, 38, 34)
local GREEN = Color3.fromRGB(126, 206, 120)
local UP_INK = Color3.fromRGB(30, 100, 40)
local DOWN_INK = Color3.fromRGB(160, 30, 30)
local RED = Color3.fromRGB(236, 128, 112)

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

-- The item itself, from Assets/Arms, side on. Nothing if the asset isn't there. beside: the list it stands
-- in, all drawn to one scale so that a long musket looks long; without it the item fills its frame.
local function picture(parent: GuiObject, id: string, beside: { Arms.Item }?)
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Arms")
	local source = folder and folder:FindFirstChild(id)
	local view = Instance.new("ViewportFrame")
	view.Name = id
	view.Size = UDim2.fromScale(1, 1)
	view.BackgroundTransparency = 1
	view.Ambient = Color3.fromRGB(176, 172, 166)
	view.LightColor = Color3.fromRGB(255, 246, 232)
	view.LightDirection = Vector3.new(-1, -1, 0.5)
	view.Parent = parent
	if source == nil or not source:IsA("BasePart") then
		return
	end
	local part = source:Clone()
	part.CFrame = CFrame.new()
	part.Parent = view
	local size = part.Size
	local from = if Arms.get(id) and (Arms.get(id) :: any).slot == "extra"
		then Vector3.new(0.55, 0.35, -1)
		else Vector3.new(1, 0.18, 0)
	local camera = Instance.new("Camera")
	camera.FieldOfView = 10
	local wide = if from.X == 1 then size.Z else math.max(size.X, size.Y)
	if from.X == 1 then
		for _, item in beside or {} do
			local other = (folder :: Instance):FindFirstChild(item.id)
			if other and other:IsA("BasePart") then
				wide = math.max(wide, other.Size.Z)
			end
		end
	end
	camera.CFrame = CFrame.lookAt(from.Unit * wide * 6.2, Vector3.zero)
	camera.Parent = view
	view.CurrentCamera = camera
end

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

local function slotIsNew(s: State, slot: string): boolean
	for _, item in Arms.list(s.unit, slot) do
		if Arms.isNew(item, s.stars, s.owned, s.seen) then
			return true
		end
	end
	return false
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
	local each = math.min(150, math.floor((h - gap * (#slots - 1)) / #slots))
	for i, slot in slots do
		local item = Arms.get(s.worn[slot])
		local b = button(into, "Slot_" .. slot)
		place(b, 3, (i - 1) * (each + gap) + 3, w - 8, each - 4)
		Kit.stroke(b, Kit.BRASS, 2)
		local head = words(b, string.upper(Arms.SLOT_NAMES[slot]), Kit.SMALL, Kit.GOLD_ICON, true)
		place(head, 10, 5, 110, 18)
		local change = Kit.label(b, "Change", Kit.SMALL, Kit.DIM)
		change.TextXAlignment = Enum.TextXAlignment.Right
		place(change, w - 8 - 118, 5, if slotIsNew(s, slot) then 84 else 108, 18)
		if item then
			local p = Instance.new("Frame")
			p.Name = "Picture"
			p.BackgroundTransparency = 1
			place(p, 10, 24, w - 28, each - 4 - 24 - 42)
			p.Parent = b
			picture(p, item.id)
			place(words(b, item.name, 17, Kit.TEXT, true), 10, each - 45, w - 28, 20)
			place(words(b, item.does, Kit.SMALL, Kit.DIM), 10, each - 25, w - 28, 18)
		end
		if slotIsNew(s, slot) then
			ArmsView.badge(b, 24)
		end
		b.Activated:Connect(function()
			s.pickSlot(slot)
		end)
	end
end

local function paintList(into: GuiObject, s: State, slot: string, w: number, h: number)
	local back = Kit.button(into, "Back", "navy", UDim2.fromOffset(74, 34), UDim2.fromOffset(2, 0))
	back.Name = "Back_arms"
	back.Activated:Connect(function()
		s.pickSlot(nil)
	end)
	place(words(into, Arms.SLOT_NAMES[slot], 20, Kit.GOLD_ICON, true), 86, 4, w - 90, 26)
	local list = Arms.list(s.unit, slot)
	-- His own first, then what opens soonest.
	table.sort(list, function(a, b)
		local mine, yours = Arms.has(a, s.stars, s.owned), Arms.has(b, s.stars, s.owned)
		if mine ~= yours then
			return mine
		end
		return (a.stars or 0) < (b.stars or 0)
	end)
	local gap = 7
	local each = math.min(132, math.floor((h - 42 - gap * (#list - 1)) / #list))
	for i, item in list do
		local mine = Arms.has(item, s.stars, s.owned)
		local worn = s.worn[slot] == item.id
		local b = button(into, "Item_" .. item.id)
		place(b, 4, 42 + (i - 1) * (each + gap), w - 10, each - 2)
		Kit.stroke(b, if worn then Kit.GOLD_ICON else Kit.BRASS, if worn then 4 else 1)
		local p = Instance.new("Frame")
		p.Name = "Picture"
		p.BackgroundTransparency = 1
		place(p, 8, 24, math.floor(w * 0.42), each - 32)
		p.Parent = b
		picture(p, item.id, list)
		place(words(b, item.name, 16, Kit.TEXT, true), 9, 4, w - 120, 20)
		local x = math.floor(w * 0.42) + 16
		local lines = if #item.changes > 0 then item.changes else { { text = item.does, good = nil :: boolean? } }
		local lh = math.min(20, math.floor((each - 32) / #lines))
		local y = 24 + math.floor((each - 32 - lh * #lines) / 2)
		for _, c in lines :: { any } do
			local colour = if c.good == nil then Kit.DIM elseif c.good then GREEN else RED
			place(words(b, c.text, Kit.SMALL, colour), x, y, w - 10 - x - 6, lh)
			y += lh
		end
		local state = Kit.label(b, "", Kit.SMALL, Kit.DIM)
		state.TextXAlignment = Enum.TextXAlignment.Right
		local fresh = Arms.isNew(item, s.stars, s.owned, s.seen)
		place(state, w - 10 - 118, 5, if fresh then 88 else 110, 18)
		if worn and mine then
			state.Text = if s.saved[slot] == item.id then "In use" else "Trying"
			state.TextColor3 = Kit.GOLD_ICON
		elseif fresh then
			state.Text, state.TextColor3 = "New", Kit.TEXT
		elseif mine then
			state.Text = "Yours"
		else
			state.Text = `At {ArmsView.rankName(item.stars or 0)}`
			Kit.lock(b, 16)
		end
		if fresh then
			ArmsView.badge(b, 22)
		end
		b.Activated:Connect(function()
			s.pickItem(item)
		end)
	end
end

-- What the item tried on changes, on the right-hand parchment.
function ArmsView.effect(into: GuiObject, item: Arms.Item, w: number, h: number)
	Kit.clear(into)
	place(words(into, item.name, 17, Kit.INK, true), 0, 0, w, 20)
	local lines = if #item.changes > 0 then item.changes else { { text = item.does, good = nil :: boolean? } }
	local lh = math.min(22, math.floor((h - 20) / #lines))
	for i, c in lines :: { any } do
		local colour = if c.good == nil then Kit.INK elseif c.good then UP_INK else DOWN_INK
		place(words(into, c.text, 16, colour, c.good ~= nil), 0, 20 + (i - 1) * lh, w, lh)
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
