--!strict
--[[
	Regiment card model (bible 7B.20): what the card in the bottom left shows for my regiment.
	Pure, so Lune tests it; HudController draws it.
	- Strength bar (men left of the most it has had), morale bar with its state, reload ring (0 just
	  fired, 1 loaded).
	- Icons: in cover, flanked, enfilade (each lit for 5 s after the fire that showed it), disordered
	  and braced (from the snapshot flags). "In smoke" and fatigue come with smoke on the wire and
	  Fatigue (M2).
	- Charging / Engaged (item 19) in place of the morale state while a charge runs or is locked.
]]

local Card = {}

Card.STATUS_SECONDS = 5
Card.ICONS = { "InCover", "Flanked", "Enfilade", "Disordered", "Braced" }

export type Status = { [string]: number } -- word key -> when it was last seen (os.clock)
export type Icon = { key: string, on: boolean }
export type View = {
	strength: number, -- 0..1
	men: number,
	full: number, -- the men it deployed with (kept while it is down)
	morale: number, -- 0..1
	moraleValue: number,
	moraleState: string,
	reload: number, -- 0..1
	icons: { Icon },
	stance: string?, -- "Charging" or "Engaged" (item 19), shown in place of the morale state
}

export type Input = {
	strength: number,
	full: number,
	morale: number,
	moraleState: string,
	reloadPhase: number, -- 0..255
	disordered: boolean,
	braced: boolean,
	charging: boolean?,
	locked: boolean?,
	inMelee: boolean?,
}

function Card.view(i: Input, status: Status, now: number): View
	local icons: { Icon } = {}
	for _, key in Card.ICONS do
		local on: boolean
		if key == "Disordered" then
			on = i.disordered
		elseif key == "Braced" then
			on = i.braced
		else
			local at = status[key]
			on = at ~= nil and now - at < Card.STATUS_SECONDS
		end
		table.insert(icons, { key = key, on = on })
	end
	return {
		strength = if i.full > 0 then math.clamp(i.strength / i.full, 0, 1) else 0,
		men = i.strength,
		full = i.full,
		morale = math.clamp(i.morale / 100, 0, 1),
		moraleValue = math.round(i.morale),
		moraleState = i.moraleState,
		reload = math.clamp(i.reloadPhase / 255, 0, 1),
		icons = icons,
		stance = if i.locked and i.inMelee then "Engaged" elseif i.charging or i.locked then "Charging" else nil,
	}
end

return Card
