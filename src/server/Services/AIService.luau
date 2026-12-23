--!strict
--[[
	AIService (bible 7.8): the AI generals, a thin wrapper round Sim/AIPlanner.
	BattleService asks it for the Sim's ai hook when a battle starts: one planner for every side
	that has a regiment no player commands. A side whose regiments all have players gets none.
	M1: the prototype has one player regiment per side, so with one player on the server the AI
	plays side 2; regiments with an owner are left alone (the planner skips them).
	Take and Hold: about 3 times a second each player whose regiment has a place in a brigade of his
	side's general gets it on MyPlace (docs/take-and-hold.md), for the ghost line on his grass.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

ReplicatedStorage:WaitForChild("Shared", 10)
local AIPlanner = require(ReplicatedStorage.Shared.Sim.AIPlanner)
local HoldPlanner = require(ReplicatedStorage.Shared.Sim.HoldPlanner)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Strings = require(ReplicatedStorage.Shared.Strings)

local AIService = {}

local PLACE_EVERY = 3 -- ticks (10 Hz) between MyPlace messages

local services: { [string]: any } = {}
local planners: { AIPlanner.Planner } = {}
local placed: { [Player]: boolean } = {} -- sent a place last time (so "none" goes once)

-- The ai hook for a new battle. isHuman(regimentId) says whether a player commands it.
function AIService.hookFor(seed: number, sides: { number }, isHuman: (number) -> boolean): (state: any) -> ()
	planners = {}
	for _, side in sides do
		local p = AIPlanner.new(side, seed)
		p.skip = isHuman
		table.insert(planners, p)
	end
	return AIPlanner.hook(planners)
end

function AIService.planners(): { AIPlanner.Planner }
	return planners
end

-- The place in its side's line of the regiment `id` (a player's too), its brigade's objective, and
-- the brigade.
function AIService.placeOf(state: any, id: number): (any?, any?, any?)
	local side: number? = nil
	for _, r in state.regiments do
		if r.id == id then
			side = if r.strength > 0 then r.side else nil
		end
	end
	if side == nil then
		return nil, nil, nil
	end
	for _, p in planners do
		if p.side == side and p.brigades then
			for _, b in p.brigades :: { any } do
				local slot = b.slots[id]
				if slot then
					return slot, b.objective, b
				end
			end
		end
	end
	return nil, nil, nil
end

-- MyPlace to every player: (x, z, facing, node, kind, band, words) from the map origin as snapshots
-- send them, or a single `false` once when he no longer has one. band and words only for his own
-- pair (he leads it): its Odds band and a short line of what it is doing, else "".
local function sendPlaces(state: any)
	local battle = services.MatchService.getState() == "Battle"
	local remote = Remotes.unreliable("MyPlace")
	local ox, oz = services.ReplicationService.originX(), services.ReplicationService.originZ()
	for _, player in Players:GetPlayers() do
		local id = services.OrderService.regimentOf(player)
		local slot, objective, brigade = nil, nil, nil
		if battle and id then
			slot, objective, brigade = AIService.placeOf(state, id)
		end
		if slot then
			local o: any = objective or {}
			local band, words = "", ""
			if brigade and brigade.player == id then
				band = brigade.band or ""
				words = HoldPlanner.pairWords(brigade, id :: number, (Strings :: any).Hold) or ""
			end
			remote:FireClient(player, slot.x - ox, slot.z - oz, slot.facing, o.node or 0, o.kind or "", band, words)
			placed[player] = true
		elseif placed[player] then
			remote:FireClient(player, false)
			placed[player] = nil
		end
	end
end

function AIService.init(s: { [string]: any })
	services = s
end

function AIService.start()
	services.BattleService.onTick(function(state: any)
		if state.tick % PLACE_EVERY == 0 and #planners > 0 then
			sendPlaces(state)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		placed[player] = nil
	end)
end

return AIService
