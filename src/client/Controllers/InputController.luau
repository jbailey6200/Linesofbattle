--!strict
--[[
	InputController (bible 9.2, 6.3, 7B.18): touch, mouse and gamepad into orders.
	- Pointer (mouse button 1 or one finger): UserInputService begin / move / end, turned into a
	  ground point (a ray from the camera onto y = 0) and a hit (own regiment, enemy, ground) with
	  HitTest, then fed to InputMachine. Drags from the own regiment draw a ghost line and send a
	  Move with its facing on release (Ctrl or "+ Waypoint" appends). Drags on open ground pan the
	  camera; a second finger hands over to the camera's pan and pinch.
	- Keys and the gamepad use the Input Action System (OrdersContext in ReplicatedStorage.Inputs):
	  F fire now, H hold fire, C charge, Z follow, X halt, G formation, R run, P position, Shift spyglass.
	  Gamepad: d-pad up / down / left / right = fire now / halt / hold fire / charge, X formation,
	  B follow, left stick click run, L2 held spyglass, R2 position. While a line is laid out it lies
	  where the camera looks: L1 and R1 turn it, d-pad left and right close or open it, R2 places it,
	  B drops it. From the eagle view A moves to the middle of the screen (on foot A only jumps, and
	  the bumpers turn the view there), right stick click the next of my regiments (keys: 1 to 4), where
	  a campaign battle gives me several. No orders while a panel is open or a button is selected.
	- The context bar (HudController) calls back here; every order goes out once through the Order
	  remote as 7 bytes (OrderCodec). The server checks everything again.
	- My regiment is the server-set "RegimentId" attribute on the LocalPlayer.
	SnapshotController calls update(dt) from the one RenderStepped loop.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local Card = require(script.Parent.Parent.Render.Card)
local ChargeLines = require(script.Parent.Parent.Render.ChargeLines)
local ContextBar = require(script.Parent.Parent.Input.ContextBar)
local GunNames = require(ReplicatedStorage.Shared.Config.GunNames)
local GunStats = require(ReplicatedStorage.Shared.Config.GunStats)
local HitTest = require(ReplicatedStorage.Shared.Net.HitTest)
local InputMachine = require(script.Parent.Parent.Input.InputMachine)
local OrderCodec = require(ReplicatedStorage.Shared.Net.OrderCodec)
local Formations = require(ReplicatedStorage.Shared.Sim.Formations)
local OrderRules = require(ReplicatedStorage.Shared.Net.OrderRules)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SnapshotCodec = require(ReplicatedStorage.Shared.Net.SnapshotCodec)
local SpawnZone = require(ReplicatedStorage.Shared.Sim.SpawnZone)
local Strings = require(ReplicatedStorage.Shared.Strings)
local LobbyPanels = require(script.Parent.Parent.UI.Lobby.LobbyPanels)
local TargetMark = require(script.Parent.Parent.Render.TargetMark)
local TargetButtons = require(script.Parent.Parent.UI.TargetButtons)
local TargetChoice = require(script.Parent.Parent.Input.TargetChoice)
local UiSound = require(script.Parent.Parent.Sound.UiSound)
local Theme = require(script.Parent.Parent.UI.Theme)

local InputController = {}

local controllers: { [string]: any } = {}
local machine: InputMachine.Machine? = nil
local following = false
local holdFacing = false
local activeTouches: { [InputObject]: boolean } = {}
local pointer: InputObject? = nil -- the mouse button or finger driving the machine
local lastPointerPos: Vector2? = nil
local barKey = ""
local orderRemote: RemoteEvent? = nil
local sent = 0
local cardAt = 0
local orderHooks: { (order: { [string]: any }) -> () } = {}
local focusId: number? = nil -- the enemy regiment I told mine to fire on (Target order), if any
local choice = TargetChoice.new() -- the Target buttons after Fire / Charge / Round / Canister
-- With several regiments (BrigadeController): a press on another of mine, not moved yet; the picks of the
-- ones I don't command now; and the one I commanded last.
type OtherPress = { id: number, input: InputObject, screen: Vector2, ground: InputMachine.Ground, touch: boolean }
local otherPress: OtherPress? = nil
local keptFocus: { [number]: number } = {}
local commanded: number? = nil
local padTurn = 0 -- gamepad placing: the line's turn from the way the camera looks (radians)
local padAt = 0

local function ownId(): number?
	local id = Players.LocalPlayer:GetAttribute("RegimentId")
	return if type(id) == "number" then id else nil
end

local function battleInfo(): any
	return controllers.SnapshotController.info()
end

local function ownPose(): any
	local id = ownId()
	return if id then controllers.SnapshotController.poses()[id] else nil
end

local function rosterEntry(id: number?): any
	local info = battleInfo()
	if info == nil or id == nil then
		return nil
	end
	for _, r in info.regiments do
		if r.id == id then
			return r
		end
	end
	return nil
end

local ORDER_REACH = 250 -- a click further than this from the officer is pulled in along the same line

-- What the ground rays may hit: terrain and the Ground part, never soldiers or characters.
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
local function refreshGroundFilter()
	local list: { Instance } = { Workspace.Terrain }
	local part = Workspace:FindFirstChild("Ground")
	if part then
		table.insert(list, part)
	end
	groundParams.FilterDescendantsInstances = list
end

-- Ground height at (x, z) (terrain hills included); 0 when nothing is under it.
local function groundY(x: number, z: number): number
	local hit = Workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -800, 0), groundParams)
	return if hit then hit.Position.Y else 0
end

-- The world point on the ground under a screen position, or nil (looking at the sky).
local function groundAt(screen: Vector2): InputMachine.Ground?
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return nil
	end
	local ray = camera:ScreenPointToRay(screen.X, screen.Y)
	local hit = Workspace:Raycast(ray.Origin, ray.Direction * 2000, groundParams)
	if hit then
		-- Near the horizon a pixel is many studs: keep orders within reach of the officer.
		local character = Players.LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		-- From the eagle view the ground is seen from above: orders go anywhere on the map.
		local eagle = controllers.CameraController and controllers.CameraController.isOverhead()
		if root and root:IsA("BasePart") and not eagle then
			local o = root.Position
			local dx, dz = hit.Position.X - o.X, hit.Position.Z - o.Z
			local d = math.sqrt(dx * dx + dz * dz)
			-- (With several regiments the one I command may be far from me: its own surroundings count too.)
			local info, pose = battleInfo(), ownPose()
			local near = #controllers.BrigadeController.ids() > 1
				and info ~= nil
				and pose ~= nil
				and math.sqrt(
						(hit.Position.X - pose.x - info.originX) ^ 2 + (hit.Position.Z - pose.z - info.originZ) ^ 2
					)
					<= ORDER_REACH
			if d > ORDER_REACH and not near then
				return { x = o.X + dx / d * ORDER_REACH, z = o.Z + dz / d * ORDER_REACH }
			end
		end
		return { x = hit.Position.X, z = hit.Position.Z }
	end
	if ray.Direction.Y >= -1e-3 then
		return nil
	end
	local t = -ray.Origin.Y / ray.Direction.Y
	local p = ray.Origin + ray.Direction * t
	return { x = p.X, z = p.Z }
end

local function hitAt(ground: InputMachine.Ground): InputMachine.Hit
	local info = battleInfo()
	if info == nil then
		return { kind = "ground" }
	end
	return HitTest.at(
		controllers.SnapshotController.poses(),
		info.regiments,
		ownId(),
		ground.x - info.originX,
		ground.z - info.originZ
	) :: any
end

-- The enemy regiment drawn under a screen point, from its men as drawn (HitTest.pickOnScreen): the
-- ground test misses an enemy seen from the officer's low camera, whose chests stand over ground
-- far behind them.
local function enemyOnScreen(screen: Vector2): number?
	local info = battleInfo()
	local camera = Workspace.CurrentCamera
	local own = rosterEntry(ownId())
	if info == nil or camera == nil or own == nil then
		return nil
	end
	local list: { HitTest.ScreenRegiment } = {}
	local poses = controllers.SnapshotController.poses()
	for _, r in info.regiments do
		local pose = poses[r.id]
		if r.side ~= own.side and pose and pose.strength > 0 then
			local men: { HitTest.ScreenMan } = {}
			for _, p in controllers.SoldierRenderer.menOf(r.id) do
				local v = camera:WorldToScreenPoint(p)
				table.insert(men, { x = v.X, y = v.Y, depth = v.Z })
			end
			table.insert(list, { id = r.id, men = men })
		end
	end
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	return HitTest.pickOnScreen(
		list,
		screen.X,
		screen.Y,
		if touch then HitTest.SCREEN_PAD_PHONE else HitTest.SCREEN_PAD_PC
	)
end

-- What a press at `screen` (on `ground`) is on: my regiment, an enemy (on screen first), the ground.
local function hitAtScreen(screen: Vector2, ground: InputMachine.Ground): InputMachine.Hit
	local hit = hitAt(ground)
	if hit.kind == "own" then
		return hit
	end
	local id = enemyOnScreen(screen)
	if id then
		return { kind = "enemy", regimentId = id }
	end
	return hit
end

-- Another regiment of mine under a press, when I command several: by its men on screen (an enemy's man
-- nearer to the press wins), or the ground it stands on.
local function otherAtScreen(screen: Vector2, ground: InputMachine.Ground): number?
	local ids = controllers.BrigadeController.ids()
	local info = battleInfo()
	local camera = Workspace.CurrentCamera
	if #ids < 2 or info == nil or camera == nil then
		return nil
	end
	local own = ownId()
	local list: { HitTest.ScreenRegiment } = {}
	for _, r in info.regiments do
		local men: { HitTest.ScreenMan } = {}
		for _, p in controllers.SoldierRenderer.menOf(r.id) do
			local v = camera:WorldToScreenPoint(p)
			table.insert(men, { x = v.X, y = v.Y, depth = v.Z })
		end
		table.insert(list, { id = r.id, men = men })
	end
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local pad = if touch then HitTest.SCREEN_PAD_PHONE else HitTest.SCREEN_PAD_PC
	local id = HitTest.pickOnScreen(list, screen.X, screen.Y, pad)
	if id == nil then
		local x, z = ground.x - info.originX, ground.z - info.originZ
		id = HitTest.oneOf(controllers.SnapshotController.poses(), info.regiments, ids, x, z)
	end
	return if id ~= own and id and table.find(ids, id) then id else nil
end

-- Order preview (Jeremy Dec 21): while dragging, a pale gold footprint lies on the grass, one dash
-- per man where he will stand (from the same Formations slots the Sim uses, so preview and result
-- match), turning live with the drag; plus the field of fire (±35° out to 100 studs, the musket's
-- effective reach) and, for a drag from the regiment, a faint line from where it stands. On release
-- it fades out within a second.
local ghostParts: { Part } = {}
local ghostUsed = 0
local fadeToken = 0

local function ghostPart(): Part
	ghostUsed += 1
	local p = ghostParts[ghostUsed]
	if p == nil then
		p = Instance.new("Part")
		p.Name = "OrderGhost"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Color = Theme.Colors.Ghost
		ghostParts[ghostUsed] = p
	end
	p:SetAttribute("Base", nil)
	p.Color = Theme.Colors.Ghost
	return p
end

local function lay(p: Part, size: Vector3, at: Vector3, toward: Vector3, transparency: number)
	p.Size = size
	p.CFrame = CFrame.lookAt(at, toward)
	p.Transparency = transparency
	p:SetAttribute("Base", transparency)
	p.Parent = Workspace
end

-- One glowing strip on the ground from a to b (x, z), following the ground's height.
local function strip(
	ax: number,
	az: number,
	bx: number,
	bz: number,
	width: number,
	transparency: number,
	colour: Color3?
)
	local steps = math.max(1, math.ceil(math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2) / 12))
	local prev = Vector3.new(ax, groundY(ax, az) + 0.2, az)
	for i = 1, steps do
		local t = i / steps
		local x, z = ax + (bx - ax) * t, az + (bz - az) * t
		local cur = Vector3.new(x, groundY(x, z) + 0.2, z)
		local len = (cur - prev).Magnitude
		if len > 0.05 then
			local p = ghostPart()
			if colour then
				p.Color = colour
			end
			lay(p, Vector3.new(width, 0.12, len), (prev + cur) / 2, cur, transparency)
		end
		prev = cur
	end
end

-- The own regiment's slots as they will stand (local x along the front, z toward the rear).
local function footprintSlots(wanted: number?, open: number?): ({ [number]: any }, number)
	local id = ownId()
	local entry = rosterEntry(id)
	local pose = ownPose()
	local slots = if entry and entry.slots then entry.slots else 82
	local mask = (id and controllers.SnapshotController.alive(id)) or Formations.fullMask(slots - Formations.BEARERS)
	local name: any = if pose then SnapshotCodec.FORMATIONS[pose.formation] or "Line" else "Line"
	local files = Formations.defaultFiles(name, slots - Formations.BEARERS)
	if wanted and wanted > 0 and not Formations.fixedShape(name) then
		name, files = "Line", wanted -- the width being dragged out (the same layout the Sim will use)
	elseif name == "Line" and pose and (pose.files or 0) > 0 then
		files = pose.files
	end
	local spread = if Formations.fixedShape(name) then 1 else (open or (pose and pose.spacing) or 1)
	local horse = entry ~= nil and (entry :: any).role == "Cavalry" -- horses stand a length apart
	local layout = Formations.layout(name, files, mask, nil, spread, if horse then Formations.CAVALRY_RANKS else nil)
	local half = 0
	for i = 1, slots - Formations.BEARERS do
		local p = layout[i]
		if p then
			half = math.max(half, math.abs(p.x))
		end
	end
	return layout, (half + Formations.FILE_SPACING * spread / 2) * Formations.DRAW_SPREAD
end

--[[
	Item 10: the "20 × 4" label over a line being dragged out (and its spacing when opened), on a
	small billboard at the front's centre.
]]
local blockLabel: BillboardGui? = nil
local blockAnchor: Part? = nil
local function showBlockLabel(at: Vector3?, files: number?, open: number?)
	if at == nil or files == nil then
		if blockLabel then
			blockLabel.Enabled = false
		end
		return
	end
	local gui = blockLabel
	if gui == nil then
		local g = Instance.new("BillboardGui")
		g.Name = "BlockLabel"
		g.Size = UDim2.fromOffset(140, 40)
		g.AlwaysOnTop = true
		g.LightInfluence = 0
		local text = Instance.new("TextLabel")
		text.Name = "Text"
		text.BackgroundTransparency = 1
		text.Size = UDim2.fromScale(1, 1)
		text.Font = Enum.Font.GothamBold
		text.TextSize = 18
		text.TextColor3 = Color3.fromRGB(246, 236, 205)
		text.TextStrokeTransparency = 0.3
		text.Parent = g
		local anchor = Instance.new("Part")
		anchor.Name = "BlockLabelAnchor"
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.CanTouch = false
		anchor.Transparency = 1
		anchor.Size = Vector3.new(0.2, 0.2, 0.2)
		anchor.Parent = Workspace
		blockAnchor = anchor
		g.Adornee = anchor
		g.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		blockLabel = g
		gui = g
	end
	local g = gui :: BillboardGui
	local living = machine and machine.living or 80
	local ranks = math.ceil(math.max(living, 1) / math.max(files, 1))
	local text = Strings.format((Strings.Belt :: any).Block, { files = files, ranks = ranks })
	if open and open > 1 then
		local n = string.format("%.2f", open):gsub("0+$", ""):gsub("%.$", "")
		text ..= "  ·  " .. Strings.format((Strings.Belt :: any).Spacing, { n = n })
	end
	(g:FindFirstChild("Text") :: TextLabel).Text = text
	if blockAnchor then
		blockAnchor.CFrame = CFrame.new(at + Vector3.new(0, 4, 0))
	end
	g.Enabled = true
end

-- True when a line at `at` facing (fx, fz) would have an enemy within musket range behind its
-- front (more than 90 degrees off its facing).
-- The musket's effective range (the server's number): men fire at enemy men within it of them.
local function fireRange(): number
	local r = Workspace:GetAttribute("FireRange")
	return if type(r) == "number" then r else 150
end
local WARN_ARROW = Color3.fromRGB(230, 70, 60)
local function backToEnemy(at: InputMachine.Ground, fx: number, fz: number): boolean
	local info = battleInfo()
	local entry = rosterEntry(ownId())
	if info == nil or entry == nil then
		return false
	end
	for id, pose in controllers.SnapshotController.poses() do
		local e = rosterEntry(id)
		if e and e.side ~= entry.side and pose.strength > 0 then
			local dx, dz = pose.x + info.originX - at.x, pose.z + info.originZ - at.z
			local d = math.sqrt(dx * dx + dz * dz)
			-- Range by man: his nearest men within musket range of the new spot.
			local near = controllers.SoldierRenderer.gapTo(id, at.x, at.z) < fireRange()
			if near and d > 1e-3 and (dx * fx + dz * fz) / d < 0 then
				return true
			end
		end
	end
	return false
end

-- Marks grow with the camera's height so a line laid out from the eagle view is easy to read.
local function markScale(): number
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return 1
	end
	local p = camera.CFrame.Position
	return math.clamp((p.Y - groundY(p.X, p.Z)) / 45, 1, 6)
end

local function showGhost(
	from: InputMachine.Ground,
	to: InputMachine.Ground,
	facing: number,
	place: boolean,
	files: number?,
	open: number?
)
	fadeToken += 1
	ghostUsed = 0
	local fx, fz = math.sin(facing), math.cos(facing)
	local rx, rz = math.cos(facing), -math.sin(facing)
	local layout = footprintSlots(files, open)
	showBlockLabel(if files then Vector3.new(to.x, groundY(to.x, to.z), to.z) else nil, files, open)
	-- One dash per man: across his file, at his spot.
	for _, p in layout do
		local dx, dz = Formations.drawn(p.x, p.z)
		local x = to.x + rx * dx - fx * dz
		local z = to.z + rz * dx - fz * dz
		local at = Vector3.new(x, groundY(x, z) + 0.2, z)
		local k = markScale()
		lay(ghostPart(), Vector3.new(0.35 * k, 0.12, math.min(1.6 * k, 2.3)), at, at + Vector3.new(rx, 0, rz), 0.1)
	end
	-- A small arrow in front of the middle showing which way they will face; red when that turns
	-- their backs on an enemy within musket range (a warning only: the order goes as dragged).
	local arrow = if backToEnemy(to, fx, fz) then WARN_ARROW else nil
	local k = markScale()
	local ax, az = to.x + fx * 4 * k, to.z + fz * 4 * k
	local len, head = 5 * k, 1.6 * k
	strip(ax, az, ax + fx * len, az + fz * len, 0.5 * k, 0.1, arrow)
	local tipX, tipZ = ax + fx * len, az + fz * len
	strip(tipX, tipZ, tipX - fx * head + rx * head * 0.8, tipZ - fz * head + rz * head * 0.8, 0.45 * k, 0.1, arrow)
	strip(tipX, tipZ, tipX - fx * head - rx * head * 0.8, tipZ - fz * head - rz * head * 0.8, 0.45 * k, 0.1, arrow)
	if not place then
		strip(from.x, from.z, to.x, to.z, 0.4, 0.5)
	end
	for i = ghostUsed + 1, #ghostParts do
		ghostParts[i].Parent = nil
	end
end

-- Where the last ordered line will stand: its marks stay lying dim there until the men arrive.
local pendingMarks: { x: number, z: number, at: number, used: number }? = nil

local function fadeMarks(used: number)
	fadeToken += 1
	local token = fadeToken
	task.spawn(function()
		for step = 1, 10 do
			task.wait(0.08)
			if token ~= fadeToken then
				return
			end
			for i = 1, used do
				local p = ghostParts[i]
				local base = (p:GetAttribute("Base") :: number?) or 0
				p.Transparency = base + (1 - base) * step / 10
			end
		end
		if token == fadeToken then
			for _, p in ghostParts do
				p.Parent = nil
			end
		end
	end)
end

-- On release: an order just went out, so the marks stay dim on the spot until the men get there
-- (InputController.update fades them); otherwise they fade out at once.
local function clearGhost()
	showBlockLabel(nil, nil, nil)
	local used = ghostUsed
	ghostUsed = 0
	local p = pendingMarks
	if p and os.clock() - p.at < 0.3 then
		fadeToken += 1
		p.used = used
		for i = 1, used do
			ghostParts[i].Transparency = 0.6
		end
		return
	end
	fadeMarks(used)
end

-- A short line above the plates saying why a key did nothing, or what to do (HudController).
local function hint(text: string?, seconds: number?)
	controllers.HudController.hint(text, seconds)
end

local function ownMortar(): boolean
	local entry = rosterEntry(ownId())
	local arms = if entry and entry.role == "Artillery" then (entry :: any).arms else nil
	return arms ~= nil and GunNames.isMortar(arms.gun)
end

-- Whether a battery's guns are set up to fire: not limbered (or carried), nor changing.
local function inAction(pose: any): boolean
	return pose ~= nil
		and SnapshotCodec.FORMATIONS[pose.formation] == "Unlimbered"
		and not bit32.btest(pose.flags, SnapshotCodec.FLAGS.changingFormation)
end

-- Is mine the mortar its crew can carry?
local function ownCarried(): boolean
	local entry = rosterEntry(ownId())
	local arms = if entry and entry.role == "Artillery" then (entry :: any).arms else nil
	return arms ~= nil and GunNames.isCarried(arms.gun)
end

-- Spawn protection (Sim/SpawnZone): this battle's circles, or nil; and is regiment id inside one of its own?
local zoneText: any, zoneRead = nil, nil :: SpawnZone.Zones?
local function zones(): SpawnZone.Zones?
	local text = Workspace:GetAttribute("SpawnZone")
	if text ~= zoneText then
		zoneText, zoneRead = text, SpawnZone.read(text)
	end
	return zoneRead
end

local function protected(id: number?): boolean
	local z, info, entry = zones(), battleInfo(), rosterEntry(id)
	local pose = if id then controllers.SnapshotController.poses()[id] else nil
	if z == nil or info == nil or entry == nil or pose == nil or Workspace:GetAttribute(`RegimentLapsed{id}`) then
		return false
	elseif
		bit32.btest(pose.flags, SnapshotCodec.FLAGS.charging) or bit32.btest(pose.flags, SnapshotCodec.FLAGS.inMelee)
	then
		return false
	end
	return SpawnZone.at(z.camps[entry.side], z.radius, pose.x + info.originX, pose.z + info.originZ) ~= nil
end

local function send(order: { [string]: any })
	local info = battleInfo()
	local remote = orderRemote
	if info == nil or remote == nil then
		return
	end
	local kind = order.kind
	local mine = ownPose()
	if mine and SnapshotCodec.FORMATIONS[mine.formation] == "Unlimbered" and (kind == "Move" or kind == "Follow") then
		-- Guns in action don't move (Orders.mustLimber); one short move only turns them.
		local short = kind == "Move"
			and order.facing ~= nil
			and not order.append
			and math.sqrt((order.x - info.originX - mine.x) ^ 2 + (order.z - info.originZ - mine.z) ^ 2)
				<= ((Workspace:GetAttribute("GunTurnOnly") :: number?) or 12)
		if not short then
			hint(
				(Strings.Belt :: any)[if ownCarried()
					then "PickUpFirst"
					elseif ownMortar() then "MortarStays"
					else "LimberFirst"],
				2.5
			)
			return
		end
	end
	if (kind == "Charge" or kind == "Target") and protected(order.targetId) then
		hint((Strings.Belt :: any).Protected, 2.5)
		return
	end
	local wire: OrderCodec.Wire = { kind = kind, x = 0, z = 0, facing = nil, arg = 0 }
	if kind == "Move" then
		local ring, me = zones(), rosterEntry(ownId())
		if ring and me then
			-- Into an enemy camp's circle: they go to its edge, and he is told why (the server does the same).
			local x, z = SpawnZone.outside(ring.camps[3 - me.side], ring.radius, order.x, order.z, 0)
			if x ~= order.x or z ~= order.z then
				hint((Strings.Belt :: any).ProtectedGround, 2.5)
				order.x, order.z = x, z
			end
		end
		pendingMarks = { x = order.x, z = order.z, at = os.clock(), used = 0 }
		local z = order.z
		if Workspace:GetAttribute("MatchState") == "Deploy" then
			-- Deploy (10.4): your own half only, 40 studs back from the middle. Keep the order on
			-- your side instead of letting the server refuse it silently.
			local entry = rosterEntry(ownId())
			local side = if entry then entry.side else 1
			local limit = 40
			local clamped = if side == 1 then math.min(z, -limit) else math.max(z, limit)
			if clamped ~= z then
				hint((Strings.Belt :: any).OwnSide, 2.5)
				z = clamped
			end
		end
		wire.x = order.x - info.originX
		wire.z = z - info.originZ
		wire.facing = order.facing
		-- bit 0: append; bits 1-7: the files dragged out (0: keep the width)
		wire.arg = (if order.append then 1 else 0) + math.clamp(order.files or 0, 0, 127) * 2
		wire.spacing = order.spacing -- item 10: nil on a plain click (the regiment keeps its own)
		following = false
	elseif kind == "Charge" or kind == "Target" then
		wire.arg = order.targetId or 0
		if kind == "Charge" then
			following = false
		else
			-- The pick (Dec 24): marked over the enemy until he is gone or the pick is cleared.
			focusId = order.targetId
			if machine then
				(machine :: InputMachine.Machine).focus = focusId
			end
			local belt = Strings.Belt :: any
			local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
			local entry = rosterEntry(ownId())
			local guns = entry ~= nil and entry.role == "Artillery"
			local picked = if guns
				then (if touch then belt.TargetPickedGuns else belt.TargetPickedGunsMouse)
				else (if touch then belt.TargetPicked else belt.TargetPickedMouse)
			hint(if focusId == nil then belt.TargetCleared else picked, 2.5)
			if focusId ~= nil then
				-- Confirmation (Dec 24, Jeremy: "What type of confirmation does a player have"): a
				-- sound and the marker's pop, as well as the words.
				UiSound.play("confirm")
				TargetMark.flash()
			end
		end
	elseif kind == "FireMode" then
		wire.arg = if order.holdFire then 1 else 0
	elseif kind == "Shot" then
		wire.arg = if order.canister then 1 else 0
	elseif kind == "Pace" then
		wire.arg = if order.run then 1 else 0
	elseif kind == "Follow" then
		local pose = ownPose()
		local on = pose ~= nil and bit32.band(pose.flags, SnapshotCodec.FLAGS.following) ~= 0
		following = not on -- toggle from the server's state
		wire.arg = if following then 1 else 0
	elseif kind == "Formation" then
		if order.formation == nil then
			return
		end
		wire.arg = OrderRules.formationArg(order.formation)
	elseif kind == "Stakes" then
		wire.arg = if order.on then 1 else 0
		following = false
	elseif kind == "HoldFacing" then
		holdFacing = order.on == true
		wire.arg = if holdFacing then 1 else 0
	elseif kind == "Halt" then
		following = false
	end
	remote:FireServer(OrderCodec.encode(wire))
	sent += 1
	Players.LocalPlayer:SetAttribute("OrdersSent", sent)
	Players.LocalPlayer:SetAttribute("LastOrder", `{sent} {kind} {wire.arg}`) -- (for checks in Studio)
	for _, fn in orderHooks do
		fn(order)
	end
	barKey = "" -- redraw the bar
end

--[[
	Touch placing (Jeremy Dec 21): while Position is armed, clear frames cover the screen so a finger
	on the ground goes to us and not to Roblox's touch camera. They leave the thumbstick corner
	(bottom left) and the jump button (bottom right) uncovered, and sit under the belt, whose buttons
	take their own touches. A touch on a frame starts the press (UserInputService marks it processed).
]]
local catcherBegan: ((InputObject) -> ())? = nil
local catcher: ScreenGui? = nil
local function setCatcher(on: boolean)
	if catcher == nil and on then
		local gui = Instance.new("ScreenGui")
		gui.Name = "PositionCatcher"
		gui.ResetOnSpawn = false
		gui.IgnoreGuiInset = true
		gui.DisplayOrder = 5
		local function area(name: string, pos: UDim2, size: UDim2)
			local f = Instance.new("Frame")
			f.Name = name
			f.BackgroundTransparency = 1
			f.Active = true
			f.Position = pos
			f.Size = size
			f.InputBegan:Connect(function(input: InputObject)
				local began = catcherBegan
				if began and input.UserInputType == Enum.UserInputType.Touch then
					began(input)
				end
			end)
			f.Parent = gui
		end
		area("Top", UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.55))
		area("Middle", UDim2.fromScale(0.36, 0.55), UDim2.fromScale(0.34, 0.45))
		gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		catcher = gui
	end
	if catcher then
		catcher.Enabled = on
	end
end

--[[
	While a line is dragged out the mouse wheel opens or closes its spacing (item 10) and must not
	zoom: the overhead camera checks wheelLocked, and Roblox's own chase camera is held at its
	current zoom by pinning the player's zoom limits until the drag ends.
]]
local savedZoom: { min: number, max: number }? = nil
local function lockWheel(on: boolean)
	local player = Players.LocalPlayer
	controllers.CameraController.wheelLocked = on
	if on and savedZoom == nil then
		local saved = { min = player.CameraMinZoomDistance, max = player.CameraMaxZoomDistance }
		savedZoom = saved
		local cam = Workspace.CurrentCamera
		local char = player.Character
		local head = char and char:FindFirstChild("Head") :: BasePart?
		local d = if cam and head then (cam.CFrame.Position - head.Position).Magnitude else 15
		local z = math.clamp(d, saved.min, saved.max)
		player.CameraMaxZoomDistance = z
		player.CameraMinZoomDistance = z
	elseif not on and savedZoom then
		player.CameraMaxZoomDistance = savedZoom.max
		player.CameraMinZoomDistance = savedZoom.min
		savedZoom = nil
	end
end

-- The phone dial's Position mode (Dec 22): a line laid out by dragging waits on the grass until
-- Place (Cancel drops it), and can be dragged again before then.
local dialHold = false
local heldMove: { [string]: any }? = nil
local heldGhost: { from: any, to: any, facing: number, files: number?, open: number? }? = nil

local function run(intents: { InputMachine.Intent })
	for _, intent in intents do
		if intent.kind == "Order" and intent.order then
			if dialHold and intent.order.kind == "Move" then
				heldMove = table.clone(intent.order)
			else
				send(intent.order)
			end
		elseif intent.kind == "Ghost" and intent.from and intent.to then
			showGhost(intent.from, intent.to, intent.facing or 0, intent.place == true, intent.files, intent.open)
			if dialHold then
				heldGhost = {
					from = intent.from,
					to = intent.to,
					facing = intent.facing or 0,
					files = intent.files,
					open = intent.open,
				}
			end
			if intent.files then
				if
					savedZoom == nil
					and not dialHold
					and UserInputService.PreferredInput ~= Enum.PreferredInput.Touch
				then
					hint((Strings.Belt :: any).DragWheel, 4) -- a drag without the button: what the wheel does
				end
				lockWheel(true) -- a line is being dragged out: the wheel sets its spacing, not the zoom
			end
		elseif intent.kind == "GhostClear" then
			-- A line held for Place stays on the grass, and the wheel still sets its spacing.
			if not dialHold then
				clearGhost()
				lockWheel(false)
			end
		elseif intent.kind == "Open" and intent.open then
			local n = string.format("%.2f", intent.open):gsub("0+$", ""):gsub("%.$", "")
			hint(Strings.format((Strings.Belt :: any).Spacing, { n = n }), 2)
		elseif intent.kind == "Armed" then
			local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
			setCatcher(intent.active == true and touch)
			local belt = Strings.Belt :: any
			hint(if not intent.active then nil elseif touch then belt.PositionArmed else belt.PositionArmedMouse)
		end
	end
	barKey = ""
end

-- Charge reach and lock distance for my regiment (the server's numbers, from workspace attributes).
local function chargeDistances(): (number, number)
	local entry = rosterEntry(ownId())
	local horse = entry ~= nil and entry.role == "Cavalry"
	local reach = Workspace:GetAttribute(if horse then "ChargeReachHorse" else "ChargeReachFoot")
	local lock = Workspace:GetAttribute(if horse then "ChargeLockHorse" else "ChargeLockFoot")
	return if type(reach) == "number" then reach else (if horse then 120 else 60),
		if type(lock) == "number" then lock else (if horse then 45 else 30)
end

-- Out of the Position menu: nothing held, nothing on the grass.
local function stopPlacing()
	local m = machine
	dialHold, heldMove, heldGhost = false, nil, nil
	if m then
		m.hold = false
		run(InputMachine.togglePosition(m, false))
	end
	clearGhost()
	lockWheel(false)
end

-- The enemy whose nearest man is closest to my front, and that gap (item 19: what the charge
-- measures). From the men as drawn, so it matches what the player sees.
local function nearestByGap(): (number?, number)
	local info = battleInfo()
	local own = ownPose()
	local entry = rosterEntry(ownId())
	if info == nil or own == nil or entry == nil then
		return nil, math.huge
	end
	local x, z = own.x + info.originX, own.z + info.originZ
	local best, bestGap = nil, math.huge
	for id, pose in controllers.SnapshotController.poses() do
		local e = rosterEntry(id)
		if e and e.side ~= entry.side and pose.strength > 0 and not protected(id) then
			local gap = controllers.SoldierRenderer.gapTo(id, x, z)
			if gap < bestGap then
				best, bestGap = id, gap
			end
		end
	end
	return best, bestGap
end

-- A mortar's enemies, from the server: ids closest first, and those only friends see.
local function mortarMarks(): ({ number }, { [number]: boolean })
	return TargetChoice.marks(Players.LocalPlayer:GetAttribute("MortarMarks"))
end

-- The enemies within `reach` of my front (by their nearest man), nearest first, my pick first; those in their
-- camps' circles left out, or (shielded) only those.
local function enemiesInReach(reach: number, shielded: boolean?): { number }
	local info = battleInfo()
	local own = ownPose()
	local entry = rosterEntry(ownId())
	if info == nil or own == nil or entry == nil then
		return {}
	end
	local ids: { number }
	if ownMortar() and not shielded then
		ids = mortarMarks()
	else
		local x, z = own.x + info.originX, own.z + info.originZ
		local list: { TargetChoice.Enemy } = {}
		for id, pose in controllers.SnapshotController.poses() do
			local e = rosterEntry(id)
			if e and e.side ~= entry.side and pose.strength > 0 and (shielded == true) == protected(id) then
				table.insert(list, { id = id, gap = controllers.SoldierRenderer.gapTo(id, x, z) })
			end
		end
		ids = TargetChoice.inReach(list, reach)
	end
	local at = if focusId then table.find(ids, focusId) else nil
	if at and at > 1 then
		table.insert(ids, 1, table.remove(ids, at) :: number)
	end
	return ids
end

local UPHILL = 1.2 -- round shot carries this much further from a hill (Balance.height.gunRange)

-- How far each button's order reaches: muskets out to their longest shot (a third past the
-- effective range the HUD uses), the guns by their load (the server's numbers).
local function choiceReach(action: TargetChoice.Action): number
	if action == "Charge" then
		return (chargeDistances())
	elseif action == "Round" or action == "Canister" then
		local entry = rosterEntry(ownId())
		local arms = if entry then (entry :: any).arms else nil
		local gun = if arms then arms.gun else nil
		return if action == "Round" then GunStats.reach(gun) else GunStats.canisterReach(gun)
	end
	return fireRange() * 4 / 3
end

-- The gap from my front to the picked enemy's nearest man (math.huge with no pick).
local function focusGap(): number
	local info = battleInfo()
	local own = ownPose()
	if focusId == nil or info == nil or own == nil then
		return math.huge
	end
	return controllers.SoldierRenderer.gapTo(focusId, own.x + info.originX, own.z + info.originZ)
end

-- The ground in the middle of the screen now, and the way the camera looks.
local function lookedAt(): (InputMachine.Ground?, number)
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return nil, 0
	end
	local ahead = camera.CFrame.LookVector
	local middle = camera.ViewportSize / 2 - GuiService:GetGuiInset()
	return groundAt(middle), math.atan2(ahead.X, ahead.Z)
end

local function chooseHint(): string
	local belt = Strings.Belt :: any
	return if UserInputService.PreferredInput == Enum.PreferredInput.Touch
		then belt.ChooseTarget
		else belt.ChooseTargetMouse
end

-- When my regiment last began a charge, and the seconds it still rests before the next (Balance charge.cooldown).
local charged = { id = 0, at = -math.huge }
function InputController.chargeStarted(regimentId: number)
	if regimentId == ownId() then
		charged.id, charged.at = regimentId, os.clock()
	end
end
local function chargeRest(): number
	local rest = Workspace:GetAttribute("ChargeRest")
	local own = ownPose()
	if type(rest) ~= "number" or own == nil or charged.id ~= ownId() then
		return 0
	elseif bit32.band(own.flags, SnapshotCodec.FLAGS.inMelee) ~= 0 then
		return 0 -- (it may always go at an enemy it touches)
	end
	return math.max(0, rest - (os.clock() - charged.at))
end

-- A tap on a Target button: pick that enemy and do what the button pressed before it asked.
local function pickTarget(id: number)
	local action = TargetChoice.pick(choice, id, os.clock())
	TargetButtons.hide()
	-- This click is the button's alone: whatever it began on the ground is dropped, or letting go would give a
	-- Move there and call the charge off.
	local m = machine
	if pointer and m then
		pointer, lastPointerPos = nil, nil
		m.state = if m.selected then "Selected" else "Idle"
		clearGhost()
	end
	if action == nil then
		return
	end
	send({ kind = "Target", targetId = id })
	if action == "Charge" then
		send({ kind = "Charge", targetId = id })
	elseif action == "Fire" then
		send({ kind = "FireNow" })
	end
end

-- The Target buttons follow their enemies while they are up.
local function updateChoice()
	if not TargetChoice.open(choice, os.clock()) then
		TargetButtons.hide()
		return
	end
	local at: { [number]: Vector3 } = {}
	for _, id in choice.ids do
		local men = controllers.SoldierRenderer.menOf(id)
		if #men > 0 then
			local sum = Vector3.zero
			for _, p in men do
				sum += p
			end
			at[id] = sum / #men
		end
	end
	if next(at) == nil then
		TargetChoice.close(choice)
		TargetButtons.hide()
		return
	end
	local belt = Strings.Belt :: any
	local notes: { [number]: string } = {}
	if ownMortar() then
		local _, spotted = mortarMarks()
		for id in spotted do
			notes[id] = belt.SpottedByFriends
		end
	end
	TargetButtons.place(
		at,
		if choice.action == "Charge" then belt.ChargeButton else belt.TargetButton,
		pickTarget,
		notes
	)
end

-- The button can't do anything because of spawn protection: mine, or that of the only enemies in reach. Says so.
local function shieldedHint(action: TargetChoice.Action): boolean
	local belt = Strings.Belt :: any
	if action ~= "Charge" and protected(ownId()) then
		hint(belt.ProtectedOwn, 2.5)
		return true
	elseif #enemiesInReach(choiceReach(action)) == 0 and #enemiesInReach(choiceReach(action), true) > 0 then
		hint(belt.Protected, 2.5)
		return true
	end
	return false
end

local function press(id: string, arg: any?)
	local m = machine
	if m == nil then
		return
	end
	if id == "Eagle" then
		if controllers.SpyglassController.isUp() then
			controllers.SpyglassController.lower()
		end
		controllers.CameraController.toggleOverhead()
		return
	end
	if id == "Spyglass" then
		-- Shift down or up (arg true or false); the phone's button turns it over.
		local glass = controllers.SpyglassController
		local want = if arg == nil then not glass.isUp() else arg == true
		if not want then
			glass.lower()
		elseif not m.positionArmed and m.state ~= "Placing" and not glass.raise() then
			hint((Strings.Hud :: any).SpyglassGround, 2.5)
		end
		return
	end
	if id == "Position" then
		if m.positionArmed then
			stopPlacing()
			return
		end
		-- The laid-out line waits for Place, and can be drawn again until then.
		heldMove, heldGhost = nil, nil
		dialHold, m.hold = true, true
		padTurn = 0
		run(InputMachine.togglePosition(m, true))
		if UserInputService.PreferredInput ~= Enum.PreferredInput.Touch then
			lockWheel(true) -- the wheel is Closer and Wider now
		end
		return
	end
	if string.sub(id, 1, 5) == "Dial:" then
		local what = string.sub(id, 6)
		if what == "Place" or what == "Cancel" then
			local order = heldMove
			stopPlacing()
			if what == "Place" and order then
				order.placed = true
				send(order)
			end
		elseif what == "Closer" or what == "Wider" then
			local step = if what == "Wider" then 1 else -1
			run(InputMachine.open(m, step)) -- the next drag's spacing
			local order, ghost = heldMove, heldGhost
			if order and ghost then
				local open = math.clamp((order.spacing or 1) + step * InputMachine.OPEN_STEP, 1, Formations.MAX_SPACING)
				order.spacing = open
				ghost.open = open
				showGhost(ghost.from, ghost.to, ghost.facing, true, ghost.files, open)
			end
		elseif what == "FallBack" then
			-- Out of a locked fight (after 3 s of it): 40 studs straight back, facing the enemy.
			local pose = ownPose()
			local info = battleInfo()
			if pose and info then
				local fx, fz = math.sin(pose.facing), math.cos(pose.facing)
				send({
					kind = "Move",
					x = pose.x + info.originX - fx * 40,
					z = pose.z + info.originZ - fz * 40,
					facing = pose.facing,
				})
			end
		end
		return
	end
	if id == "OpenPlus" or id == "OpenMinus" then
		run(InputMachine.open(m, if id == "OpenPlus" then 1 else -1)) -- item 10, phones
		return
	end
	local pose = ownPose()
	if id == "Charge" then
		local rest = chargeRest()
		if rest >= 1 then
			hint((string.gsub((Strings.Belt :: any).ChargeRefused.resting, "{n}", tostring(math.ceil(rest)))), 2)
			return
		end
		-- One press charges at once: the enemy under the mouse, else the nearest (Jeremy Dec 21).
		-- Dec 24: then the picked target (Target order), and only with neither the nearest.
		local target: number? = nil
		local preferred = UserInputService.PreferredInput
		local pad = preferred == Enum.PreferredInput.Gamepad
		if preferred ~= Enum.PreferredInput.Touch then -- a finger is on the button, not on an enemy
			local camera = Workspace.CurrentCamera
			local screen = if pad and camera
				then camera.ViewportSize / 2 - GuiService:GetGuiInset()
				else UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
			local ground: InputMachine.Ground? = if pad then (lookedAt()) else groundAt(screen)
			if ground then
				local hit = hitAtScreen(screen, ground)
				if hit.kind == "enemy" then
					target = hit.regimentId
				end
			end
		end
		if target == nil and shieldedHint("Charge") then
			return
		end
		if target == nil then
			-- Dec 24, Jeremy: "a 'select' or 'target' button over enemy units when you press the fire
			-- or charge button". One in reach: at him now; more: a button over each.
			local result = TargetChoice.press(choice, "Charge", enemiesInReach(choiceReach("Charge")), os.clock())
			if result.kind == "none" then
				local nearest = nearestByGap()
				hint((Strings.Belt :: any)[if nearest == nil then "NoEnemy" else "TooFarCharge"], 2)
				return
			elseif result.kind == "choose" then
				hint(chooseHint(), 3)
				return
			end
			target = result.targetId
		else
			TargetChoice.close(choice)
		end
		send({ kind = "Charge", targetId = target })
		hint(nil)
		return
	elseif
		(id == "FireNow" or id == "Round" or id == "Canister")
		and shieldedHint(if id == "FireNow" then "Fire" else id :: any)
	then
		TargetChoice.close(choice)
		if id == "FireNow" then
			return -- (the guns still take the load asked for)
		end
	elseif id == "FireNow" and pose then
		if (pose.reloadPhase or 255) < 255 then
			hint((Strings.Belt :: any)[if (pose.speed or 0) > 0 then "ReloadingHalt" else "Reloading"], 1.5)
			TargetChoice.close(choice)
		else
			local result = TargetChoice.press(choice, "Fire", enemiesInReach(choiceReach("Fire")), os.clock())
			if result.kind == "choose" then
				hint(chooseHint(), 3)
				return -- the volley goes with the button tapped (or the next press of Fire)
			end
			local _, d = nearestByGap()
			if ownMortar() then
				if result.kind == "none" then
					hint((Strings.Belt :: any).NoneSpotted, 1.5)
				end
			elseif d > fireRange() then
				hint((Strings.Belt :: any).TooFar, 1.5)
			elseif pose.targetId == 0 then
				hint((Strings.Belt :: any).NoEnemy, 1.5)
			end
		end
	elseif id == "Round" and ownCarried() and not inAction(ownPose()) then
		hint((Strings.Belt :: any).SetDownFirst, 2)
		TargetChoice.close(choice)
		return
	elseif id == "Round" or id == "Canister" then
		-- The load goes at once (below); then, with more than one enemy in reach, the buttons to aim.
		local result = TargetChoice.press(choice, id :: any, enemiesInReach(choiceReach(id :: any)), os.clock())
		if result.kind == "choose" then
			hint(chooseHint(), 3)
		elseif result.kind == "none" then
			local nearest, gap = nearestByGap()
			if ownMortar() then
				hint((Strings.Belt :: any).NoneSpotted, 1.5)
			elseif nearest == nil then
				hint((Strings.Belt :: any).NoEnemy, 1.5)
			elseif id == "Canister" or gap > choiceReach("Round") * UPHILL then
				hint((Strings.Belt :: any).TooFar, 1.5)
			end
		end
	else
		TargetChoice.close(choice)
	end
	if id == "Formation" and (arg == "Stakes" or arg == "NoStakes") then
		send({ kind = "Stakes", on = arg == "Stakes" })
		return
	end
	run(InputMachine.button(m, id, arg, os.clock()))
end

-- Presses a bar button by id with its current argument (keys and the gamepad).
local function pressBar(id: string)
	local view = InputController.view()
	if view == nil then
		return
	end
	if view.role == "Artillery" then -- the same keys pick the guns' load
		id = if id == "FireNow" then "Round" elseif id == "Charge" then "Canister" else id
	end
	for _, b in ContextBar.buttons(view, Strings) do
		if b.id == id and b.enabled then
			press(id, b.arg)
		end
	end
end

-- For checks (tools/netcheck): press a bar button, or send an order as the drag would.
InputController.press = press
InputController.send = send

-- fn(order) after every order sent (the first battles' prompts: TutorialController).
function InputController.onOrder(fn: (order: { [string]: any }) -> ())
	table.insert(orderHooks, fn)
end

-- Charge button state and the lines on the grass, refreshed a few times a second (item 19).
local chargeReady = false
local lastGap = math.huge -- the nearest enemy man's gap from my front (updateCharge)
local chargeAt = 0
local engagedSince: number? = nil

local function updateCharge(now: number)
	if now - chargeAt < 0.1 then
		return
	end
	chargeAt = now
	local own = ownPose()
	local info = battleInfo()
	local entry = rosterEntry(ownId())
	if own == nil or info == nil or entry == nil or entry.role == "Artillery" then
		chargeReady = false
		ChargeLines.draw({}, false, nil :: any, groundY)
		return
	end
	local reach, lockAt = chargeDistances()
	local _, gap = nearestByGap()
	-- With a pick, Charge goes at the pick: lit only when he is within reach (Dec 24).
	chargeReady = (if focusId ~= nil then focusGap() else gap) <= reach
	lastGap = gap
	local charging = bit32.band(own.flags, SnapshotCodec.FLAGS.charging) ~= 0
	local locked = bit32.band(own.flags, SnapshotCodec.FLAGS.locked) ~= 0
	local inMelee = bit32.band(own.flags, SnapshotCodec.FLAGS.inMelee) ~= 0
	-- While locked: a hint that orders wait, then (after 3 s of fighting) how to fall back.
	if locked and inMelee then
		engagedSince = engagedSince or now
	elseif not locked then
		engagedSince = nil
	end
	if locked then
		local belt = Strings.Belt :: any
		hint(if engagedSince and now - engagedSince >= 3 then belt.FallBack else belt.Locked, 0.5)
	end
	local segments = {}
	-- In a brawl (Dec 22) the lines go: the regiment's front no longer means anything.
	local brawling = bit32.band(own.flags, SnapshotCodec.FLAGS.brawl) ~= 0
	if not brawling and ChargeLines.visible(gap, reach, charging, locked) then
		local files = math.max(1, math.ceil((own.strength or 1) / 2))
		local width = (files - 1) * Formations.FILE_SPACING * (own.spacing or 1)
		segments = ChargeLines.segments(own.x + info.originX, own.z + info.originZ, own.facing, width, reach, lockAt)
	end
	ChargeLines.draw(segments, locked, {
		reach = Theme.Belt.Pipeclay,
		lock = Theme.Belt.Brass,
		locked = Theme.Belt.Red,
	}, groundY)
end

-- The pick ends when that regiment is gone (the server drops it too); the marker follows its men.
local function updateFocus()
	local id = focusId
	if id == nil then
		TargetMark.show(nil)
		return
	end
	local pose = controllers.SnapshotController.poses()[id]
	local men = if pose and pose.strength > 0 then controllers.SoldierRenderer.menOf(id) else {}
	if #men == 0 or ownPose() == nil then
		focusId = nil
		if machine then
			(machine :: InputMachine.Machine).focus = nil
		end
		TargetMark.show(nil)
		return
	end
	local sum = Vector3.zero
	for _, p in men do
		sum += p
	end
	TargetMark.show(sum / #men)
end

-- The bar's view of my regiment, or nil when I have none.
function InputController.view(): ContextBar.View?
	local m = machine
	local pose = ownPose()
	local entry = rosterEntry(ownId())
	-- (A campaign battle that is over: its result card has the screen.)
	if m == nil or pose == nil or entry == nil or Players.LocalPlayer:GetAttribute("CampaignResult") ~= nil then
		return nil
	end
	local morale = SnapshotCodec.MORALE_STATES[pose.moraleState] or "Steady"
	return {
		role = entry.role or "Line",
		formation = SnapshotCodec.FORMATIONS[pose.formation] or "Line",
		holdFire = bit32.band(pose.flags, SnapshotCodec.FLAGS.holdFire) ~= 0,
		arms = (entry :: any).arms, -- (for the loading countdown)
		armTiers = (entry :: any).armTiers,
		-- The server's state, not a local toggle (a refused or overridden order showed wrongly).
		following = bit32.band(pose.flags, SnapshotCodec.FLAGS.following) ~= 0,
		holdFacing = bit32.band(pose.flags, SnapshotCodec.FLAGS.holdFacing) ~= 0,
		chargeArmed = m.chargeArmed,
		waypointArmed = m.waypointArmed,
		canOrder = morale ~= "Broken" and morale ~= "Spent" and pose.strength > 0,
		positionArmed = m.positionArmed,
		chargeReady = chargeReady,
		locked = bit32.band(pose.flags, SnapshotCodec.FLAGS.locked) ~= 0,
		marching = (pose.speed or 0) > 0,
		inRange = lastGap <= fireRange(),
		stakes = Workspace:GetAttribute(`Stakes{ownId()}`) ~= nil,
		staking = Workspace:GetAttribute(`Staking{ownId()}`) ~= nil,
		fallBack = engagedSince ~= nil and os.clock() - engagedSince >= 3,
		running = bit32.band(pose.flags, SnapshotCodec.FLAGS.running) ~= 0,
		stamina = pose.stamina or 100,
		canister = bit32.band(pose.flags, SnapshotCodec.FLAGS.canister) ~= 0,
		changing = bit32.band(pose.flags, SnapshotCodec.FLAGS.changingFormation) ~= 0,
		mortar = ownMortar(),
		carried = ownCarried(),
	}
end

local function isPointer(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

-- Ctrl adds the move to the march's end (Shift is the spyglass).
local function appendDown(): boolean
	return UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
end

local function onBegan(input: InputObject, processed: boolean)
	local m = machine
	if TargetChoice.open(choice, os.clock()) and isPointer(input) and m ~= nil then
		-- While the buttons are up a press on one, or on the regiment under it, picks it, and is never also an
		-- order to the ground behind.
		local point = Vector2.new(input.Position.X, input.Position.Y)
		local id = TargetButtons.at(point)
		if id == nil and not processed then
			local ground = groundAt(point)
			local hit = if ground then hitAtScreen(point, ground) else nil
			if hit and hit.kind == "enemy" and table.find(choice.ids, hit.regimentId or 0) then
				id = hit.regimentId
			end
		end
		if id then
			pickTarget(id)
			return
		end
	end
	if processed or m == nil or not isPointer(input) or controllers.SpyglassController.isUp() then
		return -- a touch on the thumbstick, jump or a button is not ours and is never counted
	end
	if input.UserInputType == Enum.UserInputType.Touch then
		activeTouches[input] = true
	end
	local count = 0
	for _ in activeTouches do
		count += 1
	end
	if count > 1 then
		-- A second finger: hand everything to the camera's pan and pinch.
		otherPress = nil
		if pointer then
			m.state = if m.selected then "Selected" else "Idle"
			clearGhost()
			pointer = nil
		end
		if m.positionArmed then
			stopPlacing()
		end
		return
	end
	local screen = Vector2.new(input.Position.X, input.Position.Y)
	local ground = groundAt(screen)
	if ground == nil then
		return
	end
	local touch = input.UserInputType == Enum.UserInputType.Touch
	local other = if m.positionArmed then nil else otherAtScreen(screen, ground)
	if other then
		-- A tap on another regiment of mine: my orders go to it (on release). If it moves, it is an
		-- ordinary press after all (onChanged).
		otherPress = { id = other, input = input, screen = screen, ground = ground, touch = touch }
		return
	end
	pointer = input
	lastPointerPos = screen
	run(
		InputMachine.pointerDown(
			m,
			{ x = screen.X, y = screen.Y },
			ground,
			hitAtScreen(screen, ground),
			os.clock(),
			touch
		)
	)
end

catcherBegan = function(input: InputObject)
	onBegan(input, false)
end

local function onChanged(input: InputObject, _processed: boolean)
	local m = machine
	if m == nil then
		return
	end
	local other = otherPress
	if other and (input == other.input or input.UserInputType == Enum.UserInputType.MouseMovement) then
		local at = Vector2.new(input.Position.X, input.Position.Y)
		if (at - other.screen).Magnitude <= InputMachine.DRAG_PIXELS then
			return
		end
		otherPress = nil
		pointer = other.input
		lastPointerPos = other.screen
		local from = { x = other.screen.X, y = other.screen.Y }
		run(InputMachine.pointerDown(m, from, other.ground, { kind = "ground" }, os.clock(), other.touch))
	end
	if pointer == nil then
		if dialHold and input.UserInputType == Enum.UserInputType.MouseWheel and input.Position.Z ~= 0 then
			press(if input.Position.Z > 0 then "Dial:Wider" else "Dial:Closer")
		end
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseWheel then
		-- Item 10: while a line is dragged out, a notch opens (up) or closes (down) its spacing.
		local z = input.Position.Z
		if z ~= 0 then
			run(InputMachine.open(m, if z > 0 then 1 else -1))
		end
		return
	end
	local moving = input == pointer
		or (
			input.UserInputType == Enum.UserInputType.MouseMovement
			and (pointer :: InputObject).UserInputType == Enum.UserInputType.MouseButton1
		)
	if not moving then
		return
	end
	local screen = Vector2.new(input.Position.X, input.Position.Y)
	if m.state == "Camera" and lastPointerPos then
		controllers.CameraController.dragBy(screen - (lastPointerPos :: Vector2))
	end
	lastPointerPos = screen
	local ground = groundAt(screen)
	if ground then
		run(InputMachine.pointerMove(m, { x = screen.X, y = screen.Y }, ground))
	end
end

local function onEnded(input: InputObject, _processed: boolean)
	activeTouches[input] = nil
	local other = otherPress
	if other and input == other.input then
		otherPress = nil
		controllers.BrigadeController.press(other.id)
		return
	end
	local m = machine
	if m == nil or input ~= pointer then
		return
	end
	pointer = nil
	lastPointerPos = nil
	local screen = Vector2.new(input.Position.X, input.Position.Y)
	local ground = groundAt(screen)
	if ground == nil then
		clearGhost()
		m.state = if m.selected then "Selected" else "Idle"
		return
	end
	run(InputMachine.pointerUp(m, ground, hitAtScreen(screen, ground), appendDown(), os.clock()))
end

-- Keys and buttons belong to a panel while one is open, and to the selected button of a gamepad.
local function elsewhere(): boolean
	return LobbyPanels.isOpen() or GuiService.SelectedObject ~= nil
end

-- Gamepad A in the eagle view: move to the middle of the screen, facing away from where we stand.
local function moveToFocus()
	local info = battleInfo()
	local pose = ownPose()
	local ground = lookedAt()
	if info == nil or pose == nil or ground == nil then
		return
	end
	local fx, fz = pose.x + info.originX, pose.z + info.originZ
	send({ kind = "Move", x = ground.x, z = ground.z, facing = math.atan2(ground.x - fx, ground.z - fz) })
end

-- Gamepad placing: the line lies where the camera looks and turns with it, until R2 places it.
local function aimLine(now: number)
	if not dialHold or UserInputService.PreferredInput ~= Enum.PreferredInput.Gamepad or now - padAt < 0.06 then
		return
	end
	padAt = now
	local ground, look = lookedAt()
	if ground == nil then
		return
	end
	local facing = look + padTurn
	local held, ghost = heldMove, heldGhost
	if held and ghost then
		local still = math.abs(held.x - ground.x) + math.abs(held.z - ground.z) < 0.5
		if still and math.abs(held.facing - facing) < 0.01 then
			return
		end
	end
	local open = if held then held.spacing else nil
	heldMove = { kind = "Move", x = ground.x, z = ground.z, facing = facing, spacing = open }
	heldGhost = { from = ground, to = ground, facing = facing, files = nil, open = open }
	showGhost(ground, ground, facing, true, nil, open)
end

local function buildInputs()
	local folder = ReplicatedStorage:FindFirstChild("Inputs") or Instance.new("Folder")
	folder.Name = "Inputs"
	folder.Parent = ReplicatedStorage
	local context = Instance.new("InputContext")
	context.Name = "OrdersContext"
	context.Priority = 1000
	context.Parent = folder
	local function bind(name: string, key: Enum.KeyCode, pressed: () -> (), released: (() -> ())?)
		local a = Instance.new("InputAction")
		a.Name = name
		a.Type = Enum.InputActionType.Bool
		a.Parent = context
		local b = Instance.new("InputBinding")
		b.KeyCode = key
		b.Parent = a
		a.Pressed:Connect(function()
			if not elsewhere() then
				pressed()
			end
		end)
		if released then
			a.Released:Connect(released) -- always, so nothing stays held behind a panel
		end
	end
	local K = Enum.KeyCode
	local function order(id: string): () -> ()
		return function()
			pressBar(id)
		end
	end
	-- Keys (not Tab: that opens Roblox's player list).
	local keys: { [string]: Enum.KeyCode } =
		{ FireNow = K.F, HoldFire = K.H, Run = K.R, Charge = K.C, Follow = K.Z, Halt = K.X, Formation = K.G }
	for id, key in keys do
		bind(`Order{id}`, key, order(id))
	end
	-- With several regiments (a campaign battle): 1 to 4 and the right stick's click switch between them.
	for i, key in { K.One, K.Two, K.Three, K.Four } do
		bind(`Regiment{i}`, key, function()
			controllers.BrigadeController.pick(i)
		end)
	end
	bind("RegimentNext", K.ButtonR3, function()
		controllers.BrigadeController.next()
	end)
	local function spyglassUp()
		press("Spyglass", true)
	end
	local function spyglassDown()
		press("Spyglass", false)
	end
	for _, key in { K.LeftShift, K.RightShift, K.ButtonL2 } do
		bind(`Spyglass{key.Name}`, key, spyglassUp, spyglassDown)
	end
	-- Position, and Enter to place the line (the wheel is Closer and Wider meanwhile).
	local function position()
		local view = InputController.view()
		if view and (view.positionArmed or (view.canOrder and not view.locked)) then
			press("Position")
		end
	end
	bind("OrderPosition", K.P, position)
	bind("OrderPlace", K.Return, function()
		if dialHold then
			press("Dial:Place")
		end
	end)
	-- The gamepad: some buttons mean something else while a line is laid out.
	local function pad(key: Enum.KeyCode, usual: (() -> ())?, placing: (() -> ())?)
		bind(`Pad{key.Name}`, key, function()
			local fn = if dialHold then placing else usual
			if fn then
				fn()
			end
		end)
	end
	local function dial(what: string): () -> ()
		return function()
			press("Dial:" .. what)
		end
	end
	local function turn(by: number): () -> ()
		return function()
			if not controllers.CameraController.isOverhead() then
				padTurn += by
			end
		end
	end
	pad(K.DPadUp, order("FireNow"))
	pad(K.DPadDown, order("Halt"))
	pad(K.DPadLeft, order("HoldFire"), dial("Closer"))
	pad(K.DPadRight, order("Charge"), dial("Wider"))
	pad(K.ButtonX, order("Formation"))
	pad(K.ButtonB, order("Follow"), dial("Cancel"))
	pad(K.ButtonL3, order("Run"))
	pad(K.ButtonR2, position, dial("Place"))
	pad(K.ButtonL1, nil, turn(-math.rad(15)))
	pad(K.ButtonR1, nil, turn(math.rad(15)))
	pad(K.ButtonA, function()
		if controllers.CameraController.isOverhead() then
			moveToFocus()
		end
	end)
end

local function resetMachine()
	local id = ownId()
	-- Each of my regiments keeps the enemy it was told to fire on (with several: BrigadeController).
	local ids = controllers.BrigadeController.ids()
	if #ids < 2 then
		table.clear(keptFocus)
	elseif commanded then
		keptFocus[commanded] = focusId :: any
	end
	commanded = id
	focusId = if id then keptFocus[id] else nil
	machine = if id then InputMachine.new(id) else nil
	if machine then
		machine.selected = id -- the regiment you command is always the one you order
		machine.focus = focusId
	end
	otherPress = nil
	pendingMarks = nil -- (they were the other regiment's; clearGhost below takes them off the grass)
	following = false
	holdFacing = false
	TargetMark.show(nil)
	TargetChoice.close(choice)
	TargetButtons.hide()
	dialHold, heldMove, heldGhost = false, nil, nil
	clearGhost()
	lockWheel(false)
	setCatcher(false)
	barKey = ""
end

-- Each frame, from SnapshotController's loop: keep the machine's regiment position and the bar current.
function InputController.update(_dt: number)
	local m = machine
	local info = battleInfo()
	local pose = ownPose()
	if m and info and pose then
		InputMachine.setRegimentPosition(
			m,
			{ x = pose.x + info.originX, z = pose.z + info.originZ },
			pose.facing,
			pose.strength,
			Formations.FILE_SPACING * Formations.DRAW_SPREAD,
			pose.spacing or 1
		)
	end
	local marks = pendingMarks
	if marks and marks.used > 0 and info and pose then
		local px, pz = pose.x + info.originX, pose.z + info.originZ
		if math.sqrt((px - marks.x) ^ 2 + (pz - marks.z) ^ 2) < 4 or os.clock() - marks.at > 25 then
			pendingMarks = nil
			fadeMarks(marks.used)
		end
	end
	local now = os.clock()
	updateFocus()
	updateChoice()
	updateCharge(now)
	aimLine(now)
	local view = InputController.view()
	local hud = controllers.HudController
	local id = ownId()
	if pose and id and now - cardAt >= 0.2 then
		cardAt = now
		-- Full strength is his unit's own, less the two with the colours (it was the most this place ever had, so
		-- riders who followed a line regiment read "20 of 40").
		local mine = rosterEntry(id)
		local slots = if mine then (mine :: any).slots else nil
		hud.card(Card.view({
			strength = pose.strength,
			full = math.max(pose.strength, (slots or 0) - 2),
			morale = pose.morale,
			moraleState = SnapshotCodec.MORALE_STATES[pose.moraleState] or "Steady",
			reloadPhase = pose.reloadPhase,
			disordered = bit32.band(pose.flags, SnapshotCodec.FLAGS.disordered) ~= 0,
			braced = bit32.band(pose.flags, SnapshotCodec.FLAGS.braced) ~= 0,
			charging = bit32.band(pose.flags, SnapshotCodec.FLAGS.charging) ~= 0,
			locked = bit32.band(pose.flags, SnapshotCodec.FLAGS.locked) ~= 0,
			inMelee = bit32.band(pose.flags, SnapshotCodec.FLAGS.inMelee) ~= 0,
		}, controllers.LabelController.status(id), now))
	end
	if view == nil then
		if barKey ~= "none" then
			hud.setVisible(false)
			barKey = "none"
		end
		return
	end
	local key =
		`{view.role}{view.formation}{view.holdFire}{view.following}{view.holdFacing}{view.chargeArmed}{view.waypointArmed}{view.canOrder}{view.chargeReady}{view.locked}{view.marching}{view.inRange}{view.fallBack}{view.positionArmed}{view.stakes}{view.staking}{view.running}{view.canister}{view.changing}{view.mortar}{view.carried}{ContextBar.tired(
			view
		)}`
	if key ~= barKey then
		barKey = key
		hud.refresh(view)
		hud.setVisible(true)
	end
end

function InputController.init(c: { [string]: any })
	controllers = c
end

function InputController.start()
	orderRemote = Remotes.event("Order")
	refreshGroundFilter()
	Workspace.ChildAdded:Connect(refreshGroundFilter)
	buildInputs()
	controllers.HudController.onPress(press)
	resetMachine()
	Players.LocalPlayer:GetAttributeChangedSignal("RegimentId"):Connect(resetMachine)
	Players.LocalPlayer:GetAttributeChangedSignal("ChargeRefused"):Connect(function()
		local why, left = string.match(tostring(Players.LocalPlayer:GetAttribute("ChargeRefused")), "^(%a+),(%d+)")
		local text = if why then (Strings.Belt :: any).ChargeRefused[why] else nil
		if text then
			hint((string.gsub(text, "{n}", left or "")), 2.5)
		end
	end)
	UserInputService.InputBegan:Connect(onBegan)
	UserInputService.InputChanged:Connect(onChanged)
	UserInputService.InputEnded:Connect(onEnded)
	-- The sword and spyglass are Roblox Tools: no backpack bar for them.
	pcall(function()
		game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	end)
	-- Another input mid-placing (each lays a line out its own way): drop a lit Position.
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		local m = machine
		if m and m.positionArmed then
			stopPlacing()
		end
	end)
end

return InputController
