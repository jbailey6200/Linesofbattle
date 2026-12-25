--!strict
--[[
	Guns: draws one gun with its limber, four harnessed horses and the crew's tools, or a mortar on its platform, where
	GunDrill puts them. Meshes and measures: Config/GunKit (tools/guns). RegimentView makes one a gun:

		local g = Guns.new("british", regimentId, k, cloth, facing)
		local drawn = Guns.draw(g, plan, x, z, facing, canister, dt, parts, cframes) -- every frame, for BulkMoveTo
		drawn.men[place] -- his HumanoidRootPart, and his joints or that he sits on a horse
		Guns.destroy(g)

	x, z is the ground under the gun's axle and facing the battery's way (radians, 0 = +Z). A mesh without an
	id yet, or still loading, just isn't there; the men and horses are.
	loose (Jeremy Dec 24: the riders fight from the saddle, and if the unit breaks gallop off and leave the guns):
	  ridden: a horse taken out of the team, where its rider has it. Put back, it walks home.
	  left: the gun stands where it was dropped, the limber and team go on.
	On the road the team pulls limber and gun along behind it (Anim/GunTrain).
	The harness is plain dark leather on our horse's own torso; its traces are drawn anew each frame, from
	the leaders to the wheelers and from them to the limber's bar.
]]
local AssetService = game:GetService("AssetService")
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config.GunKit)
local Current = require(ReplicatedStorage.Shared.Maps.Current)
local GunClips = require(script.Parent.Anim.GunClips)
local GunDrill = require(script.Parent.Anim.GunDrill)
local GunTrain = require(script.Parent.Anim.GunTrain)
local Horses = require(script.Parent.Horses)

local Guns = {}

local LEATHER = Color3.fromRGB(46, 32, 24)
local ROPE = Color3.fromRGB(150, 128, 92)
local HIDDEN = CFrame.new(0, -500, 0)
local SEAT_UP = 1.2 -- a sitting man's root above what he sits on
local RIDER_UP = CFrame.new(0, 1.05, 0) -- the same in a saddle (RegimentView)
local TOOLS = {
	staff = "gun_sponge",
	handspike = "gun_handspike",
	portfire = "gun_portfire",
	round = "gun_round",
	rope = "gun_rope",
	bar = "mortar_bar",
	shell = "mortar_shell",
	powder = "mortar_powder",
	plumb = "mortar_plumb",
}
-- What a drill's men take in hand, besides the first four of TOOLS and canister.
local BOMBS = { "mortar_bar", "mortar_shell", "mortar_powder", "mortar_plumb" }
local OWN: { [string]: { string } } = {
	twelve = { "gun_rope" },
	austrian12 = { "gun_rope" },
	mortar = BOMBS,
	teninch = BOMBS,
	royal = { "mortar_royal_shell", "mortar_powder", "mortar_plumb" },
}

type Piece = { id: string, part: MeshPart? }
export type Gun = {
	name: string,
	kit: Config.Gun,
	folder: Folder,
	pieces: { [string]: Piece },
	horses: { Horses.Horse? },
	harness: { { Instance } },
	traces: { BasePart },
	roll: { [string]: number }, -- how far the gun's and the limber's wheels have turned, radians
	last: { [string]: Vector3 }, -- where their axles were
	base: CFrame?, -- where the gun was last drawn
	left: CFrame?, -- where it was dropped
	rise: number, -- a carried mortar: how high it is drawn
	dropped: number, -- and how far set down where they stand, 0 to 1 (its crew fighting, or gone)
	crate: CFrame?, -- where its box of shells was last drawn
	train: GunTrain.Train?, -- on the road: where each part of the team, limber and gun is
	at: { [string | number]: Rover }, -- each horse of the team and "limber": where it is
}
-- away: not where the plan has it, but on its way there.
export type Rover = { x: number, z: number, yaw: number, speed: number, away: boolean }
export type Ridden = { x: number, z: number, yaw: number }
-- gone: places whose man is dead, fighting or still on his way: nobody holds his tool.
-- down: a carried mortar is let down where it is, its crew hand to hand.
export type Loose = {
	ridden: { [number]: Ridden },
	left: boolean,
	gone: { [number]: boolean }?,
	down: boolean?,
}
export type Man = {
	root: CFrame, -- his HumanoidRootPart
	joints: { CFrame }?, -- Motor6D.Transform in KeyClips.JOINTS order but the musket's, or nil: on a horse
	wait: boolean?, -- a guard: only where he is to stand, on foot as any soldier
	horse: Horses.Horse?, -- the horse of the team he sits on, and the other of its pair
	mate: Horses.Horse?,
	ride: CFrame?, -- his root on the horse he has out of the team (BatteryView)
}
export type Drawn = {
	men: { [number]: Man },
	muzzle: CFrame,
	vent: CFrame,
	saddles: { [number]: CFrame }, -- a rider's root on each ridden horse
}

Guns.HOME_SPEED = 24 -- studs/s: how fast a horse or the limber gets back to its place
local DROP = 2 -- how fast a carried mortar is let down, times a second
local NONE: Loose = { ridden = {}, left = false }

-- Where rover `key` is now, its place being (x, z, yaw): there, or on its way there if it was away.
local function rove(
	gun: Gun,
	key: string | number,
	x: number,
	z: number,
	yaw: number,
	dt: number,
	taken: Ridden?
): Rover
	local r = gun.at[key]
	if r == nil then
		r = { x = x, z = z, yaw = yaw, speed = 0, away = false }
		gun.at[key] = r
	end
	local fromX, fromZ = r.x, r.z
	if math.abs(x - fromX) + math.abs(z - fromZ) > 6 then
		r.away = true -- (turned back half way through its drive: it goes round to its new place)
	end
	if taken then
		r.x, r.z, r.yaw, r.away = taken.x, taken.z, taken.yaw, true
	elseif r.away then
		local dx, dz = x - r.x, z - r.z
		local d = math.sqrt(dx * dx + dz * dz)
		local step = Guns.HOME_SPEED * dt
		if d <= step + 0.05 or d > 200 then
			r.x, r.z, r.yaw, r.away = x, z, yaw, false
		else
			r.x += dx / d * step
			r.z += dz / d * step
			local want = if d > 6 then math.atan2(dx, dz) else yaw
			local turn = math.atan2(math.sin(want - r.yaw), math.cos(want - r.yaw))
			r.yaw += turn * math.min(1, dt * 6)
		end
	else
		r.x, r.z, r.yaw = x, z, yaw
	end
	if dt > 0 then
		local gone = math.sqrt((r.x - fromX) ^ 2 + (r.z - fromZ) ^ 2) / dt
		r.speed += (math.min(gone, 30) - r.speed) * math.min(1, dt * 8)
	end
	return r
end

local templates: { [string]: MeshPart | false } = {}
local function template(id: string): MeshPart?
	local made = templates[id]
	if made ~= nil then
		return if made then made else nil
	end
	templates[id] = false
	local item = Config.items[id]
	if item and item.mesh ~= "" then
		task.spawn(function()
			local ok, part = pcall(function()
				return AssetService:CreateMeshPartAsync(Content.fromUri(item.mesh))
			end)
			if not ok then
				warn(`[Guns] {id} did not load: {part}`)
				return
			end
			local mp = part :: MeshPart
			mp.Size = item.size
			mp.Anchored = true
			mp.CanCollide, mp.CanQuery, mp.CanTouch = false, false, false
			mp.Color = Color3.new(1, 1, 1)
			mp.Material = Enum.Material.SmoothPlastic
			templates[id] = mp
		end)
	end
	return nil
end

-- Every mesh of a gun, asked for now.
function Guns.warm(name: string)
	local kit = Config.guns[name]
	local ids = {
		kit.barrel,
		kit.carriage,
		kit.wheel,
		kit.limber,
		kit.limberWheel,
		"gun_sponge",
		"gun_handspike",
		"gun_portfire",
	}
	if kit.limber ~= "" then
		table.insert(ids, "gun_round")
		table.insert(ids, "gun_canister")
	end
	if kit.coffer then
		table.insert(ids, "gun_coffer")
	end
	for _, s in kit.still do
		table.insert(ids, s.mesh)
	end
	for _, id in OWN[kit.drill] or {} do
		table.insert(ids, id)
	end
	for _, id in ids do
		template(id)
	end
end

-- Has this paint picture come? A picture of an unpainted gun would be all grey.
local paints: { [string]: boolean } = {}
local function painted(name: string): boolean
	local image = Config.paints[name]
	if paints[name] == nil then
		paints[name] = false
		task.spawn(function()
			pcall(function()
				ContentProvider:PreloadAsync({ image })
			end)
			paints[name] = true -- (or it won't come: better grey than nothing)
		end)
	end
	return paints[name]
end

-- The gun alone, as it stands in action, for a picture of it (the camp's arms list); nil while a mesh is still coming.
function Guns.still(name: string): Model?
	local kit = Config.guns[name]
	local model = Instance.new("Model")
	local whole = painted(kit.paint)
	local function put(id: string, cf: CFrame)
		local from = template(id)
		if from == nil then
			whole = false
			return
		end
		local part = from:Clone()
		part.TextureID = Config.paints[kit.paint]
		part.CFrame = cf * CFrame.new(Config.items[id].middle)
		part.Parent = model
	end
	local carriage = CFrame.new(kit.bed)
	put(kit.carriage, carriage)
	put(kit.barrel, carriage * CFrame.new(kit.trunnion) * CFrame.Angles(math.rad(kit.rest), 0, 0))
	if kit.wheel ~= "" then
		put(kit.wheel, CFrame.new(kit.hub))
		put(kit.wheel, CFrame.new(-kit.hub.X, kit.hub.Y, kit.hub.Z) * CFrame.Angles(0, math.pi, 0))
	end
	if not whole then
		model:Destroy()
		return nil
	end
	return model
end

local function strap(parent: Instance, name: string, colour: Color3): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Massless = true
	p.Color = colour
	p.Material = Enum.Material.Leather
	p.Parent = parent
	return p
end

-- A draught horse's harness on its torso: breast strap, a trace along each side and the band over its back.
local function harness(h: Horses.Horse): { Instance }
	local out: { Instance } = {}
	local torso = h.torso
	if torso == nil then
		return out
	end
	local s = torso.Size
	local function add(size: Vector3, cf: CFrame)
		local p = strap(h.model, "Harness", LEATHER)
		p.Anchored = false
		p.Size = size
		p.CFrame = torso.CFrame * cf
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = torso, p
		w.Parent = p
		table.insert(out, p)
	end
	add(Vector3.new(s.X * 1.04, 0.3, 0.12), CFrame.new(0, -s.Y * 0.02, -s.Z / 2 - 0.02))
	add(Vector3.new(s.X * 1.03, 0.1, 0.32), CFrame.new(0, s.Y * 0.4, -s.Z * 0.2))
	for _, k in { -1, 1 } do
		add(Vector3.new(0.1, 0.22, s.Z * 1.0), CFrame.new(k * s.X * 0.515, -s.Y * 0.02, 0))
		add(Vector3.new(0.09, s.Y * 0.62, 0.3), CFrame.new(k * s.X * 0.51, s.Y * 0.1, -s.Z * 0.2))
	end
	return out
end

function Guns.new(name: string, regimentId: number, k: number, cloth: Color3?, facing: Color3?): Gun
	local kit = Config.guns[name] or Config.guns.british
	local folder = Instance.new("Folder")
	folder.Name = "Gun"
	folder.Parent = workspace
	local pieces: { [string]: Piece } = {
		carriage = { id = kit.carriage },
		barrel = { id = kit.barrel },
	}
	if kit.wheel ~= "" then
		pieces.wheelR, pieces.wheelL = { id = kit.wheel }, { id = kit.wheel }
	end
	if kit.limber ~= "" then
		pieces.limber = { id = kit.limber }
		pieces.limberWheelR, pieces.limberWheelL = { id = kit.limberWheel }, { id = kit.limberWheel }
	end
	for i, s in kit.still do
		pieces[`still{i}`] = { id = s.mesh }
	end
	if kit.coffer then
		pieces.coffer = { id = "gun_coffer" }
	end
	local gun: Gun = {
		name = name,
		kit = kit,
		folder = folder,
		pieces = pieces,
		horses = {},
		harness = {},
		traces = {},
		roll = { gun = 0, limber = 0 },
		last = {},
		at = {},
		rise = 0,
		dropped = 0,
	}
	local team = if kit.limber ~= "" then 4 else 0
	for i = 1, team do
		local h = Horses.acquire(regimentId, 100 + k * 10 + i, cloth, facing)
		gun.horses[i] = h
		gun.harness[i] = if h then harness(h) else {}
	end
	for i = 1, team * 2 do
		gun.traces[i] = strap(folder, "Trace", ROPE)
	end
	return gun
end

function Guns.destroy(gun: Gun)
	for i, h in gun.horses do
		if h then
			for _, p in gun.harness[i] do
				p:Destroy() -- the horse goes back to the pool as it came
			end
			Horses.release(h)
		end
	end
	gun.horses = {}
	gun.folder:Destroy()
end

local function toCFrame(p: GunClips.Pose): CFrame
	return CFrame.new(p[1], p[2], p[3], p[4], p[5], p[6], p[7])
end

-- The horse of the team a driver sits on: his own (the near one), or the other of the pair once it is shot.
function Guns.mount(gun: Gun, horse: number): number
	local own, mate = gun.horses[horse], gun.horses[horse + 1]
	return if own and own.fall and mate and mate.fall == nil then horse + 1 else horse
end

-- Fresh horses for those shot (the battery is made up to strength again).
function Guns.remount(gun: Gun)
	for _, h in gun.horses do
		Horses.up(h)
	end
end

--[[
	Moves everything to where the plan has it and says where the men are. x, z, facing: the gun's spot in the
	world. Adds to parts and cframes, for one workspace:BulkMoveTo.
]]
function Guns.draw(
	gun: Gun,
	plan: GunDrill.Plan,
	x: number,
	z: number,
	facing: number,
	canister: boolean,
	dt: number,
	parts: { BasePart },
	cframes: { CFrame },
	loose_: Loose?
): Drawn
	local kit = gun.kit
	local loose = loose_ or NONE
	local level = CFrame.new(x, 0, z) * CFrame.Angles(0, facing + math.pi, 0)
	-- A spot of the plan, on the ground there.
	local function on(sx: number, sz: number, yaw: number): CFrame
		local p = level * Vector3.new(sx, 0, sz)
		return CFrame.new(p.X, Current.height(p.X, p.Z), p.Z) * CFrame.Angles(0, facing + math.pi + math.rad(yaw), 0)
	end
	local function put(piece: string, cf: CFrame, id: string?, scale: Vector3?)
		local e: Piece = gun.pieces[piece] or { id = id or "", part = nil }
		gun.pieces[piece] = e
		local part: MeshPart? = e.part
		if id and e.id ~= id then
			if part then
				part:Destroy()
			end
			part = nil
			e.id, e.part = id, nil
		end
		if part == nil then
			local from = template(e.id)
			if from == nil then
				return
			end
			part = from:Clone()
			part.Name = e.id
			part.Size *= scale or Vector3.one
			part.TextureID = Config.paints[kit.paint]
			part.Parent = gun.folder
			e.part = part
		end
		table.insert(parts, part :: MeshPart)
		table.insert(cframes, cf * CFrame.new(Config.items[e.id].middle * (scale or Vector3.one)))
	end
	-- Wheels turn by the way their axle went.
	local function roll(which: string, base: CFrame, radius: number): number
		local last = gun.last[which] :: Vector3?
		local gone = if last then (base.Position - last):Dot(base.LookVector) else 0
		gun.last[which] = base.Position
		if math.abs(gone) < 5 then
			gun.roll[which] = (gun.roll[which] - gone / radius) % (2 * math.pi)
		end
		return gun.roll[which]
	end
	local function wheels(base: CFrame, hub: Vector3, turned: number, right: string, left: string)
		put(right, base * CFrame.new(hub) * CFrame.Angles(turned, 0, 0))
		put(left, base * CFrame.new(-hub.X, hub.Y, hub.Z) * CFrame.Angles(turned, math.pi, 0))
	end

	-- Dropped the moment the unit breaks; the team and limber make their way to where the men run.
	if loose.left and gun.left == nil then
		gun.left = if gun.base then CFrame.new(0, -gun.rise, 0) * gun.base else nil
		for _, r in gun.at do
			r.away = true
		end
	elseif not loose.left then
		gun.left = nil
	end
	local left = gun.left
	-- On the road each is pulled by the one ahead; after it, the drill takes them over within a second.
	local train = gun.train
	if plan.towed then
		train = GunTrain.step(train, x, z, facing, kit.towBehind, kit.pintle.Z, dt)
	elseif train then
		train = GunTrain.release(train, dt)
	end
	gun.train = train
	local limber = level
	local limberAway = false
	if plan.limber then
		limber = on(plan.limber.x, plan.limber.z, plan.limber.yaw)
		local lx, lz, yaw = limber.Position.X, limber.Position.Z, facing + math.rad(plan.limber.yaw)
		if train then
			lx, lz, yaw = GunTrain.mix(train, lx, lz, yaw, train.limber)
			limber = CFrame.new(lx, Current.height(lx, lz), lz) * CFrame.Angles(0, yaw + math.pi, 0)
		end
		local r = rove(gun, "limber", lx, lz, yaw, dt, nil)
		limberAway = r.away
		if r.away then
			limber = CFrame.new(r.x, Current.height(r.x, r.z), r.z) * CFrame.Angles(0, r.yaw + math.pi, 0)
		end
	end
	local g = plan.gun
	local base = left or on(0, g.back, g.yaw)
	if train and left == nil then
		-- (It is towed muzzle to the rear: it points the other way than it goes.)
		local behind: GunTrain.Point = { x = train.gun.x, z = train.gun.z, yaw = train.gun.yaw + math.pi }
		local gx, gz, yaw = GunTrain.mix(train, base.Position.X, base.Position.Z, facing + math.rad(g.yaw), behind)
		base = CFrame.new(gx, Current.height(gx, gz), gz) * CFrame.Angles(0, yaw + math.pi, 0)
	end
	-- In its crew's hands, or let down where they are while they fight.
	local down = if (loose.down or left ~= nil) and plan.rise then 1 else 0
	gun.dropped += math.clamp(down - gun.dropped, -dt * DROP, dt * DROP)
	gun.rise = if left then 0 else (plan.rise or 0) * (1 - gun.dropped)
	base = CFrame.new(0, gun.rise, 0) * base
	gun.base = base
	local tip = if left then 0 else g.tip
	if left == nil and g.yaw > 179.9 and tip > kit.towTurn * 0.99 then
		-- Hooked on: over uneven ground the trail follows the limber up and down.
		tip += math.atan2(limber.Y - base.Y, kit.towBehind)
	end
	local axle = CFrame.new(kit.tips)
	local carriage = base * axle * CFrame.Angles(-tip, 0, 0) * axle:Inverse()
	carriage *= CFrame.new(kit.bed)
	local barrel = carriage * CFrame.new(kit.trunnion) * CFrame.Angles(math.rad((g.tube or kit.rest) + g.up), 0, 0)
	put("carriage", carriage)
	put("barrel", barrel)
	if kit.wheel ~= "" then
		wheels(base, kit.hub, roll("gun", base, kit.hub.Y), "wheelR", "wheelL")
	end
	if plan.limber then
		put("limber", limber)
		wheels(limber, kit.limberHub, roll("limber", limber, kit.limberHub.Y), "limberWheelR", "limberWheelL")
	end
	local inAction = plan.limber == nil or (g.yaw < 1 and left == nil)
	local crate = plan.crate
	for i, s in kit.still do
		if crate and i == 1 then
			if left == nil or gun.crate == nil then
				gun.crate = on(crate.x, crate.z, 0) * CFrame.new(0, crate.y * (1 - gun.dropped), 0)
			end
			put(`still{i}`, gun.crate :: CFrame)
			continue
		end
		put(
			`still{i}`,
			if inAction then on(s.at.X, s.at.Z, 0) * CFrame.new(0, s.at.Y, 0) else HIDDEN,
			nil,
			if s.scale then Vector3.one * s.scale else nil
		)
	end
	local coffer = kit.coffer
	if coffer then
		put(
			"coffer",
			if inAction
				then limber * CFrame.new(0, 3, 0.6)
				else carriage * CFrame.new(coffer.at) * CFrame.Angles(coffer.tip, 0, 0)
		)
	end

	-- The horses, and the traces between them.
	local stood: { CFrame } = {}
	local home: { CFrame } = {}
	local away: { [number]: boolean } = {}
	for i, spot in plan.team do
		local h = gun.horses[i]
		if h and h.fall == nil then -- (shot: it lies where it fell, cut out of the traces)
			local p = level * Vector3.new(spot.x, 0, spot.z)
			local px, pz, yaw = p.X, p.Z, facing + math.rad(spot.yaw)
			if train then
				px, pz, yaw = GunTrain.mix(train, px, pz, yaw, GunTrain.horse(train, i))
			end
			local r = rove(gun, i, px, pz, yaw, dt, loose.ridden[i])
			local cf = Horses.stand(h, r.x, r.z, r.yaw)
			stood[i], away[i] = cf, r.away
			home[i] = if r.away then Horses.stand(h, px, pz, yaw) else cf
			-- (Its legs go by the ground it covers: on the road the plan's own speed is 0.)
			Horses.animate(h, math.max(plan.teamSpeed, r.speed), dt, i)
			table.insert(parts, h.root)
			table.insert(cframes, cf)
		end
	end
	local bar = Vector3.new(0, kit.pole.Y * 0.95, -2.4)
	for i in plan.team do
		local h, cf = gun.horses[i], stood[i]
		for n, k in { -1, 1 } do
			local trace = gun.traces[(i - 1) * 2 + n]
			local torso = h and h.torso
			local slack = away[i] or away[i - 2] or (i <= 2 and limberAway) -- (traces off)
			if h and h.fall == nil and torso and cf and not slack then
				local body = cf * h.root.CFrame:ToObjectSpace(torso.CFrame)
				local s = torso.Size
				local from = body * Vector3.new(k * s.X * 0.515, -s.Y * 0.02, s.Z * 0.5)
				local mate, ahead = gun.horses[i - 2], stood[i - 2]
				local to
				if mate and mate.fall == nil and ahead and mate.torso then
					to = ahead
						* h.root.CFrame:ToObjectSpace(torso.CFrame)
						* Vector3.new(k * s.X * 0.515, -s.Y * 0.02, -s.Z * 0.45)
				else
					local side = if i % 2 == 1 then -GunDrill.TEAM_X else GunDrill.TEAM_X
					to = limber * (bar + Vector3.new(side + k * 0.8, 0, 0))
				end
				local long = (to - from).Magnitude
				trace.Size = Vector3.new(0.09, 0.09, math.max(long, 0.05))
				table.insert(parts, trace)
				table.insert(cframes, CFrame.lookAt(from, to) * CFrame.new(0, 0, -long / 2))
			else
				table.insert(parts, trace)
				table.insert(cframes, HIDDEN)
			end
		end
	end

	-- The men, and what they hold.
	local men: { [number]: Man } = {}
	for place = 1, 9 do
		local m = if crate and left then nil else plan.men[place] -- (they ran from it)
		local tool, held = nil :: string?, HIDDEN
		if m and m.frame then
			local f = m.frame
			local root = on(f.x, f.z, f.yaw) * CFrame.new(0, GunClips.STAND, 0)
			local joints: { CFrame } = {}
			for j, pose in f.joints do
				joints[j] = toCFrame(pose)
			end
			men[place] = { root = root, joints = joints }
			if f.what and f.held and not (loose.gone and loose.gone[place]) then
				tool, held = f.what, root * toCFrame(f.held)
			end
		elseif m and m.seat and kit.seats[m.seat] and (left == nil or kit.seats[m.seat].on == "limber") then
			local seat = kit.seats[m.seat]
			local by = if seat.on == "limber" then limber else carriage
			local flat = if seat.on == "limber" then limber else base
			local joints: { CFrame } = {}
			for j, pose in GunClips.sample(seat.clip, "any", 0).joints do
				joints[j] = toCFrame(pose)
			end
			men[place] = {
				root = CFrame.new(by * seat.at + Vector3.new(0, SEAT_UP, 0))
					* flat.Rotation
					* CFrame.Angles(0, math.rad(seat.yaw), 0),
				joints = joints,
			}
		elseif m and m.horse then
			-- (On a ridden horse: the place he comes back to.)
			local which = Guns.mount(gun, m.horse)
			local h, cf = gun.horses[which], (if loose.ridden[which] then home else stood)[which]
			if h and cf then
				local joints: { CFrame } = {}
				for j, pose in GunClips.DRIVER do
					joints[j] = toCFrame(pose)
				end
				local mate = gun.horses[if which % 2 == 1 then which + 1 else which - 1]
				men[place] = { root = Horses.seat(h, cf) * RIDER_UP, joints = joints, horse = h, mate = mate }
			end
		end
		local slot = `tool{place}`
		if tool then
			local id = if tool == "round" and canister
				then "gun_canister"
				elseif tool == "shell" and kit.drill == "royal" then "mortar_royal_shell"
				else TOOLS[tool]
			put(slot, held, id, kit.tools[tool])
		elseif gun.pieces[slot] then
			put(slot, HIDDEN)
		end
	end
	local saddles: { [number]: CFrame } = {}
	for i in loose.ridden do
		local h, cf = gun.horses[i], stood[i]
		if h and cf then
			saddles[i] = Horses.seat(h, cf) * RIDER_UP
		end
	end
	return {
		men = men,
		saddles = saddles,
		muzzle = barrel * CFrame.new(kit.muzzle),
		vent = barrel * CFrame.new(kit.vent),
	}
end

return Guns
