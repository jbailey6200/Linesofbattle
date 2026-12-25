--!strict
-- The guns' names (Config/GunKit has their models), in the order a player picks from.
local GunNames = {}

GunNames.ORDER = {
	"british",
	"french",
	"austrian",
	"nine",
	"twelve",
	"austrian12",
	"unicorn",
	"russian12",
	"mortar",
	"teninch",
	"royal",
}

-- They throw bombs (Sim/Artillery) and have no team or limber.
GunNames.MORTARS = { mortar = true, teninch = true, royal = true } :: { [string]: boolean }

function GunNames.isMortar(gun: string?): boolean
	return gun ~= nil and GunNames.MORTARS[gun] == true
end

return GunNames
