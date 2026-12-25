--!strict
-- Made by tools/anim/export_scenes.py: what each paired scene is (times in seconds).
local SceneList = {}

export type Scene = {
	seconds: number,
	foes: number,
	contacts: { number },
	kill: number?,
	down: number?,
	from: number,
	arms: { [string]: string },
}

-- arms: what the man in each role may carry, b a bayonet, s a sword (his clip is then hand_<scene>_<role>).
SceneList.D = 7.4 -- studs between the lone man and each man on him
SceneList.SIDE = 75 -- degrees round him the second (his left) and the third (his right) stand
SceneList.SCENES = {
	exchange = {
		seconds = 2.8,
		foes = 1,
		contacts = { 0.46, 1.42 },
		kill = nil,
		down = nil,
		from = 0,
		arms = { a = "b", d = "b" },
	},
	bind = { seconds = 3, foes = 1, contacts = { 0.42 }, kill = nil, down = nil, from = 0, arms = { a = "b", d = "b" } },
	kill_thrust = {
		seconds = 3.4,
		foes = 1,
		contacts = { 0.26, 0.66 },
		kill = 0.66,
		down = 2.72,
		from = 0,
		arms = { a = "b", d = "b" },
	},
	kill_butt = {
		seconds = 3.4,
		foes = 1,
		contacts = { 0.36, 1.02 },
		kill = 1.02,
		down = 1.66,
		from = 0.36,
		arms = { a = "b", d = "b" },
	},
	press_two = {
		seconds = 3,
		foes = 2,
		contacts = { 0.46, 1.46 },
		kill = nil,
		down = nil,
		from = 0,
		arms = { a = "bs", b = "bs", d = "bs" },
	},
	kill_two = {
		seconds = 3.8,
		foes = 2,
		contacts = { 0.46, 1.06 },
		kill = 1.06,
		down = 3.12,
		from = 0.46,
		arms = { a = "bs", b = "bs", d = "bs" },
	},
	press_three = {
		seconds = 4,
		foes = 3,
		contacts = { 0.46, 1.46, 2.66 },
		kill = nil,
		down = nil,
		from = 0,
		arms = { a = "bs", b = "bs", c = "bs", d = "bs" },
	},
	kill_three = {
		seconds = 4.8,
		foes = 3,
		contacts = { 0.46, 1.46, 2.06 },
		kill = 2.06,
		down = 4.12,
		from = 1.46,
		arms = { a = "bs", b = "bs", c = "bs", d = "bs" },
	},
	sb_press = {
		seconds = 3.2,
		foes = 1,
		contacts = { 0.46, 1.02 },
		kill = nil,
		down = nil,
		from = 0,
		arms = { a = "s", d = "b" },
	},
	sb_probe = {
		seconds = 2.8,
		foes = 1,
		contacts = { 0.46, 1.24 },
		kill = nil,
		down = nil,
		from = 0,
		arms = { a = "s", d = "b" },
	},
	sb_kill_cut = {
		seconds = 3,
		foes = 1,
		contacts = { 0.26, 0.64 },
		kill = 0.64,
		down = 1.24,
		from = 0,
		arms = { a = "s", d = "b" },
	},
	sb_kill_stab = {
		seconds = 3.4,
		foes = 1,
		contacts = { 0.26, 0.66 },
		kill = 0.66,
		down = 2.72,
		from = 0,
		arms = { a = "s", d = "b" },
	},
	bs_kill = {
		seconds = 3.4,
		foes = 1,
		contacts = { 0.66 },
		kill = 0.66,
		down = 2.72,
		from = 0,
		arms = { a = "b", d = "s" },
	},
	ss_exchange = {
		seconds = 3.2,
		foes = 1,
		contacts = { 0.46, 1.08, 1.7 },
		kill = nil,
		down = nil,
		from = 0,
		arms = { a = "s", d = "s" },
	},
	ss_lock = {
		seconds = 3,
		foes = 1,
		contacts = { 0.42 },
		kill = nil,
		down = nil,
		from = 0,
		arms = { a = "s", d = "s" },
	},
	ss_kill_cut = {
		seconds = 3,
		foes = 1,
		contacts = { 0.26, 0.64 },
		kill = 0.64,
		down = 1.24,
		from = 0,
		arms = { a = "s", d = "s" },
	},
	ss_kill_stab = {
		seconds = 3.4,
		foes = 1,
		contacts = { 0.26, 0.66 },
		kill = 0.66,
		down = 2.72,
		from = 0,
		arms = { a = "s", d = "s" },
	},
} :: { [string]: Scene }

-- Cavalry's scenes (RideScenes): r a horseman, d the man on foot or q the other horseman; dead: which of them dies.
export type Ride = { kind: string, seconds: number, contacts: { number }, kill: number?, down: number?, dead: string? }
SceneList.PASS_SPEED = 26 -- studs/s a horse goes by at
SceneList.PASS_LANE = 2.7 -- studs the man on foot stands to the right of the horse's line
SceneList.PASS_REACH = 5 -- studs he is ahead of the rider as the sabre meets him
SceneList.PASS_REACH_LANCE = 7.3
SceneList.HALT_AWAY = 6.4 -- studs from a halted rider to the man on foot
SceneList.HALT_OFF = 48.6 -- degrees to the right of the horse's head he stands
SceneList.SIDE_BY_SIDE = 4.7 -- studs between two riders halted right side to right side
SceneList.RIDES = {
	pass_kill = { kind = "pass", seconds = 2.6, contacts = { 0.46 }, kill = 0.46, down = 1, dead = "d" },
	pass_miss = { kind = "pass", seconds = 2.2, contacts = { 0.46 }, kill = nil, down = nil, dead = nil },
	halt_press = { kind = "halt", seconds = 3.2, contacts = { 0.46, 1.3 }, kill = nil, down = nil, dead = nil },
	halt_kill = { kind = "halt", seconds = 3, contacts = { 0.28, 0.7 }, kill = 0.7, down = 1.24, dead = "d" },
	halt_fall = { kind = "halt", seconds = 3.2, contacts = { 0.3, 0.72 }, kill = 0.72, down = 1.66, dead = "r" },
	rr_press = { kind = "rr", seconds = 3.2, contacts = { 0.46, 1.3 }, kill = nil, down = nil, dead = nil },
	rr_kill = { kind = "rr", seconds = 3.2, contacts = { 0.28, 0.72 }, kill = 0.72, down = 1.66, dead = "q" },
	rr_pass = { kind = "rrpass", seconds = 2, contacts = { 0.46 }, kill = nil, down = nil, dead = nil },
	rr_pass_kill = { kind = "rrpass", seconds = 2.2, contacts = { 0.46 }, kill = 0.46, down = 0.62, dead = "q" },
} :: { [string]: Ride }

return SceneList
