--!strict
-- Dec 24 (Jeremy): "when your regiment hits somebody and they die, a little red skull and
-- crossbones should pop up like a hit marker". The marker's shapes and its pop (Render/SkullShape);
-- who killed whom is EventCodec's `by` (Net.spec).
local KillQueue = require("../src/client/Render/KillQueue")
local SkullShape = require("../src/client/Render/SkullShape")
local TestKit = require("./lib/TestKit")

local function find(shapes: { SkullShape.Shape }, name: string): SkullShape.Shape
	for _, s in shapes do
		if s.name == name then
			return s
		end
	end
	error(`no shape {name}`)
end

return function(t: TestKit.Kit)
	t.describe("Kill marker (Dec 24)", function()
		t.it("a red skull with black angry eyes, upper teeth and no jaw, the bones crossed below it", function()
			local shapes = SkullShape.shapes()
			local cranium = find(shapes, "Cranium")
			t.expect(cranium.color).toBe(SkullShape.RED)
			-- Eyes black, slanting down toward the nose (inner ends lower: left turned clockwise).
			local l, r = find(shapes, "EyeL"), find(shapes, "EyeR")
			t.expect(l.color).toBe(SkullShape.BLACK)
			t.expect(l.rot > 0 and r.rot < 0).toBe(true)
			t.expect(l.x < 0.5 and r.x > 0.5).toBe(true)
			for _, s in shapes do
				t.expect(s.name ~= "Jaw").toBe(true)
				-- Everything in the box, give or take the knobs' reach.
				t.expect(s.x >= -0.05 and s.x <= 1.05 and s.y >= -0.05 and s.y <= 1.05).toBe(true)
			end
			-- The bones cross below the skull's middle and reach out past its sides.
			for _, name in { "Bone1", "Bone2" } do
				local b = find(shapes, name)
				t.expect(b.y > cranium.y + cranium.h / 2 - 0.1).toBe(true)
				t.expect(b.z < cranium.z).toBe(true) -- drawn under the skull
				t.expect(b.w > cranium.w).toBe(true)
			end
		end)

		t.it("pops quickly, settles, fades by 0.8 s and is gone after", function()
			local s0 = SkullShape.anim(0) :: number
			local peak = SkullShape.anim(SkullShape.POP) :: number
			local mid, fadeMid = SkullShape.anim(0.3)
			t.expect(s0 < 0.5).toBe(true)
			t.expect(peak > 1.1).toBe(true)
			t.expect(mid).toBe(1)
			t.expect(fadeMid).toBe(0)
			local _, late = SkullShape.anim(0.78)
			t.expect(late > 0.8).toBe(true)
			t.expect(SkullShape.anim(SkullShape.LIFE)).toBe(nil)
			t.expect(SkullShape.LIFE).toBeNear(0.8, 0.05)
		end)

		-- Studio, Dec 24: 11 kills by my regiment, 8 skulls. Every mark pops exactly once, on time
		-- when his fall is timed, soon when it isn't, and by LATE whatever happens to the timing.
		t.it("every kill by my regiment gets exactly one skull: timed, untimed, re-timed or lost", function()
			local q = KillQueue.new()
			local now = 0
			local popped: { [string]: number } = {}
			local function step(seconds: number)
				local stop = now + seconds
				while now < stop do
					now += 1 / 60
					for _, m in KillQueue.due(q, now) do
						popped[m.key] = (popped[m.key] or 0) + 1
					end
				end
			end
			-- A volley of 6: each falls as his ball arrives, 1.2 to 1.5 s on (the ball's flight).
			for slot = 1, 6 do
				KillQueue.mark(q, `2:{slot}`, now)
				KillQueue.timed(q, `2:{slot}`, now + 1.2 + slot * 0.05)
			end
			-- Melee and charge deaths: no fall time ever comes.
			KillQueue.mark(q, "4:7", now)
			KillQueue.mark(q, "4:8", now)
			-- A volley death whose Volley record gave no timed fall (no pose for one side).
			KillQueue.mark(q, "6:1", now)
			-- One re-timed by his streak, much later than the volley's guess.
			KillQueue.mark(q, "6:2", now)
			KillQueue.timed(q, "6:2", now + 1.3)
			KillQueue.timed(q, "6:2", now + 2.2)
			-- One timed absurdly late (a lost timing): it still pops by LATE.
			KillQueue.mark(q, "6:3", now)
			KillQueue.timed(q, "6:3", now + 60)
			step(0.3)
			t.expect(popped["4:7"]).toBe(1) -- untimed: at once (GRACE)
			t.expect(popped["6:1"]).toBe(1)
			t.expect(popped["2:1"]).toBe(nil) -- his ball hasn't reached him
			step(1.3)
			for slot = 1, 6 do
				t.expect(popped[`2:{slot}`]).toBe(1)
			end
			t.expect(popped["6:2"]).toBe(nil) -- re-timed later: not yet
			step(2)
			local total = 0
			for _, n in popped do
				t.expect(n).toBe(1)
				total += n
			end
			t.expect(total).toBe(11)
			t.expect(q.marked).toBe(11)
			t.expect(q.popped).toBe(11)
			t.expect(#q.marks).toBe(0)
		end)

		-- Studio, Dec 24: marks were made but nothing drained the queue, and no skull showed.
		t.it("the guard tells a queue that fills but is never drained", function()
			local q = KillQueue.new()
			t.expect(KillQueue.draining(q, 100)).toBe(true) -- empty
			KillQueue.mark(q, "2:5", 100)
			t.expect(KillQueue.draining(q, 101)).toBe(true)
			t.expect(KillQueue.draining(q, 100 + KillQueue.LATE + 2)).toBe(false) -- nobody called due
			t.expect(#KillQueue.due(q, 100 + KillQueue.LATE + 2)).toBe(1) -- drained: pops, and is fine
			t.expect(KillQueue.draining(q, 200)).toBe(true)
		end)

		t.it("KillMarkers drains its own queue every frame, not inside the men's renderer", function()
			local fs = require("@lune/fs")
			local markers = fs.readFile("src/client/Render/KillMarkers.luau")
			local renderer = fs.readFile("src/client/Controllers/SoldierRenderer.luau")
			t.expect(string.find(markers, "RenderStepped:Connect", 1, true) ~= nil).toBe(true)
			t.expect(string.find(markers, "KillQueue.due(queue", 1, true) ~= nil).toBe(true)
			t.expect(string.find(renderer, "KillQueue.due", 1, true)).toBe(nil)
		end)
	end)
end
