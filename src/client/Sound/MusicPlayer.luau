--!strict
--[[
	MusicPlayer: plays MusicBank's tunes for the mood of the moment (MusicRules), one after another with
	rests between. A change of mood fades the old tune out and the new one in; a regiment's own drum
	nearby turns it down. Its volume is the Music setting: at 0 nothing is even loaded. A tune that
	won't load is skipped, and named once in the output. BattleSound steps it.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local MusicBank = require(script.Parent.MusicBank)
local MusicRules = require(script.Parent.MusicRules)
local SoundPlayer = require(script.Parent.SoundPlayer)

local MusicPlayer = {}

local FADE_IN, FADE_OUT = 1.5, 2.5 -- seconds
local LOAD = 15 -- seconds a tune gets to load

type Tune = { sound: Sound, volume: number, share: number, from: number, going: boolean }

local mood: string? = nil
local tune: Tune? = nil
local leaving: { Tune } = {}
local last: { [string]: number } = {} -- each mood's last tune
local nextAt = 0
local result: string? = nil
local resultAt = -math.huge
local duck = 1
local speechTill = -math.huge
local staged: string? = nil -- a scene's mood
local bad: { [string]: boolean } = {}

local function change(name: string, wait: number)
	mood = name
	nextAt = os.clock() + wait
	if tune then
		table.insert(leaving, tune)
		tune = nil
	end
end

-- A campaign's scene has its own music (UI/Film), at once: a mood of MusicBank's; nil: the battle's again.
function MusicPlayer.scene(name: string?)
	if name == staged then
		return
	end
	staged = name
	if name then
		change(name, 0)
	end
end

-- "victory" or "defeat" has just been played as a sting: its music comes after it.
function MusicPlayer.result(what: string)
	result, resultAt = what, os.clock()
end

-- A few times a second. secondsLeft: on the clock (BattleSound), if there is one.
function MusicPlayer.look(secondsLeft: number?)
	local now = os.clock()
	local want = MusicRules.mood({
		state = Workspace:GetAttribute("MatchState"),
		fielded = type(Players.LocalPlayer:GetAttribute("RegimentId")) == "number",
		campaign = result ~= nil and Players.LocalPlayer:GetAttribute("CampaignResult") ~= nil,
		left = secondsLeft,
		result = result,
		since = now - resultAt,
	})
	if want ~= mood and staged == nil then
		change(want, MusicBank.MOODS[want].wait)
	end
end

local function stop(t: Tune)
	t.sound:Stop()
	t.sound:Destroy()
end

local function start(name: string, now: number)
	local m = MusicBank.MOODS[name]
	local index = MusicRules.next(#m.tracks, last[name], math.random())
	if index == nil then
		nextAt = math.huge
		return
	end
	last[name] = index
	local track = m.tracks[index]
	if bad[track.id] then
		nextAt = now + 2
		return
	end
	local s = Instance.new("Sound")
	s.Name = track.name
	s.SoundId = track.id
	s.Volume = 0
	s.SoundGroup = SoundPlayer.group("Music")
	s.Parent = SoundPlayer.group("Music")
	s:Play()
	tune = { sound = s, volume = MusicBank.volume(track.id, m.loud), share = 0, from = now, going = false }
end

-- Somebody speaks for so many seconds (UI/Film): the music goes down meanwhile. 0: he has stopped.
function MusicPlayer.speech(seconds: number)
	speechTill = os.clock() + seconds
end

-- Every frame.
function MusicPlayer.step(dt: number)
	local now = os.clock()
	local muted = SoundPlayer.group("Music").Volume <= 0
	for i = #leaving, 1, -1 do
		local t = leaving[i]
		t.share -= dt / FADE_OUT
		if t.share <= 0 or muted then
			stop(t)
			table.remove(leaving, i)
		else
			t.sound.Volume = t.volume * t.share * duck
		end
	end
	local name = mood
	if name == nil then
		return
	end
	local want = if SoundPlayer.looping("marchDrum") then MusicRules.UNDER_DRUM else 1
	if now < speechTill then
		want = math.min(want, MusicRules.UNDER_SPEECH)
	end
	duck += (want - duck) * math.min(1, dt * (if now < speechTill then 5 else 1.5))
	local t = tune
	if muted then
		if t then
			stop(t)
			tune = nil
			nextAt = now
		end
		return
	end
	if t == nil then
		if now >= nextAt then
			start(name, now)
		end
		return
	end
	if t.sound.IsPlaying and t.sound.IsLoaded then
		t.going = true
		t.share = math.min(1, t.share + dt / FADE_IN)
		t.sound.Volume = t.volume * t.share * duck
	elseif t.going or now - t.from > LOAD then
		if not t.going then
			bad[t.sound.SoundId] = true
			warn(`MusicPlayer: "{t.sound.Name}" ({t.sound.SoundId}) did not load; skipped`)
		end
		stop(t)
		tune = nil
		local rest = MusicBank.MOODS[name].rest
		nextAt = now + (if t.going then rest[1] + (rest[2] - rest[1]) * math.random() else 1)
	end
end

-- What plays now (a Studio check): the mood and the tune.
function MusicPlayer.now(): (string?, string?)
	return mood, if tune then tune.sound.Name else nil
end

return MusicPlayer
