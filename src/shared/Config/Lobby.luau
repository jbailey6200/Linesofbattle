--!strict
--[[
	Lobby: every number of the field camp and its server loop (docs/lobby-design.md, Jeremy Dec 23).
	Nothing secret. The rules are Sim/LobbyRules; the server runs them in MatchService, LobbyService.

	On in Take and Hold (Workspace GameMode "TakeAndHold") unless the place sets the Workspace
	attribute Lobby = false; never in Standard mode or the unit testing ground.
]]

local Lobby = {
	campSeconds = 60, -- the countdown in camp, from the end of the last battle (no Ready cut)
	resultsSeconds = 10, -- the first part of it shows the last battle's result
	lastPlaySeconds = 120, -- no Play in the last 2 minutes of the battle's clock
	regimentsPerSide = 5, -- always 5 v 5: bots fill what players don't take
	maxPerSide = 4, -- 8 players at most, so every side keeps at least one bot
	maxPlayers = 8,
	maxLead = 2, -- players one side may have over the other so that friends fight together
	marchSeconds = 5, -- the countdown once everyone in camp has pressed "march now"
	warnSeconds = 15, -- a player with a panel open is warned this long before the march out
	-- The camp clearing's middle: far off the battlefield (the maps are +-600), so neither shows
	-- from the other; its ground is at y = 0.
	originX = 5200,
	originZ = 0,
	half = 110, -- the clearing is about 220 x 220 studs
	requests = { maxRequests = 3, windowSeconds = 2 }, -- Play, Leave, Vote and March now, per player
	voteClosesAt = 10, -- seconds left in the countdown when the vote closes
	-- What the vote draws from (docs/lobby-panels.md): each mode on each map (Maps/Current.MAPS). Each
	-- camp is offered this many of them, on different maps (LobbyRules.offer).
	offers = 3,
	choices = table.freeze({
		table.freeze({ id = 1, mode = "TakeAndHold", map = "Millfield" }),
		table.freeze({ id = 2, mode = "Standard", map = "Millfield" }),
		table.freeze({ id = 3, mode = "TakeAndHold", map = "Rivercross" }),
		table.freeze({ id = 4, mode = "Standard", map = "Rivercross" }),
		table.freeze({ id = 5, mode = "TakeAndHold", map = "Ridge" }),
		table.freeze({ id = 6, mode = "Standard", map = "Ridge" }),
		table.freeze({ id = 7, mode = "TakeAndHold", map = "Pinewood" }),
		table.freeze({ id = 8, mode = "Standard", map = "Pinewood" }),
		table.freeze({ id = 9, mode = "TakeAndHold", map = "FrozenLake" }),
		table.freeze({ id = 10, mode = "Standard", map = "FrozenLake" }),
	}),
}

-- Is the lobby on, for these Workspace attributes?
function Lobby.onFor(gameMode: any, flag: any): boolean
	return gameMode == "TakeAndHold" and flag ~= false
end

return table.freeze(Lobby)
