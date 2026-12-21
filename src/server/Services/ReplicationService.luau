--!strict
--[[
	ReplicationService
	Packs snapshots (buffer), deaths and events; full snapshot for joiners.

	M0 stub. init() only wires references and never yields; start() may connect events and spawn loops.
]]

local ReplicationService = {}

function ReplicationService.init(_services: { [string]: any }) end

function ReplicationService.start() end

return ReplicationService
