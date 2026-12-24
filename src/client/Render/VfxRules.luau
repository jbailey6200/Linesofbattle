--!strict
--[[
	VfxRules: how much of each battle effect to draw, as plain numbers (Lune tests it). VfxController
	draws them. Thin smoke is the player's Smoke setting turned off.
]]

local VfxRules = {}

-- Particles born per second, and in one burst, at most (muzzle smoke, sparks and dust together).
VfxRules.RATE_PC, VfxRules.BURST_PC = 700, 1000
VfxRules.RATE_PHONE, VfxRules.BURST_PHONE = 200, 300

export type Budget = { left: number, rate: number, most: number }

function VfxRules.budget(phone: boolean): Budget
	local most = if phone then VfxRules.BURST_PHONE else VfxRules.BURST_PC
	return { left = most, rate = if phone then VfxRules.RATE_PHONE else VfxRules.RATE_PC, most = most }
end

function VfxRules.refill(b: Budget, dt: number)
	b.left = math.min(b.most, b.left + b.rate * dt)
end

-- How many of `want` particles may be drawn now; they are taken from the budget.
function VfxRules.take(b: Budget, want: number): number
	local n = math.min(math.max(0, math.ceil(want)), math.floor(b.left))
	b.left -= n
	return n
end

-- The share of the full count: half on a phone, less again with thin smoke (smoke only).
function VfxRules.scale(phone: boolean): number
	return if phone then 0.5 else 1
end
function VfxRules.smoke(phone: boolean, thin: boolean): number
	return VfxRules.scale(phone) * (if thin then 0.4 else 1)
end

-- The share of its full life a puff or a bank of smoke lasts.
function VfxRules.smokeLife(thin: boolean): number
	return if thin then 0.45 else 1
end

-- ── Dust ──

VfxRules.HOOF_SIGHT = 180 -- studs from the camera: hoof dust further off isn't drawn
-- Seconds between one troop's puffs of hoof dust at this speed; nil: a walk raises none.
function VfxRules.hoofEvery(speed: number, phone: boolean): number?
	if speed < 6.5 then
		return nil
	end
	return (if speed < 11 then 0.3 else 0.14) * (if phone then 2 else 1)
end

-- Where a charge's dust goes up: this many puffs along `width` studs, as offsets from its middle.
function VfxRules.impactPuffs(width: number, phone: boolean): { number }
	local n = math.clamp(math.floor(width / 8), 2, if phone then 4 else 8)
	local out = {}
	for i = 1, n do
		table.insert(out, ((i - 0.5) / n - 0.5) * width)
	end
	return out
end

-- ── The camera's shake at a charge's impact ──

VfxRules.SHAKE_SECONDS = 0.45
local FULL, NONE, MOST = 25, 130, 0.4 -- studs away: the full shake, none; and the full shake in studs
function VfxRules.shake(distance: number): number
	return math.clamp((NONE - distance) / (NONE - FULL), 0, 1) * MOST
end

-- The camera's offset (right, up) in studs, `t` seconds after an impact of this strength.
function VfxRules.shakeAt(strength: number, t: number): (number, number)
	if t < 0 or t >= VfxRules.SHAKE_SECONDS then
		return 0, 0
	end
	local fade = (1 - t / VfxRules.SHAKE_SECONDS) ^ 2 * strength
	return math.sin(t * 61) * fade, math.sin(t * 83 + 1) * fade
end

return VfxRules
