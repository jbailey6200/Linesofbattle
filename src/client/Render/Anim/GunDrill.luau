--!strict
--[[
	GunDrill: where one gun, its limber, its four horses and its crew are at a moment, all from its own
	spot: the ground under its axle, x to the right of the way the battery faces, z to the rear, yaw in
	degrees (0 looks to the front, 90 to the left). Pure, so Lune tests it. The gun's own measures come in
	from Config/GunKit; the places in the drill are Sim/BatteryDrill's.

	- Limbered: the gun hangs behind its limber, muzzle to the rear, the team ahead.
	- Unlimbering: two men carry the trail round and two push at the wheels while the team drives round the
	  gun's outer side to its place behind and turns about: horses and drivers face the battle, as in the
	  drill books (Jeremy Dec 24: "would they actually historically just not face the battle?").
	  The guards wait on the inner side, ahead, until the trail is down (GunDrill.guard).
	- Unlimbered: after each shot the crew loads (the "load" clip, stretched to the real reload), then stands
	  ready. The match comes down first, so the shot is drawn GunClips.SHOT after the event.
	- Limbering: the same way back; the team drives past the gun to the front again.
	- The French and Austrian 12-pounders take two of the guards (places 8 and 9) to their ropes. The mortars have no
	  limber and no team: they stand where they were built, their own six men (four at the little one) about them,
	  whatever the phase.
	- The little mortar can be carried: Limbering, its four men lay hold of its rings and lift it and a fifth takes up
	  the box of shells; Limbered, they march with it (standing, they hold it); Unlimbering, they set it down and lay it.
	Guards (places 8 to 10) and anyone the plan leaves out stand where the rules put them.
]]
local GunClips = require("./GunClips")

local GunDrill = {}

export type Phase = "Limbered" | "Unlimbering" | "Unlimbered" | "Limbering"
export type State = {
	phase: Phase,
	t: number, -- seconds since the phase began
	since: number?, -- seconds since its last shot, nil: none yet, it stands loaded
	reload: number, -- how long loading takes now, seconds
	side: number, -- the outer side its team drives round: -1 left, 1 right
	walked: number?, -- a carried mortar: studs it has come, for its men's feet
	march: number?, -- and how much they are marching: 0 standing, 1 at a walk
}
export type Seat = { on: string, clip: string }
export type Gun = {
	drill: string?, -- which crew's clips (GunClips), nil: the 6-pounders'
	limber: string?, -- "" has none
	towTurn: number,
	towBehind: number,
	reach: { muzzle: number, vent: number, trail: number },
	seats: { [number]: any },
}
export type Spot = { x: number, z: number, yaw: number }
export type Man = {
	frame: GunClips.Frame?, -- on foot at the gun: his whole pose and place
	seat: number?, -- riding: his seat in GunKit's list
	horse: number?, -- in the saddle of this horse
}
export type Plan = {
	-- tube: how high a mortar points, degrees
	gun: { back: number, yaw: number, tip: number, up: number, tube: number? }, -- studs rolled back, degrees turned, and tipped muzzle down (radians); up: the barrel's kick, degrees (not a mortar's)
	limber: Spot?,
	team: { Spot }, -- near wheeler, off wheeler, near leader, off leader: their roots
	teamSpeed: number, -- studs/s, for their legs
	towed: boolean, -- on the road: the team pulls the rest along (GunTrain)
	men: { [number]: Man }, -- by place, 1 to 9
	rise: number?, -- a mortar in its crew's hands: studs off the ground
	crate: { x: number, y: number, z: number }?, -- and where its box of shells is
}

GunDrill.JOBS = table.freeze({ "trail", "sponge", "load", "vent", "fire", "carry" }) -- places 1 to 6
local HEAVY: { [number]: string } = {
	[1] = "trail",
	[2] = "sponge",
	[3] = "load",
	[4] = "vent",
	[5] = "fire",
	[6] = "carry",
	[8] = "right",
	[9] = "left",
}
local MORTAR: { [number]: string } = { "chief", "spike", "sponge", "right", "left", "match" }
local LITTLE: { [number]: string } = { "chief", "sponge", "load", "match" }
local CARRIERS: { [number]: string } = { "chief", "sponge", "load", "match", "crate" }
GunDrill.CREWS =
	{ twelve = HEAVY, austrian12 = HEAVY, mortar = MORTAR, teninch = MORTAR, royal = LITTLE } :: { [string]: { [number]: string } }
GunDrill.CHANGE = 6 -- seconds either way (Balance artillery)
GunDrill.TRAIL_DOWN = 4.3 -- seconds into unlimbering: the trail is behind the gun
GunDrill.WAIT_X, GunDrill.WAIT_Z = 6.6, 12 -- where the first guard waits: to the inside, ahead
GunDrill.TEAM_X = 1.45 -- each horse of a pair from the pole
GunDrill.WHEELERS, GunDrill.LEADERS = 7.4, 18.9 -- their roots ahead of the limber's axle
GunDrill.PARKED = 42 -- the limber's axle behind the gun's, in action: the leaders' noses just behind the crew
local UNHOOKED = 0.9 -- seconds into unlimbering when the trail is off the pintle
local TEAM_SECONDS = 10 -- the team is longer about it than the gun: it drives right round to face the front
-- How far out the team drives past the gun: the trail swings round on the right, so wider there.
local OUT = { [-1] = -9.5, [1] = 12.5 }
local PAST = 6 -- coming back, the team drives this far past the trail and backs the limber onto it
local BACKED = 0.8 -- in seconds
local RECOIL_TIME = 0.4

local function smooth(u: number): number
	u = math.clamp(u, 0, 1)
	return u * u * u * (u * (6 * u - 15) + 10)
end

-- The gun itself, as the clips were made for it (crew.py gun_track).
local function gunTrack(drill: string, clip: string, t: number, towTurn: number): (number, number, number, number)
	if clip == "load" then
		local back, turn, lift, tube = GunClips.track(drill, t)
		return back, turn, math.rad(lift), tube
	elseif clip == "unlimber" then
		local down = smooth(t / UNHOOKED)
		return 0,
			180 * (1 - smooth((t - 1) / 3.7)),
			towTurn * (1 - down) + math.rad(6) * (down - smooth((t - 4.7) / 0.8)),
			0
	end
	return 0, 0, 0, 45
end

-- ---- the team's road round the gun: points with the way driven so far
type Road = { x: { number }, z: { number }, far: { number } }

local function road(points: { { number } }): Road
	local r: Road = { x = {}, z = {}, far = {} }
	local far = 0
	for i, p in points do
		if i > 1 then
			far += math.sqrt((p[1] - points[i - 1][1]) ^ 2 + (p[2] - points[i - 1][2]) ^ 2)
		end
		r.x[i], r.z[i], r.far[i] = p[1], p[2], far
	end
	return r
end

local function along(r: Road, far: number, out: number): Spot
	local n = #r.far
	local i = 1
	while i < n - 1 and r.far[i + 1] < far do
		i += 1
	end
	local dx, dz = r.x[i + 1] - r.x[i], r.z[i + 1] - r.z[i]
	local long = r.far[i + 1] - r.far[i]
	local k = (far - r.far[i]) / long
	dx, dz = dx / long, dz / long
	-- `out` studs to the right of the way he goes
	return {
		x = r.x[i] + dx * long * k - dz * out,
		z = r.z[i] + dz * long * k + dx * out,
		yaw = math.deg(math.atan2(-dx, -dz)),
	}
end

local function bend(points: { { number } }, x0: number, z0: number, x1: number, z1: number)
	for i = 1, 40 do
		local u = i / 40
		table.insert(points, { x0 + (x1 - x0) * u * u * (3 - 2 * u), z0 + (z1 - z0) * u })
	end
end

local function loop(points: { { number } }, x0: number, z: number, x1: number, way: number)
	local mid, r = (x0 + x1) / 2, (x0 - x1) / 2
	for i = 1, 48 do
		local a = math.pi * i / 48
		table.insert(points, { mid + r * math.cos(a), z + way * math.abs(r) * math.sin(a) })
	end
end

local roads: { [string]: { road: Road, last: number } } = {}
-- Out: from ahead of the gun to behind it. Otherwise back to the front.
local function way(out: boolean, behind: number, side: number): (Road, number)
	local key = `{out}/{behind}/{side}`
	local made = roads[key]
	if made == nil then
		local points: { { number } }
		local x, lead = OUT[side], GunDrill.LEADERS
		if out then
			points = { { 0, -behind } }
			table.insert(points, { 0, -behind - lead })
			loop(points, 0, -behind - lead, x, -1)
			table.insert(points, { x, GunDrill.PARKED + 4 })
			loop(points, x, GunDrill.PARKED + 4, 0, 1)
			table.insert(points, { 0, GunDrill.PARKED - lead })
		else
			points = { { 0, GunDrill.PARKED } }
			table.insert(points, { 0, GunDrill.PARKED - lead })
			bend(points, 0, GunDrill.PARKED - lead, x, 3)
			table.insert(points, { x, 1 })
			bend(points, x, 1, 0, -behind - PAST + 0.5)
			table.insert(points, { 0, -behind - PAST - lead })
		end
		local r = road(points)
		made = { road = r, last = r.far[#r.far] - lead }
		roads[key] = made
	end
	return made.road, made.last
end

-- Share of the way driven, starting and pulling up over a fifth of the time, and the speed as a share of it a second.
local function drive(u: number, seconds: number): (number, number)
	u = math.clamp(u, 0, 1)
	local EASE, top = 0.2, 1 / 0.8
	if u < EASE then
		return top * u * u / (2 * EASE), top * u / EASE / seconds
	elseif u > 1 - EASE then
		local v = 1 - u
		return 1 - top * v * v / (2 * EASE), top * v / EASE / seconds
	end
	return top * (u - EASE / 2), top / seconds
end

local function teamAt(r: Road, far: number): (Spot, { Spot })
	return along(r, far, 0),
		{
			along(r, far + GunDrill.WHEELERS, -GunDrill.TEAM_X),
			along(r, far + GunDrill.WHEELERS, GunDrill.TEAM_X),
			along(r, far + GunDrill.LEADERS, -GunDrill.TEAM_X),
			along(r, far + GunDrill.LEADERS, GunDrill.TEAM_X),
		}
end

--[[
	A man's place at this gun: the clips are made at the British one. The men at the muzzle go with the muzzle, the
	one at the vent with the vent, and whoever is at the trail as much further out as this trail is longer.
]]
function GunDrill.reach(
	frame: GunClips.Frame,
	job: string,
	reach: { muzzle: number, vent: number, trail: number },
	clip: string
)
	if clip ~= "unlimber" then
		if job == "sponge" or job == "load" then
			frame.z -= reach.muzzle
			return
		elseif job == "vent" or job == "fire" then
			frame.z += reach.vent
			return
		end
	end
	local far = math.sqrt(frame.x * frame.x + frame.z * frame.z)
	if (job == "trail" or (job == "vent" and clip == "unlimber")) and far > 4.7 then
		local k = 1 + reach.trail * math.clamp((far - 4.7) / 5, 0, 1) / far
		frame.x *= k
		frame.z *= k
	end
end

-- Seconds into the "load" clip, `since` the event: the recoil at its own speed, the rest to fill the reload.
function GunDrill.loadTime(since: number, reload: number, drill: string?): number
	local t = since - GunClips.SHOT
	local whole = GunClips.seconds("load", drill)
	local real = math.max(reload - 2 * GunClips.SHOT, 6)
	if t <= RECOIL_TIME then
		return math.max(t, 0)
	end
	return math.min(RECOIL_TIME + (t - RECOIL_TIME) * (whole - RECOIL_TIME) / (real - RECOIL_TIME), whole)
end

--[[
	Where a guard (place 8 to 10) waits while the trail swings and the team drives round, clear of the crew
	(Jeremy Dec 24: "some of the gun crew clips through the arty guards"), or nil: at his place by the rules.
]]
function GunDrill.guard(state: State, place: number): (number?, number?)
	if
		(state.phase == "Unlimbering" and state.t < GunDrill.TRAIL_DOWN)
		or (state.phase == "Limbering" and state.t > GunDrill.CHANGE - GunDrill.TRAIL_DOWN)
	then
		return -state.side * GunDrill.WAIT_X, -GunDrill.WAIT_Z - 3 * (place - 8)
	end
	return nil, nil
end

-- A mortar being lifted, carried or set down.
local function carriedPlan(state: State, drill: string): Plan
	local clip, t = "lift", math.clamp(state.t, 0, GunDrill.CHANGE)
	local march = if state.march then math.clamp(state.march, 0, 1) else 0
	if state.phase == "Limbered" then
		clip = "carry"
		t = ((state.walked or 0) / GunClips.paces("carry", drill)) % 1 * GunClips.seconds("carry", drill)
	elseif state.phase == "Unlimbering" then
		clip = "lower"
	end
	local held = GunClips.carried(drill, clip, t)
	local plan: Plan = {
		gun = { back = 0, yaw = held[2], tip = 0, up = 0, tube = nil },
		limber = nil,
		team = {},
		teamSpeed = 0,
		towed = false,
		men = {},
		rise = held[1],
		crate = { x = held[3], y = held[4], z = held[5] },
	}
	for place, job in CARRIERS do
		local frame = GunClips.sample(clip, job, t, drill)
		if clip == "carry" and march < 1 then -- standing, he has it as he had it when it was up
			frame = GunClips.blend(GunClips.sample("lift", job, GunDrill.CHANGE, drill), frame, march)
		end
		plan.men[place] = { frame = frame }
	end
	return plan
end

function GunDrill.plan(state: State, gun: Gun): Plan
	local fired = state.since ~= nil
	local since: number = state.since or 0
	local drill = gun.drill or "six"
	local drives = gun.limber ~= ""
	if state.phase ~= "Unlimbered" and GunClips.has("carry", "chief", drill) then
		return carriedPlan(state, drill)
	end
	local phase: Phase = if drives then state.phase else "Unlimbered"
	local clip: string, t: number = "load", GunClips.seconds("load", drill) -- standing ready, loaded
	local r, last = way(true, gun.towBehind, state.side)
	local far: number, speed: number = last, 0
	local backed = 0
	local teamHome = true -- the drivers' horses stand, the carrier is on foot
	if phase == "Limbered" then
		clip, t, far, teamHome = "unlimber", 0, 0, false
	elseif phase == "Unlimbering" then
		clip = "unlimber"
		t = math.min(state.t, GunDrill.CHANGE)
	elseif phase == "Limbering" then
		clip, teamHome = "unlimber", false
		t = math.max(GunDrill.CHANGE - state.t, 0)
		r, last = way(false, gun.towBehind, state.side)
		local seconds = GunDrill.CHANGE - UNHOOKED - BACKED
		local u, v = drive(state.t / seconds, seconds)
		far, speed, backed = last * u, last * v, PAST * smooth((state.t - seconds) / BACKED)
	elseif fired then
		if since < GunClips.SHOT then
			clip = "fire"
			t = since
		else
			t = GunDrill.loadTime(since, state.reload, drill)
		end
	end
	if phase == "Unlimbering" or (phase == "Unlimbered" and state.t < TEAM_SECONDS - GunDrill.CHANGE) then
		local t0 = if phase == "Unlimbering" then state.t else state.t + GunDrill.CHANGE
		local seconds = TEAM_SECONDS - UNHOOKED
		local u, v = drive((t0 - UNHOOKED) / seconds, seconds)
		far, speed, teamHome = last * u, last * v, false
	end
	local limber: Spot?, team: { Spot } = nil, {}
	if drives then
		local at, horses = teamAt(r, far)
		at.z += backed
		for _, horse in horses do
			horse.z += backed
		end
		limber, team = at, horses
	end
	local back, yaw, tip, tube = gunTrack(drill, clip, t, gun.towTurn)
	local plan: Plan = {
		gun = {
			back = back,
			yaw = yaw,
			tip = tip,
			up = if drives and clip == "load" then 1.5 * math.max(0, 1 - t / 0.5) else 0,
			tube = if drives then nil else tube,
		},
		limber = limber,
		team = team,
		teamSpeed = speed,
		towed = phase == "Limbered",
		men = {},
	}
	for place, job in GunDrill.CREWS[drill] or GunDrill.JOBS :: { [number]: string } do
		if phase == "Limbered" then
			if gun.seats[place] then
				plan.men[place] = { seat = place }
			end
		elseif GunClips.has(clip, job, drill) and (job ~= "carry" or teamHome) then
			local frame = GunClips.sample(clip, job, t, drill)
			GunDrill.reach(frame, job, gun.reach, clip)
			plan.men[place] = { frame = frame }
		end
	end
	if drives then
		if not teamHome then
			plan.men[6] = { horse = 1 }
		end
		plan.men[7] = { horse = 3 }
	end
	return plan
end

return GunDrill
