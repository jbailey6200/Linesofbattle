--!strict
--[[
	The film tool's stage: men on plain grass, each playing one clip, for a look at the clips (and the clothes).
	    lune run tools/film/stage <out folder> <seconds> <look>:<clip>[:sword][:walk] ...
	look: a name in Config/People, or a unit (Line, Light, Cavalry). One man each, side by side, facing the camera.
]]

local process = require("@lune/process")
local roblox = require("@lune/roblox") :: any

local Take = require("./Take")
local World = require("./World")

local CFrame, Vector3 = roblox.CFrame, roblox.Vector3
local out, seconds = process.args[1], tonumber(process.args[2]) :: number
local world = World.new({ attributes = { GameMode = "UnitTest" }, stands = World.quiet() })
local factory = world.load("client/Controllers/SoldierFactory")
local arms = world.load("client/Render/ArmsKit")
local keys = world.load("client/Render/Anim/KeyClips")
local people = world.load("shared/Config/People")
factory.start()

local cast = {}
for i = 3, #process.args do
	local words = string.split(process.args[i], ":")
	local rig = factory.acquire()
	local person = people.LIST[words[1]]
	local custom = if person then factory.custom(person.look, "Line") else factory.botCustom(1, words[1])
	if person then
		custom.face = person.face
	end
	factory.dress(rig, factory.sideLook(1), i, false, 1, true, false, custom)
	local man = { rig = rig, clip = words[2], x = (i - 3) * 5, z = 0, walks = table.find(words, "walk") ~= nil }
	if table.find(words, "sword") then
		factory.disarm(rig, true)
		arms.sword(rig.model, "side_sabre_officer")
	elseif table.find(words, "bare") then
		factory.disarm(rig, true)
	end
	table.insert(cast, man)
end
local middle = (#cast - 1) * 2.5
local take = Take.new(world)
local FPS = 30
for f = 1, math.floor(seconds * FPS) do
	local now = f / FPS
	world.step(1 / FPS, function()
		for _, m in cast do
			if m.clip == "" or m.clip == "-" then
				factory.gait(m.rig, if m.walks then "walk" else "", 1)
			else
				local long = keys.seconds(m.clip) or 1
				factory.gait(m.rig, if m.walks then "walk" else "", 1)
				factory.playClip(m.rig, m.clip, (now / long) % 1, now, m.walks)
			end
			m.rig.root.CFrame = CFrame.new(m.x, 3, 0) * CFrame.Angles(0, math.rad(180 + 25), 0)
		end
	end)
	take.frame({ eye = { middle, 4.4, 4 + #cast * 2.05 }, at = { middle, 3.3, 0 }, lens = 45, t = now })
end
print(take.save(out, { fps = FPS }))
