--!strict
--[[
	CampaignMood: the great turns of a campaign battle, as its player sees and hears them (docs/campaigns.md,
	"Music and moments"): the quiet before the first volley, a place lost or taken back, his friends relieved
	in time, the next stage. Music of its own (MusicPlayer.scene), a banner (UI/TurnBanner), a cheer, and a short
	slow beat: the drawing slows down and the view draws in, for him alone.
	CampaignController tells it what happens; step() runs four times a second while he fights, stop() after.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local FirstVolley = require(ReplicatedStorage.Shared.Campaign.FirstVolley)
local Strings = require(ReplicatedStorage.Shared.Strings)
local BattleSound = require(script.Parent.Parent.Sound.BattleSound)
local MusicPlayer = require(script.Parent.Parent.Sound.MusicPlayer)
local SoundPlayer = require(script.Parent.Parent.Sound.SoundPlayer)
local TurnBanner = require(script.Parent.TurnBanner)

local CampaignMood = {}

local L: any = Strings.Campaign
local BEAT = 1.1 -- seconds of the slow beat
local DRAWN_IN = 9 -- degrees the view narrows in it
local THEME = 45 -- seconds the great tunes have, then the battle's own music comes back
local CHEER = 5

local controllers: { [string]: any } = {}
local quiet = FirstVolley.new()
local themeTill: number? = nil
local beatAt = -math.huge
local beating: RBXScriptConnection? = nil

function CampaignMood.init(c: { [string]: any })
	controllers = c
end

local function theme(name: string)
	MusicPlayer.scene(name)
	themeTill = os.clock() + THEME
end

-- Only the view's width changes, and it is given back: the camera goes where the player turns it all the while.
local function beat()
	controllers.SnapshotController.slow(BEAT)
	local camera = Workspace.CurrentCamera
	local long = BEAT * 2
	beatAt = os.clock()
	if beating then
		return
	end
	local lens = camera.FieldOfView
	beating = RunService.RenderStepped:Connect(function()
		local u = (os.clock() - beatAt) / long
		if u >= 1 or controllers.CameraController.filming() or controllers.SpyglassController.isUp() then
			if beating then
				beating:Disconnect()
				beating = nil
			end
			if u >= 1 then
				camera.FieldOfView = lens
			end
			return
		end
		camera.FieldOfView = lens - DRAWN_IN * math.sin(math.pi * u) ^ 2
	end)
end

function CampaignMood.fell(place: string)
	TurnBanner.show(Strings.format(L.BannerFell, { place = place }), "lost")
	beat()
	MusicPlayer.scene("closing")
	themeTill = nil -- (until it is ours again)
end

-- glad: the regiments that cheer.
function CampaignMood.retaken(place: string, glad: { number })
	TurnBanner.show(Strings.format(L.BannerRetaken, { place = place }), "won")
	beat()
	theme("triumph")
	SoundPlayer.play("cheer")
	for _, id in glad do
		controllers.SoldierRenderer.cheer(id, CHEER)
	end
end

function CampaignMood.relieved(name: string, glad: { number })
	TurnBanner.show(Strings.format(L.BannerRelieved, { name = name }), "won")
	beat()
	theme("triumph")
	SoundPlayer.play("cheer")
	for _, id in glad do
		controllers.SoldierRenderer.cheer(id, CHEER)
	end
end

function CampaignMood.stage(goal: string)
	TurnBanner.show(goal, "plain", 5)
end

-- near: studs from his regiments to the nearest enemy.
function CampaignMood.step(near: number?)
	local now = os.clock()
	local what = FirstVolley.step(quiet, now, near, BattleSound.volleys)
	if what == "hush" then
		MusicPlayer.scene("none")
	elseif what == "crash" then
		theme("stand")
	end
	if themeTill and now >= themeTill then
		themeTill = nil
		MusicPlayer.scene(nil)
	end
end

-- The battle is over, or a new one begins.
function CampaignMood.stop()
	if quiet.stage > 0 or themeTill then
		MusicPlayer.scene(nil)
	end
	quiet, themeTill = FirstVolley.new(), nil
	TurnBanner.clear()
end

return CampaignMood
