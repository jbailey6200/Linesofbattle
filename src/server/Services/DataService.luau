--!strict
--[[
	DataService
	ProfileStore sessions, schema, migrations, save cadence, BindToClose.

	M0 stub. init() only wires references and never yields; start() may connect events and spawn loops.
]]

local DataService = {}

function DataService.init(_services: { [string]: any }) end

function DataService.start() end

return DataService
