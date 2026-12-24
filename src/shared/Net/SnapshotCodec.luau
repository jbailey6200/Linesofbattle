--!strict
--[[
	SnapshotCodec (bible 6.2): the 10 Hz battle snapshot as a little-endian buffer. Pure Luau (the
	`buffer` library exists in Roblox and Lune), used by the server to send and the client to read.

	Header, 9 bytes: battleId u8, tick u16 (rolls over), serverTime f32 (seconds since the battle
	started), tickets1 u8, tickets2 u8 (scaled 0..255 of the starting tickets; exact numbers come in
	BattleEvent).
	Each regiment, 18 bytes (the 18th: stamina 0..100; the 16th: files, the width the regiment is drawn at; the 17th: spacing
	× 100, 0 = normal, item 10): id u8, x u16, z u16 (0.05-stud steps from the map origin), facing u8
	(256 steps), formation u4 | moraleState u4 (formation in the low nibble), strength u8, morale u8,
	orderKind u8, flags u16, reloadPhase u8, speed u8 (studs/s × 4), targetId u8 (0 = none).
	Keyframes (every 20th tick) add, per regiment, a slot count u8 and its alive bitmask
	(ceil(slots / 8) bytes, slot 1 in bit 0 of the first byte).

	FullState uses the same layout with masks on any tick (decode with full = true).
	decode() returns nil for any buffer whose length is not exactly what the regiment count and the
	keyframe rule say, or whose enums are out of range.
]]

local SnapshotCodec = {}

SnapshotCodec.HEADER_BYTES = 9
SnapshotCodec.REGIMENT_BYTES = 18
SnapshotCodec.KEYFRAME_EVERY = 20
SnapshotCodec.POSITION_STEP = 0.05

SnapshotCodec.FORMATIONS = { "Line", "Column", "Square", "Loose", "Wedge", "Limbered", "Unlimbered", "Garrison" }
SnapshotCodec.MORALE_STATES = { "Steady", "Shaken", "Broken", "Spent" }

-- Flag bits (u16), in the bible's order.
SnapshotCodec.FLAGS = table.freeze({
	firing = 0x0001,
	charging = 0x0002,
	holdFire = 0x0004,
	inMelee = 0x0008,
	brawl = 0x0010, -- in a free-for-all hand to hand (Brawl, Dec 22)
	canister = 0x0020, -- guns: told to load canister (Dec 24; limbered or not is the formation)
	tired = 0x0040,
	exhausted = 0x0080,
	officerNear = 0x0080, -- its officer stands by it, it loads faster (Dec 24; no fatigue levels were built)
	disordered = 0x0100,
	braced = 0x0200,
	garrisoned = 0x0400,
	running = 0x0400, -- ordered to run (Stamina, Dec 22; nothing garrisons yet)
	changingFormation = 0x0800,
	autoColumn = 0x1000,
	following = 0x2000, -- Follow mode (the context bar shows the server's state)
	holdFacing = 0x4000,
	locked = 0x8000, -- locked into a charge, as charger or target (item 19)
})

export type RegimentSnap = {
	id: number,
	x: number,
	z: number,
	facing: number, -- radians
	formation: number, -- index into FORMATIONS, 1-based
	moraleState: number, -- index into MORALE_STATES, 1-based
	strength: number,
	morale: number,
	orderKind: number,
	flags: number,
	reloadPhase: number, -- 0..255
	speed: number, -- studs/s
	targetId: number, -- 0 = none
	files: number?, -- the regiment's files (width); 0 or nil = the formation's default
	spacing: number?, -- open order: 1 normal .. 2.5 (item 10); nil = 1
	stamina: number?, -- 0..100 (the 18th byte; nil = 100)
}

export type Snapshot = {
	battleId: number,
	tick: number,
	serverTime: number,
	tickets1: number, -- 0..255 scaled
	tickets2: number,
	regiments: { RegimentSnap },
	masks: { { boolean } }?, -- keyframes only: alive per slot, same order as regiments
}

function SnapshotCodec.isKeyframe(tick: number): boolean
	return tick % SnapshotCodec.KEYFRAME_EVERY == 0
end

local function maskBytes(slots: number): number
	return math.ceil(slots / 8)
end

-- Exact byte length of a snapshot.
function SnapshotCodec.length(regimentCount: number, masks: { { boolean } }?): number
	local n = SnapshotCodec.HEADER_BYTES + regimentCount * SnapshotCodec.REGIMENT_BYTES
	if masks then
		for _, m in masks do
			n += 1 + maskBytes(#m)
		end
	end
	return n
end

local function u8(v: number): number
	return math.clamp(math.round(v), 0, 255)
end

local function u16(v: number): number
	return math.clamp(math.round(v), 0, 65535)
end

function SnapshotCodec.encode(snap: Snapshot): buffer
	local b = buffer.create(SnapshotCodec.length(#snap.regiments, snap.masks))
	buffer.writeu8(b, 0, snap.battleId % 256)
	buffer.writeu16(b, 1, snap.tick % 65536)
	buffer.writef32(b, 3, snap.serverTime)
	buffer.writeu8(b, 7, u8(snap.tickets1))
	buffer.writeu8(b, 8, u8(snap.tickets2))
	local o = SnapshotCodec.HEADER_BYTES
	local step = SnapshotCodec.POSITION_STEP
	for _, r in snap.regiments do
		buffer.writeu8(b, o, u8(r.id))
		buffer.writeu16(b, o + 1, u16(r.x / step))
		buffer.writeu16(b, o + 3, u16(r.z / step))
		buffer.writeu8(b, o + 5, math.round((r.facing % (2 * math.pi)) / (2 * math.pi) * 256) % 256)
		buffer.writeu8(
			b,
			o + 6,
			bit32.bor(bit32.band(r.formation - 1, 0x0F), bit32.lshift(bit32.band(r.moraleState - 1, 0x0F), 4))
		)
		buffer.writeu8(b, o + 7, u8(r.strength))
		buffer.writeu8(b, o + 8, u8(r.morale))
		buffer.writeu8(b, o + 9, u8(r.orderKind))
		buffer.writeu16(b, o + 10, bit32.band(r.flags, 0xFFFF))
		buffer.writeu8(b, o + 12, u8(r.reloadPhase))
		buffer.writeu8(b, o + 13, u8(r.speed * 4))
		buffer.writeu8(b, o + 14, u8(r.targetId))
		buffer.writeu8(b, o + 15, u8(r.files or 0))
		buffer.writeu8(b, o + 16, if (r.spacing or 1) <= 1 then 0 else u8((r.spacing :: number) * 100))
		buffer.writeu8(b, o + 17, u8(r.stamina or 100))
		o += SnapshotCodec.REGIMENT_BYTES
	end
	if snap.masks then
		for _, m in snap.masks do
			buffer.writeu8(b, o, #m)
			o += 1
			for k = 0, maskBytes(#m) - 1 do
				local byte = 0
				for bit = 0, 7 do
					if m[k * 8 + bit + 1] then
						byte = bit32.bor(byte, bit32.lshift(1, bit))
					end
				end
				buffer.writeu8(b, o, byte)
				o += 1
			end
		end
	end
	return b
end

-- Decodes a snapshot for a battle with `regimentCount` regiments; nil if the buffer is malformed.
function SnapshotCodec.decode(b: buffer, regimentCount: number, full: boolean?): Snapshot?
	local len = buffer.len(b)
	local fixed = SnapshotCodec.HEADER_BYTES + regimentCount * SnapshotCodec.REGIMENT_BYTES
	if len < fixed or len < SnapshotCodec.HEADER_BYTES then
		return nil
	end
	local tick = buffer.readu16(b, 1)
	local keyframe = SnapshotCodec.isKeyframe(tick) or full == true
	if not keyframe and len ~= fixed then
		return nil
	end
	local snap: Snapshot = {
		battleId = buffer.readu8(b, 0),
		tick = tick,
		serverTime = buffer.readf32(b, 3),
		tickets1 = buffer.readu8(b, 7),
		tickets2 = buffer.readu8(b, 8),
		regiments = {},
	}
	local o = SnapshotCodec.HEADER_BYTES
	local step = SnapshotCodec.POSITION_STEP
	for _ = 1, regimentCount do
		local packed = buffer.readu8(b, o + 6)
		local formation = bit32.band(packed, 0x0F) + 1
		local moraleState = bit32.rshift(packed, 4) + 1
		if formation > #SnapshotCodec.FORMATIONS or moraleState > #SnapshotCodec.MORALE_STATES then
			return nil
		end
		table.insert(snap.regiments, {
			id = buffer.readu8(b, o),
			x = buffer.readu16(b, o + 1) * step,
			z = buffer.readu16(b, o + 3) * step,
			facing = buffer.readu8(b, o + 5) / 256 * 2 * math.pi,
			formation = formation,
			moraleState = moraleState,
			strength = buffer.readu8(b, o + 7),
			morale = buffer.readu8(b, o + 8),
			orderKind = buffer.readu8(b, o + 9),
			flags = buffer.readu16(b, o + 10),
			reloadPhase = buffer.readu8(b, o + 12),
			speed = buffer.readu8(b, o + 13) / 4,
			files = buffer.readu8(b, o + 15),
			spacing = math.max(1, buffer.readu8(b, o + 16) / 100),
			stamina = buffer.readu8(b, o + 17),
			targetId = buffer.readu8(b, o + 14),
		})
		o += SnapshotCodec.REGIMENT_BYTES
	end
	if keyframe then
		local masks: { { boolean } } = {}
		for _ = 1, regimentCount do
			if o >= len then
				return nil
			end
			local slots = buffer.readu8(b, o)
			o += 1
			local bytes = maskBytes(slots)
			if o + bytes > len then
				return nil
			end
			local m: { boolean } = table.create(slots, false)
			for i = 1, slots do
				local byte = buffer.readu8(b, o + (i - 1) // 8)
				m[i] = bit32.btest(byte, bit32.lshift(1, (i - 1) % 8))
			end
			o += bytes
			table.insert(masks, m)
		end
		if o ~= len then
			return nil
		end
		snap.masks = masks
	end
	return snap
end

return SnapshotCodec
