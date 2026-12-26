--!strict
--[[
	Speaker: whoever speaks in the campaign, in a small ornate frame beside his words (Jeremy, Dec 26:
	"Whenever a character talks they should have a small ornate frame with their character speaking").
	- The man himself, live: a soldier of the game in his own look and face (Config/People) in a ViewportFrame,
	  nodding as he talks. No picture of him is uploaded, and one at most is ever drawn.
	- His name on a red ribbon, and the words coming up as he says them.
	- put: in a scene's lower bar, or on a panel of its own in battle. step: every frame. clear: before its
	  gui goes (his body is kept for the next time). drop: the campaign battle is over.
	Frames from the ForgeGUI sheet when it is there (UI/Sheet), plain ones else.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CampaignScenes = require(ReplicatedStorage.Shared.Config.CampaignScenes)
local People = require(ReplicatedStorage.Shared.Config.People)
local SoldierFactory = require(script.Parent.Parent.Controllers.SoldierFactory)
local ArmsKit = require(script.Parent.Parent.Render.ArmsKit)
local Sheet = require(script.Parent.Sheet)

local Speaker = {}

local FONT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Regular)
local BOLD = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local CREAM = Color3.fromHex("F3EAD4")
local NAVY, BRASS, RED = Color3.fromHex("1C2433"), Color3.fromHex("E2B84E"), Color3.fromHex("97302B")
local SHARE = 0.86 -- of a line's time in which its last word is up
local LOOK_AT, LOOK_FROM = Vector3.new(0, 1.78, 0), Vector3.new(0, 0.8, -11) -- his face; the eye from there
local TURN = -20 -- degrees he stands turned from us

type Bust = { rig: SoldierFactory.Rig, home: Instance? }
type Shown = { words: TextLabel, length: number, bust: Bust?, seconds: number, from: number }

local busts: { [string]: Bust } = {}
local shown: Shown? = nil

-- Out of the picture, and out of sight in the world.
local function away(b: Bust)
	b.rig.model.Parent = b.home
	b.rig.root.CFrame = CFrame.new(0, -500, 0)
end

-- His body, dressed once a battle: ahead of time, so that his hat is there when he first speaks.
local function bust(name: string): Bust?
	local have = busts[name]
	local person = People.named(name)
	if have or person == nil then
		return have
	end
	local ok, why = pcall(function()
		local r = SoldierFactory.acquire()
		local b = { rig = r, home = r.model.Parent }
		busts[name] = b
		local custom = SoldierFactory.custom(person.look, "Line")
		custom.face = person.face
		SoldierFactory.dress(r, SoldierFactory.sideLook(1), 1, false, 1, true, false, custom)
		ArmsKit.unhand(r.model)
		away(b)
	end)
	if not ok then
		warn("[Speaker]", name, why)
	end
	return busts[name]
end

function Speaker.load(lines: { [string]: CampaignScenes.Line })
	for _, line in lines do
		bust(line.who)
	end
end

local function frame(parent: Instance, name: string, sheet: string, corner: number): ImageLabel
	local f = Instance.new("ImageLabel")
	f.Name = name
	f.BorderSizePixel = 0
	if Sheet.has(sheet) then
		Sheet.slice(f, sheet, corner)
	else
		f.BackgroundColor3 = NAVY
		local s = Instance.new("UIStroke")
		s.Color = BRASS
		s.Thickness = 2
		s.Parent = f
	end
	f.Parent = parent
	return f
end

local function picture(parent: Instance, who: string): Bust?
	local b = bust(who)
	local back = Instance.new("Frame")
	back.Name = "Sky"
	back.BorderSizePixel = 0
	back.BackgroundColor3 = Color3.new(1, 1, 1)
	back.Size = UDim2.fromScale(1, 1)
	local shade = Instance.new("UIGradient") -- lighter behind his face
	shade.Rotation = 90
	shade.Color = ColorSequence.new(Color3.fromHex("6F87A8"), Color3.fromHex("273551"))
	shade.Parent = back
	back.Parent = parent
	if b == nil then
		return nil
	end
	local view = Instance.new("ViewportFrame")
	view.Name = "Bust"
	view:SetAttribute("Who", who)
	view.BackgroundTransparency = 1
	view.Size = UDim2.fromScale(1, 1)
	view.Ambient = Color3.fromRGB(176, 172, 172)
	view.LightColor = Color3.fromRGB(255, 240, 214)
	view.LightDirection = Vector3.new(0.6, -0.8, 1)
	local camera = Instance.new("Camera")
	local person = People.named(who)
	camera.FieldOfView = if person then person.view else 27
	camera.CFrame = CFrame.lookAt(LOOK_AT + LOOK_FROM, LOOK_AT)
	camera.Parent = view
	view.CurrentCamera = camera
	local world = Instance.new("WorldModel")
	world.Parent = view
	SoldierFactory.disarm(b.rig, false)
	SoldierFactory.disarm(b.rig, true) -- (again: his musket may have come since)
	b.rig.model.Parent = world
	b.rig.root.CFrame = CFrame.Angles(0, math.rad(TURN), 0)
	view.Parent = parent
	return b
end

-- His name on a ribbon: a tail, the band, and the tail the other way round.
local function ribbon(parent: Instance, name: string, k: number): Frame
	local h = math.round(24 * k)
	local tail = math.round(h * 0.9)
	local f = Instance.new("Frame")
	f.Name = "Ribbon"
	f.BackgroundTransparency = 1
	f.Size = UDim2.fromOffset(math.round((#name * 8.4 + 34) * k) + 2 * tail, h)
	if Sheet.has("ribbonTail") then
		for i, part in { "ribbonBand", "ribbonTail", "ribbonTail" } do
			local o = Instance.new("ImageLabel")
			o.BackgroundTransparency = 1
			o.BorderSizePixel = 0
			Sheet.cut(o, part)
			if i == 1 then
				o.Position, o.Size = UDim2.fromOffset(tail - 1, 0), UDim2.new(1, 2 - 2 * tail, 1, 0)
			else
				o.Size = UDim2.fromOffset(tail, h)
			end
			if i == 3 then -- (a width below nothing: the picture is mirrored)
				local r = Sheet.rect(part)
				o.Position = UDim2.new(1, -tail, 0, 0)
				o.ImageRectOffset = Vector2.new(r[1] + r[3], r[2])
				o.ImageRectSize = Vector2.new(-r[3], r[4])
			end
			o.Parent = f
		end
	else
		f.BackgroundTransparency = 0
		f.BackgroundColor3 = RED
		f.BorderSizePixel = 0
	end
	local t = Instance.new("TextLabel")
	t.Name = "Who"
	t.BackgroundTransparency = 1
	t.FontFace = BOLD
	t.TextColor3 = CREAM
	t.TextSize = math.round(13 * k)
	t.Text = name
	t.Size = UDim2.new(1, 0, 0.94, 0)
	t.ZIndex = 3
	t.Parent = f
	f.Parent = parent
	return f
end

function Speaker.clear()
	local s = shown
	shown = nil
	if s and s.bust then
		away(s.bust)
	end
end

--[[
	Puts whoever speaks `line` into `parent`: his frame's lower left corner at (0, height), the words to the
	right of it over `width`. k: the size of things. boxed: the words stand on a panel (in battle; the scene
	has its black bar).
]]
function Speaker.put(
	parent: GuiObject,
	line: CampaignScenes.Line,
	k: number,
	width: number,
	height: number,
	boxed: boolean
)
	Speaker.clear()
	for _, c in parent:GetChildren() do
		c:Destroy()
	end
	local ph = math.round((if boxed then 98 else 122) * k)
	local pw = math.round(ph * 0.86)
	local corner = math.round((if boxed then 13 else 15) * k)
	local bandH = math.round((if boxed then 62 else 0) * k)
	local left = pw + math.round((if boxed then 6 else 12) * k)
	if boxed then
		local panel = frame(parent, "Panel", "panelNavy", corner)
		local under = math.round(pw * 0.5)
		panel.Position = UDim2.fromOffset(under, height - bandH)
		panel.Size = UDim2.fromOffset(width - under, bandH)
	end
	local portrait = frame(parent, "Portrait", "panelNavy", corner)
	portrait.Position = UDim2.fromOffset(0, height - ph)
	portrait.Size = UDim2.fromOffset(pw, ph)
	portrait.ZIndex = 2
	local inset = math.round(corner * 0.62)
	local hole = Instance.new("Frame")
	hole.Name = "Hole"
	hole.BackgroundTransparency = 1
	hole.Position = UDim2.fromOffset(inset, inset)
	hole.Size = UDim2.new(1, -2 * inset, 1, -2 * inset)
	hole.Parent = portrait
	local b = picture(hole, line.who)
	local name = ribbon(parent, line.who, k)
	name.ZIndex = 3
	local ribbonH = name.Size.Y.Offset
	local top = if boxed then height - bandH - math.round(ribbonH * 0.55) else 0
	name.Position = UDim2.fromOffset(left - math.round(4 * k), top)
	local t = Instance.new("TextLabel")
	t.Name = "Subtitle"
	t.BackgroundTransparency = 1
	t.FontFace = FONT
	t.TextColor3 = CREAM
	t.TextSize = math.round((if boxed then 15 else 20) * k)
	t.TextWrapped = true
	t.TextScaled = true -- (smaller where two lines won't do)
	local most = Instance.new("UITextSizeConstraint")
	most.MaxTextSize = t.TextSize
	most.Parent = t
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.TextYAlignment = Enum.TextYAlignment.Center
	t.Text = line.words
	t.ZIndex = 3
	local y = top + ribbonH + (if boxed then 0 else math.round(2 * k))
	t.Position = UDim2.fromOffset(left + math.round(4 * k), y)
	t.Size = UDim2.fromOffset(width - left - math.round(14 * k), height - y - (if boxed then math.round(6 * k) else 4))
	t.MaxVisibleGraphemes = 0
	t.Parent = parent
	shown = {
		words = t,
		length = utf8.len(line.words) or #line.words,
		bust = b,
		seconds = line.seconds,
		from = os.clock(),
	}
end

-- How far he has turned (degrees: nod, turn, lean) t seconds into his line: small, uneven, still at its end.
function Speaker.nod(t: number, seconds: number): (number, number, number)
	local life = math.clamp(t / 0.25, 0, 1) * math.clamp((seconds - t) / 0.3, 0, 1)
	local breath = math.sin(t * 1.7) * 0.6
	return breath + life * (math.sin(t * 9.1) * 1.3 + math.sin(t * 5.3) * 1.5),
		life * math.sin(t * 2.3) * 4,
		life * math.sin(t * 3.1) * 1.2
end

function Speaker.step()
	local s = shown
	if s == nil then
		return
	end
	local t = os.clock() - s.from
	local share = t / math.max(0.1, s.seconds * SHARE)
	s.words.MaxVisibleGraphemes = if share >= 1 then -1 else math.floor(share * s.length)
	if s.bust then
		local nod, turn, lean = Speaker.nod(t, s.seconds)
		s.bust.rig.root.CFrame = CFrame.Angles(0, math.rad(TURN + turn), 0)
			* CFrame.Angles(math.rad(-nod), 0, math.rad(lean))
	end
end

function Speaker.drop()
	Speaker.clear()
	for name, b in busts do
		away(b)
		SoldierFactory.release(b.rig)
		busts[name] = nil
	end
end

return Speaker
