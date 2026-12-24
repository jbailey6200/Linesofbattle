--!strict
local ContextBar = require("../src/client/Input/ContextBar")
local HitTest = require("../src/shared/Net/HitTest")
local SnapshotCodec = require("../src/shared/Net/SnapshotCodec")
local Strings = require("../src/shared/Strings")
local TestKit = require("./lib/TestKit")

local function view(extra: { [string]: any }?): ContextBar.View
	local v: { [string]: any } = {
		role = "Line",
		formation = "Line",
		holdFire = false,
		following = false,
		holdFacing = false,
		chargeArmed = false,
		waypointArmed = false,
		canOrder = true,
	}
	for k, x in extra or {} do
		v[k] = x
	end
	return v :: any
end

local function byId(list: { ContextBar.Button }, id: string): ContextBar.Button
	for _, b in list do
		if b.id == id then
			return b
		end
	end
	error(id)
end

local function pose(x: number, z: number, facing: number, formation: string?): any
	return {
		x = x,
		z = z,
		facing = facing,
		strength = 80,
		formation = table.find(SnapshotCodec.FORMATIONS, formation or "Line"),
	}
end

return function(t: TestKit.Kit)
	t.describe("Context bar (9.2)", function()
		t.it("shows the 8 buttons in order, every label from Strings", function()
			local list = ContextBar.buttons(view(), Strings)
			t.expect(#list).toBe(9)
			for i, b in list do
				t.expect(b.id).toBe(ContextBar.ORDER[i])
				t.expect(type(b.label) == "string" and #b.label > 0).toBe(true)
			end
		end)

		t.it("flips Hold fire to Fire at will, and arms Charge and + Waypoint", function()
			local held = byId(ContextBar.buttons(view({ holdFire = true }), Strings), "HoldFire")
			t.expect(held.label).toBe(Strings.Orders.FireAtWill)
			t.expect(held.arg).toBe(false)
			local armed = byId(ContextBar.buttons(view({ chargeArmed = true }), Strings), "Charge")
			t.expect(armed.on).toBe(true)
			t.expect(armed.label).toBe(Strings.Orders.ChargePick)
		end)

		t.it("turns foot from line to square and back, horse from line to wedge, guns limber and unlimber", function()
			t.expect(ContextBar.nextFormation("Line", "Line")).toBe("Square")
			t.expect(ContextBar.nextFormation("Line", "Square")).toBe("Line")
			t.expect(ContextBar.nextFormation("Cavalry", "Wedge")).toBe("Line")
			t.expect(ContextBar.nextFormation("Artillery", "Limbered")).toBe("Unlimbered")
			local guns = ContextBar.buttons(view({ role = "Artillery" }), Strings)
			t.expect(byId(guns, "Round").on).toBe(true)
			t.expect(byId(guns, "Canister").enabled).toBe(true)
			t.expect(byId(guns, "Formation").enabled).toBe(true)
			local broken = ContextBar.buttons(view({ canOrder = false }), Strings)
			t.expect(byId(broken, "Halt").enabled).toBe(false)
		end)
	end)

	t.describe("Hit test (9.2)", function()
		local roster = { { id = 1, side = 1, slots = 82 }, { id = 2, side = 2, slots = 82 } }
		t.it("hits the own regiment on its body and just past its edge, not 10 studs off", function()
			local poses = { [1] = pose(0, 0, 0), [2] = pose(0, 200, math.pi) }
			t.expect(HitTest.at(poses, roster, 1, 0, -2).kind).toBe("own") -- inside the ranks
			t.expect(HitTest.at(poses, roster, 1, 0, 2).kind).toBe("own") -- the margin in front
			t.expect(HitTest.at(poses, roster, 1, 0, 12).kind).toBe("ground")
			t.expect(HitTest.at(poses, roster, 1, 0, 198).regimentId).toBe(2)
		end)

		t.it("turns with the regiment's facing", function()
			local poses = { [1] = pose(0, 0, math.pi / 2) } -- facing +x: its ranks run along z
			t.expect(HitTest.at(poses, roster, 1, -2, 40).kind).toBe("own")
			t.expect(HitTest.at(poses, roster, 1, 40, 0).kind).toBe("ground")
		end)
	end)
end
