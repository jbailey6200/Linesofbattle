--!strict
-- Made by tools/anim/export_scenes.py: what each paired scene is (times in seconds).
local SceneList = {}

export type Scene = { seconds: number, foes: number, contacts: { number }, kill: number?, down: number?, from: number }

SceneList.D = 7.4 -- studs between the lone man and each man on him
SceneList.SIDE = 75 -- degrees round him the second (his left) and the third (his right) stand
SceneList.SCENES = {
	exchange = { seconds = 2.8, foes = 1, contacts = { 0.46, 1.42 }, kill = nil, down = nil, from = 0 },
	bind = { seconds = 3, foes = 1, contacts = { 0.42 }, kill = nil, down = nil, from = 0 },
	kill_thrust = { seconds = 3.4, foes = 1, contacts = { 0.26, 0.66 }, kill = 0.66, down = 2.72, from = 0 },
	kill_butt = { seconds = 3.4, foes = 1, contacts = { 0.36, 1.02 }, kill = 1.02, down = 1.66, from = 0.36 },
	press_two = { seconds = 3, foes = 2, contacts = { 0.46, 1.46 }, kill = nil, down = nil, from = 0 },
	kill_two = { seconds = 3.8, foes = 2, contacts = { 0.46, 1.06 }, kill = 1.06, down = 3.12, from = 0.46 },
	press_three = { seconds = 4, foes = 3, contacts = { 0.46, 1.46, 2.66 }, kill = nil, down = nil, from = 0 },
	kill_three = { seconds = 4.8, foes = 3, contacts = { 0.46, 1.46, 2.06 }, kill = 2.06, down = 4.12, from = 1.46 },
} :: { [string]: Scene }

return SceneList
