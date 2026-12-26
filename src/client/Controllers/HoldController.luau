--!strict
--[[
	HoldController: Take and Hold on the client (docs/take-and-hold.md). Does nothing in Standard mode.
	- Reads the nodes from the workspace attributes as they change, and remembers when, so banners
	  glide between the server's two updates a second.
	- Moves the banners each frame; HudController asks for the rest four times a second.
	- My place beside my partner in the AI's pair (the MyPlace remote): a bright line on the grass,
	  labelled "Your place", where my regiment's front should stand (Render/PlaceLine), gone while I
	  stand on it, and a gold ring
	  round my brigade's objective's badge. Nothing while I have no place, my regiment is down or it
	  isn't the Battle.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local BuildingKit = require(ReplicatedStorage.Shared.Maps.BuildingKit)
local Current = require(ReplicatedStorage.Shared.Maps.Current)
local Formations = require(ReplicatedStorage.Shared.Sim.Formations)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Strings = require(ReplicatedStorage.Shared.Strings)
local TakeAndHold = require(ReplicatedStorage.Shared.Config.TakeAndHold)
local HoldHud = require(script.Parent.Parent.UI.HoldHud)
local UIConfig = require(script.Parent.Parent.UI.UIConfig)
local HoldModel = require(script.Parent.Parent.UI.HoldModel)
local NodeBanners = require(script.Parent.Parent.Render.NodeBanners)
local SceneCast = require(script.Parent.Parent.Render.SceneCast)
local PlaceLine = require(script.Parent.Parent.Render.PlaceLine)
local Theme = require(script.Parent.Parent.UI.Theme)

local HoldController = {}

local on = Workspace:GetAttribute("GameMode") == "TakeAndHold"
local nodes: { [number]: HoldModel.Node } = {}
local readAt: { [number]: number } = {}
local following: { RBXScriptConnection } = {} -- the Node<id> attributes of this map
local hud: HoldHud.Handles? = nil
local controllers: { [string]: any } = {}

-- My place, as MyPlace last gave it (from the map origin, as snapshots), and when.
type Place = { x: number, z: number, facing: number, node: number, kind: string, band: string, words: string }
local place: Place? = nil
local placeAt = 0
local PLACE_STALE = 2 -- seconds without word: the place is gone (a lost "none")
local GHOST = 0.3 -- the line's transparency while I'm off my place (it must show through smoke; 3 studs wide now, so a little fainter on the ground)
local FADE = 0.4 -- seconds to fade in or out
local LAY_EVERY = 0.25 -- seconds between laying the line again
local ghost = 1 -- the line's transparency now
local ghostWant = 1
local laidAt = 0
local laid = false

-- Take and Hold is on for the battle now: the place's mode, unless the field camp's vote chose
-- Standard for this battle (Workspace MatchMode).
function HoldController.on(): boolean
	return on and Workspace:GetAttribute("MatchMode") ~= "Standard"
end

-- Hides the node badges (a Standard battle in the field camp, where update isn't called).
function HoldController.hide()
	if hud then
		HoldHud.visible(hud, false)
	end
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
	if Workspace:GetAttribute("MatchMode") == "Campaign" then
		-- A campaign battle has no points: your ribbon is the reserve, the enemy's is always full.
		local left, full = number("Tickets1"), math.max(number("TicketsFull"), 1)
		local C: any = Strings.Campaign
		return { left, full }, full, { Strings.format(C.Reserve, { n = math.floor(left) }), C.Attack }
	end
	local goal = number("PointsToWin")
	if goal == 0 then
		goal = TakeAndHold.pointsToWin
	end
	local short = if hud then hud.touch else false
	local under =
		HoldModel.under(number("Worth1"), number("Worth2"), TakeAndHold.tickSeconds, goal, short, (Strings :: any).Hold)
	return { number("Points1"), number("Points2") }, goal, under
end

-- The line about my pair for the HUD ("With the 3rd: Even, firing on the 4th"), "" with none.
function HoldController.pairWords(): string
	local p = place
	if p == nil or os.clock() - placeAt >= PLACE_STALE then
		return ""
	end
	return p.words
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
		-- (a campaign battle has no points: its ribbons go by the plates under them)
		points = if Workspace:GetAttribute("MatchMode") == "Campaign"
			then nil
			else { number("Points1"), number("Points2") },
		side = side,
		standing = if at then HoldModel.nodeAt(Current.NODES, at.X, at.Z, TakeAndHold.radius) else nil,
		backIn = backIn,
		eye = eye,
	})
end

-- Ground height for the place line: the terrain (or Ground part) under it, else the map's.
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
local function groundY(x: number, z: number): number
	local hit = Workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -800, 0), groundParams)
	return if hit then hit.Position.Y else Current.height(x, z)
end

-- Lays (or clears) the place line and sets the objective's ring; a few times a second.
local function layPlace(now: number)
	local p = place
	local info = controllers.SnapshotController.info()
	local id = Players.LocalPlayer:GetAttribute("RegimentId")
	local pose = if type(id) == "number" then controllers.SnapshotController.poses()[id] else nil
	local have = p ~= nil
		and now - placeAt < PLACE_STALE
		and Workspace:GetAttribute("MatchState") == "Battle"
		and info ~= nil
		and pose ~= nil
		and pose.strength > 0
		-- Testing only, like the line about my pair (Jeremy Dec 23): UIConfig.AI_PLAN_LINE or ShowAIPlan.
		and (UIConfig.AI_PLAN_LINE or Workspace:GetAttribute("ShowAIPlan") == true)
	if hud then
		HoldHud.objective(hud, if have and p and p.node > 0 then p.node else nil)
	end
	if not have or p == nil or info == nil or pose == nil then
		ghostWant = 1
		return
	end
	local x, z = p.x + info.originX, p.z + info.originZ
	local there = PlaceLine.onPlace(pose.x + info.originX, pose.z + info.originZ, pose.facing, x, z, p.facing)
	ghostWant = if there then 1 else GHOST
	if not there or laid then
		local width = PlaceLine.width(pose.strength, pose.spacing, Formations.FILE_SPACING)
		PlaceLine.draw(PlaceLine.segments(x, z, p.facing, width), Theme.Belt.Pipeclay, groundY)
		PlaceLine.fade(ghost)
		laid = true
	end
end

-- Each frame: fades the line towards what layPlace wants, and clears it once faded.
local function stepPlace(now: number, dt: number)
	if now - laidAt >= LAY_EVERY then
		laidAt = now
		layPlace(now)
	end
	if ghost ~= ghostWant then
		local step = dt * (1 - GHOST) / FADE
		ghost = if ghost < ghostWant then math.min(ghostWant, ghost + step) else math.max(ghostWant, ghost - step)
		PlaceLine.fade(ghost)
	end
	if laid and ghostWant >= 1 and ghost >= 1 then
		PlaceLine.draw({}, Theme.Belt.Pipeclay, groundY)
		laid = false
	end
end

function HoldController.init(c: { [string]: any })
	controllers = c
end

-- What hangs on the map's nodes: the cloths, the badges and the node attributes; again when the map
-- changes.
local function mapUp()
	for _, c in following do
		c:Disconnect()
	end
	table.clear(following)
	table.clear(nodes)
	table.clear(readAt)
	HoldModel.use(Current)
	NodeBanners.build()
	for _, n in Current.NODES do
		read(n.id)
		table.insert(
			following,
			Workspace:GetAttributeChangedSignal(`Node{n.id}`):Connect(function()
				read(n.id)
			end)
		)
	end
	if hud then
		HoldHud.destroy(hud)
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
end

function HoldController.start()
	if not on then
		return
	end
	PlaceLine.LABEL = (Strings :: any).Hold.YourPlace
	mapUp()
	Current.changed(mapUp)
	local list: { Instance } = { Workspace.Terrain }
	local ground = Workspace:FindFirstChild("Ground")
	if ground then
		table.insert(list, ground)
	end
	groundParams.FilterDescendantsInstances = list
	Remotes.unreliable("MyPlace").OnClientEvent
		:Connect(function(x: any, z: any, facing: any, node: any, kind: any, band: any, words: any)
			if type(x) == "number" and type(z) == "number" and type(facing) == "number" then
				place = {
					x = x,
					z = z,
					facing = facing,
					node = if type(node) == "number" then node else 0,
					kind = if type(kind) == "string" then kind else "",
					band = if type(band) == "string" then band else "",
					words = if type(words) == "string" then words else "",
				}
				placeAt = os.clock()
			else
				place = nil
			end
		end)
	RunService.PreRender:Connect(function(dt: number)
		stepPlace(os.clock(), dt)
		local camera = Workspace.CurrentCamera
		if camera == nil then
			return
		end
		local now, eye = os.clock(), camera.CFrame.Position
		for id, n in nodes do
			local up = SceneCast.hoist(id) or HoldModel.upAt(n, now - readAt[id])
			NodeBanners.set(id, n.banner, up, now, eye)
		end
	end)
end

return HoldController
