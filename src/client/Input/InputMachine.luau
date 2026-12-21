--!strict
--[[
	InputMachine (bible 9.2, 6.3, 7B.18): the battle input state machine, as pure logic so Lune can test
	it. InputController feeds it pointer and button events (from touch, mouse or gamepad) with what was
	under the pointer, and sends the intents it returns (orders, selection, camera hand-off).

	Idle
	 ├─ down on own regiment (or its label) → PendingDrag
	 │     ├─ moved > 12 px → Dragging (ghost line + facing arrow)
	 │     │     └─ release → Move(x, z, facing) → Idle      (Shift / "+ waypoint": append; the server keeps 3)
	 │     └─ release without moving → Selected
	 ├─ down elsewhere → Camera (pan / pinch, handled by CameraController) → back on release
	 └─ context button → order (Charge arms: the next enemy tapped is the target; else the nearest)
	Selected: tapping an enemy assigns it as the target (or the charge target when Charge is armed).
	Taps closer than 150 ms to the last one are dropped (6.3). Orders go out once, on release.
]]

local InputMachine = {}

InputMachine.DRAG_PIXELS = 12
InputMachine.DEBOUNCE = 0.15
InputMachine.MAX_WAYPOINTS = 3

export type State = "Idle" | "PendingDrag" | "Dragging" | "Selected" | "Camera"
export type Hit = { kind: "own" | "enemy" | "ground", regimentId: number? }
export type Ground = { x: number, z: number }
-- kind: "Order" (order), "Select" (regimentId), "Camera" (active), "Ghost" (from, to, facing), "GhostClear".
export type Intent = {
	kind: string,
	order: { [string]: any }?,
	regimentId: number?,
	active: boolean?,
	from: Ground?,
	to: Ground?,
	facing: number?,
}

export type Machine = {
	state: State,
	selected: number?, -- the player's own regiment, when selected
	own: number, -- the player's regiment id
	downAt: Vector2Like?,
	downGround: Ground?,
	regimentPos: Ground?, -- where the own regiment stands (for the drag's facing)
	waypoints: number, -- appended moves in the current queue
	waypointArmed: boolean, -- phone "+ waypoint" button
	chargeArmed: boolean,
	lastTapAt: number,
}

export type Vector2Like = { x: number, y: number }

function InputMachine.new(ownRegimentId: number): Machine
	return {
		state = "Idle",
		selected = nil,
		own = ownRegimentId,
		downAt = nil,
		downGround = nil,
		regimentPos = nil,
		waypoints = 0,
		waypointArmed = false,
		chargeArmed = false,
		lastTapAt = -math.huge,
	}
end

-- Where the player's regiment stands now (updated each frame by InputController).
function InputMachine.setRegimentPosition(m: Machine, at: Ground)
	m.regimentPos = at
end

local function dist(a: Vector2Like, b: Vector2Like): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end

local function heading(from: Ground, to: Ground): number
	return math.atan2(to.x - from.x, to.z - from.z)
end

function InputMachine.pointerDown(m: Machine, at: Vector2Like, ground: Ground, hit: Hit, now: number): { Intent }
	if now - m.lastTapAt < InputMachine.DEBOUNCE then
		return {}
	end
	m.downAt = at
	m.downGround = ground
	if hit.kind == "own" and hit.regimentId == m.own then
		m.state = "PendingDrag"
		return {}
	end
	if hit.kind == "enemy" and hit.regimentId ~= nil and (m.selected ~= nil or m.chargeArmed) then
		-- Tapping an enemy while selected (or with Charge armed) picks it; handled on release.
		m.state = "Selected"
		return {}
	end
	m.state = "Camera"
	return { { kind = "Camera", active = true } }
end

function InputMachine.pointerMove(m: Machine, at: Vector2Like, ground: Ground): { Intent }
	if m.state == "PendingDrag" and m.downAt and dist(at, m.downAt) > InputMachine.DRAG_PIXELS then
		m.state = "Dragging"
	end
	if m.state == "Dragging" then
		local from = m.regimentPos or m.downGround or ground
		return { { kind = "Ghost", from = from, to = ground, facing = heading(from, ground) } }
	end
	return {}
end

function InputMachine.pointerUp(m: Machine, ground: Ground, hit: Hit, shift: boolean, now: number): { Intent }
	local out: { Intent } = {}
	local state = m.state
	if state == "Dragging" then
		local from = m.regimentPos or m.downGround or ground
		-- Always append on Shift / "+ waypoint": the server keeps at most 3 and drops the rest. The
		-- client can't count them (finished waypoints leave the queue), and a 4th sent as a plain move
		-- wiped the whole route (audit fix 12).
		local append = shift or m.waypointArmed
		m.waypoints = if append then m.waypoints + 1 else 0
		m.waypointArmed = false
		table.insert(out, { kind = "GhostClear" })
		table.insert(out, {
			kind = "Order",
			order = { kind = "Move", x = ground.x, z = ground.z, facing = heading(from, ground), append = append },
		})
		m.state = "Idle"
	elseif state == "PendingDrag" then
		m.selected = m.own
		m.state = "Selected"
		table.insert(out, { kind = "Select", regimentId = m.own })
	elseif state == "Selected" and hit.kind == "enemy" and hit.regimentId ~= nil then
		if m.chargeArmed then
			m.chargeArmed = false
			table.insert(out, { kind = "Order", order = { kind = "Charge", targetId = hit.regimentId } })
		else
			table.insert(out, { kind = "Order", order = { kind = "Target", targetId = hit.regimentId } })
		end
	elseif state == "Camera" then
		table.insert(out, { kind = "Camera", active = false })
		m.state = if m.selected then "Selected" else "Idle"
	end
	m.downAt = nil
	m.lastTapAt = now
	return out
end

--[[
	A context-bar button (or its key / d-pad equivalent). Returns the order intents.
	Charge arms the next enemy tap; pressing it again (or "ChargeNearest") charges the nearest enemy.
]]
function InputMachine.button(m: Machine, name: string, arg: any?, now: number): { Intent }
	if now - m.lastTapAt < InputMachine.DEBOUNCE then
		return {}
	end
	m.lastTapAt = now
	if name == "Charge" then
		if m.chargeArmed then
			m.chargeArmed = false
			return { { kind = "Order", order = { kind = "Charge" } } } -- no target: the nearest in the arc
		end
		m.chargeArmed = true
		return {}
	elseif name == "Waypoint" then
		m.waypointArmed = not m.waypointArmed
		return {}
	elseif name == "FireNow" then
		return { { kind = "Order", order = { kind = "FireNow" } } }
	elseif name == "HoldFire" then
		return { { kind = "Order", order = { kind = "FireMode", holdFire = arg ~= false } } }
	elseif name == "Halt" then
		m.waypoints = 0
		return { { kind = "Order", order = { kind = "Halt" } } }
	elseif name == "Follow" then
		return { { kind = "Order", order = { kind = "Follow" } } }
	elseif name == "Formation" then
		return { { kind = "Order", order = { kind = "Formation", formation = arg } } }
	elseif name == "HoldFacing" then
		return { { kind = "Order", order = { kind = "HoldFacing", on = arg == true } } }
	end
	return {}
end

-- PC keys (9.2): 1-5 context buttons, F fire now, H hold fire, C charge, Z follow, X halt, Tab formations.
InputMachine.KEYS = table.freeze({
	F = "FireNow",
	H = "HoldFire",
	C = "Charge",
	Z = "Follow",
	X = "Halt",
	Tab = "Formation",
})

return InputMachine
