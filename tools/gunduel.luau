--!strict
--[[
	gunduel (Dec 25): a line of 40 with one long arm against a line of 40 with the line musket, all Standard.
	  lune run tools/gunduel <weapon id> [battles = 60] [blade = side_bayonet]
	stand: both stand and shoot for 240 s at 100 and at 200 studs. close: the musket marches in from 300 studs to 90 and
	then shoots; charge: it marches in the same way and charges at 60. Wins are by men left.
]]

local process = require("@lune/process")

local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local StatTiers = require("../src/shared/Config/StatTiers")

local GUN = process.args[1] or "wpn_rifle"
local SEEDS = tonumber(process.args[2]) or 60
local BLADE = process.args[3] or "side_bayonet"

local function spec(id: number, gun: string, z: number, facing: number): any
	return {
		id = id,
		side = id,
		strength = 40,
		x = 0,
		z = z,
		facing = facing,
		tier = 1,
		arms = { musket = gun, blade = if id == 1 then BLADE else "side_bayonet" },
	}
end

local function fight(how: string, gap: number, seed: number): (number, number)
	local s = Battle.new({
		seed = seed,
		balance = Balance,
		statTiers = StatTiers,
		regiments = { spec(1, GUN, 0, 0), spec(2, "wpn_musket_line", gap, math.pi) },
	} :: any)
	local a, b = Battle.regiment(s, 1) :: any, Battle.regiment(s, 2) :: any
	if how ~= "stand" then
		Battle.order(s, 2, { kind = "Move", x = 0, z = if how == "close" then 90 else 55, facing = math.pi })
	end
	local charged = false
	while s.time < 240 and a.strength > 0 and b.strength > 0 do
		Battle.step(s)
		if how == "charge" and not charged and b.z <= 60 then
			charged = true
			Battle.order(s, 2, { kind = "Charge", targetId = 1 })
		end
	end
	return a.strength, b.strength
end

for _, c in { { "stand", 100 }, { "stand", 200 }, { "close", 300 }, { "charge", 300 } } :: { { any } } do
	local wins, left, other = 0, 0, 0
	for seed = 1, SEEDS do
		local a, b = fight(c[1], c[2], seed)
		wins += if a > b then 1 elseif a == b then 0.5 else 0
		left += a
		other += b
	end
	print(
		string.format(
			"%-22s %-6s %3d  wins %3.0f%%  left %4.1f v %4.1f",
			GUN,
			c[1],
			c[2],
			wins / SEEDS * 100,
			left / SEEDS,
			other / SEEDS
		)
	)
end
