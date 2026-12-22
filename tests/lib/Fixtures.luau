--!strict
-- Shared helpers for the Sim specs: the real Balance table and quick regiment builders.
local Balance = require("../../src/server-storage/Balance")
local RegimentSim = require("../../src/shared/Sim/RegimentSim")
local SimTypes = require("../../src/shared/Sim/SimTypes")

local Fixtures = {}

-- The specs written for the morale model keep it on; Balance itself has it off (Jeremy Dec 22).
local withMorale = table.clone(Balance :: any)
withMorale.morale = table.clone((Balance :: any).morale)
withMorale.morale.enabled = true
Fixtures.balance = withMorale :: SimTypes.Balance
Fixtures.realBalance = (Balance :: any) :: SimTypes.Balance

-- A regiment whose front-rank center is at (x, z), facing `facing` radians (0 = +z).
function Fixtures.regiment(
	id: number,
	side: number,
	x: number,
	z: number,
	facing: number,
	opts: { [string]: any }?
): SimTypes.Regiment
	local o = opts or {}
	return RegimentSim.new({
		id = id,
		side = side,
		role = o.role,
		weapon = o.weapon,
		formation = o.formation,
		strength = o.strength or 80,
		x = x,
		z = z,
		facing = facing,
		guns = o.guns,
	}, Fixtures.balance.morale.start)
end

-- A copy of the Balance with some values replaced (one level deep: group.key = value).
function Fixtures.balanceWith(overrides: { [string]: { [string]: any } }): SimTypes.Balance
	local copy = table.clone(Balance :: any)
	for group, values in overrides do
		local g = table.clone(copy[group])
		for k, v in values do
			g[k] = v
		end
		copy[group] = g
	end
	return copy :: SimTypes.Balance
end

return Fixtures
