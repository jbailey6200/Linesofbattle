--!strict
--[[
	CameraController (bible 8.6, Jeremy Dec 21): by default Roblox's own third-person camera close
	behind the player's officer (wheel zoom, right-drag orbit, pinch on phones). V toggles the
	optional overhead RTS camera below.
	- 40 to 260 studs high, tilted 45° (low) to 70° (high); it looks at a focus point on the ground.
	- PC: WASD to pan, wheel to zoom, Q and E to rotate. Gamepad: left stick pans, right stick rotates
	  (x) and zooms (y), bumpers rotate. Phone: two-finger drag pans, pinch zooms, twist rotates.
	- Snap to my regiment: Space or gamepad Y.
	- Third person (default) whenever the officer exists: this camera's keys are switched off so
	  WASD walks him.
	- Bounds: the map plus a 100-stud margin (until maps carry their size: ±1,600 studs from the origin).
	Keys and sticks use the Input Action System (InputContext / InputAction / InputBinding); the touch
	gestures and the mouse wheel use UserInputService's gesture and wheel events.
	SnapshotController calls update(dt) from the one RenderStepped loop, before the renderers.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local CameraController = {}

local MIN_H, MAX_H = 40, 260
local MIN_TILT, MAX_TILT = 45, 70
local HALF_MAP, MARGIN = 1600, 100
local PAN_PER_HEIGHT = 0.9 -- studs per second per stud of height
local ROTATE_SPEED = math.rad(90)
local ZOOM_STEP = 0.12 -- share of height per wheel notch

local focus = Vector2.new(0, 0)
local yaw = 0 -- 0 looks toward +z
local height = 110
local origin = Vector2.new(0, 0)
local snapTarget: (() -> Vector2?)? = nil

local cameraContext: InputContext? = nil
local following = false
local overhead = false -- V: the optional overhead camera
local pan: InputAction? = nil
local rotate: InputAction? = nil
local look: InputAction? = nil

local function action(context: InputContext, name: string, kind: Enum.InputActionType): InputAction
	local a = Instance.new("InputAction")
	a.Name = name
	a.Type = kind
	a.Parent = context
	return a
end

local function binding(parent: InputAction, props: { [string]: any })
	local b = Instance.new("InputBinding")
	for k, v in props do
		(b :: any)[k] = v
	end
	b.Parent = parent
end

local function buildInputs()
	local folder = ReplicatedStorage:FindFirstChild("Inputs") or Instance.new("Folder")
	folder.Name = "Inputs"
	folder.Parent = ReplicatedStorage
	local context = Instance.new("InputContext")
	context.Name = "CameraContext"
	context.Priority = 2000
	context.Sink = true
	context.Parent = folder
	cameraContext = context

	pan = action(context, "CameraPan", Enum.InputActionType.Direction2D)
	binding(
		pan :: InputAction,
		{ Up = Enum.KeyCode.W, Down = Enum.KeyCode.S, Left = Enum.KeyCode.A, Right = Enum.KeyCode.D }
	)
	binding(pan :: InputAction, { KeyCode = Enum.KeyCode.Thumbstick1 })

	rotate = action(context, "CameraRotate", Enum.InputActionType.Direction1D)
	binding(rotate :: InputAction, { Up = Enum.KeyCode.E, Down = Enum.KeyCode.Q })
	binding(rotate :: InputAction, { Up = Enum.KeyCode.ButtonR1, Down = Enum.KeyCode.ButtonL1 })

	look = action(context, "CameraLook", Enum.InputActionType.Direction2D)
	binding(look :: InputAction, { KeyCode = Enum.KeyCode.Thumbstick2 })

	local snap = action(context, "CameraSnap", Enum.InputActionType.Bool)
	binding(snap, { KeyCode = Enum.KeyCode.Space })
	binding(snap, { KeyCode = Enum.KeyCode.ButtonY })
	snap.Pressed:Connect(function()
		CameraController.snap()
	end)
end

local function clampFocus()
	local limit = HALF_MAP + MARGIN
	focus = Vector2.new(
		math.clamp(focus.X, origin.X - limit, origin.X + limit),
		math.clamp(focus.Y, origin.Y - limit, origin.Y + limit)
	)
end

local function zoomBy(factor: number)
	height = math.clamp(height * factor, MIN_H, MAX_H)
end

-- Pan in screen terms: x to the right, y forward, in studs.
local function panBy(dx: number, dy: number)
	local fx, fz = math.sin(yaw), math.cos(yaw)
	local rx, rz = -fz, fx -- screen right when looking along (fx, fz)
	focus += Vector2.new(rx * dx + fx * dy, rz * dx + fz * dy)
	clampFocus()
end

-- Centers the camera (and its bounds) on the battlefield, in world studs.
function CameraController.setBattle(centerX: number, centerZ: number)
	origin = Vector2.new(centerX, centerZ)
	focus = Vector2.new(centerX, centerZ)
end

-- A function returning the point to snap to (my regiment's center), or nil.
function CameraController.setSnapTarget(fn: () -> Vector2?)
	snapTarget = fn
end

function CameraController.snap()
	local target = if snapTarget then snapTarget() else nil
	if target then
		focus = target
		clampFocus()
	end
end

-- A one-finger or mouse drag on open ground (InputController): the ground follows the pointer.
function CameraController.dragBy(deltaPixels: Vector2)
	local studsPerPixel = height / 400
	panBy(-deltaPixels.X * studsPerPixel, deltaPixels.Y * studsPerPixel)
end

function CameraController.state(): { focus: Vector2, yaw: number, height: number }
	return { focus = focus, yaw = yaw, height = height }
end

-- Follow mode (8.7): the chase camera behind the officer (Roblox's own follow camera), and WASD and
-- the sticks go to walking him. Returns true while it is in charge.
local function chase(): boolean
	local player = Players.LocalPlayer
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local pinned = typeof(player:GetAttribute("CameraEye")) == "Vector3"
	local want = humanoid ~= nil and not overhead and not pinned
	local camera = workspace.CurrentCamera
	if want ~= following then
		following = want
		if cameraContext then
			cameraContext.Enabled = not want
		end
		if want then
			camera.CameraType = Enum.CameraType.Custom
			camera.CameraSubject = humanoid
		else
			-- Back to the command camera, over where the officer stands.
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				focus = Vector2.new(root.Position.X, root.Position.Z)
				clampFocus()
			end
		end
	end
	player:SetAttribute("CameraMode", if following then "Chase" else "Command")
	return following
end

function CameraController.update(dt: number)
	if chase() then
		return
	end
	if pan then
		local p = pan:GetState() :: Vector2
		local speed = PAN_PER_HEIGHT * height * dt
		panBy(p.X * speed, p.Y * speed)
	end
	if rotate then
		yaw += (rotate:GetState() :: number) * ROTATE_SPEED * dt
	end
	if look then
		local l = look:GetState() :: Vector2
		yaw += l.X * ROTATE_SPEED * dt
		zoomBy(1 - l.Y * dt)
	end
	local tilt = math.rad(MIN_TILT + (MAX_TILT - MIN_TILT) * (height - MIN_H) / (MAX_H - MIN_H))
	local back = height / math.tan(tilt)
	local fx, fz = math.sin(yaw), math.cos(yaw)
	local target = Vector3.new(focus.X, 0, focus.Y)
	local eye = target - Vector3.new(fx, 0, fz) * back + Vector3.new(0, height, 0)
	-- Studio checks can pin the view with two LocalPlayer attributes (CameraEye, CameraTarget).
	local player = Players.LocalPlayer
	local pinnedEye, pinnedTarget = player:GetAttribute("CameraEye"), player:GetAttribute("CameraTarget")
	if typeof(pinnedEye) == "Vector3" and typeof(pinnedTarget) == "Vector3" then
		eye, target = pinnedEye, pinnedTarget
	end
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(eye, target)
end

function CameraController.init(_controllers: { [string]: any }) end

-- Overhead camera on or off (V).
function CameraController.toggleOverhead()
	overhead = not overhead
end

function CameraController.isOverhead(): boolean
	return overhead
end

function CameraController.start()
	buildInputs()
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if not processed and input.KeyCode == Enum.KeyCode.V then
			CameraController.toggleOverhead()
		end
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject, processed: boolean)
		if not processed and input.UserInputType == Enum.UserInputType.MouseWheel then
			zoomBy(1 - input.Position.Z * ZOOM_STEP)
		end
	end)
	local lastPan: Vector2? = nil
	UserInputService.TouchPan:Connect(
		function(touches: { Vector2 }, total: Vector2, _v: Vector2, state: Enum.UserInputState, processed: boolean)
			if processed or #touches < 2 then
				lastPan = nil
				return
			end
			if state == Enum.UserInputState.Begin or lastPan == nil then
				lastPan = total
				return
			end
			local delta = total - (lastPan :: Vector2)
			lastPan = total
			local studsPerPixel = height / 400
			panBy(-delta.X * studsPerPixel, delta.Y * studsPerPixel)
		end
	)
	local lastScale = 1
	UserInputService.TouchPinch:Connect(
		function(_t: { Vector2 }, scale: number, _v: number, state: Enum.UserInputState, processed: boolean)
			if processed then
				return
			end
			if state == Enum.UserInputState.Begin then
				lastScale = 1
			end
			zoomBy(lastScale / math.max(scale, 0.01))
			lastScale = scale
		end
	)
	local lastRot = 0
	UserInputService.TouchRotate:Connect(
		function(_t: { Vector2 }, rotation: number, _v: number, state: Enum.UserInputState, processed: boolean)
			if processed then
				return
			end
			if state == Enum.UserInputState.Begin then
				lastRot = 0
			end
			yaw += math.rad(rotation - lastRot)
			lastRot = rotation
		end
	)
end

return CameraController
