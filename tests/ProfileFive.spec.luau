--!strict
-- Profile version 5, and who owns what: testers, trials, settings, idle players, data requests.
local Catalog = require("../src/shared/Config/Catalog")
local Economy = require("../src/shared/Config/Economy")
local Experience = require("../src/shared/Lobby/Experience")
local FlagRules = require("../src/shared/Looks/FlagRules")
local Funnel = require("../src/server/Util/Funnel")
local Idle = require("../src/shared/Lobby/Idle")
local LookRules = require("../src/shared/Looks/LookRules")
local MemoryDataStore = require("../src/server/Util/MemoryDataStore")
local Profile = require("../src/shared/Lobby/Profile")
local ProfileAdmin = require("../src/server/Util/ProfileAdmin")
local RateLimiter = require("../src/server/Util/RateLimiter")
local Reasons = require("../src/server/Util/Reasons")
local Settings = require("../src/shared/Config/Settings")
local Shop = require("../src/shared/Lobby/Shop")
local TestKit = require("./lib/TestKit")
local Tester = require("../src/server/Util/Tester")
local Wardrobe = require("../src/shared/Lobby/Wardrobe")

-- A save as version 4 wrote it, with something in every field.
local function saved4(): any
	return {
		dataVersion = 4,
		gold = 5230,
		owned = { unit_cavalry = true, hat_bicorne = true, dye_14 = true },
		unit = "Cavalry",
		looks = {
			Line = {
				coat = "coat_lapelled",
				hat = "hat_bicorne",
				extras = { "kit_belts" },
				dyes = { coat = 14, facings = 9, trousers = 20, hat = 23, plume = 9, cord = 19, belts = 19 },
				flag = { pattern = "pat_hoist", colours = { 1, 9, 19 }, emblem = "emb_muskets", emblemColour = 7 },
			},
		},
		regiments = {
			Line = { xp = 700, stars = { Aim = 3, Reload = 2, Bayonet = 1, Discipline = 1, Stamina = 1 } },
			Cavalry = { xp = 1500, stars = { Charge = 2, Aim = 3, Reload = 3, Discipline = 1, Stamina = 1 } },
		},
		calendar = { day = 3, lastClaim = 20800 },
		kills = { total = 412, week = 31, weekId = 2973 },
		purchases = { recent = { abc = 5 }, count = 1 },
		battles = { ["job:1"] = 7 },
		createdAt = 11,
		lastSeen = 22,
	}
end

return function(t: TestKit.Kit)
	t.describe("Profile version 5", function()
		t.it("a version 4 save keeps everything it had", function()
			local d, ok = Profile.migrate(saved4(), 99)
			t.expect(ok).toBe(true)
			t.expect(d.dataVersion).toBe(Profile.VERSION)
			t.expect(d.gold).toBe(5230) -- no starter gold for an old player
			t.expect(d.owned).toEqual({ unit_cavalry = true, hat_bicorne = true, dye_14 = true })
			t.expect(d.unit).toBe("Cavalry")
			t.expect(d.looks.Line.hat).toBe("hat_bicorne")
			t.expect(d.looks.Line.dyes.coat).toBe(14)
			t.expect(d.regiments.Line.xp).toBe(700)
			t.expect(d.regiments.Line.stars.Aim).toBe(3)
			t.expect(d.calendar).toEqual({ day = 3, lastClaim = 20800 })
			t.expect(d.kills).toEqual({ total = 412, week = 31, weekId = 2973 })
			t.expect(d.purchases.recent.abc).toBe(5)
			t.expect(d.battles["job:1"]).toBe(7)
			t.expect(d.createdAt).toBe(11)
			t.expect(Profile.valid(d)).toBe(true)
		end)
		t.it("and gets three trials, today's first win, default settings, and no first-session funnel", function()
			local d = Profile.migrate(saved4(), 99)
			t.expect(d.trials).toEqual({ unit_light = 3, unit_cavalry = 3, unit_artillery = 3 })
			t.expect(d.firstWin).toBe(-1)
			t.expect(next(d.settings)).toBe(nil)
			t.expect(d.onboarding).toBe(Profile.ONBOARDING_DONE)
			t.expect(#Funnel.ONBOARDING).toBe(Profile.ONBOARDING_DONE)
		end)
		t.it(
			"cavalry's stars on Aim and Reload came back in version 5, and can be placed there again; foot keep theirs",
			function()
				local d = Profile.migrate(saved4(), 99)
				local horse = d.regiments.Cavalry
				t.expect(horse.xp).toBe(1500)
				t.expect(horse.stars).toEqual({ Charge = 2, Aim = 1, Reload = 1, Discipline = 1, Stamina = 1 })
				t.expect(Experience.earned(1500, "Cavalry")).toBe(8)
				t.expect(Experience.free(horse, "Cavalry")).toBe(7) -- 8 earned, 1 still on Charge
				t.expect((Experience.place(horse, "Cavalry", "Aim"))).toBe(true)
				t.expect((Experience.place(horse, "Cavalry", "Reload"))).toBe(true)
				t.expect((Experience.place(horse, "Cavalry", "Stamina"))).toBe(true)
				t.expect((Experience.place(d.regiments.Line, "Line", "Aim"))).toBe(true)
			end
		)
		t.it("cavalry with every star earned has none left over once its skills are full", function()
			local reg = Experience.new("Cavalry")
			reg.xp = 10250
			local placed = 0
			for _, stat in Experience.placeable("Cavalry") do
				while Experience.place(reg, "Cavalry", stat) do
					placed += 1
				end
			end
			t.expect(placed).toBe(20)
			t.expect(Experience.free(reg, "Cavalry")).toBe(0)
			t.expect(Experience.title(reg.xp, "Cavalry")).toBe("Elite")
		end)
		t.it("loads itself back unchanged, and repairs what is broken", function()
			local d: any = Profile.fresh(5)
			d.trials.unit_light, d.firstWin, d.onboarding = 1, 20810, 4
			d.settings = { Sound = 0.3, Smoke = false }
			local again = Profile.migrate(d, 6)
			t.expect(again).toEqual(d)
			d.trials = { unit_light = 99, unit_cavalry = "x", unit_mystery = 4 }
			d.firstWin, d.onboarding = 0 / 0, 400
			d.settings = { Sound = 7, Smoke = "no", Hack = true }
			local r = Profile.migrate(d, 6)
			t.expect(r.trials).toEqual({ unit_light = 3, unit_cavalry = 3, unit_artillery = 3 })
			t.expect(r.firstWin).toBe(-1)
			t.expect(r.onboarding).toBe(Profile.ONBOARDING_DONE)
			t.expect(r.settings).toEqual({ Sound = 1 })
		end)
		t.it("only a profile that never existed gets the starter gold", function()
			t.expect(Profile.migrate(nil, 5).gold).toBe(4000)
			t.expect(Profile.migrate({ dataVersion = 5, gold = 0 }, 5).gold).toBe(0)
			t.expect(Profile.migrate({ dataVersion = 1 }, 5).gold).toBe(0)
			t.expect(Profile.default(5).gold).toBe(0) -- a stand-in while the real one loads
		end)
	end)

	t.describe("Trials", function()
		t.it("a locked type may be marched out with while it has a free battle left", function()
			t.expect(Shop.unitWay({}, { unit_light = 1 }, "Light")).toBe("trial")
			t.expect(Shop.unitWay({}, { unit_light = 0 }, "Light")).toBe(nil)
			t.expect(Shop.unitWay({}, nil, "Cavalry")).toBe(nil)
			t.expect(Shop.unitWay({ unit_light = true }, { unit_light = 2 }, "Light")).toBe("open")
			t.expect(Shop.unitWay({}, {}, "Line")).toBe("open")
			t.expect(Shop.unitWay({}, {}, "Artillery")).toBe(nil)
		end)
	end)

	t.describe("Testers", function()
		local function place(change: { [string]: any }): any
			local p: any = { on = true, studio = false, creatorType = "User", creatorId = 500 }
			for k, v in change do
				p[k] = v
			end
			return p
		end
		local function rank(n: number): () -> number
			return function(): number
				return n
			end
		end
		t.it("only the place's owner in a live server; anyone in Studio; nobody with the switch off", function()
			t.expect(Tester.is(place({}), 500, rank(0))).toBe(true)
			t.expect(Tester.is(place({}), 501, rank(255))).toBe(false) -- a rank means nothing here
			t.expect(Tester.is(place({ on = false }), 500, rank(255))).toBe(false)
			t.expect(Tester.is(place({ studio = true }), 501, rank(0))).toBe(true)
			t.expect(Tester.is(place({ studio = true, on = false }), 501, rank(0))).toBe(false)
			t.expect(Tester.is(place({ studio = true, ordinary = true }), 500, rank(0))).toBe(false)
			t.expect(Tester.is(place({ ordinary = true }), 500, rank(0))).toBe(true) -- (a Studio switch only)
			t.expect(Tester.is(place({ creatorId = 0 }), 0, rank(0))).toBe(false)
		end)
		t.it("a group's place: rank 255 only, and a failed lookup is a no", function()
			local group = place({ creatorType = "Group" })
			t.expect(Tester.is(group, 7, rank(255))).toBe(true)
			t.expect(Tester.is(group, 7, rank(254))).toBe(false)
			t.expect(Tester.is(group, 500, rank(0))).toBe(false) -- the group's id is nobody's user id
			t.expect(Tester.is(group, 7, function(): number
				error("no answer")
			end)).toBe(false)
		end)
		t.it("has every item, without a mark in his saved profile", function()
			local d: any = Profile.default(0)
			d.owned.dye_14 = true
			local has = Tester.owned(true, d.owned, Catalog.ORDER)
			for _, id in Catalog.ORDER do
				t.expect(has[id]).toBe(true)
			end
			has.hat_round = true
			t.expect(d.owned).toEqual({ dye_14 = true })
			for _, unit in Catalog.UNIT_TYPES do
				t.expect(Shop.unitWay(has, {}, unit)).toBe("open")
			end
			t.expect(select(2, Shop.check({ gold = 1e6, owned = has }, "hat_bearskin"))).toBe("owned") -- can't pay for it
			t.expect(select(2, Shop.check({ gold = 1e6, owned = has }, "bundle_hill"))).toBe("owned")
		end)
		t.it("an ordinary player gets nothing from it", function()
			local owned = { dye_14 = true }
			t.expect(Tester.owned(false, owned, Catalog.ORDER)).toBe(owned)
		end)
		t.it("his look stays saved, and is worn with free pieces when he is no longer a tester", function()
			local all = Tester.owned(true, {}, Catalog.ORDER)
			local look: any = LookRules.default("Line")
			look.hat, look.coat, look.extras = "hat_bearskin", "coat_greatcoat", { "kit_belts", "kit_sash" }
			look.dyes = { coat = 14, facings = 7, sash = 17 }
			look.flag = { pattern = "pat_cross", colours = { 14, 7, 1 }, emblem = "emb_lion", emblemColour = 18 }
			local saved = LookRules.validate(look, "Line", all) :: any
			t.expect(saved ~= nil).toBe(true)
			local d: any = Profile.default(0)
			d.looks.Line = saved
			local loaded = Profile.migrate(d, 1) -- as after a save and a load
			t.expect(loaded.looks.Line).toEqual(saved)
			t.expect(Wardrobe.wearable(loaded.looks.Line, "Line", all)).toEqual(saved)
			local worn = Wardrobe.wearable(loaded.looks.Line, "Line", {})
			t.expect(#LookRules.missing(worn, {})).toBe(0)
			t.expect((LookRules.validate(worn, "Line", {})) ~= nil).toBe(true)
			t.expect(worn.hat).toBe("hat_shako")
			t.expect(worn.dyes.facings).toBe(7) -- what is free stays
			t.expect(worn.extras).toEqual({ "kit_belts" })
			t.expect(loaded.looks.Line.hat).toBe("hat_bearskin") -- the saved one isn't touched
			-- He buys the hat: it is back.
			t.expect(Wardrobe.wearable(loaded.looks.Line, "Line", { hat_bearskin = true }).hat).toBe("hat_bearskin")
			-- Cavalry too.
			local cav: any = LookRules.default("Cavalry")
			cav.hat = "hat_bearskin"
			t.expect(Wardrobe.wearable(cav, "Cavalry", {}).hat).toBe("hat_shako")
		end)
		t.it("a weapon he has a copy of is in the men's hands; without one they carry what they are issued", function()
			local look: any = LookRules.default("Line")
			local first = look.arms.musket
			look.arms.musket, look.tiers.musket = "wpn_rifle_long", 3
			local looks = { Line = look }
			local stock = { armoury = { wpn_rifle_long = { 0, 0, 1, 0 } }, looks = looks }
			local worn = Wardrobe.wearable(look, "Line", {}, 0, stock)
			t.expect(worn.arms.musket).toBe("wpn_rifle_long")
			t.expect(worn.tiers.musket).toBe(3)
			t.expect(Wardrobe.all(looks, {}, {}, stock).Line.arms.musket).toBe("wpn_rifle_long")
			t.expect(Wardrobe.all(looks, {}).Line.arms.musket).toBe(first)
			t.expect((Wardrobe.wearable(look, "Line", {}, 20).tiers.musket or 2)).toBe(2)
		end)
		t.it("a flag that isn't allowed any more is worn as the default one", function()
			local look: any = LookRules.default("Line")
			look.flag = { pattern = "pat_pales", colours = { 15, 19, 1 }, emblem = "emb_none", emblemColour = 1 }
			local worn = Wardrobe.wearable(look, "Line", {})
			t.expect(FlagRules.blocked(worn.flag)).toBe(nil)
			t.expect(worn.flag.pattern).toBe("pat_hoist")
			t.expect(Wardrobe.all({ Line = look }, {}).Line.flag.pattern).toBe("pat_hoist")
		end)
	end)

	t.describe("Settings", function()
		t.it("each default passes its own check", function()
			for _, def in Settings.LIST do
				t.expect(Settings.clean(def.key, def.default)).toBe(def.default)
			end
			t.expect(Settings.clean("Sound", "loud")).toBe(nil)
			t.expect(Settings.clean("Nope", true)).toBe(nil)
			t.expect(Settings.clean("Sound", 0 / 0)).toBe(nil)
		end)
	end)

	t.describe("Idle players", function()
		t.it("a minute of nothing; an order or a step starts it again", function()
			local w = Idle.new(0, { orders = 2, x = 10, z = 10 })
			t.expect(Idle.step(w, 30, { orders = 2, x = 10.5, z = 10 })).toBe(30) -- settling on his feet
			t.expect(Idle.step(w, 59, { orders = 2, x = 10.5, z = 10 })).toBe(59)
			t.expect(Idle.step(w, 59.5, { orders = 3, x = 10, z = 10 })).toBe(0)
			t.expect(Idle.step(w, 100, { orders = 3, x = 14, z = 10 })).toBe(0)
			t.expect(Idle.step(w, 160, { orders = 3, x = 14, z = 10 })).toBe(Economy.IDLE.seconds)
		end)
		t.it("slow drift adds up to a step; waiting to come back doesn't count", function()
			local w = Idle.new(0, { orders = 0, x = 0, z = 0 })
			for s = 1, 10 do
				Idle.step(w, s, { orders = 0, x = s * 0.4, z = 0 })
			end
			t.expect(w.since > 0).toBe(true)
			t.expect(Idle.step(w, 90, { orders = 0, x = w.x, z = 0, down = true })).toBe(0)
			t.expect(Idle.step(w, 100, { orders = 0 })).toBe(10)
		end)
	end)

	t.describe("Funnels", function()
		t.it("each step once, in order", function()
			local done = 0
			local logged = {}
			for _, name in { "Joined", "Joined", "First volley", "Camp ready", "Second battle", "Marched out" } do
				local n = Funnel.next(Funnel.ONBOARDING, done, name)
				if n then
					done = n
					table.insert(logged, name)
				end
			end
			t.expect(logged).toEqual({ "Joined", "Camp ready", "Marched out" })
			t.expect(Funnel.next(Funnel.ONBOARDING, 7, "Second battle")).toBe(nil)
			t.expect(Funnel.next(Funnel.SHOP, 0, "Bought")).toBe(nil)
		end)
		t.it("every reason gold moves has a kind, but the test tools'", function()
			for reason in Reasons.CODES do
				t.expect(Funnel.kind(reason) ~= nil).toBe(reason ~= "test_tools")
			end
		end)
	end)

	t.describe("Camp requests over the limit", function()
		t.it("are dropped, never kicked for; only the first of a burst is answered", function()
			local limit = Economy.LIMITS.star
			local l = RateLimiter.new({ maxRequests = limit.maxRequests, windowSeconds = limit.windowSeconds })
			local answered = 0
			for i = 1, 2000 do
				local _, kick, first = RateLimiter.check(l, "p", i * 0.1)
				t.expect(kick).toBe(false)
				answered += if first then 1 else 0
			end
			t.expect(answered > 0 and answered <= 101).toBe(true) -- one every 2 s of 200 at most
		end)
	end)

	t.describe("Data requests (ProfileAdmin)", function()
		local function admin(): (any, any, any)
			local store, board = MemoryDataStore.new(), MemoryDataStore.new()
			local a = ProfileAdmin.new({
				store = store,
				boards = { board },
				jobLive = function(lock: any): boolean
					return type(lock) == "table" and lock.at > 100
				end,
			})
			return a, store, board
		end
		t.it("erases the profile and the board rows of that player only", function()
			local a, store, board = admin()
			store.values.Player_1 = { data = { dataVersion = 5 } }
			store.values.Player_2 = { data = { dataVersion = 5 } }
			board.values["1"], board.values["2"] = 10, 20
			t.expect((a.erase(1))).toBe(true)
			t.expect(store.values.Player_1).toBe(nil)
			t.expect(board.values["1"]).toBe(nil)
			t.expect(store.values.Player_2 ~= nil and board.values["2"] == 20).toBe(true)
		end)
		t.it("not while a server holds it, and never for a bad id", function()
			local a, store = admin()
			store.values.Player_1 = { data = {}, lock = { job = "A", at = 200 } }
			local ok, why = a.erase(1)
			t.expect(ok).toBe(false)
			t.expect(why).toBe("inUse")
			t.expect(store.values.Player_1 ~= nil).toBe(true)
			t.expect((a.erase("1"))).toBe(false)
			t.expect((a.erase(1.5))).toBe(false)
		end)
		t.it("puts an older version back, unlocked", function()
			local a, store = admin()
			store.values.Player_1 = { data = { gold = 1 } }
			store.GetVersionAsync = function(_self: any, _key: string, version: string): any
				return if version == "v1" then { data = { gold = 900 }, lock = { job = "old", at = 5 } } else nil
			end
			t.expect((a.restore(1, "v1"))).toBe(true)
			t.expect(store.values.Player_1).toEqual({ data = { gold = 900 } })
			t.expect(select(2, a.restore(1, "nope"))).toBe("noVersion")
			store.values.Player_1.lock = { job = "A", at = 200 }
			t.expect(select(2, a.restore(1, "v1"))).toBe("inUse")
		end)
	end)
end
