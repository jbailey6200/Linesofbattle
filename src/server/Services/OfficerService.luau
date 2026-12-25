--!strict
--[[
	OfficerService (bible 8.7, 8B.5, 12.3): each player's officer, and the server side of Follow.
	- The officer is the player's Character: a standard R6 Humanoid (built from a default
	  HumanoidDescription), on foot for line and light, mounted for cavalry and artillery. The horse
	  is part of the model: horse_basic at 0.75 scale, every part massless and non-colliding, welded
	  under the root so the rider's seat sits on its SaddleAttachment, with HipHeight raised to the
	  saddle. He can't be hurt and blocks nothing.
	- Free (default, Jeremy Dec 21): the officer is the player's own avatar, a normal Roblox
	  character he walks with WASD under Roblox's own third-person camera, owned by his client so it
	  responds at once. He starts behind his regiment at each battle and may walk anywhere; the
	  regiment holds where it is ordered. Every 0.5 s the server checks the reported position
	  (OfficerRules: walk speed x1.3, map clamp, no rivers) and only snaps him back on a teleport.
	- Follow (the regiment's Follow order): the same, and the checked point feeds the Sim
	  (Battle.setFollowPoint), so the regiment marches after him.
	- Dec 24: the checked point also tells the Sim whether he stands by his regiment, which then loads
	  faster (Battle.setOfficer, Balance.officer; clients see the snapshot's officerNear flag), and
	  mounted he is as fast as his regiment is now, up to its charge (OfficerRules.topSpeed).
	- "OfficerMode" (Free / Follow) is a server-set Player attribute.
	- With several regiments (a campaign battle) he stays where he is when his orders go to another one;
	  goTo takes him to it. Each of his regiments he stands by loads faster, and follows him if told to.
	AI regiments have no officer model.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local Battle = require(ReplicatedStorage.Shared.Sim.Battle)
local Current = require(ReplicatedStorage.Shared.Maps.Current)
local OfficerRules = require(ReplicatedStorage.Shared.Net.OfficerRules)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Kit = require(script.Parent.Parent.Util.Kit)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)
local Balance = require(ServerStorage.Balance)

local OfficerService = {}

local MAP_HALF = 1600
local REJOIN = 60 -- studs: farther than this from his regiment when it comes back, he goes to it
local ROOT_UP = 3 -- an R6 root stands 3 studs above the ground at HipHeight 0

export type Officer = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	mounted: boolean,
	hipHeight: number,
	mode: "Free" | "Follow",
	battleId: number, -- the battle he was last placed in (a new round puts him back at his regiment)
	regimentId: number,
	watched: { number }, -- every regiment told where he stands
	regimentDown: boolean, -- his regiment is wiped out and waits to come back
	fastUntil: number?, -- the position check allows fastSpeed until then (his top speed just dropped)
	fastSpeed: number?,
	devAt: any?, -- the DevOfficerAt value last applied (Studio test spot)
}

local services: { [string]: any } = {}
local officers: { [Player]: Officer } = {}
local building: { [Player]: boolean } = {}
local retryAt: { [Player]: number } = {} -- after a failed avatar load: wait before trying again
local RETRY_SECONDS = 10
local checked: { [Player]: OfficerRules.Checked } = {}
local elapsed = 0
local glassLimiter = RateLimiter.new({ maxRequests = 6, windowSeconds = 1 })

local function setControls(player: Player, on: boolean)
	player.DevComputerMovementMode = if on
		then Enum.DevComputerMovementMode.UserChoice
		else Enum.DevComputerMovementMode.Scriptable
	player.DevTouchMovementMode = if on
		then Enum.DevTouchMovementMode.UserChoice
		else Enum.DevTouchMovementMode.Scriptable
	player.DevEnableMouseLock = false -- Shift is the spyglass
end

local function quiet(part: BasePart)
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
end

-- Seats the rider on horse_basic (scaled), welded under the root. Returns the HipHeight to use.
local function mount(model: Model, root: BasePart): number
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local source = assets and assets:FindFirstChild("Horses") and (assets :: any).Horses:FindFirstChild("horse_basic")
	if source == nil or not source:IsA("Model") then
		return 0
	end
	local horse = source:Clone()
	horse.Name = "Horse"
	horse:ScaleTo(OfficerRules.HORSE_SCALE)
	local saddle = horse:FindFirstChild("SaddleAttachment", true) :: Attachment?
	local pivot = horse:GetPivot()
	-- Measure from the hooves (the lowest visible part), not the pivot.
	local lowest = math.huge
	for _, d in horse:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 1 then
			lowest = math.min(lowest, d.Position.Y - d.Size.Y / 2)
		end
	end
	local bottom = if lowest < math.huge then lowest - pivot.Position.Y else 0
	local saddleLocal = if saddle
		then pivot:PointToObjectSpace(saddle.WorldPosition)
		else Vector3.new(0, 4.8 + bottom, 0)
	local hip = OfficerRules.hipHeight(saddleLocal.Y - bottom)
	-- Saddle under the seat, hooves on the ground (the ground is ROOT_UP + hip below the root).
	local rootCF = root.CFrame
	horse:PivotTo(rootCF * CFrame.new(-saddleLocal.X, -(ROOT_UP + hip) - bottom, -saddleLocal.Z))
	-- Weld every horse part to the officer's root, so the horse rides with him as one rigid piece
	-- (its Motor6D joints are kept for gaits later, but nothing may hang loose and fall).
	for _, d in horse:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			quiet(d)
			-- A classic Weld keeps its offset even if the root moves before the model is parented.
			local w = Instance.new("Weld")
			w.Part0 = root
			w.Part1 = d
			w.C0 = root.CFrame:ToObjectSpace(d.CFrame)
			w.Parent = d
		end
	end
	horse.Parent = model
	-- Roblox's own walk and run have no place in the saddle (Jeremy Dec 24: "i have the running animation on
	-- my person when im on a horse"): OfficerPose sets his arms.
	local animate = model:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end
	-- A riding pose: legs forward and apart over the saddle.
	local torso = model:FindFirstChild("Torso")
	for _, name in { "Right Hip", "Left Hip" } do
		local hipJoint = torso and torso:FindFirstChild(name)
		if hipJoint and hipJoint:IsA("Motor6D") then
			local side = if name == "Right Hip" then 1 else -1
			hipJoint.C0 = hipJoint.C0 * CFrame.Angles(0, 0, side * math.rad(65))
		end
	end
	return hip
end

-- Builds an officer model (exposed for checks). Yields while the avatar loads. On foot he is the
-- player's own avatar (R15, with Roblox's walk animations); mounted he stays R6 (the horse seat).
function OfficerService.build(name: string, role: string, at: CFrame, userId: number?): Officer?
	local mountedRole = OfficerRules.mounted(role)
	local ok, model = pcall(function()
		local description: HumanoidDescription = Instance.new("HumanoidDescription")
		local id: number = userId or 0
		if id > 0 then
			local got, d = pcall(function()
				return Players:GetHumanoidDescriptionFromUserIdAsync(id)
			end)
			if got and d then
				description = d
			end
		end
		return Players:CreateHumanoidModelFromDescriptionAsync(
			description,
			if mountedRole then Enum.HumanoidRigType.R6 else Enum.HumanoidRigType.R15
		)
	end)
	if not ok or model == nil then
		warn(`[OfficerService] could not build an officer: {model}`)
		return nil
	end
	local rig = model :: Model
	rig.Name = name
	local humanoid = rig:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart
	humanoid.BreakJointsOnDeath = false
	humanoid.RequiresNeck = false
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	for _, d in rig:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanTouch = false
			d.CanQuery = false
			d.CollisionGroup = "Officers" -- fallen bodies never push the officer (MapService groups)
		end
	end
	rig:PivotTo(at)
	local mounted = mountedRole
	if mounted then
		humanoid.HipHeight = mount(rig, root)
	end
	return {
		model = rig,
		humanoid = humanoid,
		root = root,
		mounted = mounted,
		hipHeight = humanoid.HipHeight,
		mode = "Free",
		regimentId = 0,
		battleId = -1,
		watched = {},
		regimentDown = false,
	}
end

-- The sword in his hand, or the spyglass while he looks through it.
local function carry(officer: Officer, glass: boolean)
	local tool = Kit.make(glass)
	for _, d in officer.model:GetChildren() do
		if d:IsA("Tool") then
			d:Destroy()
		end
	end
	if tool then
		tool.Parent = officer.model
	end
end

local function onSpyglass(player: Player, up: any)
	local allowed = RateLimiter.check(glassLimiter, player, os.clock())
	local officer = officers[player]
	if not allowed or officer == nil or type(up) ~= "boolean" then
		return
	end
	carry(officer, up)
end

local function commandCFrame(r: any, officer: Officer): CFrame
	local x, z, facing = OfficerRules.commandPoint(r)
	-- Stand on the drawn ground (Maps/Current), a little above it so he never starts inside the hill.
	local pos = Vector3.new(x, Current.height(x, z) + ROOT_UP + officer.hipHeight + 1, z)
	return CFrame.lookAt(pos, pos + Vector3.new(math.sin(facing), 0, math.cos(facing)))
end

local function ensure(player: Player)
	if Workspace:GetAttribute("TerrainReady") ~= true then
		return -- no officer until the ground exists under him
	end
	local state = services.BattleService.current()
	local id = services.OrderService.regimentOf(player)
	if state == nil or id == nil or officers[player] or building[player] then
		return
	end
	if os.clock() < (retryAt[player] or 0) then
		return
	end
	local r = Battle.regiment(state, id)
	if r == nil then
		return
	end
	building[player] = true
	task.spawn(function()
		local officer = OfficerService.build(player.Name, r.role, CFrame.new(r.x, ROOT_UP, r.z), player.UserId)
		building[player] = nil
		if officer == nil then
			retryAt[player] = os.clock() + RETRY_SECONDS -- not every frame (the load may be down)
			return
		end
		retryAt[player] = nil
		-- His looks took a moment to load: meanwhile he may have left, lost the regiment or got another, or it may
		-- be of another type (on foot or mounted). The next step builds the right one.
		local still = services.BattleService.current() == state and services.OrderService.regimentOf(player) == id
		if player.Parent == nil or not still or OfficerRules.mounted(r.role) ~= officer.mounted then
			officer.model:Destroy()
			return
		end
		officer.regimentId = id
		officer.battleId = services.BattleService.battleId()
		officer.root.CFrame = commandCFrame(r, officer)
		officer.humanoid.WalkSpeed = OfficerRules.WALK_SPEED
		officer.model.Parent = Workspace
		officer.root:SetNetworkOwner(player)
		player.Character = officer.model
		setControls(player, true)
		player:SetAttribute("OfficerMode", "Free")
		checked[player] = { x = officer.root.Position.X, z = officer.root.Position.Z }
		officers[player] = officer
		carry(officer, false)
	end)
end

local function remove(player: Player)
	local officer = officers[player]
	officers[player] = nil
	checked[player] = nil
	if officer then
		local state = services.BattleService.current()
		if state then
			for _, id in officer.watched do
				Battle.setOfficer(state, id, nil, nil) -- nobody stands by it now
			end
		end
		player:SetAttribute("OfficerNear", nil)
		officer.model:Destroy()
	end
end

-- Every 0.5 s: check where his client says he is (snap back only on a teleport), and in Follow
-- mode feed the checked point to the Sim.
local function checkOfficer(state: any, player: Player, officer: Officer, r: any, dt: number)
	local last = checked[player] or { x = officer.root.Position.X, z = officer.root.Position.Z }
	local p = officer.root.Position
	local maxSpeed = officer.humanoid.WalkSpeed
	if officer.fastUntil and os.clock() < officer.fastUntil then
		maxSpeed = math.max(maxSpeed, officer.fastSpeed or 0)
	end
	local nextPoint, violation = OfficerRules.check(last, p.X, p.Z, dt, maxSpeed, MAP_HALF, state.grid)
	if violation then
		officer.root.CFrame = CFrame.new(last.x, p.Y, last.z) * officer.root.CFrame.Rotation
	end
	checked[player] = nextPoint
	officer.watched = services.OrderService.regimentsOf(player)
	for _, id in officer.watched do
		Battle.setOfficer(state, id, nextPoint.x, nextPoint.z)
		local his = Battle.regiment(state, id)
		if his and his.following then
			Battle.setFollowPoint(state, id, nextPoint.x, nextPoint.z)
		end
	end
	player:SetAttribute("OfficerNear", r.officerNear == true) -- "Officer near: loading faster" (HudController)
end

-- To his regiment, behind it: a new battle, it came back somewhere else, or he asked to.
local function place(player: Player, officer: Officer, r: any)
	officer.root.AssemblyLinearVelocity = Vector3.zero
	officer.root.CFrame = commandCFrame(r, officer)
	checked[player] = { x = officer.root.Position.X, z = officer.root.Position.Z }
end

-- With several regiments: he goes to the one his orders go to (OrderService). Not while it is down.
function OfficerService.goTo(player: Player)
	local officer = officers[player]
	local state = services.BattleService.current()
	local id = services.OrderService.regimentOf(player)
	local r = if state and id then Battle.regiment(state, id) else nil
	if officer and r and r.goneAt == nil and officer.regimentId == id then
		place(player, officer, r)
	end
end

local function step(frameDt: number)
	local state = services.BattleService.current()
	elapsed += frameDt
	local check = elapsed >= OfficerRules.CHECK_SECONDS
	for _, player in Players:GetPlayers() do
		local officer = officers[player]
		local id = services.OrderService.regimentOf(player)
		if officer and state and id and id ~= officer.regimentId then
			-- His orders go to another of his own now: he stays where he is.
			local r = Battle.regiment(state, id)
			if r and table.find(services.OrderService.regimentsOf(player), officer.regimentId) then
				officer.regimentId = id
				officer.regimentDown = r.goneAt ~= nil
			end
		end
		if officer and (id ~= officer.regimentId or state == nil) then
			remove(player)
			officer = nil
		end
		if officer and (officer.model.Parent == nil or officer.root.Parent == nil) then
			remove(player) -- his body fell out of the world or was destroyed: build a new one
			officer = nil
		end
		if officer and state then
			-- His regiment is now another kind (the unit testing ground's Reset keeps the id): a new
			-- officer, on foot or mounted to match.
			local r = Battle.regiment(state, officer.regimentId)
			if r and OfficerRules.mounted(r.role) ~= officer.mounted then
				remove(player)
				officer = nil
			end
		end
		if officer == nil then
			ensure(player)
		elseif state then
			local r = Battle.regiment(state, officer.regimentId)
			if r then
				local bid = services.BattleService.battleId()
				local down = r.goneAt ~= nil
				local back = officer.regimentDown and not down
				officer.regimentDown = down
				local away = Vector3.new(officer.root.Position.X - r.x, 0, officer.root.Position.Z - r.z).Magnitude
				if officer.battleId ~= bid or (back and away > REJOIN) then
					-- A new battle, or his regiment is back somewhere else (at camp or a node): behind it.
					officer.battleId = bid
					place(player, officer, r)
				end
				-- Rescue: under the ground (more than a few studs below the grass) puts him back on it
				-- behind his regiment at once.
				local p = officer.root.Position
				if p.Y < Current.height(p.X, p.Z) - 6 then
					place(player, officer, r)
				end
				-- Up at once, so he goes in with a charge; coming down, the check allows the old speed a
				-- moment longer (his client hears of it late).
				local top = OfficerRules.topSpeed(officer.mounted, r, Balance)
				if top ~= officer.humanoid.WalkSpeed then
					if top < officer.humanoid.WalkSpeed then
						officer.fastSpeed = officer.humanoid.WalkSpeed
						officer.fastUntil = os.clock() + OfficerRules.SPEED_GRACE
					end
					officer.humanoid.WalkSpeed = top
				end
				local want: "Free" | "Follow" = if r.following then "Follow" else "Free"
				if want ~= officer.mode then
					officer.mode = want
					player:SetAttribute("OfficerMode", want)
				end
				-- Studio only: the DevOfficerAt test spot (OfficerRules.devSpot), placed once per change.
				local devAt = Workspace:GetAttribute("DevOfficerAt")
				if devAt ~= officer.devAt then
					officer.devAt = devAt
					local dx, dz, dface = OfficerRules.devSpot(devAt, RunService:IsStudio())
					if dx and dz and dface then
						local pos = Vector3.new(dx, Current.height(dx, dz) + ROOT_UP + officer.hipHeight + 1, dz)
						officer.root.AssemblyLinearVelocity = Vector3.zero
						officer.root.CFrame = CFrame.lookAt(pos, pos + Vector3.new(math.sin(dface), 0, math.cos(dface)))
						checked[player] = { x = pos.X, z = pos.Z }
					end
				end
				if check then
					checkOfficer(state, player, officer, r, elapsed)
				end
			end
		end
	end
	if check then
		elapsed = 0
	end
end

-- The officer of a player (for checks).
function OfficerService.officerOf(player: Player): Officer?
	return officers[player]
end

function OfficerService.init(s: { [string]: any })
	services = s
end

function OfficerService.start()
	RunService.Heartbeat:Connect(step)
	Remotes.event("Spyglass").OnServerEvent:Connect(onSpyglass)
	Players.PlayerRemoving:Connect(function(player: Player)
		retryAt[player] = nil
		RateLimiter.forget(glassLimiter, player)
		remove(player)
	end)
end

return OfficerService
