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

	Eagle view (Jeremy Dec 21): one continuous zoom. The wheel (or a pinch) zooms Roblox's camera
	out behind the officer to its limit (CHASE_MAX studs); the next notches hand over to this
	overhead camera, starting from exactly where the chase camera was and easing up to 280 studs,
	looking down about 72°. Zooming in past the lowest overhead height eases back down behind the
	officer and hands back to Roblox's camera. V still jumps between the two. While overhead the
	officer's own controls are off (WASD pans, Space snaps to the regiment, right-drag turns the
	view), and back in close view WASD walks him again: keys never do both.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Pinch = require(script.Parent.Parent.Input.Pinch)
local Shots = require(ReplicatedStorage.Shared.Campaign.Shots)
local OfficerTurn = require(script.Parent.Parent.Render.OfficerTurn)
local TwoFingers = require(script.Parent.Parent.Input.TwoFingers)
local ZoomRule = require(script.Parent.Parent.Input.ZoomRule)

local CameraController = {}
local wheel: (z: number) -> ()
CameraController.wheelLocked = false -- set by InputController while a line is being dragged out

local MIN_H, MAX_H = 40, 280
local MIN_TILT, MAX_TILT = 45, 72
local CHASE_MAX = 70 -- studs: Roblox's own zoom limit behind the officer
local BLEND = 0.45 -- seconds to ease between the chase and overhead cameras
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
local overhead = false -- V or zooming out past the chase limit: the overhead (eagle) camera
local blendFrom: CFrame? = nil -- easing from this camera frame...
local blendT = 1 -- ...over BLEND seconds (1 = done)
local returning = false -- easing back down to hand over to the chase camera
local turning = false -- right mouse held in overhead: drag turns the view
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

-- The player's walking controls (PlayerModule), switched off while the overhead camera owns WASD.
local controls: any = nil
local function setWalking(on: boolean)
	if controls == nil then
		local scripts = Players.LocalPlayer:FindFirstChild("PlayerScripts")
		local module = scripts and scripts:FindFirstChild("PlayerModule")
		if module and module:IsA("ModuleScript") then
			local ok, pm = pcall(function(): any
				return (require :: any)(module)
			end)
			if ok and type(pm) == "table" then
				local got, c = pcall(function(): any
					return (pm :: any):GetControls()
				end)
				controls = if got then c else nil
			end
		end
	end
	if controls then
		if on then
			controls:Enable()
		else
			controls:Disable()
		end
	end
end

-- Hand over to the overhead camera from wherever the camera is now (no jump).
local function enterOverhead()
	if overhead then
		return
	end
	-- In the field camp (no regiment) there is nothing to command from above.
	if workspace:GetAttribute("LobbyOn") == true and Players.LocalPlayer:GetAttribute("RegimentId") == nil then
		return
	end
	local camera = workspace.CurrentCamera
	local cf = camera.CFrame
	local ahead = cf.LookVector
	yaw = math.atan2(ahead.X, ahead.Z)
	-- Focus on the ground point the camera looked at (where its ray meets y = 0, or the officer).
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		focus = Vector2.new(root.Position.X, root.Position.Z)
	end
	height = MIN_H + 20
	clampFocus()
	blendFrom, blendT = cf, 0
	returning = false
	overhead = true
end

-- Back to the chase camera: ease down behind the officer first, then let Roblox's camera take over.
local function leaveOverhead()
	if not overhead or returning then
		return
	end
	returning = true
	blendFrom, blendT = workspace.CurrentCamera.CFrame, 0
end

-- The camera frame for the overhead state (and its tilt from the height).
local function overheadFrame(): CFrame
	local tilt = math.rad(MIN_TILT + (MAX_TILT - MIN_TILT) * (height - MIN_H) / (MAX_H - MIN_H))
	local back = height / math.tan(tilt)
	local fx, fz = math.sin(yaw), math.cos(yaw)
	local target = Vector3.new(focus.X, 0, focus.Y)
	local eye = target - Vector3.new(fx, 0, fz) * back + Vector3.new(0, height, 0)
	return CFrame.lookAt(eye, target)
end

-- Where the chase camera will sit when it takes over again: behind the officer at its limit.
local function chaseFrame(): CFrame?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return nil
	end
	local fx, fz = math.sin(yaw), math.cos(yaw)
	local at = root.Position + Vector3.new(0, 2, 0)
	local eye = at - Vector3.new(fx, 0, fz) * CHASE_MAX * 0.9 + Vector3.new(0, CHASE_MAX * 0.45, 0)
	return CFrame.lookAt(eye, at)
end

-- How far Roblox's chase camera is from the officer now (studs), or nil when not chasing.
local function chaseDistance(): number?
	local camera = workspace.CurrentCamera
	local character = Players.LocalPlayer.Character
	local head = character and character:FindFirstChild("Head")
	if not following or head == nil or not head:IsA("BasePart") then
		return nil
	end
	return (camera.CFrame.Position - head.Position).Magnitude
end

local CHASE_MIN = 6 -- studs: the closest a pinch brings the chase camera

-- Holds Roblox's chase camera at `d` studs from the officer (touch zoom, item 20).
local function setChaseZoom(d: number)
	local player = Players.LocalPlayer
	player.CameraMinZoomDistance = 0.5
	player.CameraMaxZoomDistance = d
	player.CameraMinZoomDistance = d
end

-- One wheel notch (or pinch step): out > 0. Hands over between the cameras at their limits.
local function zoomNotch(out: number)
	if following then
		local d = chaseDistance()
		-- At (or near) Roblox's zoom limit the next notch out hands over to the eagle view. Roblox's
		-- camera may stop a little short of the limit (it measures from the body, this from the head).
		if out > 0 and d and d >= CHASE_MAX * ZoomRule.HAND_OVER then
			enterOverhead()
		end
		return -- otherwise Roblox's own camera zooms
	end
	if overhead and not returning then
		if out < 0 and height <= MIN_H + 0.5 then
			leaveOverhead()
			return
		end
		zoomBy(1 + out * ZOOM_STEP)
	end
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
		setWalking(want or humanoid == nil)
		if want then
			camera.CameraType = Enum.CameraType.Custom
			camera.CameraSubject = humanoid
			Players.LocalPlayer.CameraMaxZoomDistance = CHASE_MAX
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

local isStudio = game:GetService("RunService"):IsStudio()

-- Studio checks read how high the camera is above the officer (studs) and the mode (CameraMode).
local function reportHeight()
	if not isStudio then
		return
	end
	local root = Players.LocalPlayer.Character and Players.LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		Players.LocalPlayer:SetAttribute(
			"CameraHeight",
			math.round(workspace.CurrentCamera.CFrame.Position.Y - root.Position.Y)
		)
	end
end

-- With no PlayerModule in PlayerScripts there is no Roblox follow camera (Dec 24 Studio check: after
-- the march out the view stayed at the camp fire): follow the officer ourselves, behind and above him.
local followYaw: number? = nil
local function ownFollow(dt: number)
	if workspace.CurrentCamera:GetAttribute("HeldBy") ~= nil then
		followYaw = nil
		return -- another view has the camera (the regiment designer's stage)
	end
	local scripts = Players.LocalPlayer:FindFirstChild("PlayerScripts")
	if scripts and scripts:FindFirstChild("PlayerModule") then
		return -- Roblox's camera follows him
	end
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return
	end
	local ahead = root.CFrame.LookVector
	local want = math.atan2(ahead.X, ahead.Z)
	local turn = followYaw or want
	local d = (want - turn + math.pi) % (2 * math.pi) - math.pi
	turn += d * math.min(1, dt * 4)
	followYaw = turn
	local back = Vector3.new(math.sin(turn), 0, math.cos(turn)) * 14
	local at = root.Position + Vector3.new(0, 2, 0)
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	-- Through the spyglass he looks level from his own eye, the way he faces (Dec 24 Studio check: from
	-- the chase spot, tilted down at him, the glass showed only the grass at his feet).
	local glass = script.Parent:FindFirstChild("SpyglassController")
	if glass and (require(glass) :: any).isUp() then
		local eye = root.Position + Vector3.new(0, 2.5, 0)
		camera.CFrame = CFrame.lookAt(eye, eye + back)
		return
	end
	camera.CFrame = CFrame.lookAt(at - back + Vector3.new(0, 5, 0), at)
end

-- A campaign scene has the view (UI/Film): its frame now, and its lens (degrees); nil gives the view back.
local filmed: CFrame? = nil
local filmedLens: number? = nil
function CameraController.film(frame: CFrame?, lens: number?)
	if frame == nil and filmedLens then
		workspace.CurrentCamera.FieldOfView = Shots.LENS
	end
	filmedLens = if frame then lens else nil
	if frame == nil and filmed ~= nil and following then
		workspace.CurrentCamera.CameraType = Enum.CameraType.Custom -- Roblox's own follow camera goes on
	end
	filmed = frame
end

function CameraController.filming(): boolean
	return filmed ~= nil
end

function CameraController.update(dt: number)
	OfficerTurn.update(dt)
	if filmed then
		local camera = workspace.CurrentCamera
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = filmed
		camera.FieldOfView = filmedLens or Shots.LENS
		return
	end
	if chase() then
		ownFollow(dt)
		reportHeight()
		return
	end
	followYaw = nil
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
	local frame = overheadFrame()
	if returning then
		frame = chaseFrame() or frame
	end
	if blendFrom and blendT < 1 then
		blendT = math.min(1, blendT + dt / BLEND)
		local u = blendT * blendT * (3 - 2 * blendT) -- ease in and out
		frame = (blendFrom :: CFrame):Lerp(frame, u)
		if blendT >= 1 then
			blendFrom = nil
			if returning then
				-- Down behind the officer: Roblox's camera takes over from here.
				returning = false
				overhead = false
			end
		end
	end
	-- Studio checks can pin the view with two LocalPlayer attributes (CameraEye, CameraTarget).
	local player = Players.LocalPlayer
	local pinnedEye, pinnedTarget = player:GetAttribute("CameraEye"), player:GetAttribute("CameraTarget")
	if typeof(pinnedEye) == "Vector3" and typeof(pinnedTarget) == "Vector3" then
		frame = CFrame.lookAt(pinnedEye, pinnedTarget)
	end
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = frame
	reportHeight()
end

function CameraController.init(_controllers: { [string]: any }) end

-- Overhead camera on or off (V): the same eased hand-over as zooming.
function CameraController.toggleOverhead()
	if overhead then
		leaveOverhead()
	else
		enterOverhead()
	end
end

function CameraController.isOverhead(): boolean
	return overhead
end

-- One wheel notch: z > 0 is toward the screen (zoom in), as MouseWheel reports it.
wheel = function(z: number)
	if CameraController.wheelLocked then
		return -- a drag is laying out a line: the wheel sets its spacing (InputController)
	end
	zoomNotch(-z)
end

--[[
	Item 20: one continuous two-finger zoom, from close behind the officer to the eagle view and back.
	We follow the fingers ourselves (TwoFingers): Roblox's TouchPinch counts as used up whenever a thumb
	is in the thumbstick's corner. Behind the officer we hold Roblox's chase camera at the distance the
	pinch asks for (ZoomRule), and near CHASE_MAX it hands over to the overhead camera, as the wheel does.
]]
local fingers = TwoFingers.new()
local gesture = Pinch.begin()
local pinchDistance: number? = nil -- the chase distance this pinch asks for; nil between pinches

-- Where a finger landed: nil on a button, a list or a panel, else whether it's on the thumbstick's side.
local function touchPlace(input: InputObject): boolean?
	local gui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if gui then
		for _, o in gui:GetGuiObjectsAtPosition(input.Position.X, input.Position.Y) do
			if o:IsA("GuiButton") or o:IsA("ScrollingFrame") then
				return nil
			end
			-- Roblox's thumbstick frame and the clear frames of an armed Position are open ground.
			local screen = o:FindFirstAncestorOfClass("ScreenGui")
			local open = screen and (screen.Name == "TouchGui" or screen.Name == "PositionCatcher")
			if o.Active and not open then
				return nil
			end
		end
	end
	-- Roblox's thumbstick: the left 40% of the screen, its lower two thirds.
	local size = workspace.CurrentCamera.ViewportSize
	return following and input.Position.X < size.X * 0.4 and input.Position.Y > size.Y * 0.3
end

local function endPinch()
	gesture = Pinch.begin()
	if pinchDistance ~= nil then
		pinchDistance = nil
		if following then
			setWalking(true) -- a thumb in the thumbstick's corner didn't walk him during the pinch
		end
	end
end

local function pinchTo(scale: number)
	local m = Pinch.update(gesture, scale)
	if m == 1 or CameraController.wheelLocked or workspace.CurrentCamera:GetAttribute("HeldBy") ~= nil then
		return
	end
	if following then
		if pinchDistance == nil then
			pinchDistance = math.clamp(chaseDistance() or CHASE_MAX / 2, CHASE_MIN, CHASE_MAX)
			setWalking(false)
		end
		local want, over = ZoomRule.chase(pinchDistance :: number, m, CHASE_MIN, CHASE_MAX)
		pinchDistance = want
		setChaseZoom(want)
		if over then
			enterOverhead()
		end
	elseif overhead and not returning then
		if m < 1 and height <= MIN_H + 0.5 then
			leaveOverhead()
			setChaseZoom(CHASE_MAX - 1)
			pinchDistance = CHASE_MAX - 1
		else
			zoomBy(m)
		end
	end
end

local function startPinch()
	local glass = script.Parent:FindFirstChild("SpyglassController")
	UserInputService.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		if glass and (require(glass) :: any).isUp() then
			return
		end
		local stick = touchPlace(input)
		if stick ~= nil then
			endPinch()
			TwoFingers.began(fingers, input, input.Position.X, input.Position.Y, os.clock(), stick)
		end
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Touch then
			local scale = TwoFingers.moved(fingers, input, input.Position.X, input.Position.Y)
			if scale then
				pinchTo(scale)
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Touch then
			TwoFingers.ended(fingers, input)
			endPinch()
		end
	end)
	-- A call or the home screen can swallow the finger's end.
	UserInputService.WindowFocusReleased:Connect(function()
		fingers = TwoFingers.new()
		endPinch()
	end)
end

function CameraController.start()
	buildInputs()
	-- Studio checks only: a script sets the LocalPlayer's TestWheel attribute to a notch (+1 in,
	-- -1 out) to drive the same wheel handler, and reads CameraMode / CameraHeight back.
	if game:GetService("RunService"):IsStudio() then
		local player = Players.LocalPlayer
		player:GetAttributeChangedSignal("TestWheel"):Connect(function()
			local z = player:GetAttribute("TestWheel")
			if type(z) == "number" and z ~= 0 then
				wheel(z)
				player:SetAttribute("TestWheel", 0)
			end
		end)
		-- ... and TestWheelLocked to stand in for a line being dragged out (InputController sets
		-- wheelLocked then, and its own wheel handler opens the spacing: InputMachine spec).
		player:GetAttributeChangedSignal("TestWheelLocked"):Connect(function()
			CameraController.wheelLocked = player:GetAttribute("TestWheelLocked") == true
		end)
	end
	-- Item 21: the officer never climbs (soldiers' parts collide with nothing anyway, Soldiers group).
	local function noClimb(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:IsA("Humanoid") then
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
		end
	end
	local me = game:GetService("Players").LocalPlayer
	if me.Character then
		task.spawn(noClimb, me.Character)
	end
	me.CharacterAdded:Connect(noClimb)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if not processed and input.KeyCode == Enum.KeyCode.V then
			CameraController.toggleOverhead()
		end
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if not processed and input.UserInputType == Enum.UserInputType.MouseButton2 then
			turning = true
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			turning = false
		end
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject, processed: boolean)
		-- Roblox's own camera takes the wheel for its zoom, which marks wheel events as processed:
		-- counting only unprocessed ones meant the chase camera never handed over to the eagle view
		-- (Jeremy Dec 22). A wheel over a scrolling GUI still stays the GUI's.
		local overGui = false
		if input.UserInputType == Enum.UserInputType.MouseWheel and processed then
			local gui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
			if gui then
				for _, o in gui:GetGuiObjectsAtPosition(input.Position.X, input.Position.Y) do
					if o:IsA("ScrollingFrame") then
						overGui = true
					end
				end
			end
		end
		if (processed and input.UserInputType ~= Enum.UserInputType.MouseWheel) or overGui then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			wheel(input.Position.Z)
		elseif input.UserInputType == Enum.UserInputType.MouseMovement and turning and overhead then
			yaw -= input.Delta.X * 0.005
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
	startPinch()
	-- Back to camp from the eagle view: down to his own body (it stayed up, and he couldn't walk).
	me:GetAttributeChangedSignal("RegimentId"):Connect(function()
		if workspace:GetAttribute("LobbyOn") == true and me:GetAttribute("RegimentId") == nil then
			leaveOverhead()
		end
	end)
	-- On a phone Roblox's default camera swings round by itself as he walks (Follow), so a player
	-- loses his bearings (Jeremy Dec 24: "I was getting lost on mobile"). Classic turns only with his finger:
	-- set as StarterPlayer.DevTouchCameraMovementMode in the project files (a client may not set it).
	local lastRot = 0
	UserInputService.TouchRotate:Connect(
		function(_t: { Vector2 }, rotation: number, _v: number, state: Enum.UserInputState, processed: boolean)
			if processed then
				return
			end
			if state == Enum.UserInputState.Begin then
				lastRot = 0
			end
			-- A small twist deadzone so a pinch's wobble doesn't turn the view (item 20).
			if math.abs(rotation) < 6 then
				return
			end
			if lastRot == 0 then
				lastRot = rotation -- past the deadzone: turn from here, no jump
			end
			yaw += math.rad(rotation - lastRot)
			lastRot = rotation
		end
	)
end

return CameraController
