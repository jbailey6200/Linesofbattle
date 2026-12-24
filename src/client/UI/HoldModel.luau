--!strict
--[[
	HoldModel: Take and Hold on the client as numbers and words (docs/take-and-hold.md), tested in
	Lune. HoldHud draws it, Render/NodeBanners hangs the cloths by it.
	- parse: a Node<id> attribute. upAt: how high its banner hangs between two updates.
	- status: the line under the badges while my regiment stands in a node.
	- choices: where a wiped-out regiment may come back, always the same cards in the same places, so
	  none moves under the finger.
	- layout: the badges, the status line and the respawn panel, in BrassLayout's pixels.
]]

local BrassLayout = require("./BrassLayout")

local HoldModel = {}

type Rect = BrassLayout.Rect
export type Node = {
	holder: number, -- whose node it is (0 nobody)
	banner: number, -- whose cloth is on the pole
	up: number, -- 0 at the bottom, 1 at the top
	rate: number, -- change of `up` per second
	contested: boolean,
	open: boolean, -- a regiment of the holder could come back here now
}
export type Choice = { id: number, name: string, note: string, open: boolean }
export type Layout = {
	badges: { Rect }, -- in ROW's order
	status: Rect,
	panel: Rect,
	title: Rect,
	sub: Rect,
	cards: { Rect }, -- the camp, then ROW's order
}

-- The map's badges from left to right, their signs, and which are primary (drawn bigger), by node id.
HoldModel.ROW = {} :: { number }
HoldModel.ICON = {} :: { string }
HoldModel.PRIMARY = {} :: { [number]: boolean }

-- Takes them from the map that is played (Maps/Millfield's ROW, ICONS and NODES).
function HoldModel.use(map: any)
	HoldModel.ROW, HoldModel.ICON, HoldModel.PRIMARY = map.ROW, map.ICONS, {}
	for _, n in map.NODES do
		HoldModel.PRIMARY[n.id] = n.primary == true
	end
end

function HoldModel.parse(raw: any): Node?
	if type(raw) ~= "string" then
		return nil
	end
	local v: { number } = {}
	for _, part in string.split(raw, ",") do
		local n = tonumber(part)
		if n == nil then
			return nil
		end
		table.insert(v, n)
	end
	if #v ~= 6 then
		return nil
	end
	return { holder = v[1], banner = v[2], up = v[3], rate = v[4], contested = v[5] == 1, open = v[6] == 1 }
end

function HoldModel.upAt(n: Node, seconds: number): number
	return math.clamp(n.up + n.rate * math.max(seconds, 0), 0, 1)
end

-- The words under the ribbons: what the leading side gets, on its own plate, and the goal on the
-- other. Nobody ahead: "even" on the left, the goal on the right.
function HoldModel.under(worth1: number, worth2: number, tick: number, goal: number, short: boolean, s: any): { string }
	local diff = worth1 - worth2
	local first = (string.gsub(if short then s.ToPointsShort else s.ToPoints, "{n}", tostring(goal)))
	if diff == 0 then
		return { s.Even, first }
	end
	local gain = string.gsub(if short then s.GainShort else s.Gain, "{n}", tostring(math.abs(diff)))
	gain = string.gsub(gain, "{t}", tostring(tick))
	return if diff > 0 then { gain, first } else { first, gain }
end

-- What happens at the node my regiment stands in. nil: nothing to say (held and quiet).
function HoldModel.status(n: Node, side: number, s: any): string?
	if n.contested then
		return s.Contested
	end
	local mine = n.banner == side
	if n.rate > 0 and mine then
		return (string.gsub(s.Raising, "{n}", tostring(math.max(1, math.ceil((1 - n.up) / n.rate)))))
	elseif n.rate < 0 and n.banner ~= 0 and not mine then
		return (string.gsub(s.Lowering, "{n}", tostring(math.max(1, math.ceil(n.up / -n.rate)))))
	elseif n.holder == side then
		return s.Held
	end
	return nil
end

-- The node a regiment at (x, z) stands in.
function HoldModel.nodeAt(nodes: { any }, x: number, z: number, radius: number): number?
	for _, n in nodes do
		if (n.x - x) ^ 2 + (n.z - z) ^ 2 <= radius * radius then
			return n.id
		end
	end
	return nil
end

function HoldModel.choices(names: { [number]: string }, nodes: { [number]: Node }, side: number, s: any): { Choice }
	local out: { Choice } = { { id = 0, name = s.Camp, note = s.CampNote, open = true } }
	for _, id in HoldModel.ROW do
		local n = nodes[id]
		local ours = n ~= nil and n.holder == side
		table.insert(out, {
			id = id,
			name = names[id] or "",
			note = if not ours then s.NotOurs elseif n.open then s.NodeOpen else s.EnemyNear,
			open = ours and n.open,
		})
	end
	return out
end

function HoldModel.layout(l: BrassLayout.Layout, w: number, h: number): Layout
	local cx = w / 2
	local big = if l.touch then math.max(28, 44 * l.unit * 0.8) else 34 * l.unit
	local small, gap = big * 0.82, big * 0.26
	-- Under the count plates; on touch my own men's count hangs there first.
	local top = if l.touch then l.men.y + l.men.h + 3 else l.counts[1].y + l.counts[1].h + 5 * l.unit
	local badges: { Rect } = {}
	local wide = (#HoldModel.ROW - 1) * gap
	for _, id in HoldModel.ROW do
		wide += if HoldModel.PRIMARY[id] then big else small
	end
	local x = cx - wide / 2
	for _, id in HoldModel.ROW do
		local d = if HoldModel.PRIMARY[id] then big else small
		table.insert(badges, { x = x, y = top + (big - d) / 2, w = d, h = d })
		x += d + gap
	end
	local text = if l.touch then 15 else 11.5 * l.unit
	local status = { x = cx - 200, y = top + big + 4, w = 400, h = text * 2.4 }

	-- The panel stands where the order plates are: they have nobody to order just then. On touch it
	-- keeps between the thumbstick and the jump button, as the plates do.
	local lane = l.lane
	local pw = math.min(lane.right - lane.left - (if l.touch then 0 else 24), if l.touch then 620 else 480 * l.unit)
	local pad = pw * 0.035
	local cg = pw * 0.012
	local count = #HoldModel.ROW + 1
	local cw = math.min((pw - 2 * pad - (count - 1) * cg) / count, (pw - 2 * pad - 5 * cg) / 5)
	local ch = cw * (if l.touch then 0.95 else 1.08)
	local th, sh = text * 1.7, text * 1.4
	local ph = pad * 0.9 + th + sh + 6 + ch + pad
	local px, py = (lane.left + lane.right) / 2 - pw / 2, h - ph - (if l.touch then 8 else 12 * l.unit)
	local cards: { Rect } = {}
	local first = px + (pw - count * cw - (count - 1) * cg) / 2
	for k = 0, count - 1 do
		table.insert(cards, { x = first + k * (cw + cg), y = py + ph - pad - ch, w = cw, h = ch })
	end
	return {
		badges = badges,
		status = status,
		panel = { x = px, y = py, w = pw, h = ph },
		title = { x = px, y = py + pad * 0.9, w = pw, h = th },
		sub = { x = px, y = py + pad * 0.9 + th, w = pw, h = sh },
		cards = cards,
	}
end

return HoldModel
