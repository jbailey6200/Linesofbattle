--!strict
--[[
	PlayerList: draws the player list from Lobby/PlayerListModel (its words and sizes): a column for each side in its
	colour, a row for each regiment with the officer and his rank, the unit, kills and casualties, mine picked out,
	and my own rank along the foot. It takes no clicks, so orders go on under it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

ReplicatedStorage:WaitForChild("Shared", 10)
local Model = require(ReplicatedStorage.Shared.Lobby.PlayerListModel)
local Strings = require(ReplicatedStorage.Shared.Strings)
local Kit = require(script.Parent.Lobby.Kit)
local SideColors = require(script.Parent.SideColors)

local PlayerList = {}

local S: any = (Strings :: any).PlayerList
local FAINT = Color3.fromRGB(84, 62, 36)
local P = Model.PARTS

local function words(
	parent: Instance,
	text: string,
	r: { x: number, y: number, w: number, h: number },
	size: number,
	colour: Color3,
	bold: boolean?,
	align: Enum.TextXAlignment?
)
	local l = Kit.label(parent, text, size, colour, bold)
	l.Position = UDim2.fromOffset(r.x, r.y)
	l.Size = UDim2.fromOffset(r.w, r.h)
	l.TextXAlignment = align or Enum.TextXAlignment.Left
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.TextWrapped = false
end

local function band(parent: Instance, x: number, y: number, w: number, h: number, colour: Color3, clear: number)
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = colour
	f.BackgroundTransparency = clear
	f.Position = UDim2.fromOffset(x, y)
	f.Size = UDim2.fromOffset(w, h)
	f.Parent = parent
	return f
end

-- Draws the whole list anew into `frame`, which is made W x height.
function PlayerList.draw(parent: Instance, v: Model.View): Frame
	local h = Model.height(v)
	local frame = Kit.panel(parent, "panelParchment", UDim2.fromOffset(Model.W, h))
	frame.Name = "List"
	local right = Enum.TextXAlignment.Right
	for c, column in v.columns do
		local x, w = Model.column(c)
		local colour = if column.side > 0 then SideColors.get("strong", column.side) else Kit.NAVY
		if v.battle or c == 1 then
			local headW = if v.battle then w else Model.W - 2 * x -- (in camp one heading over both columns)
			local head = band(frame, x, 14, headW, 24, colour, 0)
			local title = if v.battle then SideColors.name(column.side, Strings) else S.Camp
			words(head, title, { x = 8, y = 2, w = headW - 16, h = 20 }, 16, Kit.TEXT, true)
		end
		if v.battle then
			local y = 40
			words(frame, S.Unit, { x = x + P.unit.x, y = y, w = P.unit.w, h = 18 }, 13, FAINT, true)
			words(frame, S.Kills, { x = x + P.kills.x, y = y, w = P.kills.w, h = 18 }, 13, FAINT, true, right)
			words(frame, S.Lost, { x = x + P.lost.x, y = y, w = P.lost.w, h = 18 }, 13, FAINT, true, right)
		end
		for i, r in column.rows do
			local y = Model.HEAD + (i - 1) * Model.ROW
			if r.me then
				band(frame, x, y, w, Model.ROW, Kit.BRASS, 0.55)
			elseif i % 2 == 0 then
				band(frame, x, y, w, Model.ROW, FAINT, 0.9)
			end
			local ink = if r.bot then FAINT else Kit.INK
			local nameW = if v.battle then P.name.w else w - 12
			words(frame, r.name, { x = x + P.name.x, y = y + 2, w = nameW, h = 18 }, 16, ink, not r.bot)
			words(frame, r.rank, { x = x + P.name.x, y = y + 19, w = nameW, h = 15 }, 13, FAINT)
			if v.battle then
				local mid, rh = y + 8, 20
				words(frame, r.unit, { x = x + P.unit.x, y = mid, w = P.unit.w, h = rh }, 14, ink)
				words(
					frame,
					tostring(r.kills),
					{ x = x + P.kills.x, y = mid, w = P.kills.w, h = rh },
					17,
					ink,
					true,
					right
				)
				words(
					frame,
					tostring(r.lost),
					{ x = x + P.lost.x, y = mid, w = P.lost.w, h = rh },
					17,
					ink,
					true,
					right
				)
			end
		end
		if v.battle then
			local y = h - Model.FOOT + 4
			band(frame, x, y, w, 1, FAINT, 0.2)
			words(frame, S.Total, { x = x + P.name.x, y = y + 4, w = P.name.w, h = 20 }, 15, Kit.INK, true)
			local k = { x = x + P.kills.x, y = y + 4, w = P.kills.w, h = 20 }
			words(frame, tostring(column.kills), k, 17, Kit.INK, true, right)
			local lost = { x = x + P.lost.x, y = y + 4, w = P.lost.w, h = 20 }
			words(frame, tostring(column.lost), lost, 17, Kit.INK, true, right)
		end
	end
	local own = { x = 20, y = h - 38, w = Model.W - 40, h = 22 }
	words(frame, v.own, own, 15, Kit.INK, true, Enum.TextXAlignment.Center)
	return frame
end

-- Two heads and shoulders, for the button beside the chat.
function PlayerList.icon(parent: Instance)
	for i, at in { { x = 27, y = 12, k = 0.85 }, { x = 18, y = 13, k = 1 } } do
		local colour = if i == 1 then Color3.fromRGB(165, 165, 170) else Color3.new(1, 1, 1)
		local function part(x: number, y: number, w: number, h: number, round: number)
			local f = band(parent, x, y, w, h, colour, 0)
			Kit.corner(f, round)
		end
		local s = 8 * at.k
		part(at.x - s / 2, at.y, s, s, 8)
		part(at.x - 7 * at.k, at.y + s + 1.5, 14 * at.k, 9 * at.k, 5)
	end
end

return PlayerList
