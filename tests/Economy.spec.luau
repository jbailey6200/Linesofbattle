--!strict
-- The lobby's saving, gold, login reward, shop, looks, receipts and kills board (docs/lobby-panels.md "Specs").
local BoardCache = require("../src/server/Util/BoardCache")
local Calendar = require("../src/shared/Lobby/Calendar")
local Catalog = require("../src/shared/Config/Catalog")
local Experience = require("../src/shared/Lobby/Experience")
local FlagRules = require("../src/shared/Looks/FlagRules")
local KillTally = require("../src/shared/Lobby/KillTally")
local Lobby = require("../src/shared/Config/Economy")
local LookRules = require("../src/shared/Looks/LookRules")
local MemoryDataStore = require("../src/server/Util/MemoryDataStore")
local Palette = require("../src/shared/Config/Palette")
local Pay = require("../src/shared/Lobby/Pay")
local Profile = require("../src/shared/Lobby/Profile")
local Receipts = require("../src/server/Util/Receipts")
local SessionStore = require("../src/server/Util/SessionStore")
local Shop = require("../src/shared/Lobby/Shop")
local StatTiers = require("../src/shared/Config/StatTiers")
local Stats = require("../src/shared/Sim/Stats")
local TestKit = require("./lib/TestKit")

local CONFIG = { lockExpireSeconds = 600, loadAttempts = 3, loadRetrySeconds = 3, callAttempts = 3 }

local function manager(store: any, job: string, clock: { t: number }): (any, { string })
	local warnings: { string } = {}
	local m = SessionStore.new({
		profile = Profile,
		store = store,
		jobId = job,
		now = function()
			return clock.t
		end,
		wait = function(s: number)
			clock.t += s
		end,
		warn = function(msg: string)
			table.insert(warnings, msg)
		end,
	}, CONFIG)
	return m, warnings
end

local DAY = 86400

return function(t: TestKit.Kit)
	t.describe("Profile: save, load and session lock (mock DataStore)", function()
		t.it("a new player gets the default profile, locked to this server", function()
			local store = MemoryDataStore.new()
			local m = manager(store, "A", { t = 1000 })
			local s, why = SessionStore.load(m, "Player_1")
			t.expect(why).toBe("ok")
			t.expect(s ~= nil).toBe(true)
			local session = s :: any
			t.expect(session.data.gold).toBe(Lobby.STARTER_GOLD)
			t.expect(session.fresh).toBe(true)
			t.expect(session.data.unit).toBe("Line")
			t.expect(store.values.Player_1.lock.job).toBe("A")
		end)
		t.it("saves, releases on leave, and the next load gets the saved data", function()
			local store = MemoryDataStore.new()
			local clock = { t = 1000 }
			local a = manager(store, "A", clock)
			local s = SessionStore.load(a, "Player_1") :: any
			s.data.gold = 750
			s.data.owned.dye_14 = true
			t.expect(SessionStore.save(a, s, true)).toBe(true)
			t.expect(store.values.Player_1.lock).toBe(nil)
			t.expect(s.active).toBe(false)
			local b = manager(store, "B", clock)
			local s2 = SessionStore.load(b, "Player_1") :: any
			t.expect(s2.fresh).toBe(false) -- (no second starter gold)
			t.expect(s2.data.gold).toBe(750)
			t.expect(s2.data.owned.dye_14).toBe(true)
		end)
		t.it("a second server can't load a profile another server holds; it waits, then gives up", function()
			local store = MemoryDataStore.new()
			local clock = { t = 1000 }
			local a = manager(store, "A", clock)
			SessionStore.load(a, "Player_1")
			local b = manager(store, "B", clock)
			local s, why = SessionStore.load(b, "Player_1")
			t.expect(s).toBe(nil)
			t.expect(why).toBe("locked")
			t.expect(store.values.Player_1.lock.job).toBe("A")
			-- DataService then tries once every few seconds: it loads as soon as A lets go.
			local before = clock.t
			t.expect((SessionStore.load(b, "Player_1", 1))).toBe(nil)
			t.expect(clock.t).toBe(before) -- (one try, no wait)
			store.values.Player_1.lock = nil
			t.expect(select(2, SessionStore.load(b, "Player_1", 1))).toBe("ok")
		end)
		t.it("a crashed server's lock runs out after about two auto-saves", function()
			local save = Lobby.SAVE
			t.expect(save.lockExpireSeconds > 2 * save.autoSaveSeconds).toBe(true)
			t.expect(save.lockExpireSeconds < 3 * save.autoSaveSeconds).toBe(true)
		end)
		t.it("a lock older than the expiry (a crashed server) is taken", function()
			local store = MemoryDataStore.new()
			local clock = { t = 1000 }
			SessionStore.load(manager(store, "A", clock), "Player_1")
			clock.t += 601
			local s, why = SessionStore.load(manager(store, "B", clock), "Player_1")
			t.expect(why).toBe("ok")
			t.expect(s ~= nil).toBe(true)
			t.expect(store.values.Player_1.lock.job).toBe("B")
		end)
		t.it("a server that lost its lock never writes over the new owner", function()
			local store = MemoryDataStore.new()
			local clock = { t = 1000 }
			local a = manager(store, "A", clock)
			local sa = SessionStore.load(a, "Player_1") :: any
			clock.t += 700
			local b = manager(store, "B", clock)
			local sb = SessionStore.load(b, "Player_1") :: any
			sb.data.gold = 99
			SessionStore.save(b, sb, false)
			sa.data.gold = 5
			t.expect(SessionStore.save(a, sa, false)).toBe(false)
			t.expect(sa.active).toBe(false)
			t.expect(store.values.Player_1.data.gold).toBe(99)
		end)
		t.it("retries a failing DataStore call", function()
			local store = MemoryDataStore.new()
			store.failNext = 2
			local s, why = SessionStore.load(manager(store, "A", { t = 0 }), "Player_1")
			t.expect(why).toBe("ok")
			t.expect(s ~= nil).toBe(true)
		end)
		t.it("a load that keeps failing returns nil (the player then plays read-only)", function()
			local store = MemoryDataStore.new()
			store.failNext = 100
			local s, why = SessionStore.load(manager(store, "A", { t = 0 }), "Player_1")
			t.expect(s).toBe(nil)
			t.expect(why).toBe("error")
		end)
		t.it("data from a newer version is loaded read-only and never written", function()
			local store = MemoryDataStore.new()
			store.values.Player_1 = { data = { dataVersion = 99, gold = 5 } }
			local m = manager(store, "A", { t = 0 })
			local s, why = SessionStore.load(m, "Player_1")
			t.expect(why).toBe("newer")
			local session = s :: any
			t.expect(session.readOnly).toBe(true)
			session.data.gold = 1
			t.expect(SessionStore.save(m, session, true)).toBe(false)
			t.expect(store.values.Player_1.data.gold).toBe(5)
		end)
		t.it("refuses to write a profile with negative or broken gold", function()
			local store = MemoryDataStore.new()
			local m = manager(store, "A", { t = 0 })
			local s = SessionStore.load(m, "Player_1") :: any
			s.data.gold = -1
			t.expect(SessionStore.save(m, s, false)).toBe(false)
			s.data.gold = 0 / 0
			t.expect(SessionStore.save(m, s, false)).toBe(false)
		end)
	end)

	t.describe("Profile: migration", function()
		t.it("version 1 (the plan's draft) moves to the current version", function()
			local old = {
				dataVersion = 1,
				gold = 1234,
				owned = { hat_bicorne = true, not_an_item = true },
				activeRole = "Light",
				calendar = { day = 3, lastClaim = "2026-12-21" },
				stats = { kills = 77 },
			}
			local data, ok = Profile.migrate(old, 5)
			t.expect(ok).toBe(true)
			t.expect(data.dataVersion).toBe(Profile.VERSION)
			t.expect(data.gold).toBe(1234)
			t.expect(data.owned.hat_bicorne).toBe(true)
			t.expect(data.owned.not_an_item).toBe(nil)
			t.expect(data.unit).toBe("Light")
			t.expect(data.calendar.day).toBe(3)
			t.expect(data.calendar.lastClaim).toBe(Calendar.utcDay(1797811200)) -- 2026-12-21 00:00 UTC
			t.expect(data.kills.total).toBe(77)
			t.expect(data.looks.Cavalry.hat).toBe("hat_shako")
		end)
		t.it("a bare early save (no lock wrapper) loads", function()
			local store = MemoryDataStore.new()
			store.values.Player_1 = { dataVersion = 1, gold = 40 }
			local s = SessionStore.load(manager(store, "A", { t = 0 }), "Player_1") :: any
			t.expect(s.data.gold).toBe(40)
		end)
		t.it("repairs bad fields with defaults", function()
			local data = Profile.migrate({ dataVersion = 2, gold = "lots", unit = "Dragoons", looks = { Line = 5 } })
			t.expect(data.gold).toBe(0)
			t.expect(data.unit).toBe("Line")
			t.expect(data.looks.Line.hat).toBe("hat_shako")
		end)
	end)

	t.describe("Experience", function()
		t.it("a new regiment has one star in each skill and none to place", function()
			for _, unit in { "Line", "Light", "Cavalry" } do
				local reg = Experience.new(unit)
				t.expect(Experience.maxStars(unit)).toBe(20)
				t.expect(Experience.free(reg, unit)).toBe(0)
				local ok, why = Experience.place(reg, unit, Experience.stats(unit)[1])
				t.expect(ok).toBe(false)
				t.expect(why).toBe("noStar")
				for _, stat in Experience.stats(unit) do
					t.expect((StatTiers :: any)[unit][stat] ~= nil).toBe(true)
					t.expect(type((Experience.describe(unit, stat, 3)))).toBe("string")
				end
			end
		end)
		t.it("stars cost more each time, and stop at 20", function()
			local n, into, cost = Experience.earned(99, "Line")
			t.expect(n).toBe(0)
			t.expect(into).toBe(99)
			t.expect(cost).toBe(100)
			t.expect((Experience.earned(100, "Line"))).toBe(1)
			t.expect((Experience.earned(220, "Line"))).toBe(2)
			local all, _, none = Experience.earned(10250, "Line")
			t.expect(all).toBe(20)
			t.expect(none).toBe(nil)
			t.expect((Experience.earned(10249, "Line"))).toBe(19)
			t.expect(Experience.title(0, "Line")).toBe("Raw")
			t.expect(Experience.title(10250, "Line")).toBe("Elite")
		end)
		t.it("places only earned stars, on known skills, up to 5", function()
			local reg = Experience.new("Line")
			reg.xp = 700 -- 5 stars
			t.expect(select(2, Experience.place(reg, "Line", "Charge"))).toBe("stat")
			t.expect(select(2, Experience.place(reg, "Line", 3))).toBe("stat")
			for _ = 1, 4 do
				t.expect((Experience.place(reg, "Line", "Aim"))).toBe(true)
			end
			t.expect(select(2, Experience.place(reg, "Line", "Aim"))).toBe("maxed")
			t.expect((Experience.place(reg, "Line", "Reload"))).toBe(true)
			t.expect(select(2, Experience.place(reg, "Line", "Reload"))).toBe("noStar")
		end)
		t.it("line infantry has all twenty stars after about sixty typical battles", function()
			local typical = Pay.xp(Pay.lines({ share = 1, seconds = 900, kills = 80, pointsTaken = 1, won = false }))
			t.expect(typical).toBe(150)
			local battles = 10250 / (typical + 15) -- (half of them won)
			t.expect(battles > 45 and battles < 75).toBe(true)
		end)
		t.it("an older save gets new regiments; bad or too many stars are repaired", function()
			local data = Profile.migrate({ dataVersion = 3, gold = 70, unit = "Light" })
			t.expect(data.dataVersion).toBe(Profile.VERSION)
			t.expect(data.gold).toBe(70)
			t.expect(data.regiments.Light.xp).toBe(0)
			t.expect(data.regiments.Cavalry.stars.Charge).toBe(1)
			local kept = Profile.migrate({
				dataVersion = 4,
				regiments = { Line = { xp = 250, stars = { Aim = 3 } }, Light = { xp = 100, stars = { Aim = 5 } } },
			})
			t.expect(kept.regiments.Line.stars.Aim).toBe(3)
			t.expect(kept.regiments.Light.stars.Aim).toBe(1) -- (4 placed, 1 earned: all to place again)
			t.expect(kept.regiments.Light.xp).toBe(100)
			t.expect(Experience.repair({ xp = 0 / 0, stars = "x" }, "Line").xp).toBe(0)
		end)
		t.it("stars reach the battle through Sim/Stats", function()
			local reg = Experience.new("Line")
			reg.stars.Reload = 5
			local frozen = Stats.freeze(StatTiers, "Line", 1, reg.stars)
			t.expect(frozen.reload).toBe(StatTiers.Line.Reload[5])
			t.expect(frozen.aim).toBe(1)
		end)
	end)

	t.describe("Login reward", function()
		local function owns(_id: string): boolean
			return false
		end
		t.it("claims once per UTC day", function()
			local cal = { day = 0, lastClaim = -1 }
			local today = Calendar.utcDay(1797811200)
			local r = Calendar.claim(cal, today, owns) :: any
			t.expect(r.day).toBe(1)
			t.expect(r.gold).toBe(100)
			local again, why = Calendar.claim(cal, today, owns)
			t.expect(again).toBe(nil)
			t.expect(why).toBe("claimed")
		end)
		t.it("the next UTC day gives the next day's reward", function()
			local cal = { day = 1, lastClaim = 100 }
			local r = Calendar.claim(cal, 101, owns) :: any
			t.expect(r.day).toBe(2)
			t.expect(r.gold).toBe(150)
		end)
		t.it("a missed day waits: no reset", function()
			local cal = { day = 2, lastClaim = 100 }
			local r = Calendar.claim(cal, 105, owns) :: any
			t.expect(r.day).toBe(3)
			t.expect(r.gold).toBe(200)
		end)
		t.it("day 4 gives an emblem, day 7 a coat dye, then day 1 again", function()
			local cal = { day = 3, lastClaim = 10 }
			local r4 = Calendar.claim(cal, 11, owns) :: any
			t.expect(r4.item).toBe("emb_swords")
			cal.day = 6
			local r7 = Calendar.claim(cal, 12, owns) :: any
			t.expect(r7.day).toBe(7)
			t.expect(r7.item).toBe("dye_17")
			local r1 = Calendar.claim(cal, 13, owns) :: any
			t.expect(r1.day).toBe(1)
			t.expect(r1.gold).toBe(100)
		end)
		t.it("an item already owned becomes 500 gold", function()
			local cal = { day = 6, lastClaim = 10 }
			local r = Calendar.claim(cal, 11, function()
				return true
			end) :: any
			t.expect(r.item).toBe(nil)
			t.expect(r.gold).toBe(Lobby.OWNED_GOLD)
		end)
		t.it("the day turns at 00:00 UTC", function()
			t.expect(Calendar.utcDay(1797811199)).toBe(Calendar.utcDay(1797811200) - 1)
		end)
	end)

	t.describe("Weeks (kills board)", function()
		t.it("a week starts on Monday UTC", function()
			local monday = 1797811200 -- Mon 2026-12-21 00:00 UTC
			t.expect(Calendar.weekId(monday - 1)).toBe(Calendar.weekId(monday) - 1)
			t.expect(Calendar.weekId(monday + 6 * DAY + 86399)).toBe(Calendar.weekId(monday))
			t.expect(Calendar.weekEnds(Calendar.weekId(monday))).toBe(monday + 7 * DAY)
		end)
	end)

	t.describe("Weekly kills reset", function()
		t.it("a new week starts the week's count again; all time carries on", function()
			local d: any = Profile.default(0)
			Profile.addKills(d, 30, 100)
			Profile.addKills(d, 5, 100)
			t.expect(d.kills.week).toBe(35)
			Profile.addKills(d, 7, 101)
			t.expect(d.kills.week).toBe(7)
			t.expect(d.kills.weekId).toBe(101)
			t.expect(d.kills.total).toBe(42)
		end)
	end)

	t.describe("Gold", function()
		t.it("a typical battle pays mostly for the enemies down", function()
			local lines = Pay.lines({ share = 1, seconds = 900, kills = 100, pointsTaken = 1, won = true })
			t.expect(lines[1]).toEqual({ reason = "kills", amount = 150, xp = 150 })
			t.expect(Pay.total(lines)).toBe(150 + 10 + 20 + 30)
			t.expect(Pay.xp(lines)).toBe(Pay.total(lines))
		end)
		t.it("a kill is worth what it is to the unit type, and is capped", function()
			local function kills(unit: string?, n: number): number
				return Pay.lines({ share = 0, seconds = 900, kills = n, unit = unit, won = false })[1].amount
			end
			t.expect(kills("Light", 20)).toBe(120)
			t.expect(kills("Cavalry", 200)).toBe(120)
			t.expect(kills(nil, 80)).toBe(120)
			t.expect(kills("Artillery", 100)).toBe(150)
			t.expect(kills("Mortar", 50)).toBe(150)
			t.expect(kills("Line", 5000)).toBe(Lobby.PAY.killCap)
		end)
		t.it("each kill is priced by what made it, not by what he led last", function()
			local tally = KillTally.new()
			KillTally.step(tally, { { id = 1, side = 1, killed = 100, role = "Cavalry" } }, { [1] = 77 })
			KillTally.step(tally, { { id = 1, side = 1, killed = 10, role = "Light" } }, { [1] = 77 })
			local guns = { id = 1, side = 1, killed = 5, role = "Artillery", gunType = "mortar" }
			KillTally.step(tally, { guns }, { [1] = 77 })
			t.expect(tally.by[77]).toEqual({ Cavalry = 100, Light = 10, Mortar = 5 })
			local lines = Pay.lines({
				share = 0,
				seconds = 900,
				kills = 115,
				killsBy = tally.by[77],
				unit = "Light",
				won = false,
			})
			t.expect(lines[1].amount).toBe(60 + 60 + 15)
		end)
		t.it("finishing and winning go by the share commanded; kills and points are his own, whole", function()
			local by: { [string]: number } = {}
			for _, l in Pay.lines({ share = 0.5, seconds = 450, kills = 30, pointsTaken = 3, won = true }) do
				by[l.reason] = l.amount
			end
			t.expect(by).toEqual({ finish = 10, kills = 45, points = 30, win = 15 })
		end)
		t.it("under two minutes commanded pays nothing, not even a win", function()
			local i = { share = 0.13, seconds = 119.9, kills = 9, pointsTaken = 5, won = true, firstWin = true }
			t.expect(#Pay.lines(i)).toBe(0)
			i.seconds = 120
			t.expect(Pay.total(Pay.lines(i)) > 0).toBe(true)
			i.seconds = 0 / 0
			t.expect(#Pay.lines(i)).toBe(0)
		end)
		t.it(
			"today's first win pays 100 more, whole; a private server pays half the gold, all the experience",
			function()
				local i = { share = 0.5, seconds = 450, kills = 0, won = true, firstWin = true, rate = 1 }
				t.expect(Pay.total(Pay.lines(i))).toBe(10 + 15 + 100)
				local xp = Pay.xp(Pay.lines(i))
				t.expect(xp).toBe(10 + 15 + 50)
				i.rate = Lobby.PAY.privateRate
				t.expect(Pay.total(Pay.lines(i))).toBe(5 + 8 + 50)
				t.expect(Pay.xp(Pay.lines(i))).toBe(xp)
				for _, l in Pay.lines(i) do
					t.expect(type(Pay.NAMES[l.reason])).toBe("string")
				end
			end
		)
	end)

	t.describe("Kills while you command", function()
		t.it("credits each commander only for his own time with the regiment", function()
			local tally = KillTally.new()
			local reg = { id = 3, side = 1, killed = 0 }
			KillTally.step(tally, { reg }, {}) -- a bot has it
			reg.killed = 5
			KillTally.step(tally, { reg }, {}) -- the bot's 5 kills
			reg.killed = 9
			KillTally.step(tally, { reg }, { [3] = 77 }) -- a player took over: his 4
			reg.killed = 12
			KillTally.step(tally, { reg }, {}) -- he left: the bot's 3
			t.expect(tally.kills[77]).toBe(4)
			t.expect(tally.side[77]).toBe(1)
			t.expect(KillTally.share(tally, 77)).toBe(0.25)
		end)
		t.it("idle time is taken back off what he commanded", function()
			local tally = KillTally.new(0.1)
			for _ = 1, 1000 do
				KillTally.step(tally, { { id = 1, side = 1, killed = 0 } }, { [1] = 77 })
			end
			t.expect(KillTally.seconds(tally, 77)).toBeNear(100, 1e-6)
			KillTally.discount(tally, 77, 60)
			t.expect(KillTally.seconds(tally, 77)).toBeNear(40, 1e-6)
			t.expect(KillTally.share(tally, 77)).toBeNear(0.4, 1e-6)
			KillTally.discount(tally, 77, 999)
			t.expect(KillTally.share(tally, 77)).toBe(0)
		end)
		t.it("counts his fallen, his best volley and the banners raised with him there", function()
			local tally = KillTally.new()
			local mine = { id = 1, side = 1, killed = 0, strength = 40, x = 0, z = 0, facing = 0 }
			local function death(of: number, by: number, cause: string): any
				return { kind = "Death", regiment = of, slot = 1, cause = cause, by = by }
			end
			local function tick(events: { any }, regiments: { any }?, hold: any?)
				local state = { events = events, regiments = regiments or { mine }, hold = hold }
				KillTally.step(tally, state.regiments, { [1] = 77 }, state)
			end
			tick({ death(2, 1, "volley"), death(2, 1, "volley"), death(2, 1, "volley"), death(1, 2, "volley") })
			tick({ death(2, 1, "volley"), death(2, 1, "melee"), death(2, 1, "melee"), death(2, 1, "melee") })
			t.expect(tally.bestVolley[77]).toBe(3)
			t.expect(tally.lost[77]).toBe(1)
			t.expect(tally.points[77]).toBe(nil)
		end)
	end)

	t.describe("Buying with gold", function()
		local function data(gold: number): any
			return Profile.default(0) :: any, gold
		end
		t.it("refuses when there isn't enough gold, and gold never goes negative", function()
			local d = data(0)
			d.gold = 1499
			local ok, why = Shop.buy(d, "dye_14")
			t.expect(ok).toBe(false)
			t.expect(why).toBe("gold")
			t.expect(d.gold).toBe(1499)
		end)
		t.it("buys, then refuses to buy twice", function()
			local d = data(0)
			d.gold = 4000
			local ok, _, price = Shop.buy(d, "dye_14")
			t.expect(ok).toBe(true)
			t.expect(price).toBe(1500)
			t.expect(d.gold).toBe(2500)
			t.expect(d.owned.dye_14).toBe(true)
			local again, why = Shop.buy(d, "dye_14")
			t.expect(again).toBe(false)
			t.expect(why).toBe("owned")
			t.expect(d.gold).toBe(2500)
		end)
		t.it("refuses free, unknown and bad ids", function()
			local d = data(0)
			d.gold = 99999
			t.expect(select(2, Shop.buy(d, "dye_1"))).toBe("notForSale")
			t.expect(select(2, Shop.buy(d, "nope"))).toBe("unknown")
			t.expect(select(2, Shop.buy(d, 12))).toBe("unknown")
			t.expect(select(2, Shop.buy(d, { "dye_14" }))).toBe("unknown")
			t.expect(d.gold).toBe(99999)
		end)
		t.it("units are open (not sold) while ALL_UNITS_OPEN, and sold at their price when it's off", function()
			local d = data(0)
			d.gold = Lobby.PRICES.unit_cavalry
			t.expect(select(2, Shop.buy(d, "unit_cavalry", true))).toBe("open")
			local ok = Shop.buy(d, "unit_cavalry", false)
			t.expect(ok).toBe(true)
			t.expect(d.gold).toBe(0)
		end)
	end)

	t.describe("Looks: the server's check", function()
		t.it("the default look of every unit passes", function()
			for _, unit in Catalog.UNIT_TYPES do
				local look, why = LookRules.validate(LookRules.default(unit), unit, {}, true)
				t.expect(why).toBe(nil)
				t.expect(look ~= nil).toBe(true)
			end
		end)
		t.it("refuses wearing something not owned", function()
			local look = LookRules.default("Line")
			look.dyes.coat = 14 -- royal blue, not free
			local ok, why = LookRules.validate(look, "Line", {}, true)
			t.expect(ok).toBe(nil)
			t.expect(why).toBe("notOwned")
			local fine = LookRules.validate(look, "Line", { dye_14 = true }, true)
			t.expect(fine ~= nil).toBe(true)
		end)
		t.it("refuses a hat of another unit, bad ids and colours out of range", function()
			local look: any = LookRules.default("Line")
			look.hat = "fin_plain"
			t.expect(select(2, LookRules.validate(look, "Line", {}, true))).toBe("hat")
			look = LookRules.default("Line")
			look.dyes.coat = 25
			t.expect(select(2, LookRules.validate(look, "Line", {}, true))).toBe("colour")
			look = LookRules.default("Line")
			look.dyes.coat = 1.5
			t.expect(select(2, LookRules.validate(look, "Line", {}, true))).toBe("colour")
			look = LookRules.default("Line")
			look.flag.pattern = "pat_swastika"
			t.expect(select(2, LookRules.validate(look, "Line", {}, true))).toBe("pattern")
			t.expect(select(2, LookRules.validate("hello", "Line", {}, true))).toBe("shape")
			t.expect(select(2, LookRules.validate(LookRules.default("Line"), "Navy", {}, true))).toBe("unit")
		end)
		t.it("drops slots the uniform doesn't have (no plume on a field cap)", function()
			-- (Dec 24: the new set's bicorne has a plume; the field cap has none, and no belts are worn.)
			local look: any = LookRules.default("Line")
			look.hat = "hat_field_cap"
			look.extras = {}
			look.dyes.plume = 14
			look.dyes.belts = 3
			local clean = LookRules.validate(look, "Line", {}, true) :: any
			t.expect(clean.dyes.plume).toBe(nil)
			t.expect(clean.dyes.belts).toBe(nil)
		end)
		t.it("a locked unit can't be dressed while units aren't open", function()
			t.expect(select(2, LookRules.validate(LookRules.default("Cavalry"), "Cavalry", {}, false)))
				.toBe("unitLocked")
		end)
		t.it("refuses blocked flags", function()
			local look = LookRules.default("Line")
			look.flag = { pattern = "pat_plain", colours = { 1, 1, 1 }, emblem = "emb_roundel", emblemColour = 19 }
			local _, why = LookRules.validate(look, "Line", { emb_roundel = true }, true)
			t.expect(why).toBe("flagBlocked")
			t.expect(FlagRules.blocked({
				pattern = "pat_saltire",
				colours = { 2, 15, 1 },
				emblem = "emb_none",
				emblemColour = 1,
			}) ~= nil).toBe(true)
			t.expect(FlagRules.blocked({
				pattern = "pat_bands",
				colours = { 23, 19, 1 },
				emblem = "emb_none",
				emblemColour = 1,
			}) ~= nil).toBe(true)
			-- A rayed red sun on white, and a white one on blue; gold on blue is fine.
			for _, c in { { 19, 1 }, { 15, 19 } } do
				local f = { pattern = "pat_plain", colours = { c[1], 1, 1 }, emblem = "emb_sun", emblemColour = c[2] }
				t.expect(FlagRules.blocked(f) ~= nil).toBe(true)
			end
			local gold = { pattern = "pat_plain", colours = { 15, 1, 1 }, emblem = "emb_sun", emblemColour = 7 }
			t.expect(FlagRules.blocked(gold)).toBe(nil)
			-- Blue, white and red thirds, from either side, in any of those dyes, with or without an emblem.
			for _, c in { { 15, 19, 1 }, { 1, 19, 15 }, { 16, 20, 2 }, { 14, 19, 3 } } do
				for _, emblem in { "emb_none", "emb_muskets" } do
					local f = { pattern = "pat_pales", colours = c, emblem = emblem, emblemColour = 7 }
					t.expect(FlagRules.blocked(f) ~= nil).toBe(true)
				end
			end
			-- Other orders and colours of thirds are nobody's flag here.
			for _, c in { { 19, 15, 1 }, { 15, 7, 1 }, { 1, 19, 9 } } do
				local f = { pattern = "pat_pales", colours = c, emblem = "emb_none", emblemColour = 7 }
				t.expect(FlagRules.blocked(f)).toBe(nil)
			end
			-- The same pieces in other colours are fine.
			t.expect(FlagRules.blocked({
				pattern = "pat_bands",
				colours = { 15, 19, 1 },
				emblem = "emb_none",
				emblemColour = 1,
			})).toBe(nil)
		end)
		t.it("randomise uses owned pieces only and never makes a blocked flag", function()
			local seed = 1
			local function pick(n: number): number
				seed = (seed * 1103515245 + 12345) % 2147483648
				return seed % n + 1
			end
			for _ = 1, 200 do
				local look = LookRules.randomise("Line", {}, pick)
				t.expect(#LookRules.missing(look, {})).toBe(0)
				t.expect(FlagRules.blocked(look.flag)).toBe(nil)
			end
		end)
		t.it("12 of the 24 dyes are free", function()
			local free = 0
			for _, d in Palette.DYES do
				if d.free then
					free += 1
				end
			end
			t.expect(Palette.COUNT).toBe(24)
			t.expect(free).toBe(12)
		end)
	end)

	t.describe("Robux receipts", function()
		local function setup(): (any, any, { saves: number, fail: boolean })
			local session = { data = Profile.default(0), active = true, readOnly = false, unsaved = {} }
			local state = { saves = 0, fail = false }
			local deps = {
				session = function(userId: number): any
					return if userId == 1 then session else nil
				end,
				grant = function(data: any, productId: number): boolean
					if productId == 555 then
						data.gold += 2500
						return true
					end
					return false
				end,
				save = function(_s: any): boolean
					state.saves += 1
					return not state.fail
				end,
				now = function()
					return 10
				end,
				keep = 100,
				trim = Profile.trim,
				log = function(_line: string) end,
			}
			return session, deps, state
		end
		local receipt = { PlayerId = 1, ProductId = 555, PurchaseId = "abc", CurrencySpent = 49 }
		t.it("grants once; a replayed receipt is not granted again", function()
			local session, deps = setup()
			t.expect(Receipts.process(receipt, deps)).toBe("granted")
			t.expect(Receipts.process(receipt, deps)).toBe("granted")
			t.expect(Receipts.process(receipt, deps)).toBe("granted")
			t.expect(session.data.gold).toBe(2500)
			t.expect(session.data.purchases.count).toBe(1)
		end)
		t.it("not loaded: not processed (Roblox retries)", function()
			local _, deps = setup()
			t.expect(Receipts.process({ PlayerId = 2, ProductId = 555, PurchaseId = "x" }, deps)).toBe("notProcessed")
		end)
		t.it("an unknown product is never granted", function()
			local session, deps = setup()
			t.expect(Receipts.process({ PlayerId = 1, ProductId = 9, PurchaseId = "y" }, deps)).toBe("notProcessed")
			t.expect(session.data.gold).toBe(0)
		end)
		t.it("a failed save answers not processed, and the retry writes without granting twice", function()
			local session, deps, state = setup()
			state.fail = true
			t.expect(Receipts.process(receipt, deps)).toBe("notProcessed")
			state.fail = false
			t.expect(Receipts.process(receipt, deps)).toBe("granted")
			t.expect(session.data.gold).toBe(2500)
		end)
		t.it("a read-only profile (a failed load) gets nothing", function()
			local session, deps = setup()
			session.readOnly = true
			t.expect(Receipts.process(receipt, deps)).toBe("notProcessed")
			t.expect(session.data.gold).toBe(0)
		end)
	end)

	t.describe("Kills board", function()
		local function cache(): (any, any, any)
			local all = MemoryDataStore.new()
			local weeks: { [number]: any } = {}
			local clock = { t = 0 }
			local c = BoardCache.new({
				allTime = all,
				week = function(id: number): any
					weeks[id] = weeks[id] or MemoryDataStore.new()
					return weeks[id]
				end,
				nameOf = function(id: number): string
					return `P{id}`
				end,
				now = function()
					return clock.t
				end,
				warn = function(_m: string) end,
			}, 50, 10)
			return c, all, weeks
		end
		t.it("ranks the most kills first, top 10 shown, own place from the stored 50", function()
			local c = cache()
			for id = 1, 60 do
				BoardCache.submit(c, id, id * 10, id, 7)
			end
			BoardCache.refresh(c, 7)
			local v = BoardCache.view(c, 45, 450, 45)
			t.expect(#v.allTime.top).toBe(10)
			t.expect(v.allTime.top[1].userId).toBe(60)
			t.expect(v.allTime.top[1].name).toBe("P60")
			t.expect(v.allTime.rank).toBe(16)
			t.expect(v.week.rank).toBe(16)
			local low = BoardCache.view(c, 3, 30, 3) -- outside the stored 50: just his count
			t.expect(low.allTime.rank).toBe(nil)
			t.expect(low.allTime.kills).toBe(30)
		end)
		t.it("a lower total never replaces a higher one", function()
			local c, all, weeks = cache()
			BoardCache.submit(c, 1, 10000, 300, 7)
			t.expect(BoardCache.submit(c, 1, 60, 60, 7)).toBe(true)
			t.expect(all.values["1"]).toBe(10000)
			t.expect(weeks[7].values["1"]).toBe(300)
			BoardCache.submit(c, 1, 10050, 350, 7)
			t.expect(all.values["1"]).toBe(10050)
		end)
		t.it("is cached: no reads between refreshes", function()
			local c, all = cache()
			BoardCache.submit(c, 1, 5, 5, 7)
			BoardCache.refresh(c, 7)
			local calls = all.calls
			for _ = 1, 20 do
				BoardCache.view(c, 1, 5, 5)
			end
			t.expect(all.calls).toBe(calls)
		end)
		t.it("a new week starts empty; all time carries on", function()
			local c = cache()
			BoardCache.submit(c, 1, 50, 50, 7)
			BoardCache.refresh(c, 7)
			BoardCache.refresh(c, 8)
			local v = BoardCache.view(c, 1, 50, 0)
			t.expect(#v.week.top).toBe(0)
			t.expect(#v.allTime.top).toBe(1)
		end)
		t.it("a failed read keeps the last list; no stores at all gives empty boards", function()
			local c, all = cache()
			BoardCache.submit(c, 1, 50, 50, 7)
			BoardCache.refresh(c, 7)
			all.failNext = 1
			BoardCache.refresh(c, 7)
			t.expect(#BoardCache.view(c, 1, 50, 50).allTime.top).toBe(1)
			local none = BoardCache.new({
				nameOf = tostring,
				now = function()
					return 0
				end,
				warn = function(_m: string) end,
			}, 50, 10)
			BoardCache.submit(none, 1, 50, 50, 7)
			BoardCache.refresh(none, 7)
			local v = BoardCache.view(none, 1, 50, 50)
			t.expect(#v.allTime.top).toBe(0)
			t.expect(v.allTime.kills).toBe(50)
		end)
	end)
end
