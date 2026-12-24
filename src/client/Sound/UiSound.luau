--!strict
--[[
	UiSound: short sounds for buttons and messages. This is the silent stand-in; the sound branch has the
	real one with the same call.
]]

local UiSound = {}

export type Name = "click" | "confirm" | "deny" | "coin" | "reward" | "star" | "open" | "close"

function UiSound.play(_name: string) end

return UiSound
