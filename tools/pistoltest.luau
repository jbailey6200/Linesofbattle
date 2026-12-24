--!strict
--[[
	pistoltest (Dec 24): what a cavalry regiment's pistols do (Balance weapons.pistol, Fire.luau).
	  lune run tools/pistoltest [seeds = 20] [Line | Square | Light | Cavalry]
	20 riders against a new regiment, with sabres only and with pistols:
	- halt: they stop 35 studs in front and stay for 60 s; men lost on each side
	- charge: they stop there until they have fired (or 3 s), then charge; how often they win
	- plain: they charge at once from 60 studs; how often they win
]]

local process = require("@lune/process")

local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local StatTiers = require("../src/shared/Config/StatTiers")

local seeds = tonumber(process.args[1]) or 20
local only = process.args[2]

local function run(foe: string, pistols: boolean, plan: string, seed: number): (number, number)
	local role = if foe == "Square" then "Line" else foe
	local away = if plan == "plain" then 60 else 35
	local s = Battle.new({
		seed = seed,
		balance = Balance :: any,
		statTiers = StatTiers,
		regiments = {
			{
				id = 1,
				side = 1,
				role = "Cavalry",
				strength = 20,
				x = 0,
				z = -away,
				facing = 0,
				arms = if pistols then { pistol = "pist_american" } else nil,
			},
			{
				id = 2,
				side = 2,
				role = role,
				strength = if role == "Line" then 40 else 20,
				formation = if foe == "Square" then "Square" else nil,
				x = 0,
				z = 0,
				facing = math.pi,
			},
		} :: any,
	})
	local horse, enemy = Battle.regiment(s, 1) :: any, Battle.regiment(s, 2) :: any
	horse.autoCountercharge, enemy.autoCountercharge = false, false
	local charged = false
	local limit = if plan == "halt" then 60 else 180
	while s.time < limit and horse.strength > 0 and enemy.strength > 0 do
		if not charged and (plan == "plain" or (plan == "charge" and (horse.reload > 0 or s.time > 3))) then
			charged = true
			Battle.order(s, 1, { kind = "Charge", targetId = 2 } :: any)
		end
		Battle.step(s)
	end
	return horse.strength, enemy.strength
end

for _, foe in { "Line", "Square", "Light", "Cavalry" } do
	if only and only ~= foe then
		continue
	end
	for _, plan in { "halt", "charge", "plain" } do
		for _, pistols in { false, true } do
			local mine, theirs, wins = 0, 0, 0
			for seed = 1, seeds do
				local a, b = run(foe, pistols, plan, seed)
				mine += a
				theirs += b
				wins += if b <= 0 and a > 0 then 1 else 0
			end
			print(
				string.format(
					"%-8s %-7s %-8s riders left %5.1f  enemy left %5.1f  wiped out %3.0f%%",
					foe,
					plan,
					if pistols then "pistols" else "sabres",
					mine / seeds,
					theirs / seeds,
					wins / seeds * 100
				)
			)
		end
	end
end
