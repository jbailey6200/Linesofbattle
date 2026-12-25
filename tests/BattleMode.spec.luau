--!strict
-- What the server builds for each vote (Sim/BattleMode, used by HoldMode.battle and MatchService), and
-- the camp's rules around it. Until Dec 24 a voted deathmatch had an empty grid (shots and men went
-- through the houses) and Take and Hold's 25:00.
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local BattleMode = require("../src/shared/Sim/BattleMode")
local Catalog = require("../src/shared/Config/Catalog")
local LobbyRules = require("../src/shared/Sim/LobbyRules")
local Millfield = require("../src/shared/Maps/Millfield")
local TakeAndHold = require("../src/shared/Config/TakeAndHold")
local TestKit = require("./lib/TestKit")

local B = Balance :: any

-- Two lines 120 studs apart, one each side of (x, z), firing for a minute. Returns the men lost.
local function fight(hold: boolean, x: number, z: number): number
	local config: any = {
		seed = 1,
		balance = B,
		regiments = {
			{ id = 1, side = 1, strength = 40, x = x, z = z - 60, facing = 0 },
			{ id = 2, side = 2, strength = 40, x = x, z = z + 60, facing = math.pi },
		},
	}
	BattleMode.apply(config, Millfield, TakeAndHold, hold)
	local s = Battle.new(config)
	for _ = 1, math.floor(60 / B.tickSeconds) do
		Battle.step(s)
	end
	return 80 - s.regiments[1].strength - s.regiments[2].strength
end

return function(t: TestKit.Kit)
	t.describe("BattleMode: what each vote builds", function()
		-- The widest house: a 40-man line stands well inside its width.
		local house = (Millfield.BUILDINGS :: any)[1]
		for _, b in Millfield.BUILDINGS :: any do
			if b.w > house.w then
				house = b
			end
		end

		for _, hold in { true, false } do
			local name = if hold then "Take and Hold" else "deathmatch"
			t.it(`{name}: a house between two lines stops every shot`, function()
				t.expect(fight(hold, house.x, house.z)).toBe(0)
			end)
		end

		t.it("only Take and Hold has nodes", function()
			local a, b: any = {}, {}
			BattleMode.apply(a, Millfield, TakeAndHold, true)
			BattleMode.apply(b, Millfield, TakeAndHold, false)
			t.expect(a.hold ~= nil).toBe(true)
			t.expect(b.hold).toBe(nil)
		end)

		t.it("a deathmatch runs 15:00, Take and Hold 25:00", function()
			t.expect(BattleMode.seconds("Standard", TakeAndHold.battleSeconds)).toBe(15 * 60)
			t.expect(BattleMode.seconds("TakeAndHold", TakeAndHold.battleSeconds)).toBe(25 * 60)
		end)
	end)

	t.describe("Leave and Play again", function()
		t.it("the same battle waits the respawn time; the next battle, or never having left, does not", function()
			t.expect(LobbyRules.playAgainAt(100, 3, 3, 20)).toBe(120)
			t.expect(LobbyRules.playAgainAt(100, 3, 4, 20)).toBe(nil)
			t.expect(LobbyRules.playAgainAt(nil, nil, 3, 20)).toBe(nil)
		end)
	end)

	t.describe("The HUD's loading countdown", function()
		t.it("counts the seconds the unit's own weapon takes", function()
			t.expect(Catalog.reloadSeconds("Line")).toBe(B.weapons.musket.reload)
			t.expect(Catalog.reloadSeconds("Light")).toBe(B.weapons.rifle.reload)
			t.expect(Catalog.reloadSeconds("Light", { musket = "wpn_rifle_long" }))
				.toBe(B.weapons.wpn_rifle_long.reload)
			t.expect(Catalog.reloadSeconds("Cavalry", { pistol = "pist_sea" })).toBe(B.weapons.pist_sea.reload)
		end)
	end)
end
