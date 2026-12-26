--!strict
--[[
	SceneCasts: what a campaign battle has on its field besides its regiments (docs/campaigns.md, "The cast"):
	drawn on the client by Render/SceneCast, never known to the Sim. Pure config.

	column   the army getting away: Campaign/Column says who is where. Seen in the opening and all battle long
	mist     where it lies: x, z, w, d; `rate` puffs a second; thins out over `lifts` seconds of battle
	light    the battle's own light (Render/SceneLight): `from` at its start, `to` by its end
	scenes   by name (opening, won, costly, lost):
	  marches  a regiment drawn on the march while the scene has the view: at (x, z) at `at` s, `speed` studs/s,
	           between `from` and `till`. The Sim's own stands where it stood
	  acts     a regiment's men do `clip` once, each beginning at some moment from `from` to `to`;
	           cheer = true: they cheer from `from` on; lower = true: the colours are lowered to the dead;
	           raise = true: its bearers have them on the ground from `down` s (a cut), and lift them
	  cast     single men and riders: with = a regiment's id: they go with it, `right` and `ahead` studs from its
	           front's middle; else at (x, z) facing `yaw`, or along `path` at `speed`
	  birds    a flock: from `at` s, off `from`, away along `to` (x, studs up, z)
	who: a name in LOOKS below, or one of Config/People.
	Nobody here can be shot, ordered or bumped into.
]]

local LookRules = require("../Looks/LookRules")

local SceneCasts = {}

local function look(hat: string, coat: string, extras: { string }, dyes: { [string]: number }): LookRules.Look
	local l = LookRules.default("Line")
	l.hat, l.coat, l.extras = hat, coat, extras
	for slot, dye in dyes do
		l.dyes[slot] = dye
	end
	return l
end

--[[
	hatless; bandage: round his head; skirt, shawl: a woman's; drum: at his left thigh; bundle: in the arms.
	Dyes: Config/Palette (22 brown, 24 drab, 21 grey, 16 Prussian blue, 4 brick, 23 black, 20 off-white, 6 buff).
]]
local RED = { coat = 1, facings = 9, trousers = 20, hat = 23, plume = 9, cord = 19, belts = 19, blanket = 21 }
SceneCasts.LOOKS = {
	head = { look = look("hat_field_cap", "coat_lapelled", {}, RED), hatless = true, bandage = true },
	arm = { look = look("hat_field_cap", "coat_lapelled", { "kit_belts" }, RED) },
	crutch = { look = look("hat_shako", "coat_lapelled", { "kit_belts" }, RED) },
	soldier = { look = look("hat_shako", "coat_lapelled", { "kit_belts", "kit_knapsack" }, RED) },
	greatcoat = {
		look = look("hat_field_cap", "coat_greatcoat", { "kit_knapsack" }, {
			coat = 21,
			coat_left = 21,
			coat_right = 21,
			facings = 1,
			trousers = 21,
			hat = 16,
			cord = 19,
			blanket = 24,
		}),
	},
	farmer = {
		look = look(
			"hat_round",
			"coat_closed_single",
			{},
			{ coat = 22, facings = 22, trousers = 24, hat = 22, cord = 23, plume = 22 }
		),
		plain = true,
	},
	carter = {
		look = look(
			"hat_round",
			"coat_closed_double",
			{},
			{ coat = 24, facings = 24, trousers = 22, hat = 23, cord = 22, plume = 23 }
		),
		plain = true,
	},
	woman = {
		look = look("hat_field_cap", "coat_closed_single", {}, { coat = 16, facings = 16, trousers = 23, hat = 23 }),
		hatless = true,
		plain = true,
		skirt = 4,
		shawl = 20,
		bundle = 6,
	},
	widow = {
		look = look("hat_field_cap", "coat_closed_single", {}, { coat = 22, facings = 22, trousers = 23, hat = 23 }),
		hatless = true,
		plain = true,
		skirt = 21,
		shawl = 3,
		bundle = 24,
	},
	-- The enemy's drummer, and his colonel.
	drummer = {
		look = look(
			"hat_shako_straight",
			"coat_lapelled",
			{ "kit_belts" },
			{ coat = 1, facings = 15, trousers = 19, hat = 23, plume = 1, cord = 1, belts = 19 }
		),
		drum = 15,
	},
	colonel = {
		look = look(
			"hat_bicorne",
			"coat_lapelled",
			{ "kit_sash" },
			{ coat = 15, facings = 1, trousers = 19, hat = 23, plume = 1, cord = 7, sash = 1 }
		),
		horse = 7, -- near-black (Horses.COATS)
	},
} :: { [string]: any }

-- A stretch of the column, the first of them ahead. load: what a wagon carries; ride: who sits in its bed.
local function people(): { any }
	return {
		{ kind = "wagon", load = "canvas", back = 0, driver = "carter" },
		{ kind = "man", who = "crutch", clip = "limp", back = 15, side = 4.6, pace = 0.72, bare = false },
		{ kind = "man", who = "woman", clip = "bundle", back = 17, side = -3.2 },
		{ kind = "man", who = "farmer", clip = "bundle", bundle = 24, back = 21, side = -0.4 },
		{ kind = "wagon", load = "wounded", back = 38, driver = "greatcoat", ride = { "head", "arm" } },
		{ kind = "man", who = "head", clip = "arm_hurt", back = 53, side = -3 },
		{ kind = "man", who = "arm", clip = "arm_hurt", back = 55.5, side = 0.6 },
		{ kind = "man", who = "greatcoat", clip = "", back = 59, side = 3.4 },
		{ kind = "led", who = "farmer", clip = "lead", back = 70, side = 0.4 },
		{ kind = "man", who = "widow", clip = "bundle", back = 74, side = -4 },
		{ kind = "wagon", load = "barrels", back = 94, driver = "carter" },
		{ kind = "man", who = "soldier", clip = "shoulder", back = 110, side = -2.4 },
		{ kind = "man", who = "arm", clip = "arm_hurt", back = 111.5, side = 1.4 },
		{ kind = "man", who = "greatcoat", clip = "bundle", bundle = 21, back = 116, side = -1 },
		{ kind = "wagon", load = "canvas", back = 134, driver = "greatcoat" },
		{ kind = "man", who = "crutch", clip = "limp", back = 150, side = 3.8, pace = 0.72, bare = false },
		{ kind = "man", who = "woman", clip = "bundle", back = 153, side = -2.6 },
		{ kind = "wagon", load = "crates", back = 172, driver = "carter" },
		{ kind = "man", who = "head", clip = "arm_hurt", back = 188, side = 2 },
		{ kind = "man", who = "soldier", clip = "shoulder", back = 191, side = -1.6 },
	}
end

SceneCasts.BATTLES = {
	["valley_road/bridge"] = {
		-- From the west, through the hamlet and away down the south road.
		column = {
			path = { { -600, -330 }, { -390, -250 }, { -200, -270 }, { 0, -245 }, { 0, -430 }, { 0, -600 } },
			speed = 4.4,
			start = 735,
			every = 330, -- (less than the road's length: Column makes it that; one stretch at a time)
			till = 540, -- the last wagons are moving a minute before the end
			units = people(),
		},
		mist = {
			lifts = 150,
			{ x = -190, z = 0, w = 420, d = 70, rate = 7, up = 2.5 },
			{ x = 190, z = 0, w = 420, d = 70, rate = 7, up = 2.5 },
			{ x = -190, z = 95, w = 300, d = 90, rate = 6, up = 4 },
			{ x = 150, z = 100, w = 300, d = 90, rate = 6, up = 4 },
		},
		light = { from = "dawn", to = "morning" },
		scenes = {
			opening = {
				marches = {
					{ id = 2, x = -200, z = 506, at = 35.4, speed = 8.6, from = 32, till = 45.4 },
					{ id = 16, x = -286, z = 512, at = 35.4, speed = 8.6, from = 32, till = 45.4 },
					{ id = 8, x = -114, z = 512, at = 35.4, speed = 8.6, from = 32, till = 45.4 },
					{ id = 10, x = -28, z = 508, at = 35.4, speed = 8.6, from = 32, till = 45.4 },
					{ id = 4, x = 60, z = 512, at = 35.4, speed = 8.6, from = 32, till = 45.4 },
					{ id = 18, x = -158, z = 542, at = 35.4, speed = 8.6, from = 32, till = 45.4 },
					{ id = 12, x = -72, z = 542, at = 35.4, speed = 8.6, from = 32, till = 45.4 },
					{ id = 14, x = 140, z = 520, at = 35.4, speed = 8.6, from = 32, till = 45.4 },
				},
				acts = {
					{ id = 1, clip = "fix", from = 22.6, to = 27 },
					{ id = 1, raise = true, down = 27.79, from = 28, to = 29.7 },
				},
				cast = {
					{ kind = "man", who = "drummer", with = 2, right = -6, ahead = 6, clip = "drum" },
					{ kind = "man", who = "drummer", with = 2, right = 6, ahead = 6, clip = "drum" },
					{ kind = "man", who = "drummer", with = 10, right = 0, ahead = 6, clip = "drum" },
					{ kind = "rider", who = "colonel", with = 2, right = 17, ahead = 11 },
				},
				birds = {
					{ at = 2.4, n = 14, from = { -205, 2, 10 }, to = { -60, 62, 60 }, seconds = 9 },
					{ at = 33.2, n = 12, from = { -150, 12, 70 }, to = { -290, 60, -40 }, seconds = 7 },
				},
			},
			won = { acts = { { id = 1, cheer = true, from = 18.2 } } },
			costly = { acts = { { id = 1, lower = true, from = 19.4, to = 21.6 } } },
			lost = { acts = { { id = 1, lower = true, from = 6.2, to = 9 } } },
		},
	},
} :: { [string]: any }

function SceneCasts.get(battle: any): any?
	return if type(battle) == "string" then SceneCasts.BATTLES[battle] else nil
end

return SceneCasts
