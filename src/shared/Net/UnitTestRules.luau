--!strict
--[[
	UnitTestRules: the unit testing ground's rules as plain Luau (Jeremy Dec 23: "Let's clear our AI
	decisions and just build and test the unit types"). No Roblox APIs, so Lune tests it
	(tests/UnitTest.spec.luau); server/Util/UnitTestMode is its server side. Only the server uses it
	(it sits by OrderRules so both Lune and Roblox find Sim/Formations by a relative require).
	- battle: the one switch that turns every AI decision off (no planner, pairs, Odds plans, horse
	  plan, nodes, camps). A regiment without orders stands, keeps its facing and fires at what is in
	  range and arc (the Sim's own standing fire).
	- setup / roster: what a Start request may ask for (Line, Light, Cavalry or Artillery, 1 or 2 of each) and
	  where they stand: GAP studs apart on the middle line, facing each other.
	- enemyOrders: the panel's enemy buttons as Sim orders.
	- limits: Start/Reset and the buttons, per player.
]]

local Formations = require("../Sim/Formations")
local GunNames = require("../Config/GunNames")

local UnitTest = {}

UnitTest.KINDS = table.freeze({ "Line", "Light", "Cavalry", "Artillery" })
UnitTest.ORDERS = table.freeze({ "stand", "hold", "walk", "run", "charge", "square", "column", "line" })
UnitTest.GAP = 250 -- studs between the two fronts at the start
UnitTest.SIDE_ROOM = 30 -- studs between two regiments of one side, flank to flank
UnitTest.HORSE = 30 -- men in a regiment of cavalry (as HoldMode)
UnitTest.GUNNERS = 20 -- men in a battery (two guns)
UnitTest.MAX_COUNT = 2

-- Rate limits (RateLimiter configs): Start/Reset once in 2 s; the other buttons 8 in 2 s.
UnitTest.START_LIMIT = table.freeze({ maxRequests = 1, windowSeconds = 2 })
UnitTest.BUTTON_LIMIT = table.freeze({ maxRequests = 8, windowSeconds = 2 })

-- The formations each kind may take (as OrderRules has them). The "Line" button gives light
-- infantry its open order, Loose.
local FORMATIONS: { [string]: { string } } = {
	Line = { "Line", "Column", "Square" },
	Light = { "Loose", "Column" }, -- skirmishers: no square
	Cavalry = { "Line", "Column", "Wedge" },
	Artillery = { "Limbered", "Unlimbered" }, -- the Column button limbers up, Line unlimbers
}

-- What the test's riders carry, both sides (Dec 24): Config/Arms slot -> item. Sabre: nothing special.
UnitTest.RIDERS = table.freeze({ "Sabre", "Lance", "Pistols" })
local RIDERS_ARMS: { [string]: { [string]: string } } = {
	Lance = { blade = "lance_french" },
	Pistols = { blade = "side_sabre", pistol = "pist_american" },
}

-- What the test's batteries serve, both sides: a name of Config/GunNames (all 6- and 12-pounders fire alike for now;
-- the mortars throw bombs, Sim/Artillery).
export type Setup = {
	mine: string,
	mineCount: number,
	enemy: string,
	enemyCount: number,
	riders: string?,
	guns: string?,
}

-- A unit kind from the client, or nil.
function UnitTest.kind(v: any): string?
	if type(v) ~= "string" then
		return nil
	end
	return if table.find(UnitTest.KINDS, v) then v else nil
end

-- A count from the client (1 or 2), or nil.
function UnitTest.count(v: any): number?
	if type(v) ~= "number" or v ~= v or v ~= math.floor(v) or v < 1 or v > UnitTest.MAX_COUNT then
		return nil
	end
	return v
end

-- A Start request's arguments, checked; nil if any is wrong.
function UnitTest.setup(mine: any, mineCount: any, enemy: any, enemyCount: any, riders: any, guns: any): Setup?
	local a, an, b, bn =
		UnitTest.kind(mine), UnitTest.count(mineCount), UnitTest.kind(enemy), UnitTest.count(enemyCount)
	if a == nil or an == nil or b == nil or bn == nil then
		return nil
	end
	if riders ~= nil and (type(riders) ~= "string" or not table.find(UnitTest.RIDERS, riders)) then
		return nil
	end
	if guns ~= nil and (type(guns) ~= "string" or not table.find(GunNames.ORDER, guns)) then
		return nil
	end
	return { mine = a, mineCount = an, enemy = b, enemyCount = bn, riders = riders, guns = guns }
end

UnitTest.DEFAULT = table.freeze({ mine = "Line", mineCount = 1, enemy = "Line", enemyCount = 1 }) :: Setup

-- One of the panel's enemy order names, or nil.
function UnitTest.orderName(v: any): string?
	if type(v) ~= "string" then
		return nil
	end
	return if table.find(UnitTest.ORDERS, v) then v else nil
end

-- The regiments of a setup. Side 1 (the player's) in the south facing north, side 2 GAP studs north
-- facing south. Ids: side 1 gets 1 and 3, side 2 gets 2 and 4 (the player commands 1).
function UnitTest.roster(s: Setup, footStrength: number, tiers: { number }?): { any }
	local specs = {}
	local half = UnitTest.GAP / 2
	local function strengthOf(kind: string): number
		return if kind == "Cavalry"
			then UnitTest.HORSE
			elseif kind == "Artillery" then UnitTest.GUNNERS
			else footStrength
	end
	-- Two of a side stand this far apart, middle to middle: the wider kind's front and some room,
	-- the same on both sides so the 1st faces the 2nd and the 3rd the 4th.
	local apart = 140
	for _, kind in { s.mine, s.enemy } do
		local open = Formations.openFor(kind)
		local front = Formations.defaultFiles(open, strengthOf(kind)) * Formations.fileSpacing(open)
		apart = math.max(apart, front + UnitTest.SIDE_ROOM)
	end
	for side = 1, 2 do
		local kind = if side == 1 then s.mine else s.enemy
		local n = if side == 1 then s.mineCount else s.enemyCount
		local strength = strengthOf(kind)
		for k = 1, n do
			local x = if n == 1 then 0 else (k - 1.5) * apart
			table.insert(specs, {
				id = (k - 1) * 2 + side,
				side = side,
				role = kind,
				strength = strength,
				x = x, -- face to face: the 1st across from the 2nd, the 3rd from the 4th
				z = if side == 1 then -half else half,
				facing = if side == 1 then 0 else math.pi,
				arms = if kind == "Cavalry" and s.riders
					then RIDERS_ARMS[s.riders]
					elseif kind == "Artillery" and s.guns then { gun = s.guns } -- (for drawing it)
					else nil,
				gunType = if kind == "Artillery" and GunNames.isMortar(s.guns) then "mortar" else nil,
				tier = if tiers then tiers[side] else nil,
			})
		end
	end
	return specs
end

-- The ids of each side in a roster (or a battle's regiments).
function UnitTest.ids(list: { any }): ({ number }, { number })
	local mine, enemy = {}, {}
	for _, r in list do
		table.insert(if r.side == 1 then mine else enemy, r.id)
	end
	table.sort(mine)
	table.sort(enemy)
	return mine, enemy
end

--[[
	The switch: a battle config (Sim/Battle) with every AI decision taken out. No AI hook (so no
	planner, pairs, Odds bands, horse plan or score-chasing), no Take and Hold nodes, no camps (a
	regiment wiped out stays out until Reset), and nobody counted as a person for the Odds.
]]
function UnitTest.battle(config: any)
	config.ai = nil
	config.hold = nil
	config.camps = nil
	config.isHuman = nil
end

local function byId(state: any, id: number): any
	for _, r in state.regiments do
		if r.id == id then
			return r
		end
	end
	return nil
end

local function alive(r: any): boolean
	return r.strength > 0 and r.moraleState ~= "Spent"
end

-- The nearest standing regiment of the other side to r, or nil.
function UnitTest.nearestFoe(state: any, r: any): any
	local best, bestD = nil, math.huge
	for _, e in state.regiments do
		if e.side ~= r.side and alive(e) then
			local d = (e.x - r.x) ^ 2 + (e.z - r.z) ^ 2
			if d < bestD then
				best, bestD = e, d
			end
		end
	end
	return best
end

export type Issued = { id: number, order: any }

--[[
	A panel button as Sim orders for each regiment in `ids` (the enemy regiments no player
	commands). "Charge me" also returns the ids that should charge once in reach (they walk in until
	then; UnitTestMode gives the charge). Formations a kind can't take are skipped.
]]
function UnitTest.enemyOrders(state: any, name: string, ids: { number }): ({ Issued }, { number })
	local out: { Issued } = {}
	local charging: { number } = {}
	local function give(id: number, order: any)
		table.insert(out, { id = id, order = order })
	end
	for _, id in ids do
		local r = byId(state, id)
		if r and alive(r) then
			local foe = UnitTest.nearestFoe(state, r)
			if name == "stand" then
				give(id, { kind = "Halt" })
				give(id, { kind = "FireMode", holdFire = false })
			elseif name == "hold" then
				give(id, { kind = "FireMode", holdFire = true })
			elseif name == "walk" or name == "run" or name == "charge" then
				if foe then
					give(id, { kind = "Pace", run = name == "run" })
					local facing = math.atan2(foe.x - r.x, foe.z - r.z)
					give(id, { kind = "Move", x = foe.x, z = foe.z, facing = facing })
					if name == "charge" then
						table.insert(charging, id)
					end
				end
			else
				local formation = if name == "square"
					then "Square"
					elseif r.role == "Artillery" then (if name == "column" then "Limbered" else "Unlimbered")
					elseif name == "column" then "Column"
					elseif r.role == "Light" then "Loose"
					else "Line"
				if table.find(FORMATIONS[r.role] or {}, formation) then
					give(id, { kind = "Formation", formation = formation })
				end
			end
		end
	end
	return out, charging
end

return UnitTest
