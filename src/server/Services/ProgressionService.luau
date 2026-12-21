--!strict
--[[
	ProgressionService
	XP, skill XP, officer rank, honors, battle rewards (idempotent per battle id).

	M0 stub. init() only wires references and never yields; start() may connect events and spawn loops.
]]

local ProgressionService = {}

function ProgressionService.init(_services: { [string]: any }) end

function ProgressionService.start() end

return ProgressionService
