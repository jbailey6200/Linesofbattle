--!strict
--[[
	BoardPanel (docs/lobby-panels.md "Leaderboard"): enemy soldiers killed by your regiment while you
	commanded it. Two lists, this week (from Monday UTC) and all time: the top 10 and your own place,
	or your own count if you're outside the stored list. Asks the server (FetchBoard) on open; the
	server answers from its 2-minute cache.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Calendar = require(ReplicatedStorage.Shared.Lobby.Calendar)
local Kit = require(script.Parent.Kit)
local LobbyState = require(script.Parent.LobbyState)

local Strings = require(ReplicatedStorage.Shared.Strings)
local TimeWords = require(script.Parent.Parent.TimeWords)

local BoardPanel = {}

local S: any = (Strings :: any).Board

function BoardPanel.build(root: Frame, panels: any): any
	local frame = panels.frame(root, S.Title)
	local which = "week"
	local latest: any = nil
	local list = Kit.panel(frame, "panelParchment", UDim2.fromOffset(676, 256), UDim2.fromOffset(22, 124))
	local rows = Instance.new("Frame")
	rows.BackgroundTransparency = 1
	rows.Size = UDim2.new(1, -24, 1, -16)
	rows.Position = UDim2.fromOffset(12, 8)
	rows.Parent = list
	local own = Kit.label(frame, "", Kit.TEXT_SIZE, Kit.TEXT, true)
	own.Size = UDim2.fromOffset(676, 30)
	own.Position = UDim2.fromOffset(22, 384)
	own.TextXAlignment = Enum.TextXAlignment.Left

	local resets = Kit.label(frame, "", 16, Kit.DIM)
	resets.Size = UDim2.fromOffset(330, 52)
	resets.Position = UDim2.fromOffset(368, 64)
	resets.TextXAlignment = Enum.TextXAlignment.Right

	local function draw()
		Kit.clear(rows)
		-- When this week's list starts again (Monday 00:00 UTC).
		local now = workspace:GetServerTimeNow()
		local ends = Calendar.weekEnds(Calendar.weekId(now))
		resets.Visible = which == "week"
		resets.Text = Strings.format(S.Resets, { time = TimeWords.span(ends - now, Strings.Time) })
		local v = latest
		if v == nil then
			local wait = Kit.label(rows, S.Reading, Kit.TEXT_SIZE, Kit.INK)
			wait.Size = UDim2.fromScale(1, 0.2)
			return
		end
		local board = if which == "week" then v.week else v.allTime
		local top = board.top
		local rowH = 24
		local half = 5
		for i, row in top do
			local col = if i <= half then 0 else 1
			local y = ((i - 1) % half) * (rowH + 22)
			local line = Instance.new("Frame")
			line.BackgroundTransparency = 1
			line.Size = UDim2.new(0.5, -10, 0, rowH + 16)
			line.Position = UDim2.new(col * 0.5, col * 10, 0, y)
			line.Parent = rows
			local rank = Kit.label(line, `{i}.`, Kit.TEXT_SIZE, Kit.INK, true)
			rank.Size = UDim2.new(0, 36, 1, 0)
			rank.TextXAlignment = Enum.TextXAlignment.Right
			local name = Kit.label(line, tostring(row.name), Kit.TEXT_SIZE, Kit.INK)
			name.Size = UDim2.new(1, -130, 1, 0)
			name.Position = UDim2.fromOffset(44, 0)
			name.TextXAlignment = Enum.TextXAlignment.Left
			local kills = Kit.label(line, Kit.comma(row.kills), Kit.TEXT_SIZE, Kit.INK, true)
			kills.Size = UDim2.new(0, 80, 1, 0)
			kills.Position = UDim2.new(1, -80, 0, 0)
			kills.TextXAlignment = Enum.TextXAlignment.Right
		end
		if #top == 0 then
			local none = Kit.label(rows, if v.empty then S.NoStore else S.None, Kit.TEXT_SIZE, Kit.INK)
			none.Size = UDim2.fromScale(1, 0.3)
			none.Position = UDim2.fromScale(0, 0.35)
		end
		local kills = Kit.comma(board.kills or 0)
		own.Text = if board.rank
			then Strings.format(S.YouRank, { rank = board.rank, n = kills })
			else Strings.format(if (board.kills or 0) > 0 and not v.empty then S.Outside else S.You, { n = kills })
	end

	local setTab: (string) -> () = function(_name: string) end
	local function pick(name: string)
		which = name
		setTab(name)
		draw()
	end
	setTab = Kit.tabs(
		frame,
		{ "week", "allTime" },
		{ week = S.Week, allTime = S.AllTime },
		UDim2.fromOffset(330, 52),
		UDim2.fromOffset(22, 64),
		pick
	)
	LobbyState.board(function(view: any)
		if type(view) == "table" and type(view.week) == "table" and type(view.allTime) == "table" then
			latest = view
			draw()
		end
	end)
	return {
		show = function(arg: any?)
			pick(if arg == "allTime" then "allTime" else which)
			LobbyState.fetchBoard()
		end,
	}
end

return BoardPanel
