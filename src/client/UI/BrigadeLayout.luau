--!strict
--[[
	BrigadeLayout: the buttons of the regiments you command, when they are more than one (a campaign
	battle; BrigadeController draws them), as numbers and words, tested in Lune.
	Two in a row at the left edge under the campaign's plate: clear of Roblox's menu over it and of the
	thumbstick in the corner below (up to four fit on a phone). At least 44 px high.
]]

local BrigadeLayout = {}

BrigadeLayout.MIN = 44

export type Rect = { x: number, y: number, w: number, h: number }

-- Pixels per unit of the campaign's screens (CampaignController draws its plate in the same).
function BrigadeLayout.scale(h: number, touch: boolean): number
	return if touch then math.clamp(h / 390, 0.85, 1.6) else math.clamp(h / 560, 0.9, 1.8)
end

function BrigadeLayout.rects(h: number, touch: boolean, n: number): { Rect }
	local k = BrigadeLayout.scale(h, touch)
	local out: { Rect } = {}
	local w, tall, gap = 122 * k, math.max(BrigadeLayout.MIN, 46 * k), 6 * k
	for i = 1, n do
		local col, row = (i - 1) % 2, (i - 1) // 2
		table.insert(out, { x = 8 * k + col * (w + gap), y = 142 * k + row * (tall + gap), w = w, h = tall })
	end
	return out
end

-- The button's second line: its men, or why it can't be ordered now. `backIn`: seconds until a
-- wiped-out regiment is back (nil: on the field). The second value: it needs a look (drawn red).
function BrigadeLayout.status(men: number, state: string?, backIn: number?, strings: any): (string, boolean)
	if backIn ~= nil then
		return (string.gsub(strings.BackIn, "{n}", tostring(math.max(0, math.ceil(backIn))))), true
	elseif men <= 0 then
		return strings.Down, true
	elseif state == "Broken" or state == "Spent" then
		return strings.Running, true
	end
	return (string.gsub(strings.Men, "{n}", tostring(men))), false
end

return BrigadeLayout
