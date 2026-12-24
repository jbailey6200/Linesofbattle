--!strict
--[[
	DesignerPanel (docs/lobby-panels.md "Regiment window"): the Regiment button and your tent open it.
	A window of its own in three parts:
	- Left, customization. A rail picks Coat, Hat, Kit or Flag (cavalry wear a pack uniform whole:
	  Uniform and Flag); beside it the pieces as pictures, the parts of them that take a dye, and the
	  24 dyes. One look at a time, nothing scrolls but the pieces.
	- Middle, your soldier, as big as the window allows, wearing what you pick (DesignerStage: the
	  battle's own soldier, standing in the camp). Drag to turn him. Flag shows the bearer.
	- Right, experience (Lobby/Experience): the regiment's name, the way to its next star, and its five
	  skills in stars. A star that is earned is placed on the skill picked.
	The unit types are along the top. Tapping one takes it to battle (SetUnit); a locked one shows its price.
	Tapping a locked piece puts it on and shows its price; the big button then says "Buy ...", and only
	that second tap buys. Save stores the look, Undo goes back one change, Randomise uses owned pieces
	only. The server checks every save, buy and star again.
	Sizes are design pixels: 440 to 510 tall, 880 to 1060 wide (LobbyPanels scales it to the screen).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage.Shared.Config.Catalog)
local DesignerStage = require(script.Parent.DesignerStage)
local Arms = require(ReplicatedStorage.Shared.Config.Arms)
local Experience = require(ReplicatedStorage.Shared.Lobby.Experience)
local FlagRules = require(ReplicatedStorage.Shared.Looks.FlagRules)
local FlagView = require(script.Parent.FlagView)
local ArmsView = require(script.Parent.ArmsView)
local Kit = require(script.Parent.Kit)
local LobbyIcons = require(script.Parent.LobbyIcons)
local LobbyState = require(script.Parent.LobbyState)
local LookRules = require(ReplicatedStorage.Shared.Looks.LookRules)
local Palette = require(ReplicatedStorage.Shared.Config.Palette)
local Sheet = require(script.Parent.Parent.Sheet)
local SoldierFactory = require(script.Parent.Parent.Parent.Controllers.SoldierFactory)

local DesignerPanel = {}

DesignerPanel.WINDOW = table.freeze({ minHeight = 440, maxHeight = 510, minWidth = 880, maxWidth = 1060 })

local HEADER = 52
local RAIL = 64
local CARD_H = 104
local DARK = Color3.fromRGB(12, 16, 28)
local SKY = Color3.fromRGB(126, 152, 176)

type Group = { id: string, name: string, slots: { string } }
local FOOT_GROUPS: { Group } = {
	{ id = "coat", name = "Coat", slots = { "coat", "facings", "trousers" } },
	{ id = "hat", name = "Hat", slots = { "hat", "plume", "cord", "tartan", "tartan_2" } },
	{ id = "kit", name = "Kit", slots = { "belts", "blanket", "sash", "sash_under" } },
	{ id = "flag", name = "Flag", slots = {} },
}
local HORSE_GROUPS: { Group } = {
	{ id = "hat", name = "Uniform", slots = {} },
	{ id = "flag", name = "Flag", slots = {} },
}
if Arms.ON then
	local group: Group = { id = "arms", name = "Arms", slots = {} }
	table.insert(FOOT_GROUPS, group)
	table.insert(HORSE_GROUPS, group)
end
local FLAG_SLOT_NAMES = { field = "Field", second = "Second", third = "Third", emblem = "Emblem" }
local FLAG_COLOUR = { field = 1, second = 2, third = 3 }

local function rgb(n: number): Color3
	local d = Palette.get(n)
	return if d then Color3.fromRGB(d.rgb[1], d.rgb[2], d.rgb[3]) else Color3.new(1, 1, 1)
end

local function copy(look: any): any
	return {
		coat = look.coat,
		hat = look.hat,
		extras = table.clone(look.extras or {}),
		dyes = table.clone(look.dyes),
		flag = {
			pattern = look.flag.pattern,
			colours = table.clone(look.flag.colours),
			emblem = look.flag.emblem,
			emblemColour = look.flag.emblemColour,
		},
	}
end

local function same(a: any, b: any): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for k, v in a do
		if not same(v, b[k]) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end

-- The look with this piece put on (a hat or coat replaces the one worn; kit goes on, or off if it is
-- worn already, and takes off what it can't be worn with).
local function wearing(look: any, unit: string, id: string, takeOff: boolean): any
	local out = copy(look)
	local item = Catalog.get(id) :: any
	if item.kind == "hat" then
		out.hat = id
	elseif item.kind == "coat" then
		out.coat = id
	else
		local had = table.find(out.extras, id) ~= nil
		local extras = {}
		for _, e in out.extras do
			if e ~= id and (had or not Catalog.clash(e, id)) then
				table.insert(extras, e)
			end
		end
		if not (had and takeOff) then
			table.insert(extras, id)
		end
		out.extras = extras
	end
	return LookRules.clean(out, unit) or look
end

local function box(parent: Instance, name: string, colour: Color3?): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.BorderSizePixel = 0
	if colour then
		f.BackgroundColor3 = colour
	else
		f.BackgroundTransparency = 1
	end
	f.Parent = parent
	return f
end

local function place(o: GuiObject, x: number, y: number, w: number, h: number)
	o.Position = UDim2.fromOffset(x, y)
	o.Size = UDim2.fromOffset(w, h)
end

-- Words over the camp: a dark edge keeps them readable on any sky.
local function overWorld(l: TextLabel)
	local s = Instance.new("UIStroke")
	s.Color = Color3.fromRGB(20, 16, 12)
	s.Thickness = 2
	s.Transparency = 0.15
	s.Parent = l
end

local function setLock(b: GuiObject, on: boolean, px: number)
	local lock = b:FindFirstChild("Lock")
	if on and lock == nil then
		Kit.lock(b, px)
	elseif not on and lock then
		lock:Destroy()
	end
end

function DesignerPanel.build(root: Frame, panels: any): any
	local unit = "Line"
	local group = "coat"
	local slot: { [string]: string } = {} -- group -> the part of it being dyed
	local skill: { [string]: string } = {} -- unit -> the skill picked on the right
	local working: any = LookRules.default(unit)
	local saved: any = LookRules.default(unit)
	local history: { any } = {}
	local open = false
	local note: string? = nil -- the server's last answer, until the next change

	local refresh: () -> () = function() end

	-- ── The window ──────────────────────────────────────────────────────────────────────────
	-- The camp round the window is darkened; only the soldier's opening is clear.
	local shades: { Frame } = {}
	for _ = 1, 4 do
		local s = box(root, "Shade", Color3.new(0, 0, 0))
		s.BackgroundTransparency = 0.3
		s.ZIndex = -2
		table.insert(shades, s)
	end
	local backs = { box(root, "Back", DARK), box(root, "Back", DARK), box(root, "Back", DARK) }
	for _, b in backs do
		b.ZIndex = -1 -- fills the notched corners of the frames
	end
	local header = Kit.panel(root, "panelNavy", UDim2.fromOffset(100, HEADER))
	local left = Kit.panel(root, "panelNavy", UDim2.fromOffset(100, 100))
	local right = Kit.panel(root, "panelParchment", UDim2.fromOffset(100, 100))

	-- Header: name, unit types, gold, close.
	local title = Kit.label(header, "Your regiment", 24, Kit.TEXT, true)
	title.TextXAlignment = Enum.TextXAlignment.Left
	local unitButtons: { [string]: TextButton } = {}
	for _, u in Catalog.UNIT_TYPES do
		unitButtons[u] = Kit.button(header, u, "navy", UDim2.fromOffset(136, 40))
	end
	local close = Kit.button(header, "X", "navy", UDim2.fromOffset(48, 40), UDim2.new(1, -56, 0, 6))
	close.Name = "Close"
	close.Activated:Connect(panels.close)
	local gold = Kit.label(header, "0", 20, Kit.TEXT, true)
	gold.TextXAlignment = Enum.TextXAlignment.Left
	gold.Size = UDim2.fromOffset(82, 36)
	gold.Position = UDim2.new(1, -144, 0, 8)
	local coin = Kit.coin(header, 26, UDim2.new(1, -176, 0, 13))
	coin.Name = "Coin"

	-- ── Left: customization ─────────────────────────────────────────────────────────────────
	local rail = box(left, "Rail")
	local pieces = Kit.scroller(left, UDim2.fromOffset(100, 150)) -- the coats, hats or kit
	local flags = Kit.scroller(left, UDim2.fromOffset(100, 150)) -- patterns, then emblems
	local chips = box(left, "Parts")
	local dyes = box(left, "Dyes")
	local arms = box(left, "Arms")
	local undo = Kit.button(left, "Undo", "navy", UDim2.fromOffset(90, 44))
	local randomise = Kit.button(left, "Randomise", "navy", UDim2.fromOffset(130, 44))

	-- ── Middle: the soldier ─────────────────────────────────────────────────────────────────
	local stage = box(root, "Stage")
	Kit.stroke(stage, Kit.BRASS, 3)
	local opening = box(stage, "Opening") -- where he stands: between the name and the button
	local name = Kit.label(stage, "", 28, Color3.fromRGB(250, 214, 122), true)
	overWorld(name)
	local under = Kit.label(stage, "", 18, Kit.TEXT)
	overWorld(under)
	local hint = Kit.label(stage, "Drag to turn", 17, Kit.TEXT)
	overWorld(hint)
	hint.TextXAlignment = Enum.TextXAlignment.Left
	local turned = false -- he has been dragged round once: the hint has done its work
	local foot = box(stage, "Foot", DARK)
	foot.BackgroundTransparency = 0.2
	local caption = Kit.label(foot, "", Kit.SMALL, Kit.TEXT)
	local action = Kit.button(foot, "Save", "red", UDim2.fromOffset(100, 50))
	local robux = Kit.button(foot, "", "red", UDim2.fromOffset(100, 50)) -- arms for sale: Robux beside the gold
	local trial = Kit.button(foot, "Try it free for one battle", "navy", UDim2.fromOffset(100, 34))
	robux.Visible, trial.Visible = false, false
	local drag = Instance.new("TextButton") -- swallows the drag, over him and under the button
	drag.Name = "Drag"
	drag.Text = ""
	drag.AutoButtonColor = false
	drag.BackgroundTransparency = 1
	drag.Parent = stage
	local dragging: InputObject? = nil
	local lastX = 0
	drag.InputBegan:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging, lastX = input, input.Position.X
		end
	end)
	game:GetService("UserInputService").InputChanged:Connect(function(input: InputObject)
		local d = dragging
		if d == nil then
			return
		end
		local mouse = d.UserInputType == Enum.UserInputType.MouseButton1
		if input == d or (mouse and input.UserInputType == Enum.UserInputType.MouseMovement) then
			local size = stage.AbsoluteSize.X
			if size > 0 then
				DesignerStage.turn((input.Position.X - lastX) / size * math.pi * 1.5)
			end
			lastX = input.Position.X
			turned = true
			hint.Visible = false
		end
	end)
	game:GetService("UserInputService").InputEnded:Connect(function(input: InputObject)
		if input == dragging then
			dragging = nil
		end
	end)

	-- ── Right: experience ───────────────────────────────────────────────────────────────────
	local rank = Kit.label(right, "", 26, Kit.INK, true)
	rank.TextXAlignment = Enum.TextXAlignment.Left
	local count = Kit.label(right, "", Kit.SMALL, Kit.INK)
	count.TextXAlignment = Enum.TextXAlignment.Right
	local bar = box(right, "Bar", Color3.fromRGB(70, 52, 34))
	Kit.corner(bar, 6)
	local fill = box(bar, "Fill", Color3.fromRGB(196, 140, 34))
	Kit.corner(fill, 6)
	local progress = Kit.label(right, "", 16, Kit.INK)
	progress.TextXAlignment = Enum.TextXAlignment.Left
	type Row = { button: TextButton, name: TextLabel, stars: { ImageLabel | TextLabel } }
	local rows: { Row } = {}
	for i = 1, #Experience.stats("Line") do
		local b = Instance.new("TextButton")
		b.Name = `Skill{i}`
		b.Text = ""
		b.AutoButtonColor = false
		b.BorderSizePixel = 0
		b.BackgroundColor3 = Color3.fromRGB(150, 108, 44)
		b.Parent = right
		Kit.corner(b, 5)
		local n = Kit.label(b, "", 18, Kit.INK, true)
		n.TextXAlignment = Enum.TextXAlignment.Left
		local stars: { ImageLabel | TextLabel } = {}
		for _ = 1, Experience.MAX_TIER do
			if Sheet.has("star") then
				local s = Instance.new("ImageLabel")
				s.BackgroundTransparency = 1
				Sheet.cut(s, "star")
				s.Parent = b
				table.insert(stars, s)
			else
				table.insert(stars, Kit.label(b, "★", 20, Kit.INK))
			end
		end
		b.Activated:Connect(function()
			skill[unit] = Experience.stats(unit)[i]
			refresh()
		end)
		table.insert(rows, { button = b, name = n, stars = stars })
	end
	local detail = Kit.label(right, "", 16, Kit.INK)
	detail.TextXAlignment = Enum.TextXAlignment.Left
	detail.TextYAlignment = Enum.TextYAlignment.Top
	local effect = box(right, "Effect") -- in its place while an arms list is open
	local placeStar = Kit.button(right, "", "red", UDim2.fromOffset(100, 44))
	local earn = Kit.label(right, "Battles earn stars.", Kit.SMALL, Kit.INK)
	local test = Kit.button(right, "Test: +1,000", "navy", UDim2.fromOffset(100, 30))

	-- ── What is worn ────────────────────────────────────────────────────────────────────────
	local function groups(): { Group }
		return if unit == "Cavalry" then HORSE_GROUPS else FOOT_GROUPS
	end

	-- The first piece worn that isn't owned, and how many there are.
	local function missing(): (any?, number)
		local ids = LookRules.missing(working, LobbyState.owned() :: any)
		return if ids[1] then Catalog.get(ids[1]) else nil, #ids
	end

	local function dressStage()
		if open then
			DesignerStage.dress(working, unit, group == "flag")
		end
	end

	local function change(new: any)
		table.insert(history, working)
		if #history > 30 then
			table.remove(history, 1)
		end
		working = new
		note = nil
		refresh()
		dressStage()
	end

	-- ── The pieces, each a picture of him wearing it ────────────────────────────────────────
	type Card = { button: TextButton, edge: UIStroke, price: Frame, picture: Frame }
	local cards: { [string]: Card } = {}
	local cardsFor = ""
	local lent: { { rig: SoldierFactory.Rig, home: Instance? } } = {}

	local function clearCards()
		cardsFor = ""
		for _, l in lent do
			l.rig.model.Parent = l.home -- out of the picture before it is destroyed
			SoldierFactory.release(l.rig)
		end
		table.clear(lent)
		for _, c in cards do
			c.button:Destroy()
		end
		table.clear(cards)
	end

	local function portrait(card: Card, id: string)
		local view = Instance.new("ViewportFrame")
		view.Size = UDim2.fromScale(1, 1)
		view.BackgroundColor3 = SKY
		view.BorderSizePixel = 0
		view.Ambient = Color3.fromRGB(176, 172, 166)
		view.LightColor = Color3.fromRGB(255, 246, 232)
		view.LightDirection = Vector3.new(-0.5, -0.8, 1)
		view.Parent = card.picture
		local world = Instance.new("WorldModel")
		world.Parent = view
		local camera = Instance.new("Camera")
		camera.FieldOfView = 24
		camera.Parent = view
		view.CurrentCamera = camera
		local r = SoldierFactory.acquire()
		table.insert(lent, { rig = r, home = r.model.Parent })
		local look = wearing(working, unit, id, false)
		SoldierFactory.dress(
			r,
			SoldierFactory.sideLook(1),
			1,
			false,
			1,
			unit ~= "Cavalry",
			unit == "Light",
			SoldierFactory.custom(look, unit)
		)
		r.model.Parent = world
		r.model:PivotTo(CFrame.new())
		-- (he faces -Z) Hats: head and shoulders. Coats: chin to knee. Kit: the chest, a knapsack's back.
		local head = r.model:FindFirstChild("Head")
		local top = if head and head:IsA("BasePart") then head.Position.Y else 1.6
		local kind = (Catalog.get(id) :: any).kind
		local centre, distance = Vector3.new(0, top + 0.75, 0), 8.5
		if unit == "Cavalry" then
			centre, distance = Vector3.new(0, top - 0.6, 0), 16
		elseif kind == "coat" then
			centre, distance = Vector3.new(0, top - 2.1, 0), 11.5
		elseif kind == "extra" then
			centre, distance = Vector3.new(0, top - 1.5, 0), 9
		end
		local behind = id == "kit_knapsack"
		local eye = centre + CFrame.Angles(0, math.rad(if behind then 155 else -22), 0) * Vector3.new(0, 0.6, -distance)
		camera.CFrame = CFrame.lookAt(eye, centre)
	end

	local function buildCards(ids: { string }, w: number)
		local key = `{unit}:{group}:{w}`
		if key == cardsFor then
			return
		end
		clearCards()
		cardsFor = key
		pieces.CanvasPosition = Vector2.zero
		local columns = if w > 330 then 4 else 3
		local cw = math.floor((w - 10 - (columns - 1) * 6) / columns)
		for i, id in ids do
			local item = Catalog.get(id) :: any
			local b = Instance.new("TextButton")
			b.Name = id
			b.Text = ""
			b.BackgroundColor3 = DARK
			b.BorderSizePixel = 0
			place(b, 2 + (i - 1) % columns * (cw + 6), 2 + (i - 1) // columns * (CARD_H + 6), cw, CARD_H)
			b.Parent = pieces
			local edge = Kit.stroke(b, Kit.BRASS, 1)
			local picture = box(b, "Picture", SKY)
			picture.Size = UDim2.new(1, 0, 0, CARD_H - 36)
			local words = Kit.label(b, item.name, 15, Kit.TEXT, true)
			words.Size = UDim2.new(1, -4, 0, 34)
			words.Position = UDim2.new(0, 2, 1, -35)
			local price = box(b, "Price", DARK)
			price.BackgroundTransparency = 0.25
			price.Size = UDim2.new(1, 0, 0, 20)
			price.Position = UDim2.new(0, 0, 0, CARD_H - 56)
			price.ZIndex = 3
			Kit.coin(price, 16, UDim2.fromOffset(6, 2))
			local amount = Kit.label(price, Kit.comma(item.price), 16, Kit.TEXT, true)
			amount.Size = UDim2.new(1, -28, 1, 0)
			amount.Position = UDim2.fromOffset(26, 0)
			amount.TextXAlignment = Enum.TextXAlignment.Left
			cards[id] = { button = b, edge = edge, price = price, picture = picture }
			if working.hat == id then -- open the list at the hat he wears
				pieces.CanvasPosition = Vector2.new(0, (i - 1) // columns * (CARD_H + 6))
			end
			b.Activated:Connect(function()
				change(wearing(working, unit, id, true))
			end)
		end
		-- One man a frame, so opening Hats doesn't stall a phone.
		task.spawn(function()
			for _, id in ids do
				if cardsFor ~= key then
					return
				end
				local ok, why = pcall(portrait, cards[id], id)
				if not ok then
					warn("[DesignerPanel] picture:", why)
				end
				task.wait()
			end
		end)
	end

	local function paintCards()
		for id, c in cards do
			local worn = working.hat == id or working.coat == id or table.find(working.extras, id) ~= nil
			c.edge.Color = if worn then Kit.GOLD_ICON else Kit.BRASS
			c.edge.Thickness = if worn then 4 else 1
			c.price.Visible = not LobbyState.owns(id)
		end
	end

	-- ── Flag pieces ─────────────────────────────────────────────────────────────────────────
	local function flagCard(item: any, chosen: boolean, x: number, y: number, w: number, h: number, flag: any)
		local b = Instance.new("TextButton")
		b.Name = item.id
		b.Text = ""
		b.BackgroundColor3 = DARK
		b.BorderSizePixel = 0
		place(b, x, y, w, h)
		Kit.stroke(b, if chosen then Kit.GOLD_ICON else Kit.BRASS, if chosen then 4 else 1)
		b.Parent = flags
		if item.kind == "emblem" then
			-- Only the middle of the flag, so the emblem fills the card.
			b.ClipsDescendants = true
			local near = box(b, "Near")
			near.AnchorPoint = Vector2.new(0.5, 0.5)
			near.Position = UDim2.fromScale(0.5, 0.5)
			near.Size = UDim2.fromOffset(h * 1.25 * 3 / 1.95, h * 1.25)
			FlagView.draw(near, flag)
		else
			FlagView.draw(b, flag)
		end
		if not LobbyState.owns(item.id) then
			Kit.lock(b, if item.kind == "emblem" then 11 else 16)
		end
		b.Activated:Connect(function()
			local new = copy(working)
			if item.kind == "pattern" then
				new.flag.pattern = item.id
			else
				new.flag.emblem = item.id
			end
			change(new)
		end)
	end

	-- The patterns, or the emblems while the Emblem part is picked.
	local flagsFor = ""
	local function paintFlags(w: number)
		Kit.clear(flags)
		local f = working.flag
		local showing = if slot.flag == "emblem" then "emblem" else "pattern"
		if showing ~= flagsFor then
			flagsFor = showing
			flags.CanvasPosition = Vector2.zero
		end
		if showing == "emblem" then
			local across = 6
			local ew = math.floor((w - 12 - (across - 1) * 6) / across)
			for i, item in Catalog.ofKind("emblem") do
				local shown =
					{ pattern = "pat_plain", colours = f.colours, emblem = item.id, emblemColour = f.emblemColour }
				local x, y = (i - 1) % across * (ew + 6) + 2, (i - 1) // across * (ew + 6) + 2
				flagCard(item, f.emblem == item.id, x, y, ew, ew, shown)
			end
			return
		end
		local pw = math.floor((w - 4 - 2 * 6) / 3)
		for i, item in Catalog.ofKind("pattern") do
			local shown = { pattern = item.id, colours = f.colours, emblem = "emb_none", emblemColour = 1 }
			local x, y = (i - 1) % 3 * (pw + 6) + 2, (i - 1) // 3 * 54 + 2
			flagCard(item, f.pattern == item.id, x, y, pw, 48, shown)
		end
	end

	-- ── Parts that take a dye, and the dyes ─────────────────────────────────────────────────
	local function parts(): { string }
		if group == "flag" then
			local pattern = Catalog.get(working.flag.pattern)
			local n = if pattern and pattern.colours then pattern.colours else 1
			local out = { "field" }
			if n >= 2 then
				table.insert(out, "second")
			end
			if n >= 3 then
				table.insert(out, "third")
			end
			table.insert(out, "emblem")
			return out
		end
		local worn = LookRules.slots(working)
		local out = {}
		for _, g in groups() do
			if g.id == group then
				for _, s in g.slots do
					if table.find(worn, s) then
						table.insert(out, s)
					end
				end
			end
		end
		return out
	end

	local function dyeOf(s: string): number
		if group ~= "flag" then
			return working.dyes[s] or 1
		end
		return if s == "emblem" then working.flag.emblemColour else working.flag.colours[(FLAG_COLOUR :: any)[s]]
	end

	local function setDye(s: string, n: number)
		local new = copy(working)
		if group ~= "flag" then
			new.dyes[s] = n
		elseif s == "emblem" then
			new.flag.emblemColour = n
		else
			new.flag.colours[(FLAG_COLOUR :: any)[s]] = n
		end
		change(new)
	end

	local function paintDyes(w: number)
		Kit.clear(chips)
		Kit.clear(dyes)
		local list = parts()
		if #list == 0 then
			local words = if group == "kit"
				then "Put some kit on to colour it."
				else "Cavalry wear this uniform whole, in its own colours."
			local l = Kit.label(chips, words, Kit.SMALL, Kit.DIM)
			l.Size = UDim2.new(1, 0, 0, 40)
			return
		end
		if table.find(list, slot[group] or "") == nil then
			slot[group] = list[1]
		end
		local picked = slot[group]
		local cw = math.floor((w - (#list - 1) * 5) / #list)
		for i, s in list do
			local label = if group == "flag" then (FLAG_SLOT_NAMES :: any)[s] else Catalog.SLOT_NAMES[s]
			local b = Kit.button(
				chips,
				label or s,
				if s == picked then "red" else "navy",
				UDim2.fromOffset(cw, 36),
				UDim2.fromOffset((i - 1) * (cw + 5), 0)
			)
			local pad = b:FindFirstChildOfClass("UIPadding") :: UIPadding
			pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 5), UDim.new(0, 5)
			pad.PaddingBottom = UDim.new(0, 9)
			-- Its colour now, as a bar under its name.
			local now = box(b, "Now", rgb(dyeOf(s)))
			now.AnchorPoint = Vector2.new(0.5, 1)
			now.Position = UDim2.new(0.5, 0, 1, 4)
			now.Size = UDim2.new(0.8, 0, 0, 5)
			b.Activated:Connect(function()
				slot[group] = s
				refresh()
			end)
		end
		local gap = 4
		local dw = math.floor((w - 4 - 7 * gap) / 8)
		for n = 1, Palette.COUNT do
			local b = Instance.new("TextButton")
			b.Name = `Dye{n}`
			b.Text = ""
			b.BackgroundColor3 = rgb(n)
			b.BorderSizePixel = 0
			place(b, 2 + (n - 1) % 8 * (dw + gap), 2 + (n - 1) // 8 * 38, dw, 34)
			Kit.corner(b, 4)
			local chosen = dyeOf(picked) == n
			Kit.stroke(b, if chosen then Kit.TEXT else Color3.fromRGB(20, 20, 24), if chosen then 4 else 1)
			b.Parent = dyes
			if not LobbyState.owns(Palette.itemId(n)) then
				Kit.lock(b, 12)
			end
			b.Activated:Connect(function()
				setDye(picked, n)
			end)
		end
	end

	-- ── Arms (Config/Arms, hidden until Arms.ON) ────────────────────────────────────────────
	-- Unit type -> slot -> item carried, tried on or not; the open slot; what has been looked at.
	local carried: { [string]: { [string]: string } } = {}
	local armsOpen: string? = nil
	local seenArms: { [string]: boolean } = {}

	local function earnedStars(): number
		local view = LobbyState.view()
		local all: any = if view and type(view.regiments) == "table" then view.regiments else {}
		return (Experience.earned(Experience.repair(all[unit], unit).xp, unit))
	end

	-- (Until the server keeps them, what is saved is each slot's first item.)
	local function savedArms(): { [string]: string }
		local out = {}
		for _, s in Arms.slots(unit) do
			out[s] = Arms.list(unit, s)[1].id
		end
		return out
	end

	local function armsState(): ArmsView.State
		local worn = carried[unit]
		if worn == nil then
			worn = savedArms()
			carried[unit] = worn
		end
		return {
			unit = unit,
			open = armsOpen,
			worn = worn,
			saved = savedArms(),
			stars = earnedStars(),
			owned = LobbyState.owned(),
			seen = seenArms,
			pickSlot = function(s: string?)
				-- Leaving a list: everything in it has been seen.
				if armsOpen then
					for _, item in Arms.list(unit, armsOpen) do
						if Arms.has(item, earnedStars(), LobbyState.owned()) then
							seenArms[item.id] = true
						end
					end
				end
				armsOpen = s
				refresh()
			end,
			pickItem = function(item: Arms.Item)
				worn[item.slot] = item.id
				if Arms.has(item, earnedStars(), LobbyState.owned()) then
					seenArms[item.id] = true
				end
				note = nil
				refresh()
			end,
		}
	end

	local function armsChanged(): boolean
		local was = savedArms()
		for s, id in armsState().worn do
			if id ~= was[s] then
				return true
			end
		end
		return false
	end

	-- The first item carried that isn't his yet.
	local function armsMissing(): Arms.Item?
		local s = armsState()
		for _, id in s.worn do
			local item = Arms.get(id)
			if item and not Arms.has(item, s.stars, s.owned) then
				return item
			end
		end
		return nil
	end

	-- ── Rail and unit types ─────────────────────────────────────────────────────────────────
	local function railIcon(b: TextButton, id: string)
		if id == "flag" then
			local f = box(b, "Icon")
			place(f, 3, 0, 42, 28)
			FlagView.draw(f, working.flag)
		elseif id == "arms" then
			-- Two crossed blades: a white bar and a brass hilt each.
			local f = box(b, "Icon")
			place(f, 8, 0, 32, 32)
			for _, turn in { -45, 45 } do
				local blade = box(f, "Blade", Color3.fromRGB(214, 220, 230))
				blade.AnchorPoint = Vector2.new(0.5, 0.5)
				blade.Position = UDim2.fromScale(0.5, 0.5)
				blade.Size = UDim2.fromOffset(4, 38)
				blade.Rotation = turn
				local hilt = box(f, "Hilt", Kit.GOLD_ICON)
				hilt.AnchorPoint = Vector2.new(0.5, 0.5)
				hilt.Position = UDim2.fromOffset(16 - 9 * math.sign(turn), 25)
				hilt.Size = UDim2.fromOffset(11, 4)
				hilt.Rotation = turn
			end
		elseif id == "kit" then
			-- Cross-belts and their plate: the icon sheet has no kit.
			local f = box(b, "Icon")
			place(f, 8, 0, 32, 32)
			for _, turn in { -45, 45 } do
				local belt = box(f, "Belt", Color3.fromRGB(236, 232, 218))
				belt.AnchorPoint = Vector2.new(0.5, 0.5)
				belt.Position = UDim2.fromScale(0.5, 0.5)
				belt.Size = UDim2.fromOffset(38, 7)
				belt.Rotation = turn
			end
			local plate = box(f, "Plate", Kit.GOLD_ICON)
			plate.AnchorPoint = Vector2.new(0.5, 0.5)
			plate.Position = UDim2.fromScale(0.5, 0.5)
			plate.Size = UDim2.fromOffset(12, 12)
		else
			LobbyIcons.put(
				b,
				if id == "hat" then "regiment" else "coat",
				UDim2.fromOffset(34, 34),
				UDim2.fromOffset(7, -2)
			)
		end
	end

	local function paintRail()
		Kit.clear(rail)
		for i, g in groups() do
			local b = Kit.button(
				rail,
				g.name,
				if g.id == group then "red" else "navy",
				UDim2.fromOffset(RAIL, 66),
				UDim2.fromOffset(0, (i - 1) * 72)
			)
			b.TextYAlignment = Enum.TextYAlignment.Bottom
			local limit = b:FindFirstChildOfClass("UITextSizeConstraint")
			if limit then
				limit.MaxTextSize = if #g.name > 5 then 13 else 16 -- ("Uniform" was cut on a phone)
			end
			local pad = b:FindFirstChildOfClass("UIPadding") :: UIPadding
			pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 7), UDim.new(0, 6)
			-- The word takes the lower part only; the icon stands above it.
			local words = b:FindFirstChild("Words")
			if words and words:IsA("GuiObject") then
				words.Size = UDim2.new(1, 0, 0, 20)
				words.Position = UDim2.new(0, 0, 1, -20)
			end
			railIcon(b, g.id)
			if g.id == "arms" and ArmsView.anyNew(armsState()) then
				ArmsView.badge(b, 20)
			end
			b.Activated:Connect(function()
				if group ~= g.id then
					group = g.id
					refresh()
					dressStage()
				end
			end)
		end
	end

	local function paintUnits()
		for u, b in unitButtons do
			local d = Catalog.UNITS[u]
			local isOpen = LookRules.unitOpen(LobbyState.owned(), u, LobbyState.allOpen())
			b.Text = if u == "Cavalry" then u else `{u} infantry`
			Kit.skin(b, if u == unit then "red" else "navy")
			setLock(b, not isOpen and d.item ~= nil, 16)
			local pad = b:FindFirstChildOfClass("UIPadding") :: UIPadding
			pad.PaddingRight = UDim.new(0, if isOpen then 8 else 26)
			local lock = b:FindFirstChild("Lock")
			if lock and lock:IsA("GuiObject") then
				lock.AnchorPoint = Vector2.new(0, 0.5)
				lock.Position = UDim2.new(1, 0, 0.5, 0) -- beside the word, not on it
			end
		end
	end

	-- ── Experience ──────────────────────────────────────────────────────────────────────────
	local function regiment(): Experience.Regiment
		local view = LobbyState.view()
		local all: any = if view and type(view.regiments) == "table" then view.regiments else {}
		return Experience.repair(all[unit], unit)
	end

	local function paintExperience()
		local reg = regiment()
		local earned, into, cost = Experience.earned(reg.xp, unit)
		local free = Experience.free(reg, unit)
		rank.Text = Experience.title(reg.xp, unit)
		count.Text = `{earned} of {Experience.maxStars(unit)} stars`
		fill.Size = UDim2.fromScale(if cost then into / cost else 1, 1)
		progress.Text = if cost then `{Kit.comma(into)} of {Kit.comma(cost)} to the next star` else "Every star earned"
		local stats = Experience.stats(unit)
		local picked = skill[unit] or stats[1]
		for i, row in rows do
			local stat = stats[i]
			row.name.Text = stat
			row.button.BackgroundTransparency = if stat == picked then 0.6 else 1
			for k, star in row.stars do
				local lit = k <= reg.stars[stat]
				if star:IsA("ImageLabel") then
					star.ImageColor3 = if lit then Color3.new(1, 1, 1) else Color3.fromRGB(70, 56, 40)
					star.ImageTransparency = if lit then 0 else 0.55
				else
					star.TextTransparency = if lit then 0 else 0.7
				end
			end
		end
		local does, now, next_ = Experience.describe(unit, picked, reg.stars[picked])
		local item = if group == "arms" and armsOpen then Arms.get(armsState().worn[armsOpen]) else nil
		effect.Visible = item ~= nil
		detail.Visible = item == nil
		if item then
			ArmsView.effect(effect, item, detail.Size.X.Offset, detail.Size.Y.Offset)
		end
		detail.Text = `{does}\n{now}{if next_ then "\n" .. next_ else ""}`
		local canPlace = free > 0 and reg.stars[picked] < Experience.MAX_TIER
		placeStar.Visible = canPlace
		placeStar.Text = if free > 1 then `Add a star ({free} left)` else "Add a star"
		earn.Text = if free > 0
			then "This skill is full. Pick another."
			elseif cost == nil then "Every star is placed."
			else "Fight battles to earn stars."
		local view = LobbyState.view()
		test.Visible = view ~= nil and view.testTools == true and not canPlace
		earn.Visible = not canPlace and not test.Visible
	end

	-- ── Everything ──────────────────────────────────────────────────────────────────────────
	local function paintAction()
		local def = Catalog.UNITS[unit]
		local item, n = missing()
		name.Text = def.name
		under.Text = `{def.men} men, {string.lower(Experience.title(regiment().xp, unit))}`
		undo.Visible = #history > 0
		local text, press, kind = "", "Save", "red"
		local forSale: Arms.Item? = nil
		if LobbyState.view() == nil then
			text = LobbyState.REASONS.loading
		elseif not LookRules.unitOpen(LobbyState.owned(), unit, LobbyState.allOpen()) then
			local unlock = Catalog.get(def.item or "")
			text = `{def.name} is locked.`
			press = if unlock then `Unlock for {Kit.comma(unlock.price)}` else "Locked"
		elseif group == "arms" and armsMissing() then
			local a = armsMissing() :: Arms.Item
			kind = "navy"
			if a.stars then
				text = "Earned in battle, never sold."
				press = `Yours at {ArmsView.rankName(a.stars)} ({a.stars} stars)`
			else
				text = `{a.name}. Not yours yet.`
				press = `{Kit.comma(a.price or 0)} gold`
				forSale = a
			end
		elseif group == "arms" then
			if armsChanged() then
				text = "Not saved yet."
			else
				text = "Your regiment carries this."
				press, kind = "Saved", "navy"
			end
		elseif item then
			text = if n > 1 then `Trying on {n} pieces you don't own yet.` else `Trying on: {item.name}. Not yours yet.`
			press = `Buy {item.name} for {Kit.comma(item.price)}`
		elseif FlagRules.blocked(working.flag) then
			text = "That flag isn't allowed. Change a colour or a piece."
			kind = "navy"
		elseif same(working, saved) then
			text = "Your regiment wears this."
			press, kind = "Saved", "navy"
		else
			text = "Not saved yet."
		end
		-- For sale: gold and Robux side by side, and over them the free try (a finish is seen on him already).
		local fw = foot.Size.X.Offset
		local try = forSale ~= nil and forSale.slot ~= "finish"
		local tall = if try then 124 else 86
		place(foot, 2, stage.Size.Y.Offset - tall - 2, fw, tall)
		place(opening, 6, 64, fw - 8, stage.Size.Y.Offset - 64 - tall - 8) -- his feet stay above it
		place(action, 12, tall - 54, if forSale then (fw - 30) / 2 else fw - 24, 48)
		place(robux, 18 + (fw - 30) / 2, tall - 54, (fw - 30) / 2, 48)
		place(trial, 12, 32, fw - 24, 34)
		robux.Visible, trial.Visible, hint.Visible = forSale ~= nil, try, not try and not turned
		if forSale then
			robux.Text = ArmsView.robux(forSale)
		end
		caption.Text = note or text
		action.Text = press
		Kit.skin(action, kind :: any)
		gold.Text = Kit.comma(LobbyState.gold())
	end

	refresh = function()
		local w = left.Size.X.Offset - RAIL - 34
		local isFlag = group == "flag"
		paintUnits()
		paintRail()
		local isArms = group == "arms"
		pieces.Visible = not isFlag and not isArms
		flags.Visible = isFlag
		arms.Visible = isArms
		chips.Visible, dyes.Visible, randomise.Visible = not isArms, not isArms, not isArms
		if isArms then
			clearCards()
			ArmsView.paint(arms, armsState(), w, arms.Size.Y.Offset)
		elseif isFlag then
			clearCards()
			paintFlags(w)
		else
			local def = Catalog.UNITS[unit]
			buildCards(if group == "hat" then def.hats elseif group == "coat" then def.coats else def.extras, w)
			paintCards()
		end
		paintDyes(w)
		paintExperience()
		paintAction()
	end

	-- Extra width goes to the pieces and dyes first, then to him and the stars.
	local function resize(w: number, h: number, clear: number)
		local body = h - HEADER
		local taller = h - DesignerPanel.WINDOW.minHeight
		local more = w - DesignerPanel.WINDOW.minWidth
		local lw = 380 + math.floor(more * 0.45)
		local rw = 222 + math.floor(more * 0.15)
		local sw = w - lw - rw
		local far = 4000
		place(shades[1], -far, -far, far * 2 + w, far)
		place(shades[2], -far, h, far * 2 + w, far)
		place(shades[3], -far, 0, far, h)
		place(shades[4], w, 0, far, h)
		place(backs[1], 3, 3, w - 6, HEADER - 3)
		place(backs[2], 3, HEADER, lw - 3, h - HEADER - 3)
		place(backs[3], w - rw, HEADER, rw - 3, h - HEADER - 3)
		place(header, 0, 0, w, HEADER)
		place(left, 0, HEADER, lw, body)
		place(right, w - rw, HEADER, rw, body)
		place(stage, lw, HEADER, sw, body)
		-- (Roblox's menu buttons lie over the title's place on a phone.)
		title.Visible = clear < 20
		place(title, 18, 8, 178, 36)
		local ux = if clear < 20 then 204 else math.ceil(clear) + 10
		local uw = math.min(170, math.floor((w - ux - 190) / 3) - 6)
		for i, u in Catalog.UNIT_TYPES do
			place(unitButtons[u], ux + (i - 1) * (uw + 6), 6, uw, 40)
		end
		-- Left.
		local px, pw = 12 + RAIL + 10, lw - RAIL - 34
		place(rail, 12, 14, RAIL, body - 28)
		place(pieces, px, 14, pw, 148 + taller)
		place(flags, px, 14, pw, 148 + taller)
		place(chips, px, 169 + taller, pw, 36)
		place(dyes, px, 211 + taller, pw, 112)
		place(undo, px, body - 54, 96, 42)
		place(arms, px, 12, pw, body - 24)
		place(randomise, px + pw - 140, body - 54, 140, 42)
		-- Middle.
		place(name, 8, 8, sw - 16, 32)
		place(under, 8, 40, sw - 16, 22)
		place(opening, 6, 64, sw - 12, body - 64 - 94)
		place(drag, 0, 0, sw, body - 88)
		place(hint, 8, body - 114, 96, 22) -- in the corner, clear of his feet
		place(foot, 2, body - 88, sw - 4, 86)
		place(caption, 8, 4, sw - 20, 26)
		place(action, 12, 32, sw - 28, 48)
		-- Right.
		local cw = rw - 32
		place(rank, 16, 12, cw - 92, 32)
		place(count, rw - 16 - 92, 18, 92, 24)
		place(bar, 16, 48, cw, 12)
		place(progress, 16, 62, cw, 22)
		for i, row in rows do
			place(row.button, 10, 90 + (i - 1) * (30 + taller / 10), rw - 20, 29)
			place(row.name, 6, 2, cw - 108, 24)
			for k, star in row.stars do
				place(star, rw - 20 - 108 + (k - 1) * 21, 4, 21, 21)
			end
		end
		place(detail, 16, 244 + taller / 2, cw, 88 + taller / 2) -- four lines, readable on a phone
		effect.Position, effect.Size = detail.Position, detail.Size
		place(placeStar, 14, body - 54, rw - 28, 42)
		place(earn, 14, body - 50, rw - 28, 34)
		place(test, 14, body - 54, rw - 28, 42)
		if open then
			refresh()
		end
	end

	local function load(u: string)
		unit = u
		local view = LobbyState.view()
		local looks: any = if view and type(view.looks) == "table" then view.looks else {}
		saved = LookRules.clean(looks[u], u) or LookRules.default(u)
		working = copy(saved)
		table.clear(history)
		note = nil
		if u == "Cavalry" and group ~= "flag" then
			group = "hat"
		end
		refresh()
		dressStage()
	end

	for u, b in unitButtons do
		b.Activated:Connect(function()
			load(u)
			if LookRules.unitOpen(LobbyState.owned(), u, LobbyState.allOpen()) then
				LobbyState.setUnit(u)
			end
		end)
	end
	undo.Activated:Connect(function()
		local last = table.remove(history)
		if last then
			working = last
			note = nil
			refresh()
			dressStage()
		end
	end)
	randomise.Activated:Connect(function()
		change(LookRules.randomise(unit, LobbyState.owned(), function(n: number): number
			return math.random(1, math.max(1, n))
		end))
	end)
	placeStar.Activated:Connect(function()
		LobbyState.placeStar(unit, skill[unit] or Experience.stats(unit)[1])
	end)
	test.Activated:Connect(function()
		LobbyState.test("xp")
	end)
	action.Activated:Connect(function()
		local def = Catalog.UNITS[unit]
		local item = missing()
		if not LookRules.unitOpen(LobbyState.owned(), unit, LobbyState.allOpen()) then
			if def.item then
				LobbyState.buy(def.item)
				caption.Text = "..."
			end
		elseif group == "arms" then
			return -- (buying and saving arms come with Arms.ON)
		elseif item then
			LobbyState.buy(item.id) -- the second tap: this is the buy
			caption.Text = "..."
		elseif not FlagRules.blocked(working.flag) and not same(working, saved) then
			LobbyState.saveLook(unit, working)
			caption.Text = "Saving..."
		end
	end)
	LobbyState.changed(function(_view: any)
		if open then
			refresh()
		end
	end)
	LobbyState.replied(function(what: string, ok: boolean, reason: string?, extra: any)
		if not open then
			return
		end
		local why = LobbyState.REASONS[reason or ""]
		if what == "look" then
			if ok then
				saved = copy(working)
				table.clear(history)
				note = "Saved. Your regiment wears it next battle."
			else
				note = why or "Not saved."
			end
		elseif what == "buy" then
			local item = Catalog.get(extra)
			if not ok then
				note = why or "Not bought."
			elseif item then
				note = `Bought {item.name}.`
				if item.kind == "unit" then
					LobbyState.setUnit(unit)
				end
			end
		elseif what == "star" and not ok then
			note = why or "No star placed."
		else
			return
		end
		refresh()
	end)
	resize(DesignerPanel.WINDOW.minWidth, DesignerPanel.WINDOW.minHeight, 0)

	return {
		show = function(arg: any?)
			open = true
			local view = LobbyState.view()
			DesignerStage.open(opening)
			load(if Catalog.isUnit(arg) then arg elseif view and Catalog.isUnit(view.unit) then view.unit else unit)
		end,
		hide = function()
			open = false
			dragging = nil
			clearCards()
			DesignerStage.close()
		end,
		resize = resize,
	}
end

return DesignerPanel
