--!strict
--[[
	Poses (bible 8.3): the soldier poses as offset tables, for every soldier tech (with option A they
	drive Motor6D.Transform on near soldiers). Pure data and maths, so Lune can test it.

	Each pose gives, for the four posed R6 joints (right shoulder, left shoulder, right hip, left hip),
	the angle about the joint's swing axis (CFrame.Angles(0, 0, a) on the R6 frames). The R6 joint
	frames are mirrored, so the same direction is +a on one side and -a on the other: ARM_FORWARD and
	LEG_FORWARD below give the signs. Keyframed poses loop over their period; each soldier's clock is
	offset by up to 0.4 s (seeded by slot) so a line doesn't move like one robot.

	Poses: stand, march (4-frame loop), makeReady, present (aim), fire (recoil), reload (3 steps over
	the reload time), charge. Fall and dead are whole-body rotations, done by the renderer.
]]

local Poses = {}

export type Angles = { rs: number, ls: number, rh: number, lh: number, m: number }
type Frame = { t: number, rs: number, ls: number, rh: number, lh: number, g: number }
type Pose = { period: number, frames: { Frame } }

-- Signs that turn "forward" into each joint's angle (from the R6 frames, see the header). Checked
-- with the real CFrame maths in tests/Poses.spec: a rig faces -Z, and these swing toward it.
local ARM_FORWARD = { rs = 1, ls = -1 }
local LEG_FORWARD = { rh = 1, lh = -1 }
local MAX_OFFSET = 0.4

-- Forward angles (radians) per joint; converted with the signs above. `gun` is the musket's own
-- angle in the same swing plane (0 muzzle down, π/2 level forward, π muzzle up); the musket hangs
-- on its own joint at the right hand: its joint angle is rArm + π - gun (about the joint's X).
local SHOULDERED, LEVEL = math.pi - 0.1, math.pi / 2
local function f(t: number, rArm: number, lArm: number, rLeg: number, lLeg: number, gun: number?): Frame
	return { t = t, rs = rArm, ls = lArm, rh = rLeg, lh = lLeg, g = gun or SHOULDERED }
end

local POSES: { [string]: Pose } = {
	stand = { period = 1, frames = { f(0, 0, 0.15, 0, 0) } },
	-- 4-frame march: legs swing, the left arm swings, the right arm holds the shouldered musket.
	march = {
		period = 1.25,
		frames = {
			f(0, 0.1, 0.35, 0.45, -0.45),
			f(0.25, 0.1, 0, 0, 0),
			f(0.5, 0.1, -0.35, -0.45, 0.45),
			f(0.75, 0.1, 0, 0, 0),
		},
	},
	makeReady = { period = 1, frames = { f(0, 0.7, 0.9, 0, 0, 2.3) } }, -- muzzle up and forward
	present = { period = 1, frames = { f(0, 1.5, 1.35, 0.1, -0.15, 1.5) } }, -- levelled along the arms
	-- Fire: present, a kick up from the recoil in the first 0.15 s, then settle.
	fire = {
		period = 0.6,
		frames = {
			f(0, 1.75, 1.6, 0.1, -0.15, 1.75),
			f(0.15, 1.5, 1.35, 0.1, -0.15, 1.5),
			f(0.6, 1.5, 1.35, 0.1, -0.15, 1.5),
		},
	},
	-- Reload in 3 steps over one period (scaled to the reload time): bite the cartridge, ram, return.
	-- Far men only (near men play the reload clip). Dec 24: the ram held the right arm straight up
	-- (2.6) for a third of the reload, which read as men throwing an arm in the air from the
	-- overhead view; now short ramming strokes at chest height, never above the shoulder.
	reload = {
		period = 1,
		frames = {
			-- The musket stands upright in front (muzzle up) while he bites, rams and returns.
			f(0, 0.5, 0.8, 0, 0, 2.9),
			f(0.33, 0.5, 0.8, 0, 0, 2.9),
			f(0.36, 1.15, 0.9, 0, 0, 2.9),
			f(0.43, 1.5, 0.9, 0, 0, 2.9),
			f(0.5, 1.15, 0.9, 0, 0, 2.9),
			f(0.57, 1.5, 0.9, 0, 0, 2.9),
			f(0.64, 1.15, 0.9, 0, 0, 2.9),
			f(0.67, 0.7, 0.9, 0, 0, 2.9),
			f(1, 0.7, 0.9, 0, 0, 2.9),
		},
	},
	-- Charge: bayonets level, running legs.
	charge = {
		period = 0.7,
		frames = {
			f(0, 1.2, 1.1, 0.8, -0.8, LEVEL),
			f(0.35, 1.2, 1.1, -0.8, 0.8, LEVEL),
			f(0.7, 1.2, 1.1, 0.8, -0.8, LEVEL),
		},
	},
}

-- The musket joint's C0 holds the gun shouldered (muzzle up along the arm), so a rig that isn't
-- posed (mid LOD) shoulders arms; the renderer sets Transform = CFrame.Angles(m, 0, 0).

POSES.melee = POSES.charge -- hand to hand: bayonets level (near men play the fight clips instead)

Poses.NAMES = { "stand", "march", "makeReady", "present", "fire", "reload", "charge", "melee" }

function Poses.period(name: string): number
	local p = POSES[name]
	return if p then p.period else 1
end

-- The per-soldier clock offset (0 to 0.4 s), the same on every client.
function Poses.offset(slot: number): number
	return ((slot * 7919) % 100) / 100 * MAX_OFFSET
end

local function lerp(a: number, b: number, u: number): number
	return a + (b - a) * u
end

--[[
	Joint angles for a pose at time `t` (seconds) for a soldier slot. `span` stretches the pose's
	period (the reload uses the weapon's reload time). Unknown poses give stand.
]]
function Poses.sample(name: string, t: number, slot: number, span: number?): Angles
	local pose = POSES[name] or POSES.stand
	local period = span or pose.period
	local frames = pose.frames
	local u = if #frames == 1 then 0 else ((t + Poses.offset(slot)) % period) / period * pose.period
	local a, b = frames[1], frames[1]
	for i = 1, #frames - 1 do
		if u >= frames[i].t and u <= frames[i + 1].t then
			a, b = frames[i], frames[i + 1]
			break
		end
	end
	if #frames > 1 and u > frames[#frames].t then
		-- Looping poses: blend from the last frame back to the first.
		a, b =
			frames[#frames], {
				t = pose.period,
				rs = frames[1].rs,
				ls = frames[1].ls,
				rh = frames[1].rh,
				lh = frames[1].lh,
				g = frames[1].g,
			}
	end
	local k = if b.t > a.t then (u - a.t) / (b.t - a.t) else 0
	local rArm = lerp(a.rs, b.rs, k)
	return {
		m = rArm + math.pi - lerp(a.g, b.g, k), -- the musket joint's angle (0 = shouldered on the arm)
		rs = rArm * ARM_FORWARD.rs,
		ls = lerp(a.ls, b.ls, k) * ARM_FORWARD.ls,
		rh = lerp(a.rh, b.rh, k) * LEG_FORWARD.rh,
		lh = lerp(a.lh, b.lh, k) * LEG_FORWARD.lh,
	}
end

--[[
	Which pose a regiment's soldiers take, from its snapshot: in melee, charging, then firing (for 0.6 s after
	a volley), then reloading, then marching, then present when holding fire loaded on a target,
	then stand.
]]
function Poses.choose(state: {
	inMelee: boolean?,
	charging: boolean,
	firedAgo: number,
	reloadPhase: number,
	marching: boolean,
	holdFire: boolean,
	hasTarget: boolean,
}): string
	if state.inMelee then
		return "melee"
	elseif state.charging then
		return "charge"
	elseif state.firedAgo < Poses.period("fire") then
		return "fire"
	elseif state.reloadPhase < 255 then
		return if state.marching then "march" else "reload"
	elseif state.marching then
		return "march"
	elseif state.holdFire and state.hasTarget then
		return "present"
	elseif state.hasTarget then
		return "makeReady"
	end
	return "stand"
end

return Poses
