--!strict
-- What a battery (20 men, two guns) does to a standing line of 40, and to one that walks at it:
--   lune run tools/guntest
local Battle = require("../src/shared/Sim/Battle")
local Fixtures = require("../tests/lib/Fixtures")

local B = Fixtures.balance
local RUNS = 40

local function fight(shot: string, far: number, seconds: number, order: any?): (number, number, number)
	local killed, lost, broke = 0, 0, 0
	for seed = 1, RUNS do
		local state = Battle.new({
			seed = seed,
			balance = B,
			regiments = {
				{ id = 1, side = 1, role = "Artillery", strength = 20, x = 0, z = 0, facing = 0 },
				{ id = 2, side = 2, strength = 40, x = 0, z = far, facing = math.pi },
			},
		})
		Battle.order(state, 1, { kind = "Shot", shot = (if shot == "auto" then nil else shot) :: any })
		if order then
			Battle.order(state, 2, order)
		else
			Battle.order(state, 2, { kind = "FireMode", holdFire = true })
		end
		local ran = false
		for _ = 1, seconds / B.tickSeconds do
			for _, e in Battle.step(state) do
				if e.kind == "MoraleState" and e.regiment == 2 and (e.state == "Broken" or e.state == "Spent") then
					ran = true
				end
			end
			if ran then
				break
			end
		end
		killed += 40 - (Battle.regiment(state, 2) :: any).strength
		lost += 20 - (Battle.regiment(state, 1) :: any).strength
		broke += if ran then 1 else 0
	end
	return killed / RUNS, lost / RUNS, broke / RUNS * 100
end

print("standing line, one minute: men it loses, how often it breaks")
for _, far in { 60, 100, 150, 250, 350 } do
	for _, shot in { "round", "canister" } do
		local k, _, b = fight(shot, far, 60)
		print(string.format("  %-8s at %3d studs: %4.1f of 40, breaks %3.0f%%", shot, far, k, b))
	end
end
print("a line that walks up from 250 studs and fires, two minutes")
for _, shot in { "round", "canister", "auto" } do
	local k, l, b = fight(shot, 250, 120, { kind = "Move", x = 0, z = 60, facing = math.pi })
	print(string.format("  %-8s line loses %4.1f and breaks %3.0f%%; the battery loses %4.1f of 20", shot, k, b, l))
end
