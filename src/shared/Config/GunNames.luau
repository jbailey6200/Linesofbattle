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

-- A gun's item id in a regiment's arms (Config/Arms) is its name with this before it.
GunNames.PREFIX = "gun_"

-- The name of a gun given by its name or its item id; nil if there is none such.
function GunNames.of(gun: any): string?
	if type(gun) ~= "string" then
		return nil
	end
	local name = if string.sub(gun, 1, 4) == GunNames.PREFIX then string.sub(gun, 5) else gun
	return if table.find(GunNames.ORDER, name) then name else nil
end

function GunNames.isMortar(gun: string?): boolean
	local name = GunNames.of(gun)
	return name ~= nil and GunNames.MORTARS[name] == true
end

return GunNames
