--!strict
--[[
	Particles: Roblox's ParticleEmitters for the film tool, near enough: Rate and Emit, Lifetime, Speed and its
	cone, Drag, Acceleration, Rotation, and Size, Transparency and Color over a particle's life. Out come the
	puffs page.html draws. Chance is seeded: the same film twice.
]]

local roblox = require("@lune/roblox") :: any
local Vector3 = roblox.Vector3

local Particles = {}

local seed = 7
local function chance(): number
	seed = (seed * 16807) % 2147483647
	return seed / 2147483647
end

local function range(r: any, other: number): number
	if r == nil then
		return other
	end
	return r.Min + (r.Max - r.Min) * chance()
end

local function along(keys: any, u: number, other: number): number
	if type(keys) == "number" then
		return keys
	elseif keys == nil then
		return other
	end
	local list = keys.Keypoints
	for i = 2, #list do
		if u <= list[i].Time then
			local a, b = list[i - 1], list[i]
			return a.Value + (b.Value - a.Value) * (u - a.Time) / math.max(b.Time - a.Time, 1e-6)
		end
	end
	return list[#list].Value
end

local FACES = {
	Front = Vector3.new(0, 0, -1),
	Back = Vector3.new(0, 0, 1),
	Top = Vector3.new(0, 1, 0),
	Bottom = Vector3.new(0, -1, 0),
	Right = Vector3.new(1, 0, 0),
	Left = Vector3.new(-1, 0, 0),
}

-- (A size of a Roblox puff is its picture's full width; the smoke picture there is fuller than ours.)
type Puff = { e: any, p: any, v: any, t: number, life: number, turn: number, spin: number, drag: number, pull: any }

function Particles.new(world: any): any
	local self: any = { count = 0 }
	local live: { Puff } = {}
	local owed: { [any]: number } = {}

	local function born(e: any)
		local part = e._parent
		if part == nil then
			return
		end
		local cf = if part._class == "Attachment" then part.WorldCFrame else world.placed(part)
		local size = if part._class == "Attachment" then Vector3.zero else part.Size
		local at = cf * Vector3.new((chance() - 0.5) * size.X, (chance() - 0.5) * size.Y, (chance() - 0.5) * size.Z)
		local way = FACES[if e._p.EmissionDirection then e._p.EmissionDirection.Name else "Top"]
		local cone = e._p.SpreadAngle
		local a = if cone then math.rad(cone.X) * (chance() * 2 - 1) else 0
		local b = if cone then math.rad(cone.Y) * (chance() * 2 - 1) else 0
		local out = roblox.CFrame.Angles(a, b, 0) * way
		if math.abs(way.Y) > 0.5 then
			out = roblox.CFrame.Angles(a, 0, b) * way
		elseif math.abs(way.X) > 0.5 then
			out = roblox.CFrame.Angles(0, a, b) * way
		end
		table.insert(live, {
			e = e,
			p = at,
			v = cf.Rotation * out * range(e._p.Speed, 5),
			t = 0,
			life = range(e._p.Lifetime, 5),
			turn = math.rad(range(e._p.Rotation, 0)),
			spin = math.rad(range(e._p.RotSpeed, 0)),
			drag = e._p.Drag or 0,
			pull = e._p.Acceleration or Vector3.zero,
		})
	end
	world.emit = function(e: any, n: number)
		for _ = 1, math.floor(n + 0.5) do
			born(e)
		end
	end

	function self.step(dt: number)
		for e in world.emitters do
			if e._p.Enabled ~= false and e:IsDescendantOf(world.workspace) then
				owed[e] = (owed[e] or 0) + (e._p.Rate or 20) * dt
				while owed[e] >= 1 do
					owed[e] -= 1
					born(e)
				end
			end
		end
		for i = #live, 1, -1 do
			local q = live[i]
			q.t += dt
			if q.t >= q.life then
				live[i] = live[#live]
				live[#live] = nil
			else
				q.v = (q.v + q.pull * dt) * (2 ^ (-q.drag * dt))
				q.p += q.v * dt
				q.turn += q.spin * dt
			end
		end
		self.count = #live
	end

	-- [x, y, z, size, turn, strength, kind, r, g, b], as page.html takes them.
	function self.puffs(eye: any): { { number } }
		local out = {}
		for _, q in live do
			if (q.p - eye).Magnitude < 1100 then
				local e, u = q.e._p, q.t / q.life
				local seen = 1 - along(e.Transparency, u, 0)
				if seen > 0.004 then
					local c = roblox.Color3.new(1, 1, 1)
					if e.Color then
						local keys = e.Color.Keypoints
						c = keys[1].Value:Lerp(keys[#keys].Value, u)
					end
					table.insert(out, {
						math.round(q.p.X * 100) / 100,
						math.round(q.p.Y * 100) / 100,
						math.round(q.p.Z * 100) / 100,
						math.round(along(e.Size, u, 1) * 100) / 100,
						math.round(q.turn * 100) / 100,
						math.round(seen * 1000) / 1000,
						if (e.LightEmission or 0) > 0.5 then 1 else 0,
						math.round(c.R * 255),
						math.round(c.G * 255),
						math.round(c.B * 255),
					})
				end
			end
		end
		return out
	end
	-- The lamps near `eye`, the nearest first: [x, y, z, range, brightness, r, g, b].
	function self.lights(eye: any, most: number): { { number } }
		local out: { any } = {}
		for l in world.lights do
			local on = l._parent
			if on and l._p.Enabled ~= false and (l._p.Brightness or 1) > 0.01 and l:IsDescendantOf(world.workspace) then
				local at = world.placed(on).Position
				local far = (at - eye).Magnitude
				if at.Y > -100 and far < 700 then
					local c = l._p.Color or roblox.Color3.new(1, 1, 1)
					table.insert(out, {
						far = far,
						l = {
							at.X,
							at.Y,
							at.Z,
							l._p.Range or 8,
							l._p.Brightness or 1,
							c.R * 255,
							c.G * 255,
							c.B * 255,
						},
					})
				end
			end
		end
		table.sort(out, function(a, b)
			return a.far < b.far
		end)
		local near = {}
		for i = 1, math.min(most, #out) do
			for k, v in out[i].l do
				out[i].l[k] = math.round(v * 100) / 100
			end
			near[i] = out[i].l
		end
		return near
	end

	-- Runs them ahead: a mist that has hung there all night.
	function self.warm(seconds: number)
		for _ = 1, math.ceil(seconds * 5) do
			self.step(0.2)
		end
	end
	return self
end

return Particles
