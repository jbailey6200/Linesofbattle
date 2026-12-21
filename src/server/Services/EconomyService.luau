--!strict
--[[
	EconomyService
	The only writer of gold; logs every change with a reason code (SE-2).

	M0 stub. init() only wires references and never yields; start() may connect events and spawn loops.
]]

local EconomyService = {}

function EconomyService.init(_services: { [string]: any }) end

function EconomyService.start() end

return EconomyService
