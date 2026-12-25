--!strict
--[[
	UiSound: the sounds of buttons and panels. UiSound.play("click") and so on; the volume is the
	player's Buttons setting. The clips are in SoundBank (uiClick, ...). An unknown name is silent.
	Every button clicks by itself (watch): one that plays a sound of its own when pressed keeps only
	that one. A full-screen button (a panel's backdrop) and Roblox's own touch controls don't click.
]]

local SoundPlayer = require(script.Parent.SoundPlayer)

local UiSound = {}

export type Name =
	"click"
	| "confirm"
	| "deny"
	| "coin"
	| "reward"
	| "star"
	| "open"
	| "close"
	| "rank"
	| "crate"
	| "note"
	| "order"

local BANK: { [string]: string } = {
	click = "uiClick",
	confirm = "uiConfirm",
	deny = "uiDeny",
	coin = "uiCoin", -- gold gained or spent
	reward = "uiReward", -- a daily or battle reward
	star = "uiStar", -- a star or a rank
	open = "uiOpen", -- a panel opens
	close = "uiClose",
	rank = "uiRank", -- a promotion
	crate = "uiCrate", -- a pack is opened
	note = "uiNote", -- a short message comes up
	order = "uiOrder", -- a small order given in battle
}

local playedAt = -math.huge

function UiSound.play(name: Name)
	playedAt = os.clock()
	local sound = BANK[name]
	if sound then
		SoundPlayer.play(sound)
	end
end

local JUST = 0.05 -- seconds

-- Plays it only if nothing else of these is heard for the same press.
function UiSound.otherwise(name: Name)
	local from = os.clock()
	task.defer(function()
		if playedAt < from - JUST then
			UiSound.play(name)
		end
	end)
end

local function hears(b: GuiButton)
	b.Activated:Connect(function()
		local camera = workspace.CurrentCamera
		local screen = if camera then camera.ViewportSize else Vector2.new(math.huge, math.huge)
		if b.AbsoluteSize.X < screen.X * 0.9 or b.AbsoluteSize.Y < screen.Y * 0.9 then
			UiSound.otherwise("click")
		end
	end)
end

-- Every button under `gui` (PlayerGui), now and later.
function UiSound.watch(gui: Instance)
	local function look(d: Instance)
		if d:IsA("GuiButton") and d:FindFirstAncestor("TouchGui") == nil then
			hears(d)
		end
	end
	gui.DescendantAdded:Connect(look)
	for _, d in gui:GetDescendants() do
		look(d)
	end
end

return UiSound
