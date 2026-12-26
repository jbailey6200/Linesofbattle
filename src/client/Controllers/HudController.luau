--!strict
--[[
	HudController (bible 9.2, 9.3): the battle HUD. So far, the context bar.
	- One ScreenGui (DisplayOrder 10) inside the safe area (ScreenInsets CoreUISafeInsets), built
	  once; refresh() only changes text and colors, never rebuilds.
	- Eight buttons along the bottom, each at least 56 px tall with 16 pt text, scale-sized with a
	  UISizeConstraint; below 600 px wide they wrap into two rows of four.
	- The regiment card above the bar, bottom left (7B.20): strength, morale and state, reload, and
	  icons for cover, flanked, enfilade, disordered and braced.
	- The match banner at the top (10.1): the Deploy countdown and Ready, the battle clock, and the
	  Results (Victory / Defeat / Draw, why, losses, the next battle's countdown).
	- Buttons use Activated (mouse, touch and gamepad selection alike). Labels come from Strings via
	  the ContextBar model. InputController owns what a press does.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local RegimentSizes = require(ReplicatedStorage.Shared.Config.RegimentSizes)
local Current = require(ReplicatedStorage.Shared.Maps.Current)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local GunNames = require(ReplicatedStorage.Shared.Config.GunNames)
local SpawnZone = require(ReplicatedStorage.Shared.Sim.SpawnZone)
local Banner = require(script.Parent.Parent.UI.Banner)
local CampRings = require(script.Parent.Parent.Render.CampRings)
local FreshMen = require(script.Parent.Parent.UI.FreshMen)
local SideColors = require(script.Parent.Parent.UI.SideColors)
local Toast = require(script.Parent.Parent.UI.Toast)
local UIConfig = require(script.Parent.Parent.UI.UIConfig)
local BrassHud = require(script.Parent.Parent.UI.BrassHud)
-- Either HUD answers the same calls (UIConfig.HUD).
local BeltHud: any = if UIConfig.HUD == "brass" then BrassHud else require(script.Parent.Parent.UI.BeltHud)
local Card = require(script.Parent.Parent.Render.Card)
local ContextBar = require(script.Parent.Parent.Input.ContextBar)
local Arms = require(ReplicatedStorage.Shared.Config.Arms)
local WeaponStats = require(ReplicatedStorage.Shared.Config.WeaponStats)
local Strings = require(ReplicatedStorage.Shared.Strings)
local LobbyPanels = require(script.Parent.Parent.UI.Lobby.LobbyPanels)
local Sheet = require(script.Parent.Parent.UI.Sheet)
local Theme = require(script.Parent.Parent.UI.Theme)

local HudController = {}

local gui: ScreenGui? = nil
local bar: Frame? = nil
local grid: UIGridLayout? = nil
local buttons: { [string]: TextButton } = {}
local pressHandler: ((id: string, arg: any?) -> ())? = nil
local args: { [string]: any } = {}

-- The regiment card (7B.20).
type CardParts = {
	frame: Frame,
	strengthFill: Frame,
	strengthText: TextLabel,
	moraleFill: Frame,
	moraleText: TextLabel,
	reloadFill: Frame,
	reloadText: TextLabel,
	icons: { [string]: TextLabel },
}
local card: CardParts? = nil
type BannerParts = {
	scale: UIScale, -- under 1 where the box would run over the order plates (a phone in Deploy)
	limit: UISizeConstraint, -- its least width: wider in Deploy, for the tier rows
	frame: ImageLabel,
	title: TextLabel,
	lines: TextLabel,
	ready: TextButton,
	sizes: Frame,
	sizeButtons: { [number]: TextButton },
	tierRows: { Frame }, -- [1] my regiment, [2] the enemy (Jeremy Dec 22: quick tier 1-5 per side)
	tierButtons: { { [number]: TextButton } },
}
-- My side (1 or 2) from the battle roster; 1 until it is known.
local controllersRef: { [string]: any } = {}
local function ownSideNow(): number
	local info = controllersRef.SnapshotController and controllersRef.SnapshotController.info()
	local own = Players.LocalPlayer:GetAttribute("RegimentId")
	if info and own then
		for _, r in info.regiments do
			if r.id == own then
				return r.side
			end
		end
	end
	return 1
end
local banner: BannerParts? = nil
local bannerAt = 0
local controllers: { [string]: any } = {}
local cardDraws = 0
local belt: any = nil
local lastView: any = nil
local lastReload = 0
-- The setup box in Deploy leaves this much at the bottom of the screen for the order plates, and
-- shrinks to fit above them (down to this scale: its words stay at 9 px or more).
local DEPLOY_BELOW, DEPLOY_SMALLEST, DEPLOY_WIDE = 95, 0.62, 500
local CARD_W, CARD_ROW = 220, 22

local function layout()
	local camera = Workspace.CurrentCamera
	if not (camera and bar and grid) then
		return
	end
	local width = camera.ViewportSize.X
	local small = width < Theme.SmallScreen
	local cols = if small then 4 else #ContextBar.ORDER
	local rows = math.ceil(#ContextBar.ORDER / cols)
	local h = Theme.Touch.Battle
	local pad = Theme.Padding;
	(bar :: Frame).Size = UDim2.new(if small then 0.98 else 0.8, 0, 0, rows * h + (rows + 1) * pad);
	(grid :: UIGridLayout).CellSize = UDim2.new(1 / cols, -pad - pad / cols, 0, h)
	if card then
		-- Above the bar, in the left corner.
		card.frame.Position = UDim2.new(0, pad, 1, -(rows * h + (rows + 1) * pad) - 2 * pad)
	end
end

local function meter(parent: Frame, y: number, color: Color3): (Frame, TextLabel)
	local back = Instance.new("Frame")
	back.AnchorPoint = Vector2.new(0, 0)
	back.Position = UDim2.new(0, 0, 0, y)
	back.Size = UDim2.new(1, 0, 0, CARD_ROW)
	back.BackgroundColor3 = Theme.Colors.Surface
	back.BorderSizePixel = 0
	back.Parent = parent
	local fill = Instance.new("Frame")
	fill.AnchorPoint = Vector2.new(0, 0)
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = color
	fill.BorderSizePixel = 0
	fill.Parent = back
	local text = Instance.new("TextLabel")
	text.AnchorPoint = Vector2.new(0, 0)
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Theme.Fonts.Body
	text.TextSize = Theme.TextSizes.Small
	text.TextColor3 = Theme.Colors.Text
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.Text = ""
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 6)
	pad.Parent = text
	text.Parent = back
	return fill, text
end

local function buildCard(screen: ScreenGui)
	local frame = Instance.new("Frame")
	frame.Name = "RegimentCard"
	frame.AnchorPoint = Vector2.new(0, 1)
	frame.BackgroundColor3 = Theme.Colors.Background
	frame.BackgroundTransparency = 0.25
	frame.Size = UDim2.fromOffset(CARD_W, 4 * (CARD_ROW + 4) + 2 * Theme.Padding)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = Theme.Corner
	corner.Parent = frame
	local inner = Instance.new("Frame")
	inner.Name = "Rows"
	inner.AnchorPoint = Vector2.new(0, 0)
	inner.BackgroundTransparency = 1
	inner.Position = UDim2.fromOffset(Theme.Padding, Theme.Padding)
	inner.Size = UDim2.new(1, -2 * Theme.Padding, 1, -2 * Theme.Padding)
	inner.Parent = frame
	local strengthFill, strengthText = meter(inner, 0, Color3.fromRGB(120, 150, 90))
	local moraleFill, moraleText = meter(inner, CARD_ROW + 4, Color3.fromRGB(70, 110, 170))
	local reloadFill, reloadText = meter(inner, 2 * (CARD_ROW + 4), Color3.fromRGB(170, 140, 70))
	local row = Instance.new("Frame")
	row.Name = "Icons"
	row.AnchorPoint = Vector2.new(0, 0)
	row.BackgroundTransparency = 1
	row.Position = UDim2.new(0, 0, 0, 3 * (CARD_ROW + 4))
	row.Size = UDim2.new(1, 0, 0, CARD_ROW)
	row.Parent = inner
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.Padding = UDim.new(0, 3)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = row
	local icons: { [string]: TextLabel } = {}
	for i, key in Card.ICONS do
		local chip = Instance.new("TextLabel")
		chip.Name = key
		chip.LayoutOrder = i
		chip.AutomaticSize = Enum.AutomaticSize.X
		chip.Size = UDim2.new(0, 0, 1, 0)
		chip.BackgroundColor3 = Theme.Colors.SurfaceOn
		chip.Font = Theme.Fonts.Body
		chip.TextSize = 12
		chip.TextColor3 = Theme.Colors.Text
		chip.Text = (Strings.Card :: any)[key] or key
		chip.Visible = false
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 4)
		c.Parent = chip
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 4)
		pad.PaddingRight = UDim.new(0, 4)
		pad.Parent = chip
		chip.Parent = row
		icons[key] = chip
	end
	frame.Parent = screen
	card = {
		frame = frame,
		strengthFill = strengthFill,
		strengthText = strengthText,
		moraleFill = moraleFill,
		moraleText = moraleText,
		reloadFill = reloadFill,
		reloadText = reloadText,
		icons = icons,
	}
end

local TITLE_FONT = if Sheet.has("panelNavy") then Enum.Font.Merriweather else Enum.Font.Bodoni
local BODY_FONT = if Sheet.has("panelNavy") then Enum.Font.Merriweather else Enum.Font.Garamond

-- A button of the banner: brass when it is the one picked, dark when not; with the ForgeGUI sheet
-- its red and navy frames.
local function skin(b: TextButton, on: boolean)
	if Sheet.has("buttonNavy") then
		Sheet.back(b, if on then "buttonRed" else "buttonNavy", 16)
		b.TextColor3 = Color3.fromHex("ECE5D3")
	else
		b.BackgroundColor3 = if on then Color3.fromHex("CFA24A") else Color3.fromHex("2A2C30")
		b.TextColor3 = if on then Color3.fromHex("15171A") else Color3.fromHex("ECE5D3")
	end
end

local function buildBanner(screen: ScreenGui)
	local frame = Instance.new("ImageLabel")
	frame.Name = "MatchBanner"
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.Position = UDim2.new(0.5, 0, 0, Theme.Padding)
	frame.Size = UDim2.new(0.5, 0, 0, 0)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.BackgroundColor3 = Color3.fromHex("15171A") -- the belt HUD's black lacquer
	frame.BackgroundTransparency = 0.12
	local limit = Instance.new("UISizeConstraint")
	limit.MinSize = Vector2.new(260, 0)
	limit.MaxSize = Vector2.new(520, math.huge)
	limit.Parent = frame
	-- With the ForgeGUI sheet: its navy panel, and its buttons (skin).
	local forge = Sheet.has("panelNavy")
	local inset = if forge then 20 else Theme.Padding
	if forge then
		Sheet.slice(frame, "panelNavy", 26)
	else
		local corner = Instance.new("UICorner")
		corner.CornerRadius = Theme.Corner
		corner.Parent = frame
	end
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, inset)
	pad.PaddingBottom = UDim.new(0, inset)
	pad.PaddingLeft = UDim.new(0, inset)
	pad.PaddingRight = UDim.new(0, inset)
	pad.Parent = frame
	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.Padding = UDim.new(0, 4)
	list.Parent = frame
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.LayoutOrder = 1
	title.Size = UDim2.new(1, 0, 0, 30)
	title.AutomaticSize = Enum.AutomaticSize.Y -- a long title wraps on a phone instead of leaving the panel
	title.BackgroundTransparency = 1
	title.Font = TITLE_FONT
	title.TextSize = Theme.TextSizes.Title
	title.TextColor3 = Color3.fromHex("ECE5D3")
	title.TextWrapped = true
	title.Text = ""
	title.Parent = frame
	local lines = Instance.new("TextLabel")
	lines.Name = "Lines"
	lines.LayoutOrder = 2
	lines.Size = UDim2.new(1, 0, 0, 0)
	lines.AutomaticSize = Enum.AutomaticSize.Y
	lines.BackgroundTransparency = 1
	lines.Font = BODY_FONT
	lines.TextSize = Theme.TextSizes.Body
	lines.TextColor3 = Color3.fromHex("ECE5D3")
	lines.TextWrapped = true
	lines.Text = ""
	lines.Visible = false
	lines.Parent = frame
	local ready = Instance.new("TextButton")
	ready.Name = "Ready"
	ready.LayoutOrder = 3
	ready.Size = UDim2.new(0, 160, 0, Theme.Touch.Battle)
	ready.BackgroundColor3 = Color3.fromHex("CFA24A") -- brass
	ready.Font = TITLE_FONT
	ready.TextSize = Theme.TextSizes.Body
	ready.TextColor3 = Color3.fromHex("15171A")
	ready.Text = Strings.Match.Ready
	ready.Visible = false
	local rc = Instance.new("UICorner")
	rc.CornerRadius = Theme.Corner
	rc.Parent = ready
	ready.Activated:Connect(function()
		Remotes.event("Ready"):FireServer()
	end)
	skin(ready, true)
	ready.Parent = frame
	-- Regiment size (Jeremy Dec 21): alone in Deploy, four buttons restart the scene at that size.
	local sizes = Instance.new("Frame")
	sizes.Name = "Sizes"
	sizes.LayoutOrder = 4
	sizes.BackgroundTransparency = 1
	sizes.Size = UDim2.new(1, 0, 0, Theme.Touch.Battle + 22)
	sizes.Visible = false
	local caption = Instance.new("TextLabel")
	caption.BackgroundTransparency = 1
	caption.Size = UDim2.new(1, 0, 0, 20)
	caption.Font = BODY_FONT
	caption.TextSize = Theme.TextSizes.Body
	caption.TextColor3 = Color3.fromHex("ECE5D3")
	caption.Text = (Strings.Belt :: any).Size
	caption.Parent = sizes
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Position = UDim2.fromOffset(0, 22)
	row.Size = UDim2.new(1, 0, 0, Theme.Touch.Battle)
	row.Parent = sizes
	local rowList = Instance.new("UIListLayout")
	rowList.FillDirection = Enum.FillDirection.Horizontal
	rowList.HorizontalAlignment = Enum.HorizontalAlignment.Center
	rowList.Padding = UDim.new(0, 8)
	rowList.SortOrder = Enum.SortOrder.LayoutOrder
	rowList.Parent = row
	local sizeButtons: { [number]: TextButton } = {}
	for i, n in RegimentSizes.SIZES do
		local b = Instance.new("TextButton")
		b.Name = tostring(n)
		b.LayoutOrder = i
		b.Size = UDim2.fromOffset(Theme.Touch.Battle + 8, Theme.Touch.Battle)
		b.BackgroundColor3 = Color3.fromHex("2A2C30")
		b.Font = TITLE_FONT
		b.TextSize = Theme.TextSizes.Body
		b.TextColor3 = Color3.fromHex("ECE5D3")
		b.Text = tostring(n)
		local bc = Instance.new("UICorner")
		bc.CornerRadius = Theme.Corner
		bc.Parent = b
		b.Activated:Connect(function()
			Remotes.event("RegimentSize"):FireServer(n)
		end)
		skin(b, false)
		b.Parent = row
		sizeButtons[n] = b
	end
	sizes.Parent = frame
	-- Stat tiers (Jeremy Dec 22): alone in Deploy, a 1-5 row for each side restarts the scene with
	-- every stat of that side at the tier picked.
	local tierRows: { Frame } = {}
	local tierButtons: { { [number]: TextButton } } = {}
	for which = 1, 2 do
		local holder = Instance.new("Frame")
		holder.Name = if which == 1 then "YourTier" else "EnemyTier"
		holder.LayoutOrder = 4 + which
		holder.BackgroundTransparency = 1
		holder.Size = UDim2.new(1, 0, 0, Theme.Touch.Battle)
		holder.Visible = false
		local tierList = Instance.new("UIListLayout")
		tierList.FillDirection = Enum.FillDirection.Horizontal
		tierList.HorizontalAlignment = Enum.HorizontalAlignment.Center
		tierList.VerticalAlignment = Enum.VerticalAlignment.Center
		tierList.Padding = UDim.new(0, 6)
		tierList.SortOrder = Enum.SortOrder.LayoutOrder
		tierList.Parent = holder
		local cap = Instance.new("TextLabel")
		cap.BackgroundTransparency = 1
		cap.LayoutOrder = 0
		-- 140 leaves the fifth button clear of the navy panel's gold edge ("Your regiment: tier" is 128).
		cap.Size = UDim2.fromOffset(140, Theme.Touch.Battle)
		cap.Font = BODY_FONT
		cap.TextSize = Theme.TextSizes.Body
		cap.TextColor3 = Color3.fromHex("ECE5D3")
		cap.TextXAlignment = Enum.TextXAlignment.Right
		cap.Text = if which == 1 then (Strings.Belt :: any).YourTier else (Strings.Belt :: any).EnemyTier
		cap.Parent = holder
		local tierRow: { [number]: TextButton } = {}
		for tier = 1, 5 do
			local b = Instance.new("TextButton")
			b.Name = tostring(tier)
			b.LayoutOrder = tier
			b.Size = UDim2.fromOffset(Theme.Touch.Battle, Theme.Touch.Battle)
			b.BackgroundColor3 = Color3.fromHex("2A2C30")
			b.Font = TITLE_FONT
			b.TextSize = Theme.TextSizes.Body
			b.TextColor3 = Color3.fromHex("ECE5D3")
			b.Text = tostring(tier)
			local bc = Instance.new("UICorner")
			bc.CornerRadius = Theme.Corner
			bc.Parent = b
			b.Activated:Connect(function()
				local mine = ownSideNow()
				local side = if which == 1 then mine else 3 - mine
				Remotes.event("RegimentTier"):FireServer(side, tier)
			end)
			skin(b, false)
			b.Parent = holder
			tierRow[tier] = b
		end
		holder.Parent = frame
		tierRows[which] = holder
		tierButtons[which] = tierRow
	end
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	frame.Parent = screen
	banner = {
		scale = scale,
		limit = limit,
		frame = frame,
		title = title,
		lines = lines,
		ready = ready,
		sizes = sizes,
		sizeButtons = sizeButtons,
		tierRows = tierRows,
		tierButtons = tierButtons,
	}
end

-- Fresh men at my regiment's camp (UI/FreshMen). In a campaign battle CampaignController says
-- where to go back to.
local fresh = FreshMen.new()
local lapsed = false -- (spawn protection run out: said once)
local function freshMen(info: any, own: any)
	local campaign = Workspace:GetAttribute("MatchMode") == "Campaign"
	if Workspace:GetAttribute("MatchState") ~= "Battle" then
		fresh = FreshMen.new()
		lapsed = false
		return
	end
	local pose = if type(own) == "number" then controllers.SnapshotController.poses()[own] else nil
	if info == nil or pose == nil then
		return
	end
	local lapsedNow = Workspace:GetAttribute(`RegimentLapsed{own}`) == true
	if lapsedNow and not lapsed then
		Toast.show(Strings.FreshMen.Lapsed, 6)
	end
	lapsed = lapsedNow
	for _, r in info.regiments do
		if r.id == own then
			local gun = if r.arms then r.arms.gun else nil
			local key = FreshMen.step(fresh, {
				id = own,
				men = pose.strength,
				full = (r.slots or 2) - 2,
				joining = Workspace:GetAttribute(`RegimentFresh{own}`) == true,
				fixed = gun ~= nil and GunNames.isMortar(gun) and not GunNames.isCarried(gun),
			})
			if key and not (campaign and key == "GoBack") then
				-- (At a campaign's lodge they join him too, but there is no circle round it.)
				local zones = SpawnZone.read(Workspace:GetAttribute("SpawnZone"))
				local x, z = pose.x + info.originX, pose.z + info.originZ
				local safe = key == "Joining"
					and zones ~= nil
					and SpawnZone.at(zones.camps[r.side], zones.radius, x, z) ~= nil
				local words = (Strings.FreshMen :: any)[if safe then "JoiningSafe" else key]
				Toast.show(words, if key == "GoBack" then 7 else 4, if campaign then 0.6 else nil)
			end
		end
	end
end

-- The match banner (10.1), four times a second (its own Heartbeat: it must keep counting down
-- in Deploy and Results, whatever the render loop is doing).
local updateCalls = 0
function HudController.update()
	updateCalls += 1
	local b = banner
	local now = os.clock()
	if b == nil or now - bannerAt < 0.25 then
		return
	end
	bannerAt = now
	local player = Players.LocalPlayer
	local state = Workspace:GetAttribute("MatchState")
	local endsAt = Workspace:GetAttribute("MatchEndsAt")
	local ownSide: number? = nil
	local info = controllers.SnapshotController and controllers.SnapshotController.info()
	local own = player:GetAttribute("RegimentId")
	if info and own then
		for _, r in info.regiments do
			if r.id == own then
				ownSide = r.side
			end
		end
	end
	freshMen(info, own)
	local zone = if state == "Camp" then nil else Workspace:GetAttribute("SpawnZone")
	CampRings.show(
		`{zone}:{Workspace:GetAttribute("BattleMap")}:{ownSide}:{SideColors.orange()}`,
		Current,
		SpawnZone.read(zone),
		ownSide,
		function(side: number): Color3
			return SideColors.get("map", side)
		end
	)
	-- My regiment is wiped out: when it comes back (the server sets the moment).
	local backAt = if type(own) == "number" then Workspace:GetAttribute(`RegimentBack{own}`) else nil
	local backIn = if type(backAt) == "number" then backAt - Workspace:GetServerTimeNow() else nil
	local view = Banner.view({
		state = if type(state) == "string" then state else nil,
		secondsLeft = if type(endsAt) == "number" then endsAt - Workspace:GetServerTimeNow() else 0,
		ownSide = ownSide,
		winner = Workspace:GetAttribute("MatchWinner") :: number?,
		reason = Workspace:GetAttribute("MatchReason") :: string?,
		losses = {
			(Workspace:GetAttribute("MatchLosses1") :: number?) or 0,
			(Workspace:GetAttribute("MatchLosses2") :: number?) or 0,
		},
		lasted = Workspace:GetAttribute("MatchSeconds") :: number?,
		ready = player:GetAttribute("Ready") == true,
		backIn = backIn,
	}, Strings)
	-- In battle the belt's top bar (tickets and clock) replaces the banner, except while my regiment is down.
	-- The field camp: only a player on the field is in the battle (one in camp has the camp's strip).
	local lobby = Workspace:GetAttribute("LobbyOn") == true
	local inBattle = state == "Battle" and (not lobby or own ~= nil)
	local hold: any = nil
	if UIConfig.HUD == "brass" and (controllers.HoldController :: any).on() then
		hold = controllers.HoldController
	else
		local hide: any = (controllers.HoldController :: any).hide
		if hide then
			(hide :: any)()
		end
	end
	-- (Take and Hold asks where it comes back on a panel of its own.)
	b.frame.Visible = state ~= nil
		and (not inBattle or (hold == nil and backIn ~= nil and backIn > 0))
		and not (lobby and (own == nil or state == "Camp"))
	local clock = if type(endsAt) == "number" then endsAt - Workspace:GetServerTimeNow() else 0
	if belt and hold then
		local points, goal, under = hold.score()
		BrassHud.top(belt, inBattle, points[1], points[2], goal, clock, under)
	elseif belt then
		BeltHud.top(
			belt,
			inBattle,
			(Workspace:GetAttribute("Tickets1") :: number?) or 0,
			(Workspace:GetAttribute("Tickets2") :: number?) or 0,
			(Workspace:GetAttribute("TicketsFull") :: number?) or 500,
			clock
		)
	end
	if belt and UIConfig.HUD == "brass" then
		-- My regiment's stamina under my own ribbon (Dec 22), in battle.
		local mine = controllers.InputController and (controllers.InputController :: any).view()
		BrassHud.stamina(
			belt,
			if inBattle and mine then ownSide or 1 else nil,
			if mine then mine.stamina or 100 else 100
		)
		-- Take and Hold: the line about my pair under it (hidden with no pair). Testing only.
		local planLine = UIConfig.AI_PLAN_LINE or Workspace:GetAttribute("ShowAIPlan") == true
		BrassHud.pairLine(
			belt,
			if inBattle and mine and planLine then ownSide or 1 else nil,
			if hold and planLine then (hold :: any).pairWords() else nil
		)
	end
	if belt and UIConfig.HUD == "brass" and info then
		-- The map: every regiment standing, from where I stand (or my camera).
		local cam = Workspace.CurrentCamera
		local character = player.Character
		local me = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local at = if me then me.Position elseif cam then cam.CFrame.Position else Vector3.zero
		local look = if cam then cam.CFrame.LookVector else Vector3.zAxis
		local poses = controllers.SnapshotController.poses()
		local dots: { BrassHud.Dot } = {}
		local mineAt: Vector3? = nil
		for _, r in info.regiments do
			local p = poses[r.id]
			if p and p.strength > 0 then
				if r.id == own then
					mineAt = Vector3.new(p.x + info.originX, 0, p.z + info.originZ)
				end
				table.insert(
					dots,
					{ id = r.id, x = p.x + info.originX, z = p.z + info.originZ, side = r.side, mine = r.id == own }
				)
			end
		end
		if hold then
			for k, n in hold.marks() do
				table.insert(dots, { id = -k, x = n.x, z = n.z, side = n.side, mine = false, node = true })
			end
			local eye = if cam then cam.CFrame.Position else at
			BrassHud.showPlates(belt, not hold.update(inBattle, ownSide or 1, mineAt, backIn, eye))
		end
		BrassHud.map(belt, dots, at.X, at.Z, look.X, look.Z)
	end
	b.title.Text = view.title
	b.lines.Text = table.concat(view.lines, "\n")
	b.lines.Visible = #view.lines > 0
	b.ready.Visible = view.showReady
	b.ready.Text = view.readyText
	b.ready.Active = view.readyText == Strings.Match.Ready
	local alone = #Players:GetPlayers() <= 1
	b.sizes.Visible = state == "Deploy" and alone
	local view3d = Workspace.CurrentCamera
	-- The tier rows need 500 px (their caption and five buttons): on a phone, where half the screen is
	-- less, the box is that wide and the scale below makes it fit.
	b.limit.MinSize = Vector2.new(if b.sizes.Visible then DEPLOY_WIDE else 260, 0)
	if b.sizes.Visible and view3d then
		-- Its height unscaled, as laid out now (a long title wraps on a phone), against the room
		-- between the top bar's inset and the plates.
		local tall = b.frame.AbsoluteSize.Y / math.max(b.scale.Scale, 0.01)
		local room = view3d.ViewportSize.Y - GuiService:GetGuiInset().Y - DEPLOY_BELOW - Theme.Padding
		if tall > 0 then
			b.scale.Scale = math.clamp(room / tall, DEPLOY_SMALLEST, 1)
		end
	else
		b.scale.Scale = 1
	end
	local mine = ownSide or 1
	for which = 1, 2 do
		b.tierRows[which].Visible = state == "Deploy" and alone
		local side = if which == 1 then mine else 3 - mine
		local current = Workspace:GetAttribute(`Tier{side}`)
		for tier, button in b.tierButtons[which] do
			local on = tier == current
			skin(button, on)
		end
	end
	local current = Workspace:GetAttribute("RegimentSize")
	for n, button in b.sizeButtons do
		local on = n == current
		skin(button, on)
	end
end

-- For checks: how often the loop has asked for the banner.
function HudController.updateCalls(): number
	return updateCalls
end

-- For checks: the banner's texts.
function HudController.bannerText(): string
	local b = banner
	if b == nil then
		return ""
	end
	return b.title.Text .. (if b.lines.Visible then " / " .. b.lines.Text else "")
end

local function makeButton(id: string, order: number, parent: Frame): TextButton
	local b = Instance.new("TextButton")
	b.Name = id
	b.LayoutOrder = order
	b.AutoButtonColor = true
	b.BackgroundColor3 = Theme.Colors.Surface
	b.TextColor3 = Theme.Colors.Text
	b.Font = Theme.Fonts.Body
	b.TextSize = Theme.TextSizes.Body
	b.TextWrapped = true
	b.Text = ""
	local corner = Instance.new("UICorner")
	corner.CornerRadius = Theme.Corner
	corner.Parent = b
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Theme.Colors.Stroke
	stroke.Thickness = 1
	stroke.Parent = b
	local size = Instance.new("UISizeConstraint")
	size.MinSize = Vector2.new(Theme.Touch.Min, Theme.Touch.Battle)
	size.Parent = b
	b.Activated:Connect(function()
		local handler = pressHandler
		if handler and b.Active then
			handler(id, args[id])
		end
	end)
	b.Parent = parent
	return b
end

local function build()
	local screen = Instance.new("ScreenGui")
	screen.Name = "BattleHud"
	screen.DisplayOrder = Theme.DisplayOrder.Hud
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = false
	screen.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	screen.Enabled = false

	local frame = Instance.new("Frame")
	frame.Name = "ContextBar"
	frame.AnchorPoint = Vector2.new(0.5, 1)
	frame.Position = UDim2.new(0.5, 0, 1, -Theme.Padding)
	frame.BackgroundColor3 = Theme.Colors.Background
	frame.BackgroundTransparency = 0.25
	local corner = Instance.new("UICorner")
	corner.CornerRadius = Theme.Corner
	corner.Parent = frame
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, Theme.Padding)
	padding.PaddingBottom = UDim.new(0, Theme.Padding)
	padding.PaddingLeft = UDim.new(0, Theme.Padding)
	padding.PaddingRight = UDim.new(0, Theme.Padding)
	padding.Parent = frame
	local g = Instance.new("UIGridLayout")
	g.CellPadding = UDim2.new(0, Theme.Padding, 0, Theme.Padding)
	g.SortOrder = Enum.SortOrder.LayoutOrder
	g.HorizontalAlignment = Enum.HorizontalAlignment.Center
	g.Parent = frame
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(1100, math.huge)
	limit.Parent = frame
	frame.Parent = screen

	for i, id in ContextBar.ORDER do
		buttons[id] = makeButton(id, i, frame)
	end
	gui, bar, grid = screen, frame, g
	buildCard(screen)
	buildBanner(screen)
	layout()
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui", 10)
	-- The belt HUD replaces the text bar and the old card (they stay built for the checks, hidden).
	frame.Visible = false
	if card then
		card.frame.Visible = false
	end
	belt = BeltHud.build(screen.Parent :: Instance, function(id: string, arg: any?)
		if id == "Settings" then
			LobbyPanels.open("Settings")
			return
		end
		local handler = pressHandler
		if handler then
			handler(id, if arg ~= nil then arg else args[id])
		end
	end)
end

-- A short hint above the plates for `seconds` (nil text: back to the resting hint).
local hintToken = 0
function HudController.hint(text: string?, seconds: number?)
	local h = belt
	if h == nil then
		return
	end
	hintToken += 1
	local token = hintToken
	BeltHud.hint(h, text)
	if text and seconds then
		task.delay(seconds, function()
			if token == hintToken then
				BeltHud.hint(h, nil)
			end
		end)
	end
end

-- What a press does (InputController sets it).
function HudController.onPress(handler: (id: string, arg: any?) -> ())
	pressHandler = handler
end

-- Shows or hides the bar (no regiment, no bar).
function HudController.setVisible(visible: boolean)
	if gui then
		gui.Enabled = visible
	end
	if belt then
		belt.gui.Enabled = visible
	end
end

-- A regiment of mine with other weapons than the last: says what they are, once.
local told = ""
local function tellArms(view: ContextBar.View)
	local arms: any = view.arms or {}
	local slot = if arms.musket then "musket" elseif arms.carbine then "carbine" else "blade"
	local item = Arms.get(arms[slot])
	if item == nil or not view.canOrder then
		return
	end
	local tier = (view.armTiers and view.armTiers[slot]) or WeaponStats.STANDARD
	local words = `{WeaponStats.tierName(tier)} {string.lower(item.name)}`
	if words ~= told then
		told = words
		HudController.hint(Strings.format((Strings.Belt :: any).Carries, { weapon = words }), 5)
	end
end

-- Redraws labels and states from the model. Cheap: call it when anything on the bar changes.
function HudController.refresh(view: ContextBar.View)
	lastView = view
	tellArms(view)
	if belt then
		BeltHud.refresh(belt, view, lastReload >= 1)
	end
	for _, model in ContextBar.buttons(view, Strings) do
		local b = buttons[model.id]
		if b then
			if b.Text ~= model.label then
				b.Text = model.label
			end
			b.Active = model.enabled
			b.AutoButtonColor = model.enabled
			b.BackgroundColor3 = if not model.enabled
				then Theme.Colors.Disabled
				elseif model.on then Theme.Colors.SurfaceOn
				else Theme.Colors.Surface
			b.TextColor3 = if model.enabled then Theme.Colors.Text else Theme.Colors.TextDim
			args[model.id] = model.arg
		end
	end
end

-- Redraws the regiment card (cheap: call it a few times a second).
function HudController.card(view: Card.View)
	local c = card
	if c == nil then
		return
	end
	cardDraws += 1
	local strings = Strings.Card :: any
	c.strengthFill.Size = UDim2.fromScale(view.strength, 1)
	c.strengthText.Text = Strings.format(strings.Strength, { n = view.men })
	c.moraleFill.Size = UDim2.fromScale(view.morale, 1)
	local stateKey = view.stance or view.moraleState
	local state = (Strings.Morale :: any)[stateKey] or stateKey
	c.moraleText.Text = `{Strings.format(strings.Morale, { n = view.moraleValue })} · {state}`
	c.reloadFill.Size = UDim2.fromScale(view.reload, 1)
	c.reloadText.Text = if view.reload >= 1 then strings.Loaded else strings.Reload
	local h = belt
	if h then
		local id = Players.LocalPlayer:GetAttribute("RegimentId")
		local snapshots = controllers.SnapshotController
		local mask: { boolean }? = nil
		if type(id) == "number" and snapshots ~= nil then
			mask = snapshots.alive(id)
		end
		-- From the deployed strength, not men / share: wiped out, that gave "0 of 0 men" (Dec 22).
		local full = if view.full > 0 then view.full else view.men
		BeltHud.card(h, view.men, full, mask, view.morale, view.stance or view.moraleState, view.reload)
		if (view.reload >= 1) ~= (lastReload >= 1) and lastView then
			BeltHud.refresh(h, lastView, view.reload >= 1)
		end
	end
	lastReload = view.reload
	for _, icon in view.icons do
		local chip = c.icons[icon.key]
		if chip then
			chip.Visible = icon.on
		end
	end
end

-- For checks: the regiment card's frame, and how many times it has been drawn.
function HudController.cardFrame(): Frame?
	return if card then card.frame else nil
end

function HudController.cardDraws(): number
	return cardDraws
end

-- For checks: the bar's buttons by id.
function HudController.buttons(): { [string]: TextButton }
	return buttons
end

function HudController.init(c: { [string]: any })
	controllers = c
	controllersRef = c
end

-- Where the first battles' prompt line goes, in pixels of the safe area (TutorialController).
function HudController.promptAt(): any
	return if belt and UIConfig.HUD == "brass" then BrassHud.promptAt(belt) else nil
end

-- The order plates and their neighbours show (not in camp, not under the respawn panel).
function HudController.ordersShown(): boolean
	return belt ~= nil and belt.gui.Enabled and (belt.platesShown ~= false)
end

-- Are my regiment's muskets loaded?
function HudController.loaded(): boolean
	return lastReload >= 1
end

function HudController.start()
	build()
	-- "Officer near: loading faster" (the server sets it while I stand with my men).
	local me = Players.LocalPlayer
	local function near()
		if belt and UIConfig.HUD == "brass" then
			BrassHud.officerNear(belt, me:GetAttribute("OfficerNear") == true)
		end
	end
	me:GetAttributeChangedSignal("OfficerNear"):Connect(near)
	near()
	RunService.Heartbeat:Connect(HudController.update)
	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(layout)
	end
end

return HudController
