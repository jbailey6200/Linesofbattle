--!strict
--[[
	BoardPanel (docs/lobby-panels.md "Leaderboard"): enemy soldiers killed by your regiment while you
	commanded it. Two lists, this week (from Monday UTC) and all time: the top 10 and your own place,
	or your own count if you're outside the stored list. Asks the server (FetchBoard) on open; the
	server answers from its 2-minute cache.
]]

local Kit = require(script.Parent.Kit)
local LobbyState = require(script.Parent.LobbyState)

local BoardPanel = {}

function BoardPanel.build(root: Frame, panels: any): any
	local frame = panels.frame(root, "Top kills")
	local which = "week"
	local latest: any = nil
	local list = Kit.panel(frame, "panelParchment", UDim2.fromOffset(676, 264), UDim2.fromOffset(22, 116))
	local rows = Instance.new("Frame")
	rows.BackgroundTransparency = 1
	rows.Size = UDim2.new(1, -24, 1, -16)
	rows.Position = UDim2.fromOffset(12, 8)
	rows.Parent = list
	local own = Kit.label(frame, "", Kit.TEXT_SIZE, Kit.TEXT, true)
	own.Size = UDim2.fromOffset(676, 30)
	own.Position = UDim2.fromOffset(22, 384)
	own.TextXAlignment = Enum.TextXAlignment.Left

	local function draw()
		Kit.clear(rows)
		local v = latest
		if v == nil then
			local wait = Kit.label(rows, "Reading the rolls...", Kit.TEXT_SIZE, Kit.INK)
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
			local none = Kit.label(
				rows,
				if v.empty then "No rolls kept in this test place." else "No kills on the rolls yet. Be the first.",
				Kit.TEXT_SIZE,
				Kit.INK
			)
			none.Size = UDim2.fromScale(1, 0.3)
			none.Position = UDim2.fromScale(0, 0.35)
		end
		local kills = Kit.comma(board.kills or 0)
		own.Text = if board.rank
			then `You: {board.rank}. with {kills} kills`
			else `You: {kills} kills{if (board.kills or 0) > 0 and not v.empty then " (outside the top 50)" else ""}`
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
		{ week = "This week", allTime = "All time" },
		UDim2.fromOffset(330, 44),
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
