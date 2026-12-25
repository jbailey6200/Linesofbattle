--!strict
-- Guns against mounted men (Jeremy Dec 25: "we need to handle artillery hitting horse mounted").
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local Combat = require("../src/shared/Sim/Combat")
local HorseHit = require("../src/client/Render/Anim/HorseHit")
local SimTypes = require("../src/shared/Sim/SimTypes")
local TestKit = require("./lib/TestKit")

local B: SimTypes.Balance = Balance :: any
local GRAVITY, SEAT, LYING, BARREL = 196.2, 6.8, 1, 1.6 -- (as RiderFall.spec)

local function each(fn: (hit: HorseHit.Hit, x: number, z: number, speed: number, seed: number) -> ())
	for _, cause in { "ball", "shell", "canister" } do
		for deg = 0, 315, 45 do
			for seed = 1, 20 do
				local a = math.rad(deg + 10)
				fn(
					{ cause = cause :: any, dirX = math.sin(a), dirZ = math.cos(a), near = (seed % 5) / 4 },
					0,
					1,
					(seed % 3) * 14,
					seed
				)
			end
		end
	end
end

return function(t: TestKit.Kit)
	t.describe("HorseHit", function()
		t.it("the rider comes down clear of his horse, on the side away from the one it rolls to", function()
			each(function(hit, x, z, speed, seed)
				local f = HorseHit.fate(hit, x, z, speed, seed)
				local left = f.vx * z - f.vz * x
				local down = (f.vy + math.sqrt(f.vy ^ 2 + 2 * GRAVITY * (SEAT - LYING))) / GRAVITY
				t.expect(left * -f.side * down > BARREL + 1).toBe(true)
			end)
		end)

		t.it("he is thrown the way the shot flew, hardest beside a bomb", function()
			each(function(hit, x, z, _, seed)
				local f = HorseHit.fate(hit, x, z, 0, seed)
				t.expect(f.vx * hit.dirX + f.vz * hit.dirZ > 8).toBe(true)
			end)
			local function push(near: number): number
				local f = HorseHit.fate({ cause = "shell", dirX = 1, dirZ = 0, near = near }, 0, 1, 0, 3)
				return math.sqrt(f.vx ^ 2 + f.vy ^ 2 + f.vz ^ 2)
			end
			t.expect(push(1) > push(0.5) and push(0.5) > push(0)).toBe(true)
		end)

		t.it("some horses go down with him and some run off, and beside a bomb all go down", function()
			for _, cause in { "ball", "canister", "shell" } do
				local down = 0
				for slot = 1, 20 do
					local hit: any = { cause = cause, dirX = 1, dirZ = 0, near = if cause == "shell" then 0.3 else 0 }
					down += if HorseHit.fate(hit, 0, 1, 0, slot).down then 1 else 0
					hit.near = 1
					if cause == "shell" then
						t.expect(HorseHit.fate(hit, 0, 1, 0, slot).down).toBe(true)
					end
				end
				t.expect(down >= 9 and down <= 16).toBe(true)
			end
		end)
	end)

	t.describe("Guns and horses (Sim)", function()
		local function regiment(role: string, x: number, z: number, facing: number): any
			return { id = 2, side = 2, role = role, strength = 20, guns = 2, x = x, z = z, facing = facing }
		end

		t.it("a ball through the horse fells its rider; the same ball passes a man on foot", function()
			-- Horses side on to the gun's line, their riders 4 studs off the ball's path.
			local s = Battle.new({ seed = 1, balance = B, regiments = { regiment("Cavalry", 0, 100, math.pi / 2) } })
			local r = Battle.regiment(s, 2) :: any
			local horse = Combat.horses(r)[1]
			t.expect(math.abs(horse.x - 1) < 1e-6 and math.abs(horse.z) < 1e-6).toBe(true)
			t.expect(math.abs(Combat.reach({ x = 0, z = 0 }, horse, 5, 0) - 2) < 1e-6).toBe(true)
			t.expect(math.abs(Combat.reach({ x = 0, z = 0 }, horse, 0, 5) - 5) < 1e-6).toBe(true)
			t.expect(math.abs(Combat.reach({ x = 0, z = 0 }, nil, 5, 0) - 5) < 1e-6).toBe(true)
			t.expect(Combat.HORSE_HALF * 2 < 8).toBe(true) -- (a horse is about 8 long, nose to tail)
		end)

		t.it("only horsemen have horses: cavalry all, a battery its four drivers, foot none", function()
			local function count(role: string, gunType: string?): number
				local spec = regiment(role, 0, 0, 0)
				spec.gunType = gunType
				local s = Battle.new({ seed = 1, balance = B, regiments = { spec } })
				local n = 0
				for _ in Combat.horses(Battle.regiment(s, 2) :: any) do
					n += 1
				end
				return n
			end
			t.expect(count("Line")).toBe(0)
			t.expect(count("Cavalry") >= 20).toBe(true)
			t.expect(count("Artillery")).toBe(4)
			t.expect(count("Artillery", "mortar")).toBe(0)
		end)

		t.it("round shot down the side of a line of horse kills more than one from ahead of it", function()
			local function kills(facing: number): number
				local n = 0
				for seed = 1, 60 do
					local s =
						Battle.new({ seed = seed, balance = B, regiments = { regiment("Cavalry", 0, 150, facing) } })
					local shot = Combat.roundShot(0, 0, Battle.regiment(s, 2) :: any, s.rng, B)
					n += if shot then #shot.victims else 0
				end
				return n
			end
			t.expect(kills(math.pi / 2) > kills(math.pi)).toBe(true)
		end)
	end)
end
