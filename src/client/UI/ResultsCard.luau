--!strict
--[[
	ResultsCard: the card at the end of a battle, drawn from UI/ResultsModel: who won and why, my
	regiment's share, the pay lines, the experience bar and a star earned with the way to place it.
	It dims the camp behind it, closes on its button, a gamepad's B or after ResultsModel.SECONDS, and
	at once when a new battle takes the player. Nothing is sold on it: with the gold for a weapon pack
	(earned gold, no Robux) and no star to place, a button leads to the shop's packs.
	ResultsCard.draw only builds the parts (also used to draw it outside the game).
]]

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

ReplicatedStorage:WaitForChild("Shared", 10)
local Strings = require(ReplicatedStorage.Shared.Strings)
local UiSound = require(script.Parent.Parent.Sound.UiSound)
local Kit = require(script.Parent.Lobby.Kit)
local LobbyIcons = require(script.Parent.Lobby.LobbyIcons)
local Motion = require(script.Parent.Motion)
local ResultsModel = require(script.Parent.ResultsModel)
local Sheet = require(script.Parent.Sheet)
local Theme = require(script.Parent.Theme)

local ResultsCard = {}

local FAINT = Color3.fromRGB(112, 88, 56)
local RULE = Color3.fromRGB(150, 120, 74)
local WON = Color3.fromRGB(40, 100, 52)
local LOST = Color3.fromRGB(150, 32, 26)
local CLOSE = "ResultsCardClose"

local S: any = (Strings :: any).Results

type Rect = ResultsModel.Rect
export type Parts = {
	frame: Frame,
	close: TextButton,
	place: TextButton?,
	packs: TextButton?,
	fill: Frame?,
	share: number,
}

local gui: ScreenGui? = nil
local hooks: { () -> () } = {}
local turn = 0

local function place(o: GuiObject, r: Rect)
	o.Position = UDim2.fromOffset(r.x, r.y)
	o.Size = UDim2.fromOffset(r.w, r.h)
end

local function words(
	parent: Instance,
	text: string,
	r: Rect,
	size: number,
	colour: Color3,
	bold: boolean?,
	side: ("Left" | "Right" | "Center")?
): TextLabel
	local l = Kit.label(parent, text, size, colour, bold)
	place(l, r)
	l.TextXAlignment = (Enum.TextXAlignment :: any)[side or "Left"]
	return l
end

local function rule(parent: Instance, r: Rect, strong: boolean?)
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = if strong then FAINT else RULE
	f.BackgroundTransparency = if strong then 0.2 else 0.55
	place(f, { x = r.x, y = r.y + r.h - 1, w = r.w, h = 1 })
	f.Parent = parent
end

-- One line: a name on the left, its number on the right.
local function line(parent: Instance, r: Rect, name: string, value: string, bold: boolean?)
	words(parent, name, { x = r.x, y = r.y, w = r.w - 74, h = r.h }, 16, Kit.INK, bold)
	words(parent, value, { x = r.x + r.w - 70, y = r.y, w = 70, h = r.h }, 17, Kit.INK, true, "Right")
end

function ResultsCard.draw(parent: Instance, v: ResultsModel.View): Parts
	local l = ResultsModel.layout(v)
	local frame = Kit.panel(parent, "panelParchment", UDim2.fromOffset(ResultsModel.W, ResultsModel.H))
	frame.Name = "Results"
	-- The title on the clock's wooden plate, over the frame's top edge.
	if Sheet.has("clock") then
		local plate = Instance.new("ImageLabel")
		plate.Name = "Plate"
		plate.BackgroundTransparency = 1
		Sheet.cut(plate, "clock")
		place(plate, { x = l.title.x + 40, y = l.title.y - 24, w = l.title.w - 80, h = l.title.h + 24 })
		plate.Parent = frame
	end
	local heading = { x = l.title.x + 60, y = l.title.y - 18, w = l.title.w - 120, h = l.title.h + 10 }
	words(frame, v.title, heading, 32, if Sheet.has("clock") then Kit.TEXT else Kit.INK, true, "Center")
	local tone = if v.won == true then WON elseif v.won == false then LOST else Kit.INK
	words(frame, v.reason, l.reason, 18, tone, true)
	words(frame, v.mode, l.mode, 15, FAINT, false, "Right")
	words(frame, v.unit, l.leftHead, 15, FAINT, true)
	rule(frame, l.leftHead, true)
	for i, r in v.rows do
		line(frame, l.rows[i], r.name, r.value)
		rule(frame, l.rows[i])
	end
	words(frame, S.Earned, l.rightHead, 15, FAINT, true)
	rule(frame, l.rightHead, true)
	for i, p in v.pay do
		line(frame, l.pay[i], p.name, p.value)
	end
	if v.noPay then
		local r = l.pay[1]
		words(frame, S.NoPay, { x = r.x, y = r.y, w = r.w, h = 48 }, 16, Kit.INK)
	elseif v.total then
		local t = l.total
		rule(frame, { x = t.x, y = t.y - 1, w = t.w, h = 1 }, true)
		Kit.coin(frame, 24, UDim2.fromOffset(t.x, t.y + 3))
		words(frame, S.Total, { x = t.x + 32, y = t.y, w = t.w - 130, h = t.h }, 19, Kit.INK, true)
		words(frame, v.total, { x = t.x + t.w - 94, y = t.y, w = 94, h = t.h }, 22, Kit.INK, true, "Right")
	end
	local fill: Frame? = nil
	local share = 0
	if v.xp then
		local n = l.xpName
		words(
			frame,
			Strings.format(S.Xp, { unit = v.unit }),
			{ x = n.x, y = n.y, w = n.w - 70, h = n.h },
			16,
			Kit.INK,
			true
		)
		words(frame, v.xp.gain, { x = n.x + n.w - 66, y = n.y, w = 66, h = n.h }, 17, Kit.INK, true, "Right")
		local back = Instance.new("Frame")
		back.Name = "Bar"
		back.BorderSizePixel = 0
		back.BackgroundColor3 = Kit.NAVY_DARK
		place(back, l.xpBar)
		Kit.stroke(back, FAINT, 1)
		back.Parent = frame
		local f = Instance.new("Frame")
		f.Name = "Fill"
		f.BorderSizePixel = 0
		f.BackgroundColor3 = Kit.GOLD_ICON
		f.Size = UDim2.fromScale(v.xp.share, 1)
		f.Parent = back
		fill, share = f, v.xp.share
		words(frame, v.xp.note, l.xpNote, 14, FAINT)
	end
	if l.star then
		local r = l.star
		if Sheet.has("star") then
			local pic = Instance.new("ImageLabel")
			pic.Name = "Star"
			pic.BackgroundTransparency = 1
			Sheet.cut(pic, "star")
			pic.ImageColor3 = Color3.fromRGB(255, 226, 150)
			place(pic, { x = r.x - 4, y = r.y - 2, w = r.h + 4, h = r.h + 4 })
			pic.Parent = frame
		else
			LobbyIcons.put(frame, "claimed", UDim2.fromOffset(r.h, r.h), UDim2.fromOffset(r.x, r.y))
		end
		words(frame, v.starWords, { x = r.x + 40, y = r.y, w = r.w - 40, h = r.h }, 20, LOST, true)
	end
	local packs: TextButton? = nil
	if l.packs then
		packs = Kit.button(frame, S.Packs, "red", UDim2.new());
		(packs :: TextButton).Name = "Packs"
		place(packs :: TextButton, l.packs)
	end
	local placeStar: TextButton? = nil
	if l.place then
		placeStar = Kit.button(frame, S.PlaceStar, "red", UDim2.new())
		place(placeStar :: TextButton, l.place);
		(placeStar :: TextButton):SetAttribute("First", true)
	end
	local close = Kit.button(frame, S.ToCamp, if placeStar or packs then "navy" else "red", UDim2.new())
	close.Name = "ToCamp"
	place(close, l.close)
	return { frame = frame, close = close, place = placeStar, packs = packs, fill = fill, share = share }
end

function ResultsCard.isOpen(): boolean
	return gui ~= nil
end

function ResultsCard.onChanged(fn: () -> ())
	table.insert(hooks, fn)
end

local function changed()
	for _, fn in hooks do
		task.spawn(fn)
	end
end

function ResultsCard.close()
	local g = gui
	if g == nil then
		return
	end
	gui = nil
	turn += 1
	ContextActionService:UnbindAction(CLOSE)
	GuiService.SelectedObject = nil
	g:Destroy()
	UiSound.play("close")
	changed()
end

-- onPlace: to the Regiment window (the star). onPacks: to the shop's packs.
function ResultsCard.show(playerGui: Instance, v: ResultsModel.View, onPlace: () -> (), onPacks: () -> ())
	ResultsCard.close()
	local g = Instance.new("ScreenGui")
	g.Name = "BattleResults"
	g.ResetOnSpawn = false
	g.IgnoreGuiInset = true
	g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	g.DisplayOrder = Theme.DisplayOrder.Modal - 5
	local dim = Instance.new("TextButton") -- swallows taps on the camp behind
	dim.Name = "Dim"
	dim.Text = ""
	dim.AutoButtonColor = false
	dim.Selectable = false
	dim.Size = UDim2.fromScale(1, 1)
	dim.BorderSizePixel = 0
	dim.BackgroundColor3 = Color3.new(0, 0, 0)
	dim.BackgroundTransparency = 1
	dim.Parent = g
	Motion.to(dim, Motion.IN, { BackgroundTransparency = 0.5 })
	-- The card, inside the safe area.
	local holder = Instance.new("Frame")
	holder.Name = "Holder"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(ResultsModel.W, ResultsModel.H)
	local scale = Instance.new("UIScale")
	scale.Parent = holder
	holder.Parent = g
	local function fit()
		local size = g.AbsoluteSize
		scale.Scale =
			math.clamp(math.min((size.X - 24) / ResultsModel.W, (size.Y - 34) / (ResultsModel.H + 8)), 0.5, 1.7)
	end
	g:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	local parts = ResultsCard.draw(holder, v)
	g.Parent = playerGui
	gui = g
	fit()
	Motion.slideIn(holder, UDim2.new(0.5, 0, 0.5, 6), 20)
	if parts.fill then
		parts.fill.Size = UDim2.fromScale(0, 1)
		task.delay(Motion.IN, function()
			Motion.to(parts.fill :: Frame, Motion.BAR, { Size = UDim2.fromScale(parts.share, 1) })
		end)
	end
	parts.close.Activated:Connect(ResultsCard.close)
	local function leads(button: TextButton?, go: () -> ())
		if button then
			button.Activated:Connect(function()
				ResultsCard.close()
				go()
			end)
		end
	end
	leads(parts.place, onPlace)
	leads(parts.packs, onPacks)
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = parts.place or parts.packs or parts.close
	end
	ContextActionService:BindActionAtPriority(
		CLOSE,
		function(_name: string, state: Enum.UserInputState): Enum.ContextActionResult
			if state == Enum.UserInputState.Begin then
				ResultsCard.close()
			end
			return Enum.ContextActionResult.Sink
		end,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.KeyCode.ButtonB
	)
	UiSound.play(if v.promoted then "rank" elseif v.stars > 0 then "star" elseif v.total then "coin" else "open")
	-- The seconds left on its button, then it closes by itself.
	turn += 1
	local mine = turn
	task.spawn(function()
		for left = ResultsModel.SECONDS, 1, -1 do
			parts.close.Text = Strings.format(S.Closes, { n = left })
			task.wait(1)
			if turn ~= mine then
				return
			end
		end
		ResultsCard.close()
	end)
	changed()
end

return ResultsCard
