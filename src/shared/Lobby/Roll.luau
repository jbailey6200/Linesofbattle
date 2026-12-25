--!strict
--[[
	Roll: one regiment's line of the player list (UI/PlayerList) as the server publishes it once a second, in the
	Workspace attribute Roll<regiment id>: "unit,kills,casualties,user id" (user id 0: a bot commands it). A player's
	line counts what happened while he commanded; a bot's, while a bot did. Pure (Lune and Roblox).
]]

local Roll = {}

export type Line = { unit: string, kills: number, lost: number, userId: number }

function Roll.write(l: Line): string
	return `{l.unit},{l.kills},{l.lost},{l.userId}`
end

function Roll.read(raw: any): Line?
	if type(raw) ~= "string" then
		return nil
	end
	local unit, kills, lost, id = string.match(raw, "^(%a+),(%d+),(%d+),(%-?%d+)$")
	if unit == nil then
		return nil
	end
	return {
		unit = unit,
		kills = tonumber(kills) :: number,
		lost = tonumber(lost) :: number,
		userId = tonumber(id) :: number,
	}
end

-- What a bot's regiment counts under in Lobby/KillTally, which goes by user id (Studio's test players have -1, -2...).
function Roll.botKey(regimentId: number): number
	return -1000000 - regimentId
end

return Roll
