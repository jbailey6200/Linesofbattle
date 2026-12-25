--!strict
-- What a regiment does between fights (Jeremy Dec 25: "do the animations").
local FieldClips = require("../src/client/Render/Anim/FieldClips")
local FieldKeys = require("../src/client/Render/Anim/FieldKeys")
local Formations = require("../src/shared/Sim/Formations")
local OfficerPose = require("../src/client/Render/OfficerPose")
local TestKit = require("./lib/TestKit")

return function(t: TestKit.Kit)
	t.describe("FieldClips", function()
		t.it("every man of a square looks away from its middle, and the colours to the front", function()
			local mask = table.create(42, true)
			local places = Formations.squareLayout(mask)
			local half = 1
			for _, p in places do
				half = math.max(half, math.abs(p.x))
			end
			local faces: { [number]: number } = {}
			for slot, p in places do
				local out = FieldClips.outward(p.x, p.z, half)
				if slot > 40 then
					t.expect(out).toBe(0)
				else
					-- (his way out from the middle, x along the front and z behind it)
					t.expect(p.x * math.sin(out) + (half - p.z) * math.cos(out) >= half - 0.11).toBe(true)
					local deg = math.round(math.deg(out))
					faces[deg] = (faces[deg] or 0) + 1
				end
			end
			for _, deg in { 0, 90, -90, 180 } do
				t.expect((faces[deg] or 0) >= 9).toBe(true)
			end
			t.expect(faces[45] == 1 and faces[-45] == 1 and faces[135] == 1 and faces[-135] == 1).toBe(true)
		end)

		t.it("men work at the stakes with an enemy in sight, and not on the march or in a fight", function()
			for _, pose in { "stand", "reload", "makeReady", "present", "fire" } do
				t.expect(FieldClips.works(pose)).toBe(true)
			end
			for _, pose in { "march", "charge", "melee" } do
				t.expect(FieldClips.works(pose)).toBe(false)
			end
			t.expect(FieldClips.works(nil)).toBe(false)
		end)

		t.it("a face fires at what is before it, not at what is behind the square", function()
			t.expect(FieldClips.faces(0, math.rad(50))).toBe(true)
			t.expect(FieldClips.faces(math.pi, math.rad(-170))).toBe(true)
			t.expect(FieldClips.faces(math.pi / 2, math.rad(-90))).toBe(false)
		end)

		t.it("clips and times fit the clips made, and stay in 0 to 1", function()
			for name, seconds in FieldClips.SECONDS do
				if name ~= "ride_raise" then
					t.expect(math.abs(FieldKeys.clips[name].seconds - seconds) < 0.01).toBe(true)
				end
			end
			t.expect(FieldKeys.clips.brace_down.seconds).toBe(FieldClips.DOWN)
			t.expect(FieldKeys.clips.brace.seconds).toBe(FieldClips.HOLD)
			for slot = 1, 20 do
				for at = 0, 12, 0.7 do
					for _, how in { "foot", "gunner", "rider" } do
						local name, u = FieldClips.cheer(at, slot, how :: any)
						t.expect(u >= 0 and u <= 1).toBe(true)
						t.expect(name ~= nil or at < FieldClips.CHEER_SPREAD).toBe(true)
					end
					local _, b = FieldClips.brace(at, slot)
					local _, s = FieldClips.stakes("on", at, slot)
					t.expect(b >= 0 and b <= 1 and s >= 0 and s <= 1).toBe(true)
				end
			end
		end)
	end)

	t.describe("Officer's other orders", function()
		t.it("follow what the player orders", function()
			t.expect(OfficerPose.signFor("Follow", false)).toBe("march")
			t.expect(OfficerPose.signFor("Follow", true)).toBe("halt")
			t.expect(OfficerPose.signFor("Halt", false)).toBe("halt")
			t.expect(OfficerPose.signFor("Formation", false)).toBe("form")
			t.expect(OfficerPose.signFor("FireNow", false)).toBe("fire")
			t.expect(OfficerPose.signFor("Target", false)).toBe(nil)
		end)

		t.it("raise the arm and let it down again, shorter than the charge", function()
			for order in OfficerPose.ORDERS do
				local long = OfficerPose.seconds(order :: any)
				t.expect(long < OfficerPose.SECONDS).toBe(true)
				local arm, _, weight = OfficerPose.angles(0.4, order :: any)
				t.expect(arm > 100 and weight == 1).toBe(true)
				local _, _, last = OfficerPose.angles(long - 0.001, order :: any)
				t.expect(last < 0.01).toBe(true)
			end
		end)
	end)
end
