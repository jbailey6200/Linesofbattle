--!strict
--[[
	Motion: the few short moves of the panels and cards (0.15 to 0.25 s). slideIn: a panel comes up a
	little to its place. fill: a bar grows. fade: one property. Nothing waits for them: a panel can be
	used, moved or closed at once.
]]

local TweenService = game:GetService("TweenService")

local Motion = {}

Motion.IN = 0.18
Motion.BAR = 0.25

function Motion.to(o: Instance, seconds: number, goal: { [string]: any })
	TweenService:Create(o, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal):Play()
end

-- o ends at `at`, coming from `px` pixels below it.
function Motion.slideIn(o: GuiObject, at: UDim2, px: number)
	o.Position = at + UDim2.fromOffset(0, px)
	Motion.to(o, Motion.IN, { Position = at })
end

return Motion
