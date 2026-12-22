--!strict
local InputMachine = require("../src/client/Input/InputMachine")
local TestKit = require("./lib/TestKit")

local OWN = { kind = "own", regimentId = 1 } :: InputMachine.Hit
local ENEMY = { kind = "enemy", regimentId = 9 } :: InputMachine.Hit
local GROUND = { kind = "ground" } :: InputMachine.Hit

local function kinds(intents: { any }): string
	local out = {}
	for _, i in intents do
		table.insert(out, if i.kind == "Order" then "Order:" .. i.order.kind else i.kind)
	end
	return table.concat(out, ",")
end

return function(t: TestKit.Kit)
	t.describe("InputMachine (9.2)", function()
		t.it("drag from own regiment past 12 px sends one Move on release, facing the drag", function()
			local m = InputMachine.new(1)
			InputMachine.setRegimentPosition(m, { x = 0, z = 0 })
			t.expect(kinds(InputMachine.pointerDown(m, { x = 100, y = 100 }, { x = 0, z = 0 }, OWN, 0))).toBe("")
			t.expect(kinds(InputMachine.pointerMove(m, { x = 105, y = 104 }, { x = 1, z = 1 }))).toBe("")
			t.expect(m.state).toBe("PendingDrag")
			t.expect(kinds(InputMachine.pointerMove(m, { x = 140, y = 100 }, { x = 40, z = 40 }))).toBe("Ghost")
			local out = InputMachine.pointerUp(m, { x = 40, z = 40 }, GROUND, false, 1)
			t.expect(kinds(out)).toBe("GhostClear,Order:Move")
			local order = (out[2] :: any).order
			t.expect(order.x).toBe(40)
			t.expect(order.facing).toBeNear(math.pi / 4, 1e-9)
			t.expect(order.append).toBe(false)
			t.expect(m.state).toBe("Idle")
		end)

		t.it("a tap on own regiment selects it; then a tap on an enemy assigns the target", function()
			local m = InputMachine.new(1)
			InputMachine.pointerDown(m, { x = 0, y = 0 }, { x = 0, z = 0 }, OWN, 0)
			t.expect(kinds(InputMachine.pointerUp(m, { x = 0, z = 0 }, OWN, false, 0.1))).toBe("Select")
			InputMachine.pointerDown(m, { x = 50, y = 0 }, { x = 50, z = 0 }, ENEMY, 1)
			local out = InputMachine.pointerUp(m, { x = 50, z = 0 }, ENEMY, false, 1.1)
			t.expect(kinds(out)).toBe("Order:Target")
			t.expect((out[1] :: any).order.targetId).toBe(9)
		end)

		t.it("a press elsewhere hands the pointer to the camera, and gives it back on release", function()
			local m = InputMachine.new(1)
			t.expect(kinds(InputMachine.pointerDown(m, { x = 0, y = 0 }, { x = 0, z = 0 }, GROUND, 0))).toBe("Camera")
			InputMachine.pointerMove(m, { x = 300, y = 0 }, { x = 30, z = 0 })
			t.expect(kinds(InputMachine.pointerUp(m, { x = 30, z = 0 }, GROUND, false, 1))).toBe("Camera")
			t.expect(m.state).toBe("Idle")
		end)

		t.it(
			"Charge arms, and the next enemy tap is the charge target; pressing Charge twice charges the nearest",
			function()
				local m = InputMachine.new(1)
				t.expect(kinds(InputMachine.button(m, "Charge", nil, 0))).toBe("")
				InputMachine.pointerDown(m, { x = 0, y = 0 }, { x = 0, z = 0 }, ENEMY, 1)
				local out = InputMachine.pointerUp(m, { x = 0, z = 0 }, ENEMY, false, 1.1)
				t.expect(kinds(out)).toBe("Order:Charge")
				t.expect((out[1] :: any).order.targetId).toBe(9)
				InputMachine.button(m, "Charge", nil, 2)
				local again = InputMachine.button(m, "Charge", nil, 3)
				t.expect(kinds(again)).toBe("Order:Charge")
				t.expect((again[1] :: any).order.targetId).toBe(nil)
			end
		)

		t.it("Shift or the waypoint button always appends (the server keeps 3; a 4th never wipes the route)", function()
			local m = InputMachine.new(1)
			local appends = {}
			for i = 1, 5 do
				InputMachine.pointerDown(m, { x = 0, y = 0 }, { x = 0, z = 0 }, OWN, i)
				InputMachine.pointerMove(m, { x = 50, y = 0 }, { x = i * 10, z = 0 })
				local out = InputMachine.pointerUp(m, { x = i * 10, z = 0 }, GROUND, true, i + 0.5)
				table.insert(appends, (out[2] :: any).order.append)
			end
			t.expect(appends).toEqual({ true, true, true, true, true })
			InputMachine.button(m, "Waypoint", nil, 10)
			t.expect(m.waypointArmed).toBe(true)
		end)

		t.it("drops taps within 150 ms of the last one", function()
			local m = InputMachine.new(1)
			t.expect(#InputMachine.button(m, "FireNow", nil, 1)).toBe(1)
			t.expect(#InputMachine.button(m, "FireNow", nil, 1.1)).toBe(0)
			t.expect(#InputMachine.button(m, "FireNow", nil, 1.2)).toBe(1)
		end)

		t.it("maps the context buttons to orders", function()
			local m = InputMachine.new(1)
			local function first(name: string, arg: any?, at: number): any
				return (InputMachine.button(m, name, arg, at)[1] :: any).order
			end
			t.expect(first("HoldFire", true, 1).holdFire).toBe(true)
			t.expect(first("Halt", nil, 2).kind).toBe("Halt")
			t.expect(first("Formation", "Column", 3).formation).toBe("Column")
			t.expect(first("HoldFacing", true, 4).on).toBe(true)
			t.expect(InputMachine.KEYS.F).toBe("FireNow")
		end)
		t.it("when selected, a press on the ground places the line there; a drag turns its front", function()
			local m = InputMachine.new(1)
			m.selected = 1
			InputMachine.setRegimentPosition(m, { x = 0, z = 0 }, 0)
			-- A tap keeps the regiment's facing.
			InputMachine.pointerDown(m, { x = 0, y = 0 }, { x = 10, z = 40 }, GROUND, 1)
			local out = InputMachine.pointerUp(m, { x = 10, z = 40 }, GROUND, false, 1.1)
			local order = (out[2] :: any).order
			t.expect(order.kind).toBe("Move")
			t.expect(order.x).toBe(10)
			t.expect(order.z).toBe(40)
			t.expect(order.facing).toBe(0)
			t.expect(m.state).toBe("Selected")
			-- A drag to the east faces the line east, still centred where it was pressed.
			InputMachine.pointerDown(m, { x = 0, y = 0 }, { x = 10, z = 40 }, GROUND, 2)
			local ghost = InputMachine.pointerMove(m, { x = 60, y = 0 }, { x = 30, z = 40 })
			t.expect((ghost[1] :: any).place).toBe(true)
			out = InputMachine.pointerUp(m, { x = 30, z = 40 }, GROUND, false, 2.2)
			order = (out[2] :: any).order
			t.expect(order.x).toBe(10)
			t.expect(order.facing).toBeNear(math.pi / 2, 1e-6)
		end)
	end)
end
