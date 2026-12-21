--!strict
--[[
	CameraController
	RTS camera: pan, zoom, rotate, snap-to-regiment.

	M0 stub. init() only wires references and never yields; start() may connect events and spawn loops.
]]

local CameraController = {}

function CameraController.init(_controllers: { [string]: any }) end

function CameraController.start() end

return CameraController
