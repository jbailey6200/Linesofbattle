--!strict
-- What a player has looked at (Lobby/Seen), kept in his profile; and the goal line that names the map's places.

local PackRules = require("../src/shared/Lobby/PackRules")
local Profile = require("../src/shared/Lobby/Profile")
local Seen = require("../src/shared/Lobby/Seen")
local Strings = require("../src/shared/Strings")
local Teach = require("../src/client/UI/Teach")
local TestKit = require("./lib/TestKit")

local MAPS: { [string]: any } = {
	Millfield = require("../src/shared/Maps/Millfield"),
	Rivercross = require("../src/shared/Maps/Rivercross"),
	Ridge = require("../src/shared/Maps/Ridge"),
	Pinewood = require("../src/shared/Maps/Pinewood"),
	FrozenLake = require("../src/shared/Maps/FrozenLake"),
}

return function(t: TestKit.Kit)
	t.describe("Seen", function()
		t.it("a weapon out of a pack is new until he looks at it, also in his next session", function()
			local data = Profile.fresh(0)
			local cards = PackRules.open(data, "pack_foot", function(a: number): number
				return a
			end)
			local id = (cards :: any)[1].id
			t.expect(data.fresh[id]).toBe(true)
			data = Profile.migrate(data, 1)
			t.expect(data.fresh[id]).toBe(true)
			t.expect(Seen.look(data, { id })).toBe(true)
			t.expect(data.fresh[id]).toBe(nil)
			t.expect(data.seen[id]).toBe(nil) -- (only finishes and guides are kept there)
		end)

		t.it("keeps the guides he has been shown, and nothing a client makes up", function()
			local data = Profile.fresh(0)
			t.expect(Seen.look(data, { Seen.GUIDES.packs, "nonsense", 5 :: any })).toBe(true)
			t.expect(Seen.look(data, "nonsense")).toBe(false)
			data = Profile.migrate(data, 1)
			t.expect(data.seen[Seen.GUIDES.packs]).toBe(true)
			t.expect(data.seen.nonsense).toBe(nil)
			local many = {}
			for _ = 1, 500 do
				table.insert(many, "nonsense")
			end
			many[500] = Seen.GUIDES.arms
			t.expect(Seen.look(data, many)).toBe(false) -- (past the most one request may hold)
		end)

		t.it("a version 6 save gets empty ones and loses nothing", function()
			local old: any = Profile.fresh(0)
			old.dataVersion, old.gold = 6, 777
			old.fresh, old.seen, old.campaigns = nil, nil, nil
			local data, ok = Profile.migrate(old, 1)
			t.expect(ok).toBe(true)
			t.expect(data.gold).toBe(777)
			t.expect(next(data.fresh) or next(data.seen) or next(data.campaigns)).toBe(nil)
		end)
	end)

	t.describe("The goal line", function()
		t.it("names each map's own main places", function()
			local function say(map: string): string
				return Teach.holdGoal(MAPS[map].NODES, "Red", Strings.Teach, Strings.format)
			end
			t.expect(say("Millfield")).toBe("You are Red. Take the town square and hold it.")
			t.expect(say("Rivercross")).toBe("You are Red. Take the stone bridge and the broad ford and hold them.")
			for name in MAPS do
				t.expect(string.find(say(name), "the .+ and hold") ~= nil).toBe(true)
			end
		end)
	end)
end
