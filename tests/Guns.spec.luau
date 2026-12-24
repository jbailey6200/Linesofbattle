--!strict
-- Render/Guns with stand-ins for the engine: the pieces it moves are where the gun's measures say, in every phase.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local GunClips = require("../src/client/Render/Anim/GunClips")
local GunDrill = require("../src/client/Render/Anim/GunDrill")
local TestKit = require("./lib/TestKit")

local CFrame, Vector3 = roblox.CFrame, roblox.Vector3

local function run(path: string, modules: any): any
	local env = {
		CFrame = CFrame,
		Vector3 = Vector3,
		Color3 = roblox.Color3,
		Enum = roblox.Enum,
		Instance = {
			new = function(class: string)
				return (roblox.Instance.new :: any)(class)
			end,
		},
		Content = {
			fromUri = function(uri: string)
				return uri
			end,
		},
		task = {
			spawn = function(f: any)
				f()
			end,
		},
		workspace = roblox.Instance.new("Folder"),
		script = { Parent = { Anim = { GunClips = "GunClips", GunDrill = "GunDrill" }, Horses = "Horses" } },
		game = {
			GetService = function(_, name: string): any
				if name == "AssetService" then
					return {
						CreateMeshPartAsync = function()
							return roblox.Instance.new("MeshPart")
						end,
					}
				end
				return { Shared = { Config = { GunKit = "GunKit" }, Maps = { Current = "Current" } } }
			end,
		},
		require = function(name: string)
			return modules[name]
		end,
	}
	return luau.load(fs.readFile(path), { debugName = path, environment = env :: any })()
end

local Kit = run("src/shared/Config/GunKit.luau", {})
for id, item in Kit.items do
	item.mesh = id
end
for id in Kit.paints do
	Kit.paints[id] = "rbxassetid://1"
end

local function horse(): any
	local model, root, torso = roblox.Instance.new("Model"), roblox.Instance.new("Part"), roblox.Instance.new("Part")
	torso.Size = Vector3.new(1.85, 2, 5)
	torso.CFrame = CFrame.new(0, 0.6, 0)
	return { model = model, root = root, torso = torso }
end
local Horses = {
	acquire = horse,
	release = function() end,
	animate = function() end,
	stand = function(_, x: number, z: number, yaw: number)
		return CFrame.new(x, 2.8, z) * CFrame.Angles(0, yaw + math.pi, 0)
	end,
	seat = function(_, cf: any)
		return cf * CFrame.new(0, 1.9, 0)
	end,
}
local Guns = run("src/client/Render/Guns.luau", {
	GunKit = Kit,
	GunClips = GunClips,
	GunDrill = GunDrill,
	Horses = Horses,
	Current = {
		height = function()
			return 0
		end,
	},
})

local function drawn(name: string, state: any, facing: number): (any, { [string]: any })
	local gun = Guns.new(name, 1, 1)
	local out, parts, cframes
	for _ = 1, 2 do -- the first asks for the meshes
		parts, cframes = {}, {}
		out = Guns.draw(gun, GunDrill.plan(state, Kit.guns[name]), 30, -20, facing, false, 1 / 30, parts, cframes)
	end
	local by: { [string]: any } = {}
	for i, p in parts do
		by[p.Name] = cframes[i]
	end
	return out, by
end

return function(t: TestKit.Kit)
	t.describe("Guns", function()
		for name in Kit.guns do
			t.it(`the {name} gun points the way the battery faces, and hangs on its limber on the road`, function()
				local kit = Kit.guns[name]
				local out = drawn(name, { phase = "Unlimbered", t = 60, reload = 15, side = 1 }, 0)
				-- facing 0 is +Z in the world
				t.expect(math.abs(out.muzzle.Position.X - 30) < 0.01).toBe(true)
				t.expect(out.muzzle.Position.Z > -20 + 3 and out.muzzle.Position.Z < -20 + 4).toBe(true)
				t.expect(math.abs(out.muzzle.Position.Y - 3.95) < 0.15).toBe(true)
				local _, by = drawn(name, { phase = "Limbered", t = 9, reload = 15, side = 1 }, 0.7)
				local carriage = by[kit.carriage] * CFrame.new(Kit.items[kit.carriage].middle):Inverse()
				local limber = by[kit.limber] * CFrame.new(Kit.items[kit.limber].middle):Inverse()
				t.expect((carriage * kit.eye - limber * kit.pintle).Magnitude < 0.06).toBe(true)
			end)
		end
		t.it("everyone of the crew has a place and his joints in action, and the drivers ride", function()
			local out = drawn("austrian", { phase = "Unlimbered", t = 60, since = 5, reload = 15, side = 1 }, 2)
			for place = 1, 6 do
				t.expect(#out.men[place].joints).toBe(15)
			end
			t.expect(out.men[7].joints).toBe(nil)
			local road = drawn("austrian", { phase = "Limbered", t = 60, reload = 15, side = 1 }, 2)
			for place = 1, 4 do
				t.expect(road.men[place].root.Position.Y > 4).toBe(true) -- on the bench
			end
			t.expect(road.men[5]).toBe(nil) -- he runs beside it, where the rules have him
			t.expect(road.men[6].joints).toBe(nil)
		end)
	end)
end
