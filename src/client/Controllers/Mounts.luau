--!strict
--[[
	Mounts
	Horses: rider weld, gaits from speed, LOD (8B.5).

	M0 stub. init() only wires references and never yields; start() may connect events and spawn loops.
]]

local Mounts = {}

function Mounts.init(_controllers: { [string]: any }) end

function Mounts.start() end

return Mounts
