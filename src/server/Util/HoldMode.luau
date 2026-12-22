--!strict
--[[
	HoldMode: the server's side of Take and Hold (Jeremy Dec 22). On when the place's workspace
	attribute GameMode is "TakeAndHold" (Maps/Current goes by the same one); otherwise every function
	here says nil or does nothing, and Standard mode runs as it always has.
	- roster: the regiments of a match, at the map's STARTS.
	- battle: what the battle needs besides them (nodes and rules, the map's grid).
	- publish: the score and the banners as workspace attributes, for the HUD and the flags. What each
	  one means: docs/take-and-hold.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local Map = require(ReplicatedStorage.Shared.Maps.Current)
local Objectives = require(ReplicatedStorage.Shared.Sim.Objectives)
local TakeAndHold = require(ReplicatedStorage.Shared.Config.TakeAndHold)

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

function HoldMode.roster(strength: number, tiers: { number }): { any }?
	if not on then
		return nil
	end
	local specs = {}
	each(function(id, side, k, horse)
		local at = Map.STARTS[side][k]
		table.insert(specs, {
			id = id,
			side = side,
			role = if horse then "Cavalry" else "Line",
			strength = if horse then HORSE else strength,
			x = at.x,
			z = at.z,
			facing = at.facing,
			tier = tiers[side],
		})
	end)
	return specs
end

-- Changes a battle's config (Sim/Battle) to this mode's.
function HoldMode.battle(config: any)
	if on then
		config.grid = Map.grid()
		config.hold = Objectives.new(Map.NODES, TakeAndHold)
	end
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
				"%d,%d,%.2f,%.3f,%d",
				Objectives.holder(n),
				n.banner,
				n.up,
				n.rate,
				if n.contested then 1 else 0
			)
		)
	end
end

return HoldMode
