--!strict
-- Render/Guns with stand-ins for the engine: the pieces it moves are where the gun's measures say, in every phase.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local GunClips = require("../src/client/Render/Anim/GunClips")
local GunDrill = require("../src/client/Render/Anim/GunDrill")
local GunTrain = require("../src/client/Render/Anim/GunTrain")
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
		script = {
			Parent = {
				Anim = { GunClips = "GunClips", GunDrill = "GunDrill", GunTrain = "GunTrain" },
				Horses = "Horses",
			},
		},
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

local Kit = run("src/shared/Config/GunKit.luau", { ["./GunNames"] = require("../src/shared/Config/GunNames") })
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
	GunTrain = GunTrain,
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
		for _, name in Kit.ORDER do
			if Kit.guns[name].limber == "" then
				continue
			end
			t.it(`the {name} gun points the way the battery faces, and hangs on its limber on the road`, function()
				local kit = Kit.guns[name]
				local out = drawn(name, { phase = "Unlimbered", t = 60, reload = 15, side = 1 }, 0)
				-- facing 0 is +Z in the world
				t.expect(math.abs(out.muzzle.Position.X - 30) < 0.01).toBe(true)
				local ahead = -kit.trunnion.Z - kit.muzzle.Z
				t.expect(math.abs(out.muzzle.Position.Z - (-20 + ahead)) < 0.02).toBe(true)
				t.expect(ahead > 2.5 and ahead < 5).toBe(true)
				t.expect(math.abs(out.muzzle.Position.Y - 3.95) < 0.15).toBe(true)
				local _, by = drawn(name, { phase = "Limbered", t = 9, reload = 15, side = 1 }, 0.7)
				local carriage = by[kit.carriage] * CFrame.new(Kit.items[kit.carriage].middle):Inverse()
				local limber = by[kit.limber] * CFrame.new(Kit.items[kit.limber].middle):Inverse()
				t.expect((carriage * kit.eye - limber * kit.pintle).Magnitude < 0.06).toBe(true)
			end)
		end
		for name, own in
			{
				mortar = { crew = 6, inside = 11.2, shell = "mortar_shell", store = "mortar_pile", platform = true },
				teninch = { crew = 6, inside = 11.2, shell = "mortar_shell", store = "mortar_pile", platform = true },
				royal = {
					crew = 4,
					inside = 9.2,
					shell = "mortar_royal_shell",
					store = "mortar_royal_box",
					platform = false,
				},
			}
		do
			t.it(`the {name} stands ready, a bomb goes in at its mouth, and its tools come and go`, function()
				local kit = Kit.guns[name]
				local out, by = drawn(name, { phase = "Unlimbered", t = 60, reload = 15, side = 1 }, 0)
				t.expect(by.limber_british_body).toBe(nil)
				t.expect(by[own.store] ~= nil and (by.mortar_platform ~= nil) == own.platform).toBe(true)
				t.expect(math.abs(out.muzzle.Position.X - 30) < 0.01).toBe(true)
				-- up and ahead, at 45 degrees
				local up = out.muzzle.Position.Y - (kit.bed.Y + kit.trunnion.Y)
				t.expect(up > 0.8 and math.abs(out.muzzle.Position.Z + 20 - up) < 0.02).toBe(true)
				for place = 1, own.crew do
					t.expect(#out.men[place].joints).toBe(15)
				end
				-- inside: when the bomb is in the mouth
				local whole = GunClips.seconds("load", name)
				local down, parts = drawn(
					name,
					{ phase = "Unlimbered", t = 60, since = own.inside + 0.4, reload = whole + 0.8, side = 1 },
					0
				)
				local scale = kit.tools.shell or Vector3.one
				local bomb = parts[own.shell] * CFrame.new(Kit.items[own.shell].middle * scale):Inverse()
				t.expect((bomb.Position - down.muzzle.Position).Magnitude < 1.2).toBe(true)
				t.expect(math.abs(bomb.Position.X - 30) < 0.05).toBe(true)
				t.expect(kit.limber).toBe("")
			end)
		end
		t.it("the small mortar is carried off the ground, and let down when its crew fight or run", function()
			local gun = Guns.new("royal", 1, 1)
			local state: any = { phase = "Limbered", t = 9, reload = 22, side = 1, walked = 5, march = 1 }
			local function step(loose: any): (any, { [string]: any })
				local parts, cframes = {}, {}
				local plan = GunDrill.plan(state, Kit.guns.royal)
				local out = Guns.draw(gun, plan, 30, -20, 0, false, 0.1, parts, cframes, loose)
				local by: { [string]: any } = {}
				for i, p in parts do
					by[p.Name] = cframes[i].Position - Kit.items[p.Name].middle
				end
				return out, by
			end
			step(nil)
			local out, by = step(nil)
			t.expect(by.mortar_royal_bed.Y).toBeNear(1.45, 0.1)
			t.expect(by.mortar_royal_box.Y).toBeNear(1.5, 0.1)
			t.expect(#out.men[5].joints).toBe(15)
			t.expect(by.gun_sponge ~= nil and by.gun_portfire ~= nil).toBe(true) -- still in their hands
			for _ = 1, 10 do
				_, by = step({ ridden = {}, left = false, down = true })
			end
			t.expect(by.mortar_royal_bed.Y).toBeNear(0, 0.01)
			t.expect(by.mortar_royal_box.Y).toBeNear(0, 0.01)
			for _ = 1, 10 do
				out, by = step(nil) -- and up again
			end
			t.expect(by.mortar_royal_bed.Y).toBeNear(1.45, 0.1)
			out, by = step({ ridden = {}, left = true })
			t.expect(by.mortar_royal_bed.Y).toBeNear(0, 0.01)
			t.expect(out.men[1]).toBe(nil)
		end)

		t.it("a bigger gun's tools are bigger, and its rope pulls at the axle's end", function()
			local gun = Guns.new("twelve", 1, 1)
			local parts, cframes
			for _ = 1, 2 do
				parts, cframes = {}, {}
				local state = {
					phase = "Unlimbered",
					t = 60,
					since = 2.4,
					reload = GunClips.seconds("load", "twelve") + 0.8,
					side = 1,
				}
				Guns.draw(gun, GunDrill.plan(state, Kit.guns.twelve), 0, 0, math.pi, false, 1 / 30, parts, cframes)
			end
			local found = 0
			for i, p in parts do
				if p.Name == "gun_sponge" then
					local long = p.Size.Z / Kit.items.gun_sponge.size.Z
					t.expect(long > 1.3 and long < 1.4).toBe(true)
				elseif p.Name == "gun_rope" then
					local hook = cframes[i] * CFrame.new(Kit.items.gun_rope.middle):Inverse()
					t.expect(math.abs(math.abs(hook.Position.X) - 3.95) < 0.1).toBe(true)
					found += 1
				end
			end
			t.expect(found).toBe(2)
		end)
		t.it("a rider takes his horse out of the team and it comes home; broken, the gun is left behind", function()
			local kit = Kit.guns.british
			local gun = Guns.new("british", 1, 1)
			local function draw(phase: string, z: number, loose: any?): (any, { [string]: any })
				local parts, cframes = {}, {}
				local state = { phase = phase, t = 60, reload = 15, side = 1 }
				local out = Guns.draw(gun, GunDrill.plan(state, kit), 0, z, 0, false, 1 / 30, parts, cframes, loose)
				local by: { [string]: any } = {}
				for i, p in parts do
					by[p.Name] = cframes[i]
				end
				return out, by
			end
			local _, before
			for _ = 1, 3 do
				_, before = draw("Unlimbered", 0)
			end
			local home = gun.at[3].z
			local out = draw("Unlimbered", 0, { ridden = { [3] = { x = 5, z = 9, yaw = 1 } }, left = false })
			t.expect(math.abs(out.saddles[3].Position.X - 5) < 0.1).toBe(true)
			t.expect(math.abs(out.saddles[3].Position.Z - 9) < 0.1).toBe(true)
			t.expect(math.abs(out.men[7].root.Position.Z - home) < 1).toBe(true) -- his place is still by the team
			draw("Unlimbered", 0)
			t.expect(gun.at[3].away).toBe(true)
			for _ = 1, 150 do
				draw("Unlimbered", 0)
			end
			t.expect(gun.at[3].away).toBe(false)
			t.expect(math.abs(gun.at[3].z - home) < 0.1).toBe(true)
			local after
			for i = 1, 200 do
				_, after = draw("Limbered", -i * 11 / 30, { ridden = {}, left = true })
			end
			t.expect((after[kit.carriage].Position - before[kit.carriage].Position).Magnitude < 0.01).toBe(true)
			t.expect((after[kit.limber].Position - before[kit.limber].Position).Magnitude > 20).toBe(true)
			_, after = draw("Limbered", -80)
			t.expect((after[kit.carriage].Position - before[kit.carriage].Position).Magnitude > 40).toBe(true)
		end)
		t.it("everyone of the crew has a place and his joints in action, and the drivers ride", function()
			local out = drawn("austrian", { phase = "Unlimbered", t = 60, since = 5, reload = 15, side = 1 }, 2)
			for place = 1, 6 do
				t.expect(#out.men[place].joints).toBe(15)
			end
			t.expect(#(out.men[7].joints :: any)).toBe(15)
			local road = drawn("austrian", { phase = "Limbered", t = 60, reload = 15, side = 1 }, 2)
			for place = 1, 4 do
				t.expect(road.men[place].root.Position.Y > 4).toBe(true) -- on the bench
			end
			t.expect(road.men[5]).toBe(nil) -- he runs beside it, where the rules have him
			t.expect(#(road.men[6].joints :: any)).toBe(15)
		end)
	end)
end
