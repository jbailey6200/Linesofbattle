--!strict
--[[
	HoldMode: the server's side of Take and Hold (Jeremy Dec 22). On when the place's workspace
	attribute GameMode is "TakeAndHold" (Maps/Current goes by the same one); otherwise every function
	here says nil or does nothing, and Standard mode runs as it always has.
	- roster: the regiments of a match, at the map's STARTS.
	- battle: what the battle needs besides them (nodes and rules, the map's grid).
	- listen: a player's choice of where his wiped-out regiment comes back (the RespawnAt remote).
	- publish: the score and the banners as workspace attributes, for the HUD and the flags. What each
	  one means: docs/take-and-hold.md.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local Map = require(ReplicatedStorage.Shared.Maps.Current)
local BattleMode = require(ReplicatedStorage.Shared.Sim.BattleMode)
local Objectives = require(ReplicatedStorage.Shared.Sim.Objectives)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local TakeAndHold = require(ReplicatedStorage.Shared.Config.TakeAndHold)
local Lobby = require(ReplicatedStorage.Shared.Config.Lobby)
local Catalog = require(ReplicatedStorage.Shared.Config.Catalog)
local LobbyRules = require(ReplicatedStorage.Shared.Sim.LobbyRules)
local SimpleBots = require(ReplicatedStorage.Shared.Sim.SimpleBots)
local LobbyMode = require(script.Parent.LobbyMode)

local HoldMode = {}

local HORSE = 30 -- men in a regiment of cavalry

local on = Workspace:GetAttribute("GameMode") == "TakeAndHold"

function HoldMode.on(): boolean
	return on
end

function HoldMode.battleSeconds(): number?
	return if on then TakeAndHold.battleSeconds else nil
end

-- Regiment ids run 1, 3, 5... on side 1 and 2, 4, 6... on side 2, foot first.
local function each(f: (id: number, side: number, k: number, horse: boolean) -> ())
	local roster = TakeAndHold.roster
	for k = 1, roster.foot + roster.horse do
		for side = 1, 2 do
			f((k - 1) * 2 + side, side, k, k > roster.foot)
		end
	end
end

-- The regiments players may command, in the order they are handed out.
function HoldMode.playerRegiments(): { number }?
	if not on then
		return nil
	end
	local ids = {}
	each(function(id)
		table.insert(ids, id)
	end)
	return ids
end

-- The camp's march out sets this (regiment id -> unit type) just before the battle is built.
HoldMode.lobbyRoles = nil :: { [number]: string }?
-- ... and this (regiment id -> skill -> stars) from the marching players' experience.
HoldMode.lobbyTiers = nil :: { [number]: { [string]: number } }?

-- ... and this (regiment id -> its weapons and their tiers, ShopService.armsFor). The rest are bots: SimpleBots.arms.
HoldMode.lobbyArms = nil :: { [number]: { arms: { [string]: string }, tiers: { [string]: number } } }?

function HoldMode.roster(strength: number, tiers: { number }): { any }?
	if not on then
		return nil
	end
	if LobbyMode.on() then
		-- The camp's 5 v 5: each marching player's own unit type (HoldMode.lobbyRoles), line bots, and one
		-- light infantry bot a side (SimpleBots.campRoles, Dec 24).
		local roles = SimpleBots.campRoles(HoldMode.lobbyRoles, Lobby.regimentsPerSide)
		local specs = LobbyRules.roster(Map.STARTS, strength, tiers, Lobby :: any, roles, HORSE)
		for _, spec in specs :: { any } do
			spec.tiers = HoldMode.lobbyTiers and HoldMode.lobbyTiers[spec.id]
			spec.strength = Catalog.UNITS[spec.role].men
			local his = HoldMode.lobbyArms and HoldMode.lobbyArms[spec.id]
			if his then
				spec.arms, spec.armTiers = his.arms, his.tiers
			else
				spec.arms = SimpleBots.arms(spec.id, spec.role)
			end
		end
		return specs
	end
	local specs = {}
	local roster = TakeAndHold.roster
	local lineUps = {}
	for side = 1, 2 do
		lineUps[side] = TakeAndHold.lineUp(Map.STARTS[side], roster.foot, roster.horse, roster.light)
	end
	each(function(id, side, k, horse)
		local at = lineUps[side][k]
		table.insert(specs, {
			id = id,
			side = side,
			role = at.role, -- 2 Line, 1 Light (paired with the horse), 1 Cavalry
			strength = if horse then HORSE else strength,
			x = at.x,
			z = at.z,
			facing = at.facing,
			tier = tiers[side],
		})
	end)
	return specs
end

-- Changes a battle's config (Sim/Battle) to this mode's: the village's grid always, nodes only in
-- Take and Hold (the camp's vote may have chosen Standard).
function HoldMode.battle(config: any)
	if on then
		BattleMode.apply(config, Map, TakeAndHold, LobbyMode.holdNow())
	end
end

-- A node's id, or 0 for a camp. It counts for the next time the regiment comes back; if that node
-- isn't open by then, the regiment comes back as if nothing had been chosen.
function HoldMode.listen(services: { [string]: any })
	if not on then
		return
	end
	local last: { [Player]: number } = {}
	Remotes.event("RespawnAt").OnServerEvent:Connect(function(player: Player, choice: any)
		local t = os.clock()
		if t - (last[player] or -math.huge) < 0.2 then
			return
		end
		last[player] = t
		local state = services.BattleService.current()
		local id = services.OrderService.regimentOf(player)
		if state == nil or state.hold == nil or id == nil or type(choice) ~= "number" then
			return
		end
		if choice ~= 0 and Objectives.node(state.hold, choice) == nil then
			return
		end
		for _, r in state.regiments do
			if r.id == id then
				r.respawnNode = choice
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		last[player] = nil
	end)
end

local function set(name: string, value: any)
	if Workspace:GetAttribute(name) ~= value then
		Workspace:SetAttribute(name, value)
	end
end

-- Twice a second (MatchService).
function HoldMode.publish(state: any)
	local hold = state.hold
	if hold == nil then
		return
	end
	local a, b = Objectives.worth(hold)
	set("Points1", hold.points[1])
	set("Points2", hold.points[2])
	set("PointsToWin", hold.rules.pointsToWin)
	set("Worth1", a)
	set("Worth2", b)
	for _, n in hold.nodes do
		set(
			`Node{n.id}`,
			string.format(
				"%d,%d,%.2f,%.3f,%d,%d",
				Objectives.holder(n),
				n.banner,
				n.up,
				n.rate,
				if n.contested then 1 else 0,
				if n.held and Objectives.canRespawn(state, n, n.banner) then 1 else 0
			)
		)
	end
end

return HoldMode
