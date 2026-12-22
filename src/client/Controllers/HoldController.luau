--!strict
--[[
	HoldController: Take and Hold on the client (docs/take-and-hold.md). Does nothing in Standard mode.
	- Reads the nodes from the workspace attributes as they change, and remembers when, so banners
	  glide between the server's two updates a second.
	- Moves the banners each frame; HudController asks for the rest four times a second.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local BuildingKit = require(ReplicatedStorage.Shared.Maps.BuildingKit)
local Current = require(ReplicatedStorage.Shared.Maps.Current)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Strings = require(ReplicatedStorage.Shared.Strings)
local TakeAndHold = require(ReplicatedStorage.Shared.Config.TakeAndHold)
local HoldHud = require(script.Parent.Parent.UI.HoldHud)
local HoldModel = require(script.Parent.Parent.UI.HoldModel)
local NodeBanners = require(script.Parent.Parent.Render.NodeBanners)

local HoldController = {}

local on = Workspace:GetAttribute("GameMode") == "TakeAndHold"
local nodes: { [number]: HoldModel.Node } = {}
local readAt: { [number]: number } = {}
local hud: HoldHud.Handles? = nil

function HoldController.on(): boolean
	return on
end

local function read(id: number)
	local n = HoldModel.parse(Workspace:GetAttribute(`Node{id}`))
	if n then
		nodes[id], readAt[id] = n, os.clock()
	end
end

local function number(name: string): number
	local v = Workspace:GetAttribute(name)
	return if type(v) == "number" then v else 0
end

-- The points of both sides, the goal, and the words for the plates under the ribbons.
function HoldController.score(): ({ number }, number, { string })
	local goal = number("PointsToWin")
	if goal == 0 then
		goal = TakeAndHold.pointsToWin
	end
	local short = if hud then hud.touch else false
	local under =
		HoldModel.under(number("Worth1"), number("Worth2"), TakeAndHold.tickSeconds, goal, short, (Strings :: any).Hold)
	return { number("Points1"), number("Points2") }, goal, under
end

-- The nodes for the map, coloured by the banner that hangs there.
function HoldController.marks(): { { x: number, z: number, side: number } }
	local out = {}
	for _, n in Current.NODES do
		local now = nodes[n.id]
		table.insert(out, { x = n.x, z = n.z, side = if now then now.banner else 0 })
	end
	return out
end

-- Four times a second in battle (HudController). at: my regiment, nil while it is down. True while
-- the respawn panel is up.
function HoldController.update(inBattle: boolean, side: number, at: Vector3?, backIn: number?, eye: Vector3): boolean
	local h = hud
	if h == nil then
		return false
	end
	HoldHud.visible(h, inBattle)
	if not inBattle then
		return false
	end
	local now = os.clock()
	local current: { [number]: HoldModel.Node } = {}
	for id, n in nodes do
		local copy = table.clone(n)
		copy.up = HoldModel.upAt(n, now - readAt[id])
		current[id] = copy
	end
	return HoldHud.update(h, {
		nodes = current,
		points = { number("Points1"), number("Points2") },
		side = side,
		standing = if at then HoldModel.nodeAt(Current.NODES, at.X, at.Z, TakeAndHold.radius) else nil,
		backIn = backIn,
		eye = eye,
	})
end

function HoldController.init(_: { [string]: any }) end

function HoldController.start()
	if not on then
		return
	end
	NodeBanners.build()
	for _, n in Current.NODES do
		read(n.id)
		Workspace:GetAttributeChangedSignal(`Node{n.id}`):Connect(function()
			read(n.id)
		end)
	end
	hud = HoldHud.build(
		Players.LocalPlayer:WaitForChild("PlayerGui", 10) :: Instance,
		Current.NODES,
		function(n: any): Vector3
			return Vector3.new(n.x, Current.height(n.x, n.z) + BuildingKit.POLE_HEIGHT + 6, n.z)
		end,
		function(id: number)
			Remotes.event("RespawnAt"):FireServer(id)
		end
	)
	RunService.PreRender:Connect(function()
		local camera = Workspace.CurrentCamera
		if camera == nil then
			return
		end
		local now, eye = os.clock(), camera.CFrame.Position
		for id, n in nodes do
			NodeBanners.set(id, n.banner, HoldModel.upAt(n, now - readAt[id]), now, eye)
		end
	end)
end

return HoldController
