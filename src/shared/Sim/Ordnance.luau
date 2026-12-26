--!strict
--[[
	Ordnance (Jeremy, Dec 25: "give the bigger cannons their own range and damage instead of firing like 6-pounders"):
	what each gun does, worked out from its real figures (Config/GunStats) and the 6-pounder's numbers in Balance:
	- range and canister: its yards at Balance.artillery's scale (mortars have their own, smaller one).
	- loading: its rounds a minute against the 6-pounder's two, part of the way (loadByRate; at the full half the
	  heavy guns killed a third fewer than a six at every range), a mortar's against one, in full.
	- the ball: a heavier one sweeps a wider lane, further, and goes on through more men.
	- canister: more balls in a bigger gun; thick close in, thin at the end of its reach.
	- a bomb: its burst grows with the cube root of its weight.
	- a heavier barrel is slower on the road, to turn, and to limber.
	A battery with no gun named keeps Balance's own numbers. Pure Luau.
]]

local Grid = require("./Grid")
local GunNames = require("../Config/GunNames")
local GunStats = require("../Config/GunStats")
local SimTypes = require("./SimTypes")

export type Gun = {
	roundShot: any, -- as Balance.roundShot
	canister: any,
	mortar: any,
	interval: number, -- seconds a full crew takes to load
	range: number, -- round shot, or a bomb
	limberSeconds: number,
	pace: number, -- times the light 6-pounder's
}

local Ordnance = {}

local SIX, SIX_BARREL = 6, 672 -- the British light 6-pounder's shot and barrel, pounds
local TEN = 93 -- the 10-inch bomb

local function with(base: any, changes: { [string]: any }): any
	local out = table.clone(base)
	for k, v in changes do
		out[k] = v
	end
	return out
end

local function build(name: string?, balance: SimTypes.Balance): Gun
	local a = balance.artillery
	local real = GunStats.get(name)
	if real == nil then
		return {
			roundShot = balance.roundShot,
			canister = balance.canister,
			mortar = balance.mortar,
			interval = balance.roundShot.interval,
			range = balance.roundShot.range,
			limberSeconds = a.limberSeconds,
			pace = 1,
		}
	end
	local heavy = real.barrel / SIX_BARREL
	local pace = math.min(1, heavy ^ -a.paceByBarrel)
	local limber = a.limberSeconds * math.max(1, heavy ^ a.limberByBarrel)
	if GunNames.isMortar(name) then
		local m = balance.mortar
		local size = (real.pounds / TEN) ^ (1 / 3)
		local interval = m.interval / real.rounds
		return {
			roundShot = balance.roundShot,
			canister = balance.canister,
			mortar = with(m, {
				range = real.yards * a.mortarStudsPerYard,
				interval = interval,
				radius = m.radius * size,
				maxKills = math.floor(m.maxKills * size ^ 1.5 + 0.5),
			}),
			interval = interval,
			range = real.yards * a.mortarStudsPerYard,
			limberSeconds = limber,
			pace = if GunNames.isCarried(name) then a.carryPace else pace,
		}
	end
	local rs, c = balance.roundShot, balance.canister
	local ball = real.pounds * (real.push or 1) / SIX
	local wide = ball ^ (1 / 3)
	local range = real.yards * a.studsPerYard
	local interval = rs.interval * (2 / real.rounds) ^ a.loadByRate
	return {
		roundShot = with(rs, {
			range = range,
			interval = interval,
			killRadius = rs.killRadius * wide,
			pathLength = rs.pathLength * wide,
			killDecay = rs.killDecay ^ (1 / math.sqrt(ball)),
			maxKills = math.floor(rs.maxKills * math.sqrt(ball) + 0.5),
			traverseDegPerSec = rs.traverseDegPerSec * pace,
		}),
		canister = with(c, {
			range = real.canister * a.studsPerYard,
			balls = math.floor(c.balls * math.sqrt(ball) + 0.5),
			curve = a.canisterCurve,
			farFalloff = a.canisterFar,
		}),
		mortar = balance.mortar,
		interval = interval,
		range = range,
		limberSeconds = limber,
		pace = pace,
	}
end

local built: { [any]: { [string]: Gun } } = setmetatable({}, { __mode = "k" }) :: any

-- What gun `name` does under this balance (nil: Balance's own numbers).
function Ordnance.gun(name: string?, balance: SimTypes.Balance): Gun
	local list = built[balance]
	if list == nil then
		list = {}
		built[balance] = list
	end
	local key = name or ""
	local g = list[key]
	if g == nil then
		g = build(name, balance)
		list[key] = g
	end
	return g
end

function Ordnance.of(r: SimTypes.Regiment, balance: SimTypes.Balance): Gun
	return Ordnance.gun(r.gun, balance)
end

--[[
	Where a mortar battery sets up when its side's start or camp is at (x, z): mortars have no team (the big ones never
	move, and the small one is slow on its crew's arms), so they begin toward the middle, near enough for the field's middle to be well in range, on open ground.
]]
function Ordnance.site(
	name: string?,
	x: number,
	z: number,
	balance: SimTypes.Balance,
	grid: Grid.Grid?,
	clear: number? -- at least this far from it (out of the camp's circle: SpawnZone)
): (number, number)
	if not GunNames.isMortar(name) then
		return x, z
	end
	local d = math.sqrt(x * x + z * z)
	local want = math.min(Ordnance.gun(name, balance).range * 0.8, d - (clear or 0))
	local best = 1
	local need = d - (clear or 0) -- (it has to come at least this near the middle)
	for step = 10, math.max(0, d - want) + (if clear then 150 else 9), 10 do
		local last = step >= d - want + 10
		if last and best * d <= need then
			break -- (only a camp with a wood or a house in the way looks further on)
		end
		local k = (if last then d - step else math.max(d - step, math.min(d, want))) / math.max(d, 1)
		local ground = if grid then Grid.terrainAt(grid, x * k, z * k) else "open"
		if ground ~= "building" and ground ~= "river" and ground ~= "wood" then
			best = k
		end
	end
	return x * best, z * best
end

-- The start of a battery in a battle being built: a mortar set up forward, guns behind their teams, ready to go.
function Ordnance.deploy(spec: any, balance: SimTypes.Balance, grid: Grid.Grid?, clear: number?)
	local name = if spec.role == "Artillery" and spec.arms then GunNames.of(spec.arms.gun) else nil
	if name == nil then
		return
	end
	if GunNames.isMortar(name) then
		spec.x, spec.z = Ordnance.site(name, spec.x, spec.z, balance, grid, clear)
	elseif spec.formation == nil then
		spec.formation = "Limbered"
	end
end

return Ordnance
