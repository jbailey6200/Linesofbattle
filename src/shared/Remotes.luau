--!strict
--[[
	Remotes (bible 6.1): every remote in one place. The server creates them in
	ReplicatedStorage.Remotes at boot (Remotes.setup, called from ReplicationService.init); clients get
	them with Remotes.get, which waits up to 10 s (SE-11: WaitForChild always takes a timeout).
	Only the M1 battle remotes are listed so far; the rest of 6.1 is added with its service.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = {}

export type Name =
	"Snapshot"
	| "BattleEvent"
	| "BattleStart"
	| "FullState"
	| "RequestFullState"
	| "Order"
	| "Ready"
	| "RegimentSize"
	| "RegimentTier"
	| "Spyglass"
	| "RespawnAt"
	| "MyPlace"
	| "UnitTest"
	| "Lobby"

local CLASSES: { { name: Name, class: string } } = {
	{ name = "Snapshot", class = "UnreliableRemoteEvent" }, -- S→all, 10 Hz (6.2)
	{ name = "BattleEvent", class = "RemoteEvent" }, -- S→all, batched per tick
	{ name = "BattleStart", class = "RemoteEvent" }, -- S→all, once per battle; S→one on join
	{ name = "FullState", class = "RemoteEvent" }, -- S→one: a keyframe snapshot
	{ name = "RequestFullState", class = "RemoteEvent" }, -- C→S, 1 per 5 s
	{ name = "Order", class = "RemoteEvent" }, -- C→S, 7-byte buffer (OrderCodec)
	{ name = "Ready", class = "RemoteEvent" }, -- C→S, no payload; Deploy only, 1 per s
	{ name = "RegimentSize", class = "RemoteEvent" }, -- C→S, a size (RegimentSizes); Deploy, alone, 1 per s
	{ name = "RegimentTier", class = "RemoteEvent" }, -- C→S, (side, tier 1-5); Deploy, alone, 3 per s
	{ name = "Spyglass", class = "RemoteEvent" }, -- C→S, a boolean: up to the eye or not (Kit); 5 per s
	{ name = "RespawnAt", class = "RemoteEvent" }, -- C→S, a node id or 0 for a camp (Take and Hold); 5 per s
	{ name = "MyPlace", class = "UnreliableRemoteEvent" }, -- S→one, ~3 Hz: my place in the AI's line (Take and Hold)
	{ name = "UnitTest", class = "RemoteEvent" }, -- C→S, (action, ...): the unit testing ground's panel (UnitTestMode)
	{ name = "Lobby", class = "RemoteEvent" }, -- C→S, (action, arg): the field camp's "play", "leave", "vote" (LobbyService); 3 per 2 s
}

local FOLDER = "Remotes"
local WAIT_SECONDS = 10

-- Server only: creates the folder and every remote. Safe to call more than once.
function Remotes.setup(): Folder
	assert(RunService:IsServer(), "Remotes.setup is server-only")
	local folder = ReplicatedStorage:FindFirstChild(FOLDER) :: Folder?
	if folder == nil then
		local f = Instance.new("Folder")
		f.Name = FOLDER
		f.Parent = ReplicatedStorage
		folder = f
	end
	local root = folder :: Folder
	for _, spec in CLASSES do
		if root:FindFirstChild(spec.name) == nil then
			local remote = Instance.new(spec.class)
			remote.Name = spec.name
			remote.Parent = root
		end
	end
	return root
end

-- Gets a remote by name (the server must have called setup). Errors after 10 s on the client.
function Remotes.get(name: Name): Instance
	local folder = if RunService:IsServer()
		then ReplicatedStorage:FindFirstChild(FOLDER)
		else ReplicatedStorage:WaitForChild(FOLDER, WAIT_SECONDS)
	assert(folder, "Remotes folder missing")
	local remote = if RunService:IsServer()
		then folder:FindFirstChild(name)
		else folder:WaitForChild(name, WAIT_SECONDS)
	assert(remote, `Remote {name} missing`)
	return remote
end

function Remotes.event(name: Name): RemoteEvent
	return Remotes.get(name) :: RemoteEvent
end

function Remotes.unreliable(name: Name): UnreliableRemoteEvent
	return Remotes.get(name) :: UnreliableRemoteEvent
end

return Remotes
