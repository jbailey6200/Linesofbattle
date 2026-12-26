--!strict
--[[
	SoundPlayer: plays every sound in SoundBank by name. The one place Sound instances are made.
	- A fixed pool of voices (28, 14 on phones). SoundRules.pick says which one a new sound gets, or
	  that it isn't played: each sound has its own limit at once, its own shortest gap and a reach.
	- Three SoundGroups, "Battle", "Music" (MusicPlayer's) and "Buttons", whose volumes follow the
	  player's settings (attributes SettingSound, SettingMusic, SettingButtons, Config/Settings); 0 is mute.
	- loop() for what goes on: it fades in and out where it stands. VfxController steps it each frame.
	- From the overhead view it is heard from over the field, not from up at the camera (ears).
	- A name that isn't in the bank, a sound with no clip and a clip that won't load are all silent.
	  Clips that won't load are named once in the output.
]]

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

ReplicatedStorage:WaitForChild("Shared", 10)
local Settings = require(ReplicatedStorage.Shared.Config.Settings)
local Current = require(ReplicatedStorage.Shared.Maps.Current)
local SoundBank = require(script.Parent.SoundBank)
local SoundRules = require(script.Parent.SoundRules)

local SoundPlayer = {}

local SETTING: { [string]: string } = { Battle = "Sound", Music = "Music", Buttons = "Buttons" } -- each group's setting
local CUT = 0.4 -- seconds a clip that is cut short takes to go
local FADE = 5 -- a loop closes this share of the gap to its volume each second

type Voice = SoundRules.Voice & { sound: Sound, part: Part, volume: number, cut: boolean }
type Loop = { sound: Sound, part: Part?, volume: number, want: number }

local groups: { [string]: SoundGroup } = {}
local voices: { Voice } = {}
local loops: { [string]: Loop } = {}
local lastAt: { [string]: number } = {}
local folder: Folder? = nil

-- A player's setting (Config/Settings), or its default until the server has put it on the player.
function SoundPlayer.setting(key: string): any
	local raw = Players.LocalPlayer:GetAttribute(Settings.ATTRIBUTE .. key)
	local good = Settings.clean(key, raw)
	if good ~= nil then
		return good
	end
	local def = Settings.get(key)
	return if def then def.default else nil
end

-- A touch device: fewer voices, fewer particles.
function SoundPlayer.phone(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

local function newPart(name: string, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
	p.Transparency = 1
	p.Size = Vector3.one
	p.Parent = parent
	return p
end

local function preload()
	local seen: { [string]: boolean } = {}
	local list: { Instance } = {}
	for _, def in SoundBank.SOUNDS do
		if def.loop then
			continue -- long: fetched when first turned on
		end
		for _, id in def.ids do
			if not seen[id] then
				seen[id] = true
				local s = Instance.new("Sound")
				s.SoundId = id
				table.insert(list, s)
			end
		end
	end
	local failed: { string } = {}
	pcall(function()
		ContentProvider:PreloadAsync(list, function(id: string, status: Enum.AssetFetchStatus)
			if status == Enum.AssetFetchStatus.Failure or status == Enum.AssetFetchStatus.TimedOut then
				table.insert(failed, id)
			end
		end)
	end)
	if #failed > 0 then
		warn(`SoundPlayer: {#failed} sound(s) did not load and stay silent: {table.concat(failed, ", ")}`)
	end
	for _, s in list do
		s:Destroy()
	end
end

local ears: Vector3? = nil -- from the overhead view: over the field, not up at the camera

-- Where the player hears from (SoundRules.ears).
function SoundPlayer.ears(): Vector3
	local camera = workspace.CurrentCamera
	return ears or (if camera then camera.CFrame.Position else Vector3.zero)
end

local function stepEars()
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	local cf = camera.CFrame
	local p, look = cf.Position, cf.LookVector
	local height = p.Y - Current.height(p.X, p.Z)
	local share = SoundRules.ears(height, -look.Y)
	if share > 0 then
		local at = p + look * (height / -look.Y * share)
		ears = at
		SoundService:SetListener(Enum.ListenerType.CFrame, cf.Rotation + at)
	elseif ears then
		ears = nil
		SoundService:SetListener(Enum.ListenerType.Camera)
	end
end

-- Makes the groups and the voices, once. Any call below does it, so nothing depends on boot order.
function SoundPlayer.build()
	if folder then
		return
	end
	local f = Instance.new("Folder")
	f.Name = "SoundSources"
	f.Parent = workspace
	folder = f
	for name, key in SETTING do
		local g = Instance.new("SoundGroup")
		g.Name = name
		g.Parent = SoundService
		groups[name] = g
		local def = Settings.get(key)
		local default = if def and type(def.default) == "number" then def.default else 1
		local attribute = Settings.ATTRIBUTE .. key
		local player = Players.LocalPlayer
		local function follow()
			g.Volume = SoundRules.groupVolume(player:GetAttribute(attribute), default)
		end
		player:GetAttributeChangedSignal(attribute):Connect(follow)
		follow()
	end
	local count = if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
		then SoundRules.VOICES_PHONE
		else SoundRules.VOICES_PC
	for _ = 1, count do
		local part = newPart("SoundSource", f)
		local s = Instance.new("Sound")
		s.Parent = part
		table.insert(
			voices,
			{ sound = s, part = part, name = "", rank = 0, at = -math.huge, till = 0, volume = 0, cut = false }
		)
	end
	task.spawn(preload)
end

local function setUp(s: Sound, def: SoundBank.Def)
	s.SoundGroup = groups[def.group]
	local reach = def.reach
	if reach then
		s.RollOffMode = Enum.RollOffMode.InverseTapered
		s.RollOffMinDistance, s.RollOffMaxDistance = reach[1], reach[2]
	end
end

--[[
	Plays a sound, at a place in the world or (at = nil) in the player's ears. gain: a share of its
	usual volume. True if it started; false when it is unknown, empty, muted, out of reach, too soon
	or crowded out.
]]
function SoundPlayer.play(name: string, at: Vector3?, gain: number?): boolean
	local def = SoundBank.get(name)
	if def == nil or #def.ids == 0 or def.loop then
		return false
	end
	SoundPlayer.build()
	if groups[def.group].Volume <= 0 then
		return false
	end
	local now = os.clock()
	if now - (lastAt[name] or -math.huge) < def.gap then
		return false
	end
	if at and def.reach then
		if (SoundPlayer.ears() - at).Magnitude > def.reach[2] then
			return false
		end
	end
	for _, v in voices do
		-- Over early (a short clip, or one that never loaded): free now.
		if now < v.till and now - v.at > 0.3 and not v.sound.IsPlaying then
			v.till = now
		end
	end
	local index = SoundRules.pick(voices :: any, name, SoundRules.most(def.max, SoundPlayer.phone()), def.rank, now)
	if index == nil then
		return false
	end
	lastAt[name] = now
	local v = voices[index]
	local s = v.sound
	s:Stop()
	v.name, v.rank, v.at, v.till = name, def.rank, now, now + def.seconds
	setUp(s, def)
	if at then
		v.part.CFrame = CFrame.new(at)
		s.Parent = v.part
	else
		s.Parent = groups[def.group] -- not under a part: the same everywhere
	end
	local id = def.ids[math.random(1, #def.ids)]
	v.volume, v.cut = SoundBank.volume(id, def.loud) * (gain or 1), def.cut == true
	s.SoundId = id
	s.Volume = v.volume
	s.PlaybackSpeed = def.pitch[1] + (def.pitch[2] - def.pitch[1]) * math.random()
	s.TimePosition = 0
	s:Play()
	return true
end

-- A group ("Music"); its Volume is 0 when the player has it off.
function SoundPlayer.group(name: string): SoundGroup
	SoundPlayer.build()
	return groups[name]
end

-- Is this loop on?
function SoundPlayer.looping(name: string): boolean
	local l = loops[name]
	return l ~= nil and l.want > 0
end

-- Turns a loop on (at `at`, or everywhere) or off; it fades there by itself. Call it as often as you
-- like. gain: a share of its volume. False when it has no clip yet.
function SoundPlayer.loop(name: string, on: boolean, at: Vector3?, gain: number?): boolean
	local def = SoundBank.get(name)
	if def == nil or #def.ids == 0 or not def.loop then
		return false
	end
	local l = loops[name]
	if l == nil then
		if not on then
			return true
		end
		SoundPlayer.build()
		local part = if def.reach and folder then newPart("LoopSource", folder) else nil
		local s = Instance.new("Sound")
		s.Name = name
		s.Looped = true
		s.Volume = 0
		s.SoundId = def.ids[1]
		s.PlaybackSpeed = def.pitch[1]
		setUp(s, def)
		s.Parent = part or groups[def.group]
		l = { sound = s, part = part, volume = SoundBank.volume(def.ids[1], def.loud), want = 0 }
		loops[name] = l
	end
	local made = l :: Loop
	made.want = if on then made.volume * (gain or 1) else 0
	if at and made.part then
		made.part.CFrame = CFrame.new(at)
	end
	return true
end

-- Every frame: the ears, the loops' fades, and the clips that are cut short.
function SoundPlayer.step(dt: number)
	stepEars()
	local now = os.clock()
	for _, v in voices do
		if v.cut and now > v.till - CUT then
			v.sound.Volume = v.volume * math.clamp((v.till - now) / CUT, 0, 1)
			if now >= v.till then
				v.sound:Stop()
				v.cut = false
			end
		end
	end
	local k = math.min(1, dt * FADE)
	for _, l in loops do
		local s = l.sound
		if l.want > 0 and not s.IsPlaying then
			s:Play()
		end
		if s.Volume ~= l.want then
			s.Volume += (l.want - s.Volume) * k
			if math.abs(s.Volume - l.want) < 0.01 then
				s.Volume = l.want
			end
		end
		if l.want == 0 and s.Volume == 0 and s.IsPlaying then
			s:Stop()
		end
	end
end

-- Voices busy now (a Studio check).
function SoundPlayer.playing(): number
	local n = 0
	for _, v in voices do
		if v.sound.IsPlaying then
			n += 1
		end
	end
	return n
end

return SoundPlayer
