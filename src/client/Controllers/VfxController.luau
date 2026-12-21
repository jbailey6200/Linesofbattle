--!strict
--[[
	VfxController
	Smoke, flashes, sound, pooled emitters, caps.

	M0 stub. init() only wires references and never yields; start() may connect events and spawn loops.
]]

local VfxController = {}

function VfxController.init(_controllers: { [string]: any }) end

function VfxController.start() end

return VfxController
