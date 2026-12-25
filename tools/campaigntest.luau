--!strict
--[[
	campaigntest (Dec 25): whole campaign battles (Config/Campaigns, Campaign/Scenario) with bots on
	both sides, the player's regiment too, as a stand-in for a person.
	  lune run tools/campaigntest [campaign = valley_road] [battle = bridge] [seeds = 8] [first seed = 1]
	A line a battle: won or lost and why, when, stars, your side's losses against the reserve, the
	enemy's losses, when a crossing first fell; then the totals.
	CAMPAIGN_IDLE=1: the player's regiment gets no orders at all, like a person who does nothing.
]]

local process = require("@lune/process")

local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local CampaignBattle = require("../src/shared/Campaign/CampaignBattle")
local Campaigns = require("../src/shared/Config/Campaigns")
local Objectives = require("../src/shared/Sim/Objectives")
local Scenario = require("../src/shared/Campaign/Scenario")
local StatTiers = require("../src/shared/Config/StatTiers")

local CAMPAIGN = process.args[1] or "valley_road"
local BATTLE = process.args[2] or "bridge"
local SEEDS = tonumber(process.args[3]) or 8
local FIRST = tonumber(process.args[4]) or 1

local def = Campaigns.battle(CAMPAIGN, BATTLE)
assert(def and not def.planned, `no playable battle {CAMPAIGN}/{BATTLE}`)

local player = CampaignBattle.playerRegiment(def)

local function clock(t: number): string
	return string.format("%d:%02d", t // 60, t % 60)
end

local wins, stars, length = 0, 0, 0
local reasons: { [string]: number } = {}
for seed = FIRST, FIRST + SEEDS - 1 do
	local real = os.clock()
	local s, ctx = Scenario.start(def, {
		seed = seed * 7919,
		balance = Balance,
		statTiers = StatTiers,
		isHuman = if process.env.CAMPAIGN_IDLE
			then function(id: number): boolean
				return id == player
			end
			else nil,
	})
	local firstFell: number? = nil
	local respawns = 0
	local o: Scenario.Outcome? = nil
	while o == nil do
		for _, e in Battle.step(s) :: { any } do
			if e.kind == "Respawn" then
				respawns += 1
			end
		end
		if process.env.CAMPAIGN_TRACE and s.tick % 150 == 0 then
			local row = {}
			for _, g in s.regiments do
				if g.side == 2 and not ctx.released[g.id] then
					continue
				end
				table.insert(
					row,
					string.format(
						"%d%s %s%d (%.0f,%.0f)%s",
						g.id,
						string.sub(g.role, 1, 1),
						if ctx.held[g.id] then "*" else "",
						g.strength,
						g.x,
						g.z,
						string.sub(g.moraleState, 1, 2)
					)
				)
			end
			print(`  {clock(s.time)} t{s.tickets[1]}  {table.concat(row, "  ")}`)
		end
		if firstFell == nil and ctx.fell then
			firstFell = s.time
		end
		o = Scenario.outcome(ctx, s)
	end
	local r = o :: Scenario.Outcome
	local held = {}
	for _, n in (s.hold :: any).nodes do
		table.insert(held, `{n.name} {Objectives.holder(n)}`)
	end
	print(
		string.format(
			"seed %d: %s (%s) at %s, %d stars, lost %d of %d, enemy lost %d, %d comebacks, first fell %s, end %s  [%.1f s]",
			seed,
			if r.won then "WON" else "lost",
			r.reason,
			clock(s.time),
			r.stars,
			s.lost[1],
			def.reserve,
			s.lost[2],
			respawns,
			if firstFell then clock(firstFell) else "never",
			table.concat(held, ", "),
			os.clock() - real
		)
	)
	wins += if r.won then 1 else 0
	stars += r.stars
	length += s.time
	reasons[r.reason] = (reasons[r.reason] or 0) + 1
end
local parts = {}
for k, v in reasons do
	table.insert(parts, `{k} {v}`)
end
table.sort(parts)
print(
	string.format(
		"won %d of %d, %.1f stars a battle, %s average; %s",
		wins,
		SEEDS,
		stars / SEEDS,
		clock(length // SEEDS),
		table.concat(parts, ", ")
	)
)
