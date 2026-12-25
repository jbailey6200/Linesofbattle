--!strict
--[[
	Battery (Jeremy Dec 24: "The ui will change for limber and unlimber. And will have a round/canister
	shot option"): a battery's two states and who stands where at its guns.

	- Limbered: the guns hang behind their teams. It moves and can't fire.
	- Unlimbered: the guns are in action. They fire, and turn slowly where they stand, but don't move.
	The regiment's `formation` is the state it is in or going to; while it changes over, `formingTo` is
	set (the men are already walking to their new places) and it neither moves nor fires.
	Guns in action refuse to move until they are told to limber up (Orders.mustLimber); a move given while
	they are limbering waits for it, and they stay limbered on arrival.

	A small mortar (GunNames.CARRIED) has the same two states: Limbered, its crew carry it. The big ones are always
	Unlimbered (Battery.fixed).

	The places come from BatteryDrill. Men belong to their gun by slot (gun k has slots
	(k-1)*n+1 .. k*n) and keep their own place; the men with the least needed places fill the gaps at
	the gun, and a gun with too few men gets some from the fuller one. Pure Luau.
]]

local BatteryDrill = require("./BatteryDrill")
local GunNames = require("../Config/GunNames")
local Ordnance = require("./Ordnance")
local SimTypes = require("./SimTypes")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState

local Battery = {}

Battery.LIMBERED = "Limbered"
Battery.UNLIMBERED = "Unlimbered"
-- (Guards are the first to go: a gun loses its muskets before its crew.)
Battery.FEW = 3 -- a gun with fewer men than this is lent some, while another has two more than it

function Battery.is(formation: string): boolean
	return formation == Battery.LIMBERED or formation == Battery.UNLIMBERED
end

-- A mortar too heavy to move: it stays where it was set up.
function Battery.fixed(r: Regiment): boolean
	return r.gunType == "mortar" and not GunNames.isCarried(r.gun)
end

-- The guns a battery of that strength has.
function Battery.guns(strength: number): number
	return math.max(1, math.floor(strength / BatteryDrill.MEN_PER_GUN))
end

-- Gun k's middle, along the battery's front.
function Battery.gunX(k: number, guns: number): number
	return (k - (guns + 1) / 2) * BatteryDrill.GUN_SPACING
end

-- Which gun of a battery at (x, z) stands at (gx, gz) (a shot's event says where, not which).
function Battery.gunAt(x: number, z: number, facing: number, guns: number, gx: number, gz: number): number
	local along = (gx - x) * math.cos(facing) - (gz - z) * math.sin(facing)
	local best, off = 1, math.huge
	for k = 1, guns do
		local d = math.abs(Battery.gunX(k, guns) - along)
		if d < off then
			best, off = k, d
		end
	end
	return best
end

--[[
	posts(alive, soldiers, guns) -> per gun, the slot at each place (nil: nobody).
	alive has the soldiers' slots first (the bearers after them are ignored).
]]
function Battery.posts(alive: { boolean }, soldiers: number, guns: number): { { [number]: number } }
	local each = math.max(1, math.ceil(soldiers / math.max(guns, 1)))
	local out: { { [number]: number } } = {}
	local counts: { number } = {}
	for k = 1, guns do
		local posts: { [number]: number } = {}
		local n = 0
		for i = 1, each do
			local slot = (k - 1) * each + i
			if slot <= soldiers and alive[slot] then
				posts[i] = slot
				n += 1
			end
		end
		out[k], counts[k] = posts, n
	end
	local function lastOf(posts: { [number]: number }): number?
		for i = each, 1, -1 do
			if posts[i] then
				return i
			end
		end
		return nil
	end
	local function firstGap(posts: { [number]: number }): number?
		for i = 1, each do
			if posts[i] == nil then
				return i
			end
		end
		return nil
	end
	-- Lend men to a gun that is short of them.
	for _ = 1, soldiers do
		local low, high = 1, 1
		for k = 2, guns do
			if counts[k] < counts[low] then
				low = k
			end
			if counts[k] > counts[high] then
				high = k
			end
		end
		if guns < 2 or counts[low] >= Battery.FEW or counts[high] - counts[low] < 2 then
			break
		end
		local from, to = lastOf(out[high]), firstGap(out[low])
		if from == nil or to == nil then
			break
		end
		out[low][to] = out[high][from]
		out[high][from] = nil
		counts[low] += 1
		counts[high] -= 1
	end
	-- Serve the gun first: the last man takes the first empty place among those that serve it.
	for k = 1, guns do
		local posts = out[k]
		for i = 1, math.min(BatteryDrill.SERVING, each) do
			if posts[i] == nil then
				local from = lastOf(posts)
				if from == nil or from < i then
					break
				end
				posts[i] = posts[from]
				posts[from] = nil
			end
		end
	end
	return out
end

-- The guards' slots (they carry muskets, Fire), those not called to the guns.
function Battery.guards(r: Regiment): { number }
	local out: { number } = {}
	for _, posts in Battery.posts(r.alive, r.startingStrength, #r.gunReload) do
		for i = BatteryDrill.FIRST_GUARD, BatteryDrill.MEN_PER_GUN do
			if posts[i] then
				table.insert(out, posts[i])
			end
		end
	end
	table.sort(out)
	return out
end

-- The men who fight from the saddle when the guns are reached (Jeremy Dec 24), and by slot too: whether he
-- serves a gun (nil: a guard).
function Battery.riders(
	alive: { boolean },
	soldiers: number,
	guns: number
): ({ [number]: boolean }, { [number]: boolean })
	local riders: { [number]: boolean } = {}
	local crew: { [number]: boolean } = {}
	for _, posts in Battery.posts(alive, soldiers, guns) do
		for _, place in BatteryDrill.RIDERS do
			if posts[place] then
				riders[posts[place]] = true
			end
		end
		for place = 1, BatteryDrill.SERVING do
			if posts[place] then
				crew[posts[place]] = true
			end
		end
	end
	return riders, crew
end

-- How many men gun k has left (nobody: it can't fire).
function Battery.crew(posts: { [number]: number }): number
	local n = 0
	for _ in posts do
		n += 1
	end
	return n
end

-- How fast a gun loads with that many men: 1 with the full SERVING, less with fewer.
function Battery.loadRate(crew: number, full: number): number
	return math.min(1, crew / math.max(1, math.min(BatteryDrill.SERVING, full)))
end

export type Vec = { x: number, z: number }

-- Slot positions (Formations.layout calls it). The bearers stand between the guns, behind the crews. gun: its name.
function Battery.layout(
	formation: string,
	alive: { boolean },
	bearers: number,
	guns: number,
	gun: string?
): { [number]: Vec }
	local carried = GunNames.isCarried(gun)
	local soldiers = #alive - bearers
	local places: { Vec } = if formation == Battery.LIMBERED then BatteryDrill.Limbered else BatteryDrill.Unlimbered
	local out: { [number]: Vec } = {}
	for k, posts in Battery.posts(alive, soldiers, guns) do
		local gx = Battery.gunX(k, guns)
		for i, slot in posts do
			-- (More men a gun than places: they stand in twos behind.)
			local p = BatteryDrill.place(formation == Battery.LIMBERED, i, gx, carried)
				or { x = if i % 2 == 0 then 2.6 else -2.6, z = places[#places].z + 5 * ((i - #places + 1) // 2) }
			out[slot] = { x = gx + p.x, z = p.z }
		end
	end
	for b = 1, bearers do
		if alive[soldiers + b] then
			out[soldiers + b] = { x = (b - (bearers + 1) / 2) * 3, z = 17 }
		end
	end
	return out
end

-- Starts the change to `to` (nothing if that is its state). Turned back half way, it takes as long as
-- it had spent. Returns true if it began.
function Battery.change(state: BattleState, r: Regiment, to: SimTypes.SimFormation): boolean
	if r.formation == to then
		return false
	end
	local seconds = Ordnance.of(r, state.balance).limberSeconds * r.stats.discipline
	if r.formingTo ~= nil then
		seconds = math.clamp(seconds - ((r.formingUntil or state.time) - state.time), 0, seconds)
	end
	r.formation = to
	r.formingTo, r.formingUntil = to, state.time + seconds
	return true
end

-- Whether its guns can fire now: in action, and not limbering up or unlimbering.
function Battery.inAction(r: Regiment): boolean
	return r.formation ~= Battery.LIMBERED and r.formingTo == nil
end

return Battery
