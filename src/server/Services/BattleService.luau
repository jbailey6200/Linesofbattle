--!strict
--[[
	BattleService
	Owns one Battle: map load, 10 Hz tick loop calling Sim/Battle, tickets, objectives, end.

	M0 stub. init() only wires references and never yields; start() may connect events and spawn loops.
]]

local BattleService = {}

function BattleService.init(_services: { [string]: any }) end

function BattleService.start() end

return BattleService
