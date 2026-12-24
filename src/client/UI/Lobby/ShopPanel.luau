--!strict
--[[
	ShopPanel (docs/lobby-panels.md "Shop", docs/pics/lobby/shop-*.jpg): the quartermaster and the Shop
	button open it. Tabs: Regiments, Dyes, Coats, Hats, Kit (the new uniform set's coat cuts, hats and
	worn kit, each shown on a turning soldier wearing it), Flag pieces, and Gold only once a gold pack
	has a product id. Gold prices from Config/Catalog; a buy takes two taps (the price, then "Buy?") and the
	server checks gold and ownership again (ShopBuy). Robux: an item or pack shows a Robux button only
	when it has a product id (Config/Economy; all empty for now, so none show); its price is read live and
	the purchase is granted by the server's ProcessReceipt. No random boxes, nothing sold in battle,
	no pop-up offers: a prompt only ever follows a tap here.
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
local Palette = require(ReplicatedStorage.Shared.Config.Palette)
local Shop = require(ReplicatedStorage.Shared.Lobby.Shop)
local SoldierFactory = require(script.Parent.Parent.Parent.Controllers.SoldierFactory)
local Horses = require(script.Parent.Parent.Parent.Render.Horses)

local ShopPanel = {}

local TABS = { "units", "dyes", "coats", "hats", "kit", "flag", "gold" }
local TAB_NAMES = {
	units = "Regiments",
	dyes = "Dyes",
	coats = "Coats",
	hats = "Hats",
	kit = "Kit",
	flag = "Flag pieces",
	gold = "Gold",
}

local prices: { [number]: number } = {} -- product id -> Robux, read live
local lastPrompt = -math.huge
local declinedAt: { [number]: number } = {} -- product id -> when its prompt was turned down (bible 11.6)

local function robuxPrice(productId: number): number?
	if productId <= 0 then
		return nil
	end
	if prices[productId] == nil then
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfo(productId, Enum.InfoType.Product)
		end)
		if ok and type(info) == "table" and type(info.PriceInRobux) == "number" then
			prices[productId] = info.PriceInRobux
		end
	end
	return prices[productId]
end

local function anyPack(): boolean
	for _, pack in Lobby.GOLD_PACKS do
		if pack.productId > 0 then
			return true
		end
	end
	return false
end

local function prompt(productId: number): boolean
	if productId <= 0 or os.clock() - lastPrompt < 2 then
		return false
	end
	if os.clock() - (declinedAt[productId] or -math.huge) < Lobby.PROMPT_COOLDOWN then
		return false -- not again so soon after a "no"
	end
	lastPrompt = os.clock()
	pcall(function()
		MarketplaceService:PromptProductPurchase(Players.LocalPlayer, productId)
	end)
	return true
end

function ShopPanel.build(root: Frame, panels: any): any
	local frame = panels.frame(root, "Quartermaster")
	local tab = "units"
	local armed: string? = nil -- the item whose "Buy?" is showing (second tap buys)
	local status = Kit.label(frame, "", Kit.SMALL, Kit.DIM)
	status.Size = UDim2.fromOffset(676, 24)
	status.Position = UDim2.fromOffset(22, 388)
	local body = Kit.scroller(frame, UDim2.fromOffset(676, 268), UDim2.fromOffset(22, 116))
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(160, 210) -- bigger cards with a picture (shop-pc.jpg)
	grid.CellPadding = UDim2.fromOffset(12, 10)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = body

	local refresh: () -> () = function() end
	local setTab: (string) -> () = function(_n: string) end

	local function card(order: number, title: string): Frame
		local c = Kit.panel(body, "panelParchment", UDim2.fromOffset(160, 128))
		c.LayoutOrder = order
		local t = Kit.label(c, title, Kit.SMALL, Kit.INK, true)
		t.Size = UDim2.new(1, -12, 0, 24)
		t.Position = UDim2.fromOffset(6, 118)
		return c
	end

	local function picture(c: Frame): Frame
		local p = Instance.new("Frame")
		p.Size = UDim2.new(1, -16, 0, 110)
		p.Position = UDim2.fromOffset(8, 6)
		p.BackgroundColor3 = Kit.NAVY_DARK
		p.BorderSizePixel = 0
		p.Parent = c
		return p
	end

	local function priceButton(c: Frame, item: any)
		local data = { owned = LobbyState.owned(), gold = LobbyState.gold() }
		local _, why = Shop.check(data, item.id, LobbyState.allOpen())
		local b = Kit.button(
			c,
			"",
			if armed == item.id then "red" else "navy",
			UDim2.new(1, -16, 0, 40),
			UDim2.fromOffset(8, 164)
		)
		local productId = Lobby.ITEM_PRODUCTS[item.id] or 0
		if why == "owned" then
			b.Text = "Owned"
			b.AutoButtonColor = false
		elseif why == "open" then
			b.Text = "Open to all for now"
			b.AutoButtonColor = false
		elseif armed == item.id then
			b.Text = `Buy? {Kit.comma(item.price)}`
		else
			b.Text = `{Kit.comma(item.price)} gold`
			if why == "gold" then
				b.TextColor3 = Kit.TEXT -- cream, dimmed: not enough gold yet (pink on navy was hard to read)
				b.TextTransparency = 0.4
			end
		end
		-- A coin beside a gold price (the icon sheet's; Kit.coin draws a plain one without it).
		if why ~= "owned" and why ~= "open" then
			local pad = b:FindFirstChildOfClass("UIPadding")
			if pad then
				pad.PaddingLeft = UDim.new(0, 30)
			end
			Kit.coin(b, 22, UDim2.new(0, -24, 0.5, -11))
		end
		b.Activated:Connect(function()
			if why == "owned" or why == "open" then
				return
			end
			if why == "gold" then
				status.Text = LobbyState.REASONS.gold
				return
			end
			if armed == item.id then
				armed = nil
				status.Text = "..."
				LobbyState.buy(item.id)
			else
				armed = item.id
				status.Text = `Tap again to buy {item.name} for {Kit.comma(item.price)} gold.`
			end
			refresh()
		end)
		local robux = robuxPrice(productId)
		if robux and why ~= "owned" and why ~= "open" then
			-- An item with a product id: a Robux button beside the gold one.
			b.Size = UDim2.new(0.5, -10, 0, 40)
			local r = Kit.button(c, `R$ {robux}`, "red", UDim2.new(0.5, -10, 0, 40), UDim2.new(0.5, 2, 0, 164))
			r.Activated:Connect(function()
				prompt(productId)
			end)
		end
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
				local h = Horses.acquire(1, 1, look and nil, nil)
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

	local function fill()
		putBack()
		for _, c in body:GetChildren() do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		local order = 0
		local function items(kind: string): { any }
			local out = {}
			for _, item in Catalog.ofKind(kind) do
				if item.shop then
					table.insert(out, item)
				end
			end
			return out
		end
		if tab == "units" then
			for _, item in items("unit") do
				order += 1
				local c = card(order, item.name)
				local p = picture(c)
				local u = item.unit or "Line"
				local def = Catalog.UNITS[u]
				man(p, u, LookRules.default(u))
				local words = Kit.label(c, `{def.men} men`, Kit.SMALL, Kit.INK)
				words.Size = UDim2.new(1, -12, 0, 20)
				words.Position = UDim2.fromOffset(6, 140) -- on the parchment, under the name
				words.TextTransparency = 0.25
				priceButton(c, item)
			end
		elseif tab == "dyes" then
			for _, item in items("dye") do
				order += 1
				local c = card(order, item.name)
				local p = picture(c)
				local d = Palette.get(item.dye or 1)
				p.BackgroundColor3 = if d then Color3.fromRGB(d.rgb[1], d.rgb[2], d.rgb[3]) else Kit.RED
				priceButton(c, item)
			end
		elseif tab == "hats" then
			for _, item in items("hat") do
				order += 1
				local c = card(order, item.name)
				local p = picture(c)
				local cav = item.units and item.units[1] == "Cavalry"
				local who = if cav then "Cavalry" else "Line and light"
				local u = if cav then "Cavalry" else "Line"
				local look = LookRules.default(u)
				look.hat = item.id
				man(p, u, look, true)
				local words = Kit.label(p, who, Kit.SMALL, Kit.TEXT)
				words.Size = UDim2.new(1, 0, 0, 22)
				words.Position = UDim2.new(0, 0, 1, -22)
				words.ZIndex = 3
				priceButton(c, item)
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
				priceButton(c, item)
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
					priceButton(c, item)
				end
			end
		elseif tab == "gold" then
			for _, pack in Lobby.GOLD_PACKS do
				local robux = robuxPrice(pack.productId)
				if robux then
					order += 1
					local c = card(order, `{Kit.comma(pack.gold)} gold`)
					local p = picture(c)
					p.BackgroundTransparency = 1
					Kit.coin(p, 40, UDim2.new(0.5, -20, 0, 2))
					local b = Kit.button(c, `R$ {robux}`, "red", UDim2.new(1, -16, 0, 40), UDim2.fromOffset(8, 80))
					b.Activated:Connect(function()
						prompt(pack.productId)
					end)
				end
			end
		end
	end

	refresh = function()
		setTab(tab)
		fill()
	end

	local shown = {}
	for _, t in TABS do
		if t ~= "gold" or anyPack() then
			table.insert(shown, t)
		end
	end
	setTab = Kit.tabs(
		frame,
		shown,
		TAB_NAMES,
		UDim2.fromOffset(math.min(112, math.floor(676 / #shown)) * #shown, 44),
		UDim2.fromOffset(22, 64),
		function(name: string)
			tab = name
			armed = nil
			status.Text = ""
			refresh()
		end
	)

	LobbyState.changed(function()
		if panels.isOpen("Shop") then
			refresh()
		end
	end)
	LobbyState.replied(function(action: string, ok: boolean, reason: string?, extra: any)
		if action ~= "buy" or not panels.isOpen("Shop") then
			return
		end
		local item = Catalog.get(extra)
		if ok then
			status.Text = if item then `Bought {item.name}.` else "Bought."
		else
			status.Text = LobbyState.REASONS[reason or ""] or "Not bought."
		end
		refresh()
	end)
	MarketplaceService.PromptProductPurchaseFinished:Connect(
		function(userId: number, productId: number, bought: boolean)
			if userId == Players.LocalPlayer.UserId and not bought then
				declinedAt[productId] = os.clock()
			end
			if userId == Players.LocalPlayer.UserId and panels.isOpen("Shop") then
				status.Text = if bought then "Thank you. It is on its way." else ""
			end
		end
	)

	return {
		show = function(arg: any?)
			if type(arg) == "string" and table.find(shown, arg) then
				tab = arg
			end
			armed = nil
			status.Text = if LobbyState.inCamp() then "" else LobbyState.REASONS.battle
			refresh()
		end,
		hide = function()
			putBack() -- the preview soldiers go back to the pool
		end,
	}
end

return ShopPanel
