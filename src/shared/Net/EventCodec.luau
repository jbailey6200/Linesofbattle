--!strict
--[[
	EventCodec (bible 6.1 BattleEvent, 6.2): the reliable per-tick batch of battle events, as a buffer.
	Header: battleId u8, tick u16, count u16. Then `count` records, each kind u8 + a fixed payload:
	  1 Death       regiment u8, slot u8
	  2 Volley      from u8, to u8, hits u8
	  3 RoundShot   from u8, to u8, hits u8, raking u8
	  4 Shell       from u8, to u8, hits u8
	  5 MoraleState regiment u8, state u8 (index into SnapshotCodec.MORALE_STATES)
	  6 Formation   regiment u8, formation u8 (index into SnapshotCodec.FORMATIONS), auto u8
	  7 Tickets     side1 u16, side2 u16 (the exact numbers)
	decode() returns nil on an unknown kind or a length that doesn't match.
]]

local SnapshotCodec = require("./SnapshotCodec")

local EventCodec = {}

export type Record =
	{ kind: "Death", regiment: number, slot: number }
	| { kind: "Volley", from: number, to: number, hits: number }
	| { kind: "RoundShot", from: number, to: number, hits: number, raking: boolean }
	| { kind: "Shell", from: number, to: number, hits: number }
	| { kind: "MoraleState", regiment: number, state: string }
	| { kind: "Formation", regiment: number, formation: string, auto: boolean }
	| { kind: "Tickets", side1: number, side2: number }

export type Batch = { battleId: number, tick: number, records: { Record } }

local KIND_IDS: { [string]: number } =
	{ Death = 1, Volley = 2, RoundShot = 3, Shell = 4, MoraleState = 5, Formation = 6, Tickets = 7 }
local PAYLOAD: { number } = { 2, 3, 4, 3, 2, 3, 4 } -- bytes after the kind byte, by kind id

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
		elseif r.kind == "Volley" or r.kind == "Shell" then
			buffer.writeu8(b, o, r.from)
			buffer.writeu8(b, o + 1, r.to)
			buffer.writeu8(b, o + 2, math.min(r.hits, 255))
		elseif r.kind == "RoundShot" then
			buffer.writeu8(b, o, r.from)
			buffer.writeu8(b, o + 1, r.to)
			buffer.writeu8(b, o + 2, math.min(r.hits, 255))
			buffer.writeu8(b, o + 3, if r.raking then 1 else 0)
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
			rec = { kind = "Death", regiment = buffer.readu8(b, o), slot = buffer.readu8(b, o + 1) }
		elseif kind == 2 then
			rec = {
				kind = "Volley",
				from = buffer.readu8(b, o),
				to = buffer.readu8(b, o + 1),
				hits = buffer.readu8(b, o + 2),
			}
		elseif kind == 3 then
			rec = {
				kind = "RoundShot",
				from = buffer.readu8(b, o),
				to = buffer.readu8(b, o + 1),
				hits = buffer.readu8(b, o + 2),
				raking = buffer.readu8(b, o + 3) == 1,
			}
		elseif kind == 4 then
			rec = {
				kind = "Shell",
				from = buffer.readu8(b, o),
				to = buffer.readu8(b, o + 1),
				hits = buffer.readu8(b, o + 2),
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
		else
			rec = { kind = "Tickets", side1 = buffer.readu16(b, o), side2 = buffer.readu16(b, o + 2) }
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
