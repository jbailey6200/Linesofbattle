--!strict
--[[
	SnapshotBuilder: turns the Sim's battle state and events into what the codecs send (bible 6.2).
	Pure Luau, so the server's ReplicationService and the Lune specs build exactly the same snapshot.

	Positions are sent relative to the map origin (10.5), so x and z stay inside the u16 range.
]]

local EventCodec = require("./EventCodec")
local Movement = require("../Sim/Movement")
local OrderCodec = require("./OrderCodec")
local Ordnance = require("../Sim/Ordnance")
local RegimentSim = require("../Sim/RegimentSim")
local SimTypes = require("../Sim/SimTypes")
local SnapshotCodec = require("./SnapshotCodec")

type BattleState = SimTypes.BattleState
type Regiment = SimTypes.Regiment

local SnapshotBuilder = {}

export type Options = { battleId: number, originX: number, originZ: number, full: boolean? } -- full: add masks (FullState)

local ORDER_KIND_MOVE = table.find(OrderCodec.KINDS, "Move") :: number

local function flagsOf(r: Regiment, firedThisTick: boolean, now: number, inMelee: boolean?): number
	local F = SnapshotCodec.FLAGS
	local flags = 0
	if firedThisTick then
		flags = bit32.bor(flags, F.firing)
	end
	if r.charging then
		flags = bit32.bor(flags, F.charging)
	end
	if r.holdFire then
		flags = bit32.bor(flags, F.holdFire)
	end
	if r.autoColumn then
		flags = bit32.bor(flags, F.autoColumn)
	end
	if now < r.disorderedUntil then
		flags = bit32.bor(flags, F.disordered)
	end
	if r.braced then
		flags = bit32.bor(flags, F.braced)
	end
	if r.running then
		flags = bit32.bor(flags, F.running)
	end
	if r.following then
		flags = bit32.bor(flags, F.following)
	end
	if r.holdFacing then
		flags = bit32.bor(flags, F.holdFacing)
	end
	if r.shot == "canister" then
		flags = bit32.bor(flags, F.canister)
	end
	if r.formingTo ~= nil then
		flags = bit32.bor(flags, F.changingFormation)
	end
	if r.lockedSince ~= nil then
		flags = bit32.bor(flags, F.locked)
	end
	if r.officerNear then
		flags = bit32.bor(flags, F.officerNear)
	end
	if inMelee then
		flags = bit32.bor(flags, F.inMelee)
	end
	if r.brawl ~= nil then
		flags = bit32.bor(flags, F.brawl)
	end
	return flags
end

function SnapshotBuilder.snapshot(state: BattleState, opts: Options): SnapshotCodec.Snapshot
	local balance = state.balance
	local fired: { [number]: boolean } = {}
	for _, e in state.events do
		if e.kind == "Volley" or e.kind == "RoundShot" or e.kind == "Shell" or e.kind == "Canister" then
			fired[e.from] = true
		end
	end
	local keyframe = SnapshotCodec.isKeyframe(state.tick) or opts.full == true
	local regiments: { SnapshotCodec.RegimentSnap } = {}
	local masks: { { boolean } } = {}
	for _, r in state.regiments do
		local reload, reloadTotal = r.reload, balance.weapons[r.weapon].reload
		if #r.gunReload > 0 then -- guns: the one nearest to firing
			reload = math.min(table.unpack(r.gunReload))
			reloadTotal = if r.gunType == "howitzer"
				then balance.shell.reload
				elseif r.gunType == "mortar" then Ordnance.of(r, balance).mortar.interval
				else Ordnance.of(r, balance).interval
		end
		table.insert(regiments, {
			id = r.id,
			x = r.x - opts.originX,
			z = r.z - opts.originZ,
			facing = r.facing,
			formation = table.find(SnapshotCodec.FORMATIONS, r.formation) or 1,
			moraleState = table.find(SnapshotCodec.MORALE_STATES, r.moraleState) or 1,
			strength = r.strength,
			morale = r.morale,
			orderKind = if r.move then ORDER_KIND_MOVE else 0,
			flags = flagsOf(r, fired[r.id] == true, state.time, state.inMelee[r.id] == true),
			reloadPhase = 255 * (1 - math.clamp(reload / reloadTotal, 0, 1)),
			speed = if r.marching then (r.pace or Movement.speed(r, balance)) else 0,
			targetId = r.targetId or 0,
			files = RegimentSim.liveFiles(r :: any), -- the width it shows now (gaps closed)
			spacing = (r :: any).spacing, -- open order (item 10)
			stamina = r.stamina,
		})
		if keyframe then
			table.insert(masks, table.clone(r.alive))
		end
	end
	return {
		battleId = opts.battleId,
		tick = state.tick,
		serverTime = state.time,
		tickets1 = state.tickets[1] / state.ticketsFull * 255,
		tickets2 = state.tickets[2] / state.ticketsFull * 255,
		regiments = regiments,
		masks = if keyframe then masks else nil,
	}
end

-- This tick's Sim events as BattleEvent records, plus a Tickets record when anyone died.
function SnapshotBuilder.events(state: BattleState, opts: Options): EventCodec.Batch
	local records: { EventCodec.Record } = {}
	local deaths = false
	for _, e in state.events do
		if e.kind == "Death" then
			deaths = true
			table.insert(
				records,
				{ kind = "Death", regiment = e.regiment, slot = e.slot, cause = e.cause, by = e.by } :: any
			)
		elseif e.kind == "Volley" then
			table.insert(
				records,
				{
					kind = "Volley",
					from = e.from,
					to = e.to,
					hits = e.hits,
					band = e.band,
					cover = e.cover,
					spread = e.spread,
					seed = e.seed,
					shooters = e.shooters,
				} :: any
			)
		elseif e.kind == "RoundShot" then
			table.insert(
				records,
				{
					kind = "RoundShot",
					from = e.from,
					to = e.to,
					hits = e.hits,
					raking = e.raking,
					gx = e.gx - opts.originX,
					gz = e.gz - opts.originZ,
					sx = e.sx - opts.originX,
					sz = e.sz - opts.originZ,
					heading = e.heading,
				} :: any
			)
		elseif e.kind == "Shell" then
			table.insert(
				records,
				{
					kind = "Shell",
					from = e.from,
					to = e.to,
					hits = e.hits,
					gx = e.gx - opts.originX,
					gz = e.gz - opts.originZ,
					bx = e.bx - opts.originX,
					bz = e.bz - opts.originZ,
					flight = e.flight,
				} :: any
			)
		elseif e.kind == "MoraleState" then
			table.insert(records, { kind = "MoraleState", regiment = e.regiment, state = e.state } :: any)
		elseif e.kind == "Formation" then
			table.insert(
				records,
				{ kind = "Formation", regiment = e.regiment, formation = e.formation, auto = e.auto } :: any
			)
		elseif e.kind == "Canister" then
			table.insert(
				records,
				{
					kind = "Canister",
					from = e.from,
					to = e.to,
					hits = e.hits,
					gx = e.gx - opts.originX,
					gz = e.gz - opts.originZ,
					heading = e.heading,
				} :: any
			)
		elseif e.kind == "Charge" and e.what ~= "refused" then
			table.insert(records, { kind = "Charge", regiment = e.regiment, target = e.target, what = e.what } :: any)
		end
	end
	if deaths then
		table.insert(records, { kind = "Tickets", side1 = state.tickets[1], side2 = state.tickets[2] } :: any)
	end
	return { battleId = opts.battleId, tick = state.tick, records = records }
end

return SnapshotBuilder
