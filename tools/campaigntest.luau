--!strict
--[[
	campaigntest (Dec 25): whole campaign battles (Config/Campaigns, Campaign/Scenario) with bots on
	both sides, the player's regiment too, as a stand-in for a person.
	  lune run tools/campaigntest [campaign = valley_road] [battle = bridge] [seeds = 8] [first seed = 1]
	A line a battle: won or lost and why, when, stars, your side's losses against the reserve, the
	enemy's losses, when a crossing first fell; then the totals.
	CAMPAIGN_PLAYER=idle: the player's regiment gets no orders at all, like a person who does nothing.
	CAMPAIGN_PLAYER=fight: a simple person: goes to the crossing that needs him most, stands behind it to
	fire, charges an enemy on it and goes back to be filled up when worn; with several regiments he does it with each in turn. Idle should
	lose, fight should mostly win.
	CAMPAIGN_BRAVE=1: he goes back to be filled up with an enemy on him too, and stays there while he waits.
	CAMPAIGN_ZONE=off: no circles of spawn protection round your camps; 90: another size (SpawnZone.RADIUS).
	CAMPAIGN_PLAYER=one: as fight, but only ever with his first regiment (is switching worth it?).
]]

local process = require("@lune/process")

local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local CampaignBattle = require("../src/shared/Campaign/CampaignBattle")
local Campaigns = require("../src/shared/Config/Campaigns")
local Objectives = require("../src/shared/Sim/Objectives")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local Scenario = require("../src/shared/Campaign/Scenario")
local StatTiers = require("../src/shared/Config/StatTiers")

local CAMPAIGN = process.args[1] or "valley_road"
local BATTLE = process.args[2] or "bridge"
local SEEDS = tonumber(process.args[3]) or 8
local FIRST = tonumber(process.args[4]) or 1

local PLAYER = process.env.CAMPAIGN_PLAYER
local BRAVE = process.env.CAMPAIGN_BRAVE == "1"
local ZONE = process.env.CAMPAIGN_ZONE

local def = Campaigns.battle(CAMPAIGN, BATTLE)
assert(def and not def.planned, `no playable battle {CAMPAIGN}/{BATTLE}`)

local mine = CampaignBattle.playerRegiments(def)

local function clock(t: number): string
	return string.format("%d:%02d", t // 60, t % 60)
end

type Fighter = { id: number, node: any, sent: string, at: number }

local function able(r: any): boolean
	return RegimentSim.isAlive(r) and r.goneAt == nil and r.moraleState ~= "Broken" and r.moraleState ~= "Spent"
end

local function gap(r: any, x: number, z: number): number
	local cx, cz = RegimentSim.center(r)
	return RegimentSim.distance(cx, cz, x, z)
end

-- Once a second, the fighting player's orders to one of his regiments.
local function fight(f: Fighter, s: any, ctx: Scenario.Ctx)
	local player = f.id
	local r = Battle.regiment(s, player) :: any
	if not able(r) or r.charge or r.brawl then
		f.sent = ""
		return
	end
	local stage = Scenario.stage(def, s.time)
	local nodes: { any } = {}
	for _, n in (s.hold :: any).nodes do
		if table.find(stage.nodes, n.id) then
			table.insert(nodes, n)
		end
	end
	local need: { [any]: number } = {}
	for _, n in nodes do
		need[n] = if Objectives.holder(n) ~= 1 then 40 else 0
		for _, q in s.regiments do
			if q.id == player or not able(q) then
				continue
			end
			if q.side == 2 and ctx.released[q.id] and gap(q, n.x, n.z) < 300 then
				need[n] += q.strength
			elseif q.side == 1 and q.role ~= "Artillery" and gap(q, n.x, n.z) < 130 then
				need[n] -= q.strength
			end
		end
	end
	if f.node == nil or table.find(nodes, f.node) == nil then
		-- A new stage (or the start): to the nearest.
		f.node = nodes[1]
		for _, n in nodes do
			if gap(r, n.x, n.z) < gap(r, f.node.x, f.node.z) then
				f.node = n
			end
		end
	end
	for _, n in nodes do
		local lost = Objectives.holder(n) == 2 and Objectives.holder(f.node) ~= 2
		if n ~= f.node and (need[n] > need[f.node] + 10 or lost) then
			f.node = n
			break
		end
	end
	local n = f.node
	local cx, cz = RegimentSim.center(r)
	-- Worn, and nobody near: back to be filled up (Scenario.REFIT; `fight` only with nobody near).
	if r.refillAt and f.sent == "refit" and r.strength < 0.9 * r.startingStrength then
		return -- fresh men are joining it
	end
	if r.strength < Scenario.REFIT * r.startingStrength then
		local far = true
		for _, e in s.regiments do
			far = far and (BRAVE or not (e.side == 2 and able(e) and gap(e, cx, cz) < 200))
		end
		local spot, best = nil :: any, math.huge
		for _, c in s.camps[1] do
			if gap(r, c.x, c.z) < best then
				spot, best = c, gap(r, c.x, c.z)
			end
		end
		if far and spot and #nodes >= #mine then
			if f.sent ~= "refit" then
				f.sent, f.at = "refit", s.time
				Battle.order(s, player, { kind = "Move", x = spot.x, z = spot.z, facing = 0 })
			end
			return
		end
	end
	local target, near = nil :: any, 110
	for _, e in s.regiments do
		if e.side == 2 and able(e) then
			local d = gap(e, cx, cz)
			local _, ez = RegimentSim.center(e)
			local worth = gap(e, n.x, n.z) < 75 or e.strength < r.strength * 0.6
			if d < near and ez < n.z + 80 and worth and r.strength > e.strength * 0.7 then
				target, near = e, d
			end
		end
	end
	if target and f.sent ~= "charge" then
		f.sent, f.at = "charge", s.time
		Battle.order(s, player, { kind = "Charge", targetId = target.id })
	elseif s.time - f.at > 3 then
		-- Two of his at one place stand side by side.
		local x = n.x
		for i, id in mine do
			if #nodes < #mine and id == player then
				x += (i - (#mine + 1) / 2) * 60
			end
		end
		local z = n.z - (if Objectives.holder(n) ~= 1 then 10 else 45)
		local key = `{n.id},{x},{z}`
		if key ~= f.sent then
			f.sent, f.at = key, s.time
			if gap(r, x, z) > 100 then
				Battle.order(s, player, { kind = "Pace", run = true })
			end
			Battle.order(s, player, { kind = "Move", x = x, z = z, facing = 0 })
		end
	end
end

local wins, stars, length = 0, 0, 0
local reasons: { [string]: number } = {}
for seed = FIRST, FIRST + SEEDS - 1 do
	local real = os.clock()
	local s, ctx = Scenario.start(def, {
		seed = seed * 7919,
		balance = Balance,
		statTiers = StatTiers,
		isHuman = if PLAYER
			then function(id: number): boolean
				return table.find(mine, id) ~= nil
			end
			else nil,
	})
	if ZONE then
		s.spawnZone = tonumber(ZONE) -- (off: nil)
	end
	local fighters: { Fighter } = {}
	for i, id in mine do
		if PLAYER == "fight" or (PLAYER == "one" and i == 1) then
			table.insert(fighters, { id = id, node = nil, sent = "", at = -math.huge })
		end
	end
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
		if s.tick % 10 == 0 then
			for _, f in fighters do
				fight(f, s, ctx)
			end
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
