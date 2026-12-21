--!strict
--[[
	SnapshotController
	Receives snapshots, interpolates 200 ms behind, time sync. Owns the one RenderStepped loop.

	M0 stub. init() only wires references and never yields; start() may connect events and spawn loops.
]]

local SnapshotController = {}

function SnapshotController.init(_controllers: { [string]: any }) end

function SnapshotController.start() end

return SnapshotController
