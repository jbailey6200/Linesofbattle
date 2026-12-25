--!strict
-- Every gun's own numbers, artillery in the camp, and bots with guns (Jeremy, Dec 25).
local Arms = require("../src/shared/Config/Arms")
local ArmsModel = require("../src/shared/Lobby/ArmsModel")
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local BattleMode = require("../src/shared/Sim/BattleMode")
local Catalog = require("../src/shared/Config/Catalog")
local Experience = require("../src/shared/Lobby/Experience")
local GunNames = require("../src/shared/Config/GunNames")
local GunStats = require("../src/shared/Config/GunStats")
local LookRules = require("../src/shared/Looks/LookRules")
local Millfield = require("../src/shared/Maps/Millfield")
local Ordnance = require("../src/shared/Sim/Ordnance")
local Profile = require("../src/shared/Lobby/Profile")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local Respawn = require("../src/shared/Sim/Respawn")
local SimpleBots = require("../src/shared/Sim/SimpleBots")
local TestKit = require("./lib/TestKit")

local B: any = Balance

local function spec(id: number, side: number, x: number, z: number, role: string, gun: string?): any
	return {
		id = id,
		side = side,
		role = role,
		strength = Catalog.UNITS[role].men,
		x = x,
		z = z,
		facing = if side == 1 then 0 else math.pi,
		arms = if gun then { gun = gun } else nil,
	}
end

return function(t: TestKit.Kit)
	t.describe("Guns by their real figures", function()
		t.it("the camp's words are the rules' numbers, for every gun", function()
			for _, name in GunNames.ORDER do
				local g = Ordnance.gun(name, B)
				t.expect(g.interval).toBeNear(GunStats.seconds("gun_" .. name), 1e-6)
				t.expect(g.range).toBeNear(GunStats.reach(name), 1e-6)
				if not GunNames.isMortar(name) then
					t.expect(g.canister.range).toBeNear(GunStats.canisterReach(name), 1e-6)
				end
			end
		end)

		t.it("a twelve reaches furthest and hits hardest, but loads and moves slower than a six", function()
			local six, twelve = Ordnance.gun("british", B), Ordnance.gun("twelve", B)
			t.expect(twelve.range > six.range).toBe(true)
			t.expect(twelve.roundShot.killRadius > six.roundShot.killRadius).toBe(true)
			t.expect(twelve.roundShot.killDecay > six.roundShot.killDecay).toBe(true)
			t.expect(twelve.interval > six.interval and twelve.pace < six.pace).toBe(true)
			t.expect(twelve.limberSeconds > six.limberSeconds).toBe(true)
			t.expect(Ordnance.gun("mortar", B).mortar.radius > Ordnance.gun("royal", B).mortar.radius).toBe(true)
		end)

		t.it("no gun named keeps Balance's own numbers", function()
			t.expect(Ordnance.gun(nil, B).roundShot).toBe(B.roundShot)
			t.expect(Ordnance.gun(nil, B).canister).toBe(B.canister)
		end)

		t.it("a nine hits a line a six can't reach", function()
			for name, hits in { british = false, nine = true } do
				local s = Battle.new({
					seed = 3,
					balance = B,
					regiments = { spec(1, 1, 0, 0, "Artillery", name), spec(2, 2, 0, 450, "Line") },
				})
				Battle.order(s, 2, { kind = "FireMode", holdFire = true })
				for _ = 1, 900 do
					Battle.step(s)
				end
				t.expect((Battle.regiment(s, 2) :: any).strength < 40).toBe(hits)
			end
		end)
	end)

	t.describe("Artillery in the camp", function()
		t.it("has every gun to pick, free, and a look that keeps the pick", function()
			t.expect(#Arms.list("Artillery", "gun")).toBe(#GunNames.ORDER)
			t.expect(Arms.default("Artillery")).toEqual({ gun = "gun_british" })
			local look = LookRules.default("Artillery")
			look.arms.gun = "gun_twelve"
			local kept = LookRules.clean(look, "Artillery") :: any
			t.expect(kept.arms.gun).toBe("gun_twelve")
			t.expect(#LookRules.missingArms(kept, "Artillery", nil)).toBe(0)
			look.arms.gun = "wpn_rifle"
			t.expect(select(2, LookRules.clean(look, "Artillery"))).toBe("arms")
		end)

		t.it("an older save gains it, with three free battles", function()
			local raw: any = Profile.default(1)
			raw.looks.Artillery, raw.regiments.Artillery, raw.trials.unit_artillery = nil, nil, nil
			local d = Profile.migrate(raw)
			t.expect(d.looks.Artillery.arms.gun).toBe("gun_british")
			t.expect(d.regiments.Artillery.xp).toBe(0)
			t.expect(d.trials.unit_artillery).toBe(3)
		end)

		t.it("the gun's card has its five bars against the gun in use, and nothing to sell", function()
			local card = ArmsModel.card({
				unit = "Artillery",
				worn = { gun = "gun_twelve" },
				tiers = {},
				saved = { gun = "gun_british" },
				savedTiers = {},
				stock = { armoury = {}, looks = {} },
			}, "gun") :: any
			t.expect(card.name).toBe("12-pounder")
			t.expect(#card.bars).toBe(5)
			t.expect(card.bars[1].score).toBe(36)
			t.expect(card.bars[1].delta).toBe(10)
			t.expect(#card.tiers).toBe(0)
			t.expect(card.sell).toBe(nil)
		end)

		t.it("its skills are told in a battery's own words", function()
			t.expect((Experience.describe("Artillery", "Aim", 1))).toBe("The guns are laid truer.")
			t.expect((Experience.describe("Line", "Aim", 1)) ~= "The guns are laid truer.").toBe(true)
		end)

		t.it("a battery begins limbered; a mortar is set up where the middle is in range", function()
			local config: any = {
				seed = 1,
				balance = B,
				regiments = {
					spec(1, 1, 0, -500, "Artillery", "gun_nine"),
					spec(3, 1, 80, -500, "Artillery", "gun_royal"),
				},
			}
			BattleMode.apply(config, Millfield, {}, false)
			local s = Battle.new(config)
			local gun, mortar = s.regiments[1], s.regiments[2]
			t.expect(gun.formation).toBe("Limbered")
			t.expect(gun.z).toBe(-500)
			t.expect(mortar.gunType).toBe("mortar")
			t.expect(RegimentSim.distance(mortar.x, mortar.z, 0, 0) <= GunStats.reach("royal")).toBe(true)
		end)

		t.it("a player who joins with a mortar, or leaves one to a bot, gets the right piece", function()
			local s = Battle.new({
				seed = 1,
				balance = B,
				regiments = { spec(1, 1, 0, 0, "Line"), spec(2, 2, 0, 400, "Line") },
				camps = { { { x = 0, z = -400, facing = 0 } }, { { x = 0, z = 400, facing = math.pi } } },
			} :: any)
			local r = s.regiments[1]
			Respawn.fresh(s, r, { role = "Artillery", strength = 20, arms = { gun = "gun_mortar" } })
			t.expect(r.gunType).toBe("mortar")
			t.expect(r.gun).toBe("mortar")
			t.expect(r.formation).toBe("Unlimbered")
			Respawn.fresh(s, r, { role = "Artillery", strength = 20, arms = { gun = "gun_six" } })
			t.expect(r.gunType).toBe("gun")
			t.expect(r.formation).toBe("Limbered")
		end)
	end)

	t.describe("Bots with guns", function()
		t.it("keep behind their own foot on the road", function()
			local s = Battle.new({
				seed = 5,
				balance = B,
				regiments = {
					spec(1, 1, 0, -900, "Artillery", "gun_british"),
					spec(3, 1, 0, -700, "Line"),
					spec(2, 2, 0, 600, "Line"),
				},
			})
			local guns, foot = Battle.regiment(s, 1) :: any, Battle.regiment(s, 3) :: any
			guns.formation = "Limbered"
			local bots = SimpleBots.new(function(id)
				return id ~= 1 -- (the lines are players', and stand still)
			end)
			for _ = 1, 900 do
				SimpleBots.step(bots, s)
				Battle.step(s)
			end
			local far = RegimentSim.distance(guns.x, guns.z, foot.x, foot.z)
			t.expect(guns.z < foot.z).toBe(true)
			t.expect(far > 50 and far < 130).toBe(true)
		end)

		t.it("come up, unlimber in range, fire, and go on when nobody is left", function()
			local s = Battle.new({
				seed = 5,
				balance = B,
				regiments = { spec(1, 1, 0, -600, "Artillery", "gun_british"), spec(2, 2, 0, 0, "Line") },
			})
			local r, e = s.regiments[1], s.regiments[2]
			r.formation = "Limbered"
			local bots = SimpleBots.new(function(id)
				return id == 2 -- (the line is a player's, and stands still)
			end)
			Battle.order(s, 2, { kind = "FireMode", holdFire = true })
			local fired = false
			for _ = 1, 1500 do
				SimpleBots.step(bots, s)
				for _, ev in Battle.step(s) :: { any } do
					fired = fired or ev.kind == "RoundShot"
				end
			end
			t.expect(fired).toBe(true)
			t.expect(r.formation).toBe("Unlimbered")
			local far = RegimentSim.distance(r.x, r.z, e.x, e.z)
			t.expect(far > 200 and far < 330).toBe(true)
			for slot = 1, #e.alive do
				RegimentSim.kill(e, slot)
			end
			for _ = 1, 300 do
				SimpleBots.step(bots, s)
				Battle.step(s)
			end
			t.expect(r.formation).toBe("Limbered")
		end)
	end)
end
