--!strict
--[[
	CampaignBattle: how a campaign battle goes into the server's ordinary one, and what it leaves
	behind. Pure Luau, so tests/Campaign.spec.luau covers what the services do with it.
	- finish: BattleService's last step on a battle's config. No override (every camp battle): the
	  config is left exactly as it is.
	- override: the change CampaignService passes: the scenario's own regiments, ground, nodes, camps,
	  tickets and ai, on the battle's own seed, balance and stat tiers. Its context comes with it.
	- bare: the node attributes of the map's crossings that are not in play (no banner hangs there).
	- leftovers: every Workspace attribute the battle set, to clear once it is over, so the next vote and
	  march out start clean. BARE for a node (the clients keep the last banner on nil), else nil.
]]

local Scenario = require("./Scenario")

local CampaignBattle = {}

CampaignBattle.BARE = "0,0,0,0,0,0" -- a node with no banner (HoldMode.publish's row)

function CampaignBattle.finish(config: any, override: ((config: any) -> ())?)
	if override then
		override(config)
	end
end

export type Slot = { ctx: Scenario.Ctx? }

-- mine: what the player's own regiments carry and their stars (his line infantry's; nil: as issued).
function CampaignBattle.override(
	def: any,
	isHuman: ((number) -> boolean)?,
	mine: Scenario.Mine?
): ((config: any) -> (), Slot)
	local slot: Slot = { ctx = nil }
	return function(config: any)
		local own, ctx = Scenario.build(def, {
			seed = config.seed,
			balance = config.balance,
			statTiers = config.statTiers,
			isHuman = isHuman,
			mine = mine,
		})
		for k, v in own do
			config[k] = v
		end
		config.refill = nil -- (the scenario sends its player's regiments fresh men itself: Scenario.refit)
		config.respawnAs = nil -- (nobody changes his unit type when he comes back)
		slot.ctx = ctx
	end,
		slot
end

-- The regiments the player commands, in the order of their buttons.
function CampaignBattle.playerRegiments(def: any): { number }
	local ids: { number } = {}
	for _, line in def.regiments do
		if line.player then
			table.insert(ids, line.id)
		end
	end
	return ids
end

function CampaignBattle.bare(def: any): { [string]: string }
	local out: { [string]: string } = {}
	for _, n in Scenario.map(def).NODES :: { any } do
		if table.find(def.nodes, n.id) == nil then
			out[`Node{n.id}`] = CampaignBattle.BARE
		end
	end
	return out
end

-- Name -> the value to leave, false for none (nil).
function CampaignBattle.leftovers(def: any): { [string]: string | boolean }
	local out: { [string]: string | boolean } = {}
	for _, name in
		{
			"CampaignEndsAt",
			"CampaignName",
			"CampaignGoal",
			"CampaignTimer",
			"CampaignWave",
			"CampaignRefit",
			"CampaignBattle",
			"CampaignScene",
			"CampaignFallen",
			"CampaignFallenUntil",
			"Tickets1",
			"Tickets2",
			"TicketsFull",
			"Points1",
			"Points2",
			"PointsToWin",
			"Worth1",
			"Worth2",
		}
	do
		out[name] = false
	end
	for _, line in def.regiments do
		for _, name in { "RegimentBack", "RegimentFresh", "RegimentLapsed", "Stakes", "Staking" } do
			out[`{name}{line.id}`] = false
		end
	end
	for _, n in Scenario.map(def).NODES :: { any } do
		out[`Node{n.id}`] = CampaignBattle.BARE
	end
	return out
end

return CampaignBattle
