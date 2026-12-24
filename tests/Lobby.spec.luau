--!strict
-- The field camp (docs/lobby-design.md): the loop, side balance, 5 v 5, Play and Leave, the vote,
-- the simple bots and the camp's parts.
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local Camp = require("../src/shared/Maps/Camp")
local Lobby = require("../src/shared/Config/Lobby")
local LobbyRules = require("../src/shared/Sim/LobbyRules")
local Millfield = require("../src/shared/Maps/Millfield")
local Objectives = require("../src/shared/Sim/Objectives")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local Respawn = require("../src/shared/Sim/Respawn")
local SimpleBots = require("../src/shared/Sim/SimpleBots")
local TakeAndHold = require("../src/shared/Config/TakeAndHold")
local TestKit = require("./lib/TestKit")

local R: any = Lobby
local B = Balance :: any

local function roster(): { any }
	return LobbyRules.roster(Millfield.STARTS :: any, 40, { 1, 1 }, R)
end

local function battle(owned: { [number]: boolean }?): any
	local own = owned or {}
	local isHuman = function(id: number): boolean
		return own[id] == true
	end
	return Battle.new({
		seed = 3,
		balance = B,
		regiments = roster(),
		grid = Millfield.grid(),
		camps = Millfield.CAMPS :: any,
		hold = Objectives.new(Millfield.NODES :: any, TakeAndHold),
		ai = SimpleBots.hook(SimpleBots.new(isHuman)),
		isHuman = isHuman,
	}),
		own
end

return function(t: TestKit.Kit)
	t.describe("Lobby: the loop", function()
		t.it(
			"Camp counts 60 s, then marches out; the battle runs 25:00; back to camp for 60 s, 10 s of result",
			function()
				local loop = LobbyRules.new(100, R)
				t.expect(loop.state).toBe("Camp")
				t.expect(loop.endsAt).toBe(160)
				t.expect(LobbyRules.step(loop, 120, 2, R)).toBe(nil)
				t.expect(LobbyRules.step(loop, 160, 2, R)).toBe("marchOut")
				LobbyRules.marchedOut(loop, 160, TakeAndHold.battleSeconds)
				t.expect(loop.state).toBe("Battle")
				t.expect(loop.endsAt).toBe(160 + 25 * 60)
				t.expect(LobbyRules.step(loop, 9999, 2, R)).toBe(nil) -- the battle ends by its own rules
				LobbyRules.battleOver(loop, 1000, R)
				t.expect(loop.state).toBe("Camp")
				t.expect(loop.endsAt).toBe(1060)
				t.expect(loop.resultsUntil).toBe(1010)
			end
		)

		t.it("there is no Ready cut: the countdown is always 60 s", function()
			local loop = LobbyRules.new(0, R)
			for s = 0, 59 do
				t.expect(LobbyRules.step(loop, s, 8, R)).toBe(nil)
			end
			t.expect(LobbyRules.step(loop, 60, 8, R)).toBe("marchOut")
		end)

		t.it("an empty server waits, and the countdown starts afresh when someone comes", function()
			local loop = LobbyRules.new(0, R)
			t.expect(LobbyRules.step(loop, 30, 0, R)).toBe("changed")
			t.expect(loop.waiting).toBe(true)
			t.expect(LobbyRules.step(loop, 500, 0, R)).toBe(nil)
			t.expect(loop.endsAt).toBe(560)
			t.expect(LobbyRules.step(loop, 900, 1, R)).toBe("changed")
			t.expect(loop.waiting).toBe(false)
			t.expect(loop.endsAt).toBe(960)
			t.expect(LobbyRules.step(loop, 959, 1, R)).toBe(nil)
			t.expect(LobbyRules.step(loop, 960, 1, R)).toBe("marchOut")
		end)
	end)

	t.describe("Lobby: a player's own unit type", function()
		t.it("builds a marching player's regiment as his unit type; bots stay line", function()
			local specs = LobbyRules.roster(
				Millfield.STARTS :: any,
				40,
				{ 1, 1 },
				R,
				{ [1] = "Cavalry", [2] = "Light" },
				30
			)
			local byId = {}
			for _, sp in specs do
				byId[sp.id] = sp
			end
			t.expect(byId[1].role).toBe("Cavalry")
			t.expect(byId[1].strength).toBe(30)
			t.expect(byId[2].role).toBe("Light")
			t.expect(byId[2].strength).toBe(40)
			t.expect(byId[3].role).toBe("Line")
			t.expect(#specs).toBe(2 * R.regimentsPerSide)
		end)

		t.it("a late joiner's fresh regiment is his own unit type, whole, at the side's camp", function()
			local s = battle()
			local r = Battle.regiment(s, 1) :: any
			t.expect(r.role).toBe("Line")
			t.expect(Respawn.fresh(s, r, { role = "Cavalry", strength = 30 })).toBe(true)
			t.expect(r.role).toBe("Cavalry")
			t.expect(r.strength).toBe(30)
			t.expect(Battle.regiment(s, 1)).toBe(r) -- the same table: holders keep holding it
			t.expect(Respawn.fresh(s, r, { role = "Light", strength = 40 })).toBe(true)
			t.expect(r.role).toBe("Light")
			t.expect(r.weapon).toBe("rifle")
			t.expect(r.formation).toBe("Loose")
			for _ = 1, 20 do
				Battle.step(s)
			end
			t.expect(r.strength).toBe(40)
		end)
	end)

	t.describe("Lobby: sides and slots", function()
		t.it("always 5 line regiments a side, ids odd on side 1 and even on side 2", function()
			local specs = roster()
			t.expect(#specs).toBe(10)
			local count = { 0, 0 }
			for _, s in specs do
				count[s.side] += 1
				t.expect(s.role).toBe("Line")
				t.expect(s.id % 2 == 1).toBe(s.side == 1)
			end
			t.expect(count[1]).toBe(5)
			t.expect(count[2]).toBe(5)
		end)

		t.it("the side with fewer players; a tie goes to side 1; full sides take nobody", function()
			t.expect(LobbyRules.sideFor({ 0, 0 }, R)).toBe(1)
			t.expect(LobbyRules.sideFor({ 1, 0 }, R)).toBe(2)
			t.expect(LobbyRules.sideFor({ 2, 3 }, R)).toBe(1)
			t.expect(LobbyRules.sideFor({ 4, 3 }, R)).toBe(2)
			t.expect(LobbyRules.sideFor({ 4, 4 }, R)).toBe(nil)
		end)

		t.it("marching out 8 players gives 4 a side, each a different regiment, a bot left on each side", function()
			local specs = roster()
			local players = { "a", "b", "c", "d", "e", "f", "g", "h", "i" }
			local got = LobbyRules.marchOut(players, specs, R)
			local side, used, n = { 0, 0 }, {}, 0
			for _, id in got do
				n += 1
				t.expect(used[id]).toBe(nil)
				used[id] = true
				side[if id % 2 == 1 then 1 else 2] += 1
			end
			t.expect(n).toBe(8)
			t.expect(got["i"]).toBe(nil) -- a ninth stays in camp
			t.expect(side[1]).toBe(4)
			t.expect(side[2]).toBe(4)
		end)

		t.it("three players: 2 on side 1, 1 on side 2", function()
			local got = LobbyRules.marchOut({ "a", "b", "c" }, roster(), R)
			t.expect(got.a).toBe(1)
			t.expect(got.b).toBe(2)
			t.expect(got.c).toBe(3)
		end)
	end)

	t.describe("Lobby: Play and Leave", function()
		local function owner(set: { [number]: boolean }): (number) -> boolean
			return function(id: number): boolean
				return set[id] == true
			end
		end

		t.it("Play in a battle: the side with fewer players, the lowest bot there", function()
			local loop = LobbyRules.new(0, R)
			LobbyRules.marchedOut(loop, 0, 1500)
			local specs = roster()
			local own = { [1] = true, [3] = true, [2] = true }
			local side = LobbyRules.canPlay(loop, 60, specs, owner(own), false, R)
			t.expect(side).toBe(2)
			t.expect(LobbyRules.botFor(specs, 2, owner(own))).toBe(4)
		end)

		t.it("no Play in the last 2 minutes, out of a battle, twice, or with both sides full", function()
			local loop = LobbyRules.new(0, R)
			local specs = roster()
			local none = owner({})
			local _, why = LobbyRules.canPlay(loop, 10, specs, none, false, R)
			t.expect(why).toBe("notBattle")
			LobbyRules.marchedOut(loop, 0, 1500)
			_, why = LobbyRules.canPlay(loop, 10, specs, none, true, R)
			t.expect(why).toBe("inBattle")
			t.expect((LobbyRules.canPlay(loop, 1500 - 121, specs, none, false, R))).toBe(1)
			_, why = LobbyRules.canPlay(loop, 1500 - 120, specs, none, false, R)
			t.expect(why).toBe("late")
			t.expect(LobbyRules.playOpen(loop, 1500 - 119, R)).toBe(false)
			local full = owner({
				[1] = true,
				[3] = true,
				[5] = true,
				[7] = true,
				[2] = true,
				[4] = true,
				[6] = true,
				[8] = true,
			})
			_, why = LobbyRules.canPlay(loop, 10, specs, full, false, R)
			t.expect(why).toBe("full")
		end)

		t.it("a joiner gets a fresh regiment at his side's camp; one who leaves gives his to a bot", function()
			local s, own = battle()
			for _ = 1, 50 do
				Battle.step(s)
			end
			local r = Battle.regiment(s, 4) :: any
			RegimentSim.kill(r, 1)
			RegimentSim.kill(r, 2)
			r.x, r.z = 0, 0
			t.expect(Respawn.fresh(s, r)).toBe(true)
			own[4] = true
			t.expect(r.strength).toBe(r.startingStrength)
			local nearCamp = false
			for _, c in Millfield.CAMPS[2] do
				if math.abs(r.x - c.x) < 1 and math.abs(r.z - c.z) < 1 then
					nearCamp = true
				end
			end
			t.expect(nearCamp).toBe(true)
			-- His regiment, the bots leave alone.
			r.move = nil
			local x, z = r.x, r.z
			for _ = 1, 30 do
				Battle.step(s)
			end
			t.expect(r.move).toBe(nil)
			t.expect(RegimentSim.distance(x, z, r.x, r.z) < 2).toBe(true)
			-- He leaves: the bot marches it on within a second or two.
			own[4] = nil
			for _ = 1, 20 do
				Battle.step(s)
			end
			t.expect(r.move ~= nil or RegimentSim.distance(x, z, r.x, r.z) > 2).toBe(true)
		end)
	end)

	t.describe("Lobby: the vote", function()
		local choices: any = Lobby.choices

		t.it("one vote each, changeable, only while open, only known choices", function()
			local votes = {}
			t.expect(LobbyRules.vote(votes, "a", 1, choices, true)).toBe(true)
			t.expect(LobbyRules.vote(votes, "a", 2, choices, true)).toBe(true)
			t.expect(LobbyRules.vote(votes, "b", 2, choices, true)).toBe(true)
			t.expect(LobbyRules.vote(votes, "c", 99, choices, true)).toBe(false)
			t.expect(LobbyRules.vote(votes, "c", "1" :: any, choices, true)).toBe(false)
			t.expect(LobbyRules.vote(votes, "c", 1, choices, false)).toBe(false)
			local n = LobbyRules.tally(votes, choices)
			t.expect(n[1]).toBe(0)
			t.expect(n[2]).toBe(2)
		end)

		t.it("the most votes wins; a tie or no votes is drawn among the tied", function()
			t.expect(LobbyRules.winner({ a = 2, b = 2, c = 1 }, choices, function()
				return 1
			end).id).toBe(2)
			t.expect(LobbyRules.winner({ a = 1, b = 2 }, choices, function(n)
				return n
			end).id).toBe(2)
			t.expect(LobbyRules.winner({ a = 1, b = 2 }, choices, function()
				return 1
			end).id).toBe(1)
			t.expect(LobbyRules.winner({}, choices, function()
				return 2
			end).id).toBe(2)
		end)

		t.it("the vote closes at 10 s left, and isn't open while the camp waits for players", function()
			local loop = LobbyRules.new(0, R)
			t.expect(LobbyRules.voteOpen(loop, 49, R.voteClosesAt)).toBe(true)
			t.expect(LobbyRules.voteOpen(loop, 50, R.voteClosesAt)).toBe(false)
			LobbyRules.step(loop, 5, 0, R)
			t.expect(LobbyRules.voteOpen(loop, 5, R.voteClosesAt)).toBe(false)
		end)

		t.it("every choice is a real one: a mode the game has on the map in the build", function()
			for _, c in choices do
				t.expect(c.mode == "TakeAndHold" or c.mode == "Standard").toBe(true)
				t.expect(c.map).toBe(Millfield.NAME)
			end
		end)
	end)

	t.describe("Lobby: simple bots", function()
		t.it("bots march to points their side doesn't hold, spread over them, in line", function()
			local s = battle()
			for _ = 1, 11 do
				Battle.step(s)
			end
			local goals: { [string]: number } = {}
			for _, r in s.regiments do
				t.expect(r.move ~= nil).toBe(true)
				t.expect(r.formation).toBe("Line")
				if r.side == 1 then
					local best, bestD = 0, math.huge
					for _, n in Millfield.NODES do
						local d = RegimentSim.distance(r.move.x, r.move.z, n.x, n.z)
						if d < bestD then
							best, bestD = n.id, d
						end
					end
					t.expect(bestD < 40).toBe(true)
					goals[tostring(best)] = (goals[tostring(best)] or 0) + 1
				end
			end
			local points = 0
			for _ in goals do
				points += 1
			end
			t.expect(points >= 4).toBe(true) -- 5 bots over 5 points: not all to one
		end)

		-- Dec 24: bots close to about 100 studs by man before they stand (BotRange.spec).
		t.it("a bot with an enemy squarely in reach (90 studs) halts and fires", function()
			local s = battle()
			local a, b = Battle.regiment(s, 1) :: any, Battle.regiment(s, 2) :: any
			a.x, a.z, a.facing = 0, -400, 0
			b.x, b.z, b.facing = 0, -310, math.pi
			for _ = 1, 11 do
				Battle.step(s)
			end
			t.expect(a.move).toBe(nil)
			t.expect(b.move).toBe(nil)
			local fired = false
			for _ = 1, 100 do
				Battle.step(s)
				for _, e in s.events do
					if e.kind == "Volley" and (e :: any).regiment == 1 then
						fired = true
					end
				end
			end
			t.expect(fired or a.targetId == 2).toBe(true)
			t.expect(a.charge).toBe(nil)
		end)

		t.it("a regiment's kills are counted for the camp's result", function()
			local s = battle()
			local a, b = Battle.regiment(s, 1) :: any, Battle.regiment(s, 2) :: any
			a.x, a.z, a.facing = 0, -400, 0
			b.x, b.z, b.facing = 0, -300, math.pi
			for _ = 1, 300 do
				Battle.step(s)
			end
			t.expect((s.kills[1] or 0) + (s.kills[2] or 0)).toBeGreaterThan(0)
		end)
	end)

	t.describe("Lobby: the camp", function()
		t.it("has every piece the design names, and stays under 600 parts", function()
			local names: { [string]: boolean } = {}
			local n = 0
			for _, list in Camp.groups() do
				for _, p in list do
					names[p.name] = true
					n += 1
				end
			end
			for _, want in
				{
					"MapTable",
					"YourTent",
					"SoldierStand",
					"Quartermaster",
					"PayChest",
					"BattleBoard",
					"KillsBoard",
					"Gate",
					"Embers",
				}
			do
				t.expect(names[want]).toBe(true)
			end
			t.expect(n).toBeLessThan(600)
		end)

		t.it("shows your tent on the left and the shop on the right as players arrive, facing the big tent", function()
			local x: { [string]: number } = {}
			for _, list in Camp.groups() do
				for _, p in list do
					x[p.name] = p.at[1] - Camp.X
				end
			end
			-- Looking along +z, left is +x.
			t.expect(x.YourTent > 0 and x.BattleBoard > 0 and x.PayChest > 0).toBe(true)
			t.expect(x.Quartermaster < 0 and x.KillsBoard < 0).toBe(true)
		end)

		t.it("has its people on their feet inside the clearing, two of them in the player's own look", function()
			local mine = 0
			for _, p in Camp.people() do
				t.expect(RegimentSim.distance(p.x, p.z, Camp.X, Camp.Z) < 60).toBe(true)
				mine += if p.mine then 1 else 0
			end
			t.expect(mine).toBe(2)
		end)

		t.it("stands far off the battlefield, and players arrive round the fire", function()
			t.expect(Camp.X - Camp.HALF > Millfield.HALF * 4).toBe(true)
			for _, sp in Camp.spawns() do
				local d = RegimentSim.distance(sp.x, sp.z, Camp.X, Camp.Z)
				t.expect(d > 8 and d < 25).toBe(true)
			end
		end)
	end)
end
