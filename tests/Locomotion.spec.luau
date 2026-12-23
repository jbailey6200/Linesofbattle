--!strict
local Locomotion = require("../src/shared/Sim/Locomotion")
local TestKit = require("./lib/TestKit")

local DT = 1 / 60

-- Steps a man until he stops (or `seconds` pass); returns the time taken, his top speed and the
-- furthest he got past the spot along the way (overshoot).
local function walk(
	s: Locomotion.State,
	tx: number,
	tz: number,
	facing: number,
	cap: number,
	delay: number,
	seconds: number
)
	local time, top, past = 0, 0, 0
	local dirX, dirZ = tx - s.x, tz - s.z
	local len = math.sqrt(dirX * dirX + dirZ * dirZ)
	if len > 0 then
		dirX, dirZ = dirX / len, dirZ / len
	end
	while time < seconds do
		local v = Locomotion.step(s, tx, tz, facing, DT, cap, delay)
		time += DT
		top = math.max(top, v)
		past = math.max(past, (s.x - tx) * dirX + (s.z - tz) * dirZ)
		if v == 0 and s.x == tx and s.z == tz and time > delay + DT then
			break
		end
	end
	return time, top, past
end

return function(t: TestKit.Kit)
	t.describe("Locomotion (Jeremy Dec 21: men walk to their spots)", function()
		t.it("never goes past the cap, and the cap is at most 1.2x the regiment's speed (Dec 23)", function()
			-- Weight: catching up no faster than 1.2x (was 1.5x), and a man closing up in a standing
			-- line walks (about 5 studs/s, was 9): no sprinting into place.
			local cap = Locomotion.cap(13)
			t.expect(cap).toBeNear(13 * 1.2, 1e-6)
			t.expect(Locomotion.cap(0)).toBeNear(Locomotion.MIN_SPEED * 1.2, 1e-6)
			t.expect(Locomotion.cap(0) <= 5.5).toBe(true)
			t.expect(Locomotion.cap(0) >= 4.5).toBe(true)
			local s = Locomotion.new(0, 0, 0)
			local _, top = walk(s, 0, 100, 0, cap, 0, 30)
			t.expect(top <= cap + 1e-6).toBe(true)
			t.expect(top > cap * 0.95).toBe(true)
		end)

		t.it("speeds up over ACCEL_TIME (0.7 s, Dec 23), not at once", function()
			t.expect(Locomotion.ACCEL_TIME >= 0.6).toBe(true)
			local s = Locomotion.new(0, 0, 0)
			local cap = 10
			local v = Locomotion.step(s, 0, 50, 0, 0.05, cap, 0)
			t.expect(v).toBeNear(cap * 0.05 / Locomotion.ACCEL_TIME, 1e-6)
		end)

		t.it("arrives on his spot without overshooting or creeping in", function()
			for _, d in { 0.4, 2, 7, 25, 120 } do
				local s = Locomotion.new(0, 0, 0)
				local cap = 10
				local time, _, past = walk(s, d, 0, 0, cap, 0, 60)
				t.expect(s.x).toBe(d)
				t.expect(s.z).toBe(0)
				t.expect(past <= 1e-9).toBe(true)
				-- About the time of accelerate, cruise and brake, not an exponential tail.
				local ideal = d / cap + Locomotion.ACCEL_TIME
				t.expect(time < ideal + 0.6).toBe(true)
			end
		end)

		t.it("waits his start delay when an order comes, then steps off", function()
			local s = Locomotion.new(0, 0, 0)
			local v = 0
			for _ = 1, 10 do -- 1/6 s, inside a 0.25 s delay
				v = Locomotion.step(s, 0, 30, 0, DT, 10, 0.25)
			end
			t.expect(v).toBe(0)
			t.expect(s.z).toBe(0)
			for _ = 1, 20 do
				v = Locomotion.step(s, 0, 30, 0, DT, 10, 0.25)
			end
			t.expect(v > 0).toBe(true)
		end)

		t.it("faces the way he walks, then turns to the ordered facing on arrival", function()
			local s = Locomotion.new(0, 0, 0)
			-- Walk 20 studs along +x; the order faces -z (pi).
			for _ = 1, 110 do
				Locomotion.step(s, 20, 0, math.pi, DT, 10, 0)
			end
			t.expect(s.yaw).toBeNear(math.pi / 2, 0.05) -- facing +x, the way he walks
			walk(s, 20, 0, math.pi, 10, 0, 30)
			for _ = 1, 40 do -- turn time on the spot
				Locomotion.step(s, 20, 0, math.pi, DT, 10, 0)
			end
			t.expect(math.abs(math.abs(s.yaw) - math.pi) < 1e-6).toBe(true)
		end)

		t.it("an about-face with no move is only a turn, eased in and out over about TURN_TIME", function()
			local s = Locomotion.new(5, 5, 0)
			local time = 0
			while math.abs(math.abs(s.yaw) - math.pi) > 1e-6 and time < 2 do
				Locomotion.step(s, 5, 5, math.pi, DT, 10, 0)
				time += DT
			end
			t.expect(s.x).toBe(5)
			t.expect(s.z).toBe(5)
			t.expect(time).toBeNear(Locomotion.TURN_TIME, 0.12)
			t.expect(time >= 0.75).toBe(true) -- not on a dime (Dec 23; was 0.35 s)
		end)

		t.it("eases into a turn: slow at first, quickest half way, slow at the end", function()
			local s = Locomotion.new(0, 0, 0)
			local rates = {}
			local last = 0
			for i = 1, 60 do
				Locomotion.step(s, 0, 0, math.pi, DT, 10, 0)
				rates[i] = math.abs(s.yaw - last) / DT
				last = s.yaw
			end
			local peak = 0
			for _, r in rates do
				peak = math.max(peak, r)
			end
			t.expect(rates[2] < peak * 0.25).toBe(true)
			t.expect(peak <= 2 * math.pi / Locomotion.TURN_TIME + 1e-6).toBe(true)
		end)

		t.it("turns about only once his start delay is up (an about-face ripples through the block)", function()
			local s = Locomotion.new(0, 0, 0)
			for _ = 1, 20 do -- 1/3 s inside a 0.5 s delay; his spot moved a little (the block's depth)
				Locomotion.step(s, 0, -1, math.pi, DT, 10, 0.5)
			end
			t.expect(s.yaw).toBe(0)
			for _ = 1, 90 do
				Locomotion.step(s, 0, -1, math.pi, DT, 10, 0.5)
			end
			t.expect(math.abs(math.abs(s.yaw) - math.pi) < 1e-6).toBe(true)
		end)

		t.it("a standing man nudged a hair off his spot stays put (no fidgeting)", function()
			local s = Locomotion.new(0, 0, 0)
			s.x = 0.2 -- pushed by a neighbour
			for _ = 1, 30 do
				Locomotion.step(s, 0, 0, 0, DT, 10, 0)
			end
			t.expect(s.x).toBe(0.2)
		end)

		t.it("a sidestep under 3 studs keeps the ordered facing", function()
			local s = Locomotion.new(0, 0, 0)
			local worst = 0
			for _ = 1, 90 do
				Locomotion.step(s, 2, 0, 0, DT, 10, 0)
				worst = math.max(worst, math.abs(s.yaw))
			end
			t.expect(worst).toBe(0)
			t.expect(s.x).toBe(2)
		end)

		t.it("turns to face the march when his spot moves a little every frame (a marching line)", function()
			local s = Locomotion.new(0, 0, 0)
			-- The regiment faces +z but marches along +x at 6 studs/s: the spot creeps 0.1 a frame.
			local tx = 0
			for _ = 1, 180 do
				tx += 6 * DT
				Locomotion.step(s, tx, 0, 0, DT, Locomotion.cap(6), 0)
			end
			t.expect(s.yaw).toBeNear(math.pi / 2, 0.05)
			-- The line halts: he stops and turns back to the ordered facing.
			for _ = 1, 90 do
				Locomotion.step(s, tx, 0, 0, DT, Locomotion.cap(6), 0)
			end
			t.expect(s.yaw).toBeNear(0, 1e-6)
		end)

		t.it("picks idle, walk or jog from his own speed, with legs matched to the ground", function()
			t.expect(Locomotion.gait(0)).toBe("idle")
			t.expect(Locomotion.gait(0.3)).toBe("idle")
			t.expect(Locomotion.gait(5)).toBe("walk")
			t.expect(Locomotion.gait(15)).toBe("jog")
			t.expect(Locomotion.rate(8, 16)).toBeNear(0.5, 1e-9)
			-- The walk cycle advances by distance: 2 strides of ground is two whole cycles.
			local s = Locomotion.new(0, 0, 0)
			walk(s, 0, Locomotion.STRIDE * 2.25, 0, 8, 0, 30)
			t.expect(s.phase).toBeNear(0.25, 1e-6)
		end)
	end)
end
