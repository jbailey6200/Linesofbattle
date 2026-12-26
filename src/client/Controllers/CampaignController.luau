--!strict
--[[
	CampaignController (docs/campaigns.md): the campaign's screens. Only while the server runs the camp
	(Workspace LobbyOn).
	- In camp (commanding nothing, also while others fight): a "Campaign" button at the left edge. It opens the
	  campaign card: each campaign's battles in order, battle 1 "Free" with its briefing and Play, the next
	  open once it is won, those not built "Coming soon" (a tester can try every built one:
	  Economy.TESTER_FREE); the best stars of each won battle beside it. While it is open the server knows
	  he is busy, so the march out leaves him to it. Play sends ("start", campaignId, battleId) on the Campaign remote; a refusal comes back
	  as ("refused", why) and shows as a toast.
	- In a campaign battle (MatchMode Campaign, commanding a regiment): a plate at the top left with the
	  battle's name, its goal and the time left to hold (Workspace CampaignName, CampaignGoal,
	  CampaignEndsAt).
	- At its end: the result card (Player attribute CampaignResult, JSON): won or lost and why, the stars
	  and their lines, the gold and experience it paid, and the time until he is back in camp.
	Drawn from attributes four times a second. Frames from the ForgeGUI sheet when it is there.
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local Brigade = require(ReplicatedStorage.Shared.Campaign.Brigade)
local CampaignRules = require(ReplicatedStorage.Shared.Campaign.CampaignRules)
local CampaignScenes = require(ReplicatedStorage.Shared.Config.CampaignScenes)
local Campaigns = require(ReplicatedStorage.Shared.Config.Campaigns)
local Lobby = require(ReplicatedStorage.Shared.Config.Lobby)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Strings = require(ReplicatedStorage.Shared.Strings)
local BrigadeLayout = require(script.Parent.Parent.UI.BrigadeLayout)
local CampaignMap = require(script.Parent.Parent.UI.CampaignMap)
local Current = require(ReplicatedStorage.Shared.Maps.Current)
local Formations = require(ReplicatedStorage.Shared.Sim.Formations)
local Film = require(script.Parent.Parent.UI.Film)
local Shots = require(ReplicatedStorage.Shared.Campaign.Shots)
local Moments = require(ReplicatedStorage.Shared.Campaign.Moments)
local Scenario = require(ReplicatedStorage.Shared.Campaign.Scenario)
local Waves = require(ReplicatedStorage.Shared.Campaign.Waves)
local Letter = require(script.Parent.Parent.UI.Letter)
local LobbyIcons = require(script.Parent.Parent.UI.Lobby.LobbyIcons)
local LobbyPanels = require(script.Parent.Parent.UI.Lobby.LobbyPanels)
local LobbyState = require(script.Parent.Parent.UI.Lobby.LobbyState)
local Motion = require(script.Parent.Parent.UI.Motion)
local Sheet = require(script.Parent.Parent.UI.Sheet)
local Theme = require(script.Parent.Parent.UI.Theme)
local TimeWords = require(script.Parent.Parent.UI.TimeWords)
local Toast = require(script.Parent.Parent.UI.Toast)
local SceneCast = require(script.Parent.Parent.Render.SceneCast)
local SoundPlayer = require(script.Parent.Parent.Sound.SoundPlayer)
local UiSound = require(script.Parent.Parent.Sound.UiSound)

local CampaignMood = require(script.Parent.Parent.UI.CampaignMood)

local CampaignController = {}

local L: any = Strings.Campaign
local FONT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local BODY = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Regular)
local CREAM = Color3.fromHex("EFE6D0")
local INK = Color3.fromHex("3A2412")
local NAVY = Color3.fromHex("1C2433")
local GOLD = Color3.fromHex("E2B84E")
local ALARM = Color3.fromHex("FF8A70")
local STAR = Color3.fromRGB(255, 226, 150)
local GREY = Color3.fromHex("8C8478")
local CARD_TOP = 54 -- px: under Roblox's buttons and the player list's, on touch
local RESULTS_SECONDS = 20 -- CampaignService.RESULTS_SECONDS

local remote: RemoteEvent? = nil
local lobby: RemoteEvent? = nil -- ("busy" while his card is open)
local parts: any = nil
local TOAST_AT = 0.6 -- above the prompt line, which shows the goal at the same time
local controllers: { [string]: any } = {}
local dim: ScreenGui? = nil -- behind the card and the result: takes the taps meant for neither
local chosen: { campaign: string, battle: string }? = nil
local resultAt = 0
local resultFor = RESULTS_SECONDS -- and the ending's seconds
local shownResult: string? = nil
local goal: string? = nil -- the goal he has been shown
local wave: string? = nil -- the attack he has been told of
local loaded: any = nil -- the scenes whose voices have been fetched
local opened = false -- this battle's opening has been shown
local moments = Moments.new()
local worn: { [number]: boolean } = {} -- my regiments he has been told are worn
local onward: { campaign: string, battle: string }? = nil -- what the result card's red button starts
local marchTold = false -- ... and that the camp marches out
local starsAt: number? = nil -- when the result card came up
local letterDue: { scenes: any, seconds: number }? = nil -- to be read when the ending is over
local landed = 0 -- how many of its stars have
local STAR_FIRST, STAR_EACH = 0.5, 0.55 -- seconds
local warned: string? = nil -- the fallen crossing he has been told of

local function touch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
		or Workspace:GetAttribute("DevTouchLayout") == true
end

local function scale(h: number): number
	return BrigadeLayout.scale(h, touch())
end

-- May it be played here (the server checks again): the free ones, and for a tester every built one.
local function playable(campaign: any, index: number): boolean
	return (CampaignRules.open(campaign, index, LobbyState.tester(), LobbyState.campaigns()))
end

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

local function label(parent: Instance, size: number, color: Color3?, font: Font?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.FontFace = font or FONT
	l.TextSize = size
	l.TextColor3 = color or CREAM
	l.TextWrapped = true
	l.Text = ""
	l.Size = UDim2.fromScale(1, 1)
	l.Parent = parent
	return l
end

local function box(o: GuiObject, x: number, y: number, w: number, h: number)
	o.Position = UDim2.fromOffset(math.round(x), math.round(y))
	o.Size = UDim2.fromOffset(math.round(w), math.round(h))
end

local function button(
	parent: Instance,
	frame: string,
	words: string,
	size: number,
	press: () -> ()
): (ImageButton, TextLabel)
	local b = Instance.new("ImageButton")
	b.AutoButtonColor = true
	skin(b, frame, 12, if frame == "buttonRed" then Color3.fromHex("97302B") else NAVY)
	b.Parent = parent
	local l = label(b, size)
	l.Position = UDim2.fromScale(0.06, 0.12)
	l.Size = UDim2.fromScale(0.88, 0.76)
	l.TextScaled = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = math.round(size)
	limit.Parent = l
	l.Text = words
	b.Activated:Connect(function()
		UiSound.play("click")
		press()
	end)
	return b, l
end

local function attr(name: string): any
	return Workspace:GetAttribute(name)
end

local function mine(): any
	return Players.LocalPlayer:GetAttribute("RegimentId")
end

-- ── The campaign card ────────────────────────────────────────────────────────────────────────

-- What each star is for, in this battle.
local function starLines(def: any): { string }
	local s = def.stars or {}
	local out: { string } = {}
	for i, line in L.StarLines do
		out[i] = Strings.format(line, {
			men = math.floor((s.keepShare or 0.5) * def.reserve),
			bonus = s.bonusText or "",
		})
	end
	return out
end

-- The word at the end of a battle's row.
local function tagOf(campaign: any, index: number, ready: boolean): string
	if ready then
		return if campaign.battles[index].free
			then L.Free
			elseif CampaignRules.open(campaign, index, false, LobbyState.campaigns()) then L.Open
			else L.Test
	end
	local _, why = CampaignRules.open(campaign, index, false, LobbyState.campaigns())
	return if why == "previous" then L.Previous elseif why == "pass" then L.Pass else L.Soon
end

local letterOf: any = nil -- the scenes of the battle picked on the map
local function readLetter(letter: any, seconds: number?, quick: boolean, scenes: any, done: (() -> ())?)
	Letter.show(letter, seconds, quick, function()
		Film.quiet()
		if done then
			done()
		end
	end)
	if not quick and scenes and letter.line and scenes.lines[letter.line] then
		Film.voice(scenes.lines[letter.line])
	end
end

local function fillCard()
	local p = parts
	if p == nil then
		return
	end
	local k = p.k
	local campaign = if chosen then Campaigns.get(chosen.campaign) else nil
	campaign = campaign or Campaigns.LIST[1]
	local record = LobbyState.campaigns()
	local his = (record or {})[campaign.id] or {}
	local index = 1
	for i, b in campaign.battles do
		index = if chosen and chosen.battle == b.id then i else index
	end
	CampaignMap.draw(
		p.map,
		p.mapW,
		p.mapH,
		k,
		campaign,
		function(i: number): (string, number)
			local entry = his[campaign.battles[i].id]
			if entry and entry.won then
				return "won", entry.stars
			end
			return if playable(campaign, i) then "open" else "locked", 0
		end,
		index,
		function(i: number)
			UiSound.play("click")
			chosen = { campaign = campaign.id, battle = campaign.battles[i].id }
			fillCard()
		end
	)
	local got, most = CampaignRules.stars(campaign, record)
	p.head.Text = campaign.name
	p.sum.Text = Strings.format(L.StarCount, { n = got, all = most })
	local def = campaign.battles[index]
	local ready = playable(campaign, index)
	p.battle.Text = `{index}. {def.name}`
	local entry = his[def.id]
	p.tag.Text = if entry and entry.won then "" else tagOf(campaign, index, ready)
	local text = if def.briefing then table.concat(def.briefing, "\n\n") else campaign.blurb or ""
	if def.stars then
		text ..= "\n\n" .. L.StarsFor .. "\n" .. table.concat(starLines(def), "\n")
	end
	p.brief.Text = text
	p.briefBox.CanvasPosition = Vector2.zero
	p.play.Visible = ready
	local scenes = CampaignScenes.get(CampaignScenes.key(campaign.id, def.id))
	p.letter.Visible = scenes ~= nil and scenes.letter ~= nil and entry ~= nil and entry.won
	letterOf = scenes
end

local function openCard(on: boolean)
	local p = parts
	if p == nil then
		return
	end
	if on and chosen == nil then
		local c = Campaigns.LIST[1]
		chosen = if c then { campaign = c.id, battle = c.battles[1].id } else nil
	end
	if on ~= p.card.Visible and lobby and not LobbyPanels.isOpen() then
		lobby:FireServer("busy", if on then "campaign" else false)
	end
	p.card.Visible = on
	if dim then
		dim.Enabled = on
	end
	if on then
		fillCard()
	end
end

-- ── Building ─────────────────────────────────────────────────────────────────────────────────

local function build(parent: Frame, w: number, h: number)
	for _, c in parent:GetChildren() do
		c:Destroy()
	end
	local k = scale(h)
	-- In camp: the button at the left edge, under the middle.
	local open = button(parent, "buttonNavy", L.Button, 15 * k, function()
		openCard(not (parts and parts.card.Visible))
	end)
	open.Name = "CampaignButton"
	box(open, 8 * k, h * 0.42, 118 * k, math.max(44, 46 * k))

	-- The card.
	-- On touch it starts under Roblox's own buttons and the player list's.
	local top = if touch() then CARD_TOP else 12 * k
	local cw, ch = math.min(800 * k, w - 16 * k), math.min(470 * k, h - top - 10 * k)
	local card = Instance.new("ImageLabel")
	card.Name = "CampaignCard"
	skin(card, "panelParchment", 16 * k, Color3.fromHex("E8DCB8"))
	box(card, (w - cw) / 2, math.max(top, (h - ch) / 2), cw, ch)
	card.Visible = false
	card.Parent = parent
	local pad = 18 * k
	-- The map at the left; beside it what was picked on it.
	local mapW, mapH = math.floor(cw * 0.54 - pad), math.floor(ch - 2 * pad)
	local map = Instance.new("Frame")
	map.Name = "Map"
	map.BackgroundTransparency = 1
	box(map, pad, pad, mapW, mapH)
	map.Parent = card
	local x, wide = pad * 2 + mapW, cw - mapW - 3 * pad
	local tall = math.max(44, 46 * k)
	local head = label(card, math.max(13, 20 * k), INK)
	head.TextXAlignment = Enum.TextXAlignment.Left
	box(head, x, pad - 4 * k, wide * 0.66, 28 * k)
	local sum = label(card, math.max(11, 12 * k), INK, BODY)
	sum.TextXAlignment = Enum.TextXAlignment.Right
	box(sum, x + wide * 0.6, pad - 4 * k, wide * 0.4, 28 * k)
	local rule = Instance.new("Frame")
	rule.BorderSizePixel = 0
	rule.BackgroundColor3 = INK
	rule.BackgroundTransparency = 0.5
	box(rule, x, pad + 28 * k, wide, math.max(1, k))
	rule.Parent = card
	local battle = label(card, math.max(13, 16 * k), INK)
	battle.TextXAlignment = Enum.TextXAlignment.Left
	box(battle, x, pad + 34 * k, wide * 0.68, 24 * k)
	local tag = label(card, math.max(11, 12 * k), Color3.fromHex("97302B"))
	tag.TextXAlignment = Enum.TextXAlignment.Right
	box(tag, x + wide * 0.55, pad + 34 * k, wide * 0.45, 24 * k)
	local briefBox = Instance.new("ScrollingFrame") -- (a long briefing scrolls on a small phone)
	briefBox.BackgroundTransparency = 1
	briefBox.BorderSizePixel = 0
	briefBox.ScrollBarThickness = math.round(5 * k)
	briefBox.ScrollBarImageColor3 = INK
	briefBox.CanvasSize = UDim2.new()
	briefBox.AutomaticCanvasSize = Enum.AutomaticSize.Y
	box(briefBox, x, pad + 64 * k, wide, ch - 2 * pad - 74 * k - tall)
	briefBox.Parent = card
	local brief = label(briefBox, math.max(12, 13 * k), INK, BODY)
	brief.TextXAlignment = Enum.TextXAlignment.Left
	brief.TextYAlignment = Enum.TextYAlignment.Top
	brief.AutomaticSize = Enum.AutomaticSize.Y
	brief.Size = UDim2.new(1, -8 * k, 0, 0)
	local gap = 8 * k
	local each = (wide - 2 * gap) / 3
	local play = button(card, "buttonRed", L.Play, 18 * k, function()
		if chosen and remote then
			remote:FireServer("start", chosen.campaign, chosen.battle)
			openCard(false)
		end
	end)
	box(play, x, ch - pad - tall, each, tall)
	local letter = button(card, "buttonNavy", L.Letter, 14 * k, function()
		if letterOf and letterOf.letter then
			readLetter(letterOf.letter, nil, true, nil)
		end
	end)
	box(letter, x + each + gap, ch - pad - tall, each, tall)
	local close = button(card, "buttonNavy", L.Close, 14 * k, function()
		openCard(false)
	end)
	box(close, x + 2 * (each + gap), ch - pad - tall, each, tall)

	-- In battle: the plate at the top left, under Roblox's menu.
	local plate = Instance.new("ImageLabel")
	plate.Name = "CampaignPlate"
	skin(plate, "panelNavy", 10 * k, NAVY)
	box(plate, 8 * k, 56 * k, 250 * k, 78 * k)
	plate.Visible = false
	plate.Parent = parent
	local plateName = label(plate, 15 * k, GOLD)
	plateName.TextXAlignment = Enum.TextXAlignment.Left
	box(plateName, 12 * k, 6 * k, 226 * k, 20 * k)
	local plateGoal = label(plate, 11 * k, CREAM, BODY)
	plateGoal.TextXAlignment = Enum.TextXAlignment.Left
	plateGoal.TextYAlignment = Enum.TextYAlignment.Top
	box(plateGoal, 12 * k, 27 * k, 226 * k, 30 * k)
	local plateTime = label(plate, 13 * k, CREAM)
	plateTime.TextXAlignment = Enum.TextXAlignment.Left
	box(plateTime, 12 * k, 56 * k, 226 * k, 18 * k)
	local plateWave = label(plate, 11 * k, CREAM, BODY) -- beside the name: how many attacks have come
	plateWave.TextXAlignment = Enum.TextXAlignment.Right
	box(plateWave, 130 * k, 7 * k, 108 * k, 18 * k)

	-- The result card.
	local rw, rh = math.min(360 * k, w - 24 * k), 308 * k
	local result = Instance.new("ImageLabel")
	result.Name = "CampaignResult"
	skin(result, "panelParchment", 16 * k, Color3.fromHex("E8DCB8"))
	box(result, (w - rw) / 2, (h - rh) / 2, rw, rh)
	result.Visible = false
	result.Parent = parent
	local title = label(result, 28 * k, INK)
	box(title, 0, 14 * k, rw, 36 * k)
	local why = label(result, 13 * k, INK, BODY)
	box(why, 22 * k, 50 * k, rw - 44 * k, 36 * k)
	-- Pictures, not letters: the font has no star and no tick.
	local stars: { ImageLabel } = {}
	local rows: { { words: TextLabel, tick: ImageLabel? } } = {}
	for i = 1, 3 do
		local star = Instance.new("ImageLabel")
		star.BackgroundTransparency = 1
		if Sheet.has("star") then
			Sheet.cut(star, "star")
		end
		box(star, rw / 2 + (i - 2) * 42 * k - 18 * k, 90 * k, 36 * k, 36 * k)
		star.Parent = result
		stars[i] = star
		local y = (132 + (i - 1) * 22) * k
		local line = label(result, 12 * k, INK, BODY)
		line.TextXAlignment = Enum.TextXAlignment.Left
		box(line, 62 * k, y, rw - 80 * k, 20 * k)
		local tick = LobbyIcons.put(
			result,
			"claimed",
			UDim2.fromOffset(math.round(18 * k), math.round(18 * k)),
			UDim2.fromOffset(math.round(36 * k), math.round(y + k))
		)
		rows[i] = { words = line, tick = tick }
	end
	local pay = label(result, 14 * k, INK)
	box(pay, 22 * k, 200 * k, rw - 44 * k, 22 * k)
	tall = math.max(44, 44 * k)
	local go, goWords = button(result, "buttonRed", L.Again, 16 * k, function()
		if onward and remote then
			remote:FireServer("start", onward.campaign, onward.battle)
		end
	end)
	box(go, 22 * k, rh - tall - 28 * k, (rw - 54 * k) * 0.58, tall)
	local toCamp = button(result, "buttonNavy", L.ToCamp, 14 * k, function()
		if remote then
			remote:FireServer("leave")
		end
	end)
	box(toCamp, 32 * k + (rw - 54 * k) * 0.58, rh - tall - 28 * k, (rw - 54 * k) * 0.42, tall)
	local back = label(result, 11 * k, INK, BODY)
	box(back, 0, rh - 26 * k, rw, 16 * k)

	parts = {
		k = k,
		open = open,
		card = card,
		map = map,
		mapW = mapW,
		mapH = mapH,
		head = head,
		sum = sum,
		battle = battle,
		tag = tag,
		letter = letter,
		brief = brief,
		briefBox = briefBox,
		play = play,
		plate = plate,
		plateName = plateName,
		plateGoal = plateGoal,
		plateTime = plateTime,
		plateWave = plateWave,
		result = result,
		title = title,
		why = why,
		stars = stars,
		rows = rows,
		goWords = goWords,
		pay = pay,
		back = back,
	}
end

-- ── Every quarter second ─────────────────────────────────────────────────────────────────────

local function decode(raw: any): any?
	if type(raw) ~= "string" then
		return nil
	end
	local ok, v = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	return if ok and type(v) == "table" then v else nil
end

-- The men of the regiment I command, now and when it is full; all: of every regiment of mine.
local function strength(all: boolean?): (number, number)
	local ids: { number } = if all then Brigade.read(Players.LocalPlayer:GetAttribute("Brigade")) else {}
	if #ids == 0 and type(mine()) == "number" then
		ids = { mine() }
	end
	local poses = controllers.SnapshotController.poses()
	local men, full = 0, 0
	for _, r in (controllers.SnapshotController.info() or { regiments = {} }).regiments do
		if table.find(ids, r.id) then
			local pose = poses[r.id]
			men += if pose then pose.strength else 0
			full += (r.slots or 2) - 2
		end
	end
	return men, full
end

-- ── Scenes and voices (Config/CampaignScenes, UI/Film) ───────────────────────────────────────

-- What a shot is `of` (Config/CampaignScenes): where it is, the way it faces and half its front. nil: not there.
local function subject(of: string, place: string?): (number?, number?, number?, number?)
	if of == "place" then
		for _, n in Current.NODES do
			if n.name == place then
				return n.x, n.z, nil, nil
			end
		end
	end
	local id = mine()
	if of == "friend" then
		id = nil
		local campaign, battle = string.match(tostring(attr("CampaignBattle")), "^(.-)/(.+)$")
		local def = if campaign and battle then Campaigns.battle(campaign, battle) else nil
		for _, r in if def then def.regiments else {} do
			id = if r.man then r.id else id
		end
	end
	local info = controllers.SnapshotController.info()
	local pose = if type(id) == "number" then controllers.SnapshotController.poses()[id] else nil
	if pose == nil or info == nil or (of == "friend" and pose.strength <= 0) then
		return nil, nil, nil, nil
	end
	local files = if pose.files and pose.files > 0 then pose.files else math.ceil(pose.strength / 2)
	files = math.min(files, math.ceil(pose.strength / 2))
	local half = files * Formations.FILE_SPACING * (pose.spacing or 1) * Formations.DRAW_SPREAD / 2
	return pose.x + info.originX, pose.z + info.originZ, pose.facing, math.max(half, 5)
end

local function film(
	name: string,
	scenes: CampaignScenes.Scenes,
	shots: { CampaignScenes.Shot },
	place: string?,
	go: () -> (),
	facts: any?
)
	local function where(of: string): (number, number, number?, number?)
		local x, z, facing, half = subject(of, place)
		if x and z then
			return x, z, facing, half
		end
		return Current.NODES[1].x, Current.NODES[1].z, nil, nil
	end
	local there: { CampaignScenes.Shot } = {}
	for _, shot in shots do
		if shot.of ~= "friend" or subject("friend") ~= nil then
			table.insert(there, Shots.fit(shot, Current, where))
		end
	end
	Film.play(
		there,
		scenes.lines,
		where,
		controllers.CameraController.film,
		function(t: number)
			SceneCast.at(name, t)
		end,
		go,
		function()
			SceneCast.at(nil, 0)
		end,
		facts
	)
end

-- How far my regiments are from the nearest enemy, and how my friends' named regiment does (Campaign/Moments).
local function around(): (number?, any?, string?)
	local info = controllers.SnapshotController.info()
	local poses = controllers.SnapshotController.poses()
	local key = attr("CampaignBattle")
	local campaign, battle = string.match(tostring(key), "^(.-)/(.+)$")
	local def = if campaign and battle then Campaigns.battle(campaign, battle) else nil
	if info == nil or def == nil then
		return nil, nil, nil
	end
	local side: { [number]: number } = {}
	for _, r in info.regiments do
		side[r.id] = r.side
	end
	local function foe(pose: any, mySide: number): number
		local best = math.huge
		for id, p in poses do
			if side[id] ~= nil and side[id] ~= mySide and p.strength > 0 then
				best = math.min(best, math.sqrt((p.x - pose.x) ^ 2 + (p.z - pose.z) ^ 2))
			end
		end
		return best
	end
	local near: number, friend: any, name: string? = math.huge, nil, nil
	for _, line in def.regiments do
		local pose = poses[line.id]
		if pose and pose.strength > 0 and line.player then
			near = math.min(near, foe(pose, line.side))
		end
	end
	for _, line in def.regiments do
		local pose, me = poses[line.id], poses[mine() :: any]
		if line.man and not line.player and pose and me then
			local full = 0
			for _, r in info.regiments do
				full = if r.id == line.id then (r.slots or 2) - 2 else full
			end
			name = line.name
			friend = {
				men = pose.strength,
				full = full,
				foe = foe(pose, line.side),
				me = math.sqrt((pose.x - me.x) ^ 2 + (pose.z - me.z) ^ 2),
				id = line.id,
			}
		end
	end
	return if near < math.huge then near else nil, friend, name
end

-- What somebody says of the battle, as it happens, and its great turns (UI/CampaignMood).
local function speak(scenes: CampaignScenes.Scenes, attack: number?, left: number)
	local men, full = strength()
	local near, friend, name = around()
	CampaignMood.step(near)
	local fallen = attr("CampaignFallen")
	local now: Moments.Now = {
		wave = attack,
		fallen = if type(fallen) == "string" then fallen else nil,
		regiment = mine() :: any,
		men = men,
		full = full,
		left = left,
		goal = attr("CampaignGoal") :: any,
		friend = friend,
	}
	local was = moments.last and moments.last.fallen
	for _, moment in Moments.step(moments, now) do
		if now.fallen and moment == `fell {now.fallen}` then
			CampaignMood.fell(now.fallen)
		elseif moment == "retaken" and was then
			-- (with one regiment there is no list of them)
			local ids = controllers.BrigadeController.ids()
			CampaignMood.retaken(was, if #ids > 0 then ids else { mine() :: any })
		elseif moment == "relieved" and friend and name then
			CampaignMood.relieved(name, { friend.id })
		end
		local line = scenes.lines[scenes.battle[moment] or ""]
		if line then
			Film.say(line)
		end
	end
end

local function update()
	local p = parts
	if p == nil then
		return
	end
	local inCampaign = attr("MatchMode") == "Campaign"
	-- (He may go while the others fight: CampaignService.)
	local inCamp = mine() == nil and not inCampaign and (attr("MatchState") == "Camp" or attr("MatchState") == "Battle")
	p.open.Visible = inCamp
	if not inCamp and p.card.Visible then
		openCard(false)
	end
	-- Reading the briefing as the camp marches out: said once, as over an open panel.
	local soon = p.card.Visible and Players.LocalPlayer:GetAttribute("MarchSoon") == true
	if soon and not marchTold then
		local left = math.max(0, (attr("MatchEndsAt") or 0) - Workspace:GetServerTimeNow())
		Toast.show(Strings.format((Strings.Lobby :: any).Soon, { time = TimeWords.clock(left) }), 6)
	end
	marchTold = soon
	local scenes = if inCampaign then CampaignScenes.get(attr("CampaignBattle")) else nil
	if loaded ~= scenes then
		if loaded then
			Film.unload()
			SceneCast.stop()
		end
		loaded = scenes
		if scenes then
			Film.load(scenes.lines)
			SceneCast.begin(attr("CampaignBattle"))
		end
	end
	if attr("CampaignScene") ~= "opening" then
		opened = false
	elseif scenes and not opened then
		opened = true
		film("opening", scenes, scenes.opening, nil, function()
			if remote then
				remote:FireServer("ready")
			end
		end)
	end
	local raw = Players.LocalPlayer:GetAttribute("CampaignResult")
	local res = if inCampaign then decode(raw) else nil
	if dim then
		dim.Enabled = p.card.Visible or (res ~= nil and not Film.playing())
	end
	if res and raw ~= shownResult then
		shownResult = raw :: any
		resultAt = os.clock()
		local ending = CampaignScenes.ending(
			attr("CampaignBattle"),
			res.won == true,
			res.reason,
			type(res.lines) == "table" and res.lines[2] ~= true
		)
		local letterFor = CampaignScenes.letterSeconds(attr("CampaignBattle"), res.first == true)
		resultFor = RESULTS_SECONDS + CampaignScenes.seconds(ending) + letterFor
		-- (after the ending, before the result)
		letterDue = if letterFor > 0 and scenes then { scenes = scenes, seconds = letterFor } else nil
		Film.quiet()
		CampaignMood.stop()
		local men, full = strength(true)
		local facts = { men = men, full = full, lost = res.lost, place = attr("CampaignName") }
		if scenes and #ending > 0 then
			film(
				if not res.won then "lost" elseif ending == scenes.costly then "costly" else "won",
				scenes,
				ending,
				res.place,
				function() end,
				facts
			)
		end
	elseif res == nil then
		starsAt, landed = nil, 0
		shownResult = nil -- (the next one may read the same)
	end
	if Film.playing() then
		return -- (every screen is hidden: what has changed is told after it)
	end
	if letterDue and res then
		local due = letterDue
		letterDue = nil
		readLetter(due.scenes.letter, due.seconds, false, due.scenes)
	elseif res == nil then
		letterDue = nil
	end
	local reading = Letter.open()
	if inCampaign and res == nil and reading then
		Letter.close()
		reading = false
	end
	p.result.Visible = res ~= nil and not reading
	p.plate.Visible = inCampaign and mine() ~= nil and res == nil
	if not p.plate.Visible then
		goal, wave = nil, nil
		table.clear(worn)
		moments = Moments.new()
		CampaignMood.stop()
		if not inCampaign then
			Film.quiet()
		end
	else
		local endsAt = attr("CampaignEndsAt")
		local left = if type(endsAt) == "number" then math.max(0, endsAt - Workspace:GetServerTimeNow()) else 0
		p.plateName.Text = tostring(attr("CampaignName") or "")
		local now = tostring(attr("CampaignGoal") or "")
		p.plateGoal.Text = now
		if goal ~= nil and goal ~= "" and now ~= goal then -- the next stage: what to do changed
			UiSound.play("confirm")
			CampaignMood.stage(now)
		end
		goal = now
		-- The attack that has just set out: where it is going, while there is time to be there.
		local said = attr("CampaignWave")
		local n, all, places = Waves.read(said, L.And)
		p.plateWave.Text = if n then Strings.format(L.WaveCount, { n = n, all = all }) else ""
		if n and said ~= wave then
			wave = said
			SoundPlayer.play("attack")
			-- (Somebody says it: his subtitle takes this note's place.)
			if scenes == nil or scenes.battle[`wave{n}`] == nil then
				Toast.show(
					Strings.format(if n == all then L.LastWave else L.Wave, { n = n, all = all, places = places }),
					6,
					TOAST_AT
				)
			end
		end
		-- The regiment I command is under half: once, where it is filled up.
		local id, refit = mine(), attr("CampaignRefit")
		local men, full = strength()
		if type(id) == "number" and full > 0 and type(refit) == "string" then
			local few = men > 0 and men < full * Scenario.REFIT
			if few and not worn[id] then
				-- (After what is said of it.)
				local line = if scenes then scenes.lines[scenes.battle.worn or ""] else nil
				task.delay(if line then line.seconds + 1 else 0, function()
					if attr("CampaignRefit") == refit and mine() == id then
						Toast.show(Strings.format(L.Refit, { place = refit }), 7, TOAST_AT)
					end
				end)
			end
			if men > 0 then
				worn[id] = few
			end
		end
		if scenes then
			speak(scenes, n, left)
		end
		local timer = attr("CampaignTimer")
		p.plateTime.Text =
			Strings.format(if type(timer) == "string" then timer else L.HoldOut, { time = TimeWords.clock(left) })
		-- A crossing the enemy holds: which, and how long is left to take it back.
		local place, till = attr("CampaignFallen"), attr("CampaignFallenUntil")
		local fallen = type(place) == "string" and type(till) == "number"
		p.plateTime.TextColor3 = if fallen then ALARM else CREAM
		if fallen then
			p.plateTime.Text = Strings.format(
				L.Fallen,
				{ place = place, time = TimeWords.clock(math.max(0, till - Workspace:GetServerTimeNow())) }
			)
			if place ~= warned then
				SoundPlayer.play("fallen")
			end
		end
		warned = if fallen then place else nil
	end
	if res then
		local def = if type(res.campaign) == "string" and type(res.battle) == "string"
			then Campaigns.battle(res.campaign, res.battle)
			else nil
		p.title.Text = if res.won then L.Won else L.Lost
		local why = L.Reasons[res.reason] or ""
		if res.reason == "fallen" and type(res.place) == "string" then
			why = Strings.format(L.Reasons.fallenAt, { place = res.place })
		elseif res.won and def and def.after then
			why ..= " " .. def.after
		end
		p.why.Text = why
		-- The red button: the next battle after a win, if he may play it; else this one again.
		onward = if def then { campaign = res.campaign, battle = res.battle } else nil
		p.goWords.Text = L.Again
		local campaign, index = Campaigns.get(res.campaign), select(2, Campaigns.battle(res.campaign, res.battle))
		if res.won and campaign and index and playable(campaign, index + 1) then
			onward = { campaign = res.campaign, battle = campaign.battles[index + 1].id }
			p.goWords.Text = L.Next
		end
		local n = if type(res.stars) == "number" then res.stars else 0
		-- They land one by one, each with its sound, once the card is up.
		starsAt = if reading then nil else starsAt or os.clock()
		for i, star in p.stars do
			local got = i <= n and starsAt ~= nil and os.clock() - starsAt >= STAR_FIRST + STAR_EACH * (i - 1)
			star.ImageColor3 = if got then STAR else GREY
			star.ImageTransparency = if got then 0 else 0.6
			if got and landed < i then
				landed = i
				UiSound.play("star")
				local at, size = star.Position, star.Size
				local more = math.round(size.X.Offset * 0.7)
				star.Position = at - UDim2.fromOffset(more, more)
				star.Size = size + UDim2.fromOffset(2 * more, 2 * more)
				Motion.to(star, 0.28, { Position = at, Size = size })
			end
		end
		for i, text in if def then starLines(def) else {} do
			local got = type(res.lines) == "table" and res.lines[i] == true
			local row = p.rows[i]
			row.words.Text = text
			row.words.TextTransparency = if got then 0 else 0.45
			if row.tick then
				row.tick.Visible = got
			end
		end
		p.pay.Text = if type(res.gold) == "number" and type(res.xp) == "number"
			then Strings.format(L.Pay, { gold = res.gold, xp = res.xp })
			else ""
		p.back.Text =
			Strings.format(L.Back, { time = TimeWords.clock(math.max(0, resultFor - (os.clock() - resultAt))) })
	end
end

function CampaignController.init(c: { [string]: any })
	controllers = c
	CampaignMood.init(c)
end

function CampaignController.start()
	task.spawn(function()
		if not Lobby.onFor(Workspace:GetAttribute("GameMode"), Workspace:GetAttribute("Lobby")) then
			return
		end
		if Workspace:GetAttribute("LobbyOn") ~= true then
			Workspace:GetAttributeChangedSignal("LobbyOn"):Wait()
		end
		local r = Remotes.event("Campaign")
		remote = r
		lobby = Remotes.event("Lobby")
		r.OnClientEvent:Connect(function(what: any, why: any)
			if what == "refused" then
				Toast.show(L.Refused[why] or L.Refused.unknown)
			end
		end)
		local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui", 10)
		local s = Instance.new("ScreenGui")
		s.Name = "Campaign"
		s.ResetOnSpawn = false
		s.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		s.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
		s.DisplayOrder = 14 -- over the camp's strip (12) and the dim
		-- The whole screen, the notch's edges too, so nothing behind an open card can be pressed.
		local shade = Instance.new("ScreenGui")
		shade.Name = "CampaignDim"
		shade.ResetOnSpawn = false
		shade.ScreenInsets = Enum.ScreenInsets.None
		shade.DisplayOrder = 13
		shade.Enabled = false
		local cover = Instance.new("TextButton")
		cover.Name = "Dim"
		cover.Text = ""
		cover.AutoButtonColor = false
		cover.Selectable = false
		cover.BorderSizePixel = 0
		cover.BackgroundColor3 = Color3.new(0, 0, 0)
		cover.BackgroundTransparency = 0.5
		cover.Size = UDim2.fromScale(1, 1)
		cover.Parent = shade
		shade.Parent = playerGui
		dim = shade
		-- One window at a time.
		LobbyPanels.onChanged(function(name: string?)
			if name ~= nil then
				openCard(false)
			end
		end)
		local frame = Instance.new("Frame")
		frame.Name = "Root"
		frame.BackgroundTransparency = 1
		frame.Size = UDim2.fromScale(1, 1)
		frame.Parent = s
		s.Parent = playerGui
		local shape = ""
		local function again()
			local size = frame.AbsoluteSize
			local key = `{size.X}x{size.Y}:{touch()}`
			if size.X < 10 or key == shape then
				return
			end
			shape = key
			local wasOpen = parts and parts.card.Visible
			build(frame, size.X, size.Y)
			if wasOpen then
				openCard(true)
			end
			update()
		end
		frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(again)
		UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(again)
		again()
		RunService.RenderStepped:Connect(SceneCast.step)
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

return CampaignController
