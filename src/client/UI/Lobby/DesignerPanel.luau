--!strict
--[[
	DesignerPanel (docs/lobby-panels.md "Regiment window"): the Regiment button and your tent open it.
	A window of its own in three parts:
	- Left, customization. A rail picks Coat, Hat, Kit, Flag or Arms ; beside it the pieces as pictures, the parts of them that take a dye, and the
	  24 dyes. One look at a time, nothing scrolls but the pieces. On a phone the pieces and the dyes take
	  turns (Pieces, Colours), so that every button is a finger's size. Arms: ArmsView; with a list of weapons open, the
	  picked one's numbers, conditions, Combine and Sell lie over the experience (ArmsView.paintCard).
	- Middle, your soldier, as big as the window allows, wearing what you pick (DesignerStage: the
	  battle's own soldier, standing in the camp). Drag to turn him. Flag shows the bearer.
	- Right, experience (Lobby/Experience): the regiment's name, the way to its next star, and its five
	  skills in stars. A star that is earned is placed on the skill picked.
	The unit types are along the top. Tapping one takes it to battle (SetUnit); a locked one shows its price.
	Tapping a locked piece puts it on and shows its price. The big button then says "Buy ...", and asks once
	more before any gold is spent; an item with a Robux product (UI/Lobby/Products) has that button beside it.
	Save stores the look, Undo goes back one change, Randomise uses owned pieces only. Leaving a unit type or
	closing the window with changes not saved asks first. The server checks every save, buy and star again.
	Sizes are design pixels: 440 to 510 tall, 880 to 1060 wide (LobbyPanels scales it to the screen).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Catalog = require(ReplicatedStorage.Shared.Config.Catalog)
local DesignerStage = require(script.Parent.DesignerStage)
local Arms = require(ReplicatedStorage.Shared.Config.Arms)
local ArmsModel = require(ReplicatedStorage.Shared.Lobby.ArmsModel)
local Packs = require(ReplicatedStorage.Shared.Config.Packs)
local StatTiers = require(ReplicatedStorage.Shared.Config.StatTiers)
local WeaponStats = require(ReplicatedStorage.Shared.Config.WeaponStats)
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
local ShopModel = require(script.Parent.ShopModel)
local GuideCard = require(script.Parent.GuideCard)
local Seen = require(ReplicatedStorage.Shared.Lobby.Seen)
local Strings = require(ReplicatedStorage.Shared.Strings)
local Products = require(script.Parent.Products)
local SoldierFactory = require(script.Parent.Parent.Parent.Controllers.SoldierFactory)

local DesignerPanel = {}

local W: any = (Strings :: any).Designer

DesignerPanel.WINDOW = table.freeze({ minHeight = 440, maxHeight = 510, minWidth = 880, maxWidth = 1060 })

local PHONE = 600 -- a screen shorter than this is a phone (as LobbyPanels)
local RAIL = 64
local CARD_H = 104
local DARK = Color3.fromRGB(12, 16, 28)
local SKY = Color3.fromRGB(126, 152, 176)

type Group = { id: string, name: string, slots: { string } }
local ARMS: Group = { id = "arms", name = "Arms", slots = {} }
local GROUPS: { Group } = {
	{ id = "coat", name = "Coat", slots = { "coat", "facings", "trousers" } },
	{ id = "hat", name = "Hat", slots = { "hat", "plume", "cord", "tartan", "tartan_2" } },
	{ id = "kit", name = "Kit", slots = { "belts", "blanket", "sash", "sash_under" } },
	{ id = "flag", name = "Flag", slots = {} },
	ARMS,
}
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
		arms = table.clone(look.arms),
		tiers = table.clone(look.tiers or {}),
	}
end

-- Are these two looks the same? (A weapon with no tier kept is a Standard one.)
local same: (any, any) -> boolean
local function sameLook(a: any, b: any): boolean
	local x, y = copy(a), copy(b)
	for _, look in { x, y } do
		for slot in look.arms do
			look.tiers[slot] = if slot == "finish" then nil else look.tiers[slot] or WeaponStats.STANDARD
		end
		for slot in look.tiers do
			if look.arms[slot] == nil then
				look.tiers[slot] = nil
			end
		end
	end
	return same(x, y)
end

same = function(a: any, b: any): boolean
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

-- The skills the window shows, in order.
local function skills(unit: string): { string }
	return Experience.stats(unit)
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
	local armed: string? = nil -- the item whose price was tapped once: the next tap pays
	local tap = 42 -- how tall a button is
	local big = false -- a phone: bigger buttons, the pieces and the dyes take turns
	local colours = false -- (on a phone) the dyes' turn
	local armsOpen: string? = nil -- the arms slot whose list is open
	local asking: string? = nil -- Combine or Sell tapped once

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
	local header = Kit.panel(root, "panelNavy", UDim2.fromOffset(100, 52))
	local left = Kit.panel(root, "panelNavy", UDim2.fromOffset(100, 100))
	local right = Kit.panel(root, "panelParchment", UDim2.fromOffset(100, 100))
	local weapon = Kit.panel(root, "panelParchment", UDim2.fromOffset(100, 100)) -- in its place, a weapon's numbers
	weapon.Name = "Weapon"
	weapon.Visible = false
	local weaponIn = box(weapon, "Inner")

	-- Header: name, unit types, gold, close.
	local title = Kit.label(header, W.Title, 24, Kit.TEXT, true)
	title.TextXAlignment = Enum.TextXAlignment.Left
	local unitButtons: { [string]: TextButton } = {}
	for _, u in Catalog.UNIT_TYPES do
		unitButtons[u] = Kit.button(header, u, "navy", UDim2.fromOffset(136, 40))
	end
	local close = Kit.button(header, "X", "navy", UDim2.fromOffset(48, 40), UDim2.new(1, -56, 0, 6))
	close.Name = "Close"
	close.Activated:Connect(panels.ask)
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
	local undo = Kit.button(left, W.Undo, "navy", UDim2.fromOffset(90, 44))
	local randomise = Kit.button(left, W.Randomise, "navy", UDim2.fromOffset(130, 44))
	local piecesTab = Kit.button(left, W.Pieces, "red", UDim2.fromOffset(72, 50)) -- (phone)
	local coloursTab = Kit.button(left, W.Colours, "navy", UDim2.fromOffset(72, 50))

	-- ── Middle: the soldier ─────────────────────────────────────────────────────────────────
	local stage = box(root, "Stage")
	Kit.stroke(stage, Kit.BRASS, 3)
	local opening = box(stage, "Opening") -- where he stands: between the name and the button
	local name = Kit.label(stage, "", 28, Color3.fromRGB(250, 214, 122), true)
	overWorld(name)
	local under = Kit.label(stage, "", 18, Kit.TEXT)
	overWorld(under)
	local hint = Kit.label(stage, W.Turn, 17, Kit.TEXT)
	overWorld(hint)
	hint.TextXAlignment = Enum.TextXAlignment.Left
	local turned = false -- he has been dragged round once: the hint has done its work
	local howto = Kit.button(stage, "?", "navy", UDim2.fromOffset(42, 42)) -- (Arms)
	howto.Name = "HowTo"
	local foot = box(stage, "Foot", DARK)
	foot.BackgroundTransparency = 0.2
	local caption = Kit.label(foot, "", Kit.SMALL, Kit.TEXT)
	local action = Kit.button(foot, W.Save, "red", UDim2.fromOffset(100, 50))
	local robux = Kit.button(foot, "", "red", UDim2.fromOffset(100, 50)) -- beside the gold, once there is a product
	robux.Name = "Robux"
	robux.Visible = false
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
	type Row = { button: TextButton, name: TextLabel, more: TextLabel, stars: { ImageLabel | TextLabel } }
	local rows: { Row } = {}
	for i = 1, math.max(#skills("Line"), #skills("Cavalry")) do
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
		local more = Kit.label(b, "", 15, Kit.INK) -- what it gives, under its name (phone)
		more.TextXAlignment = Enum.TextXAlignment.Left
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
			local stat = skills(unit)[i]
			skill[unit] = stat
			if big then
				note = (Experience.describe(unit, stat, 1)) -- (what it does: there is no room for it on the right)
			end
			refresh()
		end)
		table.insert(rows, { button = b, name = n, more = more, stars = stars })
	end
	local detail = Kit.label(right, "", 16, Kit.INK)
	detail.TextXAlignment = Enum.TextXAlignment.Left
	detail.TextYAlignment = Enum.TextYAlignment.Top
	local placeStar = Kit.button(right, "", "red", UDim2.fromOffset(100, 44))
	local earn = Kit.label(right, W.Earn, Kit.SMALL, Kit.INK)
	local test = Kit.button(right, W.Test, "navy", UDim2.fromOffset(100, 30))

	-- ── The question before changes are lost (over everything) ───────────────────────────────
	local leaving: (() -> ())? = nil -- what he was about to do
	local veil = Instance.new("TextButton") -- swallows every tap beside it
	veil.Name = "Veil"
	veil.Text = ""
	veil.AutoButtonColor = false
	veil.BackgroundColor3 = Color3.new(0, 0, 0)
	veil.BackgroundTransparency = 0.45
	veil.BorderSizePixel = 0
	veil.ZIndex = 20
	veil.Visible = false
	veil.Parent = root
	local ask = Kit.panel(root, "panelNavy", UDim2.fromOffset(440, 190))
	ask.Name = "Ask"
	ask.ZIndex = 21
	ask.Visible = false
	local askBack = box(ask, "Back", DARK)
	askBack.ZIndex = -1
	place(askBack, 3, 3, 434, 184)
	local askWords = Kit.label(ask, "", 21, Kit.TEXT, true)
	place(askWords, 24, 18, 392, 84)
	local askSave = Kit.button(ask, W.Save, "red", UDim2.fromOffset(100, 52))
	local askDrop = Kit.button(ask, W.DontSave, "navy", UDim2.fromOffset(100, 52))
	local askStay = Kit.button(ask, W.GoBack, "navy", UDim2.fromOffset(100, 52))
	local undoX, undoY = 0, 0

	-- ── What is worn ────────────────────────────────────────────────────────────────────────

	local function regiment(): Experience.Regiment
		local view = LobbyState.view()
		local all: any = if view and type(view.regiments) == "table" then view.regiments else {}
		return Experience.repair(all[unit], unit)
	end

	local function earnedStars(): number
		return (Experience.earned(regiment().xp, unit))
	end

	-- The first piece worn that isn't owned (one that can be bought before one that is earned), and how many.
	local function missing(): (any?, number)
		local ids = LookRules.missing(working, LobbyState.owned() :: any, earnedStars())
		for _, id in ids do
			local item = Catalog.get(id)
			if item and item.shop then
				return item, #ids
			end
		end
		return if ids[1] then Catalog.get(ids[1]) else nil, #ids
	end

	-- The first slot worn whose weapon he has no copy of for this regiment, and those slots.
	local function missingArms(): { string }
		return LookRules.missingArms(working, unit, LobbyState.stock())
	end

	-- Free battles left with a unit type he hasn't bought ("3 free battles"); nil when there are none.
	local function trial(u: string): string?
		local id = Catalog.UNITS[u].item
		return if id then ShopModel.trial(LobbyState.trials(), id, LobbyState.owns(id), Strings) else nil
	end

	local function isOpen(u: string): boolean
		return LookRules.unitOpen(LobbyState.owned(), u, LobbyState.allOpen()) or trial(u) ~= nil
	end

	local function unitOpen(): boolean
		return isOpen(unit)
	end

	local function dressStage()
		if open then
			DesignerStage.dress(
				working,
				unit,
				group == "flag",
				if group == "arms" and armsOpen ~= "gun" then armsOpen else nil
			)
		end
	end

	local function change(new: any)
		table.insert(history, working)
		if #history > 30 then
			table.remove(history, 1)
		end
		working = new
		note, armed, asking = nil, nil, nil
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
		if kind == "coat" then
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
		local columns = if w > 330 and not big then 4 else 3
		local tall = if big then 150 else CARD_H
		local cw = math.floor((w - 10 - (columns - 1) * 6) / columns)
		for i, id in ids do
			local item = Catalog.get(id) :: any
			local b = Instance.new("TextButton")
			b.Name = id
			b.Text = ""
			b.BackgroundColor3 = DARK
			b.BorderSizePixel = 0
			place(b, 2 + (i - 1) % columns * (cw + 6), 2 + (i - 1) // columns * (tall + 6), cw, tall)
			b.Parent = pieces
			local edge = Kit.stroke(b, Kit.BRASS, 1)
			local picture = box(b, "Picture", SKY)
			picture.Size = UDim2.new(1, 0, 0, tall - 36)
			local words = Kit.label(b, item.name, 15, Kit.TEXT, true)
			words.Size = UDim2.new(1, -4, 0, 34)
			words.Position = UDim2.new(0, 2, 1, -35)
			local price = box(b, "Price", DARK)
			price.BackgroundTransparency = 0.25
			price.Size = UDim2.new(1, 0, 0, 20)
			price.Position = UDim2.new(0, 0, 0, tall - 56)
			price.ZIndex = 3
			Kit.coin(price, 16, UDim2.fromOffset(6, 2))
			local amount = Kit.label(price, Kit.comma(item.price), 16, Kit.TEXT, true)
			amount.Size = UDim2.new(1, -28, 1, 0)
			amount.Position = UDim2.fromOffset(26, 0)
			amount.TextXAlignment = Enum.TextXAlignment.Left
			cards[id] = { button = b, edge = edge, price = price, picture = picture }
			if working.hat == id then -- open the list at the hat he wears
				pieces.CanvasPosition = Vector2.new(0, (i - 1) // columns * (tall + 6))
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
			local across = if big then 5 else 6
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
		local ph = if big then 58 else 48
		for i, item in Catalog.ofKind("pattern") do
			local shown = { pattern = item.id, colours = f.colours, emblem = "emb_none", emblemColour = 1 }
			local x, y = (i - 1) % 3 * (pw + 6) + 2, (i - 1) // 3 * (ph + 6) + 2
			flagCard(item, f.pattern == item.id, x, y, pw, ph, shown)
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
		for _, g in GROUPS do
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
		local high = chips.Size.Y.Offset
		if big and not colours then
			if group == "flag" then -- the pieces' turn: patterns or emblems
				local emblems = slot.flag == "emblem"
				for i, words in { W.Patterns, W.Emblems } do
					local on = (i == 2) == emblems
					local cw = (w - 6) / 2
					local at = UDim2.fromOffset((i - 1) * (cw + 6), 0)
					local b = Kit.button(chips, words, if on then "red" else "navy", UDim2.fromOffset(cw, high), at)
					b.Activated:Connect(function()
						slot.flag = if i == 2 then "emblem" else "field"
						refresh()
					end)
				end
			end
			return
		end
		local list = parts()
		if #list == 0 then
			local l = Kit.label(chips, W.NoKit, Kit.SMALL, Kit.DIM)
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
				UDim2.fromOffset(cw, high),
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
		local gap = if big then 2 else 4 -- (a phone: every pixel goes to the finger)
		local across = if big then 6 else 8
		local down = math.ceil(Palette.COUNT / across)
		local dw = math.floor((w - 4 - (across - 1) * gap) / across)
		local dh = math.floor((dyes.Size.Y.Offset - (down - 1) * gap) / down)
		for n = 1, Palette.COUNT do
			local b = Instance.new("TextButton")
			b.Name = `Dye{n}`
			b.Text = ""
			b.BackgroundColor3 = rgb(n)
			b.BorderSizePixel = 0
			place(b, 2 + (n - 1) % across * (dw + gap), 2 + (n - 1) // across * (dh + gap), dw, dh)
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

	-- ── Arms (Config/Arms, Lobby/Armoury), kept in the look like the rest ──────────────────
	local armsState: () -> ArmsView.State
	-- Combine or Sell: the first tap asks, the second does it (the server checks it again).
	local function armouryTap(what: string)
		local at = armsOpen
		local card = if at then ArmsModel.card(armsState().arms, at) else nil
		local say = if card then (if what == "combine" then card.combine else card.sell) else nil
		if at == nil or card == nil or say == nil then
			return
		end
		local tier = working.tiers[at] or WeaponStats.STANDARD
		local key = `{what}:{card.id}:{tier}`
		if asking == key then
			asking, note = nil, "..."
			LobbyState.armoury(what, card.id, tier)
		else
			asking, note, armed = key, say.sure, nil
		end
		refresh()
	end

	armsState = function(): ArmsView.State
		return {
			unit = unit,
			open = armsOpen,
			arms = {
				unit = unit,
				worn = working.arms,
				tiers = working.tiers,
				saved = saved.arms,
				savedTiers = saved.tiers,
				stock = LobbyState.stock(),
				reload = (StatTiers :: any)[unit].Reload[regiment().stars.Reload],
			},
			fresh = LobbyState.fresh(),
			stars = earnedStars(),
			owned = LobbyState.owned(),
			seen = LobbyState.seen(),
			tap = if big then tap else nil,
			pickSlot = function(s: string?)
				-- Leaving a list: everything in it has been seen.
				if armsOpen then
					local ids: { string } = {}
					for _, item in Arms.list(unit, armsOpen) do
						if
							LobbyState.fresh()[item.id]
							or item.slot == "finish" and Arms.hasFinish(item, earnedStars(), LobbyState.owned())
						then
							table.insert(ids, item.id)
						end
					end
					LobbyState.look(ids)
				end
				armsOpen = s
				note, armed, asking = nil, nil, nil
				refresh()
				dressStage()
			end,
			pickItem = function(id: string)
				local at = armsOpen
				local item = Arms.get(id)
				if at == nil then
					return
				end
				if
					LobbyState.fresh()[id]
					or item and at == "finish" and Arms.hasFinish(item, earnedStars(), LobbyState.owned())
				then
					LobbyState.look({ id })
				end
				local want = if item then id else nil
				if working.arms[at] ~= want then
					local new = copy(working)
					new.arms[at] = want
					-- The best of it he has; one he hasn't is shown as Standard.
					new.tiers[at] = if want and at ~= "finish"
						then ArmsModel.best(LobbyState.stock(), unit, id) or WeaponStats.STANDARD
						else nil
					change(new)
				end
				note = if item then item.does else nil
				armed, asking = nil, nil
				refresh()
			end,
			pickTier = function(tier: number)
				local at = armsOpen
				if at and working.arms[at] and (working.tiers[at] or WeaponStats.STANDARD) ~= tier then
					local new = copy(working)
					new.tiers[at] = tier
					change(new)
				end
			end,
			combine = function()
				armouryTap("combine")
			end,
			sell = function()
				armouryTap("sell")
			end,
		}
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
		for i, g in GROUPS do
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
					note, armed = nil, nil
					refresh()
					dressStage()
				end
			end)
		end
	end

	local function paintUnits()
		for u, b in unitButtons do
			local d = Catalog.UNITS[u]
			local mine = isOpen(u)
			b.Text = u
			Kit.skin(b, if u == unit then "red" else "navy")
			setLock(b, not mine and d.item ~= nil, 16)
			local pad = b:FindFirstChildOfClass("UIPadding") :: UIPadding
			pad.PaddingRight = UDim.new(0, if mine then 8 else 26)
			local lock = b:FindFirstChild("Lock")
			if lock and lock:IsA("GuiObject") then
				lock.AnchorPoint = Vector2.new(0, 0.5)
				lock.Position = UDim2.new(1, 0, 0.5, 0) -- beside the word, not on it
			end
		end
	end

	-- ── Experience ──────────────────────────────────────────────────────────────────────────
	-- What his own gun takes to load, before stars.
	local function gunSeconds(): number
		return Catalog.reloadSeconds(unit, saved.arms)
	end

	local function paintExperience()
		local reg = regiment()
		local earned, into, cost = Experience.earned(reg.xp, unit)
		local free = Experience.free(reg, unit)
		rank.Text = Experience.title(reg.xp, unit)
		count.Text = Strings.format(W.Stars, { n = earned, all = Experience.maxStars(unit) })
		fill.Size = UDim2.fromScale(if cost then into / cost else 1, 1)
		progress.Text = if cost
			then Strings.format(W.ToNext, { n = Kit.comma(into), all = Kit.comma(cost) })
			else W.AllEarned
		local stats = skills(unit)
		local picked = skill[unit] or stats[1]
		for i, row in rows do
			local stat = stats[i]
			row.button.Visible = stat ~= nil
			if stat == nil then
				continue -- (cavalry has fewer skills)
			end
			row.name.Text = stat
			if big then
				local _, now, next_ = Experience.describe(unit, stat, reg.stars[stat], gunSeconds())
				row.more.Text = if stat == picked and next_ then next_ else now
			end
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
		local does, now, next_ = Experience.describe(unit, picked, reg.stars[picked], gunSeconds())
		detail.Visible = not big
		local last = rows[#stats].button -- (the words follow the last skill)
		detail.Position = UDim2.fromOffset(16, last.Position.Y.Offset + last.Size.Y.Offset + 5)
		detail.Text = `{does}\n{now}{if next_ then "\n" .. next_ else ""}`
		local canPlace = free > 0 and reg.stars[picked] < Experience.MAX_TIER
		placeStar.Visible = canPlace
		placeStar.Text = if free > 1 then Strings.format(W.AddLeft, { n = free }) else W.Add
		earn.Text = if free > 0 then W.SkillFull elseif cost == nil then W.AllPlaced else W.FightOn
		local view = LobbyState.view()
		test.Visible = view ~= nil and view.testTools == true and not canPlace
		earn.Visible = not canPlace and not test.Visible
	end

	-- ── Everything ──────────────────────────────────────────────────────────────────────────
	local function paintAction()
		local def = Catalog.UNITS[unit]
		local item, n = missing()
		name.Text = def.name
		under.Text = Strings.format(W.Men, { n = def.men, rank = string.lower(Experience.title(regiment().xp, unit)) })
		local tries = trial(unit)
		if tries then
			under.Text ..= `, {string.lower(tries)}`
		end
		undo.Visible = #history > 0 and (group ~= "arms" or armsOpen ~= nil)
		local text, press, kind = "", W.Save, "red"
		local sold: any? = nil -- the item the button sells
		if LobbyState.view() == nil then
			text = LobbyState.REASONS.loading
		elseif not unitOpen() then
			text = Strings.format(W.Locked, { name = def.name })
			sold = Catalog.get(def.item or "")
			press = if sold then Strings.format(W.UnlockFor, { n = Kit.comma(sold.price) }) else W.LockedButton
		elseif item and item.stars then
			text = W.Earned
			press, kind = Strings.format(W.YoursAt, { rank = ArmsView.rankName(item.stars), n = item.stars }), "navy"
		elseif item then
			text = if n > 1
				then Strings.format(W.TryingMany, { n = n })
				else Strings.format(W.TryingOne, { name = item.name })
			press = Strings.format(W.BuyFor, { name = item.name, n = Kit.comma(item.price) })
			sold = item
		elseif #missingArms() > 0 then
			local at = missingArms()[1]
			local state = armsState().arms
			local card = ArmsModel.card(state, at)
			local tier = working.tiers[at] or WeaponStats.STANDARD
			local what = if card then `{WeaponStats.tierName(tier)} {string.lower(card.name)}` else ""
			text = if card and card.user
				then Strings.format(W.Taken, { unit = card.user, what = what })
				else Strings.format(W.TryingArm, { what = what })
			local cost = Packs.DIRECT[tier]
			if cost == nil then
				text = Strings.format(W.MadeOnly, { what = what })
				press = if LobbyState.restricted() then W.CombineTwo else W.SeePacks
				kind = if LobbyState.restricted() then "navy" else kind
			elseif LobbyState.restricted() then
				press = Strings.format(W.BuyIt, { n = Kit.comma(cost) })
				if armed == "arms" then
					text = Strings.format(W.Spend, { n = Kit.comma(cost) })
					press = Strings.format(W.Pay, { n = Kit.comma(cost) })
				end
			else
				press = W.SeePacks
			end
		elseif FlagRules.blocked(working.flag) then
			text = W.BadFlag
			kind = "navy"
		elseif sameLook(working, saved) then
			text = if group == "arms" then W.Carries else W.Wears
			press, kind = W.SavedButton, "navy"
		else
			text = W.NotSavedYet
		end
		if sold and armed == sold.id then
			text = Strings.format(W.Spend, { n = Kit.comma(sold.price) })
			press = Strings.format(W.Pay, { n = Kit.comma(sold.price) })
		end
		-- For sale: the gold, and Robux beside it once there is a product for it.
		local view = LobbyState.view()
		local saving = view ~= nil and view.readOnly ~= true -- (nothing is sold while his save can't be written)
		local price = if sold and saving then Products.price(sold.id) else nil
		local fw = foot.Size.X.Offset
		local tall, press_h = foot.Size.Y.Offset, action.Size.Y.Offset
		place(action, 12, tall - press_h - 6, if price then (fw - 30) / 2 else fw - 24, press_h)
		place(robux, 18 + (fw - 30) / 2, tall - press_h - 6, (fw - 30) / 2, press_h)
		robux.Visible = price ~= nil
		if price then
			robux.Text = Strings.format(W.Robux, { n = Kit.comma(price) })
		end
		hint.Visible = not turned
		caption.Text = if armed and asking == nil then text else note or text
		action.Text = press
		Kit.skin(action, kind :: any)
		gold.Text = Kit.comma(LobbyState.gold())
	end

	-- How weapons work: by itself the first time he opens Arms, then from the "?" by the man.
	local closeGuide: (() -> ())? = nil
	local function guide()
		if closeGuide then
			closeGuide()
		end
		closeGuide = GuideCard.show(root, function()
			closeGuide = nil
		end)
		LobbyState.look({ Seen.GUIDES.arms })
	end
	howto.Activated:Connect(guide)

	refresh = function()
		local w = left.Size.X.Offset - RAIL - 34
		local isFlag = group == "flag"
		paintUnits()
		paintRail()
		local isArms = group == "arms"
		local shapes = not isArms and not (big and colours) -- the pieces' turn (always, on a computer)
		pieces.Visible = shapes and not isFlag
		flags.Visible = shapes and isFlag
		arms.Visible = isArms
		howto.Visible = isArms
		dyes.Visible = not isArms and (colours or not big)
		chips.Visible = dyes.Visible or (big and shapes and isFlag)
		randomise.Visible = not isArms
		piecesTab.Visible, coloursTab.Visible = big and not isArms, big and not isArms
		Kit.skin(piecesTab, if colours then "navy" else "red")
		Kit.skin(coloursTab, if colours then "red" else "navy")
		-- (An open arms list has Undo on the line of its own Back button.)
		undo.Position = UDim2.fromOffset(
			if isArms then left.Size.X.Offset - 24 - undo.Size.X.Offset else undoX,
			if isArms then 9 else undoY
		)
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
		local numbers = isArms and armsOpen ~= nil and armsOpen ~= "finish"
		weapon.Visible, right.Visible = numbers, not numbers
		if numbers then
			ArmsView.paintCard(weaponIn, armsState(), weapon.Size.X.Offset, weapon.Size.Y.Offset)
		else
			Kit.clear(weaponIn)
		end
		paintDyes(w)
		paintExperience()
		paintAction()
		if isArms and closeGuide == nil and LobbyState.view() ~= nil and not LobbyState.seen()[Seen.GUIDES.arms] then
			guide()
		end
	end

	-- Where the "battle starts" strip goes: over his name, clear of the buttons along the top (LobbyPanels).
	local soonAt = { X = 0, Y = 0, Width = 0 }

	-- Extra width goes to the pieces and dyes first, then to him and the stars.
	-- scale: how large the window is drawn.
	local function resize(w: number, h: number, clear: number, scale: number)
		local camera = Workspace.CurrentCamera
		big = camera ~= nil and camera.ViewportSize.Y < PHONE
		tap = if big then math.clamp(math.ceil(44 / scale), 50, 60) else 42 -- a finger's 44 points on a phone
		local head = if big then tap + 6 else 52
		local body = h - head
		local taller = h - DesignerPanel.WINDOW.minHeight
		local more = w - DesignerPanel.WINDOW.minWidth
		local lw = (if big then 404 else 380) + math.floor(more * 0.45)
		local rw = 222 + math.floor(more * 0.15)
		local sw = w - lw - rw
		local far = 4000
		place(shades[1], -far, -far, far * 2 + w, far)
		place(shades[2], -far, h, far * 2 + w, far)
		place(shades[3], -far, 0, far, h)
		place(shades[4], w, 0, far, h)
		place(backs[1], 3, 3, w - 6, head - 3)
		place(backs[2], 3, head, lw - 3, h - head - 3)
		place(backs[3], w - rw, head, rw - 3, h - head - 3)
		place(header, 0, 0, w, head)
		place(left, 0, head, lw, body)
		place(right, w - rw, head, rw, body)
		place(weapon, w - rw, head, rw, body)
		place(weaponIn, 0, 0, rw, body)
		place(stage, lw, head, sw, body)
		soonAt.X, soonAt.Y, soonAt.Width = lw + 6, head + 6, sw - 12
		place(veil, -far, -far, far * 2 + w, far * 2 + h)
		place(ask, (w - 440) / 2, (h - 190) / 2, 440, 190)
		-- (Roblox's menu buttons lie over the title's place on a phone.)
		title.Visible = clear < 20
		place(title, 18, 8, 178, 36)
		local ux = if clear < 20 then 204 else math.ceil(clear) + 10
		local uw = math.min(170, math.floor((w - ux - 190) / #Catalog.UNIT_TYPES) - 6)
		for i, u in Catalog.UNIT_TYPES do
			place(unitButtons[u], ux + (i - 1) * (uw + 6), if big then 3 else 6, uw, if big then tap else 40)
		end
		place(
			close,
			w - (if big then 60 else 56),
			if big then 3 else 6,
			if big then 57 else 48,
			if big then tap else 40
		)
		-- Left.
		local px, pw = 12 + RAIL + 10, lw - RAIL - 34
		place(rail, 12, 14, RAIL, body - 28)
		place(arms, px, 12, pw, body - 24)
		randomise.Text = if big then W.Random else W.Randomise
		if big then
			-- Pieces, Colours, Undo and Random along the top; under them whichever of the two has its turn.
			local tw = math.floor((pw - 18) / 4)
			for i, b in { piecesTab, coloursTab, undo, randomise } do
				place(b, px + (i - 1) * (tw + 6), 12, tw, tap)
			end
			local below = 12 + tap + 8
			place(pieces, px, below, pw, body - below - 12)
			place(chips, px, below, pw, tap)
			place(flags, px, below + tap + 6, pw, body - below - tap - 18)
			place(dyes, px, below + tap + 6, pw, body - below - tap - 18)
		else
			place(pieces, px, 14, pw, 148 + taller)
			place(flags, px, 14, pw, 148 + taller)
			place(chips, px, 169 + taller, pw, 36)
			place(dyes, px, 211 + taller, pw, 112)
			place(undo, px, body - 54, 96, tap)
			place(randomise, px + pw - 140, body - 54, 140, tap)
		end
		undoX, undoY = undo.Position.X.Offset, undo.Position.Y.Offset
		-- Middle.
		local fh = if big then tap + 39 else 86
		place(name, 8, 8, sw - 16, 32)
		place(under, 8, 40, sw - 16, 22)
		place(opening, 6, 64, sw - 12, body - 64 - fh - 8) -- his feet stay above the buttons
		place(drag, 0, 0, sw, body - fh - 2)
		place(hint, 8, body - fh - 28, 96, 22) -- in the corner, clear of his feet
		place(
			howto,
			sw - 8 - (if big then tap else 42),
			body - fh - 8 - (if big then tap else 42),
			if big then tap else 42,
			if big then tap else 42
		)
		place(foot, 2, body - fh - 2, sw - 4, fh)
		place(caption, 8, 4, sw - 20, 26)
		place(action, 12, 32, sw - 28, if big then tap else 48)
		-- Right.
		local cw = rw - 32
		local top = if big then 5 else 12
		place(rank, 16, top, cw - 92, if big then 28 else 32)
		place(count, rw - 16 - 92, top + 6, 92, if big then 20 else 24)
		place(bar, 16, if big then 35 else 48, cw, if big then 9 else 12)
		place(progress, 16, if big then 45 else 62, cw, if big then 20 else 22)
		local first, step = 90, 30 + taller / 10
		if big then
			first, step = 67, (body - tap - 13 - 67) / 5
		end
		for i, row in rows do
			place(row.button, 10, first + (i - 1) * step, rw - 20, if big then step - 1 else 29)
			place(row.name, 6, if big then 4 else 2, cw - 108, 24)
			place(row.more, 6, 27, rw - 32, 20)
			row.more.Visible = big
			for k, star in row.stars do
				place(star, rw - 20 - 108 + (k - 1) * 21, if big then 6 else 4, 21, 21)
			end
		end
		place(detail, 16, 244 + taller / 2, cw, 88 + taller / 2) -- four lines
		place(placeStar, 14, body - tap - 12, rw - 28, tap)
		place(earn, 14, body - 50, rw - 28, 34)
		place(test, 14, body - tap - 12, rw - 28, tap)
		if open then
			refresh()
		end
	end

	-- The look the server has for a unit type (nil until his profile is here).
	local function serverLook(u: string): any?
		local view = LobbyState.view()
		local looks: any = if view and type(view.looks) == "table" then view.looks else {}
		return LookRules.clean(looks[u], u)
	end
	local loaded = false -- his profile was here when this unit type was last shown

	local function load(u: string)
		unit = u
		loaded = LobbyState.view() ~= nil
		saved = serverLook(u) or LookRules.default(u)
		working = copy(saved)
		table.clear(history)
		note, armed, armsOpen = nil, nil, nil
		refresh()
		dressStage()
	end

	-- ── Changes not saved: ask before they are lost ─────────────────────────────────────────
	local function leave(go: () -> ())
		if LobbyState.view() == nil or sameLook(working, saved) then
			go()
			return
		end
		leaving = go
		local savable = unitOpen() and missing() == nil and #missingArms() == 0 and not FlagRules.blocked(working.flag)
		askWords.Text = if savable then W.AskSave elseif FlagRules.blocked(working.flag) then W.AskFlag else W.AskTrying
		askSave.Visible = savable
		local n = if savable then 3 else 2
		local bw = (440 - 36 - (n - 1) * 8) / n
		for i, b in if savable then { askSave, askDrop, askStay } else { askDrop, askStay } do
			place(b, 18 + (i - 1) * (bw + 8), 118, bw, if big then tap else 52)
		end
		veil.Visible, ask.Visible = true, true
	end
	-- What was sent to be saved: he may go on changing things before the answer comes.
	local sent: { unit: string, look: any }? = nil
	local function save()
		sent = { unit = unit, look = copy(working) }
		LobbyState.saveLook(unit, working)
	end
	local function stay()
		leaving = nil
		veil.Visible, ask.Visible = false, false
	end
	local function goOn()
		local go = leaving
		stay()
		if go then
			go()
		end
	end
	askStay.Activated:Connect(stay)
	askDrop.Activated:Connect(function()
		working = copy(saved)
		goOn()
	end)
	askSave.Activated:Connect(function()
		askWords.Text = W.Saving
		save() -- (goes on when the server says yes: LobbyState.replied)
	end)

	for u, b in unitButtons do
		b.Activated:Connect(function()
			if u == unit then
				return
			end
			leave(function()
				load(u)
				if unitOpen() then
					LobbyState.setUnit(u)
				end
			end)
		end)
	end
	for i, b in { piecesTab, coloursTab } do
		b.Activated:Connect(function()
			colours = i == 2
			refresh()
		end)
	end
	undo.Activated:Connect(function()
		local last = table.remove(history)
		if last then
			working = last
			note, armed = nil, nil
			refresh()
			dressStage()
		end
	end)
	randomise.Activated:Connect(function()
		local new = LookRules.randomise(unit, LobbyState.owned(), function(n: number): number
			return math.random(1, math.max(1, n))
		end)
		new.arms, new.tiers = table.clone(working.arms), table.clone(working.tiers) -- (the dress and the flag only)
		change(new)
	end)
	placeStar.Activated:Connect(function()
		LobbyState.placeStar(unit, skill[unit] or skills(unit)[1])
	end)
	test.Activated:Connect(function()
		LobbyState.test("xp")
	end)
	-- The item the big button sells now: the unit type, or the first piece worn that can be bought.
	local function forSale(): any?
		if not unitOpen() then
			return Catalog.get(Catalog.UNITS[unit].item or "")
		end
		local item = missing()
		return if item and item.shop then item else nil
	end
	action.Activated:Connect(function()
		if LobbyState.view() == nil then
			return
		end
		local item = forSale()
		if item then
			if LobbyState.gold() < item.price then
				armed, note = nil, LobbyState.REASONS.gold
				refresh()
			elseif armed ~= item.id then
				armed = item.id -- the first tap only asks
				refresh()
			else
				armed = nil
				LobbyState.buy(item.id)
				caption.Text = "..."
			end
		elseif unitOpen() and missing() == nil and #missingArms() > 0 then
			local at = missingArms()[1]
			local tier = working.tiers[at] or WeaponStats.STANDARD
			if LobbyState.restricted() then
				local cost = Packs.DIRECT[tier]
				if cost == nil then
					armed, note = nil, LobbyState.REASONS.made
				elseif LobbyState.gold() < cost then
					armed, note = nil, LobbyState.REASONS.gold
				elseif armed ~= "arms" then
					armed, asking = "arms", nil
				else
					armed, note = nil, "..."
					LobbyState.armoury("buy", working.arms[at], tier)
				end
				refresh()
				return
			end
			-- To the packs. What he is only trying on isn't lost work; any other change is.
			local rest = copy(working)
			for _, k in missingArms() do
				rest.arms[k], rest.tiers[k] = saved.arms[k], saved.tiers[k]
			end
			local id = working.arms[at]
			local pack = Packs.from(id)[1]
			if sameLook(rest, saved) then
				panels.open("Shop", if pack then "packs" else nil)
			else
				leave(function()
					panels.open("Shop", "packs")
				end)
			end
		elseif missing() == nil and not FlagRules.blocked(working.flag) and not sameLook(working, saved) then
			save()
			caption.Text = W.Saving
		end
	end)
	-- Two were combined: show him what he got, and keep what is saved in step with the server's.
	local function showTier(id: any, tier: number)
		local view = LobbyState.view()
		local look = if view and type(view.looks) == "table"
			then LookRules.clean((view.looks :: any)[unit], unit)
			else nil
		if look then
			saved.arms, saved.tiers = table.clone(look.arms), table.clone(look.tiers)
		end
		if armsOpen and working.arms[armsOpen] == id then
			working = copy(working)
			working.tiers[armsOpen] = tier
		end
	end
	robux.Activated:Connect(function()
		local item = forSale()
		if item and not Products.prompt(item.id) then
			note = W.RobuxWait
			refresh()
		end
	end)
	Products.changed(function()
		if open then
			refresh()
		end
	end)
	LobbyState.changed(function(view: any)
		if not open then
			return
		end
		local clean = sameLook(working, saved)
		if not loaded and clean then -- the window was opened before his profile came
			load(if Catalog.isUnit(view.unit) then view.unit else unit)
			return
		end
		loaded = true
		-- What is saved is always the server's look (his real save can take a stand-in's place while he
		-- looks), or Save would write a default over it. Changes he has made stay on.
		local look = serverLook(unit)
		if look and not sameLook(look, saved) then
			saved = look
			if clean then
				working = copy(look)
				table.clear(history)
				dressStage()
			end
		end
		refresh()
	end)
	LobbyState.replied(function(what: string, ok: boolean, reason: string?, extra: any)
		if not open then
			return
		end
		local why = LobbyState.REASONS[reason or ""]
		if what == "look" then
			if ok then
				local was = sent
				if was and was.unit == unit then
					saved = was.look
				end
				if sameLook(working, saved) then
					table.clear(history)
					note = W.SavedNext
				end
				if leaving then
					goOn()
					return
				end
			else
				note = why or W.NotSaved
				stay()
			end
		elseif what == "armoury" then
			local e: any = if type(extra) == "table" then extra else {}
			local item = Arms.get(e.id)
			local tier = if WeaponStats.isTier(e.tier) then e.tier else WeaponStats.STANDARD
			if not ok then
				note = why or W.Failed
			elseif e.action == "combine" then
				note = Strings.format(W.Combined, { tier = WeaponStats.tierName(tier + 1) })
				showTier(e.id, tier + 1)
			elseif e.action == "sell" then
				note = Strings.format(W.Sold, { n = Kit.comma(e.gold or 0) })
			elseif item then
				note = Strings.format(W.Bought, { name = item.name })
			end
		elseif what == "buy" then
			local item = Catalog.get(extra)
			if not ok then
				note = why or W.NotBought
			elseif item then
				note = Strings.format(W.Bought, { name = item.name })
				if item.kind == "unit" then
					LobbyState.setUnit(unit)
				end
			end
		elseif what == "star" and not ok then
			note = why or W.NoStar
		else
			return
		end
		refresh()
	end)
	resize(DesignerPanel.WINDOW.minWidth, DesignerPanel.WINDOW.minHeight, 0, 1)

	return {
		show = function(arg: any?)
			if arg == "arms" then
				group = "arms"
			end
			if open and (arg == nil or arg == unit) then
				return -- (already looking at it: his changes stay)
			end
			open = true
			local view = LobbyState.view()
			DesignerStage.open(opening)
			load(if Catalog.isUnit(arg) then arg elseif view and Catalog.isUnit(view.unit) then view.unit else unit)
		end,
		hide = function()
			open = false
			dragging = nil
			stay()
			if closeGuide then
				closeGuide()
				closeGuide = nil
			end
			clearCards()
			DesignerStage.close()
		end,
		mayClose = function(): boolean
			if ask.Visible then
				stay() -- Escape again: back to the window
				return false
			end
			local now, free = true, false
			leave(function()
				if now then
					free = true -- nothing to ask about
				else
					panels.close()
				end
			end)
			now = false
			return free
		end,
		resize = resize,
		soonAt = soonAt,
	}
end

return DesignerPanel
