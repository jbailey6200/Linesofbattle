--!strict
--[[
	Current: the map this server plays now, with the same interface as every map (HillField), so
	`require(Maps.Current)` takes its place anywhere. The game mode picks the first one, when the
	server starts: workspace attribute GameMode "TakeAndHold" gives Millfield, "UnitTest" the unit
	testing ground (TestGround), anything else (or none) the hill of Standard mode. GameMode is set in
	the place, or by the server before anything requires this, so clients have it with their first copy
	of the workspace.

	The camp's vote may change the map between battles (MAPS): MapService calls `use`, builds the
	ground and says so in the workspace attribute BattleMap, which the clients follow. So read
	Current.NODES, Current.height and the rest when you need them; what is worked out from them ahead of
	time is worked out again in a `changed` callback.
]]

local RunService = game:GetService("RunService")

local FrozenLake = require("./FrozenLake")
local HillField = require("./HillField")
local Millfield = require("./Millfield")
local Pinewood = require("./Pinewood")
local Ridge = require("./Ridge")
local Rivercross = require("./Rivercross")
local TestGround = require("./TestGround")

-- The Take and Hold maps the vote offers (Config/Lobby.choices), by name.
local MAPS: { [string]: any } = {
	Millfield = Millfield,
	Rivercross = Rivercross,
	Ridge = Ridge,
	Pinewood = Pinewood,
	FrozenLake = FrozenLake,
}

local mode = workspace:GetAttribute("GameMode")
local listeners: { () -> () } = {}
local meta = {
	__index = (if mode == "TakeAndHold"
		then MAPS[workspace:GetAttribute("BattleMap") :: any] or Millfield
		elseif mode == "UnitTest" then TestGround
		else HillField) :: any,
}
local Current: any = setmetatable({}, meta :: any)

-- Changes the map; false if it is this one already, or there is none of that name.
function Current.use(name: any): boolean
	local map = MAPS[name]
	if map == nil or map == meta.__index then
		return false
	end
	meta.__index = map
	for _, f in listeners do
		f()
	end
	return true
end

-- f runs after every change of map.
function Current.changed(f: () -> ())
	table.insert(listeners, f)
end

if RunService:IsClient() and mode == "TakeAndHold" then
	workspace:GetAttributeChangedSignal("BattleMap"):Connect(function()
		Current.use(workspace:GetAttribute("BattleMap"))
	end)
end

return Current
