--!strict
--[[
	NamedMan: a character of the campaign (Config/People) who stands with a regiment: Ward with his, in The
	Crossings and The Rearguard (a regiment's `man` in Config/Campaigns). He is one more than its strength, and
	only drawn: the Sim never hears of him, so no shot is aimed at him, he is in no count, and he can't die.
	SoldierRenderer steps him after his regiment's men. What he does: Anim/NamedClips.
	Wiped out, his regiment comes back at its camp: he walks back out of sight and comes with it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

ReplicatedStorage:WaitForChild("Shared", 10)
local Campaigns = require(ReplicatedStorage.Shared.Config.Campaigns)
local Current = require(ReplicatedStorage.Shared.Maps.Current)
local Formations = require(ReplicatedStorage.Shared.Sim.Formations)
local Locomotion = require(ReplicatedStorage.Shared.Sim.Locomotion)
local People = require(ReplicatedStorage.Shared.Config.People)
local Steer = require(ReplicatedStorage.Shared.Sim.Steer)
local SoldierFactory = require(script.Parent.Parent.Controllers.SoldierFactory)
local ArmsKit = require(script.Parent.ArmsKit)
local NamedClips = require(script.Parent.Anim.NamedClips)

local NamedMan = {}

NamedMan.SWORD = "side_sabre_officer"
NamedMan.SEEN = 400 -- studs from the camera past which he isn't drawn
local HIDDEN = CFrame.new(0, -500, 0)
local TORSO_Y = 3 * SoldierFactory.SCALE
local JOG = 14 -- studs/s when he has fallen behind
local LOST = 60 -- studs from his place: put there at once

export type Named = {
	rig: SoldierFactory.Rig,
	regiment: number,
	walk: Locomotion.State?,
	mind: NamedClips.Man,
	gone: number?, -- since when his regiment has nobody left
	shown: boolean,
}

-- Who stands with this regiment in the battle being played, made and dressed; nil: nobody.
function NamedMan.of(battle: any, regiment: number, side: number): Named?
	local who = Campaigns.man(battle, regiment)
	local person = if who then People.LIST[who] else nil
	if person == nil then
		return nil
	end
	local rig = SoldierFactory.acquire()
	local custom = SoldierFactory.custom(person.look, "Line")
	custom.face = person.face
	SoldierFactory.dress(rig, SoldierFactory.sideLook(side), 1, false, side, true, false, custom)
	rig.root.CFrame = HIDDEN
	return { rig = rig, regiment = regiment, walk = nil, mind = NamedClips.new(), gone = nil, shown = false }
end

function NamedMan.destroy(n: Named)
	ArmsKit.sword(n.rig.model, nil)
	SoldierFactory.disarm(n.rig, false)
	SoldierFactory.release(n.rig)
end

-- The colours' place in the ranks (Formations' x along the front, z behind it).
local function colours(view: any): (number, number)
	local x, z, n = 0, 0, 0
	for slot = view.slots - Formations.BEARERS + 1, view.slots do
		local p = view.to[slot]
		if p then
			x, z, n = x + p.X, z + p.Y, n + 1
		end
	end
	if n == 0 then
		return 0, 0
	end
	return x / n, z / n
end

local function hide(n: Named, parts: { BasePart }, cframes: { CFrame })
	if n.shown then
		n.shown = false
		SoldierFactory.gait(n.rig, "", 1)
		SoldierFactory.clipOff(n.rig)
		table.insert(parts, n.rig.root)
		table.insert(cframes, HIDDEN)
	end
end

--[[
	One frame. (x, z), facing, speed, strength: his regiment's, as drawn. seen: what it does (NamedClips).
	enemies: the fighters hand to hand (SoldierRenderer), any side. world: what he walks round.
]]
function NamedMan.step(
	n: Named,
	view: any,
	x: number,
	z: number,
	facing: number,
	speed: number,
	strength: number,
	seen: { pose: string, loaded: number, won: boolean },
	enemies: { any },
	world: any,
	now: number,
	dt: number,
	parts: { BasePart },
	cframes: { CFrame }
)
	local st = n.walk
	if strength <= 0 then
		n.gone = n.gone or now
		if st == nil or now - n.gone :: number > NamedClips.LEAVES then
			hide(n, parts, cframes)
			return
		end
	elseif n.gone then
		n.gone, st = nil, nil -- fresh men at the camp, and he among them
	end
	local camera = workspace.CurrentCamera.CFrame.Position
	if math.sqrt((camera.X - x) ^ 2 + (camera.Z - z) ^ 2) > NamedMan.SEEN then
		n.walk = nil
		hide(n, parts, cframes)
		return
	end
	local cx, cz = colours(view)
	local px, pz = NamedClips.place(view.formation, cx, cz)
	local rx, rz, fx, fz = math.cos(facing), -math.sin(facing), math.sin(facing), math.cos(facing)
	local tx, tz = x + rx * px - fx * pz, z + rz * px - fz * pz
	local yaw = facing
	if n.gone and st then
		tx, tz, yaw = st.x - fx * 30, st.z - fz * 30, facing + math.pi -- back the way they came
	end
	if st == nil or ((st.x - tx) ^ 2 + (st.z - tz) ^ 2 > LOST ^ 2 and not n.gone) then
		st = Locomotion.new(tx, tz, facing)
	end
	assert(st, "his walk")
	n.walk = st
	-- Hand to hand: the nearest of them.
	local foe, near = nil :: any, NamedClips.REACH
	if view.brawl and not n.gone then
		for _, f in enemies do
			local d = math.sqrt((f.pos.x - st.x) ^ 2 + (f.pos.z - st.z) ^ 2)
			if f.side ~= view.side and d < near then
				foe, near = f, d
			end
		end
	end
	if foe then
		-- He goes for him, and stops a sword's length off.
		yaw = math.atan2(foe.pos.x - st.x, foe.pos.z - st.z)
		local go = math.max(near - 3.6, 0)
		tx, tz = st.x + math.sin(yaw) * go, st.z + math.cos(yaw) * go
	end
	local off = math.sqrt((st.x - tx) ^ 2 + (st.z - tz) ^ 2)
	local cap = Locomotion.cap(speed)
	local pace = Steer.step(world, st, tx, tz, yaw, dt, if off > 12 or n.gone then math.max(cap, JOG) else cap, 0)
	local gait = Locomotion.gait(pace)
	local clip, u, upper = NamedClips.step(n.mind, {
		pose = if n.gone then "stand" else seen.pose,
		loaded = seen.loaded,
		firedAt = view.firedAt,
		formation = view.formation,
		moving = gait ~= "idle",
		marching = speed > 0,
		won = seen.won,
		near = foe ~= nil,
	}, now)
	local rig = n.rig
	SoldierFactory.disarm(rig, true) -- (his sword is all he carries)
	ArmsKit.sword(rig.model, NamedMan.SWORD)
	local name = if gait == "idle" then "" elseif gait == "walk" then "walk" else "run"
	SoldierFactory.gait(
		rig,
		name,
		if name == "" then 1 else Locomotion.rate(pace, SoldierFactory.ANIM_SPEED[name] or 8)
	)
	SoldierFactory.playClip(rig, clip, u, now, upper)
	local pos = Vector3.new(st.x, TORSO_Y + Current.height(st.x, st.z), st.z)
	table.insert(parts, rig.root)
	table.insert(cframes, CFrame.lookAt(pos, pos + Vector3.new(math.sin(st.yaw), 0, math.cos(st.yaw))))
	n.shown = true
end

return NamedMan
