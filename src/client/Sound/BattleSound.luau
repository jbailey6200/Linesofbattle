--!strict
--[[
	BattleSound: the battle's and the camp's sounds, from what the other modules already know. Each
	hook is one call: VfxController starts and steps it, and sends it charges and horse; SoldierRenderer
	sends blows, falls and loading; NodeBanners the points' flags; StakeRows its stakes. The match
	(countdown, start, victory or defeat, coming back) is read from the workspace here.
	What plays and how often is SoundRules; the clips are SoundBank; docs/sound.md has the list.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local Brawl = require(ReplicatedStorage.Shared.Sim.Brawl)
local Current = require(ReplicatedStorage.Shared.Maps.Current)
local SoundBank = require(script.Parent.SoundBank)
local SoundPlayer = require(script.Parent.SoundPlayer)
local SoundRules = require(script.Parent.SoundRules)

local BattleSound = {}

local BLOW_HEARD = 170 -- studs from the player's ears
local FALL_CHANCE = 0.35 -- of the men who fall, the share that is heard
local FLAGS_QUIET = 3 -- seconds after a match changes state: the points are being reset
local HOOVES = { "hoofWalk", "hoofTrot", "hoofGallop" }

local controllers: { [string]: any } = {}
local nextBlow, nextRattle, nextBeat = 0, 0, 0
local flags: { [number]: SoundRules.Flag } = {}
local flagsFrom = 0
local mySide: number? = nil -- in this battle, kept after I leave the field (the result comes then)
local wasStrong: { id: number, men: number }? = nil
local secondsLeft: number? = nil
local lookAt = 0
local embers: BasePart? = nil

local function ownId(): number?
	local id = Players.LocalPlayer:GetAttribute("RegimentId")
	return if type(id) == "number" then id else nil
end

-- A volley's cracks: how many (SoundRules.cracks) and when, for VfxController to place along the line.
function BattleSound.cracks(men: number): { number }
	local n = SoundRules.cracks(men, SoundPlayer.phone())
	local out = {}
	for k = 1, n do
		table.insert(out, SoundRules.crackAt(k, n, math.random()))
	end
	return out
end

-- "musket" or "cannon" going off at `at`.
function BattleSound.shot(kind: string, at: Vector3)
	SoundPlayer.play(SoundRules.band(kind, (SoundPlayer.ears() - at).Magnitude), at)
end

-- The nearest marching foot (nil: none near).
function BattleSound.march(at: Vector3?)
	SoundPlayer.loop("marchDrum", at ~= nil, at)
	SoundPlayer.loop("marchFeet", at ~= nil, at)
end

-- The nearest moving horse and its speed (nil: none near): its gait's loop, or beats till it has one.
function BattleSound.horse(at: Vector3?, speed: number)
	local gait = if at then SoundRules.hoof(speed) else nil
	for _, name in HOOVES do
		SoundPlayer.loop(name, name == gait, at)
	end
	local now = os.clock()
	if at and gait and not SoundBank.has(gait) and now >= nextBeat then
		nextBeat = now + SoundRules.beatGap(gait, math.random())
		SoundPlayer.play("hoofBeat", at + Vector3.new(math.random(-8, 8), 0, math.random(-8, 8)))
	end
end

-- A charge goes in ("start") at `at`, or strikes home ("impact").
function BattleSound.charge(what: string, at: Vector3, mounted: boolean)
	if what == "start" then
		SoundPlayer.play(if mounted then "chargeHorse" else "chargeFoot", at)
		SoundPlayer.play("unsheath", at)
	elseif what == "impact" then
		SoundPlayer.play("impact", at)
	end
end

--[[
	One drawn brawl's fighters, every frame: now and then, unevenly, a blow that lands just now is
	heard. Returns where, and what it was, for its sparks and dust; nil most of the time.
]]
function BattleSound.blows(fighters: { Brawl.Fighter }, clock: number, dt: number): (Vector3?, string?)
	if clock < nextBlow and nextBlow - clock < 5 then
		return nil, nil
	end
	local ears = SoundPlayer.ears()
	local fighting, landing = 0, 0
	local chosen: Brawl.Fighter? = nil
	for _, f in fighters do
		local t = if f.blowStart then clock - f.blowStart else -1
		if t >= 0 then
			fighting += 1
			if t >= Brawl.CONTACT and t - dt < Brawl.CONTACT then
				local dx, dz = f.pos.x - ears.X, f.pos.z - ears.Z
				if dx * dx + dz * dz < BLOW_HEARD * BLOW_HEARD then
					landing += 1
					if math.random(1, landing) == 1 then
						chosen = f
					end
				end
			end
		end
	end
	local f = chosen
	if f == nil then
		return nil, nil
	end
	nextBlow = clock + SoundRules.blowGap(fighting, math.random(), SoundPlayer.phone())
	local at = Vector3.new(f.pos.x, Current.height(f.pos.x, f.pos.z) + 3, f.pos.z)
	local kind = SoundRules.blow(f.mounted, math.random())
	SoundPlayer.play(kind, at)
	if math.random() < 0.25 then
		SoundPlayer.play("shout", at)
	end
	return at, kind
end

-- A man (or a man and his horse) goes down.
function BattleSound.fell(at: Vector3, mounted: boolean)
	if mounted then
		SoundPlayer.play("horseFall", at)
	elseif math.random() < FALL_CHANCE then
		SoundPlayer.play("fall", at)
	end
end

-- A regiment near the camera is loading (called every frame).
function BattleSound.reload(at: Vector3)
	local now = os.clock()
	if now >= nextRattle then
		nextRattle = now + 0.4 + math.random() * 1.1
		SoundPlayer.play("reload", at + Vector3.new(math.random(-10, 10), 0, math.random(-3, 3)))
	end
end

-- A row of stakes goes in: a few knocks, as they come up out of the grass.
function BattleSound.stakes(at: Vector3)
	for k = 0, 3 do
		task.delay(0.1 + k * 0.2 + math.random() * 0.08, function()
			SoundPlayer.play("stake", at)
		end)
	end
end

-- A point's banner, every frame: whose, how high, where.
function BattleSound.flag(id: number, side: number, up: number, at: Vector3)
	local f = flags[id]
	if f == nil or os.clock() < flagsFrom or mySide == nil or ownId() == nil then
		flags[id] = { side = side, up = up, going = 0 }
		return
	end
	for _, name in SoundRules.flag(f, side, up, mySide :: number) do
		SoundPlayer.play(name, if name == "flagUp" or name == "flagDown" then at else nil)
	end
end

-- Which side I'm on, and whether my regiment has just come back.
local function lookAtMine()
	local snapshots = controllers.SnapshotController
	local info = snapshots and snapshots.info()
	local id = ownId()
	if info == nil or id == nil then
		wasStrong = nil
		return
	end
	for _, r in info.regiments do
		if r.id == id then
			mySide = r.side
		end
	end
	local pose = snapshots.poses()[id]
	if pose then
		local was = wasStrong
		if was and was.id == id and was.men == 0 and pose.strength > 0 then
			SoundPlayer.play("respawn")
		end
		wasStrong = { id = id, men = pose.strength }
	end
end

local function lookAtClock()
	local ends = Workspace:GetAttribute("MatchEndsAt")
	local state = Workspace:GetAttribute("MatchState")
	local counts = state == "Camp" or state == "Deploy" or (state == "Battle" and ownId() ~= nil)
	if type(ends) ~= "number" or not counts or (state == "Camp" and Workspace:GetAttribute("MatchWaiting") == true) then
		secondsLeft = nil
		return
	end
	local left = ends - Workspace:GetServerTimeNow()
	if SoundRules.tick(secondsLeft, left) then
		SoundPlayer.play("countdown")
	end
	secondsLeft = left
end

-- The loops round me: the fire in camp, the wind on the field.
local function lookAround()
	local camp = Workspace:GetAttribute("LobbyOn") == true and ownId() == nil
	SoundPlayer.loop("wind", not camp)
	if camp and SoundBank.has("campFire") and (embers == nil or embers.Parent == nil) then
		local folder = Workspace:FindFirstChild("Camp")
		local found = folder and folder:FindFirstChild("Embers", true)
		embers = if found and found:IsA("BasePart") then found else nil
	end
	SoundPlayer.loop("campFire", camp and embers ~= nil, embers and embers.Position)
end

function BattleSound.start(all: { [string]: any })
	controllers = all
	SoundPlayer.build()
	Workspace:GetAttributeChangedSignal("MatchState"):Connect(function()
		flagsFrom = os.clock() + FLAGS_QUIET
		local state = Workspace:GetAttribute("MatchState")
		if state == "Battle" then
			SoundPlayer.play("battleStart")
		end
		if state == "Battle" or state == "Deploy" then
			mySide = nil
		end
	end)
	Workspace:GetAttributeChangedSignal("MatchWinner"):Connect(function()
		local result = SoundRules.result(Workspace:GetAttribute("MatchWinner"), mySide)
		if result then
			SoundPlayer.play(result)
			if result == "victory" then
				SoundPlayer.play("cheer")
			end
		end
	end)
end

-- Every frame (VfxController).
function BattleSound.update(dt: number)
	SoundPlayer.step(dt)
	local now = os.clock()
	if now >= lookAt then
		lookAt = now + 0.1
		lookAtMine()
		lookAtClock()
		lookAround()
	end
end

return BattleSound
