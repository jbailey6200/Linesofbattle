--!strict
-- Item 19: the front ranks pair off in hand to hand.
local FightPairs = require("../src/client/Render/Anim/FightPairs")
local Poses = require("../src/client/Render/Poses")
local TestKit = require("./lib/TestKit")

return function(t: TestKit.Kit)
	t.describe("Fight pairs (item 19)", function()
		t.it("men facing each other share a key", function()
			-- Side 1 faces +z at z 0; side 2 faces -z at z 3; files 2.5 studs apart.
			for _, x in { -40, -12.5, 0, 7.5, 33 } do
				t.expect(FightPairs.key(x, 0, 0)).toBe(FightPairs.key(x, 3, math.pi))
			end
			t.expect(FightPairs.key(0, 0, 0) ~= FightPairs.key(5, 0, 0)).toBe(true)
		end)

		t.it("while one strikes the man facing him parries or is hit, and they take turns", function()
			local struck = { [1] = 0, [2] = 0 }
			for step = 0, 400 do
				local now = step * 0.05
				for key = -10, 10 do
					local a = FightPairs.clip(1, key, true, now)
					local b = FightPairs.clip(2, key, true, now)
					local aStrikes = a == "thrust" or a == "butt"
					local bStrikes = b == "thrust" or b == "butt"
					t.expect(aStrikes and bStrikes).toBe(false)
					if aStrikes then
						t.expect(b == "parry" or b == "hit" or b == "guard").toBe(true)
						struck[1] += 1
					elseif bStrikes then
						t.expect(a == "parry" or a == "hit" or a == "guard").toBe(true)
						struck[2] += 1
					else
						t.expect(a).toBe("guard")
						t.expect(b).toBe("guard")
					end
				end
			end
			t.expect(struck[1] > 0 and struck[2] > 0).toBe(true)
			t.expect(math.abs(struck[1] - struck[2]) < 0.1 * (struck[1] + struck[2])).toBe(true)
		end)

		t.it("the hit lands with the blow: no reaction before the thrust reaches him", function()
			for step = 0, 400 do
				local now = step * 0.02
				for key = -6, 6 do
					local a, au = FightPairs.clip(1, key, true, now)
					local b = FightPairs.clip(2, key, true, now)
					if (a == "thrust" or a == "butt") and b == "hit" then
						t.expect(au * FightPairs.SECONDS[a] >= FightPairs.CONTACT - 0.03).toBe(true)
					end
				end
			end
		end)

		t.it("rear ranks stand on guard; a regiment in melee takes the melee pose", function()
			t.expect((FightPairs.clip(1, 3, false, 1.7))).toBe("guard")
			local _, u = FightPairs.clip(2, 4, true, 12.3)
			t.expect(u >= 0 and u <= 1).toBe(true)
			t.expect(Poses.choose({
				inMelee = true,
				charging = true,
				firedAgo = 99,
				reloadPhase = 255,
				marching = false,
				holdFire = false,
				hasTarget = true,
			})).toBe("melee")
		end)
	end)
end
