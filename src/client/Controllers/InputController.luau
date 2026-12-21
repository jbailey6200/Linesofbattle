--!strict
--[[
	InputController
	Touch, mouse and gamepad to order intents (state machine, 9.2).

	M0 stub. init() only wires references and never yields; start() may connect events and spawn loops.
]]

local InputController = {}

function InputController.init(_controllers: { [string]: any }) end

function InputController.start() end

return InputController
