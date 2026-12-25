--!strict
--[[
	GunStats (docs/weapon-stats.md "Artillery"): each gun's real figures, and the five 1-100 scores a player is shown.
	Sim/Ordnance turns the same figures into what the gun does in battle, by one rule for all.
	yards: effective with round shot (mortars: the furthest range measured). canister: yards. rounds: a minute.
	pounds: the shot or shell. barrel: pounds, for how easily it moves. push: how hard
	it throws for its weight, against a long gun (the unicorn: a short howitzer with a small charge; an estimate). Sources: tools/arms/weapon_stats.py.
]]

local GunNames = require("./GunNames")

export type Real = { yards: number, canister: number, rounds: number, pounds: number, barrel: number, push: number? }

local GunStats = {}

GunStats.REAL = table.freeze({
	british = { yards = 651, canister = 372, rounds = 2, pounds = 6, barrel = 672 },
	french = { yards = 793, canister = 421, rounds = 2, pounds = 6.5, barrel = 860 },
	austrian = { yards = 459, canister = 405, rounds = 2, pounds = 6, barrel = 900 },
	nine = { yards = 848, canister = 448, rounds = 2, pounds = 9, barrel = 1512 },
	twelve = { yards = 902, canister = 601, rounds = 1, pounds = 12.9, barrel = 2172 },
	austrian12 = { yards = 700, canister = 503, rounds = 1, pounds = 12.1, barrel = 1795 },
	unicorn = { yards = 700, canister = 552, rounds = 1.5, pounds = 18, barrel = 1680, push = 0.6 },
	russian12 = { yards = 700, canister = 503, rounds = 1, pounds = 13, barrel = 1056 },
	mortar = { yards = 1390, canister = 0, rounds = 0.5, pounds = 162, barrel = 2967 },
	teninch = { yards = 2536, canister = 0, rounds = 0.5, pounds = 93, barrel = 1798 },
	royal = { yards = 1175, canister = 0, rounds = 1, pounds = 15.25, barrel = 132 },
}) :: { [string]: Real }

GunStats.BARS = table.freeze({ "Range", "Canister", "Reload", "Power", "Mobility" })

-- A gun's figures by its name ("nine") or its item ("gun_nine"), or nil.
function GunStats.get(gun: any): Real?
	local name = GunNames.of(gun)
	return if name then GunStats.REAL[name] else nil
end

function GunStats.score(gun: any, bar: string): number?
	local g = GunStats.get(gun)
	if g == nil then
		return nil
	end
	local v = if bar == "Range"
		then g.yards / 25
		elseif bar == "Canister" then g.canister / 7
		elseif bar == "Reload" then g.rounds * 25
		elseif bar == "Power" then g.pounds / 1.62
		elseif bar == "Mobility" then 67200 / g.barrel
		else nil
	if v == nil then
		return nil
	end
	return if v == 0 then 0 else math.clamp(math.floor(v + 0.5), 1, 100)
end

-- What the camp and the HUD say of a gun: seconds a full crew takes to load, and how far it reaches, in studs.
-- Display copies of Sim/Ordnance (GunRules.spec keeps them equal).
function GunStats.seconds(gun: any): number
	local g = GunStats.get(gun)
	if g == nil then
		return 15
	end
	return if GunNames.isMortar(gun) then 22 / g.rounds else 15 * (2 / g.rounds) ^ 0.6
end

function GunStats.reach(gun: any): number
	local g = GunStats.get(gun)
	if g == nil then
		return 400
	end
	return g.yards * (if GunNames.isMortar(gun) then 0.3 else 0.6)
end

function GunStats.canisterReach(gun: any): number
	local g = GunStats.get(gun)
	return if g then g.canister * 0.6 else 120
end

return table.freeze(GunStats)
