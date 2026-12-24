--!strict
--[[
	OrderCodec (bible 6.1 Order remote): one order from a client as 8 bytes.
	kind u8 (index into KINDS), x u16, z u16 (0.05-stud steps from the map origin), facing u8, arg u8
	(target id, formation index, or a toggle / append flag), spacing u8 (a Move's open order × 100,
	0 = keep the regiment's own; item 10). Facing 0..254 is an angle (255 steps over a
	full turn); 255 means "no facing".
	The server validates everything after decoding (ownership, state, map bounds).
]]

local SnapshotCodec = require("./SnapshotCodec")

local OrderCodec = {}

OrderCodec.BYTES = 8
OrderCodec.KINDS = {
	"Move",
	"Charge",
	"Follow",
	"Halt",
	"Formation",
	"FireMode",
	"FireNow",
	"Refill",
	"Target",
	"Garrison",
	"HoldFacing",
	"AutoCountercharge",
	"AutoSkirmish",
	"Stakes",
	"Pace", -- arg 1 run, 0 walk (Stamina)
	"Shot", -- guns: arg 1 canister, 0 round shot
}

export type Wire = { kind: string, x: number, z: number, facing: number?, arg: number, spacing: number? }

function OrderCodec.encode(o: Wire): buffer
	local b = buffer.create(OrderCodec.BYTES)
	local step = SnapshotCodec.POSITION_STEP
	buffer.writeu8(b, 0, table.find(OrderCodec.KINDS, o.kind) or 0)
	buffer.writeu16(b, 1, math.clamp(math.round(o.x / step), 0, 65535))
	buffer.writeu16(b, 3, math.clamp(math.round(o.z / step), 0, 65535))
	local f = 255
	if o.facing ~= nil then
		f = math.round((o.facing % (2 * math.pi)) / (2 * math.pi) * 255) % 255
	end
	buffer.writeu8(b, 5, f)
	buffer.writeu8(b, 6, math.clamp(o.arg, 0, 255))
	buffer.writeu8(b, 7, if o.spacing then math.clamp(math.round(o.spacing * 100), 1, 255) else 0)
	return b
end

-- nil for a wrong length or an unknown kind. Anything else is the server's job to check.
function OrderCodec.decode(b: any): Wire?
	if typeof(b) ~= "buffer" or buffer.len(b) ~= OrderCodec.BYTES then
		return nil
	end
	local kind = OrderCodec.KINDS[buffer.readu8(b, 0)]
	if kind == nil then
		return nil
	end
	local step = SnapshotCodec.POSITION_STEP
	local f = buffer.readu8(b, 5)
	return {
		kind = kind,
		x = buffer.readu16(b, 1) * step,
		z = buffer.readu16(b, 3) * step,
		facing = if f == 255 then nil else f / 255 * 2 * math.pi,
		arg = buffer.readu8(b, 6),
		spacing = if buffer.readu8(b, 7) == 0 then nil else buffer.readu8(b, 7) / 100,
	}
end

return OrderCodec
