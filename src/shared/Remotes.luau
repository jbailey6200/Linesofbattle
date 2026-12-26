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
	| "ProfileView"
	| "LobbyReply"
	| "ClaimReward"
	| "ShopBuy"
	| "SetLook"
	| "SetUnit"
	| "Armoury"
	| "PackOpened"
	| "PlaceStar"
	| "FetchBoard"
	| "BoardView"
	| "BattlePay"
	| "LobbyTest"
	| "RegimentLook"
	| "Lobby"
	| "SetSetting"
	| "Seen"
	| "Campaign"
	| "SelectRegiment"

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
	-- The camp's panels (docs/lobby-panels.md; docs/remotes.md "Lobby"). Every C→S request is checked
	-- and rate limited on the server (Config/Economy LIMITS); each gets a LobbyReply.
	{ name = "ProfileView", class = "RemoteEvent" }, -- S→one: my gold, owned items, unit, looks, calendar, kills
	{ name = "LobbyReply", class = "RemoteEvent" }, -- S→one: (action, ok, reason, extra) for a request below
	{ name = "ClaimReward", class = "RemoteEvent" }, -- C→S, none: today's login reward
	{ name = "ShopBuy", class = "RemoteEvent" }, -- C→S, item or bundle id: buy with gold (camp only)
	{ name = "SetLook", class = "RemoteEvent" }, -- C→S, (unit type, look table): save a look (camp only)
	{ name = "SetUnit", class = "RemoteEvent" }, -- C→S, unit type: the unit I take to battle
	{ name = "Armoury", class = "RemoteEvent" }, -- C→S, (action, id, tier?): "open" a pack, "combine", "sell", "buy" a weapon (camp only)
	{ name = "PackOpened", class = "RemoteEvent" }, -- S→one: (packId, cards): what came out of my pack
	{ name = "PlaceStar", class = "RemoteEvent" }, -- C→S, (unit type, skill): place an earned star (camp only)
	{ name = "FetchBoard", class = "RemoteEvent" }, -- C→S, none: send me the kills boards
	{ name = "BoardView", class = "RemoteEvent" }, -- S→one: top 10 of this week and all time, my place
	{ name = "BattlePay", class = "RemoteEvent" }, -- S→one: my pay lines and kills after a battle
	{ name = "LobbyTest", class = "RemoteEvent" }, -- C→S, "gold" | "day": test tools (Studio or TEST_TOOLS only)
	{ name = "RegimentLook", class = "RemoteEvent" }, -- S→all, (regimentId, look?, role?, slots?, arms?, armTiers?): a regiment changed hands mid-battle, or came back as another
	{ name = "Lobby", class = "RemoteEvent" }, -- C→S, (action, arg): the field camp's "play", "leave", "vote", "march", "busy" (LobbyService)
	{ name = "SetSetting", class = "RemoteEvent" }, -- C→S, (key, value): save one of Config/Settings (DataService); 5 per 2 s
	{ name = "Seen", class = "RemoteEvent" }, -- C→S, (ids): weapons, finishes and guides I have looked at (DataService, Lobby/Seen); 6 per 3 s
	{ name = "Campaign", class = "RemoteEvent" }, -- C→S, ("start", campaignId, battleId); S→one, ("refused", why) (CampaignService)
	{ name = "SelectRegiment", class = "RemoteEvent" }, -- C→S, (regimentId): with several of his own (a campaign battle), his orders go to this one; again: his officer goes to it (OrderService)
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
