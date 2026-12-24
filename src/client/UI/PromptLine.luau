--!strict
--[[
	PromptLine: the first battles' prompt over the order plates (words from UI/Teach, place from
	BrassLayout.prompt): one line on the navy frame, a star at its left while it teaches. The "Good."
	after a step done is pale green.
]]

local BrassLayout = require(script.Parent.BrassLayout)
local Motion = require(script.Parent.Motion)
local Sheet = require(script.Parent.Sheet)

local PromptLine = {}

local FONT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local CREAM = Color3.fromHex("EFE6D0")
local GOOD = Color3.fromHex("C9DB8E")

export type Handles = { frame: ImageLabel, text: TextLabel, limit: UITextSizeConstraint, words: string, at: string }

function PromptLine.build(parent: Instance): Handles
	local f = Instance.new("ImageLabel")
	f.Name = "Prompt"
	f.BorderSizePixel = 0
	f.Visible = false
	if Sheet.has("buttonNavy") then
		Sheet.slice(f, "buttonNavy", 12)
	else
		f.BackgroundColor3 = Color3.fromHex("1C2433")
	end
	local star = Instance.new("ImageLabel")
	star.Name = "Star"
	star.BackgroundTransparency = 1
	star.AnchorPoint = Vector2.new(0, 0.5)
	star.Position = UDim2.new(0, 12, 0.5, 0)
	star.Size = UDim2.new(0.56, 0, 0.56, 0)
	star.SizeConstraint = Enum.SizeConstraint.RelativeYY
	star.Visible = Sheet.has("star")
	if star.Visible then
		Sheet.cut(star, "star")
	end
	star.Parent = f
	local t = Instance.new("TextLabel")
	t.Name = "Words"
	t.BackgroundTransparency = 1
	t.FontFace = FONT
	t.TextColor3 = CREAM
	t.TextScaled = true
	t.TextWrapped = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MinTextSize = 11
	limit.MaxTextSize = 14
	limit.Parent = t
	t.Parent = f
	f.Parent = parent
	return { frame = f, text = t, limit = limit, words = "", at = "" }
end

-- words "" hides it.
function PromptLine.set(h: Handles, words: string, good: boolean, r: BrassLayout.Rect?)
	local show = words ~= "" and r ~= nil
	if show and r then
		local at = `{r.x}:{r.y}:{r.w}:{r.h}`
		local home = UDim2.fromOffset(math.round(r.x), math.round(r.y))
		if at ~= h.at then
			h.at = at
			h.frame.Size = UDim2.fromOffset(math.round(r.w), math.round(r.h))
			h.frame.Position = home
			local side = math.round(r.h * 0.56) + 18
			h.text.Position = UDim2.fromOffset(side, 4)
			h.text.Size = UDim2.new(1, -side - 14, 1, -8)
			h.limit.MaxTextSize = math.clamp(math.round(r.h * 0.48), 14, 28)
		end
		if words ~= h.words then
			h.text.Text = words
			h.text.TextColor3 = if good then GOOD else CREAM
			Motion.slideIn(h.frame, home, 8)
		end
	end
	h.words = words
	h.frame.Visible = show
end

return PromptLine
