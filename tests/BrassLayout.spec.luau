--!strict
-- The brass HUD (Jeremy's UI concept, Dec 22).
local BrassLayout = require("../src/client/UI/BrassLayout")
local Strings = require("../src/shared/Strings")
local TestKit = require("./lib/TestKit")

local PHONES = { { 667, 375 }, { 844, 390 }, { 932, 430 }, { 1024, 768 } }
local SCREENS = { { 1280, 720 }, { 1366, 768 }, { 1920, 1080 }, { 2560, 1440 }, { 1024, 768 } }

local function overlap(a: any, b: any): boolean
	return a.x < b.x + b.w - 0.01 and b.x < a.x + a.w - 0.01 and a.y < b.y + b.h - 0.01 and b.y < a.y + a.h - 0.01
end

local function view(over: { [string]: any }?): any
	local v: any = { role = "Line", formation = "Line", canOrder = true, chargeReady = true }
	for k, x in over or {} do
		v[k] = x
	end
	return v
end

local function ids(list: { any }): string
	local out = {}
	for _, it in list do
		table.insert(out, it.id)
	end
	return table.concat(out, " ")
end

return function(t: TestKit.Kit)
	t.describe("Brass HUD", function()
		t.it("has Position and the seven orders, on PC and touch", function()
			local pc = BrassLayout.items(view(), false, 1, Strings)
			t.expect(ids(pc)).toBe("Position Follow Run Halt FireNow HoldFire Charge Formation")
			t.expect(ids(BrassLayout.items(view(), true, 1, Strings)))
				.toBe("Position Follow Run Halt FireNow HoldFire Charge Formation")
			t.expect(ids(BrassLayout.items(view({ positionArmed = true }), true, 1, Strings)))
				.toBe("Dial:Cancel Dial:Place")
			for _, it in pc do
				t.expect(type(it.label)).toBe("string")
				t.expect(type(it.tip)).toBe("string")
			end
		end)

		t.it("sets the formation plate by unit and offers the line again after", function()
			local function formation(over: any): any
				local list = BrassLayout.items(view(over), false, 1, Strings)
				return list[#list]
			end
			t.expect(formation({}).label).toBe("Form Square")
			t.expect(formation({}).arg).toBe("Square")
			t.expect(formation({ formation = "Square" }).arg).toBe("Line")
			t.expect(formation({ role = "Cavalry" }).label).toBe("Form Wedge")
			t.expect(formation({ role = "Light" }).label).toBe("Deploy Stakes")
			t.expect(formation({ role = "Light", stakes = true }).label).toBe("Take Up Stakes")
			t.expect(formation({ role = "Artillery", formation = "Limbered" }).label).toBe("Unlimber")
			t.expect(formation({ role = "Artillery", formation = "Unlimbered" }).arg).toBe("Limbered")
			t.expect(formation({ role = "Artillery", formation = "Unlimbered", changing = true }).label)
				.toBe("Unlimbering")
		end)

		t.it("gives guns round shot and canister in place of Fire and Charge, the ordered one lit", function()
			for _, touch in { false, true } do
				local list = BrassLayout.items(view({ role = "Artillery", formation = "Limbered" }), touch, 1, Strings)
				t.expect(ids(list)).toBe("Position Follow Run Halt Round HoldFire Canister Formation")
				t.expect(list[5].on).toBe(true)
				t.expect(list[7].on).toBe(false)
			end
			local told = BrassLayout.items(view({ role = "Artillery", canister = true }), false, 1, Strings)
			t.expect(told[5].on).toBe(false)
			t.expect(told[7].on).toBe(true)
		end)

		t.it("dims muskets for cavalry, Fire while loading, and everything while locked", function()
			local horse = BrassLayout.items(view({ role = "Cavalry" }), false, 1, Strings)
			t.expect(ids(horse)).toBe("Position Follow Run Halt Charge Formation") -- no plates for muskets
			t.expect(horse[5].dim).toBe(false)
			t.expect(BrassLayout.items(view(), false, 0.4, Strings)[5].dim).toBe(true)
			for _, it in BrassLayout.items(view({ locked = true }), true, 1, Strings) do
				t.expect(it.dim).toBe(true)
			end
			t.expect(BrassLayout.items(view({ locked = true, fallBack = true }), true, 1, Strings)[1].id)
				.toBe("Dial:FallBack")
		end)

		t.it("keeps every piece on the screen and off the others", function()
			local function check(w: number, h: number, touch: boolean, n: number)
				local l = BrassLayout.new(w, h, touch, n)
				local all: { any } =
					{ l.map, l.men, l.clock, l.stamina[1], l.stamina[2], l.pair[1], l.settings, l.prompt }
				for _, list in { l.plates } do
					for _, r in list :: { any } do
						table.insert(all, r)
					end
				end
				if touch then
					table.insert(all, l.glass)
					table.insert(all, l.eagle)
					t.expect((l.eagle :: any).w >= 44).toBe(true)
					t.expect(overlap(l.ribbons[2], l.eagle) or overlap(l.counts[2], l.eagle)).toBe(false)
					local tablet = math.min(w, h) >= 600
					local jump = if tablet
						then { x = w - 170, y = h - 210, w = 120, h = 120 }
						else { x = w - 95, y = h - 90, w = 70, h = 70 }
					table.insert(all, jump)
					table.insert(all, { x = 0, y = 0, w = 100, h = 44 }) -- Roblox's own buttons
				end
				for i, a in all do
					t.expect(a.x >= 0 and a.y >= 0 and a.x + a.w <= w + 0.01 and a.y + a.h <= h + 0.01).toBe(true)
					for j = i + 1, #all do
						t.expect(overlap(a, all[j])).toBe(false)
					end
				end
				for _, p in l.plates do
					t.expect(p.w >= 44 and p.h >= 44).toBe(true)
					if touch then
						t.expect(p.w >= 52 and p.h >= 52).toBe(true)
					end
				end
				if touch then
					t.expect(l.settings.w >= 44).toBe(true)
				end
				t.expect(overlap(l.ribbons[2], l.settings)).toBe(false)
				t.expect(overlap(l.hint, l.prompt)).toBe(false)
				t.expect(overlap(l.ribbons[2], l.map)).toBe(false)
				for k = 1, 2 do
					t.expect(overlap(l.stamina[k], l.counts[k])).toBe(false)
					t.expect(l.stamina[k].h >= 10).toBe(true)
					t.expect(overlap(l.pair[k], l.stamina[k])).toBe(false)
					t.expect(l.pair[k].h >= 13).toBe(true)
				end
			end
			for _, s in PHONES do
				check(s[1], s[2], true, 8)
				check(s[1], s[2], true, 6)
				check(s[1], s[2], true, 4)
			end
			for _, s in SCREENS do
				check(s[1], s[2], false, 8)
				check(s[1], s[2], false, 4)
			end
		end)

		t.it("names a different gamepad button for every order, and different icons for Follow and Run", function()
			for _, over in { {}, { positionArmed = true }, { role = "Cavalry" } } do
				local seen: { [string]: boolean } = {}
				for _, it in BrassLayout.items(view(over), false, 1, Strings) do
					t.expect(it.pad ~= nil and not seen[it.pad]).toBe(true)
					seen[it.pad] = true
				end
			end
			local list = BrassLayout.items(view(), false, 1, Strings)
			t.expect(list[2].icon ~= list[3].icon).toBe(true)
		end)

		t.it("lights Run while they run, and dims Run and Charge when they are too tired", function()
			local function find(list: { any }, id: string): any
				for _, it in list do
					if it.id == id then
						return it
					end
				end
				return nil
			end
			local fresh = BrassLayout.items(view({ chargeReady = true }), false, 1, Strings)
			t.expect(find(fresh, "Run").on).toBe(false)
			t.expect(find(fresh, "Run").arg).toBe(true)
			t.expect(find(fresh, "Run").key).toBe("R")
			t.expect(find(fresh, "Charge").dim).toBe(false)
			local running = BrassLayout.items(view({ running = true, stamina = 10 }), false, 1, Strings)
			t.expect(find(running, "Run").on).toBe(true)
			t.expect(find(running, "Run").dim).toBe(false) -- they can always slow to the walk
			t.expect(find(running, "Run").arg).toBe(false)
			local tired = BrassLayout.items(view({ stamina = 24, chargeReady = true }), false, 1, Strings)
			t.expect(find(tired, "Run").dim).toBe(true)
			t.expect(find(tired, "Charge").dim).toBe(true)
			t.expect(find(tired, "Charge").label).toBe(Strings.Hud.Tired)
			t.expect(find(tired, "Charge").tip).toBe(Strings.Hud.ChargeTiredTip)
		end)

		t.it("offers only Cancel and Place while a line is laid out (no spacing control)", function()
			local list = BrassLayout.items(view({ positionArmed = true }), false, 1, Strings)
			t.expect(list[1].key).toBe("P")
			t.expect(list[2].key).toBe("Enter")
		end)

		t.it("puts north up and east right on the map, and holds the far ones on the rim", function()
			local x, y = BrassLayout.onMap(0, 100, 0, 0, 300)
			t.expect(x).toBe(0.5)
			t.expect(y < 0.5).toBe(true)
			t.expect(BrassLayout.onMap(-100, 0, 0, 0, 300) > 0.5).toBe(true)
			local rx, ry = BrassLayout.onMap(-9000, 0, 0, 0, 300)
			t.expect(math.sqrt((rx - 0.5) ^ 2 + (ry - 0.5) ^ 2) <= 0.41).toBe(true)
		end)
	end)
end
