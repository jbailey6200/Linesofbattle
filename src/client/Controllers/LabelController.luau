--!strict
--[[
	LabelController (bible 7B.20): combat words that float briefly over a regiment (CHARGE!,
	BRACED, FALTERED, DISORDERED, ROUTING, RALLIED, FLANKED!, ENFILADE!, IN COVER), at most one per regiment per 2 s (Render/Words).
	- One BillboardGui per regiment, built at battle start and reused: an Attachment on Terrain
	  follows the regiment's center each frame, and a word fades out with a Quad tween.
	- SnapshotController feeds it Charge and MoraleState records and each snapshot's flags, and
	  calls update() from the one RenderStepped loop.
	- Name plates (bible 1.1, 8.5, Jeremy Dec 21): over every regiment its name ("Jeremy's Regiment" for a
	  player's, a plain name for the AI's) with a small strength bar. Its colour says whose it is to me
	  (SideColors.plate); my own also stand on a navy plaque with a brass edge, and of several the one my
	  orders go to is all brass.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local Brigade = require(ReplicatedStorage.Shared.Campaign.Brigade)
local Current = require(ReplicatedStorage.Shared.Maps.Current)
local SnapshotCodec = require(ReplicatedStorage.Shared.Net.SnapshotCodec)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Ranks = require(ReplicatedStorage.Shared.Lobby.Ranks)
local RegimentNames = require(ReplicatedStorage.Shared.Lobby.RegimentNames)
local Strings = require(ReplicatedStorage.Shared.Strings)
local SideColors = require(script.Parent.Parent.UI.SideColors)
local Theme = require(script.Parent.Parent.UI.Theme)
local Words = require(script.Parent.Parent.Render.Words)

local LabelController = {}

local HEIGHT = 14
local FADE = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

type Label = { attachment: Attachment, gui: BillboardGui, text: TextLabel, shownAt: number, tween: Tween? }

local labels: { [number]: Label } = {}
type Plate = {
	attachment: Attachment,
	gui: BillboardGui,
	fill: Frame,
	full: number,
	name: TextLabel,
	plaque: Frame,
	edge: UIStroke,
	outline: UIStroke,
	side: number,
	role: string?,
	owner: Player?, -- whose it is, as last heard
}
local plates: { [number]: Plate } = {}
local PLATE_W, PLATE_H = 220, 34
local INK = Color3.fromHex("15171A")
local NAVY, BRASS = Color3.fromHex("1C2433"), Color3.fromHex("E2B84E")

-- "Capt. Jeremy's Regiment", or "3rd Line" or "7th Battery" for a bot's.
local function title(player: Player?, id: number, role: string?): string
	local s = Strings.Labels :: any
	return if player
		then Strings.format(
			s.Owned,
			{ name = player.DisplayName, rank = Ranks.get(player:GetAttribute("OfficerRank")).short }
		)
		else RegimentNames.plain(id, role, Workspace:GetAttribute("CampaignBattle"), Strings)
end

local mySide: number? = nil -- in this battle; kept while my regiment is on its way back

-- The regiments I command, and the one my orders go to.
local function commanded(): ({ number }, number?)
	local me = Players.LocalPlayer
	local ids = Brigade.read(me:GetAttribute("Brigade"))
	local active = me:GetAttribute("RegimentId")
	if #ids == 0 and type(active) == "number" then
		ids = { active }
	end
	return ids, if type(active) == "number" then active else nil
end

-- With several regiments of my own (Campaign/Brigade) "Capt. Jeremy's Regiment" stood over each of them:
-- they are named as on their buttons.
local function dress(p: Plate, id: number)
	local ids, active = commanded()
	local several = #ids > 1 and table.find(ids, id) or nil
	local whose = RegimentNames.whose(id, p.side, ids, mySide)
	local chosen = several ~= nil and active == id
	p.name.Text = if several then `{several} · {title(nil, id, p.role)}` else title(p.owner, id, p.role)
	local hex = SideColors.plate(SideColors.orange(), whose, p.side)
	local colour = if hex == "" then Theme.Colors.Text else Color3.fromHex(hex)
	p.name.TextColor3 = if chosen then INK else colour
	p.outline.Enabled = not chosen
	p.plaque.Visible = whose == "own"
	p.plaque.BackgroundColor3 = if chosen then BRASS else NAVY
	p.edge.Color = if chosen then INK else BRASS
	p.fill.BackgroundColor3 = if whose == "own" or whose == "friend"
		then colour
		else SideColors.get("bar", p.side, Theme.Colors.Text)
end

-- Whose side I am on, and every plate after it.
local function dressAll()
	local ids = commanded()
	local first = if ids[1] then plates[ids[1]] else nil
	if first then
		mySide = first.side
	end
	for id, p in plates do
		dress(p, id)
	end
end

local throttle: Words.Throttle = {}
local morale: { [number]: string } = {}
local flags: { [number]: number } = {}
local status: { [number]: { [string]: number } } = {} -- for the regiment card (Render/Card)
local shown = 0

-- Straight into PlayerGui: a Folder there is thrown away at every respawn (the march out is one), and took every plate
-- with it; a gui with ResetOnSpawn off stays.
local function container(): Instance
	return Players.LocalPlayer:WaitForChild("PlayerGui", 10) :: Instance
end

local function plate(r: any, owners: { any }?): Plate
	local a = Instance.new("Attachment")
	a.Name = `Plate{r.id}`
	a.Parent = Workspace.Terrain
	local gui = Instance.new("BillboardGui")
	gui.Name = `Plate{r.id}`
	gui.Adornee = a
	gui.Size = UDim2.fromOffset(PLATE_W, PLATE_H)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 10, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 900
	gui.ResetOnSpawn = false
	local name = Instance.new("TextLabel")
	name.BackgroundTransparency = 1
	name.Size = UDim2.new(1, 0, 0, 22)
	name.Font = Enum.Font.Bodoni
	name.TextSize = 18
	name.TextStrokeTransparency = 1
	local outline = Instance.new("UIStroke")
	outline.Thickness = 1.6
	outline.Color = INK
	outline.Parent = name
	-- Behind my own regiment's name, as wide as the name.
	local plaque = Instance.new("Frame")
	plaque.Name = "Plaque"
	plaque.BorderSizePixel = 0
	plaque.BackgroundTransparency = 0.1
	plaque.AnchorPoint = Vector2.new(0.5, 0)
	plaque.Position = UDim2.fromScale(0.5, 0)
	plaque.Size = UDim2.fromOffset(PLATE_W, 22)
	plaque.Visible = false
	plaque.ZIndex = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 4)
	corner.Parent = plaque
	local edge = Instance.new("UIStroke")
	edge.Thickness = 1.5
	edge.Color = BRASS
	edge.Parent = plaque
	plaque.Parent = gui
	local function fit()
		plaque.Size = UDim2.fromOffset(math.min(PLATE_W - 4, name.TextBounds.X + 18), 22)
	end
	name:GetPropertyChangedSignal("TextBounds"):Connect(fit)
	local who: Player? = nil
	for _, o in owners or {} do
		if o.regiment == r.id then
			local player = Players:GetPlayerByUserId(o.userId)
			who = player
		end
	end
	-- The field camp hands regiments over mid-battle: Owner<id> (a userId) says who has it now.
	local now = Workspace:GetAttribute(`Owner{r.id}`)
	if type(now) == "number" then
		local player = Players:GetPlayerByUserId(now)
		who = player or who
	end
	name.Parent = gui
	local back = Instance.new("Frame")
	back.BorderSizePixel = 0
	back.BackgroundColor3 = INK
	back.BackgroundTransparency = 0.3
	back.AnchorPoint = Vector2.new(0.5, 0)
	back.Position = UDim2.new(0.5, 0, 0, 24)
	back.Size = UDim2.fromOffset(90, 5)
	back.Parent = gui
	local fill = Instance.new("Frame")
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(1, 1)
	fill.Parent = back
	gui.Parent = container()
	return {
		attachment = a,
		gui = gui,
		fill = fill,
		full = math.max(1, (r.slots or 82) - 2),
		name = name,
		plaque = plaque,
		edge = edge,
		outline = outline,
		side = r.side,
		role = r.role,
		owner = who,
	}
end

local function make(regimentId: number): Label
	local a = Instance.new("Attachment")
	a.Name = `Words{regimentId}`
	a.Parent = Workspace.Terrain
	local gui = Instance.new("BillboardGui")
	gui.Name = `Words{regimentId}`
	gui.Adornee = a
	gui.Size = UDim2.fromOffset(240, 40)
	gui.StudsOffsetWorldSpace = Vector3.new(0, HEIGHT, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 700
	gui.ResetOnSpawn = false
	gui.Enabled = false
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Theme.Fonts.Title
	text.TextSize = Theme.TextSizes.Title
	text.TextColor3 = Theme.Colors.Text
	text.Text = ""
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = Theme.Colors.Background
	stroke.Parent = text
	text.Parent = gui
	gui.Parent = container()
	return { attachment = a, gui = gui, text = text, shownAt = -math.huge, tween = nil }
end

-- Floats a word over a regiment (if its 2 s window allows).
function LabelController.say(regimentId: number, key: Words.Key)
	local label = labels[regimentId]
	local now = os.clock()
	if label == nil or not Words.allow(throttle, regimentId, now) then
		return
	end
	if label.tween then
		label.tween:Cancel()
	end
	label.text.Text = (Strings.Words :: any)[key] or key
	label.text.TextTransparency = 0
	label.gui.Enabled = true
	label.shownAt = now
	label.tween = nil
	shown += 1
	Players.LocalPlayer:SetAttribute("CombatWords", shown)
	Players.LocalPlayer:SetAttribute("LastCombatWord", `{regimentId}:{key}`)
end

function LabelController.battleStarted(regiments: { any }, owners: { any }?)
	for _, label in labels do
		label.gui:Destroy()
		label.attachment:Destroy()
	end
	table.clear(labels)
	for _, p in plates do
		p.gui:Destroy()
		p.attachment:Destroy()
	end
	table.clear(plates)
	table.clear(throttle)
	table.clear(morale)
	table.clear(flags)
	table.clear(status)
	for _, r in regiments do
		labels[r.id] = make(r.id)
		plates[r.id] = plate(r, owners)
	end
	mySide = nil
	dressAll()
end

-- Keeps name plates from covering each other when one regiment stands behind another: the nearer
-- plate keeps its place and a plate that would overlap it on screen moves up a plate's height
-- (SizeOffset is in plate heights), up to three steps.
type Stacked = { gui: BillboardGui, x: number, y: number, depth: number }
local stack: { Stacked } = {}
local function unstack()
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	table.clear(stack)
	for _, p in plates do
		if p.gui.Enabled then
			local at, onScreen = camera:WorldToViewportPoint(p.attachment.WorldPosition + Vector3.new(0, 10, 0))
			if onScreen then
				table.insert(stack, { gui = p.gui, x = at.X, y = at.Y, depth = at.Z })
			else
				p.gui.SizeOffset = Vector2.zero
			end
		end
	end
	table.sort(stack, function(a: Stacked, b: Stacked): boolean
		return a.depth < b.depth
	end)
	for i, e in stack do
		local step = 0
		local placed = true
		while placed and step < 3 do
			placed = false
			for j = 1, i - 1 do
				local o = stack[j]
				local oy = o.y - (o.gui.SizeOffset.Y * PLATE_H)
				local ey = e.y - step * PLATE_H
				if math.abs(e.x - o.x) < PLATE_W * 0.9 and math.abs(ey - oy) < PLATE_H then
					step += 1
					placed = true
					break
				end
			end
		end
		e.gui.SizeOffset = Vector2.new(0, step)
	end
end

-- Fire words (7B.23): ENFILADE! on the shooter, FLANKED! and IN COVER on the target.
function LabelController.fire(from: number, to: number, band: string?, cover: number?, raking: boolean?)
	local now = os.clock()
	for _, said in Words.fromFire(from, to, band, cover, raking) do
		local s = status[said.regiment] or {}
		s[said.key] = now
		status[said.regiment] = s
		LabelController.say(said.regiment, said.key)
	end
end

-- When each fire word was last seen on a regiment (the card lights its icons from it).
function LabelController.status(regimentId: number): { [string]: number }
	return status[regimentId] or {}
end

function LabelController.charge(rec: { regiment: number, target: number, what: string })
	local key = Words.fromCharge(rec.what)
	if key then
		LabelController.say(rec.regiment, key)
	end
end

function LabelController.morale(regimentId: number, state: string)
	local key = Words.fromMorale(morale[regimentId], state)
	morale[regimentId] = state
	if key then
		LabelController.say(regimentId, key)
	end
end

function LabelController.snapshot(snap: SnapshotCodec.Snapshot)
	for _, r in snap.regiments do
		local previous = flags[r.id]
		flags[r.id] = r.flags
		if previous ~= nil then
			local key = Words.fromFlags(previous, r.flags, SnapshotCodec.FLAGS.disordered)
			if key then
				LabelController.say(r.id, key)
			end
		end
	end
end

-- Each frame: follow the regiments, fade words that have been up long enough.
function LabelController.update(poses: { [number]: any }, info: any)
	local now = os.clock()
	for id, p in plates do
		local pose = poses[id]
		if pose then
			local x, z = pose.x + info.originX, pose.z + info.originZ
			p.attachment.Position = Vector3.new(x, Current.height(x, z), z)
			p.fill.Size = UDim2.fromScale(math.clamp(pose.strength / p.full, 0, 1), 1)
			p.gui.Enabled = pose.strength > 0
		end
	end
	unstack()
	for id, label in labels do
		if label.gui.Enabled then
			local pose = poses[id]
			if pose then
				local x, z = pose.x + info.originX, pose.z + info.originZ
				label.attachment.Position = Vector3.new(x, Current.height(x, z), z) -- (on a hill too)
			end
			if label.tween == nil and now - label.shownAt >= Words.SHOW_SECONDS then
				local tween = TweenService:Create(label.text, FADE, { TextTransparency = 1 })
				label.tween = tween
				tween.Completed:Connect(function(state: Enum.PlaybackState)
					if state == Enum.PlaybackState.Completed then
						label.gui.Enabled = false
						label.tween = nil
					end
				end)
				tween:Play()
			end
		end
	end
end

-- For checks: how many regiments have a label, and words shown so far.
function LabelController.stats(): (number, number)
	local n = 0
	for _ in labels do
		n += 1
	end
	return n, shown
end

-- "3rd Line": a regiment's plain name, as on its plate and its button.
function LabelController.nameOf(id: number): string?
	local p = plates[id]
	return if p then title(nil, id, p.role) else nil
end

function LabelController.init(_controllers: { [string]: any }) end

function LabelController.start()
	-- A regiment changed hands (the field camp's Play and Leave): its plate's name follows.
	local function rename(id: number?)
		local p = if id then plates[id] else nil
		if id == nil or p == nil then
			return
		end
		local userId = Workspace:GetAttribute(`Owner{id}`)
		p.owner = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
		dress(p, id)
	end
	-- The names and strength bars take the side colours setting at once.
	SideColors.changed(dressAll)
	for _, name in { "Brigade", "RegimentId" } do
		Players.LocalPlayer:GetAttributeChangedSignal(name):Connect(dressAll)
	end
	Workspace:GetAttributeChangedSignal("CampaignBattle"):Connect(dressAll) -- (it names regiments)
	Workspace.AttributeChanged:Connect(function(key: string)
		rename(tonumber(string.match(key, "^Owner(%d+)$")))
	end)
	-- Rebuilt as another unit type (SoldierRenderer rebuilds its men).
	Remotes.event("RegimentLook").OnClientEvent:Connect(function(id: any, _look: any, role: any, slots: any)
		local p = if type(id) == "number" then plates[id] else nil
		if p and type(role) == "string" then
			p.role = role
			if type(slots) == "number" then
				p.full = math.max(1, slots - 2)
			end
			rename(id)
		end
	end)
end

return LabelController
