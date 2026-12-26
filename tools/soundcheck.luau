--!strict
--[[
	Sound check, in Studio only (docs/sound.md): paste this file into the command bar during a Play test, as
	the client. Plays every clip of SoundBank and MusicBank, all but silently, and prints for each:
	did it load, its length, and its loudest moment (PlaybackLoudness, 0 to 1000) times the slot's volume,
	so slots that stick out can be levelled. Six clips at a time: about two minutes.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local HEARD = 6 -- seconds of each clip
local AT_ONCE = 6

local sounds = game:GetService("Players").LocalPlayer:WaitForChild("PlayerScripts"):FindFirstChild("SoundBank", true)
	or ReplicatedStorage:FindFirstChild("SoundBank", true)
assert(sounds and sounds.Parent, "soundcheck: no SoundBank; run it as the client in a Play test")
local bank = (require :: any)(sounds)
local music = (require :: any)((sounds.Parent :: Instance):FindFirstChild("MusicBank"))

type Job = { slot: string, id: string, volume: number, speed: number }
local jobs: { Job } = {}
for slot, d in bank.SOUNDS do
	for _, id in d.ids do
		table.insert(jobs, { slot = slot, id = id, volume = bank.volume(id, d.loud), speed = d.pitch[1] })
	end
end
for name, m in music.MOODS do
	for _, track in m.tracks do
		table.insert(
			jobs,
			{ slot = `music {name}: {track.name}`, id = track.id, volume = music.volume(track.id, m.loud), speed = 1 }
		)
	end
end
-- Clips that may take the place of the musket shots (docs/sound.md): to hear and measure.
local MAYBE = {
	musket = { 9117400413, 9117400597, 9117400666, 9117400892, 9117401200, 9117401411, 9112912936, 9112912379 },
	distant = { 9114725082, 9114725318, 9114725314 },
}
for what, ids in MAYBE do
	for _, id in ids do
		table.insert(jobs, { slot = `maybe {what}`, id = `rbxassetid://{id}`, volume = 1, speed = 0.75 })
	end
end
table.sort(jobs, function(a, b)
	return a.slot < b.slot
end)

local group = Instance.new("SoundGroup")
group.Name = "SoundCheck"
group.Volume = 0.02 -- PlaybackLoudness is read before the group's volume
group.Parent = SoundService

local lines: { string }, failed = {}, 0
local nextJob = 1
local function worker()
	while nextJob <= #jobs do
		local index = nextJob
		local job = jobs[index]
		nextJob += 1
		local s = Instance.new("Sound")
		s.SoundId, s.PlaybackSpeed, s.Volume, s.SoundGroup = job.id, job.speed, 1, group
		s.Parent = group
		s:Play()
		local from, peak = os.clock(), 0
		while os.clock() - from < HEARD do
			RunService.Heartbeat:Wait()
			peak = math.max(peak, s.PlaybackLoudness)
			if s.IsLoaded and not s.IsPlaying then
				break
			end
		end
		if not s.IsLoaded then
			failed += 1
		end
		lines[index] = string.format(
			"%s %-44s %6.1f s  peak %4d  as played %4d  %s",
			if s.IsLoaded then "ok  " else "FAIL",
			job.slot,
			s.TimeLength,
			peak,
			peak * job.volume,
			job.id
		)
		s:Destroy()
	end
end
local running = AT_ONCE
for _ = 1, AT_ONCE do
	task.spawn(function()
		worker()
		running -= 1
	end)
end
while running > 0 do
	task.wait(0.2)
end
group:Destroy()
print(table.concat(lines, "\n"))
print(`soundcheck: {#jobs} clips, {failed} did not load`)
