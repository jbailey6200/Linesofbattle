--!strict
--[[
	CampController (docs/lobby-design.md "The screen", docs/pics/lobby/*-phone.jpg): the field camp's
	screen and the camp's boards and prompts. Only while the server runs the camp (Workspace LobbyOn).
	- The top strip, top centre: the time plate; during a battle a bar and the score of each side
	  beside it, mode and map and players a side under it; in camp the vote cards under it (one vote,
	  changeable, until 10 s left), or during a battle one big red Play button (not in the last 2
	  minutes: then the time to the next battle). For the first 10 s of the countdown, the last
	  battle's result: who won, your regiment's kills.
	- Top right: gold (the Player attribute Gold, when saving gives one), then the four labelled
	  buttons Regiment, Shop, Reward, Top kills, only when the panels exist
	  (UI/Lobby/LobbyPanels: open(name), and has(name) if it can say). No dead buttons.
	- On the field during a battle: a small "Leave battle" under the map (a second tap to be sure).
	- In the world: the battle board (SurfaceGui), the vote on the map table (tap a card), and
	  prompts: the gate (Play), your tent, the quartermaster, the pay chest and the kills board
	  (their panels, only when they exist).
	- Everything is drawn from Workspace and Player attributes, four times a second: no remote
	  traffic but the player's own presses (the Lobby remote: "play", "leave", "vote", "busy").
	Nothing here covers Roblox's top-left menu, the move stick or the jump button.
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local Lobby = require(ReplicatedStorage.Shared.Config.Lobby)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Strings = require(ReplicatedStorage.Shared.Strings)
local BrassLayout = require(script.Parent.Parent.UI.BrassLayout)
local Sheet = require(script.Parent.Parent.UI.Sheet)
local Theme = require(script.Parent.Parent.UI.Theme)
local LobbyIcons = require(script.Parent.Parent.UI.Lobby.LobbyIcons)

local CampController = {}

local FONT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local CREAM = Color3.fromHex("EFE6D0")
local INK = Color3.fromHex("3A2412")
local NAVY = Color3.fromHex("1C2433")
local GOLD = Color3.fromHex("E2B84E")
local PANELS = { "Regiment", "Shop", "Reward", "TopKills" }
local PROMPTS: { [string]: string } = { -- camp part -> panel
	YourTent = "Regiment",
	Quartermaster = "Shop",
	PayChest = "Reward",
	KillsBoard = "TopKills",
}
local L: any = Strings.Lobby

local remote: RemoteEvent? = nil
local panels: any = nil
local gui: ScreenGui? = nil
local fieldGui: ScreenGui? = nil
local designing = false -- the designer window is open: its big man stands where the vote cards would be
type Parts = {
	root: Frame,
	clock: TextLabel,
	clockBack: GuiObject,
	bars: { { frame: Frame, fill: Frame, words: TextLabel } },
	under: TextLabel,
	cards: { { button: ImageButton, title: TextLabel, sub: TextLabel, count: TextLabel, stroke: UIStroke, id: number } },
	play: ImageButton,
	playWords: TextLabel,
	result: Frame,
	resultTitle: TextLabel,
	resultLines: TextLabel,
	gold: Frame,
	goldWords: TextLabel,
	buttons: { [string]: GuiObject },
}
local parts: Parts? = nil
local leave: { button: ImageButton, words: TextLabel, sureUntil: number }? = nil
local board: TextLabel? = nil
local tableCards: { { button: TextButton, id: number } } = {}
local gatePrompt: ProximityPrompt? = nil
local shape = ""

local Lighting = game:GetService("Lighting")
local warmth: ColorCorrectionEffect? = nil
local campSky: boolean? = nil
local fieldLight: { [string]: any }? = nil

local function attr(name: string): any
	return Workspace:GetAttribute(name)
end

local function num(name: string): number
	local v = attr(name)
	return if type(v) == "number" then v else 0
end

local function clock(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

local function touch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
		or Workspace:GetAttribute("DevTouchLayout") == true
end

local function hasPanel(name: string): boolean
	if panels == nil or type(panels.open) ~= "function" then
		return false
	end
	if type(panels.has) == "function" then
		local ok, yes = pcall(panels.has, name)
		return ok and yes == true
	end
	return true
end

local function openPanel(name: string)
	if hasPanel(name) then
		local ok, err = pcall(panels.open, name)
		if not ok then
			warn(`[CampController] LobbyPanels.open({name}) failed: {err}`)
		end
	end
end

local function send(action: string, arg: any?)
	if remote then
		remote:FireServer(action, arg)
	end
end

-- ── Drawing ──────────────────────────────────────────────────────────────────────────────────

local function label(parent: Instance, size: number, color: Color3?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.FontFace = FONT
	l.TextSize = size
	l.TextColor3 = color or CREAM
	l.Text = ""
	l.Size = UDim2.fromScale(1, 1)
	l.Parent = parent
	return l
end

local function edge(l: TextLabel)
	local s = Instance.new("UIStroke")
	s.Color = Color3.fromHex("15100C")
	s.Thickness = 1.5
	s.Transparency = 0.2
	s.Parent = l
end

local function box(o: GuiObject, x: number, y: number, w: number, h: number)
	o.Position = UDim2.fromOffset(math.round(x), math.round(y))
	o.Size = UDim2.fromOffset(math.round(w), math.round(h))
end

-- A frame from the sheet (or a plain framed box without it).
local function skin(o: ImageLabel | ImageButton, name: string, corner: number, plain: Color3)
	if Sheet.has(name) then
		Sheet.slice(o, name, corner)
	else
		o.BackgroundColor3 = plain
		o.BackgroundTransparency = 0.05
		local s = Instance.new("UIStroke")
		s.Color = Theme.Belt.Brass
		s.Thickness = 2
		s.Parent = o
	end
end

-- The four panel icons, from plain frames (no uploads): a flag, coins, a gift, a cup.
local SHEET_ICON = { Regiment = "regiment", Shop = "shop", Reward = "reward", TopKills = "kills" }

local function icon(parent: GuiObject, name: string)
	if SHEET_ICON[name] and LobbyIcons.put(parent, SHEET_ICON[name]) then
		return -- the icon sheet's picture
	end
	local function bit(x: number, y: number, w: number, h: number, round: boolean?)
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.BackgroundColor3 = CREAM
		f.Position = UDim2.fromScale(x, y)
		f.Size = UDim2.fromScale(w, h)
		if round then
			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(0.5, 0)
			c.Parent = f
		end
		f.Parent = parent
	end
	if name == "Regiment" then
		bit(0.36, 0.1, 0.06, 0.8)
		bit(0.42, 0.1, 0.3, 0.32)
	elseif name == "Shop" then
		bit(0.2, 0.55, 0.45, 0.18, true)
		bit(0.28, 0.35, 0.45, 0.18, true)
		bit(0.5, 0.62, 0.35, 0.18, true)
	elseif name == "Reward" then
		bit(0.2, 0.4, 0.6, 0.5)
		bit(0.15, 0.28, 0.7, 0.14)
		local tie = Instance.new("Frame")
		tie.BorderSizePixel = 0
		tie.BackgroundColor3 = NAVY
		tie.Position = UDim2.fromScale(0.46, 0.28)
		tie.Size = UDim2.fromScale(0.08, 0.62)
		tie.Parent = parent
	else
		bit(0.25, 0.1, 0.5, 0.42, true)
		bit(0.46, 0.5, 0.08, 0.25)
		bit(0.3, 0.75, 0.4, 0.12)
	end
end

local function build(root: Frame, w: number, h: number)
	root:ClearAllChildren()
	local t = touch()
	local k = if t then math.clamp(h / 390, 0.85, 1.6) else math.clamp(h / 560, 0.9, 1.8)
	local cx = w / 2
	local top = 4 * k
	-- The time plate.
	local clockBack = Instance.new("ImageLabel")
	clockBack.Name = "Clock"
	clockBack.BackgroundTransparency = 1
	if Sheet.has("clock") then
		Sheet.cut(clockBack, "clock")
	else
		skin(clockBack, "panelNavy", 8, NAVY)
	end
	box(clockBack, cx - 52 * k, top, 104 * k, 44 * k)
	clockBack.ZIndex = 3
	clockBack.Parent = root
	local time = label(clockBack, 24 * k)
	time.ZIndex = 4
	-- A bar and the score of each side beside it (battle only).
	local bars = {}
	for side = 1, 2 do
		local frame = Instance.new("Frame")
		frame.Name = `Side{side}`
		frame.BackgroundTransparency = 1
		local bw = math.min(130 * k, (w / 2 - 60 * k) * 0.5)
		box(frame, if side == 1 then cx - 58 * k - bw else cx + 58 * k, top + 2 * k, bw, 34 * k)
		frame.Parent = root
		local words = label(frame, 17 * k)
		words.Size = UDim2.new(1, 0, 0, 20 * k)
		words.TextXAlignment = if side == 1 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right
		edge(words)
		local back = Instance.new("Frame")
		back.BorderSizePixel = 0
		back.BackgroundColor3 = Color3.fromHex("2A2622")
		back.Position = UDim2.new(0, 0, 0, 22 * k)
		back.Size = UDim2.new(1, 0, 0, 8 * k)
		back.Parent = frame
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = back
		local fill = Instance.new("Frame")
		fill.BorderSizePixel = 0
		fill.BackgroundColor3 = if side == 1 then Color3.fromHex("C8433B") else Color3.fromHex("4A6FB5")
		fill.AnchorPoint = Vector2.new(if side == 1 then 1 else 0, 0)
		fill.Position = UDim2.fromScale(if side == 1 then 1 else 0, 0)
		fill.Size = UDim2.fromScale(0, 1)
		fill.Parent = back
		c:Clone().Parent = fill
		table.insert(bars, { frame = frame, fill = fill, words = words })
	end
	-- Mode and map (battle), the vote's line (camp).
	local underHolder = Instance.new("Frame")
	underHolder.BackgroundTransparency = 1
	box(underHolder, cx - 220 * k, top + 46 * k, 440 * k, 22 * k)
	underHolder.Parent = root
	local under = label(underHolder, 16 * k)
	edge(under)
	-- The vote cards.
	local cards = {}
	local n = #Lobby.choices
	local cw, gap = 138 * k, 8 * k
	local x0 = cx - (n * cw + (n - 1) * gap) / 2
	for i, c in Lobby.choices do
		local b = Instance.new("ImageButton")
		b.Name = `Vote{c.id}`
		b.AutoButtonColor = true
		skin(b, "panelNavy", 10 * k, NAVY)
		box(b, x0 + (i - 1) * (cw + gap), top + 72 * k, cw, 50 * k)
		b.Parent = root
		local stroke = Instance.new("UIStroke")
		stroke.Color = GOLD
		stroke.Thickness = 2
		stroke.Enabled = false
		stroke.Parent = b
		local title = label(b, 15 * k)
		box(title, 10 * k, 6 * k, cw - 44 * k, 20 * k)
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextScaled = false -- one size for every card (Dec 23 look check: scaled titles differed)
		title.TextTruncate = Enum.TextTruncate.AtEnd
		title.Text = L.Modes[c.mode] or c.mode
		local sub = label(b, 13 * k, Color3.fromHex("B9B2A2"))
		box(sub, 10 * k, 26 * k, cw - 44 * k, 18 * k)
		sub.TextXAlignment = Enum.TextXAlignment.Left
		sub.Text = L.Maps[c.map] or c.map
		local count = label(b, 22 * k)
		box(count, cw - 36 * k, 0, 28 * k, 50 * k)
		b.Activated:Connect(function()
			send("vote", c.id)
		end)
		table.insert(cards, { button = b, title = title, sub = sub, count = count, stroke = stroke, id = c.id })
	end
	-- Play.
	local play = Instance.new("ImageButton")
	play.Name = "Play"
	skin(play, "buttonRed", 14 * k, Color3.fromHex("97302B"))
	box(play, cx - 112 * k, top + 72 * k, 224 * k, 54 * k)
	play.Parent = root
	local playWords = label(play, 30 * k)
	playWords.Text = L.Play
	edge(playWords)
	play.Activated:Connect(function()
		send("play")
	end)
	-- The last battle's result (first 10 s of the countdown), under the cards.
	local result = Instance.new("ImageLabel")
	result.Name = "Result"
	skin(result, "panelParchment", 12 * k, Color3.fromHex("E8DCB8"))
	box(result, cx - 130 * k, top + 130 * k, 260 * k, 74 * k)
	result.Parent = root
	local resultTitle = label(result, 22 * k, INK)
	box(resultTitle, 0, 6 * k, 260 * k, 28 * k)
	local resultLines = label(result, 14 * k, INK)
	box(resultLines, 8 * k, 34 * k, 244 * k, 36 * k)
	resultLines.TextWrapped = true
	-- Top right: gold, then the panel buttons in a 2 x 2 block.
	local bw, bh, bg = 80 * k, 58 * k, 6 * k
	local right = w - 8 * k
	local gold = Instance.new("ImageLabel")
	gold.Name = "Gold"
	skin(gold, "panelNavy", 10 * k, NAVY)
	box(gold, right - 2 * bw - bg, top, 2 * bw + bg, 36 * k)
	gold.Parent = root
	if not LobbyIcons.put(gold, "coin", UDim2.fromOffset(26 * k, 26 * k), UDim2.fromOffset(9 * k, 5 * k)) then
		local coin = Instance.new("Frame")
		coin.BorderSizePixel = 0
		coin.BackgroundColor3 = GOLD
		box(coin, 12 * k, 8 * k, 20 * k, 20 * k)
		local cc = Instance.new("UICorner")
		cc.CornerRadius = UDim.new(0.5, 0)
		cc.Parent = coin
		coin.Parent = gold
	end
	local goldWords = label(gold, 20 * k)
	box(goldWords, 38 * k, 0, 2 * bw + bg - 46 * k, 36 * k)
	goldWords.TextXAlignment = Enum.TextXAlignment.Right
	local buttons: { [string]: GuiObject } = {}
	local shown = {}
	for _, name in PANELS do
		if hasPanel(name) then
			table.insert(shown, name)
		end
	end
	for i, name in shown do
		local col, row = (i - 1) % 2, (i - 1) // 2
		local b = Instance.new("ImageButton")
		b.Name = name
		skin(b, "panelNavy", 10 * k, NAVY)
		box(b, right - (2 - col) * bw - (1 - col) * bg, top + 42 * k + row * (bh + bg), bw, bh)
		b.Parent = root
		local pic = Instance.new("Frame")
		pic.BackgroundTransparency = 1
		if LobbyIcons.has(SHEET_ICON[name] or "") then
			box(pic, bw / 2 - 17 * k, 2 * k, 34 * k, 34 * k) -- about 60% of the button (icons-preview.jpg)
		else
			box(pic, bw / 2 - 14 * k, 6 * k, 28 * k, 28 * k)
		end
		pic.Parent = b
		icon(pic, name)
		local words = label(b, 13 * k)
		box(words, 6 * k, 34 * k, bw - 12 * k, 20 * k) -- clear of the frame's gold edge
		words.TextScaled = true
		words.Text = L.Panels[name]
		b.Activated:Connect(function()
			openPanel(name)
		end)
		buttons[name] = b
	end
	parts = {
		root = root,
		clock = time,
		clockBack = clockBack,
		bars = bars,
		under = under,
		cards = cards,
		play = play,
		playWords = playWords,
		result = result,
		resultTitle = resultTitle,
		resultLines = resultLines,
		gold = gold,
		goldWords = goldWords,
		buttons = buttons,
	} :: any
end

-- The small Leave button under the battle map (BrassLayout's map, top right).
local function buildLeave(root: Frame, w: number, h: number)
	root:ClearAllChildren()
	local l = BrassLayout.new(w, h, touch(), BrassLayout.PLATES)
	local m = l.map
	local b = Instance.new("ImageButton")
	b.Name = "Leave"
	skin(b, "buttonNavy", 8, NAVY)
	local bh = math.max(30, m.h * 0.26)
	box(b, m.x, m.y + m.h + 6, m.w, bh)
	b.Parent = root
	local words = label(b, math.max(12, bh * 0.42))
	words.TextScaled = true
	words.Text = L.Leave
	local c = Instance.new("UITextSizeConstraint")
	c.MaxTextSize = math.max(12, bh * 0.45)
	c.Parent = words
	local it = { button = b, words = words, sureUntil = 0 }
	b.Activated:Connect(function()
		if os.clock() < it.sureUntil then
			it.sureUntil = 0
			send("leave")
		else
			it.sureUntil = os.clock() + 3
		end
	end)
	leave = it
end

-- ── Every quarter second ─────────────────────────────────────────────────────────────────────

local function humans(): { number }
	local n = { 0, 0 }
	for id = 1, Lobby.regimentsPerSide * 2 do
		if type(attr(`Owner{id}`)) == "number" then
			local side = if id % 2 == 1 then 1 else 2
			n[side] += 1
		end
	end
	return n
end

local function modeAndMap(): string
	local mode, map = attr("MatchMode"), attr("MatchMap")
	return Strings.format(L.ModeAt, {
		mode = L.Modes[mode] or tostring(mode or ""),
		map = L.Maps[map] or tostring(map or ""),
	})
end

local function score(): (number, number, number)
	if attr("MatchMode") == "Standard" then
		local full = math.max(num("TicketsFull"), 1)
		return num("Tickets1"), num("Tickets2"), full
	end
	local goal = math.max(num("PointsToWin"), 1)
	return num("Points1"), num("Points2"), goal
end

local function resultWords(): (string, string)
	local me = Players.LocalPlayer
	local winner = num("MatchWinner")
	local side = me:GetAttribute("BattleSide")
	local title = if winner == 0
		then L.Draw
		elseif side == winner then L.YouWon
		elseif type(side) == "number" then L.YouLost
		else Strings.format(L.Won, { side = L.Sides[winner] or "" })
	local lines = {}
	if type(side) == "number" and winner ~= 0 then
		table.insert(lines, Strings.format(L.Won, { side = L.Sides[winner] or "" }))
	end
	local kills = me:GetAttribute("BattleKills")
	if type(kills) == "number" then
		table.insert(lines, Strings.format(L.YourKills, { n = kills }))
	end
	return title, table.concat(lines, "\n")
end

local function update()
	local p = parts
	local g = gui
	if p == nil or g == nil then
		return
	end
	local me = Players.LocalPlayer
	local state = attr("MatchState")
	local now = Workspace:GetServerTimeNow()
	local left = num("MatchEndsAt") - now
	local onField = me:GetAttribute("RegimentId") ~= nil
	local battle = state == "Battle"
	g.Enabled = not onField and not designing
	-- A warmer, softer light in camp (the field keeps the battle's grey day; Dec 23 look check).
	local w = warmth
	if w == nil then
		local made = Instance.new("ColorCorrectionEffect")
		made.Name = "CampWarmth"
		made.TintColor = Color3.fromRGB(255, 236, 214)
		made.Brightness = 0.04
		made.Contrast = 0.06
		made.Saturation = 0.12
		made.Parent = Lighting
		warmth, w = made, made
	end
	(w :: ColorCorrectionEffect).Enabled = not onField
	-- Late afternoon in camp (countdown-pc.jpg): the sun low and warm, a golden haze; the field keeps
	-- the battle's own day (each client changes only its own Lighting).
	if campSky ~= not onField then
		campSky = not onField
		local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
		if fieldLight == nil then
			fieldLight = {
				ClockTime = Lighting.ClockTime,
				Ambient = Lighting.Ambient,
				OutdoorAmbient = Lighting.OutdoorAmbient,
				ColorShift_Top = Lighting.ColorShift_Top,
				atmoColor = atmo and atmo.Color,
				atmoDecay = atmo and atmo.Decay,
				atmoHaze = atmo and atmo.Haze,
			}
		end
		local f = fieldLight :: any
		if campSky then
			Lighting.ClockTime = 16.8
			Lighting.Ambient = Color3.fromRGB(120, 96, 78)
			Lighting.OutdoorAmbient = Color3.fromRGB(176, 140, 108)
			Lighting.ColorShift_Top = Color3.fromRGB(255, 200, 140)
			if atmo then
				atmo.Color = Color3.fromRGB(236, 196, 150)
				atmo.Decay = Color3.fromRGB(214, 150, 96)
				atmo.Haze = 1.6
			end
		else
			Lighting.ClockTime = f.ClockTime
			Lighting.Ambient = f.Ambient
			Lighting.OutdoorAmbient = f.OutdoorAmbient
			Lighting.ColorShift_Top = f.ColorShift_Top
			if atmo and f.atmoColor then
				atmo.Color, atmo.Decay, atmo.Haze = f.atmoColor, f.atmoDecay, f.atmoHaze
			end
		end
	end
	if fieldGui then
		fieldGui.Enabled = onField and battle
	end
	local l = leave
	if l then
		l.words.Text = if os.clock() < l.sureUntil then L.LeaveSure else L.Leave
	end
	local h = humans()
	-- Left this battle a moment ago: Play opens again after the respawn time (LobbyService).
	local again = me:GetAttribute("PlayAgainAt")
	local wait = if battle and type(again) == "number" then again - now else 0
	local inTime = battle and left > Lobby.lastPlaySeconds
	local playOpen = inTime and wait <= 0
	local room = h[1] < Lobby.maxPerSide or h[2] < Lobby.maxPerSide
	if gatePrompt then
		gatePrompt.Enabled = playOpen and room and not onField
	end
	if not g.Enabled then
		return
	end
	p.clock.Text = clock(if attr("MatchWaiting") == true then 0 else left)
	-- Sides.
	local a, b, full = score()
	for side, bar in p.bars do
		bar.frame.Visible = battle
		local v = if side == 1 then a else b
		bar.words.Text = Strings.format(L.Score, { side = L.Sides[side], points = math.floor(v) })
		bar.fill.Size = UDim2.fromScale(math.clamp(v / full, 0, 1), 1)
	end
	-- The line under the plate.
	if battle then
		local players = Strings.format(L.Players, { a = h[1], b = h[2] })
		if playOpen then
			p.under.Text = `{modeAndMap()} · {players}`
		elseif inTime then
			p.under.Text = Strings.format(L.PlayAgain, { time = clock(wait) })
		else
			p.under.Text = Strings.format(L.NoPlay, { time = clock(left + Lobby.campSeconds) })
		end
	elseif attr("MatchWaiting") == true then
		p.under.Text = L.Waiting
	else
		p.under.Text = if attr("VoteOpen") == true then L.Vote else L.NextBattle
	end
	-- The vote cards, or Play.
	local mine = me:GetAttribute("Vote")
	local voting = state == "Camp" and attr("MatchWaiting") ~= true
	for _, c in p.cards do
		c.button.Visible = voting
		c.button.Active = attr("VoteOpen") == true
		c.count.Text = tostring(num(`Vote{c.id}`))
		c.stroke.Enabled = mine == c.id
	end
	p.play.Visible = playOpen and room
	-- The result, for the first 10 s back in camp.
	local showResult = state == "Camp" and now < num("MatchResultsUntil") and attr("MatchWinner") ~= nil
	p.result.Visible = showResult
	if showResult then
		local title, lines = resultWords()
		p.resultTitle.Text = title
		p.resultLines.Text = lines
	end
	-- Gold, once saving gives one.
	local gold = me:GetAttribute("Gold")
	p.gold.Visible = type(gold) == "number"
	if type(gold) == "number" then
		p.goldWords.Text = Strings.format(L.Gold, { n = string.format("%d", gold) })
	end
	-- The battle board and the vote at the map table.
	local bl = board
	if bl then
		if battle then
			bl.Text = Strings.format(L.BoardBattle, {
				mode = L.Modes[attr("MatchMode")] or "",
				map = L.Maps[attr("MatchMap")] or "",
				time = clock(left),
				left = Strings.format(L.Score, { side = L.Sides[1], points = math.floor(a) }),
				right = Strings.format(L.Score, { side = L.Sides[2], points = math.floor(b) }),
				a = h[1],
				b = h[2],
			})
		else
			bl.Text = Strings.format(L.BoardCamp, {
				time = clock(if attr("MatchWaiting") == true then 0 else left),
				n = #Players:GetPlayers() - h[1] - h[2],
				max = Lobby.maxPlayers,
			})
		end
	end
	for _, c in tableCards do
		local choice: any = nil
		for _, ch in Lobby.choices do
			if ch.id == c.id then
				choice = ch
			end
		end
		c.button.Text = `{L.Modes[choice.mode]} · {L.Maps[choice.map]}   {num(`Vote{c.id}`)}`
		c.button.BackgroundColor3 = if mine == c.id then Color3.fromHex("2B4476") else NAVY
	end
end

-- ── The camp in the world ────────────────────────────────────────────────────────────────────

local function surface(part: BasePart, face: Enum.NormalId): (SurfaceGui, Frame)
	local s = Instance.new("SurfaceGui")
	s.Name = `{part.Name}Gui`
	s.Adornee = part
	s.Face = face
	s.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	s.PixelsPerStud = 40
	s.LightInfluence = 0.6
	s.ResetOnSpawn = false
	s.ClipsDescendants = true
	local root = Instance.new("Frame")
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Parent = s
	s.Parent = part -- on the board itself (a PlayerGui one didn't draw on it in the Dec 23 look check)
	return s, root
end

local function prompt(part: BasePart, action: string, object: string): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = object
	p.MaxActivationDistance = 12
	p.RequiresLineOfSight = false
	p.Parent = part
	return p
end

-- A named part of the camp (its groups share some names with their parts: look for the part).
local function findPart(camp: Instance, name: string): BasePart?
	for _, d in camp:GetDescendants() do
		if d.Name == name and d:IsA("BasePart") then
			return d
		end
	end
	return nil
end

local function dressCamp(camp: Instance)
	local battleBoard = findPart(camp, "BattleBoard")
	if battleBoard and battleBoard:IsA("BasePart") then
		local _, root = surface(battleBoard, Enum.NormalId.Front)
		local title = label(root, 60, INK)
		title.Size = UDim2.fromScale(1, 0.24)
		title.Text = L.BoardTitle
		local body = label(root, 34, INK)
		body.Position = UDim2.fromScale(0.06, 0.25)
		body.Size = UDim2.fromScale(0.88, 0.72)
		body.TextXAlignment = Enum.TextXAlignment.Left
		body.TextYAlignment = Enum.TextYAlignment.Top
		body.TextWrapped = true
		board = body
	end
	-- The most-kills board: this week and all time, from the same rolls as the Top kills panel.
	local killsBoard = findPart(camp, "KillsBoard")
	local okState, LobbyState = pcall(require, script.Parent.Parent.UI.Lobby.LobbyState)
	if killsBoard and killsBoard:IsA("BasePart") and okState then
		local _, root = surface(killsBoard, Enum.NormalId.Front)
		local title = label(root, 54, INK)
		title.Size = UDim2.fromScale(1, 0.2)
		title.Text = "MOST KILLS"
		local cols: { TextLabel } = {}
		for i, head in { "This week", "All time" } do
			local h = label(root, 30, INK)
			h.Position = UDim2.fromScale(0.05 + (i - 1) * 0.47, 0.2)
			h.Size = UDim2.fromScale(0.43, 0.12)
			h.TextXAlignment = Enum.TextXAlignment.Left
			h.Text = head
			local body = label(root, 26, INK)
			body.Position = UDim2.fromScale(0.05 + (i - 1) * 0.47, 0.33)
			body.Size = UDim2.fromScale(0.43, 0.64)
			body.TextXAlignment = Enum.TextXAlignment.Left
			body.TextYAlignment = Enum.TextYAlignment.Top
			body.Text = "No battles fought yet"
			cols[i] = body
		end
		local function lines(list: any): string
			local out = {}
			for i, row in (list and list.top) or {} do
				if i > 5 then
					break
				end
				table.insert(out, `{i}  {row.name}  {row.kills}`)
			end
			return if #out == 0 then "No battles fought yet" else table.concat(out, "\n")
		end
		LobbyState.board(function(v: any)
			cols[1].Text = lines(v and v.week)
			cols[2].Text = lines(v and v.allTime)
		end)
		task.spawn(function()
			while killsBoard.Parent do
				pcall(LobbyState.fetchBoard)
				task.wait(120)
			end
		end)
	end
	-- The vote at the map table: its cards on the map, tap one to vote.
	local mapPart = findPart(camp, "Map")
	if mapPart and mapPart:IsA("BasePart") then
		local _, root = surface(mapPart, Enum.NormalId.Top)
		local list = Instance.new("UIListLayout")
		list.Padding = UDim.new(0, 8)
		list.HorizontalAlignment = Enum.HorizontalAlignment.Center
		list.VerticalAlignment = Enum.VerticalAlignment.Center
		list.Parent = root
		local heading = label(root, 34, INK)
		heading.Size = UDim2.new(1, 0, 0, 40)
		heading.Text = L.VoteBoard
		for _, c in Lobby.choices do
			local b = Instance.new("TextButton")
			b.Size = UDim2.new(0.9, 0, 0, 44)
			b.BackgroundColor3 = NAVY
			b.TextColor3 = CREAM
			b.FontFace = FONT
			b.TextSize = 26
			b.Parent = root
			b.Activated:Connect(function()
				send("vote", c.id)
			end)
			table.insert(tableCards, { button = b, id = c.id })
		end
	end
	-- Prompts: the gate, and the panels' places when the panels exist.
	local gate = findPart(camp, "Gate")
	if gate and gate:IsA("BasePart") then
		local p = prompt(gate, L.Play, L.Gate)
		p.MaxActivationDistance = 16
		p.Enabled = false
		p:SetAttribute("LobbyAction", "play")
		gatePrompt = p
	end
	for partName, panel in PROMPTS do
		local part = findPart(camp, partName)
		if part and part:IsA("BasePart") and hasPanel(panel) then
			local p = prompt(part, L.Panels[panel], L.Prompts[panel])
			p:SetAttribute("LobbyPanel", panel)
		end
	end
	ProximityPromptService.PromptTriggered:Connect(function(p: ProximityPrompt, who: Player)
		if who ~= Players.LocalPlayer then
			return
		end
		local panel = p:GetAttribute("LobbyPanel")
		if type(panel) == "string" then
			openPanel(panel)
		elseif p:GetAttribute("LobbyAction") == "play" then
			send("play")
		end
	end)
end

local function findPanels()
	local ui = script.Parent.Parent:FindFirstChild("UI")
	local folder = ui and ui:FindFirstChild("Lobby")
	local module = folder and folder:FindFirstChild("LobbyPanels")
	if module and module:IsA("ModuleScript") then
		local ok, got = pcall(function(): any
			return (require :: any)(module)
		end)
		if ok and type(got) == "table" then
			panels = got
			-- A panel open at the march out keeps its player in camp (he can press Play later).
			if type(got.onChanged) == "function" then
				pcall(got.onChanged, function(open: string?)
					designing = open == "Regiment"
					update()
					send("busy", open ~= nil)
				end)
			end
		elseif not ok then
			warn(`[CampController] LobbyPanels did not load: {got}`)
		end
	end
end

function CampController.init(_controllers: { [string]: any }) end

function CampController.start()
	task.spawn(function()
		-- The server says the camp is on (it sets LobbyOn at start); the place's attributes say it may be.
		if not Lobby.onFor(Workspace:GetAttribute("GameMode"), Workspace:GetAttribute("Lobby")) then
			return
		end
		if Workspace:GetAttribute("LobbyOn") ~= true then
			Workspace:GetAttributeChangedSignal("LobbyOn"):Wait()
		end
		remote = Remotes.event("Lobby")
		findPanels()
		local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui", 10)
		local function screen(name: string, order: number): (ScreenGui, Frame)
			local s = Instance.new("ScreenGui")
			s.Name = name
			s.ResetOnSpawn = false
			s.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
			s.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
			s.DisplayOrder = order
			local root = Instance.new("Frame")
			root.Name = "Root"
			root.BackgroundTransparency = 1
			root.Size = UDim2.fromScale(1, 1)
			root.Parent = s
			s.Parent = playerGui
			return s, root
		end
		local strip, root = screen("LobbyStrip", 12)
		local field, fieldRoot = screen("LobbyField", 12)
		field.Enabled = false
		gui, fieldGui = strip, field
		local function again()
			local size = root.AbsoluteSize
			local key = `{size.X}x{size.Y}:{touch()}`
			if size.X < 10 or key == shape then
				return
			end
			shape = key
			build(root, size.X, size.Y)
			buildLeave(fieldRoot, size.X, size.Y)
		end
		root:GetPropertyChangedSignal("AbsoluteSize"):Connect(again)
		UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(again)
		again()
		local camp = Workspace:WaitForChild("Camp", 30)
		if camp then
			dressCamp(camp)
		end
		local elapsed = 0
		RunService.Heartbeat:Connect(function(dt: number)
			elapsed += dt
			if elapsed >= 0.25 then
				elapsed = 0
				update()
			end
		end)
	end)
end

return CampController
