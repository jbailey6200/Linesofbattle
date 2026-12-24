--!strict
--[[
	UiSound: the sounds of buttons and panels. UiSound.play("click") and so on; the volume is the
	player's Buttons setting. The clips are in SoundBank (uiClick, ...). An unknown name is silent.
]]

local SoundPlayer = require(script.Parent.SoundPlayer)

local UiSound = {}

export type Name = "click" | "confirm" | "deny" | "coin" | "reward" | "star" | "open" | "close"

local BANK: { [string]: string } = table.freeze({
	click = "uiClick",
	confirm = "uiConfirm",
	deny = "uiDeny",
	coin = "uiCoin", -- gold gained or spent
	reward = "uiReward", -- a daily or battle reward
	star = "uiStar", -- a star or a rank
	open = "uiOpen", -- a panel opens
	close = "uiClose",
})

function UiSound.play(name: Name)
	local sound = BANK[name]
	if sound then
		SoundPlayer.play(sound)
	end
end

return UiSound
