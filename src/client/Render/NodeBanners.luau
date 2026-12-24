--!strict
--[[
	NodeBanners: the cloth on each node's flagpole in Take and Hold (docs/take-and-hold.md).
	One banner a node, STRIPS thin parts wide, so it can wave. It takes the colour of the side whose
	banner is on the pole and glides up and down between the server's updates. Banners far from the
	camera hang still in the wind; only their height follows. With the player's SideColors setting on, the
	red side's cloth is orange. BattleSound hears each flag move.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local BuildingKit = require(ReplicatedStorage.Shared.Maps.BuildingKit)
local Current = require(ReplicatedStorage.Shared.Maps.Current)
local BattleSound = require(script.Parent.Parent.Sound.BattleSound)
local SoundPlayer = require(script.Parent.Parent.Sound.SoundPlayer)

local NodeBanners = {}

local STRIPS = 6
local WIDE, HIGH = 12, 8 -- studs
local THICK = 0.12
local WAVE = 0.8 -- studs the free end swings
local STILL = 500 -- studs from the camera past which it doesn't wave
local COLORS = { Color3.fromHex("A3211B"), Color3.fromHex("24449C") }
local ORANGE = Color3.fromHex("E07A1F") -- instead of red (the SideColors setting)

type Banner = {
	parts: { BasePart },
	x: number,
	z: number,
	ground: number,
	side: number,
	color: Color3?,
	up: number,
	still: boolean,
}
local banners: { [number]: Banner } = {}
local folder: Folder? = nil
local orange = false -- the player's SideColors setting

-- The map's cloths, one a node; called again when the map changes.
function NodeBanners.build()
	if folder then
		folder:Destroy()
		table.clear(banners)
	else
		local function follow()
			orange = SoundPlayer.setting("SideColors") == true
		end
		Players.LocalPlayer:GetAttributeChangedSignal("SettingSideColors"):Connect(follow)
		follow()
	end
	local f = Instance.new("Folder")
	f.Name = "NodeBanners"
	for _, n in Current.NODES do
		local parts: { BasePart } = {}
		for k = 1, STRIPS do
			local p = Instance.new("Part")
			p.Name = `Banner{n.id}_{k}`
			p.Anchored = true
			p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
			p.Material = Enum.Material.Fabric
			p.Size = Vector3.new(WIDE / STRIPS + 0.1, HIGH, THICK)
			p.Transparency = 1
			p.Parent = f
			parts[k] = p
		end
		banners[n.id] =
			{ parts = parts, x = n.x, z = n.z, ground = Current.height(n.x, n.z), side = 0, up = -1, still = false }
	end
	f.Parent = Workspace
	folder = f
end

-- Every frame: whose cloth hangs at node `id` and how high (0..1).
function NodeBanners.set(id: number, side: number, up: number, now: number, eye: Vector3)
	local b = banners[id]
	if b == nil then
		return
	end
	BattleSound.flag(id, side, up, Vector3.new(b.x, b.ground + BuildingKit.BANNER_LOW, b.z))
	local color = if side == 1 and orange then ORANGE else COLORS[side]
	if side ~= b.side or color ~= b.color then
		b.side, b.color = side, color
		for _, p in b.parts do
			p.Transparency = if side == 0 then 1 else 0
			if color then
				p.Color = color
			end
		end
	end
	if side == 0 then
		return
	end
	local still = (b.x - eye.X) ^ 2 + (b.z - eye.Z) ^ 2 > STILL * STILL
	if still and b.still and math.abs(up - b.up) < 0.001 then
		return
	end
	b.still, b.up = still, up
	local y = b.ground + BuildingKit.BANNER_LOW + (BuildingKit.BANNER_HIGH - BuildingKit.BANNER_LOW) * up
	local step = WIDE / STRIPS
	local cframes: { CFrame } = {}
	-- The cloth runs from the pole along +x; the swing grows toward the free end.
	local function swing(k: number): number
		return math.sin(now * 3.2 - k * 0.95 + id) * WAVE * k / STRIPS
	end
	local before = 0
	for k = 1, STRIPS do
		local after = swing(k)
		local turn = math.atan2(after - before, step)
		cframes[k] = CFrame.new(b.x + 0.35 + (k - 0.5) * step, y, b.z + (before + after) / 2)
			* CFrame.Angles(0, -turn, 0)
		before = after
	end
	Workspace:BulkMoveTo(b.parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

return NodeBanners
