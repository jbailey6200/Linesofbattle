--!strict
--[[
	CampaignMap: a campaign drawn in ink on parchment (Config/Campaigns: each battle's `at` and `land`, the
	campaign's `road`): the road the army goes, and a mark for each battle on it: a wax seal with his stars once
	it is won, a ring round the one that is next, a pale circle for those to come. Lines and discs only, no
	picture. Drawn anew when it opens or the pick changes; nothing moves on its own.
	  draw(parent, w, h, k, campaign, state, pick)   state(i): "won" | "open" | "locked", stars
	  seal(parent, x, y, r)                          the seal alone (UI/Letter has one)
]]

local Sheet = require(script.Parent.Sheet)

local CampaignMap = {}

local FONT = "rbxasset://fonts/families/Merriweather.json"
local BOLD = Font.new(FONT, Enum.FontWeight.Bold)
local INK, FAINT = Color3.fromHex("4A3220"), Color3.fromHex("A48F68")
local WATER = Color3.fromHex("9DB3B2")
local ROAD, GONE = Color3.fromHex("BCA06C"), Color3.fromHex("8E2F28")
local GROUND = Color3.fromHex("DFCFA0")
local WAX, WAX_DARK, WAX_LIGHT = Color3.fromHex("9C2822"), Color3.fromHex("711A17"), Color3.fromHex("BF4A3E")
local GOLD, PALE = Color3.fromHex("C98A1B"), Color3.fromHex("E9DDB9")

type Point = { number }

local function frame(parent: Instance, name: string, colour: Color3, order: number): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.BorderSizePixel = 0
	f.BackgroundColor3 = colour
	f.ZIndex = order
	f.Parent = parent
	return f
end

-- One stroke of the pen.
local function stroke(
	parent: Instance,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	thick: number,
	colour: Color3,
	order: number,
	round: boolean?
)
	local f = frame(parent, "Ink", colour, order)
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromOffset(math.round((x1 + x2) / 2), math.round((y1 + y2) / 2))
	local long = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
	f.Size = UDim2.fromOffset(math.ceil(long + (if round then thick * 0.8 else 0)), math.max(1, math.round(thick)))
	f.Rotation = math.deg(math.atan2(y2 - y1, x2 - x1))
	if round then
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = f
	end
end

local function disc(
	parent: Instance,
	name: string,
	x: number,
	y: number,
	r: number,
	colour: Color3,
	order: number
): Frame
	local f = frame(parent, name, colour, order)
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromOffset(math.round(x), math.round(y))
	f.Size = UDim2.fromOffset(math.round(r * 2), math.round(r * 2))
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = f
	return f
end

local function ring(f: Frame, thick: number, colour: Color3)
	local s = Instance.new("UIStroke")
	s.Thickness = thick
	s.Color = colour
	s.Parent = f
end

-- A smooth way through the points (Catmull-Rom), `n` steps to each stretch.
function CampaignMap.curve(points: { Point }, n: number): { Point }
	local out: { Point } = {}
	for i = 1, #points - 1 do
		local a, b, c, d = points[math.max(1, i - 1)], points[i], points[i + 1], points[math.min(#points, i + 2)]
		for s = 0, n - 1 do
			local u = s / n
			local p: Point = {}
			for q = 1, 2 do
				p[q] = 0.5
					* (
						2 * b[q]
						+ (c[q] - a[q]) * u
						+ (2 * a[q] - 5 * b[q] + 4 * c[q] - d[q]) * u ^ 2
						+ (3 * b[q] - a[q] - 3 * c[q] + d[q]) * u ^ 3
					)
			end
			table.insert(out, p)
		end
	end
	table.insert(out, points[#points])
	return out
end

-- ── What the land is, by the pen (s: the size of things, about 1/100 of the map's height) ────

local function pine(m: Instance, x: number, y: number, s: number)
	stroke(m, x, y, x, y - 1.6 * s, 0.35 * s, INK, 3)
	for i, w in { 1.7, 1.25, 0.8 } do
		local top = y - (1.6 + i * 1.15) * s
		stroke(m, x - w * s, top + 1.2 * s, x, top, 0.42 * s, INK, 3)
		stroke(m, x + w * s, top + 1.2 * s, x, top, 0.42 * s, INK, 3)
	end
end

local function house(m: Instance, x: number, y: number, s: number, tall: number?)
	local t = tall or 1
	local f = frame(m, "House", PALE, 3)
	f.AnchorPoint = Vector2.new(0.5, 1)
	f.Position = UDim2.fromOffset(math.round(x), math.round(y))
	f.Size = UDim2.fromOffset(math.round(3.4 * s), math.round(2.2 * s * t))
	ring(f, math.max(1, 0.35 * s), INK)
	stroke(m, x - 2.2 * s, y - 2.2 * s * t, x, y - (2.2 * t + 1.7) * s, 0.5 * s, INK, 4)
	stroke(m, x + 2.2 * s, y - 2.2 * s * t, x, y - (2.2 * t + 1.7) * s, 0.5 * s, INK, 4)
end

-- A hill as mapmakers drew it: short strokes down its sides.
local function hill(m: Instance, x: number, y: number, rx: number, ry: number, s: number)
	for i = 0, 25 do
		local a = i / 26 * 2 * math.pi
		local inner = 0.6 + 0.05 * math.sin(i * 2.4)
		local outer = 0.95 + 0.09 * math.sin(i * 1.7)
		stroke(
			m,
			x + math.cos(a) * rx * inner,
			y + math.sin(a) * ry * inner,
			x + math.cos(a) * rx * outer,
			y + math.sin(a) * ry * outer,
			0.38 * s,
			FAINT,
			2
		)
	end
end

local LAND: { [string]: (m: Instance, x: number, y: number, s: number, w: number) -> () } = {
	river = function(m, x, y, s, w)
		-- Across the whole sheet, the bridge under the road.
		local way = CampaignMap.curve({
			{ -4, y - 3 * s },
			{ x * 0.45, y + 2.5 * s },
			{ x, y },
			{ x + (w - x) * 0.35, y - 4 * s },
			{ x + (w - x) * 0.7, y + 1.5 * s },
			{ w + 4, y - 4 * s },
		}, 7)
		for pass = 1, 2 do
			for i = 2, #way do
				local a, b = way[i - 1], way[i]
				stroke(
					m,
					a[1],
					a[2],
					b[1],
					b[2],
					if pass == 1 then 4.6 * s else 3.8 * s,
					if pass == 1 then INK else WATER,
					pass,
					true
				)
			end
		end
	end,
	woods = function(m, x, y, s)
		for _, p in
			{
				{ -17, -7 },
				{ -11, -9.5 },
				{ -14, -2 },
				{ -20, 1 },
				{ -12, 5 },
				{ -17, 8 },
				{ -7, 11 },
				{ 10, -9 },
				{ 16, -7 },
				{ 13, -1.5 },
				{ 20, -1 },
				{ 11, 8 },
				{ 18, 6 },
				{ 24, 4 },
			}
		do
			pine(m, x + p[1] * s, y + (p[2] + 1.5) * s, 1.45 * s)
		end
	end,
	village = function(m, x, y, s)
		for _, p in { { -13, -4 }, { -8.5, -7.5 }, { -16, 3 }, { 9, -6 }, { 14, -2 }, { 10, 6 } } do
			house(m, x + p[1] * s, y + p[2] * s, 1.3 * s)
		end
		house(m, x - 12 * s, y + 10 * s, 1.3 * s, 1.7)
		stroke(m, x - 12 * s, y - 0.8 * s, x - 12 * s, y + 3 * s, 0.4 * s, INK, 4) -- (the church's spire)
	end,
	ridge = function(m, x, y, s)
		hill(m, x + 3 * s, y - 1 * s, 25 * s, 11 * s, s)
		hill(m, x + 6 * s, y - 1 * s, 13 * s, 5.6 * s, s)
	end,
	field = function(m, x, y, s)
		-- Tents, and their colours over them: the army has turned round.
		for _, p in { { -15, -2 }, { -11, 4 }, { -19, 5 }, { 12, -3 }, { 17, 3 } } do
			local tx, ty = x + p[1] * s, y + p[2] * s
			stroke(m, tx - 3 * s, ty, tx, ty - 4.2 * s, 0.45 * s, INK, 3)
			stroke(m, tx + 3 * s, ty, tx, ty - 4.2 * s, 0.45 * s, INK, 3)
			stroke(m, tx - 3 * s, ty, tx + 3 * s, ty, 0.35 * s, INK, 3)
		end
		stroke(m, x + 9 * s, y - 2 * s, x + 9 * s, y - 11 * s, 0.4 * s, INK, 3)
		local flag = frame(m, "Flag", GONE, 3)
		flag.Position = UDim2.fromOffset(math.round(x + 9 * s), math.round(y - 11 * s))
		flag.Size = UDim2.fromOffset(math.round(5 * s), math.round(3 * s))
	end,
}

-- ── The seal ─────────────────────────────────────────────────────────────────────────────────

function CampaignMap.seal(parent: Instance, x: number, y: number, r: number): Frame
	local all = frame(parent, "Seal", WAX, 8)
	all.BackgroundTransparency = 1
	all.AnchorPoint = Vector2.new(0.5, 0.5)
	all.Position = UDim2.fromOffset(math.round(x), math.round(y))
	all.Size = UDim2.fromOffset(math.round(2.4 * r), math.round(2.4 * r))
	local mid = 1.2 * r
	for i = 0, 8 do -- where the wax ran out
		local a = i / 9 * 2 * math.pi + 0.3
		disc(
			all,
			"Run",
			mid + math.cos(a) * r * 0.8,
			mid + math.sin(a) * r * 0.8,
			r * (0.28 + 0.09 * math.sin(i * 2.7)),
			WAX,
			8
		)
	end
	disc(all, "Wax", mid, mid, r * 0.96, WAX, 8)
	local pressed = disc(all, "Pressed", mid, mid, r * 0.68, WAX_DARK, 9)
	ring(pressed, math.max(1, r * 0.07), WAX_LIGHT)
	if Sheet.has("star") then
		for _, s in { { 0.05, WAX_LIGHT }, { 0, WAX } } do
			local star = Instance.new("ImageLabel")
			star.Name = "Star"
			star.BackgroundTransparency = 1
			Sheet.cut(star, "star")
			star.ImageColor3 = s[2] :: any
			star.AnchorPoint = Vector2.new(0.5, 0.5)
			local at = mid - (s[1] :: any) * r
			star.Position = UDim2.fromOffset(math.round(at), math.round(at))
			star.Size = UDim2.fromOffset(math.round(r), math.round(r))
			star.ZIndex = 10
			star.Parent = all
		end
	end
	return all
end

-- ── The map ──────────────────────────────────────────────────────────────────────────────────

function CampaignMap.draw(
	parent: GuiObject,
	w: number,
	h: number,
	k: number,
	campaign: any,
	state: (i: number) -> (string, number),
	pick: number?,
	press: (i: number) -> ()
)
	for _, c in parent:GetChildren() do
		c:Destroy()
	end
	local sheet = frame(parent, "Sheet", GROUND, 1)
	sheet.Size = UDim2.fromOffset(math.round(w), math.round(h))
	sheet.ClipsDescendants = true
	ring(sheet, math.max(1, 1.5 * k), INK)
	local s = math.min(h, w * 0.9) / 100
	local spots: { Point } = {}
	for i, b in campaign.battles do
		spots[i] = { b.at[1] * w, b.at[2] * h }
	end
	for i, b in campaign.battles do
		local land = LAND[b.land]
		if land then
			land(sheet, spots[i][1], spots[i][2], s, w)
		end
	end
	-- The road, and in red as far as his army has come by it.
	local way: { Point } = { { campaign.road[1][1] * w, campaign.road[1][2] * h } }
	for _, p in spots do
		table.insert(way, p)
	end
	table.insert(way, { campaign.road[2][1] * w, campaign.road[2][2] * h })
	local steps = 14
	local road = CampaignMap.curve(way, steps)
	local come = 0
	for i in campaign.battles do
		come = if state(i) == "won" then i else come
	end
	for i = 2, #road do
		local a, b = road[i - 1], road[i]
		stroke(sheet, a[1], a[2], b[1], b[2], 2.4 * s, ROAD, 4, true)
	end
	for i = 2, #road do
		if i <= (come + 1) * steps + 1 and i % 2 == 0 and i > steps * 0.4 then
			local a, b = road[i - 1], road[i]
			stroke(sheet, a[1], a[2], b[1], b[2], 0.9 * s, GONE, 5, true)
		end
	end
	-- Lone trees and tufts, where nothing else is.
	for _, p in
		{
			{ 0.07, 0.4 },
			{ 0.9, 0.46 },
			{ 0.12, 0.62 },
			{ 0.93, 0.76 },
			{ 0.62, 0.86 },
			{ 0.75, 0.8 },
			{ 0.1, 0.92 },
			{ 0.5, 0.05 },
			{ 0.86, 0.06 },
		}
	do
		pine(sheet, p[1] * w, p[2] * h, 1.2 * s)
		pine(sheet, p[1] * w + 4 * s, p[2] * h + 1.6 * s, 0.95 * s)
	end
	-- North, in the corner (the enemy comes from there).
	local nx, ny, nr = w - 9 * s, h - 10 * s, 5.5 * s
	stroke(sheet, nx, ny + nr, nx, ny - nr, 0.5 * s, INK, 3)
	stroke(sheet, nx - nr * 0.6, ny, nx + nr * 0.6, ny, 0.4 * s, INK, 3)
	stroke(sheet, nx - nr * 0.28, ny - nr * 0.55, nx, ny - nr, 0.5 * s, INK, 3)
	stroke(sheet, nx + nr * 0.28, ny - nr * 0.55, nx, ny - nr, 0.5 * s, INK, 3)

	for i, b in campaign.battles do
		local x, y = spots[i][1], spots[i][2]
		local how, stars = state(i)
		local r = math.max(15, 6.2 * s)
		if pick == i then
			local on = disc(sheet, "Picked", x, y, r * 1.34, PALE, 6)
			ring(on, math.max(2, 2.4 * k), GOLD)
		end
		if how == "won" then
			CampaignMap.seal(sheet, x, y, r)
			for n = 1, 3 do
				local star = Instance.new("ImageLabel")
				star.Name = "Best"
				star.BackgroundTransparency = 1
				if Sheet.has("star") then
					Sheet.cut(star, "star")
				end
				local size = r * 0.72
				star.ImageColor3 = if n <= stars then GOLD else FAINT
				star.ImageTransparency = if n <= stars then 0 else 0.35
				star.AnchorPoint = Vector2.new(0.5, 0.5)
				star.Position = UDim2.fromOffset(
					math.round(x + (n - 2) * size * 1.05),
					math.round(y - r * (if n == 2 then 1.62 else 1.48))
				)
				star.Size = UDim2.fromOffset(math.round(size), math.round(size))
				star.ZIndex = 9
				star.Parent = sheet
			end
		else
			local open = how == "open"
			local on = disc(sheet, "Mark", x, y, r * 0.86, if open then PALE else GROUND, 7)
			ring(on, math.max(1.5, (if open then 2.2 else 1.4) * k), if open then WAX else FAINT)
			local n = Instance.new("TextLabel")
			n.BackgroundTransparency = 1
			n.FontFace = BOLD
			n.TextSize = math.round(r * 0.95)
			n.TextColor3 = if open then WAX else FAINT
			n.Text = tostring(i)
			n.Size = UDim2.fromScale(1, 1)
			n.ZIndex = 8
			n.Parent = on
		end
		-- Its name on a slip of paper under it.
		local size = math.max(11, 13 * k)
		local wide = #b.name * size * 0.56 + 10 * k
		local slip = frame(sheet, "Name", PALE, 7)
		slip.AnchorPoint = Vector2.new(0.5, 0)
		slip.Position =
			UDim2.fromOffset(math.round(math.clamp(x, wide / 2 + 3, w - wide / 2 - 3)), math.round(y + r * 1.42))
		slip.Size = UDim2.fromOffset(math.round(wide), math.round(size * 1.5))
		slip.BackgroundTransparency = if how == "locked" then 0.45 else 0.1
		local name = Instance.new("TextLabel")
		name.BackgroundTransparency = 1
		name.FontFace = BOLD
		name.TextSize = math.round(size)
		name.TextColor3 = INK
		name.TextTransparency = if how == "locked" then 0.35 else 0
		name.Text = b.name
		name.Size = UDim2.fromScale(1, 1)
		name.ZIndex = 8
		name.Parent = slip
		-- All of it can be pressed, a finger wide at least.
		local hit = Instance.new("TextButton")
		hit.Name = `Battle{i}`
		hit.Text = ""
		hit.BackgroundTransparency = 1
		hit.AnchorPoint = Vector2.new(0.5, 0.5)
		hit.Position = UDim2.fromOffset(math.round(x), math.round(y + r * 0.5))
		hit.Size = UDim2.fromOffset(math.round(math.max(48, wide)), math.round(math.max(48, r * 3.4)))
		hit.ZIndex = 11
		hit.Parent = sheet
		hit.Activated:Connect(function()
			press(i)
		end)
	end
end

return CampaignMap
