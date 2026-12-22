--!strict
--[[
	Ballistics (Jeremy Dec 22): one function for how wide a regiment's balls spread. Accuracy acts on
	the ball's path, not a hidden hit roll: a ball leaves at the aim direction plus an angle error
	drawn from this spread, and hits whoever it meets (Combat.volley). The drawn streaks (item 9)
	use the same path, so a veteran regiment visibly shoots tighter.

	spread = base (Balance volley.ball.errorDeg) x weapon spread / (aim x Aim tier), wider when
	Shaken (/ volley.shakenAim). Radians, the half-width of the error bell.
]]

local SimTypes = require("./SimTypes")

type Regiment = SimTypes.Regiment
type Balance = SimTypes.Balance

local Ballistics = {}

function Ballistics.spread(r: Regiment, balance: Balance, offense: number?): number
	local ball = balance.volley.ball
	local weapon = (balance.weapons :: any)[r.weapon]
	local weaponSpread = if weapon and weapon.spread then weapon.spread else 1
	local skill = r.aim * ((r :: any).stats and (r :: any).stats.aim or 1) * (offense or 1)
	if r.moraleState == "Shaken" then
		skill *= balance.volley.shakenAim
	end
	local deg = ball.errorDeg * weaponSpread / math.max(skill, 0.05)
	return math.rad(math.clamp(deg, ball.minDeg, ball.maxDeg))
end

return Ballistics
