--!strict
--[[
	Icons: the HUD's order icons, drawn from simple strokes (until approved pictures are uploaded).
	Shared by BeltHud (PC plates) and DialHud (the phone dial). Each draws into a square frame, in
	its 0..1 space.
]]

local Icons = {}

-- One stroke of an icon: a bar centred at (x, y) in the plate's 0..1 space, w × h of it, turned.
function Icons.stroke(parent: Instance, x: number, y: number, w: number, h: number, deg: number, color: Color3?)
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(x, y)
	f.Size = UDim2.fromScale(w, h)
	f.Rotation = deg
	f.BackgroundColor3 = color or Color3.fromHex("ECE5D3")
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = f
	f.Parent = parent
end

-- The plate icons, drawn from simple strokes (until the approved plate pictures are uploaded).
Icons.ICONS = (
	{
		Follow = function(p) -- two chevrons: march on
			for _, x in { 0.36, 0.58 } do
				Icons.stroke(p, x, 0.4, 0.26, 0.07, 45)
				Icons.stroke(p, x, 0.6, 0.26, 0.07, -45)
			end
		end,
		Halt = function(p) -- an open hand
			Icons.stroke(p, 0.5, 0.62, 0.34, 0.3, 0)
			for k, x in { 0.36, 0.45, 0.55, 0.64 } do
				Icons.stroke(p, x, 0.38 + (k == 1 and 0.04 or 0), 0.07, 0.3, 0)
			end
			Icons.stroke(p, 0.28, 0.56, 0.07, 0.2, -35)
		end,
		FireNow = function(p) -- a levelled musket with a burst at the muzzle
			Icons.stroke(p, 0.44, 0.56, 0.6, 0.07, -20)
			for _, d in { 0, 60, 120 } do
				Icons.stroke(p, 0.76, 0.42, 0.2, 0.05, d, Color3.fromHex("F2D58A"))
			end
		end,
		HoldFire = function(p) -- the musket, struck through
			Icons.stroke(p, 0.5, 0.55, 0.62, 0.07, -20)
			Icons.stroke(p, 0.5, 0.5, 0.62, 0.06, 45, Color3.fromHex("C8433B"))
		end,
		Position = function(p) -- a dashed front with an arrow out of it: lay out the line
			for _, x in { 0.3, 0.5, 0.7 } do
				Icons.stroke(p, x, 0.66, 0.14, 0.07, 0)
			end
			Icons.stroke(p, 0.5, 0.42, 0.07, 0.3, 0)
			Icons.stroke(p, 0.44, 0.33, 0.07, 0.16, -40)
			Icons.stroke(p, 0.56, 0.33, 0.07, 0.16, 40)
		end,
		Charge = function(p) -- three bayonets forward
			for _, y in { 0.34, 0.5, 0.66 } do
				Icons.stroke(p, 0.48, y, 0.48, 0.06, -30)
				Icons.stroke(p, 0.74, y - 0.07, 0.14, 0.05, -30, Color3.fromHex("B9BDC4"))
			end
		end,
	} :: any
) :: { [string]: (Instance) -> () }

local stroke = Icons.stroke
local PIPECLAY = Color3.fromHex("ECE5D3")

-- The dial's own (phone design, Dec 22).
Icons.ICONS.Cancel = function(p)
	stroke(p, 0.5, 0.5, 0.5, 0.07, 45)
	stroke(p, 0.5, 0.5, 0.5, 0.07, -45)
end
Icons.ICONS.Closer = function(p) -- arrows pointing in
	stroke(p, 0.24, 0.5, 0.26, 0.06, 0)
	stroke(p, 0.33, 0.42, 0.14, 0.06, 45)
	stroke(p, 0.33, 0.58, 0.14, 0.06, -45)
	stroke(p, 0.76, 0.5, 0.26, 0.06, 0)
	stroke(p, 0.67, 0.42, 0.14, 0.06, -45)
	stroke(p, 0.67, 0.58, 0.14, 0.06, 45)
end
Icons.ICONS.Wider = function(p) -- arrows pointing out
	stroke(p, 0.36, 0.5, 0.26, 0.06, 0)
	stroke(p, 0.17, 0.42, 0.14, 0.06, -45)
	stroke(p, 0.17, 0.58, 0.14, 0.06, 45)
	stroke(p, 0.64, 0.5, 0.26, 0.06, 0)
	stroke(p, 0.83, 0.42, 0.14, 0.06, 45)
	stroke(p, 0.83, 0.58, 0.14, 0.06, -45)
end
Icons.ICONS.Line = function(p) -- two ranks of dots
	for _, x in { 0.2, 0.35, 0.5, 0.65, 0.8 } do
		stroke(p, x, 0.42, 0.09, 0.09, 0)
		stroke(p, x, 0.6, 0.09, 0.09, 0)
	end
end
Icons.ICONS.Column = function(p)
	for _, y in { 0.2, 0.35, 0.5, 0.65, 0.8 } do
		stroke(p, 0.41, y, 0.09, 0.09, 0)
		stroke(p, 0.59, y, 0.09, 0.09, 0)
	end
end
Icons.ICONS.Square = function(p)
	stroke(p, 0.5, 0.25, 0.5, 0.07, 0)
	stroke(p, 0.5, 0.75, 0.5, 0.07, 0)
	stroke(p, 0.25, 0.5, 0.07, 0.5, 0)
	stroke(p, 0.75, 0.5, 0.07, 0.5, 0)
end
Icons.ICONS.Wedge = function(p) -- a point of dots
	for rank = 0, 2 do
		for col = -rank, rank do
			stroke(p, 0.5 + col * 0.17, 0.27 + rank * 0.23, 0.1, 0.1, 0)
		end
	end
end
Icons.ICONS.Stakes = function(p) -- three leaning stakes
	for _, x in { 0.27, 0.5, 0.73 } do
		stroke(p, x, 0.5, 0.09, 0.62, 28)
	end
end
Icons.ICONS.Place = function(p) -- a tick
	stroke(p, 0.38, 0.58, 0.28, 0.09, 45)
	stroke(p, 0.6, 0.48, 0.46, 0.09, -50)
end
Icons.ICONS.FallBack = function(p) -- an arrow back
	stroke(p, 0.5, 0.42, 0.07, 0.42, 0)
	stroke(p, 0.42, 0.66, 0.07, 0.18, 40)
	stroke(p, 0.58, 0.66, 0.07, 0.18, -40)
end
Icons.ICONS.HoldFireOn = function(p) -- for a lit (pipeclay) segment: dark strokes
	stroke(p, 0.5, 0.55, 0.62, 0.07, -20, Color3.fromHex("15171A"))
	stroke(p, 0.5, 0.5, 0.62, 0.06, 45, Color3.fromHex("C8433B"))
end
-- Phone layout v3 (Dec 22).
Icons.ICONS.Jump = function(p) -- an arrow up with a short bar under it
	stroke(p, 0.5, 0.48, 0.08, 0.48, 0)
	stroke(p, 0.41, 0.33, 0.08, 0.26, 45)
	stroke(p, 0.59, 0.33, 0.08, 0.26, -45)
	stroke(p, 0.5, 0.84, 0.4, 0.08, 0)
end
Icons.ICONS.Flag = function(p) -- a planted flag (a pennant on a pole): lay out the line
	stroke(p, 0.36, 0.5, 0.07, 0.7, 0)
	stroke(p, 0.52, 0.26, 0.36, 0.07, 24)
	stroke(p, 0.52, 0.46, 0.36, 0.07, -24)
	stroke(p, 0.3, 0.85, 0.36, 0.07, 0)
end
Icons.ICONS.Orders = function(p) -- three bars
	for _, y in { 0.3, 0.5, 0.7 } do
		stroke(p, 0.5, y, 0.56, 0.07, 0)
	end
end
-- Gold like the sheet's own icons, for the ones it has no cell for.
local GOLD = Color3.fromHex("DDAE54")
Icons.ICONS.Run = function(p) -- three chevrons: at the double
	for _, x in { 0.24, 0.48, 0.72 } do
		stroke(p, x, 0.36, 0.4, 0.13, 45, GOLD)
		stroke(p, x, 0.62, 0.4, 0.13, -45, GOLD)
	end
end
local function ball(p: Instance, x: number, y: number, size: number)
	stroke(p, x, y, size, size, 0, GOLD) -- (as wide as high, a stroke is round)
end
Icons.ICONS.Round = function(p) -- one ball
	ball(p, 0.5, 0.5, 0.52)
end
Icons.ICONS.Canister = function(p) -- a spray of small ones
	for _, at in
		{ { 0.5, 0.2 }, { 0.3, 0.36 }, { 0.7, 0.36 }, { 0.5, 0.5 }, { 0.22, 0.64 }, { 0.78, 0.64 }, { 0.5, 0.8 } }
	do
		ball(p, at[1], at[2], 0.18)
	end
end
local function gun(p: Instance) -- a barrel on its wheel
	stroke(p, 0.52, 0.4, 0.62, 0.14, -8, GOLD)
	ball(p, 0.42, 0.62, 0.34)
end
Icons.ICONS.Limber = function(p) -- the gun and an arrow: on the move
	gun(p)
	stroke(p, 0.76, 0.72, 0.22, 0.08, 45, GOLD)
	stroke(p, 0.76, 0.86, 0.22, 0.08, -45, GOLD)
end
Icons.ICONS.Unlimber = function(p) -- the gun on the ground
	gun(p)
	stroke(p, 0.5, 0.86, 0.72, 0.07, 0, GOLD)
end
Icons.ICONS.Settings = function(p) -- a cog: teeth round a ring
	for k = 0, 3 do
		stroke(p, 0.5, 0.5, 0.86, 0.17, k * 45, GOLD)
	end
	stroke(p, 0.5, 0.5, 0.62, 0.62, 0, GOLD)
	stroke(p, 0.5, 0.5, 0.28, 0.28, 0, Color3.fromHex("15202F"))
end
Icons.ICONS.Above = function(p) -- looking down on a line of men: an arrow over three blocks
	stroke(p, 0.5, 0.3, 0.12, 0.46, 0, GOLD)
	stroke(p, 0.39, 0.44, 0.12, 0.32, -45, GOLD)
	stroke(p, 0.61, 0.44, 0.12, 0.32, 45, GOLD)
	for _, x in { 0.2, 0.5, 0.8 } do
		stroke(p, x, 0.82, 0.22, 0.16, 0, GOLD)
	end
end
local _ = PIPECLAY

return Icons
