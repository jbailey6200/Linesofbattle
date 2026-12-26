--!strict
--[[
	CampRings: the circles of spawn protection round every camp (Sim/SpawnZone), as dashes on the grass in the
	colour of the side whose camps they are. The server lists them in the workspace attribute "SpawnZone" (none:
	no circles). Unseen walls on the enemy's circles stop my own officer there as his men are.
	CampRings.dashes is pure and tested; the parts are laid once a battle.
]]

local CampRings = {}

CampRings.DASH = 9 -- studs of line, and as much gap
CampRings.WALLS = 24 -- sides of the wall round an enemy's circle
local THICK = 1.6
local RAISE = 0.35 -- studs over the grass
local WALL_HIGH = 60

export type Dash = { x: number, z: number, angle: number } -- its middle, and where on the circle (radians)

-- The dashes of a circle, those off the ground (past ±half) left out.
function CampRings.dashes(cx: number, cz: number, radius: number, half: number): { Dash }
	local out: { Dash } = {}
	local n = math.max(3, math.floor(2 * math.pi * radius / (CampRings.DASH * 2)))
	for k = 0, n - 1 do
		local a = 2 * math.pi * k / n
		local x, z = cx + math.sin(a) * radius, cz + math.cos(a) * radius
		if math.abs(x) <= half and math.abs(z) <= half then
			table.insert(out, { x = x, z = z, angle = a })
		end
	end
	return out
end

local folder: Folder? = nil
local laid = ""

local function part(parent: Instance, size: Vector3, at: CFrame): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = at
	p.Parent = parent
	return p
end

-- Lays the circles on map's ground, or takes them up (zones nil). key: what they are laid for; the same key is no work.
-- side: mine (nil: none, so no walls).
function CampRings.show(key: string, map: any, zones: any, side: number?, colour: (side: number) -> Color3)
	if key == laid then
		return
	end
	laid = key
	if folder then
		folder:Destroy()
		folder = nil
	end
	if zones == nil then
		return
	end
	local radius: number = zones.radius
	local f = Instance.new("Folder")
	f.Name = "CampRings"
	folder = f
	for owner, camps in zones.camps do
		for _, c in camps do
			for _, d in CampRings.dashes(c.x, c.z, radius, map.HALF) do
				-- Along the circle, lying on the slope.
				local tx, tz = math.cos(d.angle) * CampRings.DASH / 2, -math.sin(d.angle) * CampRings.DASH / 2
				local a = Vector3.new(d.x - tx, map.height(d.x - tx, d.z - tz) + RAISE, d.z - tz)
				local b = Vector3.new(d.x + tx, map.height(d.x + tx, d.z + tz) + RAISE, d.z + tz)
				local p = part(f, Vector3.new(THICK, 0.2, CampRings.DASH), CFrame.lookAt((a + b) / 2, b))
				p.Name = "Dash"
				p.Color = colour(owner)
				p.Material = Enum.Material.Neon
				p.Transparency = 0.35
			end
			if side and owner ~= side then
				local wide = 2 * radius * math.tan(math.pi / CampRings.WALLS)
				for k = 0, CampRings.WALLS - 1 do
					local a = 2 * math.pi * k / CampRings.WALLS
					local x, z = c.x + math.sin(a) * radius, c.z + math.cos(a) * radius
					local at = CFrame.new(x, map.height(x, z), z) * CFrame.Angles(0, a, 0)
					local p = part(f, Vector3.new(wide, WALL_HIGH, 1), at)
					p.Name = "Wall"
					p.Transparency = 1
					p.CanCollide = true
				end
			end
		end
	end
	f.Parent = workspace
end

return CampRings
