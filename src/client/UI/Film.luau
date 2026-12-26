--!strict
--[[
	Film: the campaign's scenes and spoken lines (Config/CampaignScenes).
	- play: a scene. Black bars above and below, whoever speaks and his words in the lower one (UI/Speaker), a Skip button (or Space,
	  Enter, B on a gamepad), the camera on its shots, and every other screen of ours hidden till the end.
	- say: one line in the middle of a battle, he and his words over the order plates. A line doesn't cut
	  another off: it waits for its turn, and is dropped if that comes too late.
	The voice is the line's clip, at the Sound setting's volume; with no clip there is the subtitle alone.
	The music goes down while somebody speaks.
]]

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local CampaignScenes = require(ReplicatedStorage.Shared.Config.CampaignScenes)
local Current = require(ReplicatedStorage.Shared.Maps.Current)
local Strings = require(ReplicatedStorage.Shared.Strings)
local MusicPlayer = require(script.Parent.Parent.Sound.MusicPlayer)
local SoundPlayer = require(script.Parent.Parent.Sound.SoundPlayer)
local Sheet = require(script.Parent.Sheet)
local Speaker = require(script.Parent.Speaker)
local Theme = require(script.Parent.Theme)

local Film = {}

local BOLD = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local CREAM = Color3.fromHex("EFE6D0")
local BRASS = Color3.fromHex("C99A3B")
local VOICE = 1.1 -- the clips are all recorded at -16 LUFS
local LINGER = 0.5 -- seconds a subtitle stays after the voice
local LATE = 5 -- seconds a line in battle may wait for its turn
local BESIDE = 0.375 -- how far across the screen the regiments' buttons reach (BrigadeController)
local SAY_AT = 0.6 -- how far down the screen its foot is: where the campaign's notes come up (Toast)

type Scene = {
	shots: { CampaignScenes.Shot },
	lines: { [string]: CampaignScenes.Line },
	where: (of: string) -> (number, number),
	index: number,
	from: number,
	spoken: boolean,
	gone: boolean,
	go: () -> (),
	done: () -> (),
	camera: (frame: CFrame?) -> (),
	gui: ScreenGui,
	words: Frame, -- where he and his words go
	k: number,
	hidden: { [ScreenGui]: boolean },
}

local scene: Scene? = nil
local voice: Sound? = nil
local waiting: { line: CampaignScenes.Line, at: number }? = nil
local strip: ScreenGui? = nil
local quietAt = -math.huge -- when the line being spoken in battle is over

local function hush()
	if voice then
		voice:Destroy()
		voice = nil
	end
end

-- Fetches a battle's clips ahead and dresses its speakers, so that nobody starts late.
function Film.load(lines: { [string]: CampaignScenes.Line })
	Speaker.load(lines)
	local clips: { Instance } = {}
	for _, line in lines do
		if line.clip then
			local s = Instance.new("Sound")
			s.SoundId = line.clip
			table.insert(clips, s)
		end
	end
	task.spawn(function()
		pcall(ContentProvider.PreloadAsync, ContentProvider, clips)
		for _, s in clips do
			s:Destroy()
		end
	end)
end

local function speak(line: CampaignScenes.Line)
	hush()
	MusicPlayer.speech(line.seconds)
	if line.clip == nil or line.clip == "" then
		return
	end
	local s = Instance.new("Sound")
	s.Name = "Voice"
	s.SoundId = line.clip
	s.Volume = VOICE
	s.SoundGroup = SoundPlayer.group("Battle")
	s.Parent = SoundPlayer.group("Battle")
	s:Play()
	voice = s
end

local function screen(name: string, order: number): ScreenGui
	local g = Instance.new("ScreenGui")
	g.Name = name
	g.ResetOnSpawn = false
	g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	g.DisplayOrder = order
	return g
end

-- ── A scene ──────────────────────────────────────────────────────────────────────────────────

function Film.playing(): boolean
	return scene ~= nil
end

local function finish(s: Scene)
	if scene ~= s then
		return
	end
	scene = nil
	hush()
	Speaker.clear()
	MusicPlayer.speech(0)
	s.gui:Destroy()
	for g in s.hidden do
		if g.Parent then
			g.Enabled = true
		end
	end
	s.camera(nil)
	if not s.gone then
		s.gone = true
		s.go()
	end
	s.done()
end

function Film.skip()
	if scene then
		finish(scene)
	end
end

local function build(): (ScreenGui, Frame, number)
	local g = screen("Film", Theme.DisplayOrder.Modal + 20)
	g.ScreenInsets = Enum.ScreenInsets.None -- the bars reach the glass's edges
	local view = workspace.CurrentCamera.ViewportSize
	local k = math.clamp(view.Y / 600, 0.8, 1.7)
	local low = math.max(62 * k, view.Y * 0.16)
	-- Takes the taps and clicks: none of them is an order.
	local cover = Instance.new("TextButton")
	cover.Name = "Cover"
	cover.Text = ""
	cover.AutoButtonColor = false
	cover.Selectable = false
	cover.BackgroundTransparency = 1
	cover.Size = UDim2.fromScale(1, 1)
	cover.Parent = g
	for _, b in { { 0, view.Y * 0.1 }, { 1, low } } do
		local bar = Instance.new("Frame")
		bar.Name = "Bar"
		bar.BorderSizePixel = 0
		bar.BackgroundColor3 = Color3.new(0, 0, 0)
		bar.AnchorPoint = Vector2.new(0, b[1])
		bar.Position = UDim2.fromScale(0, b[1])
		bar.Size = UDim2.new(1, 0, 0, b[2])
		bar.Parent = g
		local edge = Instance.new("Frame") -- a thin brass line along the picture
		edge.Name = "Edge"
		edge.BorderSizePixel = 0
		edge.BackgroundColor3 = BRASS
		edge.AnchorPoint = Vector2.new(0, 1 - b[1])
		edge.Position = UDim2.fromScale(0, 1 - b[1])
		edge.Size = UDim2.new(1, 0, 0, math.max(1, math.round(1.5 * k)))
		edge.Parent = bar
	end
	local t = Instance.new("Frame")
	t.Name = "Words"
	t.BackgroundTransparency = 1
	t.AnchorPoint = Vector2.new(0, 1)
	t.Position = UDim2.new(0.11, 0, 1, -4)
	t.Size = UDim2.fromOffset(math.round(view.X * 0.81 - math.max(76, 84 * k) - 12), math.round(low - 4))
	t.Parent = g
	local skip = Instance.new("ImageButton")
	skip.Name = "Skip"
	skip.BorderSizePixel = 0
	skip.BackgroundColor3 = Color3.fromHex("1C2433")
	skip.AnchorPoint = Vector2.new(1, 0.5)
	skip.Position = UDim2.new(0.92, 0, 1, -low / 2)
	skip.Size = UDim2.fromOffset(math.max(76, 84 * k), math.max(44, 38 * k))
	if Sheet.has("buttonNavy") then
		skip.BackgroundTransparency = 1
		Sheet.slice(skip, "buttonNavy", 12)
	end
	local name = Instance.new("TextLabel")
	name.BackgroundTransparency = 1
	name.FontFace = BOLD
	name.TextColor3 = CREAM
	name.TextSize = math.round(14 * k)
	name.Text = Strings.Campaign.Skip
	name.Size = UDim2.fromScale(1, 1)
	name.Parent = skip
	skip.Activated:Connect(Film.skip)
	skip.Parent = g
	g.Parent = Players.LocalPlayer:WaitForChild("PlayerGui", 10)
	return g, t, k
end

--[[
	where: the map place of a shot's `of`. camera: takes the view (CameraController.film), nil gives it
	back. go: a shot marked `go` begins, or it was skipped before one did. done: over, or skipped.
]]
function Film.play(
	shots: { CampaignScenes.Shot },
	lines: { [string]: CampaignScenes.Line },
	where: (of: string) -> (number, number),
	camera: (frame: CFrame?) -> (),
	go: () -> (),
	done: () -> ()
)
	Film.skip()
	if #shots == 0 then
		go()
		done()
		return
	end
	waiting = nil
	if strip then
		Speaker.clear()
		strip:Destroy()
		strip = nil
	end
	local g, t, k = build()
	scene = {
		shots = shots,
		lines = lines,
		where = where,
		index = 0,
		from = -math.huge,
		spoken = false,
		gone = false,
		go = go,
		done = done,
		camera = camera,
		gui = g,
		words = t,
		k = k,
		hidden = {},
	}
end

local function spot(s: Scene, shot: CampaignScenes.Shot, p: CampaignScenes.Spot): Vector3
	local ox, oz = 0, 0
	if shot.of then
		ox, oz = s.where(shot.of)
	end
	local x, z = ox + p[1], oz + p[3]
	return Vector3.new(x, Current.height(x, z) + p[2], z)
end

local function stepScene(s: Scene, now: number)
	local shot = s.shots[s.index]
	if shot == nil or now - s.from >= shot.seconds then
		s.index += 1
		s.from = now
		s.spoken = false
		Speaker.clear()
		s.words:ClearAllChildren()
		shot = s.shots[s.index]
		if shot == nil then
			finish(s)
			return
		end
		if shot.go and not s.gone then
			s.gone = true
			s.go()
		end
	end
	local t = now - s.from
	local line = s.lines[shot.line]
	if line and not s.spoken and t >= (shot.wait or 0) then
		s.spoken = true
		Speaker.put(s.words, line, s.k, s.words.Size.X.Offset, s.words.Size.Y.Offset, false)
		speak(line)
	end
	-- (Heights are taken at the ends of the move only: the ground in between doesn't shake the camera.)
	local u = math.clamp(t / shot.seconds, 0, 1)
	u = u * u * (3 - 2 * u)
	local eye = spot(s, shot, shot.from):Lerp(spot(s, shot, shot.to), u)
	local at = spot(s, shot, shot.at):Lerp(spot(s, shot, shot.toAt), u)
	s.camera(CFrame.lookAt(eye, at))
	-- Our own screens, and any that comes up meanwhile.
	for _, g in s.gui.Parent and s.gui.Parent:GetChildren() or {} do
		if g ~= s.gui and g:IsA("ScreenGui") and g.Enabled then
			s.hidden[g] = true
			g.Enabled = false
		end
	end
end

-- ── A line in battle ─────────────────────────────────────────────────────────────────────────

local function show(line: CampaignScenes.Line)
	if strip then
		Speaker.clear()
		strip:Destroy()
	end
	local g = screen("Speech", Theme.DisplayOrder.Toast)
	g.ScreenInsets = Enum.ScreenInsets.None
	local k = math.clamp(workspace.CurrentCamera.ViewportSize.Y / 600, 0.85, 1.6)
	local t = Instance.new("Frame")
	t.Name = "Words"
	t.BackgroundTransparency = 1
	-- In the middle; on a phone with several regiments to command, right of their buttons.
	local wide = workspace.CurrentCamera.ViewportSize.X
	local w = math.min(440 * k, wide * 0.9)
	local left = (wide - w) / 2
	if type(Players.LocalPlayer:GetAttribute("Brigade")) == "string" and k < 1 then
		left = math.max(left, wide * BESIDE)
		w = math.min(w, wide * 0.86 - left)
	end
	t.AnchorPoint = Vector2.new(0, 1)
	t.Position = UDim2.new(0, math.round(left), SAY_AT, 0)
	t.Size = UDim2.fromOffset(math.round(w), math.round(98 * k))
	t.Parent = g
	Speaker.put(t, line, k, t.Size.X.Offset, t.Size.Y.Offset, true)
	g.Parent = Players.LocalPlayer:WaitForChild("PlayerGui", 10)
	strip = g
	speak(line)
	quietAt = os.clock() + line.seconds + LINGER
end

function Film.say(line: CampaignScenes.Line)
	if scene then
		return
	end
	if os.clock() < quietAt then
		waiting = { line = line, at = os.clock() } -- (the newest one: it matters more)
	else
		show(line)
	end
end

-- No campaign battle any more: the speakers' bodies go back to the ranks.
function Film.unload()
	Speaker.drop()
end

-- The battle is over: nobody finishes his sentence.
function Film.quiet()
	waiting = nil
	quietAt = -math.huge
	if strip then
		Speaker.clear()
		strip:Destroy()
		strip = nil
		hush()
	end
end

-- (Before each frame is drawn: a screen that another controller turns on again never shows.)
RunService.RenderStepped:Connect(function()
	local now = os.clock()
	Speaker.step()
	if scene then
		stepScene(scene, now)
	elseif strip and now >= quietAt then
		Speaker.clear()
		strip:Destroy()
		strip = nil
		hush()
		local w = waiting
		waiting = nil
		if w and now - w.at <= LATE then
			show(w.line)
		end
	end
end)

UserInputService.InputBegan:Connect(function(input: InputObject)
	local key = input.KeyCode
	if scene and (key == Enum.KeyCode.Space or key == Enum.KeyCode.Return or key == Enum.KeyCode.ButtonB) then
		Film.skip()
	end
end)

return Film
