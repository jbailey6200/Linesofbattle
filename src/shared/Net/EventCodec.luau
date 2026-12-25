--!strict
--[[
	EventCodec (bible 6.1 BattleEvent, 6.2): the reliable per-tick batch of battle events, as a buffer.
	Header: battleId u8, tick u16, count u16. Then `count` records, each kind u8 + a fixed payload:
	  1 Death       regiment u8, slot u8, cause u8 (0 volley, 1 ball, 2 shell, 3 canister, 4 melee, 5 charge impact),
	                by u8 (the regiment that killed him, 0 none: the player's kill marker, Dec 24)
	  2 Volley      from u8, to u8, hits u8, band u8 (0 front, 1 flank, 2 rear), cover u8 (the target's
	                covered share × 255): for FLANKED!, ENFILADE! and IN COVER (7B.20, 7B.23),
	                spread u8 (the ball spread in 0.1° steps), seed u16 (item 9: the clients' misses),
	                shooters u8 (men who fired; a Loose regiment's aimed shots are a few at a time)
	  3 RoundShot   from u8, to u8, hits u8, raking u8, gun x u16, z u16, graze x u16, z u16 (0.05-stud
	                steps from the map origin), heading u8 (256 steps): enough to draw the ball's path
	  4 Shell       from u8, to u8, hits u8, gun x u16, z u16, burst x u16, z u16, flight u8 (0.05 s steps)
	  5 MoraleState regiment u8, state u8 (index into SnapshotCodec.MORALE_STATES)
	  6 Formation   regiment u8, formation u8 (index into SnapshotCodec.FORMATIONS), auto u8
	  7 Tickets     side1 u16, side2 u16 (the exact numbers)
	  8 Charge      regiment u8, target u8, what u8 (index into EventCodec.CHARGE_WHAT, 7B.10)
	  9 Canister    from u8, to u8, hits u8, gun x u16, z u16, heading u8 (canister kills fall, no ragdoll)
	decode() returns nil on an unknown kind or a length that doesn't match.
]]

local SnapshotCodec = require("./SnapshotCodec")

local EventCodec = {}

export type Record =
	{ kind: "Death", regiment: number, slot: number, cause: string, by: number? }
	| {
		kind: "Volley",
		from: number,
		to: number,
		hits: number,
		band: string?,
		cover: number?,
		spread: number?, -- radians
		seed: number?,
		shooters: number?, -- men who fired (nil: not sent)
	}
	| {
		kind: "RoundShot",
		from: number,
		to: number,
		hits: number,
		raking: boolean,
		gx: number,
		gz: number,
		sx: number,
		sz: number,
		heading: number,
	}
	| {
		kind: "Shell",
		from: number,
		to: number,
		hits: number,
		gx: number,
		gz: number,
		bx: number,
		bz: number,
		flight: number,
	}
	| { kind: "MoraleState", regiment: number, state: string }
	| { kind: "Formation", regiment: number, formation: string, auto: boolean }
	| { kind: "Tickets", side1: number, side2: number }
	| { kind: "Charge", regiment: number, target: number, what: string }
	| { kind: "Canister", from: number, to: number, hits: number, gx: number, gz: number, heading: number }

export type Batch = { battleId: number, tick: number, records: { Record } }

local KIND_IDS: { [string]: number } = {
	Death = 1,
	Volley = 2,
	RoundShot = 3,
	Shell = 4,
	MoraleState = 5,
	Formation = 6,
	Tickets = 7,
	Charge = 8,
	Canister = 9,
}
local PAYLOAD: { number } = { 4, 9, 13, 12, 2, 3, 4, 3, 8 }
local BANDS: { string } = { "Front", "Flank", "Rear" } -- bytes after the kind byte, by kind id
local CAUSES: { string } = { "volley", "ball", "shell", "canister", "melee", "charge" }
-- What happened in a charge (Sim Charge events). For a "braced" record the regiment is the one bracing.
EventCodec.CHARGE_WHAT =
	table.freeze({ "start", "impact", "braced", "bounce", "faltered", "pursuit", "end", "refused" })
local STEP = SnapshotCodec.POSITION_STEP

local function pos(v: number): number
	return math.clamp(math.round(v / STEP), 0, 65535)
end

local HEADER = 5

local function indexOf(list: { string }, value: string): number
	return table.find(list, value) or 1
end

function EventCodec.encode(batch: Batch): buffer
	local size = HEADER
	for _, r in batch.records do
		size += 1 + PAYLOAD[KIND_IDS[r.kind]]
	end
	local b = buffer.create(size)
	buffer.writeu8(b, 0, batch.battleId % 256)
	buffer.writeu16(b, 1, batch.tick % 65536)
	buffer.writeu16(b, 3, #batch.records)
	local o = HEADER
	for _, r in batch.records do
		buffer.writeu8(b, o, KIND_IDS[r.kind])
		o += 1
		if r.kind == "Death" then
			buffer.writeu8(b, o, r.regiment)
			buffer.writeu8(b, o + 1, r.slot)
			buffer.writeu8(b, o + 2, (table.find(CAUSES, r.cause) or 1) - 1)
			buffer.writeu8(b, o + 3, math.clamp(math.floor(r.by or 0), 0, 255))
		elseif r.kind == "Volley" then
			buffer.writeu8(b, o, r.from)
			buffer.writeu8(b, o + 1, r.to)
			buffer.writeu8(b, o + 2, math.min(r.hits, 255))
			buffer.writeu8(b, o + 3, (table.find(BANDS, r.band or "Front") or 1) - 1)
			buffer.writeu8(b, o + 4, math.clamp(math.round((r.cover or 0) * 255), 0, 255))
			buffer.writeu8(b, o + 5, math.clamp(math.round(math.deg(r.spread or 0) * 10), 0, 255))
			buffer.writeu16(b, o + 6, math.clamp(math.floor(r.seed or 0), 0, 65535))
			buffer.writeu8(b, o + 8, math.clamp(math.floor(r.shooters or 0), 0, 255))
		elseif r.kind == "Shell" then
			buffer.writeu8(b, o, r.from)
			buffer.writeu8(b, o + 1, r.to)
			buffer.writeu8(b, o + 2, math.min(r.hits, 255))
			buffer.writeu16(b, o + 3, pos(r.gx))
			buffer.writeu16(b, o + 5, pos(r.gz))
			buffer.writeu16(b, o + 7, pos(r.bx))
			buffer.writeu16(b, o + 9, pos(r.bz))
			buffer.writeu8(b, o + 11, math.clamp(math.round(r.flight / 0.05), 0, 255))
		elseif r.kind == "RoundShot" then
			buffer.writeu8(b, o, r.from)
			buffer.writeu8(b, o + 1, r.to)
			buffer.writeu8(b, o + 2, math.min(r.hits, 255))
			buffer.writeu8(b, o + 3, if r.raking then 1 else 0)
			buffer.writeu16(b, o + 4, pos(r.gx))
			buffer.writeu16(b, o + 6, pos(r.gz))
			buffer.writeu16(b, o + 8, pos(r.sx))
			buffer.writeu16(b, o + 10, pos(r.sz))
			buffer.writeu8(b, o + 12, math.round((r.heading % (2 * math.pi)) / (2 * math.pi) * 256) % 256)
		elseif r.kind == "MoraleState" then
			buffer.writeu8(b, o, r.regiment)
			buffer.writeu8(b, o + 1, indexOf(SnapshotCodec.MORALE_STATES, r.state))
		elseif r.kind == "Formation" then
			buffer.writeu8(b, o, r.regiment)
			buffer.writeu8(b, o + 1, indexOf(SnapshotCodec.FORMATIONS, r.formation))
			buffer.writeu8(b, o + 2, if r.auto then 1 else 0)
		elseif r.kind == "Tickets" then
			buffer.writeu16(b, o, math.clamp(r.side1, 0, 65535))
			buffer.writeu16(b, o + 2, math.clamp(r.side2, 0, 65535))
		elseif r.kind == "Charge" then
			buffer.writeu8(b, o, r.regiment)
			buffer.writeu8(b, o + 1, r.target)
			buffer.writeu8(b, o + 2, indexOf(EventCodec.CHARGE_WHAT, r.what))
		elseif r.kind == "Canister" then
			buffer.writeu8(b, o, r.from)
			buffer.writeu8(b, o + 1, r.to)
			buffer.writeu8(b, o + 2, math.min(r.hits, 255))
			buffer.writeu16(b, o + 3, pos(r.gx))
			buffer.writeu16(b, o + 5, pos(r.gz))
			buffer.writeu8(b, o + 7, math.round((r.heading % (2 * math.pi)) / (2 * math.pi) * 256) % 256)
		end
		o += PAYLOAD[KIND_IDS[r.kind]]
	end
	return b
end

function EventCodec.decode(b: buffer): Batch?
	local len = buffer.len(b)
	if len < HEADER then
		return nil
	end
	local batch: Batch = { battleId = buffer.readu8(b, 0), tick = buffer.readu16(b, 1), records = {} }
	local count = buffer.readu16(b, 3)
	local o = HEADER
	for _ = 1, count do
		if o >= len then
			return nil
		end
		local kind = buffer.readu8(b, o)
		local payload = PAYLOAD[kind]
		if payload == nil or o + 1 + payload > len then
			return nil
		end
		o += 1
		local rec: any
		if kind == 1 then
			local cause = CAUSES[buffer.readu8(b, o + 2) + 1]
			if cause == nil then
				return nil
			end
			local by = buffer.readu8(b, o + 3)
			rec = {
				kind = "Death",
				regiment = buffer.readu8(b, o),
				slot = buffer.readu8(b, o + 1),
				cause = cause,
				by = if by > 0 then by else nil,
			}
		elseif kind == 2 then
			local band = BANDS[buffer.readu8(b, o + 3) + 1]
			if band == nil then
				return nil
			end
			rec = {
				kind = "Volley",
				from = buffer.readu8(b, o),
				to = buffer.readu8(b, o + 1),
				hits = buffer.readu8(b, o + 2),
				band = band,
				cover = buffer.readu8(b, o + 4) / 255,
				spread = math.rad(buffer.readu8(b, o + 5) / 10),
				seed = buffer.readu16(b, o + 6),
				shooters = if buffer.readu8(b, o + 8) > 0 then buffer.readu8(b, o + 8) else nil,
			}
		elseif kind == 3 then
			rec = {
				kind = "RoundShot",
				from = buffer.readu8(b, o),
				to = buffer.readu8(b, o + 1),
				hits = buffer.readu8(b, o + 2),
				raking = buffer.readu8(b, o + 3) == 1,
				gx = buffer.readu16(b, o + 4) * STEP,
				gz = buffer.readu16(b, o + 6) * STEP,
				sx = buffer.readu16(b, o + 8) * STEP,
				sz = buffer.readu16(b, o + 10) * STEP,
				heading = buffer.readu8(b, o + 12) / 256 * 2 * math.pi,
			}
		elseif kind == 4 then
			rec = {
				kind = "Shell",
				from = buffer.readu8(b, o),
				to = buffer.readu8(b, o + 1),
				hits = buffer.readu8(b, o + 2),
				gx = buffer.readu16(b, o + 3) * STEP,
				gz = buffer.readu16(b, o + 5) * STEP,
				bx = buffer.readu16(b, o + 7) * STEP,
				bz = buffer.readu16(b, o + 9) * STEP,
				flight = buffer.readu8(b, o + 11) * 0.05,
			}
		elseif kind == 5 then
			local s = SnapshotCodec.MORALE_STATES[buffer.readu8(b, o + 1)]
			if s == nil then
				return nil
			end
			rec = { kind = "MoraleState", regiment = buffer.readu8(b, o), state = s }
		elseif kind == 6 then
			local f = SnapshotCodec.FORMATIONS[buffer.readu8(b, o + 1)]
			if f == nil then
				return nil
			end
			rec = {
				kind = "Formation",
				regiment = buffer.readu8(b, o),
				formation = f,
				auto = buffer.readu8(b, o + 2) == 1,
			}
		elseif kind == 7 then
			rec = { kind = "Tickets", side1 = buffer.readu16(b, o), side2 = buffer.readu16(b, o + 2) }
		elseif kind == 9 then
			rec = {
				kind = "Canister",
				from = buffer.readu8(b, o),
				to = buffer.readu8(b, o + 1),
				hits = buffer.readu8(b, o + 2),
				gx = buffer.readu16(b, o + 3) * STEP,
				gz = buffer.readu16(b, o + 5) * STEP,
				heading = buffer.readu8(b, o + 7) / 256 * 2 * math.pi,
			}
		else
			local what = EventCodec.CHARGE_WHAT[buffer.readu8(b, o + 2)]
			if what == nil then
				return nil
			end
			rec = { kind = "Charge", regiment = buffer.readu8(b, o), target = buffer.readu8(b, o + 1), what = what }
		end
		table.insert(batch.records, rec)
		o += payload
	end
	if o ~= len then
		return nil
	end
	return batch
end

return EventCodec
