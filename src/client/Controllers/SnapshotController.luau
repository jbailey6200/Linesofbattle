--!strict
--[[
	SnapshotController (bible 4.3, 6.2): receives the battle from the server.
	Keeps the roster from BattleStart, the last 3 snapshots, and every regiment's alive mask (set from
	FullState and keyframes, updated by Death events in between). Snapshots and events for any other
	battle id are ignored. On start it asks for the full state, so a client that joins mid-battle
	catches up.

	M1 task 1.3: rendering (SoldierRenderer) and the 200 ms interpolation come in task 1.4. For
	checks, the latest tick, counts and the battle id are mirrored as attributes on the LocalPlayer.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

ReplicatedStorage:WaitForChild("Shared", 10)
local EventCodec = require(ReplicatedStorage.Shared.Net.EventCodec)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SnapshotCodec = require(ReplicatedStorage.Shared.Net.SnapshotCodec)

local SnapshotController = {}

local KEEP = 3

local info: { [string]: any }? = nil
local history: { SnapshotCodec.Snapshot } = {}
local masks: { [number]: { boolean } } = {}
local stats = { snapshots = 0, rejected = 0, deaths = 0, events = 0 }

function SnapshotController.info(): { [string]: any }?
	return info
end

function SnapshotController.latest(): SnapshotCodec.Snapshot?
	return history[#history]
end

function SnapshotController.history(): { SnapshotCodec.Snapshot }
	return history
end

function SnapshotController.alive(regimentId: number): { boolean }?
	return masks[regimentId]
end

local function mirror(snap: SnapshotCodec.Snapshot?)
	local player = Players.LocalPlayer
	player:SetAttribute("BattleId", if info then info.battleId else -1)
	player:SetAttribute("SnapshotsReceived", stats.snapshots)
	player:SetAttribute("SnapshotsRejected", stats.rejected)
	player:SetAttribute("DeathsReceived", stats.deaths)
	if snap then
		player:SetAttribute("SnapTick", snap.tick)
		local alive = 0
		for _, m in masks do
			for _, a in m do
				if a then
					alive += 1
				end
			end
		end
		player:SetAttribute("AliveSlots", alive)
		local parts = {}
		for _, r in snap.regiments do
			table.insert(parts, string.format("%d:%.2f,%.2f,%d", r.id, r.x, r.z, r.strength))
		end
		player:SetAttribute("SnapSummary", table.concat(parts, " "))
	end
end

local function applyMasks(snap: SnapshotCodec.Snapshot)
	if snap.masks then
		for i, r in snap.regiments do
			masks[r.id] = snap.masks[i]
		end
	end
end

local function onSnapshot(b: buffer, full: boolean)
	if info == nil then
		return
	end
	local snap = SnapshotCodec.decode(b, #info.regiments, full)
	if snap == nil or snap.battleId ~= info.battleId then
		stats.rejected += 1
		return
	end
	stats.snapshots += 1
	applyMasks(snap)
	table.insert(history, snap)
	while #history > KEEP do
		table.remove(history, 1)
	end
	mirror(snap)
end

local function onEvents(b: buffer)
	local batch = EventCodec.decode(b)
	if batch == nil or info == nil or batch.battleId ~= info.battleId then
		return
	end
	stats.events += 1
	for _, rec in batch.records do
		if rec.kind == "Death" then
			local m = masks[rec.regiment]
			if m then
				m[rec.slot] = false
			end
			stats.deaths += 1
		end
	end
end

function SnapshotController.init(_controllers: { [string]: any }) end

function SnapshotController.start()
	Remotes.event("BattleStart").OnClientEvent:Connect(function(payload: { [string]: any })
		if type(payload) ~= "table" or type(payload.regiments) ~= "table" then
			return
		end
		info = payload
		table.clear(history)
		table.clear(masks)
		mirror(nil)
	end)
	Remotes.event("FullState").OnClientEvent:Connect(function(b: buffer)
		onSnapshot(b, true)
	end)
	Remotes.unreliable("Snapshot").OnClientEvent:Connect(function(b: buffer)
		onSnapshot(b, false)
	end)
	Remotes.event("BattleEvent").OnClientEvent:Connect(onEvents)
	Remotes.event("RequestFullState"):FireServer()
end

return SnapshotController
