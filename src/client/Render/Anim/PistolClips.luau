--!strict
--[[
	PistolClips (Jeremy Dec 24: "pistol animations will need to exist"): what each rider with pistols is
	doing with them (Sim Fire: halted riders fire one volley, then load). Pure, so Lune tests it.
	- An enemy near and his pistol loaded: he draws and levels it, and fires in the regiment's volley.
	- Then he puts it back and loads it out of sight; the sabre is in his hand again.
	- As soon as he rides or fights, the sabre is out.
]]

local PistolClips = {}

PistolClips.DRAW, PistolClips.AIM, PistolClips.FIRE, PistolClips.STOW = 0.7, 0.55, 0.7, 0.7 -- seconds of the clips

-- One rider: when he drew, and when he began to put it back.
export type Man = { drawn: number?, stow: number?, fired: boolean? }

function PistolClips.new(): Man
	return {}
end

--[[
	The clip and u for a halted rider, or nil with the sabre in his hand. `ready`: loaded, with an enemy
	near. `fired`: seconds since his own shot in the volley under way (under 0: still to come), nil if he
	has none.
]]
function PistolClips.clip(man: Man, ready: boolean, fired: number?, now: number): (string?, number)
	if fired and fired < 0 then
		ready = true
	elseif fired and fired < PistolClips.FIRE then
		man.drawn, man.stow, man.fired = man.drawn or now, nil, true
		return "ride_pistol_fire", fired / PistolClips.FIRE
	end
	if man.drawn and man.stow == nil and (man.fired or not ready) then
		man.stow = now
	end
	local stow = man.stow
	if stow then
		if now - stow < PistolClips.STOW then
			return "ride_pistol_stow", (now - stow) / PistolClips.STOW
		end
		PistolClips.away(man)
	end
	if not ready then
		return nil, 0
	end
	local drawn = man.drawn or now
	man.drawn = drawn
	local t = now - drawn
	if t < PistolClips.DRAW then
		return "ride_pistol_draw", t / PistolClips.DRAW
	end
	return "ride_pistol_aim", math.min((t - PistolClips.DRAW) / PistolClips.AIM, 1)
end

-- He rides off or fights: the sabre is out.
function PistolClips.away(man: Man)
	man.drawn, man.stow, man.fired = nil, nil, nil
end

return PistolClips
