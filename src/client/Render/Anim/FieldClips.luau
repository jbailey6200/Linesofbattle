--!strict
--[[
	FieldClips (Jeremy Dec 25: "do the animations"): what a regiment does between fights, man by man. Pure, so Lune
	tests it.
	- In a square each face looks outward. Every other man kneels, his musket's butt on the ground and the
	  bayonet out (he doesn't fire); the others stand, and those facing the target fire.
	- The side that won cheers: muskets, fists and sabres go up, and the colours are waved.
	- Light infantry putting in its stakes: the front rank steps up to the row and drives them with mauls; taking
	  them up again they pull.
	- A bearer dips the colours toward the enemy in a charge and sways with them in a fight.
	Clips: tools/anim/field.py (FieldKeys).
]]

local FieldClips = {}

FieldClips.DOWN = 0.8 -- seconds to kneel (brace_down)
FieldClips.HOLD = 3 -- the kneeling man's breathing (brace)
FieldClips.STEP_UP = 3.4 -- studs in front of the front rank its men work at the stakes (Sim Stakes.AHEAD is 6)
FieldClips.FIRES_WITHIN = math.rad(60) -- of the way he looks: a man of a square fires at a target there
FieldClips.CHEER_SPREAD = 1.4 -- seconds until the last man joins in
FieldClips.SECONDS = { cheer_musket = 1.1, cheer_fist = 1, stake_drive = 1.3, stake_pull = 1.6, ride_raise = 1.2 }

local function part(slot: number, k: number): number
	return (slot * k) % 1
end

-- How far a man of a square looks round from the way the square faces. (x, z): his place, x along the
-- front (as Formations), z behind it; half: half the square's side. The corner men look out over their corner.
function FieldClips.outward(x: number, z: number, half: number): number
	local ahead = half - z
	if math.abs(x) < half - 0.1 and math.abs(ahead) < half - 0.1 then
		return 0 -- the colours, in the middle
	end
	local side, front = math.abs(x) >= half - 0.1, math.abs(ahead) >= half - 0.1
	return math.atan2(if side then math.sign(x) else 0, if front then math.sign(ahead) else 0)
end

function FieldClips.kneels(slot: number): boolean
	return slot % 2 == 0
end

-- Does a man looking along `yaw` have the target at `toYaw` before him?
function FieldClips.faces(yaw: number, toYaw: number): boolean
	return math.abs(math.atan2(math.sin(toYaw - yaw), math.cos(toYaw - yaw))) <= FieldClips.FIRES_WITHIN
end

-- A kneeling man's clip and u, `t` seconds after he halted in the square.
function FieldClips.brace(t: number, slot: number): (string, number)
	t -= part(slot, 0.618) * 0.5
	if t < FieldClips.DOWN then
		return "brace_down", math.max(t, 0) / FieldClips.DOWN
	end
	return "brace", (t / FieldClips.HOLD + part(slot, 0.377)) % 1
end

-- ... and one of the winners', `t` seconds after the battle was won; nil until he joins in.
function FieldClips.cheer(t: number, slot: number, how: ("foot" | "gunner" | "rider")?): (string?, number)
	t -= part(slot, 0.618) * FieldClips.CHEER_SPREAD
	if t < 0 then
		return nil, 0
	end
	local name = if how == "rider"
		then "ride_raise"
		elseif how == "gunner" or part(slot, 0.377) < 0.35 then "cheer_fist"
		else "cheer_musket"
	-- (Each at his own pace, so they don't pump their arms as one.)
	local u = t / ((FieldClips.SECONDS :: any)[name] * (0.9 + 0.3 * part(slot, 0.271)))
	return name, if how == "rider" then 0.5 - 0.5 * math.cos(u * math.pi * 2) else u % 1
end

-- ... and one of the men at the stakes'.
function FieldClips.stakes(what: "on" | "off", now: number, slot: number): (string, number)
	local name = if what == "on" then "stake_drive" else "stake_pull"
	return name, (now / (FieldClips.SECONDS :: any)[name] + part(slot, 0.618)) % 1
end

-- Do they work at the stakes while the regiment does this (Poses)? Whatever it does standing: with an enemy in
-- sight it is never just "stand", and the ranks behind go on firing.
function FieldClips.works(pose: string?): boolean
	return pose ~= nil and pose ~= "march" and pose ~= "charge" and pose ~= "melee"
end

-- How far a bearer tips the pole forward from upright, radians.
function FieldClips.colours(mode: ("charge" | "fight" | "cheer" | "march")?, now: number, slot: number): number
	local t = now + slot * 0.37
	if mode == "charge" then
		return 0.6 + 0.05 * math.sin(t * 9)
	elseif mode == "fight" then
		return 0.2 + 0.16 * math.sin(t * 2.6)
	elseif mode == "cheer" then
		return 0.15 + 0.42 * math.sin(t * 4.6)
	elseif mode == "march" then
		return 0.05 + 0.03 * math.sin(t * 5)
	end
	return 0.02 * math.sin(t * 1.3)
end

return FieldClips
