--!strict
--[[
	DesignerPanel (docs/lobby-panels.md "Unit designer", docs/pics/lobby/regiment-*.jpg, flag-*.jpg): the
	Regiment button and your tent.
	- Unit picker: line, light, cavalry. Tapping one picks it for battle (SetUnit) and edits its look.
	  A locked one shows its price (all are open while Config/Economy ALL_UNITS_OPEN is true).
	- Uniform tab (foot, the new uniform set): Coat / Hat / Kit chips pick what the strip below shows:
	  the 4 coat cuts, the 12 hats, or the worn kit (each one on or off; sash and double sash swap).
	  The strip scrolls sideways, as does the row of dye slots under it: one per dyed piece the man
	  really wears (Looks/LookRules.slots: a plume only with a plumed hat, a blanket only with the
	  knapsack...). 24 period dyes, 12 free. Cavalry wear a pack uniform whole: only the uniform choice.
	- Flag tab: field pattern, emblem, and their colours (the pattern's own colours only).
	- On the left, your own soldier turns, dressed by the same SoldierFactory code as in battle (the
	  Flag tab shows the flag instead).
	- Tapping a locked piece puts it on and shows its price; the big button then says "Buy ...", and
	  only that second tap buys (ShopBuy). Save stores the look (SetLook); Undo goes back one change;
	  Randomise uses owned pieces only. The server checks every save and every buy again.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Catalog = require(ReplicatedStorage.Shared.Config.Catalog)
local FlagRules = require(ReplicatedStorage.Shared.Looks.FlagRules)
local FlagView = require(script.Parent.FlagView)
local Kit = require(script.Parent.Kit)
local LobbyIcons = require(script.Parent.LobbyIcons)
local SLOT_ICON = { coat = "coat", trousers = "trousers", facings = "facings", plume = "plume", hat = "regiment" }
local LobbyState = require(script.Parent.LobbyState)
local LookRules = require(ReplicatedStorage.Shared.Looks.LookRules)
local Palette = require(ReplicatedStorage.Shared.Config.Palette)
local SoldierFactory = require(script.Parent.Parent.Parent.Controllers.SoldierFactory)

local DesignerPanel = {}

local FLAG_SLOTS = { "field", "second", "third", "emblem" }
local FLAG_SLOT_NAMES = { field = "Field", second = "Second", third = "Third", emblem = "Emblem" }

local function rgb(n: number): Color3
	local d = Palette.get(n)
	return if d then Color3.fromRGB(d.rgb[1], d.rgb[2], d.rgb[3]) else Color3.new(1, 1, 1)
end

local function copy(look: any): any
	return {
		coat = look.coat,
		hat = look.hat,
		extras = table.clone(look.extras or {}),
		dyes = table.clone(look.dyes),
		flag = {
			pattern = look.flag.pattern,
			colours = table.clone(look.flag.colours),
			emblem = look.flag.emblem,
			emblemColour = look.flag.emblemColour,
		},
	}
end

local function same(a: any, b: any): boolean
	if a.hat ~= b.hat or a.flag.pattern ~= b.flag.pattern or a.flag.emblem ~= b.flag.emblem then
		return false
	end
	if a.coat ~= b.coat or table.concat(a.extras or {}, ",") ~= table.concat(b.extras or {}, ",") then
		return false
	end
	if a.flag.emblemColour ~= b.flag.emblemColour then
		return false
	end
	for i = 1, 3 do
		if a.flag.colours[i] ~= b.flag.colours[i] then
			return false
		end
	end
	for k, v in a.dyes do
		if b.dyes[k] ~= v then
			return false
		end
	end
	for k, v in b.dyes do
		if a.dyes[k] ~= v then
			return false
		end
	end
	return true
end

function DesignerPanel.build(root: Frame, panels: any): any
	local frame = panels.frame(root, "Your regiment")
	local unit = "Line"
	local tab = "uniform"
	local slot = "coat"
	local flagSlot = "field"
	local group = "coat" -- what the uniform page's strip shows: "coat", "hat" or "kit"
	local working: any = LookRules.default(unit)
	local saved: any = LookRules.default(unit)
	local history: { any } = {}
	local open = false

	-- Left: unit picker, preview, caption.
	local units = Instance.new("Frame")
	units.BackgroundTransparency = 1
	units.Size = UDim2.fromOffset(250, 44)
	units.Position = UDim2.fromOffset(20, 62)
	units.Parent = frame
	local unitButtons: { [string]: TextButton } = {}
	for i, u in Catalog.UNIT_TYPES do
		local b = Kit.button(units, u, "navy", UDim2.fromOffset(80, 44), UDim2.fromOffset((i - 1) * 85, 0))
		local fit = b:FindFirstChildOfClass("UITextSizeConstraint")
		if fit then
			fit.MinTextSize = 6 -- "Cavalry 20,000" in two lines on a phone
		end
		local pad = b:FindFirstChildOfClass("UIPadding")
		if pad then
			pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 4), UDim.new(0, 8)
		end
		unitButtons[u] = b
	end
	local preview = Instance.new("ViewportFrame")
	preview.Size = UDim2.fromOffset(250, 214)
	preview.Position = UDim2.fromOffset(20, 112)
	preview.BackgroundColor3 = Color3.fromRGB(120, 150, 170)
	preview.BorderSizePixel = 0
	preview.Ambient = Color3.fromRGB(170, 170, 170)
	preview.LightColor = Color3.fromRGB(255, 248, 235)
	preview.LightDirection = Vector3.new(-0.4, -1, -0.6)
	Kit.stroke(preview, Kit.BRASS, 2)
	preview.Parent = frame
	local world = Instance.new("WorldModel")
	world.Parent = preview
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.Parent = preview
	preview.CurrentCamera = camera
	local flagBox = Instance.new("Frame")
	flagBox.Size = UDim2.fromOffset(250, 214)
	flagBox.Position = UDim2.fromOffset(20, 112)
	flagBox.BackgroundColor3 = Color3.fromRGB(120, 150, 170)
	flagBox.BorderSizePixel = 0
	Kit.stroke(flagBox, Kit.BRASS, 2)
	flagBox.Visible = false
	flagBox.Parent = frame
	local flagInner = Instance.new("Frame")
	flagInner.BackgroundTransparency = 1
	flagInner.Size = UDim2.new(1, -24, 1, -24)
	flagInner.Position = UDim2.fromOffset(12, 12)
	flagInner.Parent = flagBox
	local caption = Kit.panel(frame, "panelParchment", UDim2.fromOffset(250, 78), UDim2.fromOffset(20, 332))
	local captionText = Kit.label(caption, "", Kit.SMALL, Kit.INK)
	captionText.Size = UDim2.new(1, -20, 1, -12)
	captionText.Position = UDim2.fromOffset(10, 6)

	-- Right: tabs and the two pages.
	local setTab: (string) -> () = function(_n: string) end
	local pages: { [string]: Frame } = {}
	for _, name in { "uniform", "flag" } do
		local p = Instance.new("Frame")
		p.BackgroundTransparency = 1
		p.Size = UDim2.fromOffset(414, 238)
		p.Position = UDim2.fromOffset(286, 110)
		p.Visible = name == tab
		p.Parent = frame
		pages[name] = p
	end
	-- A row that scrolls sideways (gui-systems.md ScrollingFrame): the coats, hats or kit, and the dye
	-- slots, so twelve hats never squeeze into one row.
	local function strip(y: number, h: number): ScrollingFrame
		local sf = Instance.new("ScrollingFrame")
		sf.BackgroundTransparency = 1
		sf.BorderSizePixel = 0
		sf.Size = UDim2.fromOffset(414, h)
		sf.Position = UDim2.fromOffset(0, y)
		sf.ScrollingDirection = Enum.ScrollingDirection.X
		sf.AutomaticCanvasSize = Enum.AutomaticSize.X
		sf.CanvasSize = UDim2.new()
		sf.ScrollBarThickness = 5
		sf.ScrollBarImageColor3 = Kit.BRASS
		sf.VerticalScrollBarInset = Enum.ScrollBarInset.None
		sf.Parent = pages.uniform
		local list = Instance.new("UIListLayout")
		list.FillDirection = Enum.FillDirection.Horizontal
		list.Padding = UDim.new(0, 6)
		list.SortOrder = Enum.SortOrder.LayoutOrder
		list.VerticalAlignment = Enum.VerticalAlignment.Top
		list.Parent = sf
		return sf
	end
	local groupRow = Instance.new("Frame")
	groupRow.BackgroundTransparency = 1
	groupRow.Size = UDim2.fromOffset(414, 34)
	groupRow.Parent = pages.uniform
	local hatRow = strip(40, 50) -- (40 tall chips and the scroll bar under them)
	local slotRow = strip(94, 44)
	local grid = Instance.new("Frame")
	grid.BackgroundTransparency = 1
	grid.Size = UDim2.fromOffset(414, 100)
	grid.Position = UDim2.fromOffset(0, 140)
	grid.Parent = pages.uniform
	local patternRow = Instance.new("Frame")
	patternRow.BackgroundTransparency = 1
	patternRow.Size = UDim2.fromOffset(414, 42)
	patternRow.Parent = pages.flag
	local emblemRow = Instance.new("Frame")
	emblemRow.BackgroundTransparency = 1
	emblemRow.Size = UDim2.fromOffset(414, 40)
	emblemRow.Position = UDim2.fromOffset(0, 48)
	emblemRow.Parent = pages.flag
	local flagSlotRow = Instance.new("Frame")
	flagSlotRow.BackgroundTransparency = 1
	flagSlotRow.Size = UDim2.fromOffset(414, 36)
	flagSlotRow.Position = UDim2.fromOffset(0, 94)
	flagSlotRow.Parent = pages.flag
	local flagGrid = Instance.new("Frame")
	flagGrid.BackgroundTransparency = 1
	flagGrid.Size = UDim2.fromOffset(414, 104)
	flagGrid.Position = UDim2.fromOffset(0, 134)
	flagGrid.Parent = pages.flag

	local undo = Kit.button(frame, "Undo", "navy", UDim2.fromOffset(86, Kit.BUTTON_H), UDim2.fromOffset(286, 356))
	local randomise =
		Kit.button(frame, "Randomise", "navy", UDim2.fromOffset(130, Kit.BUTTON_H), UDim2.fromOffset(378, 356))
	local action = Kit.button(frame, "Save", "red", UDim2.fromOffset(186, Kit.BUTTON_H), UDim2.fromOffset(514, 356))

	-- The preview soldier.
	local rig: SoldierFactory.Rig? = nil
	local home: Instance? = nil -- where the pooled rig lived (it goes back there)
	local spin: RBXScriptConnection? = nil
	local angle = 0
	-- In camp the panel is only as wide as its controls (regiment-pc.jpg): the left column goes (your
	-- men are the preview), the unit picker sits in a row above the tabs, and the "Trying on" note
	-- stands low at the left of the screen beside your soldier. layout(true) / layout(false).
	local CUT, DOWN = 266, 50
	local placed: { [GuiObject]: UDim2 } = {}
	local homeSize = frame.Size
	local function layout(inCamp: boolean)
		if inCamp then
			for _, c in frame:GetChildren() do
				if c:IsA("GuiObject") and c.Position.X.Scale == 0 and c.Position.X.Offset >= 280 then
					placed[c] = c.Position
					c.Position = c.Position + UDim2.fromOffset(-CUT, DOWN)
				end
			end
			placed[caption] = caption.Position
			caption.Position = UDim2.new(0, -270, 1, -96)
			placed[frame] = frame.Position
			frame.Size = UDim2.fromOffset(homeSize.X.Offset - CUT, homeSize.Y.Offset + DOWN)
			frame.Position = UDim2.fromOffset(CUT, -DOWN)
		else
			for c, at in placed do
				c.Position = at
			end
			table.clear(placed)
			frame.Size = homeSize
		end
	end
	-- In camp the designer stands at the right and your own two men by your tent wear the look
	-- being tried, large at the left (regiment-pc.jpg); the camera goes back on close.
	local camp = false
	local savedCam: { cf: CFrame, kind: Enum.CameraType }? = nil
	local okPeople, CampPeople = pcall(require, script.Parent.Parent.Parent.Controllers.CampPeople)
	local function tryOn()
		if camp and okPeople then
			(CampPeople :: any).preview(working, unit)
		end
	end
	local function dressPreview()
		tryOn()
		if camp or not open or tab ~= "uniform" then
			return
		end
		if rig == nil then
			local r = SoldierFactory.acquire()
			home = r.model.Parent
			rig = r
		end
		local r = rig :: SoldierFactory.Rig
		local custom = SoldierFactory.custom(working, unit)
		SoldierFactory.dress(r, SoldierFactory.sideLook(1), 1, false, 1, unit ~= "Cavalry", unit == "Light", custom)
		r.model.Parent = world
		r.model:PivotTo(CFrame.new(0, 0, 0))
		local cf, size = r.model:GetBoundingBox()
		local centre = cf.Position
		local dist = math.max(size.Y, 4) * 2.2
		camera.CFrame = CFrame.lookAt(centre + Vector3.new(0, size.Y * 0.08, -dist), centre)
	end
	local function releasePreview()
		if spin then
			spin:Disconnect()
			spin = nil
		end
		local r = rig
		if r then
			r.model.Parent = home
			SoldierFactory.release(r)
			rig = nil
		end
	end
	local function startSpin()
		if spin then
			return
		end
		spin = RunService.RenderStepped:Connect(function(dt: number)
			local r = rig
			if r and r.model.Parent == world then
				angle += dt * 0.6
				r.root.CFrame = CFrame.new(r.root.Position) * CFrame.Angles(0, angle, 0)
			end
		end)
	end

	-- The first piece of the working look the player doesn't own (it is on, with its price).
	local function firstMissing(): any?
		for _, id in LookRules.missing(working, LobbyState.owned() :: any) do
			local item = Catalog.get(id)
			if item then
				return item
			end
		end
		return nil
	end

	local refresh: () -> () = function() end

	local function change(fn: () -> ())
		table.insert(history, copy(working))
		if #history > 30 then
			table.remove(history, 1)
		end
		fn()
		refresh()
		dressPreview()
	end

	local function swatch(
		parent: Instance,
		n: number,
		x: number,
		y: number,
		w: number,
		h: number,
		chosen: boolean,
		onTap: () -> ()
	)
		local b = Instance.new("TextButton")
		b.Text = ""
		b.AutoButtonColor = true
		b.Size = UDim2.fromOffset(w, h)
		b.Position = UDim2.fromOffset(x, y)
		b.BackgroundColor3 = rgb(n)
		b.BorderSizePixel = 0
		Kit.corner(b, 4)
		Kit.stroke(b, if chosen then Kit.GOLD_ICON else Color3.fromRGB(20, 20, 24), if chosen then 3 else 1)
		b.Parent = parent
		if not LobbyState.owns(Palette.itemId(n)) then
			Kit.lock(b, 18)
		end
		b.Activated:Connect(function()
			onTap()
		end)
	end

	local function dyeGrid(parent: Frame, chosen: number?, cellH: number, onPick: (number) -> ())
		Kit.clear(parent)
		local w, gap = 48, 4
		for n = 1, Palette.COUNT do
			local col = (n - 1) % 8
			local row = math.floor((n - 1) / 8)
			swatch(parent, n, col * (w + gap) + 1, row * (cellH + gap) + 1, w, cellH, n == chosen, function()
				onPick(n)
			end)
		end
	end

	local function chip(
		parent: Instance,
		text: string,
		x: number,
		w: number,
		h: number,
		chosen: boolean,
		locked: boolean,
		onTap: () -> ()
	): TextButton
		local b =
			Kit.button(parent, text, if chosen then "red" else "navy", UDim2.fromOffset(w, h), UDim2.fromOffset(x, 0))
		if locked then
			Kit.lock(b, 16, true)
		end
		b.Activated:Connect(function()
			onTap()
		end)
		return b
	end

	local function usedFlagSlots(): { string }
		local pattern = Catalog.get(working.flag.pattern)
		local n = if pattern and pattern.colours then pattern.colours else 1
		local out = { "field" }
		if n >= 2 then
			table.insert(out, "second")
		end
		if n >= 3 then
			table.insert(out, "third")
		end
		if working.flag.emblem ~= "emb_none" then
			table.insert(out, "emblem")
		end
		return out
	end

	local function flagColour(name: string): number
		if name == "emblem" then
			return working.flag.emblemColour
		end
		local i = if name == "field" then 1 elseif name == "second" then 2 else 3
		return working.flag.colours[i]
	end

	refresh = function()
		local view = LobbyState.view()
		local def = Catalog.UNITS[unit]
		-- Units.
		for u, b in unitButtons do
			local d = Catalog.UNITS[u]
			local isOpen = LookRules.unitOpen(LobbyState.owned(), u, LobbyState.allOpen())
			local item = if d.item then Catalog.get(d.item) else nil
			b.Text = if isOpen or item == nil then u else `{u}\n{Kit.comma(item.price)}`
			Kit.skin(b, if u == unit then "red" else "navy")
			local lock = b:FindFirstChild("Lock")
			if not isOpen and lock == nil then
				Kit.lock(b, 16, true)
			elseif isOpen and lock then
				lock:Destroy()
			end
		end
		-- Uniform page.
		local foot = #def.coats > 0
		Kit.clear(groupRow)
		groupRow.Visible = foot
		hatRow.Position = UDim2.fromOffset(0, if foot then 40 else 0)
		if foot then
			for i, g in { "coat", "hat", "kit" } do
				local names = { coat = "Coat", hat = "Hat", kit = "Kit" }
				chip(groupRow, names[g], (i - 1) * 140, 134, 34, group == g, false, function()
					if group ~= g then
						group = g
						hatRow.CanvasPosition = Vector2.zero
						refresh()
					end
				end)
			end
		end
		Kit.clear(hatRow)
		local function fresh()
			local clean = LookRules.clean(working, unit)
			if clean then
				working = clean
			end
			local slots = LookRules.slots(working)
			if table.find(slots, slot) == nil then
				slot = slots[1] or "coat"
			end
		end
		local function itemChip(order: number, id: string, chosen: boolean, onTap: () -> ())
			local item = Catalog.get(id) :: any
			local owned = LobbyState.owns(id)
			local text = if owned then item.name else `{item.name}\n{Kit.comma(item.price)}`
			local b = chip(hatRow, text, 0, 128, 40, chosen, not owned, onTap)
			b.LayoutOrder = order
			local fit = b:FindFirstChildOfClass("UITextSizeConstraint")
			if fit then
				fit.MinTextSize = 8 -- two short lines: the name and its price
			end
		end
		local list: { string } = if not foot or group == "hat"
			then def.hats
			elseif group == "coat" then def.coats
			else def.extras
		for i, id in list do
			if not foot or group == "hat" then
				itemChip(i, id, working.hat == id, function()
					change(function()
						working.hat = id
						fresh()
					end)
				end)
			elseif group == "coat" then
				itemChip(i, id, working.coat == id, function()
					change(function()
						working.coat = id
						fresh()
					end)
				end)
			else
				local worn = table.find(working.extras, id) ~= nil
				itemChip(i, id, worn, function()
					change(function()
						local out = {}
						for _, e in working.extras do
							if e ~= id and not (not worn and Catalog.clash(e, id)) then
								table.insert(out, e) -- (putting on the sash takes the double sash off)
							end
						end
						if not worn then
							table.insert(out, id)
						end
						working.extras = out
						fresh()
					end)
				end)
			end
		end
		Kit.clear(slotRow)
		local slots = LookRules.slots(working)
		if #slots == 0 then
			Kit.clear(grid)
			local note = Kit.label(grid, "Cavalry wear their uniform whole: pick one above.", Kit.TEXT_SIZE, Kit.DIM)
			note.Size = UDim2.fromScale(1, 0.4)
		else
			for i, s in slots do
				local b = chip(slotRow, Catalog.SLOT_NAMES[s] or s, 0, 104, 36, s == slot, false, function()
					slot = s
					refresh()
				end)
				b.LayoutOrder = i
				local fit = b:FindFirstChildOfClass("UITextSizeConstraint")
				if fit then
					fit.MinTextSize = 6 -- "Under sash" fits the chip on a phone
				end
				local pad = b:FindFirstChildOfClass("UIPadding")
				if pad then
					pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 3), UDim.new(0, 3)
				end
				-- The slot's picture from the icon sheet, left of its name (the hat: the regiment's shako).
				local pic = SLOT_ICON[s]
				-- (children sit inside the padding, so the picture reaches back into it)
				if pic and LobbyIcons.put(b, pic, UDim2.fromOffset(20, 20), UDim2.new(0, -21, 0.5, -10)) and pad then
					pad.PaddingLeft = UDim.new(0, 23)
				end
				local dot = Instance.new("Frame")
				-- The slot's colour as a bar under its name (Dec 23 look check: a side strip hid the
				-- first letters on a phone).
				dot.AnchorPoint = Vector2.new(0.5, 1)
				dot.Size = UDim2.new(0.7, 0, 0, 4)
				dot.Position = UDim2.new(0.5, 0, 1, 2)
				dot.BackgroundColor3 = rgb(working.dyes[s] or 1)
				dot.BorderSizePixel = 0
				dot.Parent = b
			end
			dyeGrid(grid, working.dyes[slot], 30, function(n: number)
				change(function()
					working.dyes[slot] = n
				end)
			end)
		end
		-- Flag page.
		Kit.clear(patternRow)
		local patterns = Catalog.ofKind("pattern")
		local pw = math.floor((414 - (#patterns - 1) * 5) / #patterns)
		for i, item in patterns do
			local b = Instance.new("TextButton")
			b.Text = ""
			b.Size = UDim2.fromOffset(pw, 42)
			b.Position = UDim2.fromOffset((i - 1) * (pw + 5), 0)
			b.BackgroundColor3 = Kit.NAVY_DARK
			b.BorderSizePixel = 0
			Kit.stroke(
				b,
				if working.flag.pattern == item.id then Kit.GOLD_ICON else Kit.BRASS,
				if working.flag.pattern == item.id then 3 else 1
			)
			b.Parent = patternRow
			FlagView.draw(b, {
				pattern = item.id,
				colours = working.flag.colours,
				emblem = "emb_none",
				emblemColour = 1,
			})
			if not LobbyState.owns(item.id) then
				Kit.lock(b, 16)
			end
			b.Activated:Connect(function()
				change(function()
					working.flag.pattern = item.id
					local used = usedFlagSlots()
					if table.find(used, flagSlot) == nil then
						flagSlot = "field"
					end
				end)
			end)
		end
		Kit.clear(emblemRow)
		local emblems = Catalog.ofKind("emblem")
		local ew = math.floor((414 - (#emblems - 1) * 5) / #emblems)
		for i, item in emblems do
			chip(
				emblemRow,
				item.name,
				(i - 1) * (ew + 5),
				ew,
				40,
				working.flag.emblem == item.id,
				not LobbyState.owns(item.id),
				function()
					change(function()
						working.flag.emblem = item.id
						if item.id == "emb_none" and flagSlot == "emblem" then
							flagSlot = "field"
						end
					end)
				end
			)
		end
		Kit.clear(flagSlotRow)
		local used = usedFlagSlots()
		local fw = math.floor((414 - (#FLAG_SLOTS - 1) * 5) / #FLAG_SLOTS)
		for i, s in used do
			local b = chip(flagSlotRow, FLAG_SLOT_NAMES[s], (i - 1) * (fw + 5), fw, 36, s == flagSlot, false, function()
				flagSlot = s
				refresh()
			end)
			local dot = Instance.new("Frame")
			dot.Size = UDim2.fromOffset(10, 24)
			dot.Position = UDim2.fromOffset(-4, 2)
			dot.BackgroundColor3 = rgb(flagColour(s))
			dot.BorderSizePixel = 0
			dot.Parent = b
		end
		dyeGrid(flagGrid, flagColour(flagSlot), 22, function(n: number)
			change(function()
				if flagSlot == "emblem" then
					working.flag.emblemColour = n
				else
					local idx = if flagSlot == "field" then 1 elseif flagSlot == "second" then 2 else 3
					working.flag.colours[idx] = n
				end
			end)
		end)
		FlagView.draw(flagInner, working.flag)
		-- Caption and the big button.
		local missing = firstMissing()
		local blocked = FlagRules.blocked(working.flag)
		undo.Visible = #history > 0
		if view == nil then
			captionText.Text = LobbyState.REASONS.loading
			action.Text = "Save"
		elseif not LookRules.unitOpen(LobbyState.owned(), unit, LobbyState.allOpen()) then
			local item = Catalog.get(def.item or "")
			captionText.Text = `{def.name} is locked.`
			action.Text = if item then `Unlock  {Kit.comma(item.price)} gold` else "Locked"
		elseif missing then
			captionText.Text = `Trying on {missing.name}. Not yours yet: {Kit.comma(missing.price)} gold.`
			action.Text = `Buy {missing.name}  {Kit.comma(missing.price)}`
		elseif blocked then
			captionText.Text = "That flag isn't allowed. Change a colour or a piece."
			action.Text = "Save"
		else
			captionText.Text = if same(working, saved)
				then `{def.name}, {def.men} men`
				else `{def.name}, {def.men} men. Not saved yet.`
			action.Text = "Save"
		end
	end

	local function load(u: string)
		unit = u
		local view = LobbyState.view()
		local looks: any = if view and type(view.looks) == "table" then view.looks else {}
		saved = LookRules.clean(looks[u], u) or LookRules.default(u)
		working = copy(saved)
		table.clear(history)
		local slots = LookRules.slots(working)
		slot = slots[1] or "coat"
		flagSlot = "field"
		refresh()
		dressPreview()
	end

	for u, b in unitButtons do
		b.Activated:Connect(function()
			load(u)
			if LookRules.unitOpen(LobbyState.owned(), u, LobbyState.allOpen()) then
				LobbyState.setUnit(u)
			end
		end)
	end
	setTab = Kit.tabs(
		frame,
		{ "uniform", "flag" },
		{ uniform = "Uniform", flag = "Flag" },
		UDim2.fromOffset(414, 42),
		UDim2.fromOffset(286, 62),
		function(name: string)
			tab = name
			setTab(name)
			for n, p in pages do
				p.Visible = n == name
			end
			preview.Visible = name == "uniform"
			flagBox.Visible = name == "flag"
			dressPreview()
		end
	)
	setTab(tab)
	undo.Activated:Connect(function()
		local last = table.remove(history)
		if last then
			working = last
			refresh()
			dressPreview()
		end
	end)
	randomise.Activated:Connect(function()
		change(function()
			working = LookRules.randomise(unit, LobbyState.owned(), function(n: number): number
				return math.random(1, math.max(1, n))
			end)
			slot = LookRules.slots(working)[1] or "coat"
			flagSlot = "field"
		end)
	end)
	action.Activated:Connect(function()
		local def = Catalog.UNITS[unit]
		if not LookRules.unitOpen(LobbyState.owned(), unit, LobbyState.allOpen()) then
			if def.item then
				LobbyState.buy(def.item)
				captionText.Text = "..."
			end
			return
		end
		local missing = firstMissing()
		if missing then
			LobbyState.buy(missing.id) -- the second tap: this is the buy
			captionText.Text = "..."
			return
		end
		if FlagRules.blocked(working.flag) then
			return
		end
		LobbyState.saveLook(unit, working)
		captionText.Text = "Saving..."
	end)
	LobbyState.changed(function(_view: any)
		if open then
			refresh()
		end
	end)
	LobbyState.replied(function(action_: string, ok: boolean, reason: string?, extra: any)
		if not open then
			return
		end
		if action_ == "look" then
			if ok then
				saved = copy(working)
				table.clear(history)
				refresh()
				captionText.Text = "Saved. Your regiment wears it next battle."
			else
				captionText.Text = LobbyState.REASONS[reason or ""] or "Not saved."
			end
		elseif action_ == "buy" then
			local item = Catalog.get(extra)
			if ok then
				refresh()
				if item then
					captionText.Text = `Bought {item.name}.`
				end
			else
				captionText.Text = LobbyState.REASONS[reason or ""] or "Not bought."
			end
		end
	end)

	return {
		show = function(arg: any?)
			open = true
			local view = LobbyState.view()
			local start = if Catalog.isUnit(arg)
				then arg
				elseif view and Catalog.isUnit(view.unit) then view.unit
				else unit
			load(start)
			local frameAt = if okPeople and LobbyState.inCamp() then (CampPeople :: any).frame() else nil
			camp = frameAt ~= nil
			preview.Visible = not camp
			layout(camp)
			if camp then
				panels.aside(true)
				local cam = workspace.CurrentCamera
				savedCam = { cf = cam.CFrame, kind = cam.CameraType }
				cam.CameraType = Enum.CameraType.Scriptable
				cam.CFrame = frameAt :: CFrame
			else
				startSpin()
			end
			dressPreview()
		end,
		hide = function()
			open = false
			releasePreview()
			if camp then
				camp = false
				layout(false)
				if okPeople then
					(CampPeople :: any).preview(nil) -- the saved look back on your men
				end
				local s = savedCam
				local cam = workspace.CurrentCamera
				if s then
					cam.CFrame = s.cf
					cam.CameraType = if s.kind == Enum.CameraType.Scriptable then Enum.CameraType.Custom else s.kind
				end
				savedCam = nil
			end
		end,
	}
end

return DesignerPanel
