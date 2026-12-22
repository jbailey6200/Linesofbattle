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
		t.it("when selected, a short press moves the line there as it stands; a drag lays out a new front", function()
			local m = InputMachine.new(1)
			m.selected = 1
			InputMachine.setRegimentPosition(m, { x = 0, z = 0 }, 0, 80, 5)
			InputMachine.pointerDown(m, { x = 0, y = 0 }, { x = 10, z = 40 }, GROUND, 1)
			local out = InputMachine.pointerUp(m, { x = 10, z = 40 }, GROUND, false, 1.1)
			local order = (out[2] :: any).order
			t.expect(order.kind).toBe("Move")
			t.expect(order.x).toBe(10)
			t.expect(order.z).toBe(40)
			t.expect(order.facing).toBe(0)
			t.expect(order.files).toBe(nil)
			-- Drag 100 studs along -x (screen left to right for a camera looking along +z): 21 files,
			-- front centred on the drag, facing +z, away from that camera.
			InputMachine.pointerDown(m, { x = 0, y = 0 }, { x = 0, z = 40 }, GROUND, 2)
			local ghost = InputMachine.pointerMove(m, { x = 80, y = 0 }, { x = -100, z = 40 })
			t.expect((ghost[1] :: any).files).toBe(21)
			out = InputMachine.pointerUp(m, { x = -100, z = 40 }, GROUND, false, 2.2)
			order = (out[2] :: any).order
			t.expect(order.files).toBe(21)
			t.expect(order.x).toBeNear(-50, 1e-6)
			t.expect(order.z).toBeNear(40, 1e-6)
			t.expect(order.facing).toBeNear(0, 1e-6)
		end)

		t.it(
			"item 10: the wheel during a drag opens the spacing; the order carries it, a plain click doesn't",
			function()
				local m = InputMachine.new(1)
				m.selected = 1
				InputMachine.setRegimentPosition(m, { x = 0, z = 0 }, 0, 80, 5, 1)
				InputMachine.pointerDown(m, { x = 0, y = 0 }, { x = 0, z = 40 }, GROUND, 1)
				local ghost = InputMachine.pointerMove(m, { x = 80, y = 0 }, { x = -100, z = 40 })
				t.expect((ghost[1] :: any).files).toBe(21)
				-- Four notches open: 2x. The same 100-stud front now holds 11 files, deeper.
				for _ = 1, 4 do
					ghost = InputMachine.open(m, 1)
				end
				t.expect((ghost[1] :: any).kind).toBe("Ghost")
				t.expect((ghost[1] :: any).open).toBe(2)
				t.expect((ghost[1] :: any).files).toBe(11)
				t.expect((ghost[1] :: any).facing).toBeNear(0, 1e-6) -- opening doesn't turn the line
				for _ = 1, 20 do
					InputMachine.open(m, 1)
				end
				t.expect(m.open).toBe(InputMachine.MAX_OPEN)
				local out = InputMachine.pointerUp(m, { x = -100, z = 40 }, GROUND, false, 2)
				local order = (out[2] :: any).order
				t.expect(order.spacing).toBe(InputMachine.MAX_OPEN)
				-- A plain click afterwards: no spacing sent, the regiment keeps its own.
				InputMachine.pointerDown(m, { x = 0, y = 0 }, { x = 10, z = 40 }, GROUND, 3)
				out = InputMachine.pointerUp(m, { x = 10, z = 40 }, GROUND, false, 3.1)
				t.expect((out[2] :: any).order.spacing).toBe(nil)
				-- Out of a drag the wheel does nothing (it zooms the camera as usual).
				t.expect(#InputMachine.open(m, 1)).toBe(0)
			end
		)

		t.it("item 10: on a phone, + and - while Position is lit pick the spacing for the next drag", function()
			local m = InputMachine.new(1)
			m.selected = 1
			InputMachine.setRegimentPosition(m, { x = 0, z = 0 }, 0, 80, 5, 1)
			t.expect(#InputMachine.open(m, 1)).toBe(0) -- not lit: nothing
			InputMachine.togglePosition(m)
			local out = InputMachine.open(m, 1)
			t.expect((out[1] :: any).kind).toBe("Open")
			t.expect((out[1] :: any).open).toBe(1.25)
			InputMachine.setRegimentPosition(m, { x = 0, z = 0 }, 0, 80, 5, 1) -- kept while lit
			t.expect(m.open).toBe(1.25)
			InputMachine.open(m, -1)
			InputMachine.open(m, -1)
			t.expect(m.open).toBe(1) -- never below normal
		end)

		t.it("touch: a finger on the ground turns the camera and draws nothing until Position is armed", function()
			local m = InputMachine.new(1)
			m.selected = 1
			InputMachine.setRegimentPosition(m, { x = 0, z = 0 }, 0, 80, 5)
			local out = InputMachine.pointerDown(m, { x = 0, y = 0 }, { x = 0, z = 40 }, GROUND, 1, true)
			t.expect(#out).toBe(1)
			t.expect((out[1] :: any).kind).toBe("Camera")
			InputMachine.pointerMove(m, { x = 90, y = 0 }, { x = -60, z = 40 })
			out = InputMachine.pointerUp(m, { x = -60, z = 40 }, GROUND, false, 1.5)
			for _, i in out do
				t.expect((i :: any).kind ~= "Order").toBe(true)
			end
			-- The mouse is unchanged: the same press with a mouse is a Placing press.
			out = InputMachine.pointerDown(m, { x = 0, y = 0 }, { x = 0, z = 40 }, GROUND, 2, false)
			t.expect((out[1] :: any).kind).toBe("Ghost")
		end)

		t.it("touch: Position arms; the next drag lays out the line, release orders and disarms", function()
			local m = InputMachine.new(1)
			m.selected = 1
			InputMachine.setRegimentPosition(m, { x = 0, z = 0 }, 0, 80, 5)
			local out = InputMachine.togglePosition(m)
			t.expect((out[1] :: any).kind).toBe("Armed")
			t.expect((out[1] :: any).active).toBe(true)
			out = InputMachine.pointerDown(m, { x = 0, y = 0 }, { x = 0, z = 40 }, GROUND, 1, true)
			t.expect((out[1] :: any).kind).toBe("Ghost")
			local ghost = InputMachine.pointerMove(m, { x = 80, y = 0 }, { x = -100, z = 40 })
			t.expect((ghost[1] :: any).files).toBe(21)
			out = InputMachine.pointerUp(m, { x = -100, z = 40 }, GROUND, false, 1.5)
			local order, disarmed = nil, false
			for _, i in out do
				if (i :: any).kind == "Order" then
					order = (i :: any).order
				elseif (i :: any).kind == "Armed" and (i :: any).active == false then
					disarmed = true
				end
			end
			t.expect(order.files).toBe(21)
			t.expect(disarmed).toBe(true)
			t.expect(m.positionArmed).toBe(false)
			-- Disarmed again: the next finger turns the camera.
			out = InputMachine.pointerDown(m, { x = 0, y = 0 }, { x = 0, z = 40 }, GROUND, 2, true)
			t.expect((out[1] :: any).kind).toBe("Camera")
		end)

		t.it("with hold it stays armed after a drag, so the line can be drawn again; the mouse too", function()
			local m = InputMachine.new(1)
			m.selected = 1
			InputMachine.setRegimentPosition(m, { x = 0, z = 0 }, 0, 80, 5)
			m.hold = true
			InputMachine.togglePosition(m, true)
			for k = 1, 2 do
				local own = { kind = "own", regimentId = 1 } :: any
				InputMachine.pointerDown(m, { x = 0, y = 0 }, { x = 0, z = 40 }, own, k * 2, false)
				t.expect(m.state).toBe("Placing")
				InputMachine.pointerMove(m, { x = 80, y = 0 }, { x = -100, z = 40 })
				local out = InputMachine.pointerUp(m, { x = -100, z = 40 }, GROUND, false, k * 2 + 1)
				local orders = 0
				for _, i in out do
					orders += if (i :: any).kind == "Order" then 1 else 0
				end
				t.expect(orders).toBe(1)
				t.expect(m.positionArmed).toBe(true)
			end
		end)

		t.it("touch: a tap while armed places the line as it stands; Position again cancels mid-drag", function()
			local m = InputMachine.new(1)
			m.selected = 1
			InputMachine.setRegimentPosition(m, { x = 0, z = 0 }, 0.5, 80, 5)
			InputMachine.togglePosition(m)
			InputMachine.pointerDown(m, { x = 0, y = 0 }, { x = 10, z = 30 }, GROUND, 1, true)
			local out = InputMachine.pointerUp(m, { x = 10, z = 30 }, GROUND, false, 1.2)
			local order = nil
			for _, i in out do
				if (i :: any).kind == "Order" then
					order = (i :: any).order
				end
			end
			t.expect(order.x).toBe(10)
			t.expect(order.facing).toBeNear(0.5, 1e-6)
			t.expect(order.files).toBe(nil)
			-- Arm, press, then cancel with the button: the ghost clears and nothing is sent on release.
			InputMachine.togglePosition(m)
			InputMachine.pointerDown(m, { x = 0, y = 0 }, { x = 0, z = 40 }, GROUND, 3, true)
			out = InputMachine.togglePosition(m)
			t.expect((out[1] :: any).kind).toBe("GhostClear")
			t.expect(m.positionArmed).toBe(false)
			out = InputMachine.pointerUp(m, { x = 0, z = 40 }, GROUND, false, 3.5)
			for _, i in out do
				t.expect((i :: any).kind ~= "Order").toBe(true)
			end
		end)

		t.it("B5: near the horizon a drag shorter than a file on the ground keeps a steady facing", function()
			local m = InputMachine.new(1)
			m.selected = 1
			InputMachine.setRegimentPosition(m, { x = 0, z = 0 }, 0, 80, 5)
			InputMachine.pointerDown(m, { x = 0, y = 0 }, { x = 0, z = 200 }, GROUND, 1)
			-- Past the pixel threshold but only 2 studs on the ground, pointing backward: no spin.
			local ghost = InputMachine.pointerMove(m, { x = 20, y = 0 }, { x = 0, z = 202 })
			t.expect((ghost[1] :: any).facing).toBeNear(0, 1e-6)
			-- A real drag sets the facing; a jitter back to near the press keeps it.
			ghost = InputMachine.pointerMove(m, { x = 80, y = 0 }, { x = 30, z = 200 })
			local set = (ghost[1] :: any).facing
			ghost = InputMachine.pointerMove(m, { x = 22, y = 0 }, { x = 1, z = 199 })
			t.expect((ghost[1] :: any).facing).toBeNear(set, 1e-6)
		end)

		t.it("front: files from the drag length, clamped to 2 .. a double line, anchored at the press", function()
			local a = { x = 0, z = 0 }
			-- 80 men: 40 files widest (2 ranks), 27 files is 3 ranks, 20 is 4, 2 files narrowest.
			t.expect(InputMachine.front(a, { x = 500, z = 0 }, 80, 5).files).toBe(40)
			t.expect(InputMachine.front(a, { x = 130, z = 0 }, 80, 5).files).toBe(27)
			t.expect(InputMachine.front(a, { x = 95, z = 0 }, 80, 5).files).toBe(20)
			t.expect(InputMachine.front(a, { x = 1, z = 0 }, 80, 5).files).toBe(2)
			-- Past the widest it stays anchored at the press: centre is half of 39 × 5 from a.
			t.expect(InputMachine.front(a, { x = 500, z = 0 }, 80, 5).x).toBeNear(97.5, 1e-6)
			-- 57 men: widest 29; 5 men: widest 3.
			t.expect(InputMachine.front(a, { x = 500, z = 0 }, 57, 5).files).toBe(29)
			t.expect(InputMachine.front(a, { x = 500, z = 0 }, 5, 5).files).toBe(3)
		end)

		t.it("front: dragging the other way faces the other way", function()
			local towardMinusX = InputMachine.front({ x = 0, z = 0 }, { x = -50, z = 0 }, 80, 5)
			local towardPlusX = InputMachine.front({ x = 0, z = 0 }, { x = 50, z = 0 }, 80, 5)
			t.expect(towardMinusX.facing).toBeNear(0, 1e-6) -- +z
			t.expect(math.abs(towardPlusX.facing)).toBeNear(math.pi, 1e-6) -- -z
		end)
		t.it("front: a drag to the screen's right faces away from the camera at any camera yaw", function()
			for _, deg in { 0, 90, 180, 270, 37 } do
				local yaw = math.rad(deg)
				-- A Roblox camera looking along (sin yaw, cos yaw) has its screen-right along
				-- (-cos yaw, sin yaw) (looking +Z, screen right is -X), checked in Studio.
				local fx, fz = math.sin(yaw), math.cos(yaw)
				local rx, rz = -math.cos(yaw), math.sin(yaw)
				local a = { x = 10, z = 20 }
				local b = { x = 10 + rx * 60, z = 20 + rz * 60 }
				local away = InputMachine.front(a, b, 80, 5)
				t.expect(math.sin(away.facing) * fx + math.cos(away.facing) * fz).toBeNear(1, 1e-6)
				local toward = InputMachine.front(b, a, 80, 5)
				t.expect(math.sin(toward.facing) * fx + math.cos(toward.facing) * fz).toBeNear(-1, 1e-6)
			end
		end)
	end)
end
