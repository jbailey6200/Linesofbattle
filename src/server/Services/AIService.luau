--!strict
--[[
	AIService (bible 7.8): the AI generals, a thin wrapper round Sim/AIPlanner.
	BattleService asks it for the Sim's ai hook when a battle starts: one planner for every side
	that has a regiment no player commands. A side whose regiments all have players gets none.
	M1: the prototype has one player regiment per side, so with one player on the server the AI
	plays side 2; regiments with an owner are left alone (the planner skips them).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

ReplicatedStorage:WaitForChild("Shared", 10)
local AIPlanner = require(ReplicatedStorage.Shared.Sim.AIPlanner)

local AIService = {}

local planners: { AIPlanner.Planner } = {}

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

function AIService.init(_services: { [string]: any }) end

function AIService.start() end

return AIService
