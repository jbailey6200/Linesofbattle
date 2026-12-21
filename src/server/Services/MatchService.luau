--!strict
--[[
	MatchService
	Server loop: Camp, Deploy, Battle, Results; join, leave, AFK; slots. Started last.

	M0 stub. init() only wires references and never yields; start() may connect events and spawn loops.
]]

local MatchService = {}

function MatchService.init(_services: { [string]: any }) end

function MatchService.start() end

return MatchService
