--!strict
--[[
	Gaits: a walk and a run for the soldiers' body, in place of Roblox's own (their clips can't be had outside
	Roblox). Each covers the ground SoldierFactory.ANIM_SPEED gives it at rate 1, so the feet don't slide.
]]

local roblox = require("@lune/roblox") :: any
local CFrame = roblox.CFrame

local Gaits = {}

Gaits.WALK, Gaits.RUN = "rbxassetid://913402848", "rbxassetid://913376220"
local LEG = 2.15 -- studs from hip to sole

local function bump(p: number, from: number, to: number): number
	local u = (p - from) / (to - from)
	return if u <= 0 or u >= 1 then 0 else math.sin(u * math.pi) ^ 2
end

-- Joint angles for one side at phase p (0: his foot comes down ahead of him; to `stance` it is on the ground).
local function leg(p: number, swing: number, stance: number, lift: number, give: number): (number, number)
	local hip
	if p < stance then
		hip = swing * (1 - 2 * p / stance) -- carried back under him at the ground's own pace
	else
		local u = (p - stance) / (1 - stance)
		hip = swing * (-1 + 2 * (u * u * (3 - 2 * u)))
	end
	local knee = give * bump(p, 0, stance) + lift * bump(p, stance - 0.1, 0.98)
	return hip, knee
end

function Gaits.write(id: string, at: number, weight: number, motors: { [string]: any })
	local run = id == Gaits.RUN
	if not run and id ~= Gaits.WALK then
		return
	end
	local speed = if run then 16 else 8
	local swing = math.rad(if run then 42 else 29)
	local stance = if run then 0.42 else 0.58
	-- Over one stance the body goes 2 LEG sin(swing).
	local period = 2 * LEG * math.sin(swing) / stance / speed
	local phase = at / period
	local lean = math.rad(if run then 9 else 2)
	local function put(name: string, cf: any)
		local m = motors[name]
		if m then
			local p = m._p
			p.Transform = if weight >= 1 then cf else (p.Transform or CFrame.new()):Lerp(cf, weight)
		end
	end
	local beat = math.cos(phase * math.pi * 4)
	put("Root", CFrame.new(0, (if run then -0.12 + 0.1 * beat else -0.1 - 0.05 * beat), 0) * CFrame.Angles(-lean, 0, 0))
	put("Waist", CFrame.Angles(0, math.rad(if run then 9 else 5) * math.cos(phase * math.pi * 2), 0))
	put("Neck", CFrame.Angles(lean * 0.6, -math.rad(if run then 7 else 4) * math.cos(phase * math.pi * 2), 0))
	for side, off in { Right = 0, Left = 0.5 } do
		local p = (phase + off) % 1
		local hip, knee = leg(p, swing, stance, math.rad(if run then 88 else 50), math.rad(if run then 24 else 9))
		put(side .. "Hip", CFrame.Angles(hip + knee * 0.45, 0, 0))
		put(side .. "Knee", CFrame.Angles(-knee, 0, 0))
		put(side .. "Ankle", CFrame.Angles(math.clamp(knee * 0.55 - hip, -0.5, 0.5), 0, 0))
		local arm = -math.cos(p * math.pi * 2) * math.rad(if run then 38 else 20)
		put(side .. "Shoulder", CFrame.Angles(arm, 0, 0))
		put(side .. "Elbow", CFrame.Angles(math.rad(if run then 78 else 16), 0, 0))
		put(side .. "Wrist", CFrame.new())
	end
end

return Gaits
