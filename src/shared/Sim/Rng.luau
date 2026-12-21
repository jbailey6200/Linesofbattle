--!strict
--[[
	Rng
	Seeded, deterministic random numbers for the battle sim (bible 7.2, 12.4).
	Pure Luau with bit32 only, so the same seed gives the same numbers in Lune, on the server and on the client.
	Roblox's Random is not used because Lune does not have it.

	Algorithm: mulberry32 (32-bit state, period 2^32). Good enough for hit rolls; not for security.

	local rng = Rng.new(1234)
	rng:next()          -- float in [0, 1)
	rng:int(1, 6)       -- integer in [1, 6]
	rng:chance(0.25)    -- true about 25% of the time
]]

local TWO_32 = 4294967296
local GOLDEN = 0x6D2B79F5

local Rng = {}
Rng.__index = Rng

export type Rng = typeof(setmetatable({} :: { _state: number }, Rng))

-- 32-bit multiply, wrapping like C's uint32 (a plain a * b loses bits above 2^53).
local function imul(a: number, b: number): number
	local aHigh = bit32.rshift(a, 16)
	local aLow = bit32.band(a, 0xFFFF)
	local bHigh = bit32.rshift(b, 16)
	local bLow = bit32.band(b, 0xFFFF)
	local cross = (aHigh * bLow + aLow * bHigh) % 65536
	return (aLow * bLow + cross * 65536) % TWO_32
end

local function toU32(seed: number): number
	assert(type(seed) == "number" and seed == seed, "Rng seed must be a number")
	return math.floor(seed) % TWO_32
end

function Rng.new(seed: number): Rng
	return setmetatable({ _state = toU32(seed) }, Rng)
end

-- Next raw 32-bit unsigned integer.
function Rng.nextU32(self: Rng): number
	self._state = (self._state + GOLDEN) % TWO_32
	local t = self._state
	t = imul(bit32.bxor(t, bit32.rshift(t, 15)), bit32.bor(t, 1))
	t = bit32.bxor(t, (t + imul(bit32.bxor(t, bit32.rshift(t, 7)), bit32.bor(t, 61))) % TWO_32)
	return bit32.bxor(t, bit32.rshift(t, 14))
end

-- Float in [0, 1).
function Rng.next(self: Rng): number
	return self:nextU32() / TWO_32
end

-- Integer in [min, max], both inclusive.
function Rng.int(self: Rng, min: number, max: number): number
	assert(math.floor(min) == min and math.floor(max) == max, "Rng:int needs whole numbers")
	assert(max >= min, "Rng:int needs max >= min")
	return min + math.floor(self:next() * (max - min + 1))
end

-- Float in [min, max).
function Rng.range(self: Rng, min: number, max: number): number
	return min + self:next() * (max - min)
end

-- True with probability p (p <= 0 never, p >= 1 always).
function Rng.chance(self: Rng, p: number): boolean
	return self:next() < p
end

-- The internal state, to save and restore a stream (replays, determinism tests).
function Rng.getState(self: Rng): number
	return self._state
end

function Rng.setState(self: Rng, state: number)
	self._state = toU32(state)
end

function Rng.clone(self: Rng): Rng
	return setmetatable({ _state = self._state }, Rng)
end

return Rng
