--!strict
--[[
	Words (bible 7B.20): which combat word floats over a regiment, from what the client hears.
	Pure, so Lune tests it. At most one word per regiment per 2 s; a newer word inside that window
	is dropped (the first word of a moment is the one that matters).
	- Charge events: start → CHARGE!, braced → BRACED (on the bracing regiment), faltered →
	  FALTERED, bounce → DISORDERED on the horse that bounced.
	- Morale changes: to Broken → ROUTING; from Broken to Steady or Shaken → RALLIED.
	- Snapshot flags: the disordered flag rising → DISORDERED.
	FLANKED!, ENFILADE! and IN COVER need the fire band and cover in the Volley record; they come
	with the regiment card (M2).
]]

local Words = {}

Words.INTERVAL = 2
Words.SHOW_SECONDS = 1.6

export type Key = "Charge" | "Braced" | "Faltered" | "Disordered" | "Routing" | "Rallied"

function Words.fromCharge(what: string): Key?
	if what == "start" then
		return "Charge"
	elseif what == "braced" then
		return "Braced"
	elseif what == "faltered" then
		return "Faltered"
	elseif what == "bounce" then
		return "Disordered"
	end
	return nil
end

function Words.fromMorale(previous: string?, now: string): Key?
	if now == "Broken" and previous ~= "Broken" then
		return "Routing"
	elseif previous == "Broken" and (now == "Steady" or now == "Shaken") then
		return "Rallied"
	end
	return nil
end

function Words.fromFlags(previous: number, now: number, disorderedBit: number): Key?
	if bit32.band(now, disorderedBit) ~= 0 and bit32.band(previous, disorderedBit) == 0 then
		return "Disordered"
	end
	return nil
end

export type Throttle = { [number]: number }

-- May this regiment show a word now? Records it when yes.
function Words.allow(throttle: Throttle, regimentId: number, now: number): boolean
	local last = throttle[regimentId]
	if last ~= nil and now - last < Words.INTERVAL then
		return false
	end
	throttle[regimentId] = now
	return true
end

return Words
