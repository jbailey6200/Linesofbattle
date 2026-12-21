--!strict
--[[
	InputController (bible 9.2, 6.3, 7B.18): touch, mouse and gamepad into orders.
	- Pointer (mouse button 1 or one finger): UserInputService begin / move / end, turned into a
	  ground point (a ray from the camera onto y = 0) and a hit (own regiment, enemy, ground) with
	  HitTest, then fed to InputMachine. Drags from the own regiment draw a ghost line and send a
	  Move with its facing on release (Shift or "+ Waypoint" appends). Drags on open ground pan the
	  camera; a second finger hands over to the camera's pan and pinch.
	- Keys and the gamepad use the Input Action System (OrdersContext in ReplicatedStorage.Inputs):
	  F fire now, H hold fire, C charge, Z follow, X halt, Tab formation, 1 to 8 the bar's buttons;
	  gamepad d-pad up / down / left / right = fire now / halt / hold fire / charge, X formation,
	  A moves to the point at the camera's center.
	- The context bar (HudController) calls back here; every order goes out once through the Order
	  remote as 7 bytes (OrderCodec). The server checks everything again.
	- My regiment is the server-set "RegimentId" attribute on the LocalPlayer.
	SnapshotController calls update(dt) from the one RenderStepped loop.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local Card = require(script.Parent.Parent.Render.Card)
local ContextBar = require(script.Parent.Parent.Input.ContextBar)
local HitTest = require(ReplicatedStorage.Shared.Net.HitTest)
local InputMachine = require(script.Parent.Parent.Input.InputMachine)
local OrderCodec = require(ReplicatedStorage.Shared.Net.OrderCodec)
local OrderRules = require(ReplicatedStorage.Shared.Net.OrderRules)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SnapshotCodec = require(ReplicatedStorage.Shared.Net.SnapshotCodec)
local Strings = require(ReplicatedStorage.Shared.Strings)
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
local ghost: Part? = nil
local ghostArrow: Part? = nil
local orderRemote: RemoteEvent? = nil
local sent = 0
local cardAt = 0
local fullStrength: { [number]: number } = {}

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

-- The world point on the ground (y = 0) under a screen position, or nil (looking at the sky).
local function groundAt(screen: Vector2): InputMachine.Ground?
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return nil
	end
	local ray = camera:ScreenPointToRay(screen.X, screen.Y)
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

-- Ghost line from the regiment to the drag point, with a facing arrow at its end.
local function showGhost(from: InputMachine.Ground, to: InputMachine.Ground, facing: number)
	if ghost == nil then
		local line = Instance.new("Part")
		line.Name = "OrderGhost"
		line.Anchored = true
		line.CanCollide = false
		line.CanQuery = false
		line.CanTouch = false
		line.CastShadow = false
		line.Material = Enum.Material.Neon
		line.Color = Theme.Colors.Ghost
		line.Transparency = 0.35
		ghost = line
		local arrow = line:Clone()
		arrow.Name = "OrderGhostArrow"
		ghostArrow = arrow
	end
	local line, arrow = ghost :: Part, ghostArrow :: Part
	local a, b = Vector3.new(from.x, 0.3, from.z), Vector3.new(to.x, 0.3, to.z)
	local len = (b - a).Magnitude
	if len < 0.1 then
		return
	end
	line.Size = Vector3.new(0.6, 0.2, len)
	line.CFrame = CFrame.lookAt((a + b) / 2, b)
	arrow.Size = Vector3.new(8, 0.2, 1.2) -- the new front, across the facing
	arrow.CFrame = CFrame.new(b) * CFrame.Angles(0, facing, 0)
	line.Parent = Workspace
	arrow.Parent = Workspace
end

local function clearGhost()
	if ghost then
		ghost.Parent = nil
	end
	if ghostArrow then
		ghostArrow.Parent = nil
	end
end

local function send(order: { [string]: any })
	local info = battleInfo()
	local remote = orderRemote
	if info == nil or remote == nil then
		return
	end
	local kind = order.kind
	local wire: OrderCodec.Wire = { kind = kind, x = 0, z = 0, facing = nil, arg = 0 }
	if kind == "Move" then
		wire.x = order.x - info.originX
		wire.z = order.z - info.originZ
		wire.facing = order.facing
		wire.arg = if order.append then 1 else 0
		following = false
	elseif kind == "Charge" or kind == "Target" then
		wire.arg = order.targetId or 0
		if kind == "Charge" then
			following = false
		end
	elseif kind == "FireMode" then
		wire.arg = if order.holdFire then 1 else 0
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
	elseif kind == "HoldFacing" then
		holdFacing = order.on == true
		wire.arg = if holdFacing then 1 else 0
	elseif kind == "Halt" then
		following = false
	end
	remote:FireServer(OrderCodec.encode(wire))
	sent += 1
	Players.LocalPlayer:SetAttribute("OrdersSent", sent)
	barKey = "" -- redraw the bar
end

local function run(intents: { InputMachine.Intent })
	for _, intent in intents do
		if intent.kind == "Order" and intent.order then
			send(intent.order)
		elseif intent.kind == "Ghost" and intent.from and intent.to then
			showGhost(intent.from, intent.to, intent.facing or 0)
		elseif intent.kind == "GhostClear" then
			clearGhost()
		end
	end
	barKey = ""
end

local function press(id: string, arg: any?)
	local m = machine
	if m == nil then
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
	for _, b in ContextBar.buttons(view, Strings) do
		if b.id == id and b.enabled then
			press(id, b.arg)
		end
	end
end

-- For checks (tools/netcheck): press a bar button, or send an order as the drag would.
InputController.press = press
InputController.send = send

-- The bar's view of my regiment, or nil when I have none.
function InputController.view(): ContextBar.View?
	local m = machine
	local pose = ownPose()
	local entry = rosterEntry(ownId())
	if m == nil or pose == nil or entry == nil then
		return nil
	end
	local morale = SnapshotCodec.MORALE_STATES[pose.moraleState] or "Steady"
	return {
		role = entry.role or "Line",
		formation = SnapshotCodec.FORMATIONS[pose.formation] or "Line",
		holdFire = bit32.band(pose.flags, SnapshotCodec.FLAGS.holdFire) ~= 0,
		-- The server's state, not a local toggle (a refused or overridden order showed wrongly).
		following = bit32.band(pose.flags, SnapshotCodec.FLAGS.following) ~= 0,
		holdFacing = bit32.band(pose.flags, SnapshotCodec.FLAGS.holdFacing) ~= 0,
		chargeArmed = m.chargeArmed,
		waypointArmed = m.waypointArmed,
		canOrder = morale ~= "Broken" and morale ~= "Spent" and pose.strength > 0,
	}
end

local function isPointer(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function shiftDown(): boolean
	return UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
end

local function onBegan(input: InputObject, processed: boolean)
	if input.UserInputType == Enum.UserInputType.Touch then
		activeTouches[input] = true
	end
	local m = machine
	if processed or m == nil or not isPointer(input) then
		return
	end
	local count = 0
	for _ in activeTouches do
		count += 1
	end
	if count > 1 then
		-- A second finger: hand everything to the camera's pan and pinch.
		if pointer then
			m.state = if m.selected then "Selected" else "Idle"
			clearGhost()
			pointer = nil
		end
		return
	end
	local screen = Vector2.new(input.Position.X, input.Position.Y)
	local ground = groundAt(screen)
	if ground == nil then
		return
	end
	pointer = input
	lastPointerPos = screen
	run(InputMachine.pointerDown(m, { x = screen.X, y = screen.Y }, ground, hitAt(ground), os.clock()))
end

local function onChanged(input: InputObject, _processed: boolean)
	local m = machine
	if m == nil or pointer == nil then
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
	run(InputMachine.pointerUp(m, ground, hitAt(ground), shiftDown(), os.clock()))
end

-- Gamepad A: move to the ground at the camera's center, facing away from where we stand.
local function moveToFocus()
	local info = battleInfo()
	local pose = ownPose()
	if info == nil or pose == nil then
		return
	end
	local focus = controllers.CameraController.state().focus
	local fx, fz = pose.x + info.originX, pose.z + info.originZ
	send({
		kind = "Move",
		x = focus.X,
		z = focus.Y,
		facing = math.atan2(focus.X - fx, focus.Y - fz),
		append = shiftDown(),
	})
end

local function buildInputs()
	local folder = ReplicatedStorage:FindFirstChild("Inputs") or Instance.new("Folder")
	folder.Name = "Inputs"
	folder.Parent = ReplicatedStorage
	local context = Instance.new("InputContext")
	context.Name = "OrdersContext"
	context.Priority = 1000
	context.Parent = folder
	local function bind(name: string, keys: { Enum.KeyCode }, handler: () -> ())
		local a = Instance.new("InputAction")
		a.Name = name
		a.Type = Enum.InputActionType.Bool
		a.Parent = context
		for _, key in keys do
			local b = Instance.new("InputBinding")
			b.KeyCode = key
			b.Parent = a
		end
		a.Pressed:Connect(handler)
	end
	local named: { [string]: { Enum.KeyCode } } = {
		FireNow = { Enum.KeyCode.F, Enum.KeyCode.DPadUp },
		HoldFire = { Enum.KeyCode.H, Enum.KeyCode.DPadLeft },
		Charge = { Enum.KeyCode.C, Enum.KeyCode.DPadRight },
		Follow = { Enum.KeyCode.Z },
		Halt = { Enum.KeyCode.X, Enum.KeyCode.DPadDown },
		Formation = { Enum.KeyCode.Tab, Enum.KeyCode.ButtonX },
	}
	for _, id in ContextBar.ORDER do
		local keys = named[id]
		if keys then
			bind(`Order{id}`, keys, function()
				pressBar(id)
			end)
		end
	end
	local digits = {
		Enum.KeyCode.One,
		Enum.KeyCode.Two,
		Enum.KeyCode.Three,
		Enum.KeyCode.Four,
		Enum.KeyCode.Five,
		Enum.KeyCode.Six,
		Enum.KeyCode.Seven,
		Enum.KeyCode.Eight,
	}
	for i, id in ContextBar.ORDER do
		bind(`OrderSlot{i}`, { digits[i] }, function()
			pressBar(id)
		end)
	end
	bind("OrderMoveToFocus", { Enum.KeyCode.ButtonA }, moveToFocus)
end

local function resetMachine()
	local id = ownId()
	machine = if id then InputMachine.new(id) else nil
	following = false
	holdFacing = false
	clearGhost()
	barKey = ""
end

-- Each frame, from SnapshotController's loop: keep the machine's regiment position and the bar current.
function InputController.update(_dt: number)
	local m = machine
	local info = battleInfo()
	local pose = ownPose()
	if m and info and pose then
		InputMachine.setRegimentPosition(m, { x = pose.x + info.originX, z = pose.z + info.originZ })
	end
	local view = InputController.view()
	local hud = controllers.HudController
	local now = os.clock()
	local id = ownId()
	if pose and id and now - cardAt >= 0.2 then
		cardAt = now
		fullStrength[id] = math.max(fullStrength[id] or 0, pose.strength)
		hud.card(Card.view({
			strength = pose.strength,
			full = fullStrength[id],
			morale = pose.morale,
			moraleState = SnapshotCodec.MORALE_STATES[pose.moraleState] or "Steady",
			reloadPhase = pose.reloadPhase,
			disordered = bit32.band(pose.flags, SnapshotCodec.FLAGS.disordered) ~= 0,
			braced = bit32.band(pose.flags, SnapshotCodec.FLAGS.braced) ~= 0,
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
		`{view.role}{view.formation}{view.holdFire}{view.following}{view.holdFacing}{view.chargeArmed}{view.waypointArmed}{view.canOrder}`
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
	buildInputs()
	controllers.HudController.onPress(press)
	resetMachine()
	Players.LocalPlayer:GetAttributeChangedSignal("RegimentId"):Connect(resetMachine)
	UserInputService.InputBegan:Connect(onBegan)
	UserInputService.InputChanged:Connect(onChanged)
	UserInputService.InputEnded:Connect(onEnded)
end

return InputController
