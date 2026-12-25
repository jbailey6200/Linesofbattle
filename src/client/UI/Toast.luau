--!strict
--[[
	Toast: one short message on parchment, low in the middle of the screen, for a few seconds: why a
	request was refused, when no open panel says it. A new one takes the last one's place.
	`at` is how far down the screen its foot is (0 to 1), for a caller whose own words are down there.
]]

local Players = game:GetService("Players")

local Kit = require(script.Parent.Lobby.Kit)
local Motion = require(script.Parent.Motion)
local Theme = require(script.Parent.Theme)
local UiSound = require(script.Parent.Parent.Sound.UiSound)

local Toast = {}

local W, H = 420, 56
local gui: ScreenGui? = nil
local turn = 0

function Toast.draw(parent: Instance, words: string): Frame
	local note = Kit.panel(parent, "panelParchment", UDim2.fromOffset(W, H))
	note.Name = "Note"
	local text = Kit.label(note, words, Kit.SMALL, Kit.INK, true)
	text.Size = UDim2.new(1, -32, 1, -14)
	text.Position = UDim2.fromOffset(16, 7)
	return note
end

function Toast.show(words: string, seconds: number?, at: number?)
	UiSound.otherwise("note")
	turn += 1
	local mine = turn
	if gui then
		gui:Destroy()
	end
	local g = Instance.new("ScreenGui")
	g.Name = "Toast"
	g.ResetOnSpawn = false
	g.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	g.DisplayOrder = Theme.DisplayOrder.Modal + 5
	local note = Toast.draw(g, words)
	note.AnchorPoint = Vector2.new(0.5, 1)
	local scale = Instance.new("UIScale")
	scale.Parent = note
	g.Parent = Players.LocalPlayer:WaitForChild("PlayerGui", 10)
	gui = g
	scale.Scale = math.clamp(g.AbsoluteSize.Y / 600, 0.85, 1.6)
	Motion.slideIn(note, UDim2.fromScale(0.5, at or 0.78), 14)
	task.delay(seconds or 4, function()
		if turn == mine and gui == g then
			gui = nil
			g:Destroy()
		end
	end)
end

return Toast
