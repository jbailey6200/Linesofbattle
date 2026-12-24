--!strict
--[[
	ZoomRule: what a pinch does to the camera behind the officer. Pure, so Lune tests it.
	The distance is the one the pinch asked for, not one measured from the camera (which lags behind
	and stops short at walls), and the eagle view takes over at HAND_OVER of the limit, as the wheel's does.
]]

local ZoomRule = {}

ZoomRule.HAND_OVER = 0.85
-- One ordinary pinch (fingers from 3 apart to 1) goes from close behind the officer to the eagle view.
ZoomRule.POWER = 1.6

-- The next distance, and whether the eagle view takes over.
function ZoomRule.chase(distance: number, m: number, min: number, max: number): (number, boolean)
	local want = math.clamp(distance * m ^ ZoomRule.POWER, min, max)
	return want, m > 1 and want >= max * ZoomRule.HAND_OVER
end

return ZoomRule
