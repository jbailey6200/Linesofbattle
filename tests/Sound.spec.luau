--!strict
-- The sound bank and its rules (docs/sound.md): what plays, how many at once, and how often.
local Loudness = require("../src/client/Sound/Loudness")
local MusicBank = require("../src/client/Sound/MusicBank")
local MusicRules = require("../src/client/Sound/MusicRules")
local SoundBank = require("../src/client/Sound/SoundBank")
local SoundRules = require("../src/client/Sound/SoundRules")
local TestKit = require("./lib/TestKit")

local UI = {
	"uiClick",
	"uiConfirm",
	"uiDeny",
	"uiCoin",
	"uiReward",
	"uiStar",
	"uiOpen",
	"uiClose",
	"uiRank",
	"uiCrate",
	"uiNote",
	"uiOrder",
}

local function voice(name: string, rank: number, at: number, till: number): SoundRules.Voice
	return { name = name, rank = rank, at = at, till = till }
end

return function(t: TestKit.Kit)
	t.describe("Sound bank", function()
		t.it("only names clips from the client or by a store id, and every number makes sense", function()
			for name, d in SoundBank.SOUNDS do
				for _, id in d.ids do
					local ok = string.match(id, "^rbxassetid://%d+$")
						or string.match(id, "^rbxasset://sounds/[%w_]+%.%a+%d?$")
					t.expect(if ok then "" else `{name}: {id}`).toBe("")
				end
				t.expect(d.loud > 0 and d.loud <= 500 and d.max >= 1).toBe(true)
				t.expect(d.pitch[1] > 0 and d.pitch[1] <= d.pitch[2]).toBe(true)
				t.expect(d.rank >= 1 and d.rank <= 3 and d.seconds > 0).toBe(true)
				t.expect(d.group == "Battle" or d.group == "Buttons").toBe(true)
				if d.reach then
					t.expect(d.reach[1] < d.reach[2]).toBe(true)
				end
			end
		end)

		t.it("has every sound the rules and the buttons ask for", function()
			for _, name in UI do
				t.expect((SoundBank.get(name) :: any).group).toBe("Buttons")
			end
			for _, kind in { "musket", "pistol", "cannon", "canister", "mortar", "bombBurst" } do
				for _, d in { 10, 200, 900 } do
					t.expect(SoundBank.has(SoundRules.band(kind, d))).toBe(true)
				end
			end
			for _, speed in { 2, 8, 20 } do
				t.expect((SoundBank.get(SoundRules.hoof(speed) :: string) :: any).loop).toBe(true)
			end
			for r = 0, 9 do
				t.expect(SoundBank.has(SoundRules.blow(r % 2 == 0, r / 10))).toBe(true)
			end
		end)

		t.it("every slot has a clip, and an unknown name is just silent", function()
			for name in SoundBank.SOUNDS do
				t.expect(if SoundBank.has(name) then "" else name).toBe("")
			end
			t.expect(SoundBank.has("no such sound")).toBe(false)
		end)

		t.it("the clips of a slot play equally loud, however loud they were recorded", function()
			for name, d in SoundBank.SOUNDS do
				for _, id in d.ids do
					t.expect(if Loudness[id] then "" else `{name}: {id} not measured`).toBe("")
					local volume = SoundBank.volume(id, d.loud)
					local even = math.abs(volume * Loudness[id] - d.loud) < 1e-6 or volume == SoundBank.MOST
					t.expect(even and volume > 0 and volume <= SoundBank.MOST).toBe(true)
				end
			end
		end)

		t.it("a clip that is cut short is no loop", function()
			for _, d in SoundBank.SOUNDS do
				t.expect(d.loop and d.cut).toBe(false)
			end
		end)
	end)

	t.describe("Sound rules", function()
		t.it("the cracks follow the men firing: one for one shot, six for a line, fewer on a phone", function()
			t.expect(SoundRules.cracks(1, false)).toBe(1)
			t.expect(SoundRules.cracks(40, false)).toBe(6)
			t.expect(SoundRules.cracks(40, true)).toBe(4)
			local last = 0
			for men = 1, 60 do
				local n = SoundRules.cracks(men, false)
				t.expect(n >= last and n <= men).toBe(true)
				last = n
			end
			for k = 1, 6 do
				t.expect(SoundRules.crackAt(k, 6, 1) <= 1).toBe(true)
			end
			t.expect(SoundRules.crackAt(1, 1, 1) <= 0.05).toBe(true)
		end)

		t.it("a new sound takes a free voice, and the oldest of its own kind past the limit", function()
			local v = { voice("a", 1, 0, 10), voice("a", 1, 1, 10), voice("b", 1, 0, 2) }
			t.expect(SoundRules.pick(v, "a", 3, 1, 3)).toBe(3)
			t.expect(SoundRules.pick(v, "a", 2, 1, 3)).toBe(1)
			t.expect(SoundRules.pick(v, "a", 2, 1, 0.5)).toBe(nil)
		end)

		t.it("with every voice busy only a lower or equal rank gives way", function()
			local v = { voice("a", 3, 0, 10), voice("b", 2, 0, 10), voice("c", 2, 1, 10) }
			t.expect(SoundRules.pick(v, "d", 4, 1, 5)).toBe(nil)
			t.expect(SoundRules.pick(v, "d", 4, 2, 5)).toBe(2)
			t.expect(SoundRules.pick({ voice("b", 1, 4.9, 10) }, "d", 4, 3, 5)).toBe(nil)
		end)

		t.it("a setting of 0 mutes, a missing one is the default", function()
			t.expect(SoundRules.groupVolume(0, 0.8)).toBe(0)
			t.expect(SoundRules.groupVolume(nil, 0.8)).toBe(0.8)
			t.expect(SoundRules.groupVolume(7, 0.8)).toBe(1)
		end)

		t.it("a phone never loses a sound altogether", function()
			t.expect(SoundRules.most(1, true)).toBe(1)
			t.expect(SoundRules.most(14, true) < 14).toBe(true)
		end)

		t.it("more men fighting is a denser clash, never quicker than ten a second", function()
			t.expect(SoundRules.blowGap(40, 0.5, false) < SoundRules.blowGap(4, 0.5, false)).toBe(true)
			t.expect(SoundRules.blowGap(400, 0, false) >= 0.099).toBe(true)
			t.expect(SoundRules.blowGap(40, 0.2, false) ~= SoundRules.blowGap(40, 0.8, false)).toBe(true)
		end)

		t.it("hooves go by the gait, and none at the halt", function()
			t.expect(SoundRules.hoof(0)).toBe(nil)
			t.expect(SoundRules.hoof(4)).toBe("hoofWalk")
			t.expect(SoundRules.hoof(9)).toBe("hoofTrot")
			t.expect(SoundRules.hoof(30)).toBe("hoofGallop")
			t.expect(SoundRules.beatGap("hoofGallop", 0.5) < SoundRules.beatGap("hoofWalk", 0.5)).toBe(true)
		end)

		t.it("a gun's crew is heard loading once each: the round, then the rammer three times", function()
			local heard, before = {}, 0
			for i = 1, 300 do
				local work = SoundRules.gunWork(before, i * 0.05)
				if work then
					table.insert(heard, work)
				end
				before = i * 0.05
			end
			t.expect(table.concat(heard, " ")).toBe("gunLoad gunRam gunRam gunRam")
			for _, name in heard do
				t.expect(SoundBank.has(name)).toBe(true)
			end
		end)

		t.it("orders: the drum for foot, the bugle for horse and light, a tap for small ones", function()
			t.expect(SoundRules.call("Halt", "Line")).toBe("callDrum")
			t.expect(SoundRules.call("Formation", "Cavalry")).toBe("callBugle")
			t.expect(SoundRules.call("Follow", "Light")).toBe("callBugle")
			t.expect(SoundRules.call("Pace", "Line")).toBe("uiOrder")
			t.expect(SoundRules.call("Charge", "Cavalry")).toBe(nil)
		end)

		t.it("from overhead the ears hang over the field; on the ground they are the camera's", function()
			t.expect(SoundRules.ears(20, 0.4)).toBe(0)
			t.expect(SoundRules.ears(280, 0.1)).toBe(0)
			t.expect(280 * (1 - SoundRules.ears(280, 0.9))).toBeNear(SoundRules.EARS, 1e-6)
		end)

		t.it("ticks once for each of the last five seconds", function()
			local ticks, before = {}, nil :: number?
			for i = 0, 80 do
				local left = 7 - i * 0.1
				local n = SoundRules.tick(before, left)
				if n then
					table.insert(ticks, n)
				end
				before = left
			end
			t.expect(table.concat(ticks, " ")).toBe("5 4 3 2 1")
			t.expect(SoundRules.tick(60, 3)).toBe(nil) -- the clock was cut short
			t.expect(SoundRules.tick(nil, 3)).toBe(nil)
		end)

		t.it("a point: the flag goes up, is ours at the top, comes down, and is lost", function()
			local f = { side = 0, up = 0, going = 0 }
			local heard = {}
			local function to(side: number, from: number, up: number)
				for i = 0, 200 do -- as smooth as a frame at a time
					for _, s in SoundRules.flag(f, side, from + (up - from) * i / 200, 1) do
						table.insert(heard, s)
					end
				end
			end
			to(1, 0, 1)
			to(1, 1, 1)
			to(1, 1, 0)
			to(2, 0, 1)
			t.expect(table.concat(heard, " ")).toBe("flagUp pointTaken flagDown pointLost flagUp")
		end)

		t.it("the server's small corrections don't sound like a new direction", function()
			local f = { side = 1, up = 0.5, going = 1 }
			t.expect(#SoundRules.flag(f, 1, 0.49, 1)).toBe(0)
			t.expect(#SoundRules.flag(f, 1, 0.52, 1)).toBe(0)
		end)

		t.it("victory, defeat, or nothing for a draw or a player who took no side", function()
			t.expect(SoundRules.result(1, 1)).toBe("victory")
			t.expect(SoundRules.result(2, 1)).toBe("defeat")
			t.expect(SoundRules.result(0, 1)).toBe(nil)
			t.expect(SoundRules.result(nil, 1)).toBe(nil)
			t.expect(SoundRules.result(1, nil)).toBe(nil)
		end)
	end)

	t.describe("Music", function()
		local function view(state: string, more: { [string]: any }?): any
			local v: any = { state = state, fielded = true, since = math.huge }
			for k, x in more or {} do
				v[k] = x
			end
			return v
		end

		t.it("every mood has tunes by a store id, and sane numbers", function()
			for _, name in { "camp", "muster", "battle", "closing", "victory", "defeat" } do
				local m = MusicBank.MOODS[name]
				t.expect(#m.tracks > 0 and m.loud > 0 and m.loud < 200 and m.rest[1] <= m.rest[2]).toBe(true)
				for _, track in m.tracks do
					t.expect(string.match(track.id, "^rbxassetid://%d+$") ~= nil).toBe(true)
				end
			end
		end)

		t.it("follows the match", function()
			t.expect(MusicRules.mood(view("Camp", { fielded = false }))).toBe("camp")
			t.expect(MusicRules.mood(view("Battle", { fielded = false }))).toBe("camp")
			t.expect(MusicRules.mood(view("Deploy"))).toBe("muster")
			t.expect(MusicRules.mood(view("Battle", { left = 300 }))).toBe("battle")
			t.expect(MusicRules.mood(view("Battle"))).toBe("battle")
			t.expect(MusicRules.mood(view("Battle", { left = 40 }))).toBe("closing")
		end)

		t.it("the result's music carries over into camp, then stops, or gives way to a new battle", function()
			local won = { result = "victory", since = 20, fielded = false }
			t.expect(MusicRules.mood(view("Camp", won))).toBe("victory")
			t.expect(MusicRules.mood(view("Camp", { result = "defeat", since = 60, fielded = false }))).toBe("camp")
			t.expect(MusicRules.mood(view("Deploy", won))).toBe("muster")
			t.expect(MusicRules.mood(view("Battle", { result = "victory", since = 20, campaign = true })))
				.toBe("victory")
			t.expect(MusicRules.mood(view("Battle", { result = "victory", since = 20 }))).toBe("battle")
		end)

		t.it("never the same tune twice running, and every tune gets its turn", function()
			local seen = {}
			for last = 1, 5 do
				for r = 0, 99 do
					local k = MusicRules.next(5, last, r / 100) :: number
					t.expect(k ~= last and k >= 1 and k <= 5).toBe(true)
					seen[k] = true
				end
			end
			t.expect(#seen).toBe(5)
			t.expect(MusicRules.next(1, 1, 0.5)).toBe(1)
			t.expect(MusicRules.next(0, nil, 0.5)).toBe(nil)
		end)
	end)
end
