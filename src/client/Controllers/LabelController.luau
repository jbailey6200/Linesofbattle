--!strict
--[[
	LabelController (bible 7B.20): combat words that float briefly over a regiment (CHARGE!,
	BRACED, FALTERED, DISORDERED, ROUTING, RALLIED, FLANKED!, ENFILADE!, IN COVER), at most one per regiment per 2 s (Render/Words).
	- One BillboardGui per regiment, built at battle start and reused: an Attachment on Terrain
	  follows the regiment's center each frame, and a word fades out with a Quad tween.
	- SnapshotController feeds it Charge and MoraleState records and each snapshot's flags, and
	  calls update() from the one RenderStepped loop.
	The floating "Player's X" name labels come with slot owners and looks (9B).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local SnapshotCodec = require(ReplicatedStorage.Shared.Net.SnapshotCodec)
local Strings = require(ReplicatedStorage.Shared.Strings)
local Theme = require(script.Parent.Parent.UI.Theme)
local Words = require(script.Parent.Parent.Render.Words)

local LabelController = {}

local HEIGHT = 14
local FADE = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

type Label = { attachment: Attachment, gui: BillboardGui, text: TextLabel, shownAt: number, tween: Tween? }

local labels: { [number]: Label } = {}
local throttle: Words.Throttle = {}
local morale: { [number]: string } = {}
local flags: { [number]: number } = {}
local folder: Folder? = nil
local status: { [number]: { [string]: number } } = {} -- for the regiment card (Render/Card)
local shown = 0

local function container(): Folder
	if folder == nil then
		local f = Instance.new("Folder")
		f.Name = "CombatWords"
		f.Parent = Players.LocalPlayer:WaitForChild("PlayerGui", 10)
		folder = f
	end
	return folder :: Folder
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

function LabelController.battleStarted(regiments: { any })
	for _, label in labels do
		label.gui:Destroy()
		label.attachment:Destroy()
	end
	table.clear(labels)
	table.clear(throttle)
	table.clear(morale)
	table.clear(flags)
	table.clear(status)
	for _, r in regiments do
		labels[r.id] = make(r.id)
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
	for id, label in labels do
		if label.gui.Enabled then
			local pose = poses[id]
			if pose then
				label.attachment.Position = Vector3.new(pose.x + info.originX, 0, pose.z + info.originZ)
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

function LabelController.init(_controllers: { [string]: any }) end

function LabelController.start() end

return LabelController
