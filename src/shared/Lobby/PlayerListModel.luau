--!strict
--[[
	PlayerListModel: the player list (Jeremy, Dec 25: "tab should bring up a list of players in the current battle,
	their unit and how many kills and casualties each has") as rows and design pixels, tested in Lune; UI/PlayerList
	draws it. One column for each side, my own first, most kills on top. In camp there is no battle: the players on
	the server and their ranks.
]]

local Ranks = require("./Ranks")
local Roll = require("./Roll")

local PlayerListModel = {}

export type Rect = { x: number, y: number, w: number, h: number }
export type Person = { userId: number, name: string, rank: number, side: number? }
export type Row = { name: string, rank: string, unit: string, kills: number, lost: number, me: boolean, bot: boolean }
export type Column = { side: number, rows: { Row }, kills: number, lost: number }
export type View = { battle: boolean, columns: { Column }, own: string }

PlayerListModel.W = 680
PlayerListModel.ROW = 36
PlayerListModel.HEAD = 62 -- the side's name and the headings
PlayerListModel.FOOT = 72 -- the totals and my own rank
local MARGIN, GAP = 20, 16

local ORDINALS = { "1st", "2nd", "3rd", "4th", "5th", "6th", "7th", "8th", "9th", "10th" }

local function comma(n: number): string
	return (string.gsub(string.reverse((string.gsub(string.reverse(tostring(n)), "(%d%d%d)", "%1,"))), "^,", ""))
end

-- "Lieutenant. 340 more experience to Captain."
function PlayerListModel.own(xp: number, strings: any): string
	local at = Ranks.of(xp)
	local nextOne = Ranks.LIST[at + 1]
	if nextOne == nil then
		return strings.format(strings.PlayerList.Top, { rank = Ranks.get(at).name })
	end
	return strings.format(
		strings.PlayerList.Next,
		{ rank = Ranks.get(at).name, n = comma(nextOne.xp - xp), next = nextOne.name }
	)
end

-- lines: regiment id -> its Roll line, empty in camp. xp: my own experience.
function PlayerListModel.view(
	lines: { [number]: Roll.Line },
	people: { Person },
	me: number,
	xp: number,
	strings: any
): View
	local byId: { [number]: Person } = {}
	for _, p in people do
		byId[p.userId] = p
	end
	local own = PlayerListModel.own(xp, strings)
	if next(lines) == nil then
		local columns: { Column } = {
			{ side = 0, rows = {}, kills = 0, lost = 0 },
			{ side = 0, rows = {}, kills = 0, lost = 0 },
		}
		local sorted = table.clone(people)
		table.sort(sorted, function(a: Person, b: Person): boolean
			if a.rank ~= b.rank then
				return a.rank > b.rank
			end
			return a.name < b.name
		end)
		for i, p in sorted do
			table.insert(columns[(i - 1) % 2 + 1].rows, {
				name = p.name,
				rank = Ranks.get(p.rank).name,
				unit = "",
				kills = 0,
				lost = 0,
				me = p.userId == me,
				bot = false,
			})
		end
		return { battle = false, columns = columns, own = own }
	end
	local mine = 1
	local columns: { Column } = {}
	for side = 1, 2 do
		columns[side] = { side = side, rows = {}, kills = 0, lost = 0 }
	end
	local ids: { number } = {}
	for id in lines do
		table.insert(ids, id)
	end
	table.sort(ids, function(a: number, b: number): boolean
		if lines[a].kills ~= lines[b].kills then
			return lines[a].kills > lines[b].kills
		end
		return a < b
	end)
	for _, id in ids do
		local l = lines[id]
		local side = if id % 2 == 1 then 1 else 2 -- (every roster's rule)
		local p = if l.userId ~= 0 then byId[l.userId] else nil
		if p and p.userId == me then
			mine = side
		end
		local c = columns[side]
		c.kills += l.kills
		c.lost += l.lost
		table.insert(c.rows, {
			name = if p
				then p.name
				else strings.format(
					strings.Labels.Ai[l.unit] or strings.Labels.Ai.Line,
					{ n = ORDINALS[id] or tostring(id) }
				),
			rank = if p then Ranks.get(p.rank).name else strings.PlayerList.Bot,
			unit = strings.PlayerList.Units[l.unit] or l.unit,
			kills = l.kills,
			lost = l.lost,
			me = p ~= nil and p.userId == me,
			bot = p == nil,
		})
	end
	if mine == 2 then
		columns = { columns[2], columns[1] }
	end
	return { battle = true, columns = columns, own = own }
end

function PlayerListModel.height(v: View): number
	local most = math.max(#v.columns[1].rows, #v.columns[2].rows, 1)
	return PlayerListModel.HEAD + most * PlayerListModel.ROW + PlayerListModel.FOOT
end

-- Where column c (1 or 2) stands, and its parts: name, unit, kills, casualties (x from the column's left).
function PlayerListModel.column(c: number): (number, number)
	local w = (PlayerListModel.W - 2 * MARGIN - GAP) / 2
	return MARGIN + (c - 1) * (w + GAP), w
end

PlayerListModel.PARTS = table.freeze({
	name = { x = 6, w = 132 },
	unit = { x = 140, w = 62 },
	kills = { x = 202, w = 40 },
	lost = { x = 242, w = 68 },
})

-- As large as fits, never over 1.3 of the design.
function PlayerListModel.scale(w: number, h: number, height: number): number
	return math.min((w - 12) / PlayerListModel.W, (h - 12) / height, 1.3)
end

return PlayerListModel
