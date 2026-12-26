--!strict
--[[
	ShopPanel (docs/lobby-panels.md "Shop", docs/pics/lobby/shop-*.jpg): the quartermaster and the Shop
	button open it. What the buttons say and do is UI/Lobby/ShopModel. Tabs: Packs (UI/Lobby/PacksView: weapons, colours
	and flag pieces for gold, with every chance shown before he buys), Regiments, Sets (Config/
	Economy BUNDLES: the pieces, how many are owned, one price), Dyes, Coats, Hats, Kit (each shown on a
	turning soldier wearing it), Flags, and Gold only once a gold pack has a product id.
	A buy takes two taps (the price, then "Buy?") and the server checks gold and ownership again
	(ShopBuy). Without the gold it says how much is missing, and leads to the Gold tab if there is one.
	Robux: only things with a product id (Config/Economy; all 0 for now, so none show). All prices are
	asked for once before drawing (RobuxPrices); a failed one is a button that tries again. None for a
	tester, who has everything free, or while the player's save hasn't loaded. Nothing is sold in battle, and
	there are no pop-up offers: a prompt only ever follows a tap here.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage.Shared.Config.Catalog)
local FlagView = require(script.Parent.FlagView)
local Kit = require(script.Parent.Kit)
local Lobby = require(ReplicatedStorage.Shared.Config.Economy)
local LobbyState = require(script.Parent.LobbyState)
local LookRules = require(ReplicatedStorage.Shared.Looks.LookRules)
local PacksView = require(script.Parent.PacksView)
local Packs = require(ReplicatedStorage.Shared.Config.Packs)
local PackRules = require(ReplicatedStorage.Shared.Lobby.PackRules)
local Palette = require(ReplicatedStorage.Shared.Config.Palette)
local RobuxPrices = require(script.Parent.RobuxPrices)
local Shop = require(ReplicatedStorage.Shared.Lobby.Shop)
local Seen = require(ReplicatedStorage.Shared.Lobby.Seen)
local ShopModel = require(script.Parent.ShopModel)
local SoldierFactory = require(script.Parent.Parent.Parent.Controllers.SoldierFactory)
local Strings = require(ReplicatedStorage.Shared.Strings)
local UiSound = require(script.Parent.Parent.Parent.Sound.UiSound)
local GuideCard = require(script.Parent.GuideCard)
local Horses = require(script.Parent.Parent.Parent.Render.Horses)

local ShopPanel = {}

local S: any = (Strings :: any).Shop
local L = ShopModel.LAYOUT

local KINDS: { [string]: string } = { units = "unit", dyes = "dye", coats = "coat", hats = "hat", kit = "extra" }

local lastPrompt = -math.huge
local declinedAt: { [number]: number } = {} -- product id -> when its prompt was turned down (bible 11.6)

-- Every product the shop could show, to ask all their prices at once.
local function products(): { number }
	local out = {}
	for _, pack in Lobby.GOLD_PACKS do
		table.insert(out, pack.productId)
	end
	for _, id in Lobby.ITEM_PRODUCTS do
		table.insert(out, id)
	end
	for _, b in Lobby.BUNDLES do
		table.insert(out, b.productId)
	end
	return out
end

function ShopPanel.build(root: Frame, panels: any): any
	local frame = panels.frame(root, S.Title)
	local tab = "packs"
	local over: (() -> ())? = nil -- closes the odds or the opened pack that lies over the shop
	local armed: string? = nil -- the item whose "Buy?" is showing (second tap buys)
	local status = Kit.label(frame, "", Kit.SMALL, Kit.DIM)
	status.Size = UDim2.fromOffset(L.status.w, L.status.h)
	status.Position = UDim2.fromOffset(L.status.x, L.status.y)
	local body = Kit.scroller(frame, UDim2.fromOffset(L.body.w, L.body.h), UDim2.fromOffset(L.body.x, L.body.y))
	local grid = Instance.new("UIGridLayout")
	grid.CellPadding = UDim2.fromOffset(11, 10)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = body

	local refresh: () -> () = function() end
	local setTab: (string) -> () = function(_n: string) end
	local shown: { string } = {}
	local cell = ShopModel.cell(4) -- the cards of the tab that is open
	local redo: { [string]: () -> () } = {} -- draws an item's price button again

	local function who(): ShopModel.Who
		local tester, readOnly = LobbyState.tester(), LobbyState.readOnly()
		return {
			gold = LobbyState.gold(),
			tester = tester,
			readOnly = readOnly,
			goldTab = ShopModel.goldTab(Lobby.GOLD_PACKS, tester, readOnly),
		}
	end

	-- The status line with nothing special to say.
	local function rest()
		status.Text = if not LobbyState.inCamp()
			then S.CampOnly
			elseif LobbyState.readOnly() then (Strings.Lobby :: any).NotLoaded
			elseif LobbyState.tester() then (if tab == "packs" then S.TesterPacks else S.Tester)
			else ""
	end

	local function card(order: number, title: string): Frame
		local c = Kit.panel(body, "panelParchment", UDim2.fromOffset(cell.w, cell.h))
		c.LayoutOrder = order
		local t = Kit.label(c, title, Kit.SMALL, Kit.INK, true)
		t.Name = "Title"
		t.Size = UDim2.new(1, -16, 0, 24)
		t.Position = UDim2.fromOffset(8, cell.name)
		return c
	end

	local function picture(c: Frame): Frame
		local p = Instance.new("Frame")
		p.Name = "Picture"
		p.Size = UDim2.new(1, -16, 0, cell.picture)
		p.Position = UDim2.fromOffset(8, 8)
		p.BackgroundColor3 = Kit.NAVY_DARK
		p.BorderSizePixel = 0
		p.Parent = c
		return p
	end

	-- A small line under a card's name.
	local function small(c: Frame, words: string)
		local l = Kit.label(c, words, 15, Kit.INK)
		l.Size = UDim2.new(1, -16, 0, 20)
		l.Position = UDim2.fromOffset(8, cell.small)
		l.TextTransparency = 0.2
	end

	local function prompt(productId: number)
		local wait = ShopModel.cooldown(declinedAt[productId], os.clock(), Lobby.PROMPT_COOLDOWN)
		if wait > 0 then
			status.Text = Strings.format(S.Cooldown, { n = wait })
			UiSound.play("deny")
			return
		end
		if productId <= 0 or os.clock() - lastPrompt < 2 then
			return -- the first tap's prompt is opening
		end
		lastPrompt = os.clock()
		status.Text = S.Working
		local ok = pcall(function()
			MarketplaceService:PromptProductPurchase(Players.LocalPlayer, productId)
		end)
		if not ok then
			status.Text = Strings.Common.TryAgain
		end
	end

	local function askPrices()
		RobuxPrices.load(products(), function()
			if panels.isOpen("Shop") then
				refresh()
			end
		end)
	end

	local function robuxButton(c: Frame, productId: number, size: UDim2, pos: UDim2): boolean
		local r = ShopModel.robux(productId, RobuxPrices.get(productId), who(), Strings)
		if r == nil then
			return false
		end
		local b = Kit.button(c, r.text, if r.act == "none" then "navy" else "red", size, pos)
		b.Name = "Robux"
		b.Activated:Connect(function()
			if r.act == "prompt" then
				prompt(productId)
			elseif r.act == "retry" then
				status.Text = S.PriceFailedNote
				askPrices()
				refresh()
			end
		end)
		return true
	end

	local function uncover()
		if over then
			over()
			over = nil
		end
	end

	-- The gold button of an item or a set (and Robux beside it if it has a product), at x, w wide.
	local drawAgain: (Frame, any, number, number, number) -> () = function(_f, _item, _x, _w, _p) end
	local function priceButton(c: Frame, item: { id: string, name: string }, x: number, wide: number, productId: number)
		local w = wide
		redo[item.id] = function()
			for _, name in { "Buy", "Robux" } do
				local old = c:FindFirstChild(name)
				if old then
					old:Destroy()
				end
			end
			drawAgain(c, item, x, wide, productId)
		end
		local data = { owned = LobbyState.owned(), gold = LobbyState.gold() }
		local price: number, why: string? = 0, nil
		local pack = Packs.get(item.id)
		if pack then
			price, why = pack.price, PackRules.refusal(data, pack.id)
		elseif Shop.bundle(item.id) then
			local p, reason = Shop.bundlePrice(data, item.id)
			price, why = p or 0, reason
		else
			local _, reason = Shop.check(data, item.id, LobbyState.allOpen())
			price, why = (Catalog.get(item.id) :: any).price, reason
		end
		local he = who()
		if pack then
			he.tester = false -- (a pack isn't a thing to have: a tester opens them for gold too)
		end
		local say = ShopModel.button(price, why, armed == item.id, he, Strings)
		local y, h = if Shop.bundle(item.id) then L.button.y else cell.button, L.button.h
		local forSale = say.act ~= "none"
		local half = (w - 6) / 2
		if forSale and robuxButton(c, productId, UDim2.fromOffset(half, h), UDim2.fromOffset(x + half + 6, y)) then
			w = half
		end
		local b =
			Kit.button(c, say.text, if say.red then "red" else "navy", UDim2.fromOffset(w, h), UDim2.fromOffset(x, y))
		b.Name = "Buy"
		b.AutoButtonColor = forSale
		b.Selectable = forSale
		if say.dim then
			b.TextTransparency = 0.4 -- not enough gold yet (pink on navy was hard to read)
		end
		if pack and say.coin then -- half a card wide: the coin says "gold"
			b.Text = if say.act == "buy" then S.SureShort else ShopModel.comma(price)
		end
		if say.coin then
			local pad = b:FindFirstChildOfClass("UIPadding")
			if pad then
				pad.PaddingLeft = UDim.new(0, 32)
			end
			Kit.coin(b, 22, UDim2.new(0, -23, 0.5, -11))
		end
		b.Activated:Connect(function()
			if say.act == "none" then
				return
			elseif say.act == "short" then
				armed = item.id
				status.Text = ShopModel.short(price, who(), Strings)
				UiSound.play("deny")
			elseif say.act == "gold" then
				armed, tab = nil, "gold"
				rest()
				refresh()
				return
			elseif say.act == "buy" then
				armed = nil
				status.Text = S.Working
				if pack then
					LobbyState.armoury("open", pack.id)
				else
					LobbyState.buy(item.id)
				end
			else
				armed = item.id
				status.Text = Strings.format(S.TapAgain, { name = item.name, n = Kit.comma(price) })
			end
			for _, again in redo do -- (only the buttons: the soldiers in the pictures stay)
				again()
			end
		end)
	end

	drawAgain = priceButton

	local function itemButton(c: Frame, item: any)
		priceButton(c, item, 8, cell.w - 16, Lobby.ITEM_PRODUCTS[item.id] or 0)
	end

	-- A man in a card's picture, dressed in a look (a unit's default, or with this hat): a pooled
	-- soldier rig in a ViewportFrame, turning slowly; all go back to the pool on the next fill.
	local rigs: { SoldierFactory.Rig } = {}
	local horses: { { h: any, home: Instance? } } = {}
	local spinning: { { cam: Camera, centre: Vector3, dist: number, lift: number } } = {}
	local spinner: RBXScriptConnection? = nil
	local function putBack()
		if spinner then
			spinner:Disconnect()
			spinner = nil
		end
		for _, r in rigs do
			SoldierFactory.release(r)
		end
		table.clear(rigs)
		for _, e in horses do
			e.h.model.Parent = e.home
			Horses.release(e.h)
		end
		table.clear(horses)
		table.clear(spinning)
	end
	local function man(p: Frame, unit: string, look: any, head: boolean?)
		local vp = Instance.new("ViewportFrame")
		vp.Size = UDim2.fromScale(1, 1)
		vp.BackgroundColor3 = Color3.fromRGB(128, 160, 186)
		vp.BorderSizePixel = 0
		vp.Ambient = Color3.fromRGB(170, 170, 170)
		vp.LightColor = Color3.fromRGB(255, 244, 228)
		vp.Parent = p
		local world = Instance.new("WorldModel")
		world.Parent = vp
		local cam = Instance.new("Camera")
		cam.FieldOfView = 30
		cam.Parent = vp
		vp.CurrentCamera = cam
		local ok, why = pcall(function()
			local r = SoldierFactory.acquire()
			table.insert(rigs, r)
			local custom = SoldierFactory.custom(LookRules.repair(look, unit), unit) -- (a hat's own slots)
			SoldierFactory.dress(r, SoldierFactory.sideLook(1), 1, false, 1, unit ~= "Cavalry", unit == "Light", custom)
			r.model.Parent = world
			r.model:PivotTo(CFrame.new())
			-- A horseman: the pooled horse in the picture, the man in its saddle (as RegimentView).
			if unit == "Cavalry" and not head then
				local h = Horses.acquire(1, 1, custom.coat, custom.facings)
				if h then
					table.insert(horses, { h = h, home = h.model.Parent })
					h.model.Parent = world
					local rootCf = CFrame.new(0, h.rootUp, 0)
					h.root.CFrame = rootCf
					r.root.CFrame = Horses.seat(h, rootCf) * CFrame.new(0, 1.05, 0)
					local hcf, hsize = h.model:GetBoundingBox()
					local both = hcf.Position:Lerp(r.root.Position, 0.35)
					local dist = math.max(hsize.Magnitude, 6) * 1.7
					table.insert(spinning, { cam = cam, centre = both, dist = dist, lift = hsize.Y * 0.1 })
					return
				end
			end
			local cf, size = r.model:GetBoundingBox()
			local headPart = r.model:FindFirstChild("Head")
			local centre = if head
					and headPart
					and headPart:IsA("BasePart")
				then headPart.Position + Vector3.new(0, 0.9, 0)
				elseif head then cf.Position + Vector3.new(0, size.Y * 0.36, 0)
				else cf.Position
			local dist = if head then 6 else math.max(size.Y, 4) * 2.3
			table.insert(spinning, { cam = cam, centre = centre, dist = dist, lift = size.Y * 0.06 })
		end)
		if not ok then
			warn("[ShopPanel] preview:", why)
			vp:Destroy()
		end
		if spinner == nil then
			local a = 0
			spinner = game:GetService("RunService").RenderStepped:Connect(function(dt: number)
				a += dt * 0.5
				for _, sp in spinning do
					local eye = sp.centre + Vector3.new(math.sin(a) * sp.dist, sp.lift, -math.cos(a) * sp.dist)
					sp.cam.CFrame = CFrame.lookAt(eye, sp.centre)
				end
			end)
		end
	end

	-- A set's look on a man: its hat, coat, kit and coat dye over the usual dress.
	local function wearing(bundle: any): (any, boolean)
		local look: any = LookRules.default("Line")
		local worn = false
		for _, id in bundle.items do
			local item = Catalog.get(id)
			if item == nil then
				continue
			elseif item.kind == "hat" then
				look.hat, worn = item.id, true
			elseif item.kind == "coat" then
				look.coat, worn = item.id, true
			elseif item.kind == "extra" then
				local extras = { item.id }
				for _, e in look.extras do
					if not Catalog.clash(e, item.id) then
						table.insert(extras, e)
					end
				end
				look.extras, worn = extras, true
			elseif item.kind == "dye" and type(look.dyes) == "table" then
				look.dyes.coat = item.dye
			end
		end
		return look, worn
	end

	-- One piece without a man: a dye's colour, or a flag with the emblem or pattern on it.
	local function swatch(parent: Frame, item: any, r: { number })
		local s = Instance.new("Frame")
		s.Name = "Swatch"
		s.BorderSizePixel = 0
		s.Position = UDim2.fromOffset(r[1], r[2])
		s.Size = UDim2.fromOffset(r[3], r[4])
		s.Parent = parent
		if item.kind == "dye" then
			local d = Palette.get(item.dye or 1)
			s.BackgroundColor3 = if d then Color3.fromRGB(d.rgb[1], d.rgb[2], d.rgb[3]) else Kit.RED
			Kit.stroke(s, Kit.BRASS, 1)
		else
			s.BackgroundTransparency = 1
			FlagView.draw(s, {
				pattern = if item.kind == "pattern" then item.id else "pat_plain",
				colours = { 15, 19, 1 },
				emblem = if item.kind == "emblem" then item.id else "emb_none",
				emblemColour = 19,
			})
		end
	end

	-- A set: its picture, its pieces (a tick beside the owned ones), how many are owned, one price.
	local function setCard(order: number, b: any)
		local c = Kit.panel(body, "panelParchment", UDim2.fromOffset(L.set.w, L.set.h))
		c.LayoutOrder = order
		local p = picture(c)
		p.Size = UDim2.fromOffset(112, 146)
		local look, worn = wearing(b)
		if worn then
			man(p, "Line", look)
		else
			local n = #b.items
			local rows = math.ceil(n / 2)
			local h = (146 - 8 * (rows + 1)) / rows
			for i, id in b.items do
				local at = { 8 + ((i - 1) % 2) * 50, 8 + ((i - 1) // 2) * (h + 8), 46, h }
				swatch(p, Catalog.get(id), at)
			end
		end
		local title = Kit.label(c, b.name, Kit.SMALL, Kit.INK, true)
		title.Size = UDim2.fromOffset(188, 24)
		title.Position = UDim2.fromOffset(128, 8)
		title.TextXAlignment = Enum.TextXAlignment.Left
		local pieces, owned = ShopModel.set(b, LobbyState.owns, function(id: string): string
			local item = Catalog.get(id)
			return if item then item.name else id
		end, Strings)
		local whole = true
		for _, piece in pieces do
			whole = whole and piece.owned
		end
		local count = Kit.label(c, owned, 15, if whole then Kit.GOOD else Kit.INK, true)
		count.Size = UDim2.fromOffset(188, 20)
		count.Position = UDim2.fromOffset(128, 32)
		count.TextXAlignment = Enum.TextXAlignment.Left
		-- Up to four pieces one under the other; more in two columns.
		local two = #pieces > 4
		local perCol = if two then math.ceil(#pieces / 2) else #pieces
		local rowH = math.min(25, 100 / perCol)
		for i, piece in pieces do
			local col, row = (i - 1) // perCol, (i - 1) % perCol
			local x, w = 128 + col * 95, if two then 92 else 188
			local mark = Instance.new("Frame")
			mark.Name = if piece.owned then "Have" else "Lack"
			mark.AnchorPoint = Vector2.new(0, 0.5)
			mark.Position = UDim2.fromOffset(x, 54 + row * rowH + rowH / 2)
			mark.Size = UDim2.fromOffset(9, 9)
			mark.Rotation = 45
			mark.BorderSizePixel = 0
			mark.BackgroundColor3 = Kit.GOOD
			mark.BackgroundTransparency = if piece.owned then 0 else 1
			Kit.stroke(mark, if piece.owned then Kit.GOOD else Kit.INK, 1)
			mark.Parent = c
			local l = Kit.label(c, piece.name, 15, if piece.owned then Kit.GOOD else Kit.INK)
			l.Size = UDim2.fromOffset(w - 16, rowH)
			l.Position = UDim2.fromOffset(x + 16, 54 + row * rowH)
			l.TextXAlignment = Enum.TextXAlignment.Left
		end
		priceButton(c, b, 8, L.set.w - 16, b.productId)
	end

	local function items(kind: string): { any }
		local out = {}
		for _, item in Catalog.ofKind(kind) do
			if item.shop then
				table.insert(out, item)
			end
		end
		return out
	end

	local function fill()
		putBack()
		table.clear(redo)
		local shut = tab == "packs" and LobbyState.restricted()
		cell = ShopModel.cell(if KINDS[tab] then #items(KINDS[tab]) else 4)
		grid.CellSize = if tab == "sets" or shut
			then UDim2.fromOffset(L.set.w, L.set.h)
			else UDim2.fromOffset(cell.w, cell.h)
		for _, c in body:GetChildren() do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		local order = 0
		if shut then
			PacksView.restricted(body, 1, function()
				panels.open("Regiment", "arms")
			end)
		elseif tab == "packs" then
			for _, pack in Packs.LIST do
				order += 1
				local c = card(order, pack.name)
				PacksView.card(c, picture(c), pack, LobbyState.pity(), function()
					uncover()
					over = PacksView.odds(frame, pack, function()
						over = nil
					end)
				end, function(x: number, w: number)
					priceButton(c, pack, x, w, 0)
				end)
			end
		elseif tab == "units" then
			for _, item in items("unit") do
				order += 1
				local c = card(order, item.name)
				local p = picture(c)
				local u = item.unit or "Line"
				local def = Catalog.UNITS[u]
				man(p, u, LookRules.default(u))
				local men = Strings.format(S.Men, { n = def.men })
				local free = ShopModel.trial(LobbyState.trials(), item.id, LobbyState.owns(item.id), Strings)
				small(c, if free then `{men}, {free}` else men)
				itemButton(c, item)
			end
		elseif tab == "dyes" then
			for _, item in items("dye") do
				order += 1
				local c = card(order, item.name)
				local p = picture(c)
				local d = Palette.get(item.dye or 1)
				p.BackgroundColor3 = if d then Color3.fromRGB(d.rgb[1], d.rgb[2], d.rgb[3]) else Kit.RED
				itemButton(c, item)
			end
		elseif tab == "hats" then
			for _, item in items("hat") do
				order += 1
				local c = card(order, item.name)
				local p = picture(c)
				local look = LookRules.default("Line")
				look.hat = item.id
				man(p, "Line", look, true)
				small(c, S.AnyHat)
				itemButton(c, item)
			end
		elseif tab == "coats" or tab == "kit" then
			-- The man in the item: a coat cut with the usual kit, or the usual dress with this kit on.
			for _, item in items(if tab == "coats" then "coat" else "extra") do
				order += 1
				local c = card(order, item.name)
				local p = picture(c)
				local look: any = LookRules.default("Line")
				if item.kind == "coat" then
					look.coat = item.id
				else
					local extras = { item.id }
					for _, e in look.extras do
						if not Catalog.clash(e, item.id) then
							table.insert(extras, e)
						end
					end
					look.extras = extras
				end
				man(p, "Line", look)
				itemButton(c, item)
			end
		elseif tab == "flag" then
			local look = LookRules.default("Line")
			for _, kind in { "pattern", "emblem" } do
				for _, item in items(kind) do
					order += 1
					local c = card(order, item.name)
					local p = picture(c)
					p.BackgroundTransparency = 1
					FlagView.draw(p, {
						pattern = if kind == "pattern" then item.id else "pat_plain",
						colours = { 15, 19, 1 },
						emblem = if kind == "emblem" then item.id else "emb_none",
						emblemColour = if kind == "emblem" then 19 else look.flag.emblemColour,
					})
					itemButton(c, item)
				end
			end
		elseif tab == "sets" then
			for _, b in Lobby.BUNDLES do
				order += 1
				setCard(order, b)
			end
		elseif tab == "gold" then
			for _, pack in Lobby.GOLD_PACKS do
				if pack.productId > 0 then
					order += 1
					local c = card(order, Strings.format(S.Pack, { n = Kit.comma(pack.gold) }))
					local p = picture(c)
					Kit.coin(p, 78, UDim2.new(0.5, -39, 0.5, -39), true)
					robuxButton(
						c,
						pack.productId,
						UDim2.fromOffset(cell.w - 16, L.button.h),
						UDim2.fromOffset(8, cell.button)
					)
				end
			end
		end
	end

	-- The tabs are made again when the Gold tab comes or goes (a save that loaded).
	local tabRow = Instance.new("Frame")
	tabRow.Name = "Tabs"
	tabRow.BackgroundTransparency = 1
	tabRow.Size = UDim2.fromOffset(L.tabs.w, L.tabs.h)
	tabRow.Position = UDim2.fromOffset(L.tabs.x, L.tabs.y)
	tabRow.Parent = frame
	local function makeTabs()
		local want = ShopModel.tabs(who().goldTab, #Lobby.BUNDLES > 0)
		if table.concat(want, " ") == table.concat(shown, " ") then
			return
		end
		shown = want
		tabRow:ClearAllChildren()
		setTab = Kit.tabs(tabRow, shown, S.Tabs, UDim2.new(1, 6, 1, 0), UDim2.new(), function(name: string)
			tab = name
			armed = nil
			uncover()
			rest()
			body.CanvasPosition = Vector2.zero
			refresh()
		end, true)
	end

	-- How weapons work: by itself the first time he opens the Packs tab, then from its button.
	local howto =
		Kit.button(frame, (Strings :: any).Guide.Open, "navy", UDim2.fromOffset(160, 52), UDim2.fromOffset(320, 8))
	howto.Name = "HowTo"
	local function guide()
		uncover()
		over = GuideCard.show(frame, function()
			over = nil
		end)
		LobbyState.look({ Seen.GUIDES.packs })
	end
	howto.Activated:Connect(guide)

	refresh = function()
		makeTabs()
		if table.find(shown, tab) == nil then
			tab = "packs"
		end
		setTab(tab)
		fill()
		howto.Visible = tab == "packs" and not LobbyState.restricted()
		if howto.Visible and over == nil and LobbyState.view() ~= nil and not LobbyState.seen()[Seen.GUIDES.packs] then
			guide()
		end
	end

	LobbyState.changed(function()
		if panels.isOpen("Shop") then
			refresh()
		end
	end)
	LobbyState.replied(function(action: string, ok: boolean, reason: string?, extra: any)
		if action == "armoury" and panels.isOpen("Shop") then
			rest()
			if not ok then
				uncover() -- (the shop says why)
				status.Text = LobbyState.reason(reason)
				UiSound.play("deny")
			end
			refresh()
			return
		end
		if action ~= "buy" or not panels.isOpen("Shop") then
			return
		end
		local item: any = Catalog.get(extra) or Shop.bundle(extra)
		if ok then
			status.Text = if item then Strings.format(S.Bought, { name = item.name }) else S.BoughtOther
			UiSound.play("coin")
		else
			status.Text = LobbyState.reason(reason)
			UiSound.play("deny")
		end
		refresh()
	end)
	LobbyState.opened(function(packId: string, cards: { any })
		local pack = Packs.get(packId)
		if pack == nil or not panels.isOpen("Shop") then
			return
		end
		uncover()
		local asked = false
		local again = if LobbyState.gold() >= pack.price
			then function()
				if not asked then
					asked = true -- (one tap, one pack)
					LobbyState.armoury("open", pack.id)
				end
			end
			else nil
		over = PacksView.reveal(frame, pack, cards, again, function()
			over = nil
			refresh()
		end)
	end)
	MarketplaceService.PromptProductPurchaseFinished:Connect(
		function(userId: number, productId: number, bought: boolean)
			if userId == Players.LocalPlayer.UserId and not bought then
				declinedAt[productId] = os.clock()
			end
			if userId == Players.LocalPlayer.UserId and panels.isOpen("Shop") then
				status.Text = if bought then S.Thanks else ""
			end
		end
	)

	return {
		show = function(arg: any?)
			makeTabs()
			if type(arg) == "string" and table.find(shown, arg) then
				tab = arg
			end
			armed = nil
			uncover()
			rest()
			askPrices()
			refresh()
		end,
		hide = function()
			uncover()
			putBack() -- the preview soldiers go back to the pool
		end,
	}
end

return ShopPanel
