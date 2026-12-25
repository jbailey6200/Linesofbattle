--!strict
-- The new uniform set in the designer, shop and saves (docs/lobby-panels.md "Unit designer", docs/schema.md
-- 2 -> 3): migration of old looks, the server's check of every coat, hat, extra and dye slot, the prices,
-- and that the catalog matches Config/UniformKit piece for piece.
local fs = require("@lune/fs")

local Catalog = require("../src/shared/Config/Catalog")
local Lobby = require("../src/shared/Config/Economy")
local LookRules = require("../src/shared/Looks/LookRules")
local Profile = require("../src/shared/Lobby/Profile")
local Shop = require("../src/shared/Lobby/Shop")
local TestKit = require("./lib/TestKit")

-- Config/UniformKit item -> its piece names, read from the generated file (it needs Vector3, so
-- Lune can't require it).
local function kitPieces(): { [string]: { [string]: boolean } }
	local text = fs.readFile("src/shared/Config/UniformKit.luau")
	local out: { [string]: { [string]: boolean } } = {}
	local current: string? = nil
	for line in string.gmatch(text, "[^\n]+") do
		local item = string.match(line, '^%s*%["([%w%-]+)"%] = table%.freeze')
		if item then
			current = item
			out[item] = {}
		end
		local piece = string.match(line, '^%s*name = "([%w_]+)"')
		if piece and current then
			out[current][piece] = true
		end
	end
	return out
end

local function sorted(set: { [string]: boolean }): string
	local list = {}
	for k in set do
		table.insert(list, k)
	end
	table.sort(list)
	return table.concat(list, ",")
end

return function(t: TestKit.Kit)
	t.describe("Uniform set: catalog", function()
		t.it("every foot hat, coat and extra matches Config/UniformKit's pieces", function()
			local kit = kitPieces()
			local def = Catalog.UNITS.Line
			t.expect(#def.hats).toBe(12)
			t.expect(#def.coats).toBe(4)
			for _, list in { def.hats, def.extras } do
				for _, id in list do
					local item = Catalog.get(id) :: any
					local want = kit[item.kit]
					t.expect(want ~= nil).toBe(true)
					local have: { [string]: boolean } = { fixed = want.fixed }
					for _, p in item.pieces do
						have[p] = true
						t.expect(Catalog.PIECE_SLOT[p] ~= nil).toBe(true)
					end
					t.expect(sorted(have)).toBe(sorted(want))
				end
			end
			local great = Catalog.get("coat_greatcoat") :: any
			local skirts = kit[great.skirts]
			local have: { [string]: boolean } = { fixed = skirts.fixed }
			for _, p in great.pieces do
				have[p] = true
			end
			t.expect(sorted(have)).toBe(sorted(skirts))
		end)
		t.it("the old hat ids mean the new set's flared shako, bicorne and tricorne", function()
			t.expect((Catalog.get("hat_shako") :: any).kit).toBe("shako-flared")
			t.expect((Catalog.get("hat_bicorne") :: any).kit).toBe("bicorne")
			t.expect((Catalog.get("hat_tricorne") :: any).kit).toBe("tricorne")
		end)
		t.it("no cuirass for foot (it clashes with belts, sashes and knapsack)", function()
			for _, id in Catalog.UNITS.Line.extras do
				t.expect((Catalog.get(id) :: any).kit ~= "cuirass").toBe(true)
			end
		end)
		t.it("cavalry pick from the same coats, hats, kit and dyes as the infantry", function()
			local line, horse = Catalog.UNITS.Line, Catalog.UNITS.Cavalry
			for _, list in { "coats", "hats", "extras" } do
				t.expect((horse :: any)[list]).toEqual((line :: any)[list])
				for _, id in (horse :: any)[list] do
					t.expect(table.find((Catalog.get(id) :: any).units, "Cavalry") ~= nil).toBe(true)
				end
			end
			local a: any, b: any = LookRules.default("Line"), LookRules.default("Cavalry")
			b.extras = table.clone(a.extras)
			t.expect(LookRules.slots(b)).toEqual(LookRules.slots(a))
			t.expect(LookRules.default("Cavalry").dyes.coat).toBe(a.dyes.coat)
		end)
		t.it("a rider saved in one of the two old store uniforms wears the set, his flag kept", function()
			for old, new in Catalog.OLD_HATS do
				local was: any = LookRules.default("Cavalry")
				was.hat, was.coat, was.extras, was.dyes = old, nil, {}, {}
				was.flag.pattern = "pat_pales"
				local look = LookRules.repair(was, "Cavalry")
				t.expect(look.hat).toBe(new)
				t.expect(look.coat).toBe("coat_lapelled")
				t.expect(look.extras).toEqual({ "kit_belts" })
				t.expect(look.dyes.coat).toBe(1)
				t.expect(#LookRules.slots(look) > 3).toBe(true)
				t.expect(look.flag.pattern).toBe("pat_pales")
			end
			local data = Profile.migrate({ dataVersion = Profile.VERSION, owned = { hat_cav_bearskin = true } }, 1)
			t.expect(data.owned.hat_bearskin).toBe(true) -- what he paid for stays his
			t.expect(data.owned.hat_cav_bearskin).toBe(nil)
		end)
	end)

	t.describe("Uniform set: prices", function()
		local FREE =
			{ coat_lapelled = true, hat_shako = true, hat_field_cap = true, kit_belts = true, kit_knapsack = true }
		t.it("free: lapelled coat, flared shako, field cap, cross-belts, knapsack; the rest 4,000", function()
			local def = Catalog.UNITS.Line
			for _, list in { def.coats, def.hats, def.extras } do
				for _, id in list do
					local item = Catalog.get(id) :: any
					if FREE[id] then
						t.expect(item.free).toBe(true)
						t.expect(item.price).toBe(0)
						t.expect(item.shop).toBe(false)
					else
						t.expect(item.free).toBe(false)
						t.expect(item.price).toBe(4000)
						t.expect(item.shop).toBe(true)
					end
				end
			end
			t.expect(Lobby.PRICES.coat).toBe(4000)
			t.expect(Lobby.PRICES.extra).toBe(4000)
		end)
		t.it("a coat is bought with gold, once", function()
			local d: any = { gold = 5000, owned = {} }
			t.expect((Shop.buy(d, "coat_greatcoat"))).toBe(true)
			t.expect(d.gold).toBe(1000)
			t.expect(select(2, Shop.buy(d, "coat_greatcoat"))).toBe("owned")
			t.expect(select(2, Shop.buy(d, "kit_sash"))).toBe("gold")
			t.expect(select(2, Shop.buy(d, "kit_belts"))).toBe("notForSale")
		end)
	end)

	t.describe("Uniform set: the server's check", function()
		local ALL: { [string]: boolean } = {}
		for _, id in Catalog.ORDER do
			ALL[id] = true
		end
		t.it("the default and bot looks pass and wear the free set", function()
			for _, unit in { "Line", "Light", "Cavalry" } do
				local look = LookRules.default(unit)
				t.expect(look.coat).toBe("coat_lapelled")
				t.expect(table.concat(look.extras, ","))
					.toBe(if unit == "Cavalry" then "kit_belts" else "kit_belts,kit_knapsack")
				t.expect(#LookRules.missing(look, {})).toBe(0)
				for side = 1, 2 do
					local bot = LookRules.sideLook(side, unit) :: any
					local clean = LookRules.clean(bot, unit) :: any
					t.expect(clean ~= nil).toBe(true)
					t.expect(clean.hat).toBe(if side == 1 then "hat_shako" else "hat_shako_straight")
				end
			end
			t.expect((LookRules.sideLook(2, "Cavalry") :: any).dyes.coat).toBe(15)
			t.expect((LookRules.sideLook(1, "Line") :: any).dyes.coat).toBe(1) -- red coats
			t.expect((LookRules.sideLook(2, "Line") :: any).dyes.coat).toBe(15) -- blue coats
		end)
		t.it("refuses unknown coats, hats and extras, and items of another kind", function()
			local function why(change: (any) -> ()): string?
				local look: any = LookRules.default("Line")
				change(look)
				return select(2, LookRules.validate(look, "Line", ALL, true))
			end
			t.expect(why(function(l)
				l.coat = "coat_nonsense"
			end)).toBe("coat")
			t.expect(why(function(l)
				l.coat = "hat_bicorne"
			end)).toBe("coat")
			t.expect(why(function(l)
				l.hat = "coat_greatcoat"
			end)).toBe("hat")
			t.expect(why(function(l)
				l.extras = { "kit_belts", "kit_nonsense" }
			end)).toBe("extra")
			t.expect(why(function(l)
				l.extras = { "hat_shako" }
			end)).toBe("extra")
			t.expect(why(function(l)
				l.extras = { "kit_belts", "kit_belts" }
			end)).toBe("extra")
			t.expect(why(function(l)
				l.extras = "kit_belts"
			end)).toBe("extra")
			t.expect(why(function(l)
				l.extras = { [1] = "kit_belts", [3] = "kit_sash" }
			end)).toBe("extra")
			t.expect(why(function(l)
				l.extras = { "kit_belts", "kit_knapsack", "kit_sash", "kit_double_sash", "kit_belts" }
			end)).toBe("extra")
		end)
		t.it("refuses the cuirass, for a rider too; he wears a greatcoat and sash if he likes", function()
			local look: any = LookRules.default("Line")
			look.extras = { "kit_cuirass" }
			t.expect(select(2, LookRules.validate(look, "Line", ALL, true))).toBe("extra")
			local cav: any = LookRules.default("Cavalry")
			cav.coat, cav.hat, cav.extras = "coat_greatcoat", "hat_dragoon", { "kit_sash" }
			cav.dyes.sash = 7
			local worn = LookRules.validate(cav, "Cavalry", ALL, true) :: any
			t.expect(worn.coat).toBe("coat_greatcoat")
			t.expect(worn.dyes.sash).toBe(7)
			cav.extras = { "kit_cuirass" }
			t.expect(select(2, LookRules.validate(cav, "Cavalry", ALL, true))).toBe("extra")
		end)
		t.it("sash and double sash are not worn together", function()
			local look: any = LookRules.default("Line")
			look.extras = { "kit_sash", "kit_double_sash" }
			t.expect(select(2, LookRules.validate(look, "Line", ALL, true))).toBe("combo")
			look.extras = { "kit_double_sash", "kit_belts" }
			local ok = LookRules.validate(look, "Line", ALL, true) :: any
			t.expect(table.concat(ok.extras, ",")).toBe("kit_belts,kit_double_sash") -- Catalog order
		end)
		t.it("refuses wearing a coat, hat or extra not owned", function()
			for _, change in
				{
					function(l: any)
						l.coat = "coat_greatcoat"
					end,
					function(l: any)
						l.hat = "hat_bearskin"
					end,
					function(l: any)
						l.extras = { "kit_sash" }
					end,
				}
			do
				local look: any = LookRules.default("Line")
				change(look)
				t.expect(select(2, LookRules.validate(look, "Line", {}, true))).toBe("notOwned")
				t.expect(LookRules.validate(look, "Line", ALL, true) ~= nil).toBe(true)
			end
		end)
		t.it("a dye slot only where a worn piece has it", function()
			local look: any = LookRules.default("Line")
			-- Flared shako, belts and knapsack: cords, belts, blanket, plume; no sash, no tartan.
			local slots = table.concat(LookRules.slots(look), ",")
			t.expect(slots).toBe("coat,facings,trousers,hat,plume,cord,belts,blanket")
			look.hat = "hat_dragoon" -- felt and plume only
			look.extras = { "kit_double_sash" }
			look.dyes.cord = 3
			look.dyes.tartan = 4
			local clean = LookRules.validate(look, "Line", ALL, true) :: any
			t.expect(table.concat(LookRules.slots(clean), ",")).toBe("coat,facings,trousers,hat,plume,sash,sash_under")
			t.expect(clean.dyes.cord).toBe(nil)
			t.expect(clean.dyes.tartan).toBe(nil)
			t.expect(clean.dyes.belts).toBe(nil)
			t.expect(clean.dyes.sash ~= nil).toBe(true)
			look = LookRules.default("Line")
			look.hat = "hat_bonnet"
			t.expect(table.find(LookRules.slots(look), "tartan_2") ~= nil).toBe(true)
			look.hat = "hat_bearskin" -- no felt: no hat dye
			t.expect(table.find(LookRules.slots(look), "hat")).toBe(nil)
			look.coat = "coat_greatcoat" -- its skirts take the coat dye: no slot of their own
			t.expect(#LookRules.slots(look)).toBe(#LookRules.slots((function()
				local l: any = LookRules.default("Line")
				l.hat = "hat_bearskin"
				return l
			end)()))
		end)
		t.it("a bad dye on a new slot is refused", function()
			local look: any = LookRules.default("Line")
			look.dyes.belts = 99
			t.expect(select(2, LookRules.validate(look, "Line", ALL, true))).toBe("colour")
			look.dyes.belts = 14 -- royal blue, not free
			t.expect(select(2, LookRules.validate(look, "Line", {}, true))).toBe("notOwned")
		end)
		t.it("randomise keeps to owned pieces and never pairs the sashes", function()
			local seed = 7
			local function pick(n: number): number
				seed = (seed * 1103515245 + 12345) % 2147483648
				return seed % n + 1
			end
			for _ = 1, 200 do
				local look = LookRules.randomise("Line", {}, pick)
				t.expect(#LookRules.missing(look, {})).toBe(0)
				local rich = LookRules.randomise("Light", ALL, pick)
				t.expect(LookRules.clean(rich, "Light") ~= nil).toBe(true)
			end
		end)
	end)

	t.describe("Uniform set: saves from version 2", function()
		local v2 = {
			dataVersion = 2,
			gold = 300,
			owned = { hat_bicorne = true, dye_14 = true },
			unit = "Line",
			looks = {
				Line = {
					hat = "hat_bicorne",
					dyes = { coat = 14, facings = 9, trousers = 20, hat = 23 },
					flag = { pattern = "pat_hoist", colours = { 1, 9, 19 }, emblem = "emb_muskets", emblemColour = 7 },
				},
				Light = {
					hat = "hat_shako",
					dyes = { coat = 10, facings = 1, trousers = 21, hat = 23, plume = 10 },
					flag = { pattern = "pat_hoist", colours = { 10, 1, 19 }, emblem = "emb_muskets", emblemColour = 7 },
				},
				Cavalry = {
					hat = "hat_cav_shako",
					dyes = {},
					flag = { pattern = "pat_hoist", colours = { 1, 15, 19 }, emblem = "emb_muskets", emblemColour = 7 },
				},
			},
		}
		t.it("old looks load with the lapelled coat, belts and knapsack, hat and dyes kept", function()
			local data, ok = Profile.migrate(v2, 10)
			t.expect(ok).toBe(true)
			t.expect(data.dataVersion).toBe(Profile.VERSION)
			local line = data.looks.Line :: any
			t.expect(line.hat).toBe("hat_bicorne") -- the new set's bicorne
			t.expect(line.coat).toBe("coat_lapelled")
			t.expect(table.concat(line.extras, ",")).toBe("kit_belts,kit_knapsack")
			t.expect(line.dyes.coat).toBe(14)
			t.expect(line.dyes.hat).toBe(23)
			t.expect(line.dyes.cord).toBe(LookRules.SLOT_DEFAULTS.cord) -- new slots: defaults
			t.expect(line.dyes.belts).toBe(LookRules.SLOT_DEFAULTS.belts)
			t.expect(line.dyes.plume).toBe(LookRules.SLOT_DEFAULTS.plume) -- the new bicorne has one
			t.expect(data.looks.Light.hat).toBe("hat_shako")
			t.expect(data.looks.Light.dyes.plume).toBe(10)
			t.expect(data.looks.Cavalry.coat).toBe("coat_lapelled")
			t.expect(data.looks.Cavalry.extras).toEqual({ "kit_belts" })
			-- Bought things stay bought, and the migrated look passes the server's check as it is.
			t.expect(data.owned.hat_bicorne).toBe(true)
			t.expect(LookRules.validate(line, "Line", data.owned, false) ~= nil).toBe(true)
		end)
		t.it("version 1 saves still reach version 3", function()
			local data = Profile.migrate({ dataVersion = 1, gold = 5, owned = { hat_tricorne = true } }, 0)
			t.expect(data.dataVersion).toBe(Profile.VERSION)
			t.expect(data.owned.hat_tricorne).toBe(true)
			t.expect(data.looks.Line.coat).toBe("coat_lapelled")
		end)
		t.it("a broken new field repairs to the default rather than failing the load", function()
			local raw: any = Profile.default(0)
			raw.looks.Line.extras = { "kit_sash", "kit_double_sash" }
			raw.looks.Light.coat = 12
			local data = Profile.migrate(raw, 0)
			t.expect(table.concat(data.looks.Line.extras, ",")).toBe("kit_belts,kit_knapsack")
			t.expect(data.looks.Light.coat).toBe("coat_lapelled")
		end)
		t.it("a save from a newer game is left alone", function()
			local _, ok = Profile.migrate({ dataVersion = Profile.VERSION + 1, gold = 1 }, 0)
			t.expect(ok).toBe(false)
		end)
	end)
end
