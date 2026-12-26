--!strict
--[[
	Drawn: the client's own drawing of a battle (SoldierRenderer, RegimentView and all they use) run in Lune,
	so a spec can see where every man's body is put, frame by frame. The Sim fights, its snapshots and deaths
	go through SnapshotBuilder and Interpolation as over the network (a tick's delay, no losses), and the
	renderer draws them at 60 frames a second into plain tables.
	Real: every module of the drawing that decides where a man stands. Stand-ins: his body and its clips
	(SoldierFactory, ArmsKit, Ragdoll), the horses' models, the effects and the sounds.
]]

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox") :: any

local Balance = require("../../src/server-storage/Balance") :: any
local Battle = require("../../src/shared/Sim/Battle") :: any
local Interpolation = require("../../src/shared/Net/Interpolation") :: any
local SnapshotBuilder = require("../../src/shared/Net/SnapshotBuilder") :: any
local SnapshotOrder = require("../../src/shared/Net/SnapshotOrder") :: any
local StatTiers = require("../../src/shared/Config/StatTiers") :: any

local Drawn = {}

local CFrame, Vector3 = roblox.CFrame, roblox.Vector3
local ROOT = "src/"

-- Anything: every field a function that gives nothing.
local function nothing(): any
	return setmetatable({}, {
		__index = function()
			return function() end
		end,
	})
end

export type World = {
	renderer: any,
	view: any, -- RegimentView
	camera: any,
	steps: any, -- StepLog
	load: (path: string) -> any, -- a module of src/, in this world ("client/Render/NamedMan")
	onScreen: (at: any) -> boolean,
}

-- A fresh copy of the client's drawing. `mode`: the map's GameMode. attributes: the workspace's others.
-- stand: stand-ins of the caller's own, by path ("client/Controllers/SoldierFactory"), before ours.
function Drawn.world(mode: string?, attributes: { [string]: any }?, stands: { [string]: any }?): World
	local loaded: { [string]: any } = {}
	local world: any = {
		onScreen = function()
			return true
		end,
	}

	local SCALE = 1
	local function rig(): any
		return {
			root = { CFrame = CFrame.new(0, -500, 0), Position = Vector3.new(0, -500, 0) },
			model = {
				GetChildren = function()
					return {}
				end,
				GetDescendants = function()
					return {}
				end,
			},
			parts = {},
			joints = {},
			flagJoints = {},
			r15 = true,
		}
	end
	local factory = setmetatable({
		SCALE = SCALE,
		ANIM_SPEED = {},
		BEARER_ARM = 0,
		acquire = rig,
		sideLook = function()
			return { coat = roblox.Color3.new(), facings = roblox.Color3.new() }
		end,
		custom = function()
			return {}
		end,
		handClip = function(_: any, name: string, u: number)
			return name, u
		end,
		riderClip = function(_: any, name: string)
			return name
		end,
		mount = function(r: any, on: boolean)
			r.mounted = on
		end,
		sidearm = function()
			return false
		end,
	}, getmetatable(nothing()) :: any)
	local horses = setmetatable({
		FAR = 260,
		ANIMATE = 140,
		HIDDEN = CFrame.new(0, -500, 0),
		acquire = function()
			return { root = rig().root, speed = 0 }
		end,
		stand = function(_: any, x: number, z: number, yaw: number)
			return CFrame.new(x, 4, z) * CFrame.Angles(0, yaw + math.pi, 0)
		end,
		animate = function(h: any, speed: number)
			h.speed = speed
		end,
		seat = function(_: any, cf: any)
			return cf
		end,
		riderClip = function()
			return "ride_sit", 0
		end,
	}, getmetatable(nothing()) :: any)
	local stand: { [string]: any } = {
		["client/Controllers/SoldierFactory"] = factory,
		["client/Render/Horses"] = horses,
		["client/Render/ArmsKit"] = nothing(),
		["client/Render/Ragdoll"] = nothing(),
		["client/Render/BatteryView"] = nothing(),
		["client/Render/StakeRows"] = nothing(),
		["client/Render/KillMarkers"] = setmetatable({ queue = { marks = {} } }, getmetatable(nothing()) :: any),
		["client/Render/Anim/SceneShow"] = nothing(),
		["client/Sound/BattleSound"] = nothing(),
		["shared/Remotes"] = nothing(),
	}

	for path, module in stands or {} do
		stand[path] = module
	end

	-- script and ReplicatedStorage.Shared as paths; require takes one, or a "./" string.
	local function node(path: string): any
		return setmetatable({}, {
			__index = function(_, name: string): any
				if name == "Parent" then
					return node((string.match(path, "^(.*)/[^/]*$") or "") :: string)
				elseif name == "WaitForChild" then
					return function(_: any, child: string)
						return node(`{path}/{child}`)
					end
				end
				return node(if path == "" then name else `{path}/{name}`)
			end,
			__tostring = function()
				return path
			end,
		})
	end
	local camera = {
		CFrame = CFrame.new(0, 12, 0),
		WorldToViewportPoint = function(_: any, at: any)
			return at, world.onScreen(at)
		end,
	}
	local space = {
		CurrentCamera = camera,
		GetAttribute = function(_: any, name: string): any
			return if name == "GameMode" then mode or "UnitTest" else (attributes or {})[name]
		end,
		BulkMoveTo = function(_: any, parts: { any }, cframes: { any })
			for i, p in parts do
				p.CFrame, p.Position = cframes[i], cframes[i].Position
			end
		end,
	}
	local services: { [string]: any } = {
		ReplicatedStorage = setmetatable({}, {
			__index = function(_, name: string): any
				if name == "Shared" then
					return node("shared")
				end
				return function() end
			end,
		}),
		UserInputService = { PreferredInput = 1 },
		RunService = {
			IsClient = function()
				return true
			end,
			IsStudio = function()
				return false
			end,
		},
		Players = {
			GetPlayers = function()
				return {}
			end,
		},
	}
	local anyEnum: any
	anyEnum = setmetatable({}, {
		__index = function()
			return anyEnum
		end,
	})

	local function load(path: string): any
		if stand[path] then
			return stand[path]
		end
		if loaded[path] == nil then
			local source = fs.readFile(`{ROOT}{path}.luau`)
			local here = string.match(path, "^(.*)/[^/]*$") :: string
			local chunk = luau.load(
				source,
				{
					debugName = path,
					environment = {
						script = node(path),
						workspace = space,
						game = {
							GetService = function(_: any, name: string)
								return services[name] or nothing()
							end,
						},
						CFrame = CFrame,
						Vector3 = Vector3,
						Vector2 = roblox.Vector2,
						Color3 = roblox.Color3,
						Enum = anyEnum,
						task = { delay = function() end, wait = function() end },
						require = function(what: any): any
							if type(what) ~= "string" then
								return load(tostring(what))
							end
							local at = here
							local rest = string.gsub(what, "^%./", "")
							while string.sub(rest, 1, 3) == "../" do
								rest = string.sub(rest, 4)
								at = string.match(at, "^(.*)/[^/]*$") or ""
							end
							return load(if at == "" then rest else `{at}/{rest}`)
						end,
					},
				} :: any
			)
			loaded[path] = (chunk :: any)()
		end
		return loaded[path]
	end

	world.renderer = load("client/Controllers/SoldierRenderer")
	world.view = load("client/Render/RegimentView")
	world.steps = load("client/Render/StepLog")
	world.camera = camera
	world.load = load
	world.renderer.init({
		VfxController = nothing(),
		CameraController = nothing(),
		SpyglassController = nothing(),
	})
	return world
end

export type Step = {
	regiment: number,
	slot: number,
	was: number,
	studs: number,
	time: number,
	still: number,
	seen: boolean,
	state: string,
}
export type Log = { least: number, frames: number, steps: { Step }, marks: any }

--[[
	Fights a battle of `regiments` (as Battle.new takes them) for `seconds` with `orders` given at its start,
	draws it, and returns the client's StepLog: every step of a living man (or of one whose death a scene shows)
	longer than `least` studs in one frame.
	camera: where it stands; onScreen: what it sees (all of it, unless given).
]]
function Drawn.battle(
	opts: {
		regiments: { any },
		orders: { { id: number, order: any } },
		seconds: number,
		seed: number?,
		least: number,
		camera: { x: number, y: number, z: number }?,
		onScreen: ((at: any) -> boolean)?,
		each: ((state: any, now: number) -> ())?,
		drawn: ((views: { any }, poses: any, now: number, world: World) -> ())?, -- after every frame
		camps: any?, -- where the wiped out come back (Respawn)
		fps: number?,
		attributes: { [string]: any }?, -- the workspace's
	}
): Log
	local world = Drawn.world(nil, opts.attributes)
	local at = opts.camera or { x = 40, y = 12, z = 50 }
	world.camera.CFrame = CFrame.new(at.x, at.y, at.z)
	world.onScreen = opts.onScreen or world.onScreen
	local s = Battle.new({
		seed = opts.seed or 1,
		balance = Balance,
		statTiers = StatTiers,
		camps = opts.camps,
		regiments = opts.regiments,
	})
	local roster = {}
	for _, r in s.regiments do
		table.insert(roster, { id = r.id, side = r.side, slots = #r.alive, role = r.role })
	end
	-- The views, as SoldierRenderer makes them.
	local views: { any } = {}
	local new = world.view.new
	world.view.new = function(id: number, ...)
		local v = new(id, ...)
		table.insert(views, v)
		return v
	end
	world.renderer.battleStarted(roster)
	for _, o in opts.orders do
		Battle.order(s, o.id, o.order)
	end

	local info = { originX = -1000, originZ = -1000 }
	local options = { battleId = 1, originX = info.originX, originZ = info.originZ }
	local history: { any } = {}
	local masks: { [number]: { boolean } } = {}
	local died: { [number]: { [number]: number } } = {}
	local log = world.steps.new(opts.least)
	local function sees(p: any): boolean
		return world.onScreen(p)
	end
	local frame, dt = 0, 1 / (opts.fps or 60)
	local tick = 0
	while frame * dt < opts.seconds do
		frame += 1
		local now = frame * dt
		while tick * 0.1 <= now do
			tick += 1
			if opts.each then
				opts.each(s, now)
			end
			local events = Battle.step(s)
			local snap = SnapshotBuilder.snapshot(s, options)
			for _, e in events do
				if e.kind == "Respawn" then -- (ReplicationService.whole: who is alive goes out at once)
					for i, r in s.regiments do
						masks[r.id] = table.clone(s.regiments[i].alive)
					end
				end
			end
			for i, r in snap.regiments do
				if masks[r.id] == nil then
					masks[r.id] = table.clone(s.regiments[i].alive)
				end
				if snap.masks then
					died[r.id] = died[r.id] or {}
					masks[r.id] = SnapshotOrder.mask(snap.masks[i], snap.tick, died[r.id])
				end
			end
			for _, e in events do
				if e.kind == "Death" then
					died[e.regiment] = died[e.regiment] or {}
					died[e.regiment][e.slot] = snap.tick
					masks[e.regiment][e.slot] = false
				end
			end
			table.insert(history, snap)
			if #history > 3 then
				table.remove(history, 1)
			end
		end
		local poses = Interpolation.sample(history, now - Interpolation.DELAY)
		if poses == nil then
			continue
		end
		world.renderer.update(dt, poses, masks, info)
		world.steps.frame(log, views, now, sees)
		if opts.drawn then
			opts.drawn(views, poses, now, world)
		end
	end
	return log
end

return Drawn
