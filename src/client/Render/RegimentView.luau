--!strict
--[[
	RegimentView: one regiment's soldiers on screen. Slot positions come from the same
	Sim/Formations.layout the server uses, so closing ranks match the sim; men ease to new slots over
	1.5 s (bible 7.2). The dead fall where they stood and stay as bodies.
	World placement uses the Sim's convention: forward (sin f, cos f), right (cos f, -sin f), slot z
	toward the rear (RegimentSim.toWorld).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

ReplicatedStorage:WaitForChild("Shared", 10)
local Formations = require(ReplicatedStorage.Shared.Sim.Formations)
local Current = require(ReplicatedStorage.Shared.Maps.Current)
local LineOfSight = require(ReplicatedStorage.Shared.Sim.LineOfSight)
local Horses = require(script.Parent.Horses)

local HIDDEN = CFrame.new(0, -500, 0) -- out of sight (parked rigs, far LOD blocks)
local RIDER_UP = CFrame.new(0, 1.05, 0) -- a rider's root above the saddle's top (cavalry step 3)
local PISTOL_MUZZLE = CFrame.new(1.15, 1.05, -4.4) -- the muzzle of a rider's levelled pistol, from his root
local AnimConfig = require(script.Parent.Anim.AnimConfig)
local Bouts = require(script.Parent.Anim.Bouts)
local RideScenes = require(script.Parent.Anim.RideScenes)
local FieldClips = require(script.Parent.Anim.FieldClips)
local HorseHit = require(script.Parent.Anim.HorseHit)
local RiderFall = require(script.Parent.Anim.RiderFall)
local BrawlClips = require(script.Parent.Anim.BrawlClips)
local SkirmishClips = require(script.Parent.Anim.SkirmishClips)
local KeyClips = require(script.Parent.Anim.KeyClips)
local PistolClips = require(script.Parent.Anim.PistolClips)
local Locomotion = require(ReplicatedStorage.Shared.Sim.Locomotion)
local WeaponStats = require(ReplicatedStorage.Shared.Config.WeaponStats)
local Steer = require(ReplicatedStorage.Shared.Sim.Steer)
local Poses = require(script.Parent.Poses)
local Ragdoll = require(script.Parent.Ragdoll)
local SoldierFactory = require(script.Parent.Parent.Controllers.SoldierFactory)

-- What the drawn men walk round: the field's tree trunks and
-- houses, as the server's Sim has them.
local TREES = Current.obstacles()
local MAP_GRID = if Current.grid ~= nil then (Current :: any).grid() else nil
local WORLD = Steer.world(table.clone(TREES), MAP_GRID)
Current.changed(function()
	TREES, MAP_GRID = Current.obstacles(), Current.grid()
	WORLD = Steer.world(table.clone(TREES), MAP_GRID)
end)

local RegimentView = {}

-- The field's grid, for the men who fight hand to hand (they keep out of its river).
function RegimentView.grid(): any
	return MAP_GRID
end

-- What the drawn men walk round.
function RegimentView.world(): Steer.World
	return WORLD
end

local EASE = 1.5
local MOVED = 60 -- studs between two updates: the regiment was put somewhere else (as Interpolation's JUMP)
local STRAY, JOG = 60, 14 -- a man this many studs from his place (a melee led him off) jogs back, at studs/s
-- Dec 24: firing men turn toward the target's centre (seconds from the volley, and how far).
local AIM_TURN_IN = 0.3 -- turned in by then (the "present")
local AIM_TURN_END = 2.6 -- back to the front by then (the last man fires about 2.05 s in)
local AIM_TURN_OUT = 0.5 -- turning back takes this long
local AIM_TURN_MAX = math.rad(45)
local TORSO_Y = 3 * SoldierFactory.SCALE
local STANDING: { [string]: boolean } = { present = true, makeReady = true, fire = true, reload = true }
local FALL = CFrame.new(0, -2.5 * SoldierFactory.SCALE, 0) * CFrame.Angles(math.pi / 2, 0, 0)

export type View = {
	id: number,
	side: number,
	role: string?,
	slots: number,
	rigs: { SoldierFactory.Rig },
	mask: { boolean },
	fallen: { boolean },
	pending: { boolean }, -- killed by a ball that hasn't reached him yet: don't play the plain fall
	ragdolled: { boolean },
	lastX: number,
	lastZ: number,
	lastFacing: number,
	placed: Vector2?, -- where the regiment stood when its men were last moved (not its far blocks)
	firedAt: number, -- client clock of the last volley seen in the snapshot flags
	loadTime: number, -- seconds into the loading drill, and the clock when that was worked out
	loadAt: number,
	far: boolean, -- drawn as simple blocks (8.2 far LOD)
	strip: { body: { Part }, band: { Part }, shown: { boolean } }?, -- one block and cap per slot
	from: { Vector2 },
	to: { Vector2 },
	easeStart: number,
	formation: string,
	nextUpdate: number,
	drawn: { CFrame? }, -- where each man was last drawn (each follows his spot at his own pace)
	volleyAt: number, -- the volley the shots below belong to
	starts: { number }, -- where along the front (-1..1) this volley's fire began
	shot: { boolean }, -- which men have fired in it
	volleys: number?, -- volleys seen (Loose: which few men fire this time)
	files: number, -- the width drawn (0: the formation's default)
	spacing: number, -- open order drawn (item 10)
	angles: { Poses.Angles }, -- each man's last drawn arm, leg and musket angles (eased toward the pose)
	aimSince: { [number]: number }, -- round 3: when each man began to aim (the aim clip's clock)
	skirmish: { [number]: SkirmishClips.Man }, -- light infantry in loose order: each man's own shots, and his knee
	pistols: { [number]: PistolClips.Man }, -- riders with pistols: each man's
	armTiers: any?, -- the tier of each weapon, by slot
	arms: any?, -- what the regiment carries (roster .arms); nil: its unit's first of each
	gun: string?, -- a battery's gun (Config/GunKit)
	turn: number?, -- seconds between two shots of the same skirmisher
	horses: { [number]: Horses.Horse }?, -- cavalry: each horseman's mount (cavalry step 1)
	brawl: { [number]: any }?, -- in a brawl: each man's Brawl fighter by slot (SoldierRenderer sets it)
	regroup: boolean?, -- its brawl is over: each man takes the nearest spot in the ranks
	struck: { [number]: any }?, -- in a brawl: who is striking whom (BrawlClips.struck), per frame
	bouts: Bouts.State?, -- the paired scenes (SoldierRenderer sets it)
	rides: RideScenes.State?, -- ... and cavalry's
	dying: { [number]: string }, -- men whose death a scene is showing: "up", then "down" once on the grass
	serving: {
		[number]: {
			root: CFrame,
			joints: { CFrame }?,
			ride: CFrame?,
			wait: boolean?,
			horse: Horses.Horse?,
			mate: Horses.Horse?,
		},
	}?, -- a battery's men at its guns, by slot (BatteryView)
	atGun: { [number]: number }, -- when each of them reached his place there
	smokeFade: number, -- how far its muskets are faded behind its own smoke bank (0 none)
	hits: { [number]: HorseHit.Hit }, -- horsemen killed by a gun, by what and from where (SoldierRenderer)
	saddled: { [number]: { horse: Horses.Horse, mate: Horses.Horse? } }, -- a battery's men on the horses of its team
	cheerAt: number?, -- it won: when it began to cheer (SoldierRenderer)
	staking: ("on" | "off")?, -- light infantry putting its stakes in, or taking them up (SoldierRenderer)
	braced: { [number]: number }, -- since when each man of a square stands still in it
	slainAt: { [number]: number }, -- when hand to hand killed the men whose scene goes on
	byHand: { boolean }, -- ... whether hand to hand killed him
	dieAt: { number? }, -- a man just killed falls at this moment (staggered)
	lastNow: number,
	loco: { Locomotion.State? }, -- each man's walk to his spot (position, velocity, facing)
	closingAt: number, -- when men last fell: the others close the gap at their own moments
	-- A campaign scene (Render/SceneCast): what a man who stands idle does, and how far a bearer's pole is down.
	act: ((slot: number, now: number) -> (string?, number))?,
	dip: ((slot: number, now: number) -> number)?,
	offSpotShots: number, -- shots not drawn because the man was still walking to his spot
	walledShots: number, -- shots held: a building between the man and the target (Dec 24)
}

RegimentView.SCENE_WAIT = 4 -- seconds a man killed in a scene with a horseman waits for its blow

-- Set by SoldierRenderer: a man of this view has just fallen at `where` (ragdoll him and return
-- true, or false for the plain fall), and a fallen man has come back (a refill or a corrected mask).
-- (a horseman: `thrown`, his velocity out of the saddle)
RegimentView.onDeath = nil :: ((View, number, CFrame, Vector3?) -> boolean)?
RegimentView.onRevive = nil :: ((View, number) -> ())?
-- ... a man just killed in hand to hand: true if a paired scene shows it (Bouts.slay), and that man is now
-- down on the grass.
RegimentView.onSlain = nil :: ((View, number) -> boolean)?
RegimentView.onDown = nil :: ((View, number, CFrame) -> ())?

-- A horseman dead in the saddle (seat: his root there) is thrown off it to one side; too far off to be seen
-- tumbling, he lies beside the horse.
local function unhorse(
	view: View,
	i: number,
	seat: CFrame,
	side: number,
	speed: number,
	parts: { BasePart },
	cframes: { CFrame },
	thrown: Vector3? -- (a gun's: HorseHit)
)
	local look = seat.LookVector
	local flat = Vector3.new(look.X, 0, look.Z).Unit
	local hook = RegimentView.onDeath
	if hook and hook(view, i, seat, thrown or Vector3.new(RiderFall.velocity(flat.X, flat.Z, side, speed))) then
		return
	end
	local x, z = seat.X + flat.Z * side * RiderFall.CLEAR, seat.Z - flat.X * side * RiderFall.CLEAR
	local at = Vector3.new(x, TORSO_Y + Current.height(x, z), z)
	table.insert(parts, view.rigs[i].root)
	table.insert(cframes, CFrame.lookAt(at, at + flat) * FALL)
end

-- Men this near the camera die in their scene; further out they aren't playing the clips at all.
local function sceneNear(view: View, i: number, camPos: Vector3, clipNear: number?): boolean
	local at = view.drawn[i]
	return AnimConfig.ENABLED
		and at ~= nil
		and (at.Position - camPos).Magnitude <= math.min(clipNear or AnimConfig.NEAR, AnimConfig.NEAR)
end

-- Per-man variety, the same on every client: how quickly he follows his spot, and a small lean and
-- offset in how he stands, so the line isn't one rigid block.
local function quirk(slot: number): (number, number, number)
	local a = math.sin(slot * 12.9898) * 43758.5453
	local u = a - math.floor(a)
	local b = math.sin(slot * 78.233) * 12345.678
	local v = b - math.floor(b)
	return 2.6 + u * 2.4, (v - 0.5) * math.rad(3), (u - 0.5) * 0.3
end

-- saved: the commanding player's own look from the roster (ShopService.lookFor), nil for the side's dress.
-- Does this man's gun only flash in the pan this time (a misfire)? As often as his weapon and its tier misfire
-- (Config/WeaponStats Reliability). Which men it is, is only drawn: the server has already counted the shots.
local function snaps(view: View, slot: number): boolean
	local arms = view.arms
	local id = if arms then arms.musket or arms.carbine or arms.pistol else nil
	local place = if arms and arms.musket then "musket" elseif arms and arms.carbine then "carbine" else "pistol"
	local sure = if id
		then WeaponStats.score(id, "Reliability", (view.armTiers and view.armTiers[place]) or WeaponStats.STANDARD)
		else nil
	return (slot * 37 + (view.volleys or 0) * 53) % 100 >= (sure or 85)
end

function RegimentView.new(
	id: number,
	side: number,
	slots: number,
	role: string?,
	saved: any?,
	arms_: any?,
	tiers: any?
): View
	local arms = if role == "Artillery" then nil else arms_ -- (a battery's says which gun it serves)
	local look = SoldierFactory.sideLook(side)
	local strength = slots - Formations.BEARERS
	local rigs: { SoldierFactory.Rig } = {}
	local custom = if type(saved) == "table" then SoldierFactory.custom(saved, role or "Line") else nil
	for slot = 1, slots do
		local rig = SoldierFactory.acquire()
		SoldierFactory.dress(rig, look, slot, slot > strength, side, role ~= "Cavalry", role == "Light", custom, arms)
		rigs[slot] = rig
	end
	local view: View = {
		id = id,
		side = side,
		role = role,
		slots = slots,
		rigs = rigs,
		mask = Formations.fullMask(strength),
		fallen = table.create(slots, false),
		pending = table.create(slots, false),
		ragdolled = table.create(slots, false),
		lastX = 0,
		lastZ = 0,
		lastFacing = 0,
		firedAt = -math.huge,
		loadTime = 0,
		loadAt = 0,
		far = false,
		strip = nil,
		from = {},
		to = {},
		easeStart = -math.huge,
		formation = "Line",
		nextUpdate = 0,
		drawn = {},
		volleyAt = -math.huge,
		starts = {},
		shot = {},
		files = 0,
		spacing = 1,
		angles = {},
		aimSince = {},
		skirmish = {},
		pistols = {},
		arms = arms,
		armTiers = tiers,
		gun = if role == "Artillery" and arms_ then arms_.gun else nil,
		atGun = {},
		smokeFade = 0,
		dieAt = {},
		hits = {},
		saddled = {},
		braced = {},
		slainAt = {},
		byHand = {},
		dying = {},
		lastNow = 0,
		loco = {},
		offSpotShots = 0,
		walledShots = 0,
		closingAt = -math.huge,
	}
	if role == "Cavalry" then
		local horses = {}
		for slot = 1, slots do
			local wears = custom or look -- its saddle cloth in the regiment's coat and facing colours
			local h = Horses.acquire(id, slot, wears.coat, wears.facings)
			if h then
				horses[slot] = h
			end
		end
		view.horses = horses
	end
	RegimentView.relayout(view, "Line", view.mask, 0)
	view.from = table.clone(view.to)
	return view
end

-- Dresses every man again in a look (a regiment changed hands mid-battle: ReplicationService's
-- RegimentLook); nil puts back the side's own dress.
-- arms: what it carries now, if that changed.
function RegimentView.redress(view: View, saved: any?, arms: any?, tiers: any?)
	if type(arms) == "table" and view.role ~= "Artillery" then
		view.arms, view.armTiers = arms, tiers
	elseif type(arms) == "table" then
		view.gun = arms.gun
	end
	local role = view.role
	local custom = if type(saved) == "table" then SoldierFactory.custom(saved, role or "Line") else nil
	local strength = view.slots - Formations.BEARERS
	for slot, rig in view.rigs do
		SoldierFactory.dress(
			rig,
			SoldierFactory.sideLook(view.side),
			slot,
			slot > strength,
			view.side,
			role ~= "Cavalry",
			role == "Light",
			custom,
			view.arms
		)
		local horse = view.horses and view.horses[slot]
		if horse then
			local wears = custom or SoldierFactory.sideLook(view.side)
			Horses.dress(horse, wears.coat, wears.facings)
		end
	end
end

-- New target slots for a formation and alive mask; men ease there from where they stand now.
local GUN_REACH = 4 -- studs: a gunner this near his place at the gun is at it
local GUN_BLEND = 0.3 -- seconds: he steps into it

RegimentView.SMOKE_LIFE = 12 -- seconds a volley's smoke bank lasts (VfxController CLOUD_LIFE)
RegimentView.SMOKE_AHEAD = 20 -- the camera this far in front of the regiment: the bank is between
RegimentView.SMOKE_FAR = 90 -- and this far away
RegimentView.LOOSE_EVERY = 10 -- Loose: one man in this many fires each time the regiment fires (4 of 40)

local function slotCFrame(x: number, z: number, facing: number, lx: number, lz: number, y: number): CFrame
	lx, lz = Formations.drawn(lx, lz)
	local fx, fz = math.sin(facing), math.cos(facing)
	local rx, rz = math.cos(facing), -math.sin(facing)
	local wx, wz = x + rx * lx - fx * lz, z + rz * lx - fz * lz
	local pos = Vector3.new(wx, y + Current.height(wx, wz), wz) -- stand on the drawn ground
	return CFrame.lookAt(pos, pos + Vector3.new(fx, 0, fz))
end

--[[
	Short paths (Jeremy Dec 21): when the line is re-formed (a new width) or turned about, the
	living soldiers swap spots among themselves so each walks to the nearest new spot instead of
	every man crossing the whole block. Rigs are interchangeable except the bearers, who keep theirs;
	a horseman takes his horse along.
	Never in a brawl: there each man's place, blows and scene go by his slot (SoldierRenderer.stepBrawls),
	so a swap put one man's body in another's fight.
]]
local function remap(view: View, slotWorld: (number) -> Vector3?)
	if view.brawl ~= nil then
		return
	end
	local strength = view.slots - Formations.BEARERS
	local living: { number } = {}
	for i = 1, strength do
		if view.mask[i] and not view.fallen[i] and view.drawn[i] then
			table.insert(living, i)
		end
	end
	if #living < 2 then
		return
	end
	type Pair = { d: number, rig: number, slot: number }
	local candidates: { Pair } = {}
	for _, from in living do
		local at = (view.drawn[from] :: CFrame).Position
		for _, to in living do
			local target = slotWorld(to)
			if target then
				table.insert(candidates, { d = (at - target).Magnitude, rig = from, slot = to })
			end
		end
	end
	table.sort(candidates, function(a: Pair, b: Pair): boolean
		return a.d < b.d
	end)
	local rigTaken: { [number]: boolean } = {}
	local slotTaken: { [number]: boolean } = {}
	local assign: { [number]: number } = {} -- new slot -> the old slot whose rig goes there
	for _, p in candidates do
		if not rigTaken[p.rig] and not slotTaken[p.slot] then
			rigTaken[p.rig], slotTaken[p.slot] = true, true
			assign[p.slot] = p.rig
		end
	end
	local rigs, drawn, angles = table.clone(view.rigs), table.clone(view.drawn), table.clone(view.angles)
	local loco = table.clone(view.loco)
	local horses = view.horses
	local mounts = if horses then table.clone(horses) else nil
	for slot, old in assign do
		if horses and mounts then
			horses[slot] = mounts[old]
		end
		view.rigs[slot] = rigs[old]
		view.drawn[slot] = drawn[old]
		view.angles[slot] = angles[old]
		view.loco[slot] = loco[old]
	end
end

--[[
	Item 21: officers walking through the ranks are moving circles the drawn men step aside from
	(and close up behind), as they do round trees. Set once a frame by SoldierRenderer.
]]
function RegimentView.setMovers(movers: { Steer.Obstacle })
	local list = table.clone(TREES)
	for _, m in movers do
		table.insert(list, m)
	end
	WORLD.obstacles = list
end

function RegimentView.relayout(
	view: View,
	formation: string,
	mask: { boolean },
	now: number,
	files: number?,
	spacing: number?
)
	local strength = view.slots - Formations.BEARERS
	local name: Formations.FormationName = if formation == "Column"
			or formation == "Loose"
			or Formations.fixedShape(formation)
		then formation :: any
		else "Line"
	local widthChanged = ((files or 0) ~= view.files or (spacing or 1) ~= view.spacing) and view.drawn[1] ~= nil
	local lost = false
	for i = 1, view.slots do
		if view.mask[i] and not mask[i] then
			lost = true
			break
		end
	end
	if lost then
		view.closingAt = now -- the living close the gap, each at his own moment
	end
	view.files = files or 0
	view.spacing = spacing or 1
	-- The width the server sends (gaps closed); a square lays itself out from the living.
	files = if not Formations.fixedShape(name)
			and files
			and files > 0
		then files
		else Formations.defaultFiles(name, strength)
	local layout = Formations.layout(
		name,
		files,
		mask,
		nil,
		if Formations.fixedShape(name) then 1 else view.spacing,
		if view.horses then Formations.CAVALRY_RANKS else nil,
		view.gun
	)
	local alpha = math.clamp((now - view.easeStart) / EASE, 0, 1)
	for i = 1, view.slots do
		local current = if view.from[i] and view.to[i] then view.from[i]:Lerp(view.to[i], alpha) else nil
		local p = layout[i]
		local target = if p then Vector2.new(p.x, p.z) else (current or Vector2.zero)
		view.from[i] = current or target
		view.to[i] = target
	end
	view.easeStart = now
	view.formation = formation
	view.mask = table.clone(mask)
	if (widthChanged or lost) and view.role ~= "Artillery" then -- (gunners keep their places: Battery.posts)
		-- Men walk from where they stand (their drawn spots) to the nearest new spot.
		for i = 1, view.slots do
			view.from[i] = view.to[i]
		end
		remap(view, function(slot: number): Vector3?
			local p = view.to[slot]
			if p == nil then
				return nil
			end
			return slotCFrame(view.lastX, view.lastZ, view.lastFacing, p.X, p.Y, TORSO_Y).Position
		end)
	end
end

--[[
	Queues this regiment's soldiers for the frame's BulkMoveTo. (x, z) is the front center in world
	studs. pose names the pose for near soldiers (nil: not posed this frame), span stretches it (the
	reload time); nearLeft is how many more may be posed.
	Returns (rigs moved, nearLeft).
]]
function RegimentView.update(
	view: View,
	x: number,
	z: number,
	facing: number,
	now: number,
	pose: string?,
	span: number?,
	poseTime: number?, -- the pose's own clock (the reload runs from the volley); default `now`
	nearLeft: number,
	parts: { BasePart },
	cframes: { CFrame },
	firedAt: number?, -- client clock of the regiment's last volley
	-- one man's musket going off (flash, glow, smoke); snapped: only the powder in his pan did
	onShot: ((pos: Vector3, facing: number, snapped: boolean) -> ())?,
	regimentSpeed: number?, -- studs/s the regiment is moving (caps how fast its men walk)
	aim: Vector3?, -- the target's centre (world): firing men turn toward it (Dec 24)
	clipNear: number? -- studs within which men play the real clips (default AnimConfig.NEAR)
): (number, number)
	local camPos = workspace.CurrentCamera.CFrame.Position
	local turn = math.atan2(math.sin(facing - view.lastFacing), math.cos(facing - view.lastFacing))
	view.lastX, view.lastZ, view.lastFacing = x, z, facing
	local here, placed = Vector2.new(x, z), view.placed
	local elsewhere = placed ~= nil and (here - placed).Magnitude > MOVED
	view.placed = here
	local regroup = view.regroup == true and view.brawl == nil
	if regroup then
		view.regroup = nil
	end
	if (math.abs(turn) > math.rad(100) or regroup) and view.drawn[1] ~= nil and view.role ~= "Artillery" then
		-- An about-face, or the end of a brawl: everyone takes the nearest spot in the front from where he stands.
		remap(view, function(slot: number): Vector3?
			local p = view.to[slot]
			if p == nil then
				return nil
			end
			return slotCFrame(x, z, facing, p.X, p.Y, TORSO_Y).Position
		end)
	end
	-- The rolling volley (Jeremy Dec 21): fire starts at two or three men and runs along the line in
	-- about a second; each man levels his musket, fires at his own moment, then reloads.
	local volleyAt = firedAt or -math.huge
	if volleyAt ~= view.volleyAt then
		local gap = volleyAt - view.volleyAt
		if gap > 0.5 and gap < 15 then
			view.turn = math.clamp(gap * RegimentView.LOOSE_EVERY, 12, 60)
		end
		view.volleyAt = volleyAt
		view.volleys = (view.volleys or 0) + 1
		table.clear(view.shot)
		table.clear(view.starts)
		for _ = 1, 2 + math.random(0, 1) do
			table.insert(view.starts, (math.random() - 0.5) * 2)
		end
	end
	local halfWidth = 1
	for s = 1, view.slots do
		local p = view.to[s]
		if p then
			halfWidth = math.max(halfWidth, math.abs(p.X))
		end
	end
	local square = view.formation == "Square"
	local since = now - volleyAt
	-- Its own smoke bank hides its far muskets and bayonets (Dec 22: thin dark lines showed through
	-- it). Seen from in front of the regiment and far off, they fade while the bank lasts.
	do
		local fx, fz = math.sin(facing), math.cos(facing)
		local ahead = (camPos.X - x) * fx + (camPos.Z - z) * fz
		local far = (Vector3.new(x, camPos.Y, z) - camPos).Magnitude
		local fade = 0
		if ahead > RegimentView.SMOKE_AHEAD and far > RegimentView.SMOKE_FAR and since < RegimentView.SMOKE_LIFE then
			fade = math.clamp((RegimentView.SMOKE_LIFE - since) / 3, 0, 1) * 0.9
		end
		fade = math.round(fade * 10) / 10
		if fade ~= view.smokeFade then
			view.smokeFade = fade
			for _, rig in view.rigs do
				for _, part in rig.model:GetChildren() do
					local n = part.Name
					if
						part:IsA("BasePart")
						and (n == "Musket" or n == "MusketMetal" or n == "Bayonet" or n == "Ramrod")
					then
						part.LocalTransparencyModifier = fade
					end
				end
			end
		end
	end
	local dt = math.clamp(now - view.lastNow, 0, 0.5)
	view.lastNow = now
	local cap = Locomotion.cap(regimentSpeed or 0)
	local moved = 0
	for i = 1, view.slots do
		local rig = view.rigs[i]
		local local2 = view.to[i]
		local follow, lean, offset = quirk(i)
		local fighter = if view.brawl then view.brawl[i] else nil
		local soldier = i <= view.slots - Formations.BEARERS
		-- The front rank goes up to the stakes to work at them (FieldClips).
		local atStakes = view.staking ~= nil
			and not fighter
			and soldier
			and local2.Y < Formations.RANK_SPACING / 2
			and FieldClips.works(pose)
		local stepUp = if atStakes then FieldClips.STEP_UP else 0
		local spot = slotCFrame(x, z, facing, local2.X + offset, local2.Y - stepUp, TORSO_Y)
		local manFacing = facing
		if square and soldier then
			manFacing += FieldClips.outward(local2.X, local2.Y, halfWidth)
		end
		local cf = spot * CFrame.Angles(0, lean, 0)
		local speed = 0
		if view.mask[i] then
			-- Each man walks to his own spot (Locomotion): speeds up and brakes, faces the way he
			-- walks and turns to the ordered facing when there. A regiment put somewhere else (a new
			-- battle, a long hitch) has him there at once; a man a melee led far off comes back on foot.
			local st = view.loco[i]
			local served = if view.serving then view.serving[i] else nil
			local at = if served then served.root.Position else spot.Position
			if st == nil or view.fallen[i] or (elsewhere and not fighter) then
				st = Locomotion.new(at.X, at.Z, facing + lean, view.horses ~= nil)
				view.loco[i] = st
				if fighter then
					fighter.pos = st
				end
			end
			assert(st, "locomotion state")
			local u = (follow - 2.6) / 2.4
			-- After a loss each man closes up at his own moment, 0.5 to 2 s later; otherwise a
			-- small stagger as the line steps off.
			local delay = if now - view.closingAt < 0.3 then 0.5 + u * 1.5 else u * 0.8 -- Dec 23: was 0.3
			if fighter then
				-- In a brawl the drawn brawl moves him (SoldierRenderer steps it); his speed from
				-- how far he went.
				local lx, lz = fighter.lastX or st.x, fighter.lastZ or st.z
				speed = if dt > 0 then math.sqrt((st.x - lx) ^ 2 + (st.z - lz) ^ 2) / dt else 0
				fighter.lastX, fighter.lastZ = st.x, st.z
			else
				-- Round trees the same way the Sim's men go (Steer, item 11).
				local stray = (st.x - at.X) ^ 2 + (st.z - at.Z) ^ 2 > STRAY ^ 2
				local pace = if stray then math.max(cap, JOG) else cap
				speed = Steer.step(WORLD, st, at.X, at.Z, manFacing + lean, dt, pace, delay)
			end
			-- A gunner walks to his place at the gun (a guard taking a fallen man's); there, the gun's
			-- drill moves him.
			local arrived: number? = nil
			local ride = if served then served.ride else nil
			view.hits[i] = nil :: any
			st.mounted = view.horses ~= nil or ride ~= nil
			if served and not fighter and not ride and not served.wait then
				if view.atGun[i] == nil and math.abs(st.x - at.X) + math.abs(st.z - at.Z) < GUN_REACH then
					view.atGun[i] = now
				end
				arrived = view.atGun[i]
			else
				view.atGun[i] = nil
			end
			local teamHorse = if served and arrived then served.horse else nil -- (in the saddle, not on his way to it)
			view.saddled[i] = (if served and teamHorse then { horse = teamHorse, mate = served.mate } else nil) :: any
			if ride then
				SoldierFactory.disarm(rig, false)
				SoldierFactory.mount(rig, true) -- a battery's rider: his sabre out
			else
				if view.horses == nil and rig.mounted then
					SoldierFactory.mount(rig, false)
				end
				local working = atStakes
					and Locomotion.offSpot(st) < 1.5
					and (st.x - camPos.X) ^ 2 + (st.z - camPos.Z) ^ 2 < AnimConfig.NEAR ^ 2
				SoldierFactory.maul(rig, working and view.staking == "on")
				SoldierFactory.disarm(rig, arrived ~= nil or working)
			end
			local pos = Vector3.new(st.x, TORSO_Y + Current.height(st.x, st.z), st.z)
			local yaw = st.yaw
			if aim and since < AIM_TURN_END and not fighter and view.horses == nil then
				-- Dec 24: men aim at the target's centre (Sim Arcs.aimPoint), so each turns his body
				-- and musket toward it as the volley starts (up to 45°), holds through his shot,
				-- then turns back to the front.
				local w = math.clamp(since / AIM_TURN_IN, 0, 1)
					* math.clamp((AIM_TURN_END - since) / AIM_TURN_OUT, 0, 1)
				local want = math.atan2(aim.X - st.x, aim.Z - st.z)
				local diff = math.atan2(math.sin(want - yaw), math.cos(want - yaw))
				yaw += math.clamp(diff, -AIM_TURN_MAX, AIM_TURN_MAX) * w
			end
			cf = CFrame.lookAt(pos, pos + Vector3.new(math.sin(yaw), 0, math.cos(yaw)))
			view.drawn[i] = cf
			if view.fallen[i] then
				view.fallen[i] = false -- back from the dead (a refill or a corrected mask)
				if view.ragdolled[i] then
					view.ragdolled[i] = false
					Ragdoll.restore(rig)
				end
				local revive = RegimentView.onRevive
				if revive then
					revive(view, i) -- drops his body from the fading list and shows him again
				end
			end
			view.pending[i] = false
			if view.dying[i] then
				view.dying[i] = nil -- alive after all (a corrected mask, a refill)
				if view.bouts then
					Bouts.forget(view.bouts, view.id * 1000 + i)
				end
				if view.rides then
					RideScenes.forget(view.rides, view.id * 1000 + i)
				end
			end
			if ride then
				-- A battery's rider on a horse out of its team (BatteryView): he cuts at the men round him.
				table.insert(parts, rig.root)
				table.insert(cframes, ride)
				view.drawn[i] = ride
				moved += 1
				SoldierFactory.gait(rig, "", 1)
				local name: string?, cu = "ride_sit", ((now + i * 0.37) / 2.4) % 1
				if fighter then
					local cut, at2 = BrawlClips.ride(fighter, view.struck or {}, now)
					if cut then
						name, cu = cut, at2
					end
				end
				SoldierFactory.playClip(
					rig,
					SoldierFactory.riderClip(rig, name :: string),
					math.clamp(cu, 0, 1),
					now,
					false
				)
				continue
			end
			if served and arrived then
				local root = served.root
				local k = math.clamp((now - arrived) / GUN_BLEND, 0, 1)
				cf = if k >= 1 then root else cf:Lerp(root, k)
				view.drawn[i] = cf
				st.x, st.z = root.X, root.Z
				local look = root.LookVector
				st.yaw = math.atan2(look.X, look.Z)
				table.insert(parts, rig.root)
				table.insert(cframes, cf)
				moved += 1
				SoldierFactory.gait(rig, "", 1)
				local cheer, cheerU = nil :: string?, 0
				if view.cheerAt and served.horse == nil then
					cheer, cheerU = FieldClips.cheer(now - view.cheerAt, i, "gunner")
				end
				if cheer then
					SoldierFactory.playClip(rig, cheer, cheerU, now, false)
				elseif served.joints then
					SoldierFactory.playJoints(rig, served.joints, now)
				else
					SoldierFactory.playClip(rig, "ride_sit", ((now + i * 0.37) / 2.4) % 1, now, false)
				end
				continue
			end
			local horse = if view.horses then view.horses[i] else nil
			local saddle = cf
			if horse then
				Horses.up(horse)
				-- Cavalry step 1: the horse under the man's spot, hooves on the slope; parked past
				-- Horses.FAR. The riders come with step 3: until then the horsemen are parked.
				local look = cf.LookVector
				local dist = (cf.Position - camPos).Magnitude
				local hc = if dist > Horses.FAR
					then Horses.HIDDEN
					else Horses.stand(horse, cf.X, cf.Z, math.atan2(look.X, look.Z))
				if dist <= Horses.ANIMATE then
					Horses.animate(horse, speed, dt, i) -- step 2: the gait from his real speed
				end
				table.insert(parts, horse.root)
				table.insert(cframes, hc)
				-- Step 3: the rider in the saddle (his root this far above the seat: the hips sit on it).
				SoldierFactory.mount(rig, true)
				table.insert(parts, rig.root)
				saddle = if hc == Horses.HIDDEN then HIDDEN else Horses.seat(horse, hc) * RIDER_UP
				table.insert(cframes, saddle)
				moved += 1
			else
				table.insert(parts, rig.root)
				table.insert(cframes, cf)
			end
			moved += 1
			for k, hinge in rig.flagJoints do
				-- The flag waves: each segment swings a little after the one before it.
				hinge.Transform = CFrame.Angles(0, math.sin(now * 2.3 - k * 0.9 + i) * (0.18 + 0.1 * k), 0)
			end
			local manPose, manTime = pose, poseTime or now
			-- Loose order fires aimed shots a few men at a time (Sim Fire.skirmishers): each time the
			-- regiment fires, only every LOOSE_EVERY-th man, a different few each time.
			local inThisShot = view.formation ~= "Loose" or (i + (view.volleys or 0)) % RegimentView.LOOSE_EVERY == 0
			if horse then
				-- Riders' pistols (Sim Fire): the front rank fires, not the rear or the bearers.
				inThisShot = local2.Y < Formations.RANK_SPACING and i <= view.slots - Formations.BEARERS
			end
			if square and soldier then
				-- A face fires at what is before it; the kneeling men keep their bayonets out.
				inThisShot = aim ~= nil
					and not FieldClips.kneels(i)
					and FieldClips.faces(manFacing, math.atan2(aim.X - cf.X, aim.Z - cf.Z))
				if not inThisShot and pose and STANDING[pose] then
					manPose = "stand"
				end
			end
			if atStakes then
				inThisShot = false -- (a maul in his hands)
			end
			local shotAgo: number? = nil -- seconds since his own shot in this volley (before it: under 0)
			-- Light infantry in loose order (Dec 24): each man loads after his own shot, not all of them
			-- again at every few shots of the regiment, and some wait and fire from one knee.
			local man: SkirmishClips.Man? = nil
			if
				view.role == "Light"
				and view.formation == "Loose"
				and not fighter
				and i <= view.slots - Formations.BEARERS
			then
				man = view.skirmish[i] or SkirmishClips.new()
				view.skirmish[i] = man :: SkirmishClips.Man
			else
				view.skirmish[i] = nil
			end
			local manSpan, shooting = span, false
			if since < 2.5 and inThisShot then
				local nearest = math.huge
				for _, s in view.starts do
					nearest = math.min(nearest, math.abs(local2.X / halfWidth - s))
				end
				local fireAt = nearest * 0.6 + u * 0.25
				shotAgo = since - fireAt
				if since < fireAt then
					manPose, manTime = "present", now -- levelled, waiting for his moment
					shooting = true
				else
					if not view.shot[i] then
						view.shot[i] = true
						if man then
							SkirmishClips.shot(man, now)
						end
						if Locomotion.offSpot(st) > 3 then
							-- Still walking to his spot: no flash from a man visibly off it.
							view.offSpotShots += 1
						elseif aim and LineOfSight.wallBetween(MAP_GRID, cf.X, cf.Z, aim.X, aim.Z) then
							-- Dec 24: a building between him and the target: he holds (no flash, no ball).
							view.walledShots += 1
						elseif onShot and horse then
							local look = saddle.LookVector
							onShot((saddle * PISTOL_MUZZLE).Position, math.atan2(look.X, look.Z), snaps(view, i))
						elseif onShot then
							local look = cf.LookVector -- his musket's way (turned toward the target)
							local high = if man and man.down then 1.3 - SkirmishClips.DROP else 1.3
							onShot(
								(cf * CFrame.new(0.6, high, -3.2)).Position,
								math.atan2(look.X, look.Z),
								snaps(view, i)
							)
						end
					end
					if since - fireAt < 0.6 then
						manPose, manTime = "fire", since - fireAt
						shooting = true
					elseif pose == "reload" then
						manTime = (poseTime or now) - fireAt
					end
				end
			end
			if man and not shooting then
				if Locomotion.gait(speed) ~= "idle" and man.shotAt then
					man.shotAt += dt -- he loads on the halt
				end
				if pose == "stand" or pose == "reload" or pose == "present" or pose == "makeReady" then
					local next = pose ~= "stand"
						and pose ~= "reload"
						and (i + (view.volleys or 0) + 1) % RegimentView.LOOSE_EVERY == 0
					manPose, manTime, manSpan = SkirmishClips.pose(man, now, view.turn or 20, next)
				end
			end
			if pose ~= nil and nearLeft > 0 then
				nearLeft -= 1
				-- His legs go by his own speed: standing while he waits or has arrived, marching
				-- in step with the ground he covers while he walks (unless he is firing).
				local busy = manPose == "present" or manPose == "fire" or manPose == "charge" or manPose == "melee"
				if not busy then
					if Locomotion.gait(speed) == "idle" then
						if manPose == "march" then
							manPose = "stand"
						end
					else
						manPose = "march"
						manTime = st.phase * Poses.period("march") - Poses.offset(i)
					end
				end
				local target = Poses.sample(
					manPose or pose,
					manTime,
					i,
					if man then manSpan elseif manPose == pose then span else nil
				)
				-- Ease toward the pose (about 0.3 s to settle) so muskets swing up and down
				-- instead of snapping.
				local prevA = view.angles[i]
				local a = target
				if prevA then
					local k = 1 - math.exp(-dt / 0.1)
					a = {
						rs = prevA.rs + (target.rs - prevA.rs) * k,
						ls = prevA.ls + (target.ls - prevA.ls) * k,
						rh = prevA.rh + (target.rh - prevA.rh) * k,
						lh = prevA.lh + (target.lh - prevA.lh) * k,
						m = prevA.m + (target.m - prevA.m) * k,
					}
				end
				view.angles[i] = a
				if rig.r15 and horse then
					-- A rider: no walking legs; the mounted clip in step with his horse.
					SoldierFactory.gait(rig, "", 1)
					local name, cu = Horses.riderClip(horse, now, i)
					if fighter then
						-- In a brawl: sabre up at his man, leaning out to hack down at him, the hits he takes.
						local fname, fu = BrawlClips.ride(fighter, view.struck or {}, now)
						if view.rides then
							local part, pu = RideScenes.clip(view.rides, fighter.key, now) -- his part in a scene
							if part then
								fname, fu = part, pu
							end
						end
						if fname then
							name, cu = fname, fu
						end
					end
					if view.cheerAt and not fighter then
						local cheer, cheerU = FieldClips.cheer(now - view.cheerAt, i, "rider")
						if cheer then
							name, cu = cheer, cheerU
						end
					end
					name = SoldierFactory.riderClip(rig, name)
					local pistol = view.arms and view.arms.pistol
					if pistol then
						local p = view.pistols[i] or PistolClips.new()
						view.pistols[i] = p
						local clip, pu = nil, 0
						if fighter or Locomotion.gait(speed) ~= "idle" or i > view.slots - Formations.BEARERS then
							PistolClips.away(p)
						else
							clip, pu = PistolClips.clip(p, pose == "makeReady" or pose == "present", shotAgo, now)
						end
						if SoldierFactory.sidearm(rig, if clip then pistol else nil) and clip then
							name, cu = clip, pu
						end
					end
					SoldierFactory.playClip(rig, name, math.clamp(cu, 0, 1), now, false)
				elseif rig.r15 then
					-- Legs and body from Roblox's own walk / run at his speed; the musket arms over
					-- them (written after the Animator, SoldierFactory.pose). Standing, no track: Roblox's
					-- idle bends the block body's knees apart, and a man in the ranks stands straight,
					-- feet together (Dec 22).
					local g = Locomotion.gait(speed)
					local name = if g == "idle" then "" elseif g == "walk" then "walk" else "run"
					local rate = if g == "idle" then 1 else Locomotion.rate(speed, SoldierFactory.ANIM_SPEED[name] or 8)
					SoldierFactory.gait(rig, name, rate)
					local bearer = i > view.slots - Formations.BEARERS
					-- Round 3: near men aim, fire and reload with the real clips (AnimConfig).
					local clipName, clipU = nil, 0
					local inScene = false
					if
						AnimConfig.ENABLED
						and not bearer
						and (cf.Position - camPos).Magnitude <= (clipNear or AnimConfig.NEAR)
					then
						local marching = g ~= "idle"
						if fighter then
							-- The clash (Dec 22): his own fight with the man he is on.
							if view.bouts then
								clipName, clipU = Bouts.clip(view.bouts, fighter.key, now) -- his part in the scene
							end
							if clipName == nil and view.rides then
								clipName, clipU = RideScenes.clip(view.rides, fighter.key, now)
							end
							if clipName == nil then
								clipName, clipU = BrawlClips.clip(fighter, view.struck or {}, now)
							end
							inScene = KeyClips.isScene(clipName :: string)
						elseif manPose == "melee" then
							clipName, clipU = "guard", ((now + u) % 2) / 2 -- hand to hand with horse
						elseif manPose == "charge" then
							clipName, clipU = "charge", (now + u * 0.3) % 0.62 / 0.62
						elseif manPose == "present" or manPose == "makeReady" then
							view.aimSince[i] = view.aimSince[i] or now
							clipName, clipU = "aim", (now - view.aimSince[i]) / AnimConfig.AIM_SECONDS
						elseif manPose == "fire" then
							clipName, clipU = "fire", manTime / 0.7
						elseif manPose == "reload" or (pose == "reload" and marching) then
							if marching then
								clipName, clipU = "port", 0 -- port arms while he marches; resumes on the halt
							else
								local share = manTime / math.max(manSpan or 20, 1)
								clipName, clipU = "reload", share + (u - 0.5) * 2 * AnimConfig.OFFSET
							end
						else
							-- Standing or marching (Dec 22, "they hold the musket weird"): shoulder arms, the
							-- musket upright in front of the right shoulder, the butt in the hand at the hip.
							clipName, clipU = "shoulder", 0
						end
						if clipName ~= "aim" then
							view.aimSince[i] = nil
						end
						if man then
							if marching then
								SkirmishClips.stand(man)
							else
								local knee, kneeU =
									SkirmishClips.clip(man, i, manPose or "stand", now, view.aimSince[i], manTime)
								if knee then
									clipName, clipU = knee, kneeU
								end
							end
						end
						-- What he does when he isn't fighting (FieldClips).
						local field: string?, fieldU = nil, 0
						local free = not marching and not fighter
						if not (free and square) then
							view.braced[i] = nil :: any
						end
						if free and view.cheerAt then
							field, fieldU = FieldClips.cheer(now - view.cheerAt, i)
						elseif free and view.act and manPose == "stand" then
							field, fieldU = view.act(i, now)
						elseif free and view.staking and atStakes and Locomotion.offSpot(st) < 1.5 then
							field, fieldU = FieldClips.stakes(view.staking, now, i)
						elseif free and square then
							view.braced[i] = view.braced[i] or now
							if FieldClips.kneels(i) then
								field, fieldU = FieldClips.brace(now - view.braced[i], i)
							elseif manPose == "stand" then
								field, fieldU = "guard", ((now + u) % 2) / 2
							end
						end
						if field then
							clipName, clipU = SoldierFactory.handClip(rig, "shoulder", 0, now) -- (a sabre goes back first)
							if clipName == "shoulder" then
								clipName, clipU = field, fieldU
							end
							SoldierFactory.playClip(rig, clipName :: string, math.clamp(clipU, 0, 1), now, false)
						elseif clipName then
							clipName, clipU = SoldierFactory.handClip(rig, clipName :: string, clipU, now)
							SoldierFactory.playClip(
								rig,
								clipName :: string,
								math.clamp(clipU, 0, 1),
								now,
								marching and not inScene
							)
						end
					end
					if clipName == nil then
						if man then
							SkirmishClips.stand(man) -- too far for the clips: drawn on his feet
						end
						SoldierFactory.clipOff(rig)
						if bearer then
							-- A bearer holds the pole up in his right hand; no musket drill.
							local mode: any = if fighter
								then "fight"
								elseif view.cheerAt then "cheer"
								elseif pose == "charge" then "charge"
								elseif g ~= "idle" then "march"
								else nil
							local tip = FieldClips.colours(mode, now, i)
							if view.dip then
								tip += view.dip(i, now)
							end
							SoldierFactory.pose(rig, SoldierFactory.BEARER_ARM - tip, 0, 0, false)
						else
							SoldierFactory.pose(rig, a.rs, a.ls, a.m, busy or manPose == "reload")
						end
					end
				else
					rig.joints[1].Transform = CFrame.Angles(0, 0, a.rs)
					rig.joints[2].Transform = CFrame.Angles(0, 0, a.ls)
					rig.joints[3].Transform = CFrame.Angles(0, 0, a.rh)
					rig.joints[4].Transform = CFrame.Angles(0, 0, a.lh)
					local grip = rig.joints[5]
					if grip then
						grip.Transform = CFrame.Angles(a.m, 0, 0)
					end
				end
			elseif rig.r15 and horse then
				-- A rider past the near budget still sits (never standing on the saddle).
				SoldierFactory.gait(rig, "", 1)
				SoldierFactory.sidearm(rig, nil)
				SoldierFactory.playClip(rig, SoldierFactory.riderClip(rig, "ride_sit"), 0, now, false)
			elseif rig.r15 then
				SoldierFactory.gait(rig, "", 1) -- not posed this frame (too many near): no animation cost
				SoldierFactory.clipOff(rig)
			end
		elseif view.dying[i] and not view.fallen[i] then
			-- Killed in a paired scene: his half of it plays to its end, and he lies as it leaves him.
			local m, share = nil, 1
			local key = view.id * 1000 + i
			if view.bouts then
				m, share = Bouts.dying(view.bouts, key, now)
			end
			local off = if m == nil and view.rides then view.rides.dying[key] else nil -- (or a horseman's scene)
			if m == nil and view.rides then
				m, share = RideScenes.dying(view.rides, key, now)
			end
			if
				m == nil or (off and view.dying[i] == "up" and now - (view.slainAt[i] or now) > RegimentView.SCENE_WAIT)
			then
				-- His scene is gone, or its blow never comes (two horsemen who can't close): he dies without it.
				if view.dying[i] == "down" then
					view.fallen[i] = true
				else
					view.dieAt[i], view.byHand[i] = now, true
				end
				view.dying[i] = nil
				if view.bouts then
					Bouts.forget(view.bouts, key)
				end
				if view.rides then
					RideScenes.forget(view.rides, key)
				end
				continue
			end
			local horse = if view.horses then view.horses[i] else nil
			local onDown = RegimentView.onDown
			if m and off and off.rider and horse then
				-- A horseman: struck in the saddle he goes limp and off it, and his horse runs on without him.
				local hc = Horses.stand(horse, m.pos.x, m.pos.z, m.pos.yaw)
				local last = view.drawn[i] or cf
				local gone = math.sqrt((m.pos.x - last.X) ^ 2 + (m.pos.z - last.Z) ^ 2)
				local pace = if dt > 0 then math.min(gone / dt, 40) else 0
				Horses.animate(horse, pace, dt, i)
				table.insert(parts, horse.root)
				table.insert(cframes, hc)
				cf = CFrame.new(m.pos.x, hc.Y, m.pos.z) * CFrame.Angles(0, m.pos.yaw + math.pi, 0)
				view.drawn[i] = cf
				local seat = Horses.seat(horse, hc) * RIDER_UP
				moved += 2
				SoldierFactory.gait(rig, "", 1)
				if now >= m.down then
					view.dying[i] = nil
					view.dieAt[i] = nil
					view.fallen[i] = true
					RideScenes.forget(view.rides :: RideScenes.State, key)
					SoldierFactory.clipOff(rig)
					Horses.bolt(horse, cf, math.max(pace, 4), i)
					unhorse(view, i, seat, 1, pace, parts, cframes) -- (in every scene the other is on his right)
					continue
				end
				table.insert(parts, rig.root)
				table.insert(cframes, seat)
				SoldierFactory.playClip(rig, SoldierFactory.riderClip(rig, m.clip), share, now, false)
			elseif m then
				local at = Vector3.new(m.pos.x, TORSO_Y + Current.height(m.pos.x, m.pos.z), m.pos.z)
				cf = CFrame.lookAt(at, at + Vector3.new(math.sin(m.pos.yaw), 0, math.cos(m.pos.yaw)))
				view.drawn[i] = cf
				table.insert(parts, rig.root)
				table.insert(cframes, cf)
				moved += 1
				SoldierFactory.gait(rig, "", 1)
				local name, at2 = SoldierFactory.handClip(rig, m.clip, share, now)
				SoldierFactory.playClip(rig, name, at2, now, false)
			end
			if view.dying[i] == "up" and (m == nil or now >= m.down) then
				view.dying[i] = "down"
				if onDown then
					onDown(view, i, view.drawn[i] or cf)
				end
			end
			if share >= 1 then
				view.fallen[i] = true
				view.dying[i] = nil
				view.dieAt[i] = nil
				if view.bouts then
					Bouts.forget(view.bouts, key)
				end
				if view.rides then
					RideScenes.forget(view.rides, key)
				end
			end
		elseif
			fighter
			and pose ~= nil
			and not view.fallen[i]
			and not view.pending[i]
			and view.dieAt[i] == nil
			and RegimentView.onSlain
			and sceneNear(view, i, camPos, clipNear)
			and RegimentView.onSlain(view, i)
		then
			view.slainAt[i] = now
			view.dying[i] = "up" -- (his clip starts on the next frame, from the pose he is in)
		elseif not view.fallen[i] and not view.pending[i] then
			-- Men drop one at a time as the volley's balls arrive, not all on one frame.
			local horse = if view.horses then view.horses[i] else nil
			local where = view.drawn[i] or cf
			if horse and horse.fall == nil and horse.root.Position.Y > -100 then
				where = Horses.seat(horse, horse.root.CFrame) * RIDER_UP
			end
			local at = view.dieAt[i]
			if at == nil then
				view.byHand[i] = fighter ~= nil
				-- (A horseman struck at the gallop falls at once, he can't hang there.)
				at = now + (if view.hits[i] or (fighter and horse) then 0 else ((follow - 2.6) / 2.4) * 0.9)
				view.dieAt[i] = at
			end
			if now >= at :: number then
				view.fallen[i] = true
				local pace, side = 0, RiderFall.side(i)
				local hit, thrown = view.hits[i], nil :: Vector3?
				local team = view.saddled[i]
				local up = horse or (if team then team.horse else nil)
				if hit and up then
					-- A gun's work (HorseHit): horse and man each go their own way.
					local flat = where.LookVector * Vector3.new(1, 0, 1)
					flat = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.zAxis
					pace = up.speed
					local fate = HorseHit.fate(hit, flat.X, flat.Z, pace, i)
					local from = if horse then view.drawn[i] or cf else up.root.CFrame
					side, thrown = -fate.side, Vector3.new(fate.vx, fate.vy, fate.vz)
					-- (A team's horse can't run off in its traces: it goes down with its driver. But of a pair one
					-- always lives, to pull the gun.)
					local down = if horse then fate.down else team.mate ~= nil and team.mate.fall == nil
					if down then
						local shove = Vector3.new(hit.dirX, 0, hit.dirZ) * fate.shove
						Horses.fall(up, from, i, fate.side, shove)
					elseif horse then
						Horses.bolt(horse, from, pace, i, math.atan2(hit.dirX, hit.dirZ))
					end
				elseif horse then
					-- The rider leaves the saddle from where he sat. Killed hand to hand, it was he who was
					-- struck: the horse runs off. Shot, it goes down with him (Horses.stepFalls), he on its other side.
					pace = horse.speed
					if view.byHand[i] then
						Horses.bolt(horse, view.drawn[i] or cf, pace, i)
					else
						Horses.fall(horse, view.drawn[i] or cf, i)
						local fall = horse.fall
						side = RiderFall.side(i, if fall then fall.side else nil)
					end
				end
				SoldierFactory.clipOff(rig) -- no ramrod or cartridge on the dead
				SoldierFactory.maul(rig, false)
				view.dieAt[i] = nil
				SoldierFactory.gait(rig, "", 1)
				-- Every death ragdolls when SoldierRenderer has room (Dec 21); else the plain fall.
				local hook = RegimentView.onDeath
				view.hits[i], view.saddled[i] = nil :: any, nil :: any
				if horse or team or rig.mounted then
					unhorse(view, i, where, side, pace, parts, cframes, thrown)
				elseif not (hook and hook(view, i, where)) then
					table.insert(parts, rig.root)
					table.insert(cframes, where * FALL)
				end
			else
				table.insert(parts, rig.root)
				table.insert(cframes, where)
			end
			moved += 1
		end
	end
	return moved, nearLeft
end

-- World position of a slot's man as last drawn (for timing a ball's arrival).
function RegimentView.slotPosition(view: View, slot: number): Vector3
	local st = if view.brawl then view.loco[slot] else nil
	if st then
		-- In a brawl he is wherever the fight took him, not at his place in the ranks.
		return Vector3.new(st.x, TORSO_Y + Current.height(st.x, st.z), st.z)
	end
	local p = view.to[slot] or Vector2.zero
	return slotCFrame(view.lastX, view.lastZ, view.lastFacing, p.X, p.Y, TORSO_Y).Position
end

--[[
	Far LOD (bible 8.2, 9B.4): beyond 350 studs each living soldier is one simple block in the coat
	colour with a faction-colour cap, so two red-coated sides still differ at full zoom. The living
	rigs are parked out of sight; the dead stay where they fell.
]]

local function farPart(name: string, color: Color3, size: Vector3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.Color = color
	p.Size = size
	p.CFrame = HIDDEN
	p.Parent = workspace
	return p
end

-- Far LOD (8.2): each soldier is one simple block in his coat colour with a faction-colour cap,
-- 2 parts instead of a rig's ~27, built once per regiment the first time it goes far.
local FAR_BODY = Vector3.new(1.2, 4.4, 0.9)
local FAR_CAP = Vector3.new(1.2, 0.6, 0.9)

local function ensureStrip(
	view: View,
	coat: Color3,
	faction: Color3
): { body: { Part }, band: { Part }, shown: { boolean } }
	if view.strip then
		return view.strip :: any
	end
	local body, band, shown = {}, {}, {}
	for i = 1, view.slots do
		body[i] = farPart("FarSoldier", coat, FAR_BODY)
		band[i] = farPart("FarCap", faction, FAR_CAP)
		shown[i] = false
	end
	local strip = { body = body, band = band, shown = shown }
	view.strip = strip
	return strip
end

-- Switches the far LOD on or off. Returns how many parts it moved (queued for BulkMoveTo).
function RegimentView.setFar(
	view: View,
	far: boolean,
	coat: Color3,
	faction: Color3,
	parts: { BasePart },
	cframes: { CFrame }
): number
	if far == view.far then
		return 0
	end
	view.far = far
	local moved = 0
	if far then
		ensureStrip(view, coat, faction)
		for _, horse in view.horses or {} do
			if horse.fall == nil then -- (the shot ones stay where they fell)
				table.insert(parts, horse.root)
				table.insert(cframes, Horses.HIDDEN)
			end
		end
		for i = 1, view.slots do
			SoldierFactory.gait(view.rigs[i], "", 1) -- hidden: no animation cost
			if view.mask[i] then
				table.insert(parts, view.rigs[i].root)
				table.insert(cframes, HIDDEN)
				moved += 1
			end
		end
	elseif view.strip then
		local strip = view.strip :: any
		for i = 1, view.slots do
			if strip.shown[i] then
				strip.shown[i] = false
				table.insert(parts, strip.body[i])
				table.insert(cframes, HIDDEN)
				table.insert(parts, strip.band[i])
				table.insert(cframes, HIDDEN)
				moved += 2
			end
		end
	end
	return moved
end

-- Places the far blocks on the living men (queued for BulkMoveTo). Returns how many it moved.
function RegimentView.updateFar(
	view: View,
	x: number,
	z: number,
	facing: number,
	parts: { BasePart },
	cframes: { CFrame }
): number
	view.lastX, view.lastZ, view.lastFacing = x, z, facing
	local strip = view.strip
	if strip == nil then
		return 0
	end
	local moved = 0
	for i = 1, view.slots do
		local p: Vector2? = view.to[i]
		if view.mask[i] and p ~= nil then
			strip.shown[i] = true
			table.insert(parts, strip.body[i])
			table.insert(cframes, slotCFrame(x, z, facing, p.X, p.Y, 2.2))
			table.insert(parts, strip.band[i])
			table.insert(cframes, slotCFrame(x, z, facing, p.X, p.Y, 4.7))
			moved += 2
		elseif strip.shown[i] then
			strip.shown[i] = false
			table.insert(parts, strip.body[i])
			table.insert(cframes, HIDDEN)
			table.insert(parts, strip.band[i])
			table.insert(cframes, HIDDEN)
			moved += 2
		end
	end
	return moved
end

function RegimentView.destroy(view: View)
	local strip = view.strip
	if strip then
		for i = 1, #strip.body do
			strip.body[i]:Destroy()
			strip.band[i]:Destroy()
		end
		view.strip = nil
	end
	for i, rig in view.rigs do
		if view.ragdolled[i] then
			Ragdoll.restore(rig)
		end
		if view.smokeFade > 0 then
			for _, part in rig.model:GetChildren() do
				if part:IsA("BasePart") then
					part.LocalTransparencyModifier = 0 -- (or the next regiment gets half-faded muskets)
				end
			end
		end
		SoldierFactory.release(rig)
	end
	table.clear(view.rigs)
	for _, horse in view.horses or {} do
		Horses.release(horse)
	end
	view.horses = nil
end

return RegimentView
