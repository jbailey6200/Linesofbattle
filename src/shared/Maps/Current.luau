--!strict
--[[
	Current: the map this server plays. The game mode picks it, once, when the server starts:
	workspace attribute GameMode "TakeAndHold" gives Millfield, "UnitTest" the unit testing ground
	(TestGround), anything else (or none) the hill of Standard mode. Same interface as HillField, so
	`require(Maps.Current)` takes its place anywhere; without the attribute that changes nothing.
	GameMode is set in the place, or by the server before anything requires this, so clients have it
	with their first copy of the workspace.
]]

local HillField = require("./HillField")
local Millfield = require("./Millfield")
local TestGround = require("./TestGround")

local mode = workspace:GetAttribute("GameMode")
local Current: any = if mode == "TakeAndHold" then Millfield elseif mode == "UnitTest" then TestGround else HillField

return Current
