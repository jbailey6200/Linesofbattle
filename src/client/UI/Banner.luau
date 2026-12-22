--!strict
--[[
	Match banner model (bible 10.1, 9.1 Results): what the top banner says for the match state.
	Pure, so Lune tests it; HudController draws it.
	- Deploy: "Battle starts in 0:24", and the Ready button.
	- Battle: the battle clock (time left).
	- Results: Victory / Defeat / Draw (from my side), why, both sides' losses, how long it lasted,
	  and "Next battle in 0:15".
]]

local Banner = {}

export type Input = {
	state: string?, -- "Deploy" | "Battle" | "Results"
	secondsLeft: number,
	ownSide: number?,
	winner: number?, -- 0 draw
	reason: string?,
	losses: { number }, -- by side
	lasted: number?, -- seconds
	ready: boolean,
	backIn: number?, -- seconds until my wiped-out regiment is back
}

export type View = { title: string, lines: { string }, showReady: boolean, readyText: string }

function Banner.clock(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

function Banner.view(i: Input, strings: any): View
	local m = strings.Match
	local function fmt(template: string, values: { [string]: any }): string
		return (strings.format(template, values))
	end
	local clock = Banner.clock(i.secondsLeft)
	if i.state == "Deploy" then
		return {
			-- Alone, Deploy waits for Ready (no clock to show).
			title = if i.secondsLeft > 600 then m.DeployWaiting else fmt(m.DeployEndsIn, { time = clock }),
			lines = {},
			showReady = true,
			readyText = if i.ready then m.ReadyWaiting else m.Ready,
		}
	elseif i.state == "Results" then
		local own = i.ownSide or 1
		local enemy = 3 - own
		local title = if i.winner == 0 then m.Draw elseif i.winner == own then m.Victory else m.Defeat
		local lines: { string } = {}
		-- Who it happened to: the loser, for tickets and routing.
		local loser = if i.winner == own then enemy else own
		local who = if loser == own then m.YourSide else m.EnemySide
		if i.reason == "tickets" then
			table.insert(lines, fmt(m.ReasonTickets, { side = who }))
		elseif i.reason == "routed" then
			table.insert(lines, fmt(m.ReasonRouted, { side = who }))
		elseif i.reason == "time" then
			table.insert(lines, m.ReasonTime)
		elseif i.reason == "points" then
			table.insert(lines, fmt(m.ReasonPoints, { side = if i.winner == own then m.YourSide else m.EnemySide }))
		end
		table.insert(lines, fmt(m.Losses, { own = i.losses[own] or 0, enemy = i.losses[enemy] or 0 }))
		if i.lasted then
			table.insert(lines, fmt(m.Lasted, { time = Banner.clock(i.lasted) }))
		end
		table.insert(lines, fmt(m.NextBattleIn, { time = clock }))
		return { title = title, lines = lines, showReady = false, readyText = "" }
	end
	if i.backIn and i.backIn > 0 then
		return {
			title = fmt(m.RegimentDown, { time = Banner.clock(i.backIn) }),
			lines = {},
			showReady = false,
			readyText = "",
		}
	end
	return { title = fmt(m.BattleTime, { time = clock }), lines = {}, showReady = false, readyText = "" }
end

return Banner
