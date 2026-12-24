--!strict
--[[
	SettingsController: the settings panel (UI/Lobby/SettingsPanel, Config/Settings). The camp's Settings
	button (CampController) and the battle's cog (BrassHud) open it. The values are Player attributes
	(SettingSound, ...) that the sound, smoke, camera and side colour code read and watch themselves.
]]

local LobbyPanels = require(script.Parent.Parent.UI.Lobby.LobbyPanels)
local SettingsPanel = require(script.Parent.Parent.UI.Lobby.SettingsPanel)

local SettingsController = {}

function SettingsController.init(_controllers: { [string]: any })
	LobbyPanels.register("Settings", SettingsPanel)
end

function SettingsController.start() end

return SettingsController
