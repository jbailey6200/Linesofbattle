--!strict
--[[
	RewardPanel (docs/lobby-panels.md "Login reward", docs/pics/lobby/lobby-reward-phone.jpg): the 7 days,
	the days already collected ticked, today's lit, and Collect. The server decides (ClaimReward); this
	only shows its answer. Test builds add "+10,000 gold" and "Next login day" (Studio or TEST_TOOLS).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage.Shared.Config.Catalog)
local Kit = require(script.Parent.Kit)
local LobbyIcons = require(script.Parent.LobbyIcons)
local Lobby = require(ReplicatedStorage.Shared.Config.Economy)
local LobbyState = require(script.Parent.LobbyState)
local Palette = require(ReplicatedStorage.Shared.Config.Palette)

local RewardPanel = {}

function RewardPanel.build(root: Frame, panels: any): any
	local frame = panels.frame(root, "Login reward")
	local cards: { { frame: Frame, mark: Frame, amount: TextLabel, day: TextLabel } } = {}
	local W, GAP = 92, 6
	for day = 1, 7 do
		local spec = Lobby.CALENDAR[day]
		local card = Kit.panel(
			frame,
			"panelParchment",
			UDim2.fromOffset(W, 196),
			UDim2.fromOffset(20 + (day - 1) * (W + GAP), 72)
		)
		local title = Kit.label(card, `Day {day}`, Kit.TEXT_SIZE, Kit.INK, true)
		title.Size = UDim2.new(1, -8, 0, 30)
		title.Position = UDim2.fromOffset(4, 8)
		local mark = Instance.new("Frame")
		mark.Name = "Mark"
		mark.BackgroundTransparency = 1
		mark.Size = UDim2.fromOffset(52, 52)
		mark.Position = UDim2.new(0.5, -26, 0, 52)
		mark.Parent = card
		local words = if spec.gold
			then `{spec.gold}\ngold`
			elseif spec.item == "emblem" then "Flag\nemblem"
			else "Coat\ndye"
		local amount = Kit.label(card, words, Kit.TEXT_SIZE + 2, Kit.INK, true)
		amount.Size = UDim2.new(1, -8, 0, 64)
		amount.Position = UDim2.fromOffset(4, 120)
		cards[day] = { frame = card, mark = mark, amount = amount, day = title }
	end
	local collect = Kit.button(frame, "Collect", "red", UDim2.fromOffset(260, 58), UDim2.new(0.5, -130, 0, 290))
	local status = Kit.label(frame, "", Kit.SMALL, Kit.DIM)
	status.Size = UDim2.new(1, -40, 0, 26)
	status.Position = UDim2.fromOffset(20, 356)
	local tools = Instance.new("Frame")
	tools.BackgroundTransparency = 1
	tools.Size = UDim2.fromOffset(300, 34)
	tools.Position = UDim2.fromOffset(20, 382)
	tools.Visible = false
	tools.Parent = frame
	local addGold = Kit.button(tools, "+10,000 gold", "navy", UDim2.fromOffset(146, 34))
	local nextDay = Kit.button(tools, "Next login day", "navy", UDim2.fromOffset(146, 34), UDim2.fromOffset(154, 0))
	addGold.Activated:Connect(function()
		LobbyState.test("gold")
	end)
	nextDay.Activated:Connect(function()
		LobbyState.test("day")
	end)

	local function icon(day: number, done: boolean)
		local mark = cards[day].mark
		Kit.clear(mark)
		local spec = Lobby.CALENDAR[day]
		local sealed = done and LobbyIcons.put(mark, "claimed") ~= nil -- the icon sheet's green seal
		if sealed then
			return
		elseif done then
			-- A tick from two bars.
			for _, b in { { 0.18, 0.55, 0.36, 0.12, 45 }, { 0.42, 0.42, 0.62, 0.12, -50 } } do
				local f = Instance.new("Frame")
				f.AnchorPoint = Vector2.new(0.5, 0.5)
				f.Position = UDim2.fromScale(b[1] + b[3] / 2, b[2])
				f.Size = UDim2.fromScale(b[3], b[4])
				f.Rotation = b[5]
				f.BackgroundColor3 = Kit.GOOD
				f.BorderSizePixel = 0
				f.Parent = mark
			end
		elseif spec.gold then
			Kit.coin(mark, 48, UDim2.fromOffset(2, 2), (spec.gold :: number) >= 300)
		elseif spec.item == "emblem" then
			local lozenge = Instance.new("Frame") -- a gold lozenge: a flag emblem
			lozenge.AnchorPoint = Vector2.new(0.5, 0.5)
			lozenge.Position = UDim2.fromScale(0.5, 0.5)
			lozenge.Size = UDim2.fromOffset(32, 32)
			lozenge.Rotation = 45
			lozenge.BackgroundColor3 = Kit.GOLD_ICON
			lozenge.BorderSizePixel = 0
			Kit.stroke(lozenge, Kit.INK, 2)
			lozenge.Parent = mark
		else
			local first = Catalog.get(Lobby.REWARD_DYES[1])
			local d = if first and first.dye then Palette.get(first.dye) else nil
			local sw = Instance.new("Frame")
			sw.Size = UDim2.fromOffset(44, 44)
			sw.Position = UDim2.fromOffset(4, 4)
			sw.BackgroundColor3 = if d then Color3.fromRGB(d.rgb[1], d.rgb[2], d.rgb[3]) else Kit.RED
			sw.BorderSizePixel = 0
			Kit.stroke(sw, Kit.INK, 2)
			sw.Parent = mark
		end
	end

	local function refresh()
		local view = LobbyState.view()
		if view == nil then
			status.Text = LobbyState.REASONS.loading
			collect.Visible = false
			return
		end
		local cal = view.calendar
		local lit = if cal.canClaim then cal.next else math.max(1, cal.day)
		for day = 1, 7 do
			-- Ticked: collected in this round of seven (a new round starts unticked).
			local done = if cal.canClaim then (cal.next ~= 1 and day < cal.next) else day <= cal.day
			icon(day, done)
			local card = cards[day].frame
			local stroke = card:FindFirstChild("Lit") :: UIStroke?
			if day == lit and stroke == nil then
				local s = Kit.stroke(card, Kit.GOLD_ICON, 4)
				s.Name = "Lit"
			elseif day ~= lit and stroke then
				stroke:Destroy()
			end
		end
		collect.Visible = cal.canClaim == true
		status.Text = if cal.canClaim then "" else LobbyState.REASONS.claimed
		tools.Visible = view.testTools == true
	end

	collect.Activated:Connect(function()
		collect.Visible = false
		status.Text = "..."
		LobbyState.claim()
	end)
	LobbyState.changed(refresh)
	LobbyState.replied(function(action: string, ok: boolean, reason: string?, extra: any)
		if action ~= "claim" then
			return
		end
		if ok and type(extra) == "table" then
			local item = if extra.item then Catalog.get(extra.item) else nil
			status.Text = if item then `Collected: {item.name}.` else `Collected {Kit.comma(extra.gold or 0)} gold.`
		else
			status.Text = LobbyState.REASONS[reason or ""] or "Not collected."
			refresh()
		end
	end)
	refresh()
	return { show = refresh }
end

return RewardPanel
