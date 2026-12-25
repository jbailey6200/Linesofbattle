--!strict
-- lune run tools/drawtest : charges as the clients draw them (tests/lib/Drawn: the real renderer), and every
-- step of a living man over 1 stud in one 60 fps frame, by what he was in.
local Drawn = require("../tests/lib/Drawn")

local function show(name: string, a: string, b: string, far: number, sees: ((at: any) -> boolean)?)
	local n = { Line = 40, Cavalry = 20, Light = 20 }
	local log = Drawn.battle({
		regiments = {
			{ id = 1, side = 1, role = a, strength = n[a], x = 0, z = 0, facing = 0 },
			{ id = 2, side = 2, role = b, strength = n[b], x = 0, z = 100, facing = math.pi },
		},
		orders = { { id = 1, order = { kind = "Charge", targetId = 2 } } },
		seconds = 45,
		least = 1,
		camera = { x = far, y = 12, z = 60 },
		onScreen = sees,
	})
	local worst, over3 = { 0, 0 }, { 0, 0 } -- in sight, out of it
	local by: { [string]: number } = {}
	for _, s in log.steps do
		local k = if s.seen then 1 else 2
		worst[k] = math.max(worst[k], s.studs)
		over3[k] += if s.studs > 3 then 1 else 0
		local why = `{if s.seen then "seen" else "unseen"}, {s.state}{if s.was ~= s.slot then ", another slot" else ""}`
		by[why] = (by[why] or 0) + 1
	end
	print(
		string.format(
			"%s: %d frames; in sight longest %.2f, over 3: %d; out of sight longest %.2f, over 3: %d",
			name,
			log.frames,
			worst[1],
			over3[1],
			worst[2],
			over3[2]
		)
	)
	for why, n in by do
		print(`    {n} over 1 ({why})`)
	end
end

show("line on line, near", "Line", "Line", 40)
show("line on line, 200 studs off", "Line", "Line", 200)
-- Looking at one end of it: men in sight, the regiments' centres and ends not.
show("line on line, 200 studs off, part of it in sight", "Line", "Line", 200, function(at: any): boolean
	return at.X > 8 and at.X < 35
end)
show("horse on line, near", "Cavalry", "Line", 40)
show("horse on horse, near", "Cavalry", "Cavalry", 40)
