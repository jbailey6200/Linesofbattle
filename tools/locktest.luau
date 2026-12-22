--!strict
--[[
	locktest (item 19): the charge's lock distance at 20, 30 and 40 studs.
	  lune run tools/locktest [seeds = 100]
	- Evasion: a 40-man line charges another 40-man line from 90-120 studs (seeded); the target is
	  ordered to march straight away 1, 2 or 3 s after the charge order. Share that gets clear (the
	  charge misses).
	- Contact: the same with no evasion: share of charges that end in contact.
	- Loaded line: the target stands loaded and not holding fire (it gives its point-blank volley at
	  lock-in). After 60 s, who has more men left: the charger's win share and the men lost.
]]

local process = require("@lune/process")

local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")

local SEEDS = tonumber(process.args[1]) or 100

local function copy(t: any): any
	local out = {}
	for k, v in t do
		out[k] = if type(v) == "table" then copy(v) else v
	end
	return out
end

local function setup(B: any, seed: number, loaded: boolean): any
	local gap = 90 + (seed * 37 % 28) -- inside the 120-stud reach
	local s = Battle.new({
		seed = seed,
		balance = B,
		regiments = {
			{ id = 1, side = 1, strength = 40, x = 0, z = 0, facing = 0, holdFire = true },
			{ id = 2, side = 2, strength = 40, x = 0, z = gap, facing = math.pi, holdFire = not loaded },
		},
	})
	local target = Battle.regiment(s, 2) :: any
	target.holdFacing = true
	if loaded then
		target.reload = 0
	else
		target.reload = 999
	end
	return s
end

for _, lock in { 20, 30, 40 } do
	local B = copy(Balance)
	B.charge.infantryLock = lock
	local cleared = { 0, 0, 0 }
	for i, after in { 1, 2, 3 } do
		for seed = 1, SEEDS do
			local s = setup(B, seed, false)
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			local locked, ended = false, false
			for tick = 1, math.floor(30 / B.tickSeconds) do
				if tick == math.floor(after / B.tickSeconds) then
					local t = Battle.regiment(s, 2) :: any
					Battle.order(s, 2, { kind = "Move", x = t.x, z = t.z + 600, facing = 0 })
				end
				for _, e in Battle.step(s) do
					local ev = e :: any
					if ev.kind == "Charge" and ev.regiment == 1 then
						if ev.what == "locked" then
							locked = true
						elseif ev.what == "missed" or ev.what == "end" then
							ended = true
						end
					end
				end
				if locked or ended then
					break
				end
			end
			if not locked then
				cleared[i] += 1
			end
		end
	end
	local contact = 0
	for seed = 1, SEEDS do
		local s = setup(B, seed, false)
		Battle.order(s, 1, { kind = "Charge", targetId = 2 })
		for _ = 1, math.floor(20 / B.tickSeconds) do
			local hit = false
			for _, e in Battle.step(s) do
				local ev = e :: any
				if ev.kind == "Charge" and ev.regiment == 1 and ev.what == "impact" then
					hit = true
				end
			end
			if hit then
				contact += 1
				break
			end
		end
	end
	local wins, lost1, lost2 = 0, 0, 0
	for seed = 1, SEEDS do
		local s = setup(B, seed, true)
		Battle.order(s, 1, { kind = "Charge", targetId = 2 })
		for _ = 1, math.floor(60 / B.tickSeconds) do
			Battle.step(s)
		end
		local a, b = Battle.regiment(s, 1) :: any, Battle.regiment(s, 2) :: any
		lost1 += 40 - a.strength
		lost2 += 40 - b.strength
		if a.strength > b.strength then
			wins += 1
		end
	end
	print(
		string.format(
			"lock %d: gets clear when ordered away 1 s / 2 s / 3 s after the order: %d%% / %d%% / %d%%; contact without evasion %d%%; charge at a loaded line: charger wins %d%%, lost %.1f v %.1f",
			lock,
			math.round(cleared[1] / SEEDS * 100),
			math.round(cleared[2] / SEEDS * 100),
			math.round(cleared[3] / SEEDS * 100),
			math.round(contact / SEEDS * 100),
			math.round(wins / SEEDS * 100),
			lost1 / SEEDS,
			lost2 / SEEDS
		)
	)
end
