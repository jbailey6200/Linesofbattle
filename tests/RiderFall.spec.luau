--!strict
-- A dead horseman comes off his horse (Jeremy Dec 25: "ragdoll off their horse when killed by anything").
local RiderFall = require("../src/client/Render/Anim/RiderFall")
local TestKit = require("./lib/TestKit")

local GRAVITY = 196.2
local SEAT, LYING = 6.8, 1 -- studs his root is above the ground in the saddle, and lying
local BARREL = 1.6 -- half a horse's width, and some

return function(t: TestKit.Kit)
	t.describe("RiderFall", function()
		t.it("he is clear of the horse's side before he is down, whichever way it faces", function()
			for deg = 0, 330, 30 do
				local x, z = math.sin(math.rad(deg)), math.cos(math.rad(deg))
				for _, side in { 1, -1 } do
					for _, speed in { 0, 18, 32 } do
						local vx, vy, vz = RiderFall.velocity(x, z, side, speed)
						local down = (vy + math.sqrt(vy * vy + 2 * GRAVITY * (SEAT - LYING))) / GRAVITY
						local left = vx * z - vz * x -- (facing +Z, his left is +X)
						t.expect(left * side * down > BARREL + 1).toBe(true)
						-- He goes on with the horse, but slower than it.
						local along = vx * x + vz * z
						t.expect(along < math.max(speed, 0.01) and (speed == 0 or along > 0)).toBe(true)
					end
				end
			end
		end)
		t.it("off the other side from the one a shot horse rolls to; both sides about as often otherwise", function()
			t.expect(RiderFall.side(3, 1)).toBe(-1)
			t.expect(RiderFall.side(3, -1)).toBe(1)
			local left = 0
			for slot = 1, 20 do
				left += if RiderFall.side(slot) == 1 then 1 else 0
			end
			t.expect(left >= 8 and left <= 12).toBe(true)
		end)
	end)
end
