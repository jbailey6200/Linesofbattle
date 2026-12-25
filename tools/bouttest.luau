--!strict
-- lune run tools/bouttest : one line charging another as the clients draw it (Brawl + Bouts), men dying as
-- the Sim has them die on average. Prints how near men of different bouts stand, and how long each death's
-- body has left when the fight ends.
local Bouts = require("../src/client/Render/Anim/Bouts")
local Brawl = require("../src/shared/Sim/Brawl")
local DT = 1 / 60
local LIMITS = { 0.5, 1, 1.6, 2.2, 3 }

for run = 1, 4 do
	local men: { any } = {}
	for id = 1, 2 do
		for k = 1, 42 do
			local file, rank = (k - 1) % 20, math.floor((k - 1) / 20)
			local x = (file - 9.5) * 2.4 + (Brawl.hash01(id * 50 + run, k) - 0.5)
			local z = -8 - rank * 3
			local pos = { x = x, z = if id == 1 then z - 10 else -z, yaw = if id == 1 then 0 else math.pi }
			local f: any = Brawl.newFighter(id, k, id, pos, if id == 1 then 18 else Brawl.SURGE, k > 36, 0)
			f.alone = k > 40
			table.insert(men, f)
		end
	end
	local state, now, nextDeath, seed = Bouts.new(), 0, 3, 7 + run
	local near, samples, same, together, waits = table.create(#LIMITS, 0), 0, 0, 0, 0
	local least = math.huge
	local shown, dead = 0, 0
	local held, scening, total = 0, 0, 0
	while now < 35 do
		now += DT
		Bouts.step(state, men, DT, now)
		Brawl.step(men, DT, now, {}, Bouts.REACH)
		if now > nextDeath and #men > 24 then
			nextDeath += 0.55
			seed = (seed * 48271) % 2147483647
			local f = men[seed % #men + 1]
			dead += 1
			if Bouts.slay(state, f.key, now) then
				shown += 1
			end
			table.remove(men, table.find(men, f) :: number)
		end
		if now > 3 then
			for i, f in men do
				local b = state.of[f.key]
				total += 1
				held += if b then 1 else 0
				scening += if b and b.scene then 1 else 0
				local best = math.huge
				for _, o in men do
					if o ~= f and (b == nil or state.of[o.key] ~= b) then
						best = math.min(best, (o.pos.x - f.pos.x) ^ 2 + (o.pos.z - f.pos.z) ^ 2)
					end
				end
				best = math.sqrt(best)
				least = math.min(least, best)
				samples += 1
				for k, limit in LIMITS do
					near[k] += if best < limit then 1 else 0
				end
			end
		end
	end
	local out = {}
	for k, limit in LIMITS do
		table.insert(out, string.format("<%.1f: %.2f%%", limit, near[k] / samples * 100))
	end
	print(
		string.format(
			"run %d: nearest man not in his own bout %s; least %.2f; in bouts %.0f%%, playing %.0f%%; deaths shown %d of %d",
			run,
			table.concat(out, "  "),
			least,
			held / total * 100,
			scening / total * 100,
			shown,
			dead
		)
	)
end
