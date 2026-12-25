--!strict
--[[
	ReplicationService (bible 6.1, 6.2): sends the battle to clients.
	- Snapshot (unreliable, 10 Hz): SnapshotCodec buffer, alive masks on every 20th tick.
	- BattleEvent (reliable, per tick when anything happened): deaths, volleys, round shot, morale
	  states, formation changes and exact tickets (EventCodec).
	- BattleStart: battle id, start time (GetServerTimeNow), map origin and the regiment roster; sent
	  to everyone when a battle starts and to a player who asks.
	- FullState: a snapshot with every alive mask, for a player who joins or asks (RequestFullState,
	  at most once per 5 s per player).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local EventCodec = require(ReplicatedStorage.Shared.Net.EventCodec)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SnapshotBuilder = require(ReplicatedStorage.Shared.Net.SnapshotBuilder)
local SnapshotCodec = require(ReplicatedStorage.Shared.Net.SnapshotCodec)

local ReplicationService = {}

-- Until maps carry their own origin (10.5): positions are sent from this corner (±1,600 studs).
local ORIGIN_X, ORIGIN_Z = -1600, -1600
local FULL_STATE_COOLDOWN = 5

local current: any = nil
local currentId = 0
local startInfo: { [string]: any }? = nil
local lastFullState: { [Player]: number } = {}
local wholeNext = false -- a regiment came back or was rebuilt: the next tick goes out with every man alive
local owners: { { regiment: number, userId: number } } = {}
-- ShopService: a player's saved look for a unit type (nil: the side's default dress).
local lookProvider: ((userId: number, unit: string) -> any?)? = nil

local function options(full: boolean?): SnapshotBuilder.Options
	return { battleId = currentId, originX = ORIGIN_X, originZ = ORIGIN_Z, full = full }
end

-- Each player-commanded regiment's look (docs/lobby-panels.md: "the look shows in battle on every man,
-- for every player"): roster entry .look, from the owner's saved look for that unit type.
-- What each regiment's look was last sent as (JSON), so a change of hands re-dresses it on every client.
local sentLooks: { [number]: string } = {}
local function lookKey(look: any): string
	return if look == nil then "" else game:GetService("HttpService"):JSONEncode(look)
end

local function addLooks(roster: { any })
	for _, entry in roster do
		entry.look = nil
		local provide = lookProvider
		if provide then
			for _, o in owners do
				if o.regiment == entry.id then
					entry.look = provide(o.userId, entry.role or "Line")
				end
			end
		end
	end
end

function ReplicationService.setLookProvider(fn: (userId: number, unit: string) -> any?)
	lookProvider = fn
end

local function sendFullState(player: Player)
	if current == nil or startInfo == nil then
		return
	end
	Remotes.event("BattleStart"):FireClient(player, startInfo)
	local snap = SnapshotBuilder.snapshot(current, options(true))
	Remotes.event("FullState"):FireClient(player, SnapshotCodec.encode(snap))
end

-- Called by BattleService when a battle begins (at Deploy).
function ReplicationService.battleStarted(state: any, battleId: number)
	current = state
	currentId = battleId
	local roster = {}
	for _, r in state.regiments do
		table.insert(roster, {
			id = r.id,
			side = r.side,
			role = r.role,
			slots = #r.alive,
			x = r.x,
			z = r.z,
			arms = r.arms,
			armTiers = r.armTiers,
		})
	end
	addLooks(roster)
	table.clear(sentLooks)
	for _, entry in roster do
		sentLooks[entry.id] = lookKey(entry.look)
	end
	wholeNext = false
	startInfo = {
		battleId = battleId,
		startedAt = Workspace:GetServerTimeNow(),
		originX = ORIGIN_X,
		originZ = ORIGIN_Z,
		regiments = roster,
		owners = owners,
	}
	Remotes.event("BattleStart"):FireAllClients(startInfo)
	-- The opening positions straight away (the next snapshot is up to a tick away).
	local snap = SnapshotBuilder.snapshot(state, options(true))
	Remotes.event("FullState"):FireAllClients(SnapshotCodec.encode(snap))
end

-- The map origin positions are sent from (OrderService turns wire positions back with it).
function ReplicationService.originX(): number
	return ORIGIN_X
end

function ReplicationService.originZ(): number
	return ORIGIN_Z
end

-- Who commands which regiment (OrderService). Goes into BattleStart for players who join later;
-- each player's own regiment is also a "RegimentId" attribute on their Player.
function ReplicationService.setOwners(list: { { regiment: number, userId: number } })
	owners = list
	if startInfo then
		startInfo.owners = owners
		addLooks(startInfo.regiments) -- for players who join later
		-- The battle began before the camp's players took their regiments (the march out), and a
		-- player can take a bot's regiment or leave his to a bot: re-dress what changed, for everyone.
		for _, entry in startInfo.regiments do
			local key = lookKey(entry.look)
			if sentLooks[entry.id] ~= key then
				sentLooks[entry.id] = key
				Remotes.event("RegimentLook"):FireAllClients(entry.id, entry.look)
			end
		end
	end
end

-- A regiment rebuilt as another unit type mid-battle (a late joiner's own pick): every client
-- rebuilds its men; players who join later get it in BattleStart. arms, armTiers: what it carries now.
function ReplicationService.setRole(
	id: number,
	role: string,
	slots: number,
	arms: { [string]: string }?,
	armTiers: { [string]: number }?
)
	if startInfo == nil then
		return
	end
	for _, entry in startInfo.regiments do
		local carries = lookKey({ arms or {}, armTiers or {} })
		if
			entry.id == id
			and (
				entry.role ~= role
				or entry.slots ~= slots
				or lookKey({ entry.arms or {}, entry.armTiers or {} }) ~= carries
			)
		then
			entry.role, entry.slots, entry.arms, entry.armTiers = role, slots, arms, armTiers
			addLooks(startInfo.regiments)
			sentLooks[id] = lookKey(entry.look)
			Remotes.event("RegimentLook"):FireAllClients(id, entry.look, role, slots, arms or {}, armTiers or {})
		end
	end
end

-- A regiment is whole again (respawned, or taken over fresh): who is alive goes to every client with the
-- next tick. Until the next keyframe, up to 2 s, they drew its men dead at the camp.
function ReplicationService.whole()
	wholeNext = true
end

-- Called by BattleService after every tick.
function ReplicationService.publish(state: any, battleId: number)
	current = state
	currentId = battleId
	local snap = SnapshotBuilder.snapshot(state, options())
	Remotes.unreliable("Snapshot"):FireAllClients(SnapshotCodec.encode(snap))
	local batch = SnapshotBuilder.events(state, options())
	if #batch.records > 0 then
		Remotes.event("BattleEvent"):FireAllClients(EventCodec.encode(batch))
	end
	if wholeNext then
		wholeNext = false -- (after this tick's deaths, on the same reliable channel)
		Remotes.event("FullState"):FireAllClients(SnapshotCodec.encode(SnapshotBuilder.snapshot(state, options(true))))
	end
end

function ReplicationService.init(_services: { [string]: any })
	Remotes.setup()
end

function ReplicationService.start()
	Remotes.event("RequestFullState").OnServerEvent:Connect(function(player: Player)
		local now = os.clock()
		local last = lastFullState[player]
		if last and now - last < FULL_STATE_COOLDOWN then
			return -- rate limit: 1 per 5 s
		end
		lastFullState[player] = now
		sendFullState(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastFullState[player] = nil
	end)
end

return ReplicationService
