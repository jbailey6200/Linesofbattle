--!strict
--[[
	Current: the map this server plays. The game mode picks it, once, when the server starts:
	workspace attribute GameMode "TakeAndHold" gives Millfield, anything else (or none) the hill of
	Standard mode. Same interface as HillField, so `require(Maps.Current)` takes its place anywhere;
	without the attribute that changes nothing.
	GameMode is set in the place, or by the server before anything requires this, so clients have it
	with their first copy of the workspace.
]]

local HillField = require("./HillField")
local Millfield = require("./Millfield")

local Current: any = if workspace:GetAttribute("GameMode") == "TakeAndHold" then Millfield else HillField

return Current
