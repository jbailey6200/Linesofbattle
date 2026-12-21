--!strict
--[[
	Words (bible 7B.20): which combat word floats over a regiment, from what the client hears.
	Pure, so Lune tests it. At most one word per regiment per 2 s; a newer word inside that window
	is dropped (the first word of a moment is the one that matters).
	- Charge events: start → CHARGE!, braced → BRACED (on the bracing regiment), faltered →
	  FALTERED, bounce → DISORDERED on the horse that bounced.
	- Morale changes: to Broken → ROUTING; from Broken to Steady or Shaken → RALLIED.
	- Snapshot flags: the disordered flag rising → DISORDERED.
	- Fire (7B.23): a volley from the target's flank or rear band, or a raking cannonball → ENFILADE!
	  on the shooter and FLANKED! on the target; a volley into a target at least half in cover → IN
	  COVER on the target.
]]

local Words = {}

Words.INTERVAL = 2
Words.SHOW_SECONDS = 1.6

export type Key =
	"Charge"
	| "Braced"
	| "Faltered"
	| "Disordered"
	| "Routing"
	| "Rallied"
	| "Flanked"
	| "Enfilade"
	| "InCover"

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

Words.COVER_SHARE = 0.5

export type Said = { regiment: number, key: Key }

-- The words a volley (band, cover) or a round shot (raking) gives, shooter first.
function Words.fromFire(from: number, to: number, band: string?, cover: number?, raking: boolean?): { Said }
	local out: { Said } = {}
	local function add(regiment: number, key: Key)
		local said: Said = { regiment = regiment, key = key }
		table.insert(out, said)
	end
	if band == "Flank" or band == "Rear" or raking then
		add(from, "Enfilade")
		add(to, "Flanked")
	end
	if (cover or 0) >= Words.COVER_SHARE then
		add(to, "InCover")
	end
	return out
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
