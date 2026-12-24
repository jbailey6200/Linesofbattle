--!strict
--[[
	ArmsView: the regiment window's Arms tab (docs/lobby-panels.md "Arms"). First one big holder a slot, with
	what is carried now; a tap opens that slot's list, the regiment's own items first. A red "!" stands on a
	holder with something new in it, and on the new item in the list, until the list has been looked at.
	Everything here is a look: nothing says what it does in battle, because it does nothing (Config/Arms).
	It draws and reports taps; DesignerPanel keeps what is worn, seen and tried on.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arms = require(ReplicatedStorage.Shared.Config.Arms)
local ArmsKit = require(script.Parent.Parent.Parent.Render.ArmsKit)
local Experience = require(ReplicatedStorage.Shared.Config.Experience)
local Kit = require(script.Parent.Kit)
local Meshes = require(ReplicatedStorage.Shared.Config.ArmsKit)

local ArmsView = {}

export type State = {
	unit: string,
	open: string?, -- the slot whose list is open
	worn: { [string]: string }, -- slot -> item id, tried on or saved
	saved: { [string]: string }, -- slot -> item id the regiment really carries
	stars: number,
	owned: { [string]: boolean },
	seen: { [string]: boolean },
	big: boolean, -- a phone: the Back button is a finger's size
	pickSlot: (string?) -> (),
	pickItem: (Arms.Item) -> (),
}

local DARK = Color3.fromRGB(12, 16, 28)
local LENS = 10 -- degrees: long and narrow, so a weapon looks flat like a drawing
local NEW = Color3.fromRGB(200, 38, 34)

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

-- The item itself, side on, the very mesh the men carry (Render/ArmsKit). beside: the list it stands in, drawn
-- so that a long musket looks longer than a short one; without it the item fills its frame.
local function picture(parent: GuiObject, id: string, finish: string?, beside: { Arms.Item }?)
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
	for _, item in beside or {} do
		wide = math.max(wide, Meshes.items[item.id].size.Z)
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
		if Arms.isNew(item, s.stars, s.seen) then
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
		local fresh = slotIsNew(s, slot)
		local b = button(into, "Slot_" .. slot)
		place(b, 3, (i - 1) * (each + gap) + 3, w - 8, each - 4)
		Kit.stroke(b, Kit.BRASS, 2)
		place(words(b, string.upper(Arms.SLOT_NAMES[slot]), Kit.SMALL, Kit.GOLD_ICON, true), 10, 5, 110, 18)
		local change = Kit.label(b, "Change", Kit.SMALL, Kit.DIM)
		change.TextXAlignment = Enum.TextXAlignment.Right
		place(change, w - 8 - 118, 5, if fresh then 84 else 108, 18)
		if item then
			local p = Instance.new("Frame")
			p.Name = "Picture"
			p.BackgroundTransparency = 1
			place(p, 10, 24, w - 28, each - 4 - 24 - 42)
			p.Parent = b
			if slot == "finish" then
				picture(p, s.worn.musket or s.worn.blade, item.id)
			else
				picture(p, item.id, s.worn.finish)
			end
			place(words(b, item.name, 17, Kit.TEXT, true), 10, each - 45, w - 28, 20)
			place(words(b, item.does, Kit.SMALL, Kit.DIM), 10, each - 25, w - 28, 18)
		end
		if fresh then
			ArmsView.badge(b, 24)
		end
		b.Activated:Connect(function()
			s.pickSlot(slot)
		end)
	end
end

local function paintList(into: GuiObject, s: State, slot: string, w: number, h: number)
	local top = if s.big then 54 else 42
	local bw = if s.big then 90 else 74
	local back = Kit.button(into, "Back", "navy", UDim2.fromOffset(bw, top - 6), UDim2.fromOffset(2, 0))
	back.Name = "Back_arms"
	back.Activated:Connect(function()
		s.pickSlot(nil)
	end)
	place(words(into, Arms.SLOT_NAMES[slot], 20, Kit.GOLD_ICON, true), bw + 12, (top - 32) / 2, w - bw - 16, 26)
	local list = Arms.list(s.unit, slot)
	-- His own first (his first weapon before all), then what opens soonest.
	local rank: { [string]: number } = {}
	for i, item in list do
		rank[item.id] = (if Arms.has(item, s.stars, s.owned) then 0 else 1e6 + (item.stars or 0) * 1000) + i
	end
	table.sort(list, function(a, b)
		return rank[a.id] < rank[b.id]
	end)
	-- Two across, never more than four rows: the whole list is seen at once.
	local gap = 7
	local rows = math.ceil(#list / 2)
	local cw = math.floor((w - 10 - gap) / 2)
	local ch = math.min(110, math.floor((h - top - gap * (rows - 1)) / rows))
	for i, item in list do
		local mine = Arms.has(item, s.stars, s.owned)
		local worn = s.worn[slot] == item.id
		local fresh = Arms.isNew(item, s.stars, s.seen)
		local b = button(into, "Item_" .. item.id)
		place(b, 4 + ((i - 1) % 2) * (cw + gap), top + math.floor((i - 1) / 2) * (ch + gap), cw, ch - 2)
		Kit.stroke(b, if worn then Kit.GOLD_ICON else Kit.BRASS, if worn then 4 else 1)
		place(words(b, item.name, 16, Kit.TEXT, true), 8, 3, cw - 14, 20)
		local p = Instance.new("Frame")
		p.Name = "Picture"
		p.BackgroundTransparency = 1
		place(p, 7, 23, cw - 14, ch - 2 - 23 - 21)
		p.Parent = b
		if slot == "finish" then
			picture(p, s.worn.musket or s.worn.blade, item.id) -- the same weapon in each
		else
			picture(p, item.id, s.worn.finish, list)
		end
		local state = words(b, "", Kit.SMALL, if worn then Kit.GOLD_ICON else Kit.DIM)
		place(state, 8, ch - 22, cw - 34, 18)
		if worn then
			state.Text = if s.saved[slot] == item.id then "In use" else "Trying"
		elseif fresh then
			state.Text = "New"
		elseif mine then
			state.Text = "Yours"
		elseif item.stars then
			state.Text = `At {ArmsView.rankName(item.stars)}`
		else
			state.Text = `{Kit.comma(item.price or 0)} gold`
		end
		if not mine then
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

function ArmsView.paint(into: GuiObject, s: State, w: number, h: number)
	Kit.clear(into)
	if s.open then
		paintList(into, s, s.open, w, h)
	else
		paintSlots(into, s, w, h)
	end
end

return ArmsView
