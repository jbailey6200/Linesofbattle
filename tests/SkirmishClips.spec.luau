--!strict
-- Light infantry in loose order: each man's own shots and knee (Render/Anim/SkirmishClips), and that every
-- clip the game asks for by name exists.
local BrawlClips = require("../src/client/Render/Anim/BrawlClips")
local FightKeys = require("../src/client/Render/Anim/FightKeys")
local KneelKeys = require("../src/client/Render/Anim/KneelKeys")
local LanceKeys = require("../src/client/Render/Anim/LanceKeys")
local PistolKeys = require("../src/client/Render/Anim/PistolKeys")
local RideKeys = require("../src/client/Render/Anim/RideKeys")
local SkirmishClips = require("../src/client/Render/Anim/SkirmishClips")
local TestKit = require("./lib/TestKit")

return function(t: TestKit.Kit)
	t.describe("SkirmishClips", function()
		local function kneeler(): number
			for slot = 1, 40 do
				if SkirmishClips.kneels(slot, 0) then
					return slot
				end
			end
			error("nobody kneels")
		end
		t.it("about two men in five kneel, and not always the same ones", function()
			local count, changed = 0, 0
			for slot = 1, 40 do
				count += if SkirmishClips.kneels(slot, 0) then 1 else 0
				changed += if SkirmishClips.kneels(slot, 0) ~= SkirmishClips.kneels(slot, 1) then 1 else 0
			end
			t.expect(count >= 12 and count <= 20).toBe(true)
			t.expect(changed > 5).toBe(true)
		end)
		t.it("a man loads once after his own shot, then waits for his turn", function()
			local man = SkirmishClips.new()
			t.expect((SkirmishClips.pose(man, 0, 40, false))).toBe("stand")
			SkirmishClips.shot(man, 10)
			local name, at, span = SkirmishClips.pose(man, 25, 40, false)
			t.expect(name).toBe("reload")
			t.expect(at).toBe(15)
			t.expect(span).toBe(30)
			t.expect((SkirmishClips.pose(man, 41, 40, false))).toBe("stand")
			t.expect((SkirmishClips.pose(man, 41, 40, true))).toBe("present")
		end)
		t.it("he goes down, waits, aims, fires and gets up to load", function()
			local slot, man = kneeler(), SkirmishClips.new()
			t.expect((SkirmishClips.clip(man, slot, "stand", 100, nil, 0))).toBe("kneel_down")
			t.expect((SkirmishClips.clip(man, slot, "stand", 101, nil, 0))).toBe("kneel_wait")
			t.expect((SkirmishClips.clip(man, slot, "present", 102, 102, 0))).toBe("kneel_aim")
			SkirmishClips.shot(man, 103)
			t.expect((SkirmishClips.clip(man, slot, "fire", 103, nil, 0))).toBe("kneel_fire")
			t.expect((SkirmishClips.clip(man, slot, "reload", 104, nil, 0))).toBe("kneel_up")
			t.expect((SkirmishClips.clip(man, slot, "reload", 104.5, nil, 0))).toBe("kneel_up")
			t.expect((SkirmishClips.clip(man, slot, "reload", 106, nil, 0))).toBe(nil)
		end)
		t.it("a man who walks is on his feet", function()
			local slot, man = kneeler(), SkirmishClips.new()
			SkirmishClips.clip(man, slot, "stand", 0, nil, 0)
			SkirmishClips.stand(man)
			t.expect(man.down).toBe(nil)
		end)
	end)
	t.describe("Clips by name", function()
		t.it("every rider's clip has its twin with a lance, as long", function()
			for name, clip in RideKeys.clips do
				local twin = LanceKeys.clips["lance_" .. string.sub(name, 6)]
				if twin == nil or math.abs(twin.seconds - clip.seconds) > 0.011 then
					error(`{name} has no lance clip of its length`)
				end
			end
		end)
		t.it("the lengths written in the code are the clips'", function()
			for name, seconds in BrawlClips.RIDE do
				t.expect(math.abs(RideKeys.clips[name].seconds - seconds) < 0.011).toBe(true)
			end
			for name, seconds in BrawlClips.SECONDS do
				t.expect(math.abs(FightKeys.clips[name].seconds - seconds) < 0.011).toBe(true)
			end
			t.expect(KneelKeys.clips.kneel_down.seconds).toBe(SkirmishClips.DOWN)
			t.expect(KneelKeys.clips.kneel_up.seconds).toBe(SkirmishClips.UP)
			t.expect(KneelKeys.clips.kneel_wait.seconds).toBe(SkirmishClips.WAIT)
			t.expect(KneelKeys.clips.kneel_aim.seconds).toBe(SkirmishClips.AIM)
			t.expect(KneelKeys.clips.kneel_fire.seconds).toBe(SkirmishClips.FIRE)
		end)
		t.it("a pistol can be drawn, held, aimed, fired and put away, on foot and mounted", function()
			for _, what in { "draw", "ready", "aim", "fire", "stow" } do
				t.expect(PistolKeys.clips["pistol_" .. what] ~= nil).toBe(true)
				t.expect(PistolKeys.clips["ride_pistol_" .. what] ~= nil).toBe(true)
			end
			t.expect(PistolKeys.clips.pistol_reload ~= nil).toBe(true)
		end)
	end)
end
