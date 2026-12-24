--!strict
--[[
	InputMachine (bible 9.2, 6.3, 7B.18): the battle input state machine, as pure logic so Lune can test
	it. InputController feeds it pointer and button events (from touch, mouse or gamepad) with what was
	under the pointer, and sends the intents it returns (orders, selection, camera hand-off).

	Idle
	 ├─ down on own regiment (or its label) → PendingDrag
	 │     ├─ moved > 12 px → Dragging (ghost line + facing arrow)
	 │     │     └─ release → Move(x, z, facing) → Idle      (Ctrl / "+ waypoint": append; the server keeps 3)
	 │     └─ release without moving → Selected
	 ├─ down elsewhere → Camera (pan / pinch, handled by CameraController) → back on release
	 └─ context button → order (Charge arms: the next enemy tapped is the target; else the nearest)
	Selected: tapping an enemy assigns it as the target (or the charge target when Charge is armed);
	pressing the ground → Placing (Jeremy Dec 21, drag a line out): the press is one end of the front
	rank and the drag the other; the drag's length sets the width (files), the front faces
	perpendicular to it (dragging left to right faces away from the camera), and a short press moves
	the line there as it is. Release sends the Move with x, z, facing and files.
	Taps closer than 150 ms to the last one are dropped (6.3). Orders go out once, on release.

	Picking a target (Jeremy Dec 24: "select which unit to focus fire on or charge instead of it
	being closer all the time"): a tap or click on an enemy regiment that doesn't move past 12 px
	sends a Target order for it, with or without the own regiment selected, finger or mouse. A tap on
	the enemy already picked clears it (Target with no id: back to the nearest). A press that moves
	is a camera turn as before and picks nothing.

	Touch (Jeremy Dec 21): a finger on the ground turns the camera and never draws a line. The
	"Position" button arms placing (intent "Armed"); the next one-finger press on the ground is the
	Placing press above (drag lays out the line, a tap places it as it stands), and its release sends
	the order and disarms (with `hold` it stays armed until Place). Position again, or a second
	finger, cancels. The mouse needs no button: a drag lays out a line at any time. Position works
	with it too, so its menu can teach that (Jeremy Dec 22).
]]

local InputMachine = {}

InputMachine.DRAG_PIXELS = 12
InputMachine.DEBOUNCE = 0.15
InputMachine.MAX_WAYPOINTS = 3

export type State = "Idle" | "PendingDrag" | "Dragging" | "Selected" | "Camera" | "Placing"
export type Hit = { kind: "own" | "enemy" | "ground", regimentId: number? }
export type Ground = { x: number, z: number }
-- kind: "Order" (order), "Select" (regimentId), "Camera" (active), "Ghost" (from, to, facing), "GhostClear",
-- "Armed" (active: the touch Position button lit or not), "Open" (open: the open order picked, item 10).
export type Intent = {
	kind: string,
	order: { [string]: any }?,
	regimentId: number?,
	active: boolean?,
	from: Ground?,
	to: Ground?,
	facing: number?,
	place: boolean?, -- Ghost: the line standing at `to` (no line from the regiment)
	files: number?, -- Ghost: the width dragged out (nil: as it stands)
	open: number?, -- Ghost: the open order shown (item 10)
}

export type Machine = {
	state: State,
	selected: number?, -- the player's own regiment, when selected
	own: number, -- the player's regiment id
	downAt: Vector2Like?,
	downGround: Ground?,
	regimentPos: Ground?, -- where the own regiment stands (for the drag's facing)
	regimentFacing: number?, -- and which way it faces (a tap to place keeps it)
	placeFacing: number?, -- Placing: the facing dragged so far
	living: number, -- living men (for the widest and narrowest lines)
	spacing: number, -- drawn studs between files (normal order)
	open: number, -- open order for the next drag: 1 normal .. MAX_OPEN (item 10)
	lastGround: Ground?, -- Placing: where the pointer last was on the ground (to redraw on the wheel)
	dragged: boolean, -- Placing: past the drag threshold
	front: Front?, -- Placing: the front dragged out so far
	waypoints: number, -- appended moves in the current queue
	waypointArmed: boolean, -- phone "+ waypoint" button
	chargeArmed: boolean,
	lastTapAt: number,
	positionArmed: boolean, -- Position pressed, the next drag lays out the line
	hold: boolean?, -- with Position: stay armed after the drag, so it can be drawn again until Place
	touchPress: boolean, -- the current press is a finger
	enemyTap: number?, -- the press began on this enemy regiment and hasn't moved: on release, pick it
	focus: number?, -- the enemy this regiment was told to fire on (InputController keeps it current)
}

export type Vector2Like = { x: number, y: number }
export type Front = { x: number, z: number, facing: number, files: number }

-- Open order (item 10): the wheel during a drag, or the phone's + and -, step it by OPEN_STEP
-- between 1 (normal) and MAX_OPEN (Formations.MAX_SPACING; the server clamps it again).
InputMachine.MAX_OPEN = 1 -- (was 2.5) off since Dec 24: a spread line won fire fights at no cost, so the wheel does nothing here
InputMachine.OPEN_STEP = 0.25

--[[
	The line dragged out from a (one end of the front rank) to b (the other end): files from the
	length (2 files narrowest, a double line widest; past either limit it stays anchored at a), the
	facing perpendicular to the drag (a to b is the regiment's left to right, so it faces away from a
	camera watching the drag left to right), and the front's centre.
]]
function InputMachine.front(a: Ground, b: Ground, living: number, spacing: number): Front
	local dx, dz = b.x - a.x, b.z - a.z
	local len = math.sqrt(dx * dx + dz * dz)
	local widest = math.max(2, math.ceil(living / 2))
	local files = math.clamp(math.round(len / spacing) + 1, 2, widest)
	local rx, rz = if len > 1e-6 then dx / len else 1, if len > 1e-6 then dz / len else 0
	-- In Roblox's world a camera looking along (sin y, cos y) has its screen-right along
	-- (-cos y, sin y); a drag that way must face along the camera, i.e. forward = (dz, -dx).
	local facing = math.atan2(rz, -rx)
	local half = (files - 1) * spacing / 2
	return { x = a.x + rx * half, z = a.z + rz * half, facing = facing, files = files }
end

local function heading(from: Ground, to: Ground): number
	return math.atan2(to.x - from.x, to.z - from.z)
end

function InputMachine.new(ownRegimentId: number): Machine
	return {
		state = "Idle",
		selected = nil,
		own = ownRegimentId,
		downAt = nil,
		downGround = nil,
		regimentPos = nil,
		regimentFacing = nil,
		placeFacing = nil,
		living = 80,
		spacing = 5,
		open = 1,
		lastGround = nil,
		dragged = false,
		front = nil,
		waypoints = 0,
		waypointArmed = false,
		chargeArmed = false,
		lastTapAt = -math.huge,
		positionArmed = false,
		touchPress = false,
		enemyTap = nil,
		focus = nil,
	}
end

-- Where the player's regiment stands now (updated each frame by InputController).
function InputMachine.setRegimentPosition(
	m: Machine,
	at: Ground,
	facing: number?,
	living: number?,
	spacing: number?,
	open: number?
)
	m.regimentPos = at
	m.regimentFacing = facing
	m.living = living or m.living
	m.spacing = spacing or m.spacing
	-- The regiment's own open order, until a drag (or the phone's + and -) picks another.
	if open and m.state ~= "Placing" and not m.positionArmed then
		m.open = open
	end
end

-- The facing a placed line gets when the press isn't dragged: keep the regiment's own.
local function keptFacing(m: Machine, at: Ground): number
	if m.regimentFacing ~= nil then
		return m.regimentFacing :: number
	end
	local from = m.regimentPos
	return if from then heading(from, at) else 0
end

local function dist(a: Vector2Like, b: Vector2Like): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end

-- Touch: the Position button. Toggles placing on; pressing it again (or cancel) turns it off.
function InputMachine.togglePosition(m: Machine, on: boolean?): { Intent }
	local want = if on == nil then not m.positionArmed else on
	local out: { Intent } = {}
	if not want and (m.state == "Placing") then
		table.insert(out, { kind = "GhostClear" })
		m.state = if m.selected then "Selected" else "Idle"
		m.dragged = false
		m.front = nil
		m.downAt = nil
	end
	m.positionArmed = want
	table.insert(out, { kind = "Armed", active = want })
	return out
end

function InputMachine.pointerDown(
	m: Machine,
	at: Vector2Like,
	ground: Ground,
	hit: Hit,
	now: number,
	touch: boolean?
): { Intent }
	if now - m.lastTapAt < InputMachine.DEBOUNCE then
		return {}
	end
	m.touchPress = touch == true
	if touch then
		if not m.positionArmed then
			-- A finger on the ground turns the camera (Roblox's own touch camera); nothing drawn. On an
			-- enemy it may be a tap that picks him (on release, if it didn't move).
			m.enemyTap = if hit.kind == "enemy" then hit.regimentId else nil
			m.downAt = at
			m.state = "Camera"
			return { { kind = "Camera", active = true } }
		end
		m.downAt = at
		m.downGround = ground
		m.state = "Placing"
		m.placeFacing = nil
		m.dragged = false
		m.front = nil
		return { { kind = "Ghost", from = ground, to = ground, facing = keptFacing(m, ground), place = true } }
	end
	m.downAt = at
	m.downGround = ground
	if m.positionArmed then
		-- The mouse after the Position button: the press lays the line out whatever it landed on.
		hit = { kind = "ground", regimentId = nil }
	end
	if hit.kind == "own" and hit.regimentId == m.own then
		m.state = "PendingDrag"
		return {}
	end
	if hit.kind == "enemy" and hit.regimentId ~= nil and (m.selected ~= nil or m.chargeArmed) then
		-- Tapping an enemy while selected (or with Charge armed) picks it; handled on release.
		m.state = "Selected"
		return {}
	end
	if m.selected ~= nil and hit.kind == "ground" then
		m.state = "Placing"
		m.placeFacing = nil
		m.dragged = false
		m.front = nil
		local facing = keptFacing(m, ground)
		return { { kind = "Ghost", from = ground, to = ground, facing = facing, place = true } }
	end
	m.enemyTap = if hit.kind == "enemy" then hit.regimentId else nil
	m.state = "Camera"
	return { { kind = "Camera", active = true } }
end

function InputMachine.pointerMove(m: Machine, at: Vector2Like, ground: Ground): { Intent }
	if m.enemyTap ~= nil and m.downAt and dist(at, m.downAt) > InputMachine.DRAG_PIXELS then
		m.enemyTap = nil -- it was a camera turn, not a tap
	end
	if m.state == "PendingDrag" and m.downAt and dist(at, m.downAt) > InputMachine.DRAG_PIXELS then
		m.state = "Dragging"
	end
	if m.state == "Dragging" then
		local from = m.regimentPos or m.downGround or ground
		return { { kind = "Ghost", from = from, to = ground, facing = heading(from, ground) } }
	end
	if m.state == "Placing" and m.downAt and m.downGround then
		local spot = m.downGround :: Ground
		if m.dragged or dist(at, m.downAt :: Vector2Like) > InputMachine.DRAG_PIXELS then
			m.dragged = true
			m.lastGround = ground
			local f = InputMachine.front(spot, ground, m.living, m.spacing * m.open)
			-- B5, steady near the horizon: there a pixel is many studs, and a drag shorter on the
			-- ground than one file's spacing has no trustworthy direction. Until it is longer, keep
			-- the facing it had (the last steady one, or the regiment's own) instead of spinning.
			local dx, dz = ground.x - spot.x, ground.z - spot.z
			if dx * dx + dz * dz < (m.spacing * m.open) ^ 2 then
				f.facing = if m.front then m.front.facing else keptFacing(m, spot)
			end
			m.front = f
			return {
				{
					kind = "Ghost",
					from = spot,
					to = { x = f.x, z = f.z },
					facing = f.facing,
					place = true,
					files = f.files,
					open = m.open,
				},
			}
		end
		return { { kind = "Ghost", from = spot, to = spot, facing = keptFacing(m, spot), place = true } }
	end
	return {}
end

--[[
	Open order (item 10). The mouse wheel while a line is being dragged out, or the phone's + and -
	while Position is lit (or during the drag): steps the spacing between 1 and MAX_OPEN. The same men
	then fill a bigger rectangle; the drag's length still sets the width, so the files are counted at
	the new spacing. Returns the redrawn preview while dragging, else the value picked.
]]
function InputMachine.open(m: Machine, steps: number): { Intent }
	local dragging = m.state == "Placing" and m.dragged and m.downGround ~= nil and m.lastGround ~= nil
	if not dragging and not (m.positionArmed and m.state ~= "Placing") then
		return {}
	end
	local was = m.open
	m.open = math.clamp(
		math.round((m.open + steps * InputMachine.OPEN_STEP) / InputMachine.OPEN_STEP) * InputMachine.OPEN_STEP,
		1,
		InputMachine.MAX_OPEN
	)
	if m.open == was then
		return {}
	end
	if dragging then
		local spot = m.downGround :: Ground
		local f = InputMachine.front(spot, m.lastGround :: Ground, m.living, m.spacing * m.open)
		if m.front then
			f.facing = m.front.facing -- the wheel opens the line; it doesn't turn it
		end
		m.front = f
		return {
			{
				kind = "Ghost",
				from = spot,
				to = { x = f.x, z = f.z },
				facing = f.facing,
				place = true,
				files = f.files,
				open = m.open,
			},
		}
	end
	return { { kind = "Open", open = m.open } }
end

function InputMachine.pointerUp(m: Machine, ground: Ground, hit: Hit, shift: boolean, now: number): { Intent }
	local out: { Intent } = {}
	local state = m.state
	if state == "Dragging" then
		local from = m.regimentPos or m.downGround or ground
		-- Always append on Ctrl / "+ waypoint": the server keeps at most 3 and drops the rest. The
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
	elseif state == "Placing" and m.downGround then
		local at = m.downGround :: Ground
		local append = shift or m.waypointArmed
		m.waypointArmed = false
		table.insert(out, { kind = "GhostClear" })
		local f = m.front
		if m.dragged and f then
			table.insert(out, {
				kind = "Order",
				order = {
					kind = "Move",
					x = f.x,
					z = f.z,
					facing = f.facing,
					append = append,
					files = f.files,
					spacing = m.open,
				},
			})
		else
			-- A short press: there as it stands, same width and facing, centred on the click.
			table.insert(out, {
				kind = "Order",
				order = { kind = "Move", x = at.x, z = at.z, facing = keptFacing(m, at), append = append },
			})
		end
		m.placeFacing = nil
		m.dragged = false
		m.front = nil
		m.state = "Selected"
		if m.positionArmed and not m.hold then
			m.positionArmed = false
			table.insert(out, { kind = "Armed", active = false })
		end
	elseif state == "PendingDrag" then
		m.selected = m.own
		m.state = "Selected"
		table.insert(out, { kind = "Select", regimentId = m.own })
	elseif state == "Selected" and hit.kind == "enemy" and hit.regimentId ~= nil then
		if m.chargeArmed then
			m.chargeArmed = false
			table.insert(out, { kind = "Order", order = { kind = "Charge", targetId = hit.regimentId } })
		else
			table.insert(out, InputMachine.pick(m, hit.regimentId :: number))
		end
	elseif state == "Camera" then
		table.insert(out, { kind = "Camera", active = false })
		m.state = if m.selected then "Selected" else "Idle"
		local tapped = m.enemyTap
		if tapped ~= nil and hit.kind == "enemy" and hit.regimentId == tapped then
			table.insert(out, InputMachine.pick(m, tapped))
		end
	end
	m.enemyTap = nil
	m.downAt = nil
	m.lastTapAt = now
	return out
end

-- The Target order for a tap on enemy `id`: pick him, or clear the pick when he is the one picked.
function InputMachine.pick(m: Machine, id: number): Intent
	if m.focus == id then
		return { kind = "Order", order = { kind = "Target", targetId = nil } }
	end
	return { kind = "Order", order = { kind = "Target", targetId = id } }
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
	elseif name == "Round" or name == "Canister" then
		return { { kind = "Order", order = { kind = "Shot", canister = name == "Canister" } } }
	elseif name == "HoldFire" then
		return { { kind = "Order", order = { kind = "FireMode", holdFire = arg ~= false } } }
	elseif name == "Run" then
		return { { kind = "Order", order = { kind = "Pace", run = arg ~= false } } }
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

-- PC keys (9.2): 1-5 context buttons, F fire now, H hold fire, C charge, Z follow, X halt, G formations
-- (Tab is Roblox's player list).
InputMachine.KEYS = table.freeze({
	F = "FireNow",
	H = "HoldFire",
	R = "Run",
	C = "Charge",
	Z = "Follow",
	X = "Halt",
	G = "Formation",
})

return InputMachine
