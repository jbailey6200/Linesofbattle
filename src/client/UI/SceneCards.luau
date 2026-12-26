--!strict
--[[
	SceneCards: what a campaign's scene lays over its picture (UI/Film): the chapter's title, and the order of
	battle: the field drawn on parchment, everybody's regiments on it by name, the enemy's attacks as arrows
	that grow, and the two sides' numbers beside it. All of it from Config/Campaigns and the map itself.
	A card is stepped by its shot's seconds, so it can be filmed at any moment, and taken away with the cut.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Campaigns = require(ReplicatedStorage.Shared.Config.Campaigns)
local Current = require(ReplicatedStorage.Shared.Maps.Current)
local Strings = require(ReplicatedStorage.Shared.Strings)
local Waves = require(ReplicatedStorage.Shared.Campaign.Waves)
local Sheet = require(script.Parent.Sheet)

local SceneCards = {}

export type Card = { step: (t: number) -> (), away: () -> () }

local L: any = Strings.Campaign
local FONT = "rbxasset://fonts/families/Merriweather.json"
local BOLD, BODY = Font.new(FONT, Enum.FontWeight.Bold), Font.new(FONT, Enum.FontWeight.Regular)
local CREAM, BRASS = Color3.fromHex("F3EAD3"), Color3.fromHex("D9AE55")
local INK, PAPER = Color3.fromHex("3A2412"), Color3.fromHex("E8DCB8")
local RIVER, ROAD, WOOD = Color3.fromHex("8FA6A8"), Color3.fromHex("CDB88A"), Color3.fromHex("A9AD7C")
local MINE, FRIEND, ENEMY = Color3.fromHex("D9A02E"), Color3.fromHex("4E7B45"), Color3.fromHex("9E2F2A")
local LAND = 470 -- studs up and down the map that the drawing shows
local FULL = { Line = 40, Light = 20, Cavalry = 20, Artillery = 20 }

local function ease(u: number): number
	u = math.clamp(u, 0, 1)
	return 1 - (1 - u) ^ 3
end

local function frame(parent: Instance, colour: Color3, order: number?): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = colour
	f.ZIndex = order or 1
	f.Parent = parent
	return f
end

local function words(parent: Instance, text: string, size: number, colour: Color3, font: Font?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.FontFace = font or BOLD
	l.TextSize = math.round(size)
	l.TextColor3 = colour
	l.Text = text
	l.Parent = parent
	return l
end

local function screen(): (number, number, number)
	local v = Workspace.CurrentCamera.ViewportSize
	return v.X, v.Y, math.clamp(v.Y / 600, 0.6, 1.8)
end

-- ── The chapter ──────────────────────────────────────────────────────────────────────────────

function SceneCards.title(gui: Instance, title: { chapter: string, name: string }, seconds: number): Card
	local w, h, k = screen()
	local all = frame(gui, CREAM)
	all.Name = "Title"
	all.BackgroundTransparency = 1
	all.Position = UDim2.fromOffset(0, math.round(h * 0.34))
	all.Size = UDim2.fromOffset(w, math.round(150 * k))
	local chapter = words(all, title.chapter, 17 * k, BRASS)
	chapter.Size = UDim2.new(1, 0, 0, math.round(26 * k))
	local name = words(all, title.name, 50 * k, CREAM)
	name.Position = UDim2.fromOffset(0, math.round(40 * k))
	name.Size = UDim2.new(1, 0, 0, math.round(64 * k))
	for _, l in { chapter, name } do
		local s = Instance.new("UIStroke")
		s.Color = Color3.fromHex("1A120A")
		s.Thickness = math.max(1, 1.6 * k)
		s.Parent = l
	end
	local rules: { Frame } = {}
	for i, y in { 33, 114 } do
		local r = frame(all, BRASS)
		r.AnchorPoint = Vector2.new(0.5, 0)
		r.Position = UDim2.new(0.5, 0, 0, math.round(y * k))
		rules[i] = r
	end
	local function step(t: number)
		local inU, out = ease((t - 0.8) / 1.2), 1 - math.clamp((t - seconds + 1) / 0.9, 0, 1)
		local seen = inU * out
		for _, l in { chapter, name } do
			l.TextTransparency = 1 - seen
			local s = l:FindFirstChildOfClass("UIStroke")
			if s then
				s.Transparency = 1 - 0.75 * seen
			end
		end
		-- (the letters come forward a little all the while)
		name.TextSize = math.round((50 + 2.6 * t / seconds) * k)
		for _, r in rules do
			r.BackgroundTransparency = 1 - seen
			r.Size = UDim2.fromOffset(math.round(330 * k * ease((t - 0.6) / 1.6)), math.max(1, math.round(1.6 * k)))
		end
	end
	step(0)
	return {
		step = step,
		away = function()
			all:Destroy()
		end,
	}
end

-- ── The men who are left ─────────────────────────────────────────────────────────────────────

-- facts.men of facts.full stand; facts.lost of his whole side; facts.place: the battle, in words.
export type Facts = { men: number, full: number, lost: number?, place: string? }

function SceneCards.count(gui: Instance, facts: Facts, seconds: number): Card
	local w, h = screen()
	-- (in the black bar below the picture, so that it covers nobody; sizes and heights are shares of that bar)
	local bar = h * 0.16
	local left = if facts.men <= 0 then L.CountNone elseif facts.men == 1 then L.CountOne else L.CountLeft
	local said: { { any } } = {
		{ Strings.format(L.CountOut, { full = facts.full }), 0.19, CREAM, 0.7, 0.05 },
		{ Strings.format(left, { men = facts.men }), 0.33, Color3.fromHex("F0CB6B"), 2.0, 0.27 },
	}
	if facts.lost and facts.place then
		table.insert(
			said,
			{ Strings.format(L.CountLost, { lost = facts.lost, place = facts.place }), 0.18, CREAM, 3.4, 0.7 }
		)
	end
	local all = frame(gui, CREAM)
	all.Name = "Count"
	all.BackgroundTransparency = 1
	all.Position = UDim2.fromOffset(0, math.round(h * 0.84))
	all.Size = UDim2.fromOffset(w, math.round(bar))
	local labels: { TextLabel } = {}
	for i, s in said do
		local l = words(all, s[1], math.max(11, s[2] * bar), s[3])
		l.Position = UDim2.fromOffset(0, math.round(s[5] * bar))
		l.Size = UDim2.new(1, 0, 0, math.round(s[2] * bar * 1.35))
		labels[i] = l
	end
	local function step(t: number)
		local out = 1 - math.clamp((t - seconds + 0.6) / 0.5, 0, 1)
		for i, l in labels do
			l.TextTransparency = 1 - ease((t - said[i][4]) / 0.9) * out
		end
	end
	step(0)
	return {
		step = step,
		away = function()
			all:Destroy()
		end,
	}
end

-- ── The order of battle ──────────────────────────────────────────────────────────────────────

type Ink = { at: number, long: number, put: (u: number) -> () }

-- From a to b on the paper, drawn from a.
local function stroke(parent: Instance, a: Vector2, b: Vector2, thick: number, colour: Color3): (u: number) -> ()
	local f = frame(parent, colour, 4)
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	local d = b - a
	f.Rotation = math.deg(math.atan2(d.Y, d.X))
	return function(u: number)
		local mid = a + d * (u / 2)
		f.Visible = u > 0
		f.Position = UDim2.fromOffset(math.round(mid.X), math.round(mid.Y))
		f.Size = UDim2.fromOffset(math.round(d.Magnitude * u), thick)
	end
end

local function land(
	map: Frame,
	w: number,
	h: number,
	on: (x: number, z: number) -> Vector2,
	s: number,
	cx: number,
	mid: number
)
	-- The water and the roads, in runs across: few frames, whatever the map.
	local cell = 7
	local first = math.floor(math.max(-Current.HALF, cx - w / s / 2) / cell)
	local last = math.floor(math.min(Current.HALF, cx + w / s / 2) / cell)
	local function run(x1: number, x2: number, z: number, colour: Color3, order: number)
		local a = on(x1, z + cell / 2)
		local f = frame(map, colour, order)
		f.Position = UDim2.fromOffset(math.round(a.X), math.round(a.Y))
		f.Size = UDim2.fromOffset(math.ceil((x2 - x1) * s) + 1, math.ceil(cell * s) + 1)
	end
	local kinds: { { is: (number, number) -> boolean, colour: Color3, order: number } } = {
		{
			is = function(x, z)
				return Current.dirt(x, z) > 0.5
			end,
			colour = ROAD,
			order = 1,
		},
	}
	local river = (Current :: any).inRiver
	if river then
		table.insert(kinds, { is = river, colour = RIVER, order = 2 })
	end
	local low, high = math.floor((mid - h / s / 2) / cell), math.floor((mid + h / s / 2) / cell)
	for _, kind in kinds do
		for r = low, high do
			local z = (r + 0.5) * cell
			local from: number? = nil
			for c = first, last do
				-- (x to the left: the enemy's end is up, as he sees it)
				local x = c * cell
				local is = kind.is(-x, z) and c < last
				if is and from == nil then
					from = x
				elseif not is and from then
					run(from, x, z, kind.colour, kind.order)
					from = nil
				end
			end
		end
	end
	for i, t in Current.TREES do
		if i % 3 == 0 then
			local p = on(-t.x, t.z)
			if p.X > 3 and p.X < w - 3 and p.Y > 3 and p.Y < h - 3 then
				local f = frame(map, WOOD, 1)
				f.AnchorPoint = Vector2.new(0.5, 0.5)
				f.Position = UDim2.fromOffset(math.round(p.X), math.round(p.Y))
				local size = math.max(3, math.round(13 * s))
				f.Size = UDim2.fromOffset(size, size)
				local round = Instance.new("UICorner")
				round.CornerRadius = UDim.new(1, 0)
				round.Parent = f
			end
		end
	end
	for _, b in Current.BUILDINGS do
		local p = on(-b.x, b.z)
		if p.Y > 3 and p.Y < h - 3 and p.X > 3 and p.X < w - 3 then
			local f = frame(map, Color3.fromHex("6B4A33"), 3)
			f.AnchorPoint = Vector2.new(0.5, 0.5)
			f.Position = UDim2.fromOffset(math.round(p.X), math.round(p.Y))
			f.Size = UDim2.fromOffset(math.max(3, math.round(b.w * s)), math.max(3, math.round(b.d * s)))
		end
	end
	for _, c in (Current :: any).CROSSINGS or {} do -- the bridges over the water, and the fords
		do
			local ford = c.kind == "ford"
			local out = if ford then 28 else 24
			local a, b = on(-c.x2, out), on(-c.x1, -out)
			local f = frame(map, if ford then Color3.fromHex("BFC3AC") else Color3.fromHex("9A8157"), 3)
			f.Position = UDim2.fromOffset(math.round(a.X), math.round(a.Y))
			f.Size = UDim2.fromOffset(math.round(b.X - a.X), math.round(b.Y - a.Y))
		end
	end
end

function SceneCards.order(gui: Instance, seconds: number): Card
	local vw, vh, k = screen()
	local campaign, battle = string.match(tostring(Workspace:GetAttribute("CampaignBattle")), "^(.-)/(.+)$")
	local def = if campaign and battle then Campaigns.battle(campaign, battle) else nil
	local room = vh * 0.74 - 12 * k
	local ph = math.round(room * 0.96)
	local pw = math.round(math.min(ph * 1.9, vw * 0.94))
	local all = Instance.new("ImageLabel")
	all.Name = "Order"
	all.BorderSizePixel = 0
	all.AnchorPoint = Vector2.new(0.5, 0.5)
	all.Size = UDim2.fromOffset(pw, ph)
	all.BackgroundColor3 = PAPER
	if Sheet.has("panelParchment") then
		all.BackgroundTransparency = 1
		Sheet.slice(all, "panelParchment", math.round(18 * k))
	end
	all.Parent = gui
	local inks: { Ink } = {}
	if def == nil then
		all.Visible = false
	else
		local pad = math.round(20 * k)
		-- (never too small to read on a phone)
		local big, small, tiny = math.max(12, 16 * k), math.max(11, 14.5 * k), math.max(10, 12.5 * k)
		local head = words(all, L.OrderOfBattle, 22 * k, INK)
		head.Position = UDim2.fromOffset(pad, math.round(12 * k))
		head.Size = UDim2.new(1, -2 * pad, 0, math.round(30 * k))
		local top = math.round(48 * k)
		local mw, mh = math.round(pw * 0.56), ph - top - pad
		local map = frame(all, Color3.fromHex("DCCB9C"))
		map.Name = "Map"
		map.Position = UDim2.fromOffset(pad, top)
		map.Size = UDim2.fromOffset(mw, mh)
		map.ClipsDescendants = true
		local edge = Instance.new("UIStroke")
		edge.Color = INK
		edge.Thickness = math.max(1, 1.4 * k)
		edge.Parent = map
		-- The paper shows every place to be held and all of yours: moved to their middle, longer if it must be.
		local west: number = math.huge
		local east: number = -math.huge
		local low: number = -LAND / 2 - 20
		for _, id in def.nodes do
			local node: any = Current.NODES[id]
			west = math.min(west, -node.x) :: number
			east = math.max(east, -node.x) :: number
			low = math.min(low, node.z - 45) :: number
		end
		local high = LAND / 2 - 20
		local s = mh / (high - low)
		local cx, mid = (west + east) / 2, (low + high) / 2
		-- Up the paper is toward the enemy (+z), so its right is -x, as the player stands. on() takes that x.
		local function on(x: number, z: number): Vector2
			return Vector2.new(mw / 2 + (x - cx) * s, mh / 2 - (z - mid) * s)
		end
		land(map, mw, mh, on, s, cx, mid)

		local yours, friends, against = {}, {}, 0
		local labels: { { number } } = {}
		local attacks: { [number]: { number } } = {}
		for _, r in def.regiments do
			local men = r.strength or (FULL :: any)[r.role]
			if r.side == 2 then
				against += men
				local n = attacks[r.goal] or {}
				table.insert(n, r.x)
				attacks[r.goal] = n
				continue
			end
			local name = if r.player and r.name == nil
				then L.OrderYour
				elseif r.name then r.name
				elseif r.role == "Artillery" then L.OrderBattery
				else r.role
			table.insert(if r.player then yours else friends, { name = name, men = men, role = r.role })
			local colour = if r.player then MINE else FRIEND
			local p = on(-r.x, r.z)
			p = Vector2.new(math.clamp(p.X, 26 * s + 6, mw - 26 * s - 6), p.Y)
			local block = frame(map, colour, 6)
			block.AnchorPoint = Vector2.new(0.5, 0.5)
			block.Position = UDim2.fromOffset(math.round(p.X), math.round(p.Y))
			local bw, bh = math.round((if men > 30 then 62 else 34) * s) + 4, math.max(6, math.round(15 * s))
			local line = Instance.new("UIStroke")
			line.Color = INK
			line.Thickness = math.max(1, 1.2 * k)
			line.Parent = block
			local label = words(map, name, tiny, INK)
			label.ZIndex = 7
			label.AnchorPoint = Vector2.new(0.5, 0)
			local lw, lh = #name * tiny * 0.56, 1.25 * tiny
			local lx = math.clamp(p.X, lw / 2 + 4, mw - lw / 2 - 4)
			local ly = p.Y + bh / 2 + 2 * k
			for _, other in labels do -- (a line lower than one it would run into)
				if math.abs(other[1] - lx) < (other[3] + lw) / 2 + 4 and math.abs(other[2] - ly) < lh then
					ly = other[2] + lh
				end
			end
			table.insert(labels, { lx, ly, lw })
			label.Position = UDim2.fromOffset(math.round(lx), math.round(ly))
			label.Size = UDim2.fromOffset(math.round(12 * tiny), math.round(1.3 * tiny))
			table.insert(inks, {
				at = 0.5 + 0.16 * (#yours + #friends),
				long = 0.3,
				put = function(u: number)
					local z = if u <= 0 then 0 else 1 + 0.5 * (1 - u)
					block.Size = UDim2.fromOffset(math.round(bw * z), math.round(bh * z))
					line.Enabled = u > 0
					label.TextTransparency = 1 - u
				end,
			})
		end
		-- The enemy's ways: from beyond the paper to each place, one arrow for each place.
		local n = 0
		for _, node in Current.NODES do
			if attacks[node.id] == nil then
				continue
			end
			n += 1
			local thick = math.max(3, math.round((3 + 1.6 * #attacks[node.id]) * k * 0.8))
			-- (a way past one of the others goes beside it)
			local aside, passed = 0, false
			for _, other in Current.NODES do
				if math.abs(other.x - node.x) < 40 and attacks[other.id] then
					aside = if other.z > node.z + 60 then 70 else aside
					passed = passed or other.z < node.z - 60
				end
			end
			local tip = on(-node.x + aside * 0.35, node.z + 34)
			local from = on(-node.x + (if aside > 0 then aside else -node.x * 0.06), high - 12)
			local wing = math.round(13 * k)
			local shaft = stroke(map, from, tip, thick, ENEMY)
			local left = stroke(map, tip + Vector2.new(0, thick / 3), tip + Vector2.new(-wing, -wing), thick, ENEMY)
			local right = stroke(map, tip + Vector2.new(0, thick / 3), tip + Vector2.new(wing, -wing), thick, ENEMY)
			local place = words(map, node.name, tiny, ENEMY)
			place.ZIndex = 7
			local inward = if tip.X > mw / 2 or passed then 1 else 0 -- (its name on the side with room)
			place.TextXAlignment = if inward == 1 then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left
			place.AnchorPoint = Vector2.new(inward, 0)
			place.Position =
				UDim2.fromOffset(math.round(tip.X + (wing + 6 * k) * (1 - 2 * inward)), math.round(tip.Y - 24 * k))
			place.Size = UDim2.fromOffset(math.round(12 * tiny), math.round(1.3 * tiny))
			table.insert(inks, {
				at = 1.3 + 0.35 * n,
				long = 0.9,
				put = function(u: number)
					shaft(math.min(1, u / 0.85))
					left(math.clamp((u - 0.85) / 0.15, 0, 1))
					right(math.clamp((u - 0.85) / 0.15, 0, 1))
					place.TextTransparency = 1 - math.clamp((u - 0.7) / 0.3, 0, 1)
				end,
			})
		end

		-- The two sides in words.
		local x, y = pad + mw + math.round(18 * k), top
		local wide = pw - x - pad
		-- `text` at the left, `more` at the right end of the same line.
		local function row(text: string, more: string?, size: number, colour: Color3, gap: number, at: number)
			for i, said in { text, more or "" } do
				if said == "" then
					continue
				end
				local l = words(all, said, size, colour, if i == 1 then BOLD else BODY)
				l.TextXAlignment = if i == 1 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right
				l.Position = UDim2.fromOffset(x, math.round(y))
				l.Size = UDim2.fromOffset(wide, math.round(size * 1.4))
				table.insert(inks, {
					at = at,
					long = 0.4,
					put = function(u: number)
						l.TextTransparency = 1 - u
					end,
				})
			end
			y += size * 1.4 + gap
		end
		local function side(title: string, colour: Color3, list: { any }, at: number)
			row(title, nil, big, colour, 2 * k, at)
			for i, r in list do
				local kind = (L.OrderKinds :: any)[r.role] or ""
				row(r.name, `{r.men} {kind}`, small, INK, 1 * k, at + 0.12 * i)
			end
			y += 10 * k
		end
		side(L.OrderYours, Color3.fromHex("8A5F12"), yours, 0.4)
		if #friends > 0 then
			side(L.OrderFriends, FRIEND, friends, 0.7)
		end
		row(L.OrderEnemy, nil, big, ENEMY, 2 * k, 1.5)
		local waves = Waves.list(def, {})
		row(
			Strings.format(L.OrderAttacks, { n = #waves }),
			Strings.format(L.OrderMen, { men = against }),
			small,
			INK,
			12 * k,
			1.6
		)
		local task = words(all, def.goal or (def.stages and def.stages[1].goal) or "", small, INK, BODY)
		task.TextWrapped = true
		task.TextXAlignment = Enum.TextXAlignment.Left
		task.TextYAlignment = Enum.TextYAlignment.Top
		task.Position = UDim2.fromOffset(x, math.round(y))
		task.Size = UDim2.fromOffset(wide, math.max(0, math.round(ph - pad - y)))
		table.insert(inks, {
			at = 2.2,
			long = 0.5,
			put = function(u: number)
				task.TextTransparency = 1 - u
			end,
		})
	end
	local function step(t: number)
		local up, out = ease(t / 0.55), ease((t - seconds + 0.35) / 0.35)
		all.Position = UDim2.new(0.5, 0, 0, math.round(vh * 0.1 + room / 2 + 6 * k + (1 - up + out) * vh))
		all.Rotation = (1 - up) * 5
		for _, ink in inks do
			ink.put(math.clamp((t - ink.at) / ink.long, 0, 1))
		end
	end
	step(0)
	return {
		step = step,
		away = function()
			all:Destroy()
		end,
	}
end

return SceneCards
