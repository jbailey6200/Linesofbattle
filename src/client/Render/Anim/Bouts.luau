--!strict
--[[
	Bouts (Jeremy Dec 25: "link the opposing model so each is a little scene in and of itself. with 2-1
	or 3-1s possible depending on number"): the drawn brawl's men on foot, paired off into scenes.

	- Two men who come within reach of each other are held in a bout: each walks to his mark (SceneList:
	  D studs apart, face to face), then both play the two halves of one scene on one clock, so a thrust
	  meets its parry. Scene follows scene until somebody dies.
	- A second and a third man who come at one already fighting join him, on his flanks, between scenes.
	- The server alone says who dies. slay() then plays the scene that ends with that man run through or
	  clubbed down; it comes in just before the blow (Scene.from), which lands within BLOW_WITHIN s. A man
	  nobody is on, or whose own opponent is already dying, isn't taken: he falls at once, as before.
	- Each fights with what he carries (Fighter.blade: a sword): the scenes for one against one are made for
	  each pair of weapons, those for two and three on one have a sword's and a bayonet's version of every part.
	- A dying man needs nobody else: his clip runs to its end whatever becomes of the man who killed him.
	Horsemen, gun crews and colour bearers are never paired (Fighter.alone): they fight as before.
	Pure, on the Brawl fighters, so Lune tests it. SoldierRenderer steps it, RegimentView plays clip().
]]

local SceneList = require("./SceneList")

local Bouts = {}

local D, SIDE = SceneList.D, math.rad(SceneList.SIDE)
Bouts.REACH = 8.6 -- studs: men on foot this near each other are paired (Brawl.step's footReach)
Bouts.JOIN = 11 -- studs from the lone man a second or third may be when he joins
Bouts.BLOW_WITHIN = 0.7 -- seconds from slay() to the blow, at most
Bouts.WALK = 9 -- studs/s to a mark
Bouts.TURN = math.rad(260) -- radians/s a man turns on his mark (no turning on a dime)
Bouts.ON_MARK, Bouts.FACING = 0.35, math.rad(12) -- near enough to begin
Bouts.PAUSE = 0.7 -- seconds on guard between scenes, at most
Bouts.APART = 3.1 -- studs between men of different bouts
Bouts.CLEAR = 2.4 -- studs: a scene waits while a man of another bout has his mark nearer than this
Bouts.WAIT = 2 -- ... for at most this many seconds
Bouts.AFTER = 1.1 -- seconds after his blow the man who killed is free to look for another

local OFF: { [string]: number } = { a = 0, b = SIDE, c = -SIDE } -- (yaw grows to a man's left)
-- The scenes nobody dies in, and those somebody does, by foes.
local SCENES: { { string } } = { {}, {}, {} }
local KILLS: { { string } } = { {}, {}, {} }
for name, s in SceneList.SCENES do
	table.insert(if s.kill then KILLS[s.foes] else SCENES[s.foes], name)
end
for foes = 1, 3 do
	table.sort(SCENES[foes])
	table.sort(KILLS[foes])
end

export type Pos = { x: number, z: number, yaw: number }
export type Man = {
	key: number,
	side: number,
	pos: Pos,
	target: number?,
	mounted: boolean?,
	alone: boolean?, -- never paired: a bearer, a gunner
	blade: boolean?, -- he fights with a sword; else the bayonet
	held: boolean?,
	blowStart: number?,
	nextPick: number?,
	walking: boolean?, -- in a bout, on the way to his mark
}
export type Bout = {
	men: { [string]: Man }, -- by role: d the lone man, a before him, b and c on his left and right
	x: number, -- the lone man's mark
	z: number,
	yaw: number, -- the way he faces: at a
	scene: string?,
	since: number, -- when the scene (its second 0) began, or the last one ended
	pause: number,
	last: string?,
	ends: number?, -- somebody is dying in it: the others are let go now
	count: number,
	clear: boolean?, -- nobody of another bout has his mark too near
}
export type Dying = { clip: string, since: number, seconds: number, blow: number, down: number, pos: Pos }
export type State = { bouts: { Bout }, of: { [number]: Bout }, dying: { [number]: Dying } }

function Bouts.new(): State
	return { bouts = {}, of = {}, dying = {} }
end

local function hash01(a: number, b: number): number
	local h = (math.floor(a) * 73856093 + math.floor(b * 1000) * 19349663 + 83492791) % 2147483647
	h = (h * 48271) % 2147483647
	return (h % 100003) / 100003
end

local function wrap(a: number): number
	return math.atan2(math.sin(a), math.cos(a))
end

-- Where the man in `role` stands, and the way he faces.
function Bouts.mark(b: Bout, role: string): (number, number, number)
	if role == "d" then
		return b.x, b.z, b.yaw
	end
	local yaw = b.yaw + OFF[role]
	return b.x + math.sin(yaw) * D, b.z + math.cos(yaw) * D, yaw + math.pi
end

local function foes(b: Bout): number
	return (if b.men.a then 1 else 0) + (if b.men.b then 1 else 0) + (if b.men.c then 1 else 0)
end

local function free(m: Man, now: number)
	m.held = nil
	m.walking = nil
	m.target = nil
	m.blowStart = nil
	m.nextPick = now
end

local function close(state: State, b: Bout, now: number)
	for _, m in b.men do
		if state.of[m.key] == b then
			state.of[m.key] = nil
			free(m, now)
		end
	end
	table.clear(b.men)
	local i = table.find(state.bouts, b)
	if i then
		table.remove(state.bouts, i)
	end
end

-- The roles are filled from the front (a), so the scene for two always has an a and a b. When the man
-- in front has gone, the lone man's facing (and every mark) moves round to the next.
local function closeUp(b: Bout)
	local men: { [string]: any } = b.men
	if men.a == nil then
		local role = if men.b then "b" else "c"
		if men[role] then
			b.yaw += OFF[role]
			men.a = men[role]
			men[role] = nil
		end
	end
	if men.b == nil and men.c then
		men.b = men.c -- (he walks round behind to the other flank)
		men.c = nil
	end
end

local function open(state: State, d: Man, a: Man, now: number, x: number?, z: number?): Bout
	local dx, dz = a.pos.x - d.pos.x, a.pos.z - d.pos.z
	local len = math.max(math.sqrt(dx * dx + dz * dz), 1e-6)
	-- Both give or gain half the difference between where they are and their marks.
	local b: Bout = {
		men = { a = a, d = d },
		x = x or (d.pos.x + a.pos.x) / 2 - dx / len * D / 2,
		z = z or (d.pos.z + a.pos.z) / 2 - dz / len * D / 2,
		yaw = if len < 0.01 then d.pos.yaw else math.atan2(dx, dz),
		scene = nil,
		since = now,
		pause = hash01(d.key, now) * Bouts.PAUSE * 0.5,
		last = nil,
		ends = nil,
		count = 0,
	}
	for _, m in b.men do
		m.held = true
		m.blowStart = nil
		state.of[m.key] = b
	end
	a.target, d.target = d.key, a.key
	table.insert(state.bouts, b)
	return b
end

-- The clip of the man in `role`: a sword has its own.
local function clipOf(scene: string, role: string, blade: boolean?): string
	return if blade then `hand_{scene}_{role}` else `{scene}_{role}`
end

-- Which of the scenes suit the weapons of the men in it.
local suited: { [string]: { string } } = {}
local function suiting(b: Bout, all: { string }, kind: string): { string }
	local key = kind
	for _, role in { "a", "b", "c", "d" } do
		local m = b.men[role]
		if m then
			key ..= role .. (if m.blade then "s" else "b")
		end
	end
	local list = suited[key]
	if list == nil then
		list = {}
		for _, name in all do
			local ok = true
			for role, arms in SceneList.SCENES[name].arms do
				local m = b.men[role]
				ok = ok and m ~= nil and string.find(arms, if m.blade then "s" else "b", 1, true) ~= nil
			end
			if ok then
				table.insert(list, name)
			end
		end
		suited[key] = list
	end
	return list
end

local function pick(b: Bout, kills: boolean, now: number): string
	local n = foes(b)
	local front: Man?, lone: Man? = b.men.a, b.men.d
	if n == 1 and not kills and front and lone and lone.blade and not front.blade then
		-- A sword against a bayonet: the scenes have the swordsman as `a`.
		b.x, b.z, b.yaw = Bouts.mark(b, "a")
		b.men = { a = lone, d = front }
	end
	local list = suiting(b, if kills then KILLS[n] else SCENES[n], if kills then "k" else "s")
	local i = math.floor(hash01(b.men.d.key + b.count * 7, now) * #list) + 1
	if #list > 1 and list[i] == b.last then
		i = i % #list + 1
	end
	b.count += 1
	return list[i]
end

-- The man `key` has been killed (the server says so). True: his scene shows it, and `seconds` from now
-- the blow lands. False: nobody is on him, he falls at once.
function Bouts.slay(state: State, key: number, now: number): (boolean, number)
	local b = state.of[key]
	if b == nil or b.ends then
		return false, 0
	end
	local men = b.men
	local role: string? = nil
	for r, m in men do
		if m.key == key then
			role = r
		end
	end
	local dead = men[role :: string]
	if role ~= "d" then
		-- One of those on him falls to the lone man: the two of them play it, the others stand off.
		local lone = men.d
		for r, m in men do
			if r ~= "d" and r ~= role then
				state.of[m.key] = nil
				free(m, now)
			end
		end
		local x, z, yaw = Bouts.mark(b, role :: string)
		b.men = { d = dead, a = lone }
		b.x, b.z, b.yaw = x, z, yaw
		dead.target, lone.target = lone.key, dead.key
	end
	-- Both must be near their marks, or the blade would meet nothing.
	local killer = b.men.a
	if killer.walking or dead.walking then
		close(state, b, now)
		return false, 0
	end
	for _, r in { "b", "c" } do
		local m = b.men[r]
		if m and m.walking then
			b.men[r] = nil -- not there yet: he has no part in it
			state.of[m.key] = nil
			free(m, now)
		end
	end
	closeUp(b)
	local name = pick(b, true, now)
	local s = SceneList.SCENES[name]
	b.scene, b.since = name, now - s.from
	b.ends = b.since + (s.kill :: number) + Bouts.AFTER
	state.of[key] = nil
	b.men.d = nil :: any
	state.dying[key] = {
		clip = clipOf(name, "d", dead.blade),
		since = b.since,
		seconds = s.seconds,
		blow = b.since + (s.kill :: number),
		down = b.since + (s.down :: number),
		pos = { x = b.x, z = b.z, yaw = b.yaw },
	}
	return true, (s.kill :: number) - s.from
end

-- The dying man (nil: not in a scene), and how far through his clip he is; at 1 he lies as it left him.
function Bouts.dying(state: State, key: number, now: number): (Dying?, number)
	local m = state.dying[key]
	return m, if m then math.clamp((now - m.since) / m.seconds, 0, 1) else 0
end

-- Forgets a dying man (he is alive again, or his regiment is gone).
function Bouts.forget(state: State, key: number)
	state.dying[key] = nil
end

-- The clip and u (0 to 1) of a man in a bout; nil if he isn't in one.
function Bouts.clip(state: State, key: number, now: number): (string?, number)
	local b = state.of[key]
	if b == nil then
		return nil, 0
	end
	if b.scene then
		for role, m in b.men do
			if m.key == key then
				return clipOf(b.scene, role, m.blade),
					math.clamp((now - b.since) / SceneList.SCENES[b.scene].seconds, 0, 1)
			end
		end
	end
	local blade = false
	for _, m in b.men do
		if m.key == key then
			if m.walking then
				return "charge", ((now + hash01(key, 1)) % 0.62) / 0.62
			end
			blade = m.blade == true
		end
	end
	return if blade then "hand_scene_guard" else "scene_guard", ((now + hash01(key, 1) * 2) % 2) / 2
end

-- Walks a man to his mark and turns him there; whether he is on it.
local function toMark(m: Man, b: Bout, role: string, dt: number): boolean
	local x, z, yaw = Bouts.mark(b, role)
	local p = m.pos
	local dx, dz = x - p.x, z - p.z
	local d = math.sqrt(dx * dx + dz * dz)
	local step = Bouts.WALK * dt
	if d <= step then
		p.x, p.z = x, z
	else
		p.x += dx / d * step
		p.z += dz / d * step
	end
	local turn = wrap(yaw - p.yaw)
	p.yaw = wrap(p.yaw + math.clamp(turn, -Bouts.TURN * dt, Bouts.TURN * dt))
	return d <= Bouts.ON_MARK and math.abs(turn) <= Bouts.FACING
end

-- Bouts side by side keep out of each other's way: the whole scene is shifted, at a walk, and only between
-- scenes, so nobody slides in the middle of a thrust. (One being played stays put: the other gives way.)
local CELL = 4
type Spot = { b: Bout, x: number, z: number }
local function spread(state: State, dt: number)
	local cells: { [number]: { Spot } } = {}
	local spots: { Spot } = {}
	for _, b in state.bouts do
		b.clear = true
		for role, m in b.men do
			local x, z = m.pos.x, m.pos.z
			if b.ends == nil then
				x, z = Bouts.mark(b, role)
			end
			local s: Spot = { b = b, x = x, z = z }
			table.insert(spots, s)
			local k = math.floor(x / CELL) * 100003 + math.floor(z / CELL)
			local list = cells[k]
			if list then
				table.insert(list, s)
			else
				cells[k] = { s }
			end
		end
	end
	local most = Bouts.WALK * 0.8 * dt
	for i, s in spots do
		local b = s.b
		if b.scene then
			continue
		end
		local px, pz = 0, 0
		local cx, cz = math.floor(s.x / CELL), math.floor(s.z / CELL)
		for ix = cx - 1, cx + 1 do
			for iz = cz - 1, cz + 1 do
				for _, o in cells[ix * 100003 + iz] or {} do
					if o.b ~= b then
						local dx, dz = s.x - o.x, s.z - o.z
						local d = math.sqrt(dx * dx + dz * dz)
						if d < Bouts.APART then
							if d < 0.05 then -- on the very same spot: each his own way out
								local angle = i * 2.4
								dx, dz, d = math.sin(angle), math.cos(angle), 1
							end
							local push = Bouts.APART - math.min(d, Bouts.APART - 0.1)
							px += dx / d * push
							pz += dz / d * push
						end
						if d < Bouts.CLEAR then
							b.clear = false
						end
					end
				end
			end
		end
		local len = math.sqrt(px * px + pz * pz)
		if len > 0 then
			local by = math.min(len, most) / len
			b.x += px * by
			b.z += pz * by
		end
	end
end

-- Whether a man may be paired at all.
local function pairs_(m: Man): boolean
	return not m.mounted and not m.alone and not m.held
end

--[[
	One frame, after Brawl.step (given Bouts.REACH): lets go of men who have left, pairs those within
	reach, takes in a second and third man, walks everyone to his mark and moves each bout's scene on.
	`fighters` is every living drawn fighter of every brawl.
]]
function Bouts.step(state: State, fighters: { Man }, dt: number, now: number)
	local byKey: { [number]: Man } = {}
	for _, f in fighters do
		byKey[f.key] = f
	end
	for i = #state.bouts, 1, -1 do
		local b = state.bouts[i]
		local lost = false
		for role, m in b.men do
			if byKey[m.key] ~= m then
				state.of[m.key] = nil
				b.men[role] = nil
				lost = true
			end
		end
		if b.ends then
			if now >= (b.ends :: number) or next(b.men) == nil then
				close(state, b, now)
			end
		elseif lost then
			if b.men.d == nil or foes(b) == 0 then
				close(state, b, now)
			else
				b.scene, b.since, b.pause = nil, now, 0
				closeUp(b)
			end
		end
	end
	-- Pairing, and second and third men.
	for _, f in fighters do
		local e = if f.target then byKey[f.target] else nil
		if e == nil or not pairs_(f) or e.mounted or e.alone then
			continue
		end
		local d = math.sqrt((e.pos.x - f.pos.x) ^ 2 + (e.pos.z - f.pos.z) ^ 2)
		if pairs_(e) then
			if d <= Bouts.REACH then
				open(state, e, f, now)
			end
			continue
		end
		local b = state.of[e.key]
		if b == nil or b.ends or b.scene or d > Bouts.JOIN then
			continue
		end
		local n = foes(b)
		if n >= 3 then
			continue
		end
		if b.men.d ~= e then
			if n > 1 then
				continue -- he is one of several on another man: no scene has room for this
			end
			-- One against one: the man he comes at becomes the lone man.
			local x, z, yaw = Bouts.mark(b, "a")
			b.men = { a = b.men.d, d = e }
			b.x, b.z, b.yaw = x, z, yaw
		end
		local left = wrap(math.atan2(f.pos.x - b.x, f.pos.z - b.z) - b.yaw) >= 0
		local role = if b.men.b == nil and (left or b.men.c) then "b" elseif b.men.c == nil then "c" else "b"
		b.men[role] = f
		if b.men.b == nil then
			-- He came at the right flank first: the pair turn a little so that he is the man in front.
			b.men.b, b.men.a, b.men.c = b.men.a, f, nil
			b.yaw += OFF.c
		end
		f.held = true
		f.target = e.key
		f.blowStart = nil
		state.of[f.key] = b
	end
	spread(state, dt)
	for _, b in state.bouts do
		local ready = true
		for role, m in b.men do
			local there = if b.ends then true else toMark(m, b, role, dt)
			m.walking = not there and b.scene == nil
			ready = ready and there
		end
		if b.ends then
			continue
		end
		local name = b.scene
		if name then
			if now - b.since >= SceneList.SCENES[name].seconds then
				b.last, b.scene, b.since = name, nil, now
				b.pause = hash01(b.men.d.key, now) * Bouts.PAUSE
			end
		elseif ready and now - b.since >= b.pause and (b.clear or now - b.since >= Bouts.WAIT) then
			b.scene, b.since = pick(b, false, now), now
		end
	end
	-- The sound and sparks of each contact (BattleSound.blows listens for a blow landing).
	for _, b in state.bouts do
		local m = b.men.a or b.men.b or b.men.c
		if m then
			m.blowStart = nil
			if b.scene then
				local t = now - b.since
				for _, c in SceneList.SCENES[b.scene].contacts do
					if t >= c - 0.3 and t < c + 0.2 then
						m.blowStart = b.since + c - Bouts.CONTACT
					end
				end
			end
		end
	end
end

Bouts.CONTACT = 0.47 -- Brawl.CONTACT: seconds from a blow's start to its landing

return Bouts
