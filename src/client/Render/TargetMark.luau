--!strict
--[[
	TargetMark (Dec 24, Jeremy: "allow you to select which unit to focus fire on or charge instead of
	it being 'closer' all the time"): a small red chevron over the enemy regiment the player picked,
	pointing down at it, the same size on screen near or far and seen through smoke and buildings
	(AlwaysOnTop). It bobs a little so it reads as a marker, not part of the scene. Built from frames,
	no uploaded picture. InputController moves it each frame (show) or hides it (show(nil)).
]]

local UserInputService = game:GetService("UserInputService")

local TargetMark = {}

TargetMark.ABOVE = 5 -- studs over the men's chests
TargetMark.SIZE_PC, TargetMark.SIZE_PHONE = 26, 30 -- pixels
TargetMark.COLOR = Color3.fromRGB(214, 40, 32)

TargetMark.FLASH = 0.45 -- seconds of the pop when a target is picked

local gui: BillboardGui? = nil
local att: Attachment? = nil
local scale: UIScale? = nil
local flashAt = -math.huge

local function build(): (BillboardGui, Attachment)
	local a = Instance.new("Attachment")
	a.Name = "TargetMark"
	a.Parent = workspace.Terrain
	local g = Instance.new("BillboardGui")
	g.Name = "TargetMark"
	g.AlwaysOnTop = true
	g.LightInfluence = 0
	g.ResetOnSpawn = false
	g.Adornee = a
	local size = if UserInputService.PreferredInput == Enum.PreferredInput.Touch
		then TargetMark.SIZE_PHONE
		else TargetMark.SIZE_PC
	g.Size = UDim2.fromOffset(size, size)
	-- Two bars leaning in make the V; a dark edge keeps it readable on red coats and bright sky.
	for _, lean in { -1, 1 } do
		local bar = Instance.new("Frame")
		bar.Name = if lean < 0 then "Left" else "Right"
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position = UDim2.fromScale(0.5 + lean * 0.18, 0.42)
		bar.Size = UDim2.fromScale(0.22, 0.72)
		bar.Rotation = -lean * 38
		bar.BackgroundColor3 = TargetMark.COLOR
		bar.BorderSizePixel = 0
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = bar
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(30, 10, 8)
		stroke.Thickness = 1.5
		stroke.Parent = bar
		bar.Parent = g
	end
	local sc = Instance.new("UIScale")
	sc.Parent = g
	scale = sc
	local player = game:GetService("Players").LocalPlayer
	g.Parent = player:WaitForChild("PlayerGui")
	return g, a
end

-- The pick was just made: the marker pops big and white, then settles back to red (with the
-- confirm sound, played by InputController).
function TargetMark.flash()
	flashAt = os.clock()
end

-- How far into the pop (1 just picked .. 0 settled): pure, for the spec.
function TargetMark.pop(since: number): number
	if since < 0 or since >= TargetMark.FLASH then
		return 0
	end
	return 1 - since / TargetMark.FLASH
end

-- Over `at` (the picked regiment's middle, at chest height), or hidden with nil.
function TargetMark.show(at: Vector3?)
	if at == nil then
		if gui then
			gui.Enabled = false
		end
		return
	end
	if gui == nil or att == nil then
		gui, att = build()
	end
	local bob = math.sin(os.clock() * 4) * 0.4
	local a = att :: Attachment
	a.WorldPosition = at + Vector3.new(0, TargetMark.ABOVE + bob, 0)
	local g = gui :: BillboardGui
	g.Enabled = true
	local p = TargetMark.pop(os.clock() - flashAt)
	if scale then
		scale.Scale = 1 + 0.8 * p
	end
	local color = TargetMark.COLOR:Lerp(Color3.new(1, 1, 1), p)
	for _, name in { "Left", "Right" } do
		local bar = g:FindFirstChild(name) :: Frame?
		if bar then
			bar.BackgroundColor3 = color
		end
	end
end

return TargetMark
