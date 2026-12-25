--!strict
-- Packs, the armoury and the copies regiments carry (Config/Packs, Lobby/PackRules, Lobby/Armoury), and that what a
-- player is shown of a weapon is what the battle uses (Config/WeaponStats against Balance).
local Armoury = require("../src/shared/Lobby/Armoury")
local Arms = require("../src/shared/Config/Arms")
local Arsenal = require("../src/shared/Sim/Arsenal")
local Balance = require("../src/server-storage/Balance")
local Catalog = require("../src/shared/Config/Catalog")
local LookRules = require("../src/shared/Looks/LookRules")
local PackRules = require("../src/shared/Lobby/PackRules")
local Packs = require("../src/shared/Config/Packs")
local Profile = require("../src/shared/Lobby/Profile")
local Rng = require("../src/shared/Sim/Rng")
local SimpleBots = require("../src/shared/Sim/SimpleBots")
local TestKit = require("./lib/TestKit")
local WeaponStats = require("../src/shared/Config/WeaponStats")

local B = Balance :: any

local function dice(seed: number): (number, number) -> number
	local rng = Rng.new(seed)
	return function(a: number, b: number): number
		return a + math.floor(rng:next() * (b - a + 1))
	end
end

-- Always the same end of every roll.
local function low(a: number, _b: number): number
	return a
end
local function high(_a: number, b: number): number
	return b
end

local function rich(): any
	local d: any = Profile.default(0)
	d.gold = 1e7
	return d
end

return function(t: TestKit.Kit)
	t.describe("Weapon numbers", function()
		t.it("the shown range, loading time, bayonet and tiers are the battle's", function()
			for id, item in WeaponStats.ITEMS do
				t.expect(Arms.isWeapon(id)).toBe(true)
				if item.load then
					local w = B.weapons[id]
					t.expect(w.effectiveRange).toBe(item.range)
					t.expect(math.abs(w.reload - (item.seconds :: number)) < 0.1).toBe(true)
					t.expect(w.bayonet == true).toBe(item.bayonet == true)
				else
					t.expect(B.blades[id] ~= nil).toBe(true)
					t.expect(B.blades[id].plug == true).toBe(item.plug == true)
					t.expect(B.blades[id].hand == true).toBe(item.hand == true)
				end
			end
			for n, tier in WeaponStats.TIERS do
				local b = B.tiers[n]
				t.expect({ b.accuracy, b.misfire, b.power, b.blade })
					.toEqual({ tier.accuracy, tier.misfire, tier.power, tier.blade })
			end
		end)
		t.it("a foot sabre is held: worse than a bayonet, better than the butt of a rifle that takes none", function()
			local function blow(gun: string, blade: string): number
				local r: any = { role = "Line", weapon = gun, arms = { musket = gun, blade = blade } }
				return Arsenal.blow(r, B)
			end
			local function edge(gun: string, blade: string): number -- against a bayonet's first blows
				local r: any = { role = "Line", weapon = gun, arms = { musket = gun, blade = blade } }
				local e: any = { role = "Line", weapon = "wpn_musket_line", arms = {} }
				return Arsenal.reachEdge(r, e, B)
			end
			t.expect(blow("wpn_musket_line", "side_briquet") < 1).toBe(true)
			t.expect(edge("wpn_musket_line", "side_briquet") < 0.9).toBe(true)
			t.expect(blow("wpn_rifle_long", "side_briquet") > blow("wpn_rifle_long", "side_bayonet")).toBe(true)
			-- What is on his shoulder doesn't change it.
			t.expect(blow("wpn_rifle_long", "side_briquet")).toBe(blow("wpn_musket_line", "side_briquet"))
		end)
		t.it("every weapon has numbers, and a better tier is never worse on any bar", function()
			for _, a in Arms.ITEMS do
				if a.slot ~= "finish" then
					t.expect(#WeaponStats.bars(a.id) >= 3).toBe(true)
					for _, bar in WeaponStats.bars(a.id) do
						local last = 0
						for tier = 1, 4 do
							local v = WeaponStats.score(a.id, bar, tier) :: number
							t.expect(v >= last and v >= 1 and v <= 100).toBe(true)
							last = v
						end
					end
				end
			end
		end)
		t.it("bots carry weapons their unit type may", function()
			for id = 1, 9, 2 do -- (and both sides the same, place for place)
				t.expect(SimpleBots.arms(id, "Line")).toEqual(SimpleBots.arms(id + 1, "Line"))
				t.expect(SimpleBots.arms(id, "Light")).toEqual(SimpleBots.arms(id + 1, "Light"))
			end
			for id = 1, 12 do
				for _, unit in Catalog.UNIT_TYPES do
					for slot, weapon in SimpleBots.arms(id, unit) :: any do
						t.expect(Arms.fits(weapon, slot, unit)).toBe(true)
					end
				end
			end
		end)
	end)

	t.describe("Packs", function()
		t.it("the odds shown add up to 100% and are the odds rolled", function()
			for _, pack in Packs.LIST do
				local whole = 0
				for _, o in Packs.odds(pack) do
					whole += o.odds
					t.expect(o.odds > 0).toBe(true)
				end
				t.expect(whole).toBe(Packs.WHOLE)
			end
			-- 6,000 cards of the foot armoury: each tier within two in a hundred of what is shown.
			local d, int = rich(), dice(4)
			local seen = { 0, 0, 0, 0 }
			for _ = 1, 2000 do
				d.pity = {} -- (without the guarantee)
				for _, c in PackRules.open(d, "pack_foot", int) :: any do
					seen[c.tier] += 1
				end
			end
			for tier, share in Packs.TIER_ODDS do
				t.expect(math.abs(seen[tier] / 60 - share) < 2).toBe(true)
			end
		end)
		t.it("never holds a Masterwork", function()
			t.expect(Packs.TIER_ODDS[WeaponStats.MASTERWORK]).toBe(0)
			for _, pack in Packs.LIST do
				for _, o in Packs.odds(pack) do
					t.expect(o.tier == WeaponStats.MASTERWORK).toBe(false)
				end
			end
		end)
		t.it("holds every weapon a unit type may carry, and nothing free", function()
			local inPack = {}
			for _, pack in Packs.LIST do
				for _, it in pack.items do
					inPack[it.id] = true
					t.expect((Catalog.get(it.id) :: any).free).toBe(false)
				end
			end
			for _, a in Arms.ITEMS do
				if a.slot ~= "finish" then
					t.expect(inPack[a.id]).toBe(true)
				end
			end
		end)
		t.it("takes the price and puts three weapons in the armoury", function()
			local d = rich()
			local cards = PackRules.open(d, "pack_horse", dice(1)) :: any
			t.expect(#cards).toBe(3)
			t.expect(d.gold).toBe(1e7 - 600)
			for _, c in cards do
				t.expect(Armoury.count(d.armoury, c.id, c.tier) >= 1).toBe(true)
			end
		end)
		t.it("opens nothing without the gold, or a pack there isn't", function()
			local d = rich()
			d.gold = 599
			t.expect(select(2, PackRules.open(d, "pack_foot", low))).toBe("gold")
			d.gold = 0 / 0
			t.expect(select(2, PackRules.open(d, "pack_foot", low))).toBe("gold")
			t.expect(select(2, PackRules.open(rich(), "pack_moon", low))).toBe("pack")
			t.expect(next(d.armoury)).toBe(nil)
		end)
		t.it("five in a row without a Fine piece can't happen, and the count shown is right", function()
			local d = rich()
			local pack = Packs.get("pack_foot") :: Packs.Pack
			for n = 1, 4 do
				t.expect(PackRules.until_(d.pity, pack)).toBe(6 - n)
				for _, c in PackRules.open(d, "pack_foot", low) :: any do -- the worst of every roll
					t.expect(c.tier).toBe(1)
				end
			end
			t.expect(PackRules.until_(d.pity, pack)).toBe(1)
			local fifth = PackRules.open(d, "pack_foot", low) :: any
			t.expect(fifth[3].tier).toBe(WeaponStats.FINE)
			t.expect(PackRules.until_(d.pity, pack)).toBe(5)
			t.expect((PackRules.open(d, "pack_foot", high) :: any)[1].tier).toBe(WeaponStats.FINE) -- the best there is in one
		end)
		t.it("a colour he has pays gold back, one he hasn't is his", function()
			local d = rich()
			local first = (PackRules.open(d, "pack_colours", low) :: any)[1]
			t.expect(first.gold).toBe(nil)
			t.expect(d.owned[first.id]).toBe(true)
			local cards, _, back = PackRules.open(d, "pack_colours", low)
			t.expect((cards :: any)[1]).toEqual({ id = first.id, gold = 320 })
			t.expect(back).toBe(320)
			t.expect(d.gold).toBe(1e7 - 800 * 2 + 320)
		end)
	end)

	t.describe("Armoury", function()
		local id = "wpn_rifle_long"
		local function carrying(units: { string }, tier: number, counts: { number }): any
			local d = rich()
			d.armoury[id] = counts
			for _, unit in units do
				d.looks[unit].arms.musket, d.looks[unit].tiers.musket = id, tier
			end
			return d
		end
		t.it("two of one tier make one of the next, and Masterwork is the last", function()
			local d = carrying({}, 1, { 2, 1, 0, 2 })
			t.expect((Armoury.combine(d, id, 1))).toBe(true)
			t.expect(d.armoury[id]).toEqual({ 0, 2, 0, 2 })
			t.expect((Armoury.combine(d, id, 2))).toBe(true)
			t.expect(d.armoury[id]).toEqual({ 0, 0, 1, 2 })
			t.expect(select(2, Armoury.combine(d, id, 3))).toBe("two")
			t.expect(select(2, Armoury.combine(d, id, 4))).toBe("best")
			for _, bad in { 0, 5, 1.5, 0 / 0, "2" } :: { any } do
				t.expect(select(2, Armoury.combine(d, id, bad))).toBe("arms")
			end
			t.expect(select(2, Armoury.combine(d, "fin_black", 1))).toBe("arms")
		end)
		t.it("a regiment whose weapon was combined carries what was made of it", function()
			local d = carrying({ "Line" }, 2, { 0, 2, 0, 0 })
			t.expect((Armoury.combine(d, id, 2))).toBe(true)
			t.expect(d.looks.Line.tiers.musket).toBe(3)
			local two = carrying({ "Line", "Light" }, 2, { 0, 2, 0, 0 })
			t.expect((Armoury.combine(two, id, 2))).toBe(true)
			t.expect(two.looks.Line.tiers.musket).toBe(3) -- one was made: the other falls back on its issue
			local s = { armoury = two.armoury, looks = two.looks }
			t.expect(Armoury.carries(s, "Line", id, 3)).toBe(true)
			t.expect(Armoury.carries(s, "Light", id, 2)).toBe(false)
		end)
		t.it("one copy arms one unit type", function()
			local d = carrying({ "Line" }, 2, { 0, 1, 0, 0 })
			local s = { armoury = d.armoury, looks = d.looks }
			t.expect(Armoury.mayCarry(s, "Line", id, 2)).toBe(true)
			t.expect(Armoury.mayCarry(s, "Light", id, 2)).toBe(false)
			Armoury.add(d.armoury, id, 2, 1)
			t.expect(Armoury.mayCarry(s, "Light", id, 2)).toBe(true)
			t.expect(Armoury.mayCarry(s, "Line", "wpn_musket_line", 2)).toBe(true) -- issued
			t.expect(Armoury.mayCarry(s, "Light", "wpn_musket_line", 2)).toBe(false)
			t.expect(Armoury.mayCarry(s, "Line", "wpn_musket_line", 3)).toBe(false)
		end)
		t.it("sells a spare, never one in use or one he hasn't", function()
			local d = carrying({ "Line" }, 2, { 0, 2, 0, 0 })
			t.expect((Armoury.sell(d, id, 2))).toBe(Packs.SELL[2])
			t.expect(select(2, Armoury.sell(d, id, 2))).toBe("inUse")
			t.expect(select(2, Armoury.sell(d, id, 4))).toBe("none")
			t.expect(select(2, Armoury.sell(d, "wpn_musket_line", 2))).toBe("none") -- the issued one isn't his to sell
		end)
		t.it("no way to make gold: selling a pack's weapons, however combined, pays less than the pack", function()
			local worth = 0
			for tier, share in Packs.TIER_ODDS do
				worth += Packs.SELL[tier] * share / 100
				if tier < WeaponStats.MASTERWORK then
					t.expect(Packs.SELL[tier] < Packs.DIRECT[tier]).toBe(true)
				end
			end
			t.expect(worth * 3 < 600).toBe(true)
			-- Even everything combined up to Masterwork first (8 Cracked, 4 Standard, 2 Fine to one).
			local masters = 0
			for tier, share in Packs.TIER_ODDS do
				masters += share / 100 / 2 ^ (4 - tier)
			end
			t.expect(masters * 3 * Packs.SELL[4] < 600).toBe(true)
			for tier = 1, 3 do
				t.expect(Packs.SELL[tier + 1] < Packs.DIRECT[tier] * 2).toBe(true)
			end
		end)
		t.it("one by one: takes the price, gives the copy", function()
			local d = rich()
			d.gold = 2000
			t.expect((Armoury.buy(d, id, 3))).toBe(2000)
			t.expect(d.gold).toBe(0)
			t.expect(Armoury.count(d.armoury, id, 3)).toBe(1)
			t.expect(select(2, Armoury.buy(d, id, 1))).toBe("gold")
			d.gold = 1e6
			t.expect(select(2, Armoury.buy(d, id, 4))).toBe("made")
			t.expect(d.gold).toBe(1e6)
		end)
		t.it("a broken save is mended", function()
			t.expect(Armoury.repair({
				[id] = { 1.7, -3, 0 / 0, 1e9 },
				wpn_gone = { 1, 1, 1, 1 },
				fin_black = { 1, 0, 0, 0 },
				side_sabre = "many",
			})).toEqual({ [id] = { 1, 0, 0, Armoury.MOST } })
		end)
	end)

	t.describe("Profile version 6", function()
		t.it("weapons he had bought or earned become Standard copies, and are still carried", function()
			local old: any = Profile.default(0)
			old.dataVersion = 5
			old.armoury, old.pity = nil, nil
			old.owned = { wpn_musket_long = true, side_sword_bayonet = true, hat_round = true }
			old.regiments.Cavalry.xp = 2700
			for _, look in old.looks do
				look.tiers = nil
			end
			old.looks.Line.arms.musket = "wpn_musket_long"
			old.looks.Cavalry.arms.blade = "lance_french"
			local d = Profile.migrate(old, 1)
			t.expect(d.owned).toEqual({ hat_round = true })
			t.expect(Armoury.count(d.armoury, "wpn_musket_long", 2)).toBe(1)
			t.expect(Armoury.count(d.armoury, "side_sword_bayonet", 2)).toBe(2)
			local stock = { armoury = d.armoury, looks = d.looks }
			t.expect(Armoury.carries(stock, "Line", "wpn_musket_long", 2)).toBe(true)
			t.expect(d.looks.Cavalry.arms.blade).toBe("lance_french")
			t.expect(Armoury.carries(stock, "Cavalry", "lance_french", 2)).toBe(true)
			t.expect(Profile.migrate(d, 1)).toEqual(d)
		end)
		t.it("an armoury and the pack count survive a save and a load", function()
			local d: any = Profile.default(0)
			d.armoury = { side_sabre = { 3, 0, 1, 0 } }
			d.pity = { pack_foot = 3 }
			t.expect(Profile.migrate(d, 0).armoury).toEqual(d.armoury)
			t.expect(Profile.migrate(d, 0).pity).toEqual(d.pity)
			t.expect(LookRules.default("Line").tiers ~= nil).toBe(true)
		end)
	end)
end
