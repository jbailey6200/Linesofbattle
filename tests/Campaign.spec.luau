--!strict
-- Campaigns (Jeremy Dec 24-25): the free first battle of The Valley Road, its scenario and the unlock rules.
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local BattleMode = require("../src/shared/Sim/BattleMode")
local CampaignBattle = require("../src/shared/Campaign/CampaignBattle")
local CampaignRules = require("../src/shared/Campaign/CampaignRules")
local Campaigns = require("../src/shared/Config/Campaigns")
local Objectives = require("../src/shared/Sim/Objectives")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local Respawn = require("../src/shared/Sim/Respawn")
local Scenario = require("../src/shared/Campaign/Scenario")
local StatTiers = require("../src/shared/Config/StatTiers")
local TakeAndHold = require("../src/shared/Config/TakeAndHold")
local Waves = require("../src/shared/Campaign/Waves")
local TestKit = require("./lib/TestKit")

local campaign = Campaigns.get("valley_road") :: any
local def = Campaigns.battle("valley_road", "bridge") :: any

local function start(seed: number?): (any, Scenario.Ctx)
	return Scenario.start(def, { seed = seed or 11, balance = Balance, statTiers = StatTiers })
end

local function run(s: any, seconds: number)
	while s.time < seconds do
		Battle.step(s)
	end
end

return function(t: TestKit.Kit)
	t.describe("Campaigns config", function()
		t.it("battle 1 of every campaign is free and built, the rest need the pass", function()
			for _, c in Campaigns.LIST do
				t.expect(c.battles[1].free).toBe(true)
				t.expect(c.battles[1].planned == nil).toBe(true)
				for i = 2, #c.battles do
					t.expect(c.battles[i].free == nil).toBe(true)
				end
			end
		end)
		t.it("ids: side 1 odd, side 2 even, one player regiment", function()
			local players = 0
			for _, r in def.regiments do
				t.expect(r.id % 2 == r.side % 2).toBe(true)
				players += if r.player then 1 else 0
			end
			t.expect(players).toBe(1)
		end)
	end)

	t.describe("Scenario", function()
		t.it("starts with every regiment on the field and the crossings yours", function()
			local s = start()
			t.expect(#s.regiments).toBe(#def.regiments)
			for _, n in s.hold.nodes do
				t.expect(Objectives.holder(n)).toBe(1)
			end
			t.expect(s.tickets[1]).toBe(def.reserve)
		end)
		t.it("waves wait out of sight until their time, the vanguard marches", function()
			local s, ctx = start()
			run(s, 90)
			local vanguard = Battle.regiment(s, 2) :: any
			local wave2 = Battle.regiment(s, 8) :: any
			t.expect(ctx.released[2]).toBe(true)
			t.expect(vanguard.z).toBeLessThan(330) -- set off from 430
			t.expect(ctx.released[8] == nil).toBe(true)
			t.expect(wave2.z).toBeNear(560, 1)
		end)
		t.it("the same seed plays the same battle", function()
			local a = start(5)
			local b = start(5)
			run(a, 60)
			run(b, 60)
			t.expect(Battle.fingerprint(a)).toBe(Battle.fingerprint(b))
		end)
		t.it("a person's regiment is left to him", function()
			local s, ctx = Scenario.start(def, {
				seed = 3,
				balance = Balance,
				statTiers = StatTiers,
				isHuman = function(id: number): boolean
					return id == 1
				end,
			})
			local me = Battle.regiment(s, 1) :: any
			me.x = me.x - 120 -- wandered off: a bot ally would be walked home
			run(s, 5)
			t.expect(ctx.sent[1] == nil).toBe(true)
		end)
		t.it("is lost when the reserve is spent", function()
			local s, ctx = start()
			s.tickets[1] = 0
			local o = Scenario.outcome(ctx, s) :: any
			t.expect(o.won).toBe(false)
			t.expect(o.reason).toBe("reserve")
		end)
		t.it("is lost when the enemy holds both crossings at once, not one", function()
			local s, ctx = start()
			local n1, n2 = s.hold.nodes[1], s.hold.nodes[2]
			n1.banner = 2
			t.expect(Scenario.outcome(ctx, s)).toBe(nil)
			n2.banner = 2
			local o = Scenario.outcome(ctx, s) :: any
			t.expect(o.reason).toBe("crossings")
		end)
		t.it("is lost when the enemy keeps one crossing too long, and taking it back stops the clock", function()
			local s, ctx = start()
			local ford = s.hold.nodes[2]
			ctx.since[ford.id] = s.time
			local node, left = Scenario.fallen(ctx, s)
			t.expect(node and node.id).toBe(ford.id)
			t.expect(left).toBe(def.loseIfHeldFor)
			t.expect(Scenario.outcome(ctx, s) == nil).toBe(true)
			ctx.since[ford.id] = s.time - def.loseIfHeldFor
			local o = Scenario.outcome(ctx, s) :: any
			t.expect(o.won).toBe(false)
			t.expect(o.reason).toBe("fallen")
			Battle.step(s) -- (its banner is still ours: the step sees that)
			t.expect(Scenario.fallen(ctx, s) == nil).toBe(true)
			t.expect(Scenario.outcome(ctx, s) == nil).toBe(true)
		end)
		t.it("is won at the clock, with stars for losses and the bonus", function()
			local s, ctx = start()
			s.time = def.seconds
			local o = Scenario.outcome(ctx, s) :: any
			t.expect(o.won).toBe(true)
			t.expect(o.stars).toBe(3)
			s.lost[1] = def.reserve
			ctx.fell = true
			t.expect((Scenario.outcome(ctx, s) :: any).stars).toBe(1)
		end)
		t.it("is won early once every wave is out and none can fight", function()
			local s, ctx = start()
			for _, r in s.regiments do
				if r.side == 2 then
					ctx.released[r.id] = true
					r.moraleState = "Spent"
				end
			end
			t.expect((Scenario.outcome(ctx, s) :: any).reason).toBe("broken")
		end)
	end)

	t.describe("The Rearguard: two regiments, two stages", function()
		local rear = Campaigns.battle("valley_road", "rearguard") :: any
		local mine = CampaignBattle.playerRegiments(rear)
		local function begin(): (any, Scenario.Ctx)
			return Scenario.start(rear, {
				seed = 9,
				balance = Balance,
				statTiers = StatTiers,
				isHuman = function(id: number): boolean
					return table.find(mine, id) ~= nil
				end,
			})
		end
		t.it("both are his, on his own side, and its stages cover the whole battle", function()
			t.expect(#mine).toBe(2)
			for _, r in rear.regiments do
				t.expect(r.id % 2 == r.side % 2).toBe(true)
				t.expect(r.player == nil or r.side == 1).toBe(true)
			end
			t.expect(rear.stages[#rear.stages].till).toBe(rear.seconds)
			for _, stage in rear.stages do
				for _, id in stage.nodes do
					t.expect(table.find(rear.nodes, id) ~= nil).toBe(true)
				end
			end
		end)
		t.it("an order to one leaves the other standing", function()
			local s = begin()
			local a, b = Battle.regiment(s, mine[1]) :: any, Battle.regiment(s, mine[2]) :: any
			local az, bx, bz = a.z, b.x, b.z
			Battle.order(s, mine[1], { kind = "Move", x = a.x, z = a.z - 60, facing = 0 })
			run(s, 20)
			t.expect(a.z).toBeLessThan(az - 20)
			t.expect(b.x == bx and b.z == bz and b.move == nil).toBe(true)
		end)
		t.it("a square ordered just before he switches still forms, and holds", function()
			local s = begin()
			run(s, 60)
			local a = Battle.regiment(s, mine[1]) :: any
			Battle.order(s, mine[1], { kind = "Formation", formation = "Square" })
			Battle.order(s, mine[2], { kind = "Move", x = -330, z = -90, facing = 0 }) -- his orders go here now
			run(s, 68)
			t.expect(a.formation).toBe("Square")
			run(s, 78)
			t.expect(a.formation).toBe("Square")
		end)
		t.it("the front counts until the road is clear, then only the lodge", function()
			local s, ctx = begin()
			local cross, saw, lodge = s.hold.nodes[1], s.hold.nodes[2], s.hold.nodes[3]
			cross.banner, saw.banner = 2, 2
			t.expect((Scenario.outcome(ctx, s) :: any).reason).toBe("crossings")
			s.time = rear.stages[1].till
			t.expect(Scenario.outcome(ctx, s) == nil).toBe(true)
			Scenario.step(ctx, s)
			t.expect(ctx.fell).toBe(false)
			lodge.banner = 2 -- the only one now: a minute to take it back, not lost at once
			Scenario.step(ctx, s)
			t.expect(Scenario.outcome(ctx, s) == nil).toBe(true)
			t.expect((Scenario.fallen(ctx, s) :: any).id).toBe(lodge.id)
			s.time += rear.loseIfHeldFor
			t.expect((Scenario.outcome(ctx, s) :: any).reason).toBe("fallen")
		end)
		t.it("what is given up goes to the enemy: nobody turns back for it or comes back to life there", function()
			local s, ctx = begin()
			local cross, lodge = s.hold.nodes[1], s.hold.nodes[3]
			Scenario.step(ctx, s)
			t.expect(Objectives.holder(cross)).toBe(1)
			s.time = rear.stages[1].till
			Scenario.step(ctx, s)
			t.expect(Objectives.holder(cross)).toBe(2)
			t.expect(Objectives.holder(lodge)).toBe(1)
			t.expect(ctx.fell).toBe(false)
			t.expect(Objectives.canRespawn(s, cross, 1)).toBe(false)
		end)
		t.it("a worn regiment is filled up at its camp, or at the lodge once it is time, whatever is near", function()
			local s, ctx = begin()
			local a, foe = Battle.regiment(s, mine[1]) :: any, Battle.regiment(s, 2) :: any
			local function wear()
				for slot = 1, 30 do
					RegimentSim.kill(a, slot)
				end
			end
			wear()
			local few = a.strength
			t.expect(few).toBeLessThan(a.startingStrength / 2)
			local every, more = Respawn.REFILL.every, math.floor(Respawn.REFILL.share * a.startingStrength + 0.5)
			-- Two looks, `every` seconds apart: the first ones join at the second.
			local function stay(x: number, z: number, time: number)
				a.x, a.z, a.refillAt = x, z, nil
				for _, at in { time, time + every } do
					s.time = at
					Scenario.step(ctx, s)
				end
			end
			stay(0, -30, 1) -- at the crossroads: no
			t.expect(a.strength).toBe(few)
			stay(0, -285, 1) -- the lodge, too early
			t.expect(a.strength).toBe(few)
			stay(-60, -450, 1) -- a camp
			t.expect(a.strength).toBe(few + more)
			t.expect(a.x).toBeNear(-60, 1)
			foe.x, foe.z = 0, -200
			stay(0, -285, rear.stages[1].till) -- the lodge, an enemy at hand
			t.expect(a.strength).toBe(few + 2 * more)
		end)
		t.it("names each attack and where it is going", function()
			local names = { [1] = "Crossroads", [2] = "Sawmill", [4] = "South lodge" }
			local waves = Waves.list(rear, names)
			t.expect(Waves.index(waves, 0)).toBe(0)
			t.expect(Waves.index(waves, rear.seconds)).toBe(#waves)
			local n, all, places = Waves.read(Waves.write(waves, 1), " and ")
			t.expect(n).toBe(1)
			t.expect(all).toBe(#waves)
			t.expect(places).toBe("Crossroads and Sawmill")
			t.expect((Waves.read(nil, "")) == nil).toBe(true)
			t.expect((Waves.read("nonsense", "")) == nil).toBe(true)
		end)
		t.it("a battle without stages is one stage: all its places, to the end", function()
			local stage, index = Scenario.stage(def, 300)
			t.expect(index).toBe(1)
			t.expect(stage.nodes == def.nodes).toBe(true)
			t.expect(stage.till).toBe(def.seconds)
			t.expect(select(2, Scenario.stage(rear, rear.seconds + 5))).toBe(2)
		end)
	end)

	t.describe("CampaignRules", function()
		t.it("battle 1 is free; battle 2 needs the pass and battle 1 won; planned ones are shut", function()
			t.expect(select(1, CampaignRules.canPlay(campaign, 1, nil, false))).toBe(true)
			local ok, why = CampaignRules.canPlay(campaign, 3, nil, false)
			t.expect(ok).toBe(false)
			t.expect(why).toBe("planned")
			local c = campaign
			t.expect(select(2, CampaignRules.canPlay(c, 2, nil, false))).toBe("pass")
			t.expect(select(2, CampaignRules.canPlay(c, 2, nil, true))).toBe("previous")
			local rec = CampaignRules.record(nil, c.id, "bridge", true, 1)
			t.expect(select(1, CampaignRules.canPlay(c, 2, rec, true))).toBe(true)
		end)
		t.it("only a tester opens a battle that isn't free, and never one that isn't built", function()
			t.expect(select(1, CampaignRules.open(campaign, 1, false))).toBe(true)
			t.expect(select(1, CampaignRules.open(campaign, 2, false))).toBe(false)
			t.expect(select(2, CampaignRules.open(campaign, 2, false))).toBe("previous")
			local sold = table.clone(campaign)
			sold.passId = 7
			t.expect(select(2, CampaignRules.open(sold, 2, false))).toBe("pass")
			t.expect(select(1, CampaignRules.open(campaign, 2, true))).toBe(true)
			t.expect(select(1, CampaignRules.open(campaign, 3, true))).toBe(false)
			t.expect(select(1, CampaignRules.open(campaign, 99, true))).toBe(false)
		end)
		t.it("keeps the best stars; the first win pays in full, a replay half, a loss in full", function()
			local rec, first, rate = CampaignRules.record(nil, "valley_road", "bridge", false, 0)
			t.expect(first).toBe(false)
			t.expect(rate).toBe(1)
			rec, first, rate = CampaignRules.record(rec, "valley_road", "bridge", true, 2)
			t.expect(first).toBe(true)
			t.expect(rate).toBe(1)
			local again, first2, rate2 = CampaignRules.record(rec, "valley_road", "bridge", true, 1)
			t.expect(first2).toBe(false)
			t.expect(rate2).toBe(CampaignRules.REPLAY_RATE)
			t.expect(again.valley_road.bridge.stars).toBe(2)
			t.expect(rec.valley_road.bridge.stars).toBe(2) -- the old record untouched
			t.expect(select(1, CampaignRules.stars(campaign, again))).toBe(2)
		end)
	end)

	t.describe("The campaign record", function()
		t.it("while there is no pass to buy, winning a battle opens the next one", function()
			local rec = CampaignRules.record(nil, campaign.id, "bridge", true, 1)
			t.expect((CampaignRules.open(campaign, 2, false, rec))).toBe(true)
			t.expect((CampaignRules.open(campaign, 3, false, rec))).toBe(false) -- (not built)
		end)
		t.it("comes back from a save whole, without what is broken or gone", function()
			local rec = CampaignRules.repair({
				valley_road = {
					bridge = { won = true, stars = 9 },
					rearguard = { won = "yes", stars = 0 / 0 },
					gone = { won = true, stars = 3 },
				},
				gone = { bridge = { won = true, stars = 3 } },
			}, Campaigns.LIST)
			t.expect(rec.valley_road.bridge.stars).toBe(3)
			t.expect(rec.valley_road.rearguard.won).toBe(false)
			t.expect(rec.valley_road.rearguard.stars).toBe(0)
			t.expect(rec.valley_road.gone).toBe(nil)
			t.expect(rec.gone).toBe(nil)
			t.expect(next(CampaignRules.repair(nil, Campaigns.LIST))).toBe(nil)
		end)
	end)

	-- What BattleService builds for a camp battle on Rivercross, before its last step.
	local function campConfig(): any
		local map = Scenario.map(def)
		local config: any = {
			seed = 21,
			balance = Balance,
			statTiers = StatTiers,
			regiments = {
				{ id = 1, side = 1, role = "Line", strength = 40, x = 0, z = -80, facing = 0 },
				{ id = 2, side = 2, role = "Line", strength = 40, x = 0, z = 80, facing = math.pi },
			},
			tickets = 500,
			camps = map.CAMPS,
			respawnAs = function()
				return nil
			end,
		}
		BattleMode.apply(config, map, TakeAndHold, true)
		return config
	end

	t.describe("CampaignBattle", function()
		t.it("no override: the camp's config is untouched, every key and value", function()
			local config = campConfig()
			local before = table.clone(config)
			CampaignBattle.finish(config, nil)
			for k, v in before do
				t.expect(config[k] == v).toBe(true)
			end
			for k in config do
				t.expect(before[k] ~= nil).toBe(true)
			end
		end)
		t.it("a campaign replaces the battle and keeps the server's seed, balance and tiers", function()
			local config = campConfig()
			local override, slot = CampaignBattle.override(def, function(id)
				return id == 1
			end)
			CampaignBattle.finish(config, override)
			t.expect(#config.regiments).toBe(#def.regiments)
			t.expect(#config.hold.nodes).toBe(#def.nodes)
			t.expect(config.tickets).toBe(def.reserve)
			t.expect(config.respawnAs == nil).toBe(true)
			t.expect(config.seed).toBe(21)
			t.expect(config.balance == Balance).toBe(true)
			t.expect(config.statTiers == StatTiers).toBe(true)
			t.expect(config.isHuman(1)).toBe(true)
			t.expect(config.isHuman(3)).toBe(false)
			t.expect(slot.ctx ~= nil).toBe(true)
			local s = Battle.new(config)
			run(s, 5)
			t.expect(#s.regiments).toBe(#def.regiments)
		end)
		t.it("no bot touches the player's regiment: it stands until he orders it", function()
			local config = campConfig()
			local id = CampaignBattle.playerRegiments(def)[1]
			CampaignBattle.finish(config, (CampaignBattle.override(def, function(i)
				return i == id
			end)))
			local s = Battle.new(config)
			local r = Battle.regiment(s, id) :: any
			local x, z = r.x, r.z
			run(s, 20)
			t.expect(r.x == x and r.z == z and r.move == nil).toBe(true)
		end)
		t.it("his regiments carry his own weapons and stars, nobody else's do", function()
			local config = campConfig()
			local arms = { musket = "his_musket" }
			CampaignBattle.finish(
				config,
				(CampaignBattle.override(def, nil, { arms = arms, armTiers = { musket = 2 }, stars = { Firing = 1 } }))
			)
			for _, r in config.regiments do
				local his = r.id == CampaignBattle.playerRegiments(def)[1]
				t.expect(r.arms == arms).toBe(his)
				t.expect(r.armTiers ~= nil).toBe(his)
				t.expect(r.tiers ~= nil).toBe(his)
			end
		end)
		t.it("clears every attribute it set: nodes bare, the rest gone", function()
			local left = CampaignBattle.leftovers(def)
			for _, name in { "Tickets1", "Points2", "PointsToWin", "CampaignGoal", "RegimentBack18", "Stakes1" } do
				t.expect(left[name]).toBe(false)
			end
			for name, row in CampaignBattle.bare(def) do
				t.expect(left[name]).toBe(row)
			end
			t.expect(CampaignBattle.bare(def).Node1 == nil).toBe(true)
			t.expect(CampaignBattle.bare(def).Node3).toBe(CampaignBattle.BARE)
			t.expect(left.Node1).toBe(CampaignBattle.BARE)
		end)
	end)
end
