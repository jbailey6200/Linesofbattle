--!strict
--[[
	TurnRule: how fast the player's own officer comes round (Jeremy Dec 24: "we may turn too fast ...
	I meant the player"). Roblox snaps him round in about a quarter of a second. Pure, so Lune tests it.
]]

local TurnRule = {}

TurnRule.FOOT = math.rad(240) -- radians/s at most: a half turn takes about a second
TurnRule.HORSE = math.rad(170)
TurnRule.EASE = 8 -- the last part eases in: this many times the angle left, per second

-- The next yaw on the way from `yaw` to `want` (radians), the short way round.
function TurnRule.step(yaw: number, want: number, dt: number, mounted: boolean): number
	local diff = math.atan2(math.sin(want - yaw), math.cos(want - yaw))
	local rate = math.min(math.abs(diff) * TurnRule.EASE, if mounted then TurnRule.HORSE else TurnRule.FOOT)
	return yaw + math.sign(diff) * math.min(math.abs(diff), rate * dt)
end

return TurnRule
