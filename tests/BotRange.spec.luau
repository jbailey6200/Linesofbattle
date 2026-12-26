--!strict
-- Dec 24 (Jeremy): "the enemy was shooting and it was trying to enfilade but it was too far away
-- from me to hit anything". A bot closes to about 100 studs by man, facing its enemy, and only
-- opens fire once half its firing men can reach it; a player's own regiment keeps its range.
local AIPlanner = require("../src/shared/Sim/AIPlanner")
local Battle = require("../src/shared/Sim/Battle")
local Fire = require("../src/shared/Sim/Fire")
local Fixtures = require("./lib/Fixtures")
local Lobby = require("../src/shared/Config/Lobby")
local LobbyRules = require("../src/shared/Sim/LobbyRules")
local Millfield = require("../src/shared/Maps/Millfield")
local Objectives = require("../src/shared/Sim/Objectives")
local StatTiers = require("../src/shared/Config/StatTiers")
local TakeAndHold = require("../src/shared/Config/TakeAndHold")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local SimpleBots = require("../src/shared/Sim/SimpleBots")
local Targeting = require("../src/shared/Sim/Targeting")
local TestKit = require("./lib/TestKit")

local B = Fixtures.realBalance

-- A 40-man line with an enemy line off on its right flank, ~150 studs off by man, holding fire.
local function flank(human: boolean): any
	local s = Battle.new({
		seed = 1,
		balance = B,
		regiments = {
			{ id = 1, side = 1, strength = 40, x = 0, z = 0, facing = 0 },
			{ id = 2, side = 2, strength = 40, x = 200, z = 10, facing = -math.pi / 2 },
		},
		ai = SimpleBots.hook(SimpleBots.new(function(id: number): boolean
			return human and id == 1
		end)),
	} :: any)
	s.regiments[2].holdFire = true
	return s
end

-- Steps `seconds`; returns each volley of regiment 1 as { reach, share, time }.
local function run(s: any, seconds: number): { { reach: number, share: number, time: number } }
	local out = {}
	for _ = 1, math.floor(seconds / B.tickSeconds) do
		for _, e in Battle.step(s) do
			if e.kind == "Volley" and (e :: any).from == 1 then
				local r1, r2 = s.regiments[1], s.regiments[2]
				table.insert(
					out,
					{ reach = Targeting.reach(r1, r2), share = Fire.reachShare(s, r1, r2), time = s.time }
				)
			end
		end
	end
	return out
end

return function(t: TestKit.Kit)
	t.describe("Bots fire from in reach (Dec 24)", function()
		t.it("reach share: a line squarely opposite at 100 studs all reach; an enemy far off the flank none", function()
			local s = Battle.new({
				seed = 1,
				balance = B,
				regiments = {
					{ id = 1, side = 1, strength = 40, x = 0, z = 0, facing = 0 },
					{ id = 2, side = 2, strength = 40, x = 0, z = 100, facing = math.pi },
					{ id = 3, side = 2, strength = 40, x = 200, z = 10, facing = -math.pi / 2 },
				},
			} :: any)
			t.expect(Fire.reachShare(s, s.regiments[1], s.regiments[2])).toBe(1)
			t.expect(Fire.reachShare(s, s.regiments[1], s.regiments[3])).toBe(0)
		end)

		t.it("a bot off on a flank closes in, faces it, and fires only once half its men reach", function()
			local s = flank(false)
			local volleys = run(s, 60)
			t.expect(#volleys > 0).toBe(true)
			for _, v in volleys do
				t.expect(v.share >= 0.5).toBe(true)
				t.expect(v.reach <= SimpleBots.CLOSE + 10).toBe(true)
			end
			t.expect(s.regiments[1].cautiousFire).toBe(true)
		end)

		t.it("a player's own regiment keeps its range: it fires from where it stands", function()
			local s = flank(true)
			local volleys = run(s, 10)
			t.expect(#volleys > 0).toBe(true)
			t.expect(volleys[1].reach > SimpleBots.CLOSE + 20).toBe(true)
			t.expect(s.regiments[1].x).toBe(0) -- nobody moved it
			t.expect(s.regiments[1].cautiousFire).toBe(nil)
		end)

		t.it("a bot just marched turns at once on an enemy close behind it; a player's front holds for 10 s", function()
			for _, human in { false, true } do
				local s = Battle.new({
					seed = 1,
					balance = B,
					regiments = {
						{ id = 1, side = 1, strength = 40, x = 0, z = 0, facing = 0 },
						{ id = 2, side = 2, strength = 40, x = 0, z = -60, facing = 0 },
					},
					ai = SimpleBots.hook(SimpleBots.new(function(id: number): boolean
						return human or id == 2
					end)),
				} :: any)
				s.regiments[2].holdFire = true
				s.regiments[1].lastFacingOrderAt = 0 -- its march's facing, ordered this moment
				local volleys = run(s, 20)
				t.expect(#volleys > 0).toBe(true)
				t.expect(volleys[1].time < 10).toBe(not human)
			end
		end)

		-- Studio, Dec 24: two bot pairs stood 100-118 studs apart for minutes without firing (a bot
		-- halted for its nearest enemy while its sticky target was out of range). Bots only: no bot
		-- stands loaded, with a target, for over 10 s without firing or moving, in either mode.
		for _, mode in { "TakeAndHold", "Standard" } do
			t.it(`{mode}: no bot stands loaded with a target over 10 s without firing or moving`, function()
				local isHuman = function(_: number): boolean
					return false
				end
				local s = Battle.new({
					seed = 1,
					balance = B,
					regiments = LobbyRules.roster(Millfield.STARTS :: any, 40, { 1, 1 }, Lobby :: any),
					grid = Millfield.grid(),
					camps = Millfield.CAMPS :: any,
					hold = if mode == "TakeAndHold" then Objectives.new(Millfield.NODES :: any, TakeAndHold) else nil,
					ai = SimpleBots.hook(SimpleBots.new(isHuman)),
					isHuman = isHuman,
				} :: any)
				local since: { [number]: number } = {}
				local worst, fights = 0, 0
				for _ = 1, math.floor(200 / B.tickSeconds) do
					Battle.step(s)
					for _, r in s.regiments do
						local busy = r.reload > 0
							or r.move ~= nil
							or r.targetId == nil
							or not RegimentSim.isAlive(r)
							or r.goneAt ~= nil
							or r.moraleState == "Broken"
							or r.moraleState == "Spent"
							or s.inMelee[r.id] ~= nil
							or r.charge ~= nil
						if busy then
							since[r.id] = s.time
						end
						worst = math.max(worst, s.time - (since[r.id] or 0))
						if r.reload > 0 then
							fights += 1
						end
					end
				end
				t.expect(fights > 0).toBe(true) -- they did meet and fire
				t.expect(worst <= 10).toBe(true)
			end)
		end

		-- The AI generals' foot (Take and Hold's HoldPlanner, Standard): the same rule.
		local function aiArmy(): { any }
			local out = {}
			local R = TakeAndHold.roster
			for side = 1, 2 do
				local lineUp = TakeAndHold.lineUp((Millfield.STARTS :: any)[side], R.foot, R.horse, R.light)
				for k = 1, R.foot + R.horse do
					local at = lineUp[k]
					table.insert(out, {
						id = (k - 1) * 2 + side,
						side = side,
						role = at.role,
						strength = if k > R.foot then 30 else 40,
						x = at.x,
						z = at.z,
						facing = at.facing,
					})
				end
			end
			return out
		end
		for _, mode in { "TakeAndHold", "Standard" } do
			t.it(`AI {mode}: no foot stands loaded with a target over 10 s without firing or moving`, function()
				local s = Battle.new({
					seed = 1,
					balance = B,
					regiments = aiArmy(),
					statTiers = StatTiers,
					grid = Millfield.grid(),
					obstacles = Millfield.obstacles(),
					camps = Millfield.CAMPS :: any,
					hold = if mode == "TakeAndHold" then Objectives.new(Millfield.NODES :: any, TakeAndHold) else nil,
					ai = AIPlanner.hook({ AIPlanner.new(1, 1), AIPlanner.new(2, 1) }),
				} :: any)
				local since: { [number]: number } = {}
				local worst, fired = 0, 0
				for _ = 1, math.floor(200 / B.tickSeconds) do
					for _, e in Battle.step(s) do
						if e.kind == "Volley" then
							fired += 1
						end
					end
					for _, r in s.regiments do
						local busy = r.role == "Cavalry"
							or r.role == "Artillery"
							or r.reload > 0
							or r.move ~= nil
							or r.targetId == nil
							or not RegimentSim.isAlive(r)
							or r.goneAt ~= nil
							or r.moraleState == "Broken"
							or r.moraleState == "Spent"
							or s.inMelee[r.id] ~= nil
							or r.charge ~= nil
						if busy then
							since[r.id] = s.time
						end
						worst = math.max(worst, s.time - (since[r.id] or 0))
					end
				end
				t.expect(fired > 0).toBe(true)
				t.expect(worst <= 10).toBe(true)
			end)
		end

		t.it("AI foot off on a flank steps in and fires only once half its men can reach", function()
			local s = Battle.new({
				seed = 1,
				balance = B,
				regiments = {
					{ id = 1, side = 1, strength = 40, x = 0, z = 0, facing = 0 },
					{ id = 2, side = 2, strength = 40, x = 200, z = 10, facing = -math.pi / 2 },
				},
				ai = AIPlanner.hook({ AIPlanner.new(1, 1) }),
			} :: any)
			s.regiments[2].holdFire = true
			local volleys = run(s, 60)
			t.expect(#volleys > 0).toBe(true)
			for _, v in volleys do
				t.expect(v.share >= 0.5 or v.reach <= Fire.CLOSE_ANYWAY).toBe(true)
			end
		end)

		t.it("a sticky target out of effective range gives way to one in the arc within it", function()
			local s = Battle.new({
				seed = 1,
				balance = B,
				regiments = {
					{ id = 1, side = 1, strength = 40, x = 0, z = 0, facing = 0 },
					{ id = 2, side = 2, strength = 40, x = 0, z = 190, facing = math.pi },
					{ id = 3, side = 2, strength = 40, x = 30, z = 100, facing = math.pi },
				},
			} :: any)
			s.regiments[1].targetId = 2
			s.regiments[2].holdFire = true
			s.regiments[3].holdFire = true
			Battle.step(s)
			t.expect(s.regiments[1].targetId).toBe(3)
		end)
	end)
end
