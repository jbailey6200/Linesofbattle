--!strict
--[[
	Pinch (item 20, "zoom on mobile doesn't work"): turns Roblox's TouchPinch events into camera
	distance changes. Pure, so Lune tests it.

	TouchPinch gives `scale`, the fingers' spread now over their spread when the gesture began (> 1:
	spread apart, zoom in). An ordinary pinch sends many events a fraction of a percent apart; the
	old code compared each event with the one before against a 2% step and so never zoomed. Here
	the whole gesture counts: once the spread has changed by DEADZONE from the start (so a two-finger
	pan or twist doesn't zoom), every event returns the distance multiplier since the last one
	(last / scale), and their product over a gesture is exactly start / end, however many small
	steps it came in, slow or fast, and in either direction.
]]

local Pinch = {}

Pinch.DEADZONE = 0.04 -- the spread must change this much (4%) before a pinch zooms

export type Gesture = { active: boolean, last: number }

function Pinch.begin(): Gesture
	return { active = false, last = 1 }
end

-- The camera distance multiplier for this event (1: no change). > 1 pulls the camera back.
function Pinch.update(g: Gesture, scale: number): number
	scale = math.max(scale, 0.01)
	if not g.active then
		if math.abs(math.log(scale)) < math.log(1 + Pinch.DEADZONE) then
			return 1
		end
		g.active = true
		g.last = 1 -- the deadzone's change counts too, so nothing is lost
	end
	local m = g.last / scale
	g.last = scale
	return m
end

return Pinch
