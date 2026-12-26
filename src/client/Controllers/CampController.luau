--!strict
--[[
	CampController (docs/lobby-design.md "The screen", docs/pics/lobby/*-phone.jpg): the field camp's
	screen and the camp's boards and prompts. Only while the server runs the camp (Workspace LobbyOn).
	- What is where is UI/CampLayout. Top centre: the time plate; during a battle a bar and the score of
	  each side beside it, mode and map and players a side under it; in camp the vote cards with each
	  mode's rule (one vote, changeable, until 10 s left) and "March now" with who else wants to (alone,
	  it marches at once), or during a battle one big red Play button (not in the last 2 minutes: then
	  the time to the next battle).
	- After a battle the results card (UI/ResultsCard) stands in front of it all. A player who wasn't in
	  that battle sees who won in a small note for the first 10 s.
	- Top right: gold (the Player attribute Gold, when saving gives one), then the four labelled
	  buttons Regiment ("Star ready" on it while a star waits to be placed), Shop, Reward, Top kills, only
	  when the panels exist (UI/Lobby/LobbyPanels: open(name), has(name)); then Settings, and Invite
	  where Roblox allows inviting friends. No dead buttons.
	- While his save hasn't loaded, a notice low in the middle says so.
	- On the field during a battle: a small "Leave battle" under the map (a second tap to be sure: a
	  bot takes over).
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
local SocialService = game:GetService("SocialService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local Current = require(ReplicatedStorage.Shared.Maps.Current)
local Lobby = require(ReplicatedStorage.Shared.Config.Lobby)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Strings = require(ReplicatedStorage.Shared.Strings)
local BrassLayout = require(script.Parent.Parent.UI.BrassLayout)
local CampLayout = require(script.Parent.Parent.UI.CampLayout)
local Experience = require(ReplicatedStorage.Shared.Lobby.Experience)
local LobbyState = require(script.Parent.Parent.UI.Lobby.LobbyState)
local ResultsCard = require(script.Parent.Parent.UI.ResultsCard)
local SideColors = require(script.Parent.Parent.UI.SideColors)
local TimeWords = require(script.Parent.Parent.UI.TimeWords)
local UiSound = require(script.Parent.Parent.Sound.UiSound)
local Sheet = require(script.Parent.Parent.UI.Sheet)
local Theme = require(script.Parent.Parent.UI.Theme)
local Kit = require(script.Parent.Parent.UI.Lobby.Kit)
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
	cards: {
		{
			button: ImageButton,
			title: TextLabel,
			sub: TextLabel,
			rule: TextLabel,
			count: TextLabel,
			stroke: UIStroke,
		}
	},
	play: ImageButton,
	playWords: TextLabel,
	march: ImageButton,
	marchWords: TextLabel,
	star: GuiObject?,
	notice: GuiObject,
	noticeWords: TextLabel,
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
local tableCards: { TextButton } = {}
local gatePrompt: ProximityPrompt? = nil
local shape = ""
local canInvite = false -- Roblox lets this player invite friends (asked once)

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

local clock = TimeWords.clock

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

local function put(o: GuiObject, r: CampLayout.Rect)
	box(o, r.x, r.y, r.w, r.h)
end

-- A framed button with one line of words.
local function wordButton(
	root: Frame,
	name: string,
	frame: string,
	r: CampLayout.Rect,
	size: number,
	words: string,
	press: () -> ()
): (ImageButton, TextLabel)
	local b = Instance.new("ImageButton")
	b.Name = name
	skin(b, frame, math.min(14, r.h * 0.24), if frame == "buttonRed" then Color3.fromHex("97302B") else NAVY)
	put(b, r)
	b.Parent = root
	local l = label(b, size)
	l.Name = "Words"
	l.Position = UDim2.fromScale(0.07, 0.12)
	l.Size = UDim2.fromScale(0.86, 0.76)
	l.TextScaled = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = math.round(size)
	limit.Parent = l
	l.Text = words
	b.Activated:Connect(function()
		press()
	end)
	return b, l
end

local function invite()
	UiSound.play("click")
	task.spawn(function()
		pcall(function()
			SocialService:PromptGameInvite(Players.LocalPlayer)
		end)
	end)
end

-- The i-th choice this camp may vote for (the server's VoteOffer: ids of Config/Lobby.choices).
local function offered(i: number): any
	local list = Workspace:GetAttribute("VoteOffer")
	local id = if type(list) == "string" then tonumber(string.split(list, ",")[i]) else nil
	for _, c in Lobby.choices do
		if c.id == id then
			return c
		end
	end
	return nil
end

local function build(root: Frame, w: number, h: number)
	root:ClearAllChildren()
	local t = touch()
	local shown = {}
	for _, name in PANELS do
		if hasPanel(name) then
			table.insert(shown, name)
		end
	end
	local at = CampLayout.new(w, h, t, Lobby.offers, #shown, canInvite)
	local k = at.k
	-- The time plate.
	local clockBack = Instance.new("ImageLabel")
	clockBack.Name = "Clock"
	clockBack.BackgroundTransparency = 1
	if Sheet.has("clock") then
		Sheet.cut(clockBack, "clock")
	else
		skin(clockBack, "panelNavy", 8, NAVY)
	end
	put(clockBack, at.clock)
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
		put(frame, at.bars[side])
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
		fill.BackgroundColor3 = SideColors.get("bar", side)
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
	put(underHolder, at.under)
	underHolder.Parent = root
	local under = label(underHolder, 16 * k)
	under.TextScaled = true
	local underLimit = Instance.new("UITextSizeConstraint")
	underLimit.MaxTextSize = math.round(16 * k)
	underLimit.Parent = under
	edge(under)
	-- The vote cards: the mode, the map, the votes.
	local cards = {}
	for i = 1, Lobby.offers do
		local r = at.cards[i]
		local b = Instance.new("ImageButton")
		b.Name = `Vote{i}`
		b.AutoButtonColor = true
		skin(b, "panelNavy", 10 * k, NAVY)
		put(b, r)
		b.Parent = root
		local stroke = Instance.new("UIStroke")
		stroke.Color = GOLD
		stroke.Thickness = 2
		stroke.Enabled = false
		stroke.Parent = b
		local textW = r.w - 44 * k -- the votes have the rest
		local title = label(b, 15 * k)
		box(title, 11 * k, 8 * k, textW, 20 * k)
		local sub = label(b, math.max(12 * k, 12), Color3.fromHex("CFC7B5"))
		box(sub, 11 * k, 28 * k, textW, 18 * k)
		local rule = label(b, math.max(12 * k, 12), CREAM) -- how this battle is won
		box(rule, 11 * k, r.h - 27 * k, r.w - 20 * k, 18 * k)
		for _, l in { title, sub, rule } do
			l.TextXAlignment = Enum.TextXAlignment.Left
			local most = Instance.new("UITextSizeConstraint") -- a narrow card's words get smaller, never cut
			most.MaxTextSize = math.round(l.TextSize)
			most.Parent = l
			l.TextScaled = true
			l.TextWrapped = false
		end
		local count = label(b, 22 * k)
		box(count, r.w - 34 * k, 6 * k, 26 * k, r.h - 34 * k)
		b.Activated:Connect(function()
			local c = offered(i)
			if c then
				UiSound.play("click")
				send("vote", c.id)
			end
		end)
		table.insert(cards, { button = b, title = title, sub = sub, rule = rule, count = count, stroke = stroke })
	end
	-- Play.
	local play, playWords = wordButton(root, "Play", "buttonRed", at.play, 30 * k, L.Play, function()
		UiSound.play("confirm")
		send("play")
	end)
	edge(playWords)
	-- March now: a second press takes it back.
	local march, marchWords = wordButton(root, "March", "buttonRed", at.march, 19 * k, L.March, function()
		UiSound.play("confirm")
		send("march", Players.LocalPlayer:GetAttribute("WantsMarch") ~= true)
	end)
	-- Who won, for a player who wasn't in it.
	local result = Instance.new("ImageLabel")
	result.Name = "Result"
	skin(result, "panelParchment", 12 * k, Color3.fromHex("E8DCB8"))
	put(result, at.result)
	result.Parent = root
	local resultTitle = label(result, 19 * k, INK)
	box(resultTitle, 0, 7 * k, at.result.w, 24 * k)
	local resultLines = label(result, 14 * k, INK)
	box(resultLines, 8 * k, 31 * k, at.result.w - 16 * k, 20 * k)
	-- Top right: gold, then the panel buttons in a 2 x 2 block.
	local gold = Instance.new("ImageLabel")
	gold.Name = "Gold"
	skin(gold, "panelNavy", 10 * k, NAVY)
	put(gold, at.gold)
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
	box(goldWords, 38 * k, 0, at.gold.w - 48 * k, 36 * k)
	goldWords.TextXAlignment = Enum.TextXAlignment.Right
	local buttons: { [string]: GuiObject } = {}
	local star: GuiObject? = nil
	for i, name in shown do
		local r = at.panels[i]
		local b = Instance.new("ImageButton")
		b.Name = name
		skin(b, "panelNavy", 10 * k, NAVY)
		put(b, r)
		b.Parent = root
		local pic = Instance.new("Frame")
		pic.BackgroundTransparency = 1
		if LobbyIcons.has(SHEET_ICON[name] or "") then
			box(pic, r.w / 2 - 17 * k, 2 * k, 34 * k, 34 * k) -- about 60% of the button (icons-preview.jpg)
		else
			box(pic, r.w / 2 - 14 * k, 6 * k, 28 * k, 28 * k)
		end
		pic.Parent = b
		icon(pic, name)
		local words = label(b, 13 * k)
		box(words, 6 * k, 34 * k, r.w - 12 * k, 20 * k) -- clear of the frame's gold edge
		words.TextScaled = true
		local most = Instance.new("UITextSizeConstraint")
		most.MaxTextSize = math.round(14 * k)
		most.Parent = words
		words.Text = L.Panels[name]
		b.Activated:Connect(function()
			openPanel(name)
		end)
		buttons[name] = b
		if name == "Regiment" then
			-- "Star ready": a gold tab over the button's foot, so the button's name gives way to it.
			local tab = Instance.new("Frame")
			tab.Name = "StarReady"
			tab.BorderSizePixel = 0
			tab.BackgroundColor3 = GOLD
			tab.ZIndex = 5
			box(tab, 4 * k, r.h - 23 * k, r.w - 8 * k, 19 * k)
			local round = Instance.new("UICorner")
			round.CornerRadius = UDim.new(0, math.round(4 * k))
			round.Parent = tab
			local tw = label(tab, 12 * k, INK)
			tw.TextScaled = true
			tw.Position = UDim2.fromScale(0.05, 0.08)
			tw.Size = UDim2.fromScale(0.9, 0.84)
			tw.Text = L.StarReady
			tab.Visible = false
			tab.Parent = b
			star = tab
		end
	end
	wordButton(root, "Settings", "buttonNavy", at.settings, 14 * k, L.Settings, function()
		openPanel("Settings")
	end)
	if at.invite then
		wordButton(root, "Invite", "buttonNavy", at.invite, 14 * k, L.Invite, invite)
	end
	-- His save didn't load.
	local notice = Instance.new("ImageLabel")
	notice.Name = "Notice"
	skin(notice, "panelParchment", 12 * k, Color3.fromHex("E8DCB8"))
	put(notice, at.notice)
	notice.Visible = false
	notice.Parent = root
	local noticeWords = label(notice, 14 * k, INK)
	box(noticeWords, 14 * k, 7 * k, at.notice.w - 28 * k, at.notice.h - 14 * k)
	noticeWords.TextWrapped = true
	parts = {
		root = root,
		clock = time,
		clockBack = clockBack,
		bars = bars,
		under = under,
		cards = cards,
		play = play,
		playWords = playWords,
		march = march,
		marchWords = marchWords,
		star = star,
		notice = notice,
		noticeWords = noticeWords,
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
	local bh = if touch() then 44 else math.max(34, m.h * 0.26)
	box(b, m.x, m.y + m.h + 6, m.w, bh)
	b.Parent = root
	local words = label(b, math.max(12, bh * 0.42))
	words.TextScaled = true
	words.TextWrapped = true
	words.Position = UDim2.fromScale(0.08, 0.1)
	words.Size = UDim2.fromScale(0.84, 0.8)
	words.Text = L.Leave
	local c = Instance.new("UITextSizeConstraint")
	c.MaxTextSize = math.round(math.max(12, bh * 0.4))
	c.Parent = words
	local it = { button = b, words = words, sureUntil = 0 }
	b.Activated:Connect(function()
		if os.clock() < it.sureUntil then
			it.sureUntil = 0
			UiSound.play("confirm")
			send("leave")
		else
			it.sureUntil = os.clock() + 4
			UiSound.play("click")
		end
		words.Text = if os.clock() < it.sureUntil then L.LeaveSure else L.Leave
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

-- For a player who wasn't in the last battle: who won it.
local function resultWords(): (string, string)
	local winner = num("MatchWinner")
	return if winner == 0 then L.Draw else Strings.format(L.Won, { side = SideColors.name(winner, Strings) }),
		modeAndMap()
end

-- A star earned and not placed yet, on any regiment he has.
local function starWaits(): boolean
	local view = LobbyState.view()
	local regs = if view then view.regiments else nil
	if type(regs) ~= "table" or LobbyState.readOnly() then
		return false
	end
	for unit, reg in regs do
		local ok, n = pcall(Experience.free, reg, unit)
		if ok and n > 0 then
			return true
		end
	end
	return false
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
	g.Enabled = not onField and not designing and not ResultsCard.isOpen()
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
		local clouds = Workspace.Terrain:FindFirstChildOfClass("Clouds")
		if fieldLight == nil then
			fieldLight = {
				ClockTime = Lighting.ClockTime,
				Ambient = Lighting.Ambient,
				OutdoorAmbient = Lighting.OutdoorAmbient,
				ColorShift_Top = Lighting.ColorShift_Top,
				atmoColor = atmo and atmo.Color,
				atmoDecay = atmo and atmo.Decay,
				atmoHaze = atmo and atmo.Haze,
				atmoDensity = atmo and atmo.Density,
				clouds = clouds and clouds.Cover,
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
				atmo.Density = f.atmoDensity
			end
			if clouds and f.clouds then
				clouds.Cover = f.clouds
			end
		else
			-- The battlefield's own light and weather (its THEME), or the plain day.
			local theme: any = Current.THEME or {}
			local haze: any = theme.haze or {}
			Lighting.ClockTime = theme.clock or f.ClockTime
			Lighting.Ambient = f.Ambient
			Lighting.OutdoorAmbient = f.OutdoorAmbient
			Lighting.ColorShift_Top = f.ColorShift_Top
			if atmo and f.atmoColor then
				local c = haze.color
				atmo.Color = if c then Color3.fromRGB(c[1], c[2], c[3]) else f.atmoColor
				atmo.Decay, atmo.Haze, atmo.Density =
					f.atmoDecay, haze.haze or f.atmoHaze, haze.density or f.atmoDensity
			end
			if clouds and f.clouds then
				clouds.Cover = theme.clouds or f.clouds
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
		bar.words.Text = Strings.format(L.Score, { side = SideColors.name(side, Strings), points = math.floor(v) })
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
	for i, c in p.cards do
		local offer = offered(i)
		c.button.Visible = voting and offer ~= nil
		c.button.Active = attr("VoteOpen") == true
		if offer then
			c.title.Text = L.Maps[offer.map] or offer.map
			c.sub.Text = L.Modes[offer.mode] or offer.mode
			c.rule.Text = L.Rules[offer.mode] or ""
			c.count.Text = tostring(num(`Vote{offer.id}`))
			c.stroke.Enabled = mine == offer.id
		end
	end
	p.play.Visible = playOpen and room
	-- March now, and who else wants to.
	p.march.Visible = voting
	local need = math.max(num("MarchNeeded"), 1)
	local wantsNow, wants = num("MarchVotes"), me:GetAttribute("WantsMarch") == true
	p.marchWords.Text = if need <= 1
		then L.March
		else Strings.format(if wants then L.MarchTaken else L.MarchVote, { n = wantsNow, need = need })
	if Sheet.has("buttonNavy") then
		Sheet.slice(p.march, if wants then "buttonNavy" else "buttonRed", 11)
	end
	if p.star then
		p.star.Visible = starWaits()
	end
	local view = LobbyState.view()
	p.notice.Visible = view ~= nil and LobbyState.readOnly() and view.memory ~= true
	p.noticeWords.Text = L.NotLoaded
	-- The result, for the first 10 s back in camp, if he wasn't in it (he has the results card).
	local showResult = state == "Camp"
		and now < num("MatchResultsUntil")
		and attr("MatchWinner") ~= nil
		and me:GetAttribute("BattleSide") == nil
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
		p.goldWords.Text = Strings.format(L.Gold, { n = Kit.comma(gold) })
	end
	-- The battle board and the vote at the map table.
	local bl = board
	if bl then
		if battle then
			bl.Text = Strings.format(L.BoardBattle, {
				mode = L.Modes[attr("MatchMode")] or "",
				map = L.Maps[attr("MatchMap")] or "",
				time = clock(left),
				left = Strings.format(L.Score, { side = SideColors.name(1, Strings), points = math.floor(a) }),
				right = Strings.format(L.Score, { side = SideColors.name(2, Strings), points = math.floor(b) }),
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
	for i, card in tableCards do
		local choice = offered(i)
		card.Visible = choice ~= nil
		if choice then
			card.Text = `{L.Maps[choice.map]} · {L.Modes[choice.mode]}   {num(`Vote{choice.id}`)}`
			card.BackgroundColor3 = if mine == choice.id then Color3.fromHex("2B4476") else NAVY
		end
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
	if killsBoard and killsBoard:IsA("BasePart") then
		local _, root = surface(killsBoard, Enum.NormalId.Front)
		local title = label(root, 54, INK)
		title.Size = UDim2.fromScale(1, 0.2)
		title.Text = L.KillsTitle
		local cols: { TextLabel } = {}
		for i, head in { (Strings :: any).Board.Week, (Strings :: any).Board.AllTime } do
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
			body.Text = L.NoKills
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
			return if #out == 0 then L.NoKills else table.concat(out, "\n")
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
		for i = 1, Lobby.offers do
			local b = Instance.new("TextButton")
			b.Size = UDim2.new(0.9, 0, 0, 44)
			b.BackgroundColor3 = NAVY
			b.TextColor3 = CREAM
			b.FontFace = FONT
			b.TextSize = 26
			b.Parent = root
			b.Activated:Connect(function()
				local c = offered(i)
				if c then
					send("vote", c.id)
				end
			end)
			table.insert(tableCards, b)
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
					send("busy", open ~= nil and Players.LocalPlayer:GetAttribute("RegimentId") == nil)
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
			local key = `{size.X}x{size.Y}:{touch()}:{canInvite}:{SideColors.orange()}`
			if size.X < 10 or key == shape then
				return
			end
			shape = key
			build(root, size.X, size.Y)
			buildLeave(fieldRoot, size.X, size.Y)
		end
		root:GetPropertyChangedSignal("AbsoluteSize"):Connect(again)
		UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(again)
		SideColors.changed(again)
		again()
		ResultsCard.onChanged(update)
		task.spawn(function()
			local ok, can = pcall(function(): any
				return SocialService:CanSendGameInviteAsync(Players.LocalPlayer)
			end)
			canInvite = ok and can == true
			if canInvite then
				again()
			end
		end)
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
