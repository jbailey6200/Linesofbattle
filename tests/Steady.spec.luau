--!strict
-- Steadiness (Jeremy Dec 23: "they moved so erratically couldn't even tell kinda what they were
-- doing"): a regiment that set off keeps on to its place, a place that moved a little is the same
-- place, a pair's band and line of the list don't flicker, and real threats still get a quick answer.
local Balance = require("../src/server-storage/Balance")
local HoldPlanner = require("../src/shared/Sim/HoldPlanner")
local TestKit = require("./lib/TestKit")

local B = Balance :: any
local S = B.ai.steady
local T = B.ai.tree
local O = B.ai.odds

local function view(over: { [string]: any }?): any
	local v: { [string]: any } = {
		gap = 10,
		band = "Even",
		friendD = 250,
		retreating = false,
		retreatLeft = 0,
		retreatReady = true,
		helping = false,
		enemyD = math.huge,
		losing = false,
		freeNode = false,
	}
	for k, x in over or {} do
		v[k] = x
	end
	return v
end

return function(t: TestKit.Kit)
	t.describe("AI general: steadiness (Take and Hold)", function()
		t.it("is on, with a commitment of 6 to 8 s and dead zones of 15 to 20 studs and about 20 degrees", function()
			t.expect(S.on).toBe(true)
			t.expect(S.commitSeconds >= 6 and S.commitSeconds <= 8).toBe(true)
			t.expect(S.deadZone >= 15 and S.deadZone <= 20).toBe(true)
			t.expect(S.faceDeadDeg).toBe(20)
		end)

		t.it("keeps a marching regiment on its move for the commitment, unless something real happens", function()
			local m = { issuedSlot = { x = 0, z = 0, facing = 0 }, issuedAt = 100 }
			local marching = { x = -50, z = 0, move = {} }
			local far = { x = 60, z = 0, facing = 0 }
			-- A new place 60 studs off, 3 s after it set off: it keeps on.
			t.expect(HoldPlanner.keepsOn(m, marching, far, 103, S, false)).toBe(false)
			-- ... unless something real happened (charged, enemy in range, partner down).
			t.expect(HoldPlanner.keepsOn(m, marching, far, 103, S, true)).toBe(true)
			-- Once the commitment is out it takes the new place.
			t.expect(HoldPlanner.keepsOn(m, marching, far, 100 + S.commitSeconds, S, false)).toBe(true)
			-- Off: always sent (the old behaviour).
			t.expect(HoldPlanner.keepsOn(m, marching, far, 103, nil, false)).toBe(true)
			-- Never sent anywhere yet: sent.
			t.expect(HoldPlanner.keepsOn({}, marching, far, 103, S, false)).toBe(true)
		end)

		t.it("treats a place within the dead zone as the same place, marching or standing", function()
			local m = { issuedSlot = { x = 0, z = 0, facing = 0 }, issuedAt = 0 }
			local near = { x = S.deadZone - 2, z = 0, facing = math.rad(S.faceDeadDeg - 5) }
			local turned = { x = 0, z = 0, facing = math.rad(S.faceDeadDeg + 5) }
			local marching = { x = -50, z = 0, move = {} }
			local standing = { x = 0, z = 0 }
			t.expect(HoldPlanner.keepsOn(m, marching, near, 60, S, false)).toBe(false)
			t.expect(HoldPlanner.keepsOn(m, standing, near, 60, S, false)).toBe(false)
			-- A front turned past the facing dead zone is a new place.
			t.expect(HoldPlanner.keepsOn(m, standing, turned, 60, S, false)).toBe(true)
			-- Standing a dead zone off its own place after the commitment: sent back to it.
			local astray = { x = 0, z = S.deadZone + 5 }
			t.expect(HoldPlanner.keepsOn(m, astray, m.issuedSlot, 60, S, false)).toBe(true)
			t.expect(HoldPlanner.keepsOn(m, astray, m.issuedSlot, 2, S, false)).toBe(false)
		end)

		t.it("changes a pair's band only once its Odds are well past the edge for a few seconds", function()
			local sb = HoldPlanner.steadyBand
			-- Just under 0.75: still Even (inside the margin).
			local band, pending = sb("Even", nil, O.even * (1 - S.bandMargin / 2), 10, O, S)
			t.expect(band).toBe("Even")
			t.expect(pending).toBe(nil)
			-- Past the margin: pending, still Even ...
			band, pending = sb("Even", nil, O.even * (1 - S.bandMargin * 1.5), 10, O, S)
			t.expect(band).toBe("Even")
			t.expect(pending and pending.band).toBe("Behind")
			band, pending = sb("Even", pending, O.even * (1 - S.bandMargin * 1.5), 10 + S.bandSeconds / 2, O, S)
			t.expect(band).toBe("Even")
			-- ... and Behind once it has stayed there bandSeconds.
			band, pending = sb("Even", pending, O.even * (1 - S.bandMargin * 1.5), 10 + S.bandSeconds, O, S)
			t.expect(band).toBe("Behind")
			t.expect(pending).toBe(nil)
			-- Back over the edge in between: the wait starts again.
			local _, p2 = sb("Even", nil, O.even * 0.85, 0, O, S)
			local b3, p3 = sb("Even", p2, O.even * 0.99, 2, O, S)
			t.expect(b3).toBe("Even")
			t.expect(p3).toBe(nil)
			-- Up: Ahead needs 1.5 × (1 + margin).
			t.expect((sb("Even", nil, O.ahead * 1.05, 0, O, S))).toBe("Even")
			-- A real turn of the fight (well past the edge, a regiment broke or came up): at once.
			t.expect((sb("Even", nil, O.even * (1 - S.bandAtOnce - 0.05), 0, O, S))).toBe("Swamped")
			t.expect((sb("Behind", nil, math.huge, 0, O, S))).toBe("Ahead")
			-- Off: the raw band.
			t.expect((sb("Even", nil, O.even * 0.9, 0, O, nil))).toBe("Behind")
		end)

		t.it("keeps a pair on its line of the list a few seconds, but answers danger at once", function()
			local c = HoldPlanner.choose
			-- Fighting, the enemy foot steps just out of meetRadius: it fights on (edge and dwell).
			t.expect(c(view({ enemyD = T.meetRadius + 10, was = 5, age = 1 }), T, S)).toBe(5)
			t.expect(c(view({ enemyD = T.meetRadius + 10, was = 5, age = 30 }), T, S)).toBe(5)
			t.expect(c(view({ enemyD = T.meetRadius + S.meetLeave + 10, was = 5, age = 30 }), T, S)).toBe(7)
			-- Just went over to marching on: it doesn't turn round to a help call 2 s later ...
			t.expect(c(view({ helping = true, enemyD = 300, was = 7, age = 2 }), T, S)).toBe(7)
			t.expect(c(view({ helping = true, enemyD = 300, was = 7, age = S.stepSeconds }), T, S)).toBe(4)
			-- ... but an enemy coming near a pair on the march is met at once,
			t.expect(c(view({ enemyD = 200, was = 7, age = 1 }), T, S)).toBe(5)
			-- and a band gone Behind or Swamped is answered at once.
			t.expect(c(view({ band = "Behind", enemyD = 200, was = 5, age = 1 }), T, S)).toBe(3)
			-- A line it can't stay on (no caller any more) is left at once.
			t.expect(c(view({ enemyD = 400, was = 4, age = 1 }), T, S)).toBe(7)
			-- Closing up goes on until the gap is well closed.
			t.expect(c(view({ gap = T.closeUp - 5, was = 1, age = 30 }), T, S)).toBe(1)
			t.expect(c(view({ gap = T.closeUp * S.closeUpEnd - 5, was = 1, age = 30 }), T, S)).toBe(7)
			-- Off: the plain list.
			t.expect(c(view({ helping = true, enemyD = 300, was = 7, age = 2 }), T)).toBe(4)
		end)

		t.it("a pair going to help keeps on while its caller calls, instead of swapping helpers", function()
			local calls = {
				{ id = 1, x = 0, z = 0, calling = true, free = false },
				{ id = 2, x = 300, z = 0, calling = false, free = true },
				{ id = 3, x = 250, z = 0, calling = false, free = true }, -- now nearer
			}
			local fresh = HoldPlanner.answer(calls :: any, T.helpRadius)
			t.expect(fresh[3]).toBe(1)
			local kept = HoldPlanner.answer(calls :: any, T.helpRadius, { [2] = 1 }, S.helpKeep)
			t.expect(kept[2]).toBe(1)
			t.expect(kept[3]).toBe(nil)
			-- The caller no longer calls: nobody goes.
			calls[1].calling = false
			local none = HoldPlanner.answer(calls :: any, T.helpRadius, { [2] = 1 }, S.helpKeep)
			t.expect(none[2]).toBe(nil)
		end)
	end)
end
