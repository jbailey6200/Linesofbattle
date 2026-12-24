--!strict
--[[
	TwoFingers: finds a pinch from the raw touches (Jeremy Dec 24: "I can't get it to pinch on mobile
	to zoom out"). Roblox marks a pinch as used when one finger lands in the walking thumbstick's
	corner, which is where a left thumb goes, so its TouchPinch can't be relied on. Pure, so Lune tests it.

	- Feed it every finger: began, moved, ended. `stick` is a finger that began on the thumbstick's side;
	  fingers on buttons and lists are not fed at all.
	- Two free fingers pinch as soon as they touch (Pinch's deadzone does the rest).
	- A stick finger pinches only when both came down together (TOGETHER) and both have since moved
	  towards or away from each other (BOTH). So walking with one thumb and looking with the other never zooms.
	- moved returns the spread over the spread at the start (Pinch.update's `scale`), or nil: no pinch.
]]

local TwoFingers = {}

TwoFingers.TOGETHER = 0.35 -- seconds between the two fingers, when one is on the thumbstick's side
TwoFingers.BOTH = 10 -- pixels each of them must have moved along the line between them

type Finger = { id: any, x0: number, y0: number, x: number, y: number, at: number, stick: boolean }
export type State = { fingers: { Finger }, pinching: boolean, spread: number }

function TwoFingers.new(): State
	return { fingers = {}, pinching = false, spread = 1 }
end

local function spreadOf(a: Finger, b: Finger): number
	return math.max(math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2), 1)
end

local function reset(s: State)
	s.pinching = false
	for _, f in s.fingers do
		f.x0, f.y0 = f.x, f.y
	end
	if #s.fingers == 2 then
		s.spread = spreadOf(s.fingers[1], s.fingers[2])
		s.pinching = not s.fingers[1].stick and not s.fingers[2].stick
	end
end

function TwoFingers.began(s: State, id: any, x: number, y: number, at: number, stick: boolean)
	table.insert(s.fingers, { id = id, x0 = x, y0 = y, x = x, y = y, at = at, stick = stick })
	reset(s)
end

function TwoFingers.ended(s: State, id: any)
	for k, f in s.fingers do
		if f.id == id then
			table.remove(s.fingers, k)
			reset(s)
			return
		end
	end
end

-- How far a finger has moved towards `other`'s starting place (negative: away), in pixels.
local function towards(f: Finger, other: Finger): number
	local dx, dy = other.x0 - f.x0, other.y0 - f.y0
	local d = math.max(math.sqrt(dx * dx + dy * dy), 1)
	return ((f.x - f.x0) * dx + (f.y - f.y0) * dy) / d
end

function TwoFingers.moved(s: State, id: any, x: number, y: number): number?
	local mine = false
	for _, f in s.fingers do
		if f.id == id then
			f.x, f.y = x, y
			mine = true
		end
	end
	if not mine or #s.fingers ~= 2 then
		return nil
	end
	local a, b = s.fingers[1], s.fingers[2]
	if not s.pinching then
		if math.abs(a.at - b.at) > TwoFingers.TOGETHER then
			return nil
		end
		local p, q = towards(a, b), towards(b, a)
		if p * q <= 0 or math.min(math.abs(p), math.abs(q)) < TwoFingers.BOTH then
			return nil
		end
		s.pinching = true
	end
	return spreadOf(a, b) / s.spread
end

return TwoFingers
