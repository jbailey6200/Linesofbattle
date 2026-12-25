--!strict
--[[
	Settings: what a player can change in the settings panel, with its default. Saved in the profile
	(`settings`), checked on the server with Settings.clean, and put on the Player as attributes named
	ATTRIBUTE .. key ("SettingSound"), which is where the client's controllers read and watch them.
]]

export type Def = { key: string, default: number | boolean }

local Settings = {}

Settings.ATTRIBUTE = "Setting"

Settings.LIST = table.freeze({
	table.freeze({ key = "Sound", default = 0.8 }), -- battle and camp sound, 0 to 1
	table.freeze({ key = "Music", default = 0.6 }), -- 0 to 1
	table.freeze({ key = "Buttons", default = 0.6 }), -- button and message sounds, 0 to 1
	table.freeze({ key = "Smoke", default = true }), -- false: thin smoke, for slow devices
	table.freeze({ key = "Shake", default = true }), -- camera shake on a charge's impact
	table.freeze({ key = "SideColors", default = false }), -- true: blue and orange instead of blue and red
}) :: { Def }

function Settings.get(key: any): Def?
	for _, def in Settings.LIST do
		if def.key == key then
			return def
		end
	end
	return nil
end

-- The value to store for a key, or nil when the key or the value is not allowed.
function Settings.clean(key: any, value: any): (number | boolean)?
	local def = Settings.get(key)
	if def == nil or type(value) ~= type(def.default) then
		return nil
	end
	if type(value) == "number" then
		if value ~= value then
			return nil
		end
		return math.floor(math.clamp(value, 0, 1) * 100 + 0.5) / 100
	end
	return value
end

return table.freeze(Settings)
