--!strict
--[[
	AIService
	AI generals: thin wrapper around Sim/AIPlanner and Sim/AIPolicy.

	M0 stub. init() only wires references and never yields; start() may connect events and spawn loops.
]]

local AIService = {}

function AIService.init(_services: { [string]: any }) end

function AIService.start() end

return AIService
