--!strict
--[[
	Films a campaign scene (Config/CampaignScenes) as the game plays it: the battle is the Sim's, its snapshots
	and events go through the codecs as over the network, and the client's own SnapshotController,
	SoldierRenderer, VfxController, Render/SceneCast and Campaign/Shots draw them in a World.
	    lune run tools/film/film <campaign> <battle> <scene> <out folder> [from] [to] [fps]
	scene: opening, won, or lost.<reason>. from, to: seconds of it. Then shoot.js draws the frames.
	    FILM_AFTER=<s>  battle filmed after the scene (its last shot's camera stays)
	    FILM_WORN=<n>   about so many men of each of ours gone before the scene, and no enemy
	    FILM_TICKS=<n>  ticks fought before a won or lost scene, with bots on both sides
]]

local process = require("@lune/process")
local roblox = require("@lune/roblox") :: any

local Particles = require("./Particles")
local Take = require("./Take")
local World = require("./World")

local Balance = require("../../src/server-storage/Balance") :: any
local Battle = require("../../src/shared/Sim/Battle") :: any
local Campaigns = require("../../src/shared/Config/Campaigns") :: any
local Formations = require("../../src/shared/Sim/Formations") :: any
local EventCodec = require("../../src/shared/Net/EventCodec") :: any
local Scenario = require("../../src/shared/Campaign/Scenario") :: any
local SnapshotBuilder = require("../../src/shared/Net/SnapshotBuilder") :: any
local SnapshotCodec = require("../../src/shared/Net/SnapshotCodec") :: any
local StatTiers = require("../../src/shared/Config/StatTiers") :: any

local CFrame, Vector3 = roblox.CFrame, roblox.Vector3

local campaign, battleId, sceneName, out = process.args[1], process.args[2], process.args[3], process.args[4]
local from = tonumber(process.args[5] or "0") :: number
local to = tonumber(process.args[6] or "1e9") :: number
local FPS = tonumber(process.args[7] or "30") :: number
local AFTER = tonumber(process.env.FILM_AFTER or "0") :: number
local STEPS = math.max(1, math.floor(60 / FPS + 0.5)) -- the game's frames to one of the film's
local SETTLE = 5
local ORIGIN = -1600

local def = Campaigns.battle(campaign, battleId)
local remotes = World.remotes()
local stands = World.quiet()
stands["shared/Remotes"] = remotes
local world = World.new({
	attributes = {
		GameMode = "TakeAndHold",
		BattleMap = def.map,
		MatchMode = "Campaign",
		CampaignBattle = `{campaign}/{battleId}`,
	},
	stands = stands,
})
local Current = world.load("shared/Maps/Current")
local CampaignScenes = world.load("shared/Config/CampaignScenes")
local Shots = world.load("shared/Campaign/Shots")
local SceneCast = world.load("client/Render/SceneCast")
local NodeBanners = world.load("client/Render/NodeBanners")

-- The controllers a battle is drawn by; the others are not on a film.
local filmed = CFrame.new(0, 40, 0)
local lens = 70
local controllers: { [string]: any } = {
	CameraController = {
		update = function()
			world.camera.CFrame = filmed
			world.camera.FieldOfView = lens
		end,
		isOverhead = function()
			return false
		end,
		filming = function()
			return true
		end,
		setBattle = function() end,
		setSnapTarget = function() end,
	},
	LabelController = World.nothing(),
	SpyglassController = World.nothing(),
	InputController = World.nothing(),
	BrigadeController = {
		ids = function()
			return { 1 }
		end,
	},
}
local ours = { "SnapshotController", "SoldierFactory", "SoldierRenderer", "VfxController" }
for _, name in ours do
	controllers[name] = world.load(`client/Controllers/{name}`)
end
for _, name in ours do
	controllers[name].init(controllers)
end
for _, name in ours do
	controllers[name].start()
end

NodeBanners.build()
local particles = Particles.new(world)

-- The battle, as CampaignService sets it up: SETTLE ticks, then it stands still for the opening.
local mine: { [number]: boolean } = {}
for _, line in def.regiments do
	mine[line.id] = line.player == true
end
local human = process.env.FILM_TICKS == nil
local worn = tonumber(process.env.FILM_WORN or "0") :: number
local s = Scenario.start(def, {
	seed = 7919,
	balance = Balance,
	statTiers = StatTiers,
	isHuman = function(id: number): boolean
		return human and mine[id] == true
	end,
})
local options = { battleId = 1, originX = ORIGIN, originZ = ORIGIN }
local function publish()
	remotes.fire("Snapshot", SnapshotCodec.encode(SnapshotBuilder.snapshot(s, options)))
	local batch = SnapshotBuilder.events(s, options)
	if #batch.records > 0 then
		remotes.fire("BattleEvent", EventCodec.encode(batch))
	end
end
local roster = {}
for _, r in s.regiments do
	table.insert(roster, {
		id = r.id,
		side = r.side,
		role = r.role,
		slots = #r.alive,
		x = r.x,
		z = r.z,
		arms = r.arms,
		armTiers = r.armTiers,
	})
end
for _ = 1, tonumber(process.env.FILM_TICKS or "0") :: number do
	Battle.step(s)
end
-- (an ending after a stage at another place: our line stands there, and the places given up are the enemy's)
local last = if def.stages and sceneName ~= "opening" then def.stages[#def.stages] else nil
if last and process.env.FILM_TICKS == nil then
	for _, n in s.hold.nodes do
		if table.find(last.nodes, n.id) then
			local k = 0
			for _, r in s.regiments do
				if mine[r.id] then
					r.x, r.z, r.facing = n.x + k * 70, n.z + 14, 0
					k += 1
				end
			end
		else
			n.banner = 2
		end
	end
end
if worn > 0 then -- (as if a battle had been: so many of each of ours have fallen, and no enemy is left)
	for _, r in s.regiments do
		for slot = 1, #r.alive do
			if if r.side == 2 then true else math.floor(slot * worn / 40) > math.floor((slot - 1) * worn / 40) then
				if r.alive[slot] and slot <= #r.alive - (if r.side == 2 then 0 else 2) then
					r.alive[slot] = false
					r.strength -= 1
				end
			end
		end
	end
end
world.clock = 100
remotes.fire("BattleStart", { battleId = 1, startedAt = 0, originX = ORIGIN, originZ = ORIGIN, regiments = roster })
local whole = { battleId = 1, originX = ORIGIN, originZ = ORIGIN, full = true }
remotes.fire("FullState", SnapshotCodec.encode(SnapshotBuilder.snapshot(s, whole)))

local ticked, owed = 0, 0
local running = true
local function frame(dt: number)
	owed += dt
	while owed >= 0.1 do
		owed -= 0.1
		if running then
			ticked += 1
			Battle.step(s)
			publish()
			if ticked == SETTLE and sceneName == "opening" then
				running = false
			end
		end
	end
	world.step(dt, function()
		world.run.RenderStepped:Fire(dt)
		SceneCast.step(dt)
		for _, n in s.hold.nodes do
			NodeBanners.set(n.id, n.banner, SceneCast.hoist(n.id) or n.up, world.clock, filmed.Position)
		end
	end)
	particles.step(dt)
end

local scenes = CampaignScenes.get(`{campaign}/{battleId}`)
local shots = if sceneName == "opening"
	then scenes.opening
	elseif sceneName == "won" then scenes.won
	elseif sceneName == "costly" then scenes.costly
	else scenes.lost[string.match(sceneName, "%.(.*)$") or "other"]
local friendly: number? = nil
for _, line in def.regiments do
	friendly = if line.man then line.id else friendly
end
local function where(of: string): (number, number, number?, number?)
	if of == "place" then
		return Current.NODES[1].x, Current.NODES[1].z
	end
	for _, r in s.regiments do
		if if of == "friend" then r.id == friendly else mine[r.id] then
			local files = math.ceil(r.strength / 2)
			return r.x, r.z, r.facing, math.max(5, files * Formations.FILE_SPACING * Formations.DRAW_SPREAD / 2)
		end
	end
	return 0, 0
end
shots = table.clone(shots)
for i, shot in shots do
	shots[i] = Shots.fit(shot, Current, where)
end
local look = Shots.view(shots[1], 0, Current.height, where)
filmed = CFrame.lookAt(Vector3.new(table.unpack(look.eye)), Vector3.new(table.unpack(look.at)))
-- (The fallen fall while nobody looks: a ragdoll needs Roblox's physics.)
local first0 = filmed
if worn > 0 then
	filmed = CFrame.new(0, 900, 0)
end
for _ = 1, if worn > 0 then 240 else 60 do
	frame(1 / 60)
end
filmed = first0

--[[
	The battle's light (Render/SceneLight, in Lighting's and Atmosphere's terms) in page.html's: my reading of
	how Roblox's looks, not its own sums. The sun rises at +x (east by Roblox's clock), a little to the south.
]]
local function pageLight(l: any): any
	if l == nil then
		return nil
	end
	local a = (l.clock - 6) / 12 * math.pi
	local up = math.sin(a)
	local function mix(p: { number }, q: { number }, u: number): { number }
		return { p[1] + (q[1] - p[1]) * u, p[2] + (q[2] - p[2]) * u, p[3] + (q[3] - p[3]) * u }
	end
	local low = 1 - math.clamp(up / 0.6, 0, 1)
	return {
		sun = { math.cos(a), math.max(0.12, up), -0.18 },
		light = mix({ 255, 250, 240 }, l.top, 0.75),
		power = l.bright * (1.15 + 0.6 * low),
		amb = l.outdoor,
		under = mix(l.ambient, { 112, 104, 84 }, 0.5),
		ambPower = 2.1,
		air = l.color,
		glow = mix(l.color, mix(l.decay, { 255, 226, 176 }, 0.6), 0.5 + 0.5 * low),
		density = 0.0005 + 0.0005 * math.max(0, l.density - 0.2) / 0.2,
		mist = 0,
		mistTop = 7,
		top = mix({ 118, 146, 186 }, l.color, 0.25 + 0.25 * low),
		cloud = l.clouds,
	}
end

local take = Take.new(world)
local long = Shots.seconds(shots)
local dt = 1 / FPS / STEPS
local short = string.match(sceneName, "^%a+")
-- (an ending has the light of the battle's end)
SceneCast.begin(`{campaign}/{battleId}`, if short == "opening" then 0 else def.seconds)
SceneCast.at(short, 0)
for _ = 1, 30 do
	frame(1 / 60)
end
particles.warm(10)
local first = 0
for f = 0, math.floor(math.min(to, long + AFTER) * FPS) - 1 do
	local t = f / FPS
	local i, into = Shots.at(shots, t)
	if i == nil then
		i, into = #shots, shots[#shots].seconds
	end
	if shots[i].go then
		running = true
	end
	look = Shots.view(shots[i], into, Current.height, where)
	filmed = CFrame.lookAt(Vector3.new(table.unpack(look.eye)), Vector3.new(table.unpack(look.at)))
	lens = look.lens
	SceneCast.at(if t < long then short else nil, t)
	for _ = 1, STEPS do
		frame(dt)
	end
	if t >= from then
		first += 1
		take.frame({
			t = t,
			shot = i,
			eye = look.eye,
			at = look.at,
			lens = look.lens,
			light = pageLight(SceneCast.light()),
			puffs = particles.puffs(filmed.Position),
			lamps = particles.lights(filmed.Position, 16),
		}, function(p: any): boolean
			-- (nothing behind the camera but what may throw a shadow into the picture)
			local d = p - filmed.Position
			return d.Magnitude < 1400 and d:Dot(filmed.LookVector) > -60
		end)
	end
end
-- What is heard and when, for the soundtrack (sound.py).
local cues = {}
local at = 0
for _, shot in shots do
	local line = scenes.lines[shot.line or ""]
	table.insert(cues, {
		at = at,
		seconds = shot.seconds,
		music = shot.music,
		drums = shot.drums,
		line = if line then shot.line else nil,
		said = if line then at + (shot.wait or 0) else nil,
		speaks = if line then line.seconds else nil,
	})
	at += shot.seconds
end
local frames, bytes = take.save(out, { fps = FPS, from = from, scene = sceneName, cues = cues, long = long })
print(`{frames} frames, {bytes // 1024} KB, scene {long} s, {s.time} s of battle`)
