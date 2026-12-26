--!strict
--[[
	World: just enough of Roblox, in Lune, to run the client's own drawing of a battle (SoldierRenderer,
	RegimentView, SoldierFactory, Horses, Guns, the kits) and see every part of every man where it would be.
	Nothing is drawn here: tools/film/record.luau writes the parts down and page.html draws them.

	Real: every module under src/client and src/shared but the stand-ins given. Here: instances (parts, joints,
	models), the services those modules ask for, and Roblox's own walk and run, whose clips live on Roblox: a
	walk and a run of ours in their place (tools/film/Gaits).
]]

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox") :: any
local serde = require("@lune/serde")

local Gaits = require("./Gaits") :: any

local CFrame, Vector3, Color3 = roblox.CFrame, roblox.Vector3, roblox.Color3
local IDENTITY = CFrame.new()

local World = {}

export type World = any

-- ── Signals ──────────────────────────────────────────────────────────────────────────────────

local function signal(): any
	local list: { any } = {}
	local s = {}
	function s.Connect(_: any, f: any): any
		local c = { Connected = true }
		function c.Disconnect()
			c.Connected = false
			local i = table.find(list, f)
			if i then
				table.remove(list, i)
			end
		end
		table.insert(list, f)
		return c
	end
	s.Once = s.Connect
	function s.Fire(_: any, ...: any)
		for _, f in table.clone(list) do
			f(...)
		end
	end
	return s
end

-- Anything: every field a function that gives nothing.
function World.nothing(): any
	return setmetatable({}, {
		__index = function()
			return function() end
		end,
	})
end

-- Stand-ins for what is heard, sent or fallen: a film has its own sounds.
function World.quiet(): { [string]: any }
	local marks = setmetatable({ queue = { marks = {} } }, getmetatable(World.nothing()) :: any)
	return {
		["client/Sound/BattleSound"] = World.nothing(),
		["client/Sound/SoundPlayer"] = World.nothing(),
		["client/Render/KillMarkers"] = marks,
		["shared/Remotes"] = World.nothing(),
	}
end

-- The network, in one place: what `fire` sends comes in where the client listens.
function World.remotes(): any
	local wires: { [string]: any } = {}
	local function wire(name: string): any
		wires[name] = wires[name] or { OnClientEvent = signal(), FireServer = function() end }
		return wires[name]
	end
	return setmetatable({
		event = wire,
		unreliable = wire,
		fire = function(name: string, ...: any)
			wire(name).OnClientEvent:Fire(...)
		end,
	}, getmetatable(World.nothing()) :: any)
end

function World.new(opts: { attributes: { [string]: any }, stands: { [string]: any }?, root: string? }): World
	local ROOT = opts.root or "src/"
	local world: any = { clock = 0 }

	-- ── Enum ─────────────────────────────────────────────────────────────────────────────────
	local Enum = setmetatable({}, {
		__index = function(self: any, kind: string): any
			local items = setmetatable({}, {
				__index = function(own: any, name: string): any
					if name == "GetEnumItems" then
						return function()
							return {}
						end
					end
					local item = table.freeze({ Name = name, EnumType = kind })
					rawset(own, name, item)
					return item
				end,
			})
			rawset(self, kind, items)
			return items
		end,
	}) :: any

	-- ── Instances ────────────────────────────────────────────────────────────────────────────
	local PARTS = { Part = true, MeshPart = true, WedgePart = true }
	local JOINTS = { Motor6D = true, Weld = true, WeldConstraint = true }
	local M: any = {}
	local meta: any = {}
	local DEFAULTS: { [string]: any } = {
		Transparency = 0,
		LocalTransparencyModifier = 0,
		Color = Color3.fromRGB(163, 162, 165),
		Size = Vector3.new(4, 1, 2),
		Enabled = true,
		C0 = IDENTITY,
		C1 = IDENTITY,
		Transform = IDENTITY,
		CastShadow = true,
		Anchored = false,
		TextureID = "",
		MeshId = "",
	}
	-- What a change of it means for the drawing: the man must be read again.
	local LOOKS = { Transparency = true, Color = true, Size = true, TextureID = true, MeshId = true, Enabled = true }

	local function top(o: any): any
		-- The model (or folder of a pool's own) an instance belongs to: the highest model, or the folder in
		-- the workspace.
		local best = o
		local at = o
		while at do
			if at._class == "Model" or (at._class == "Folder" and best._class ~= "Model") then
				best = at
			end
			at = at._parent
		end
		return best
	end
	world.top = top

	local function touch(o: any)
		local t = top(o)
		rawset(t, "_stamp", (rawget(t, "_stamp") or 0) + 1)
	end

	world.emitters = {} -- every ParticleEmitter there is (Particles)
	world.lights = {} -- ... and every PointLight
	world.emit = function() end
	local function new(class: string): any
		local o = setmetatable({ _class = class, _name = class, _p = {}, _kids = {}, _attributes = {} }, meta)
		if class == "ParticleEmitter" then
			world.emitters[o] = true
		elseif class == "PointLight" then
			world.lights[o] = true
		end
		return o
	end

	local function setParent(o: any, parent: any)
		local old = o._parent
		if old == parent then
			return
		end
		if old then
			touch(o)
			table.remove(old._kids, table.find(old._kids, o) :: number)
		end
		rawset(o, "_parent", parent)
		if parent then
			table.insert(parent._kids, o)
			touch(o)
		end
	end

	-- The joint that holds a part, if one does.
	local function held(part: any): any
		for _, j in rawget(part, "_joints") or {} do
			if j._p.Enabled ~= false and j._parent and j._p.Part0 then
				return j
			end
		end
		return nil
	end
	world.held = held

	local function placed(part: any): any
		local j = held(part)
		if j then
			local at = placed(j._p.Part0)
			if j._class == "WeldConstraint" then
				return at * j._offset
			end
			return at * (j._p.C0 or IDENTITY) * (j._p.Transform or IDENTITY) * (j._p.C1 or IDENTITY):Inverse()
		end
		return part._cf or IDENTITY
	end
	world.placed = placed

	local function join(j: any)
		local a, b = j._p.Part0, j._p.Part1
		if b == nil then
			return
		end
		local list = rawget(b, "_joints")
		if list == nil then
			list = {}
			rawset(b, "_joints", list)
		end
		if j._class == "WeldConstraint" and a then
			rawset(j, "_offset", placed(a):ToObjectSpace(placed(b)))
		end
		if table.find(list, j) == nil then
			table.insert(list, j)
		end
		touch(b)
	end

	function M.IsA(o: any, class: string): boolean
		local c = o._class
		return c == class
			or class == "Instance"
			or (class == "BasePart" and PARTS[c] ~= nil)
			or (class == "PVInstance" and (PARTS[c] ~= nil or c == "Model"))
			or (class == "JointInstance" and (c == "Motor6D" or c == "Weld"))
	end
	function M.GetChildren(o: any): { any }
		return table.clone(o._kids)
	end
	function M.GetDescendants(o: any): { any }
		local out = {}
		local function walk(x: any)
			for _, c in x._kids do
				table.insert(out, c)
				walk(c)
			end
		end
		walk(o)
		return out
	end
	function M.FindFirstChild(o: any, name: string, deep: boolean?): any
		for _, c in o._kids do
			if c._name == name then
				return c
			end
		end
		if deep then
			for _, c in o._kids do
				local found = M.FindFirstChild(c, name, true)
				if found then
					return found
				end
			end
		end
		return nil
	end
	function M.WaitForChild(o: any, name: string): any
		return M.FindFirstChild(o, name)
	end
	function M.FindFirstChildOfClass(o: any, class: string): any
		for _, c in o._kids do
			if c._class == class then
				return c
			end
		end
		return nil
	end
	function M.FindFirstChildWhichIsA(o: any, class: string): any
		for _, c in o._kids do
			if M.IsA(c, class) then
				return c
			end
		end
		return nil
	end
	function M.IsDescendantOf(o: any, other: any): boolean
		if other == world.game then
			other = world.workspace
		end
		local at = o._parent
		while at do
			if at == other then
				return true
			end
			at = at._parent
		end
		return false
	end
	function M.Destroy(o: any)
		for _, c in table.clone(o._kids) do
			M.Destroy(c)
		end
		if JOINTS[o._class] and o._p.Part1 then
			touch(o._p.Part1)
			local list = rawget(o._p.Part1, "_joints")
			local i = if list then table.find(list, o) else nil
			if i then
				table.remove(list, i)
			end
		end
		setParent(o, nil)
		world.emitters[o], world.lights[o] = nil, nil
	end
	function M.ClearAllChildren(o: any)
		for _, c in table.clone(o._kids) do
			M.Destroy(c)
		end
	end
	function M.Clone(o: any): any
		local twins: { [any]: any } = {}
		local function copy(x: any): any
			local n = new(x._class)
			rawset(n, "_name", x._name)
			rawset(n, "_cf", x._cf)
			rawset(n, "_scale", rawget(x, "_scale"))
			rawset(n, "_offset", rawget(x, "_offset"))
			for k, v in x._p do
				n._p[k] = v
			end
			for k, v in x._attributes do
				n._attributes[k] = v
			end
			twins[x] = n
			for _, c in x._kids do
				local kid = copy(c)
				rawset(kid, "_parent", n)
				table.insert(n._kids, kid)
			end
			return n
		end
		local n = copy(o)
		for from, to in twins do
			for _, k in { "Part0", "Part1", "PrimaryPart" } do
				if from._p[k] then
					to._p[k] = twins[from._p[k]] or from._p[k]
				end
			end
			if JOINTS[from._class] and to._p.Part1 and twins[from._p.Part1] then
				local list = rawget(to._p.Part1, "_joints") or {}
				rawset(to._p.Part1, "_joints", list)
				table.insert(list, to)
			end
		end
		return n
	end
	function M.GetAttribute(o: any, name: string): any
		return o._attributes[name]
	end
	function M.SetAttribute(o: any, name: string, value: any)
		o._attributes[name] = value
	end
	function M.GetAttributes(o: any): any
		return table.clone(o._attributes)
	end
	function M.GetAttributeChangedSignal(): any
		return signal()
	end
	M.GetPropertyChangedSignal = M.GetAttributeChangedSignal
	function M.GetScale(o: any): number
		return rawget(o, "_scale") or 1
	end
	function M.ScaleTo(o: any, scale: number)
		local f = scale / M.GetScale(o)
		rawset(o, "_scale", scale)
		if math.abs(f - 1) < 1e-9 then
			return
		end
		local function larger(cf: any): any
			return CFrame.new(cf.Position * f) * cf.Rotation
		end
		local root = o._p.PrimaryPart or M.FindFirstChild(o, "HumanoidRootPart")
		local at = if root then placed(root) else IDENTITY
		for _, d in M.GetDescendants(o) do
			if PARTS[d._class] then
				d._p.Size = (d._p.Size or DEFAULTS.Size) * f
				if d._cf then
					rawset(d, "_cf", at * larger(at:ToObjectSpace(d._cf)))
				end
			elseif d._class == "Motor6D" or d._class == "Weld" then
				d._p.C0, d._p.C1 = larger(d._p.C0 or IDENTITY), larger(d._p.C1 or IDENTITY)
			elseif d._class == "WeldConstraint" and rawget(d, "_offset") then
				rawset(d, "_offset", larger(d._offset))
			elseif d._class == "Attachment" and d._p.CFrame then
				d._p.CFrame = larger(d._p.CFrame)
			end
		end
		touch(o)
	end
	function M.PivotTo(o: any, cf: any)
		local root = o._p.PrimaryPart or M.FindFirstChildWhichIsA(o, "BasePart")
		if root then
			local by = cf * placed(root):Inverse()
			for _, d in M.GetDescendants(o) do
				if PARTS[d._class] and held(d) == nil then
					rawset(d, "_cf", by * (d._cf or IDENTITY))
				end
			end
		end
	end
	local function every(class: string): (any) -> { any }
		return function(o: any): { any }
			local out = {}
			for _, c in o._kids do
				if c._class == class then
					table.insert(out, c)
				end
			end
			return out
		end
	end
	M.GetKeyframes, M.GetPoses, M.GetSubPoses = every("Keyframe"), every("Pose"), every("Pose")
	function M.SetStateEnabled() end
	function M.Emit(o: any, n: number)
		world.emit(o, n)
	end
	function M.BulkMoveTo(_: any, parts: { any }, cframes: { any })
		for i, p in parts do
			rawset(p, "_cf", cframes[i])
		end
	end
	function M.LoadAnimation(o: any, animation: any): any
		local track: any = {
			id = animation._p.AnimationId,
			at = 0,
			rate = 1,
			weight = 0,
			to = 0,
			fade = 0.1,
			motors = {},
		}
		local model = o._parent._parent
		for _, d in M.GetDescendants(model) do
			if d._class == "Motor6D" then
				track.motors[d._name] = d
			end
		end
		function track.Play(_: any, fade: number?)
			track.to, track.fade = 1, fade or 0.1
			if track.weight == 0 then
				table.insert(world.tracks, track)
			end
		end
		function track.Stop(_: any, fade: number?)
			track.to, track.fade = 0, fade or 0.1
			if track.fade == 0 then
				track.weight = 0
			end
		end
		function track.AdjustSpeed(_: any, rate: number)
			track.rate = rate
		end
		return track
	end
	function M.WorldToViewportPoint(o: any, at: any): (any, boolean)
		local v = o._p.CFrame:PointToObjectSpace(at)
		local half = math.tan(math.rad((o._p.FieldOfView or 70) / 2))
		local deep = -v.Z
		local x, y = v.X / math.max(deep, 0.01) / half, v.Y / math.max(deep, 0.01) / half
		return Vector3.new(x, y, deep), deep > 0 and math.abs(x) < 16 / 9 + 0.1 and math.abs(y) < 1.1
	end

	meta.__index = function(o: any, k: string): any
		if k == "CFrame" and PARTS[o._class] then
			return placed(o)
		elseif k == "Position" and PARTS[o._class] then
			return placed(o).Position
		elseif k == "Position" and o._class == "Attachment" then
			return (o._p.CFrame or IDENTITY).Position
		elseif k == "WorldCFrame" then
			return placed(o._parent) * (o._p.CFrame or IDENTITY)
		elseif k == "Name" then
			return o._name
		elseif k == "Parent" then
			return o._parent
		elseif k == "ClassName" then
			return o._class
		end
		local v = o._p[k]
		if v ~= nil then
			return v
		elseif M[k] then
			return M[k]
		elseif DEFAULTS[k] ~= nil then
			return DEFAULTS[k]
		elseif string.sub(k, 1, 1) == "_" then
			return nil
		elseif string.match(k, "Changed$") or string.match(k, "ed$") then
			return signal()
		end
		return M.FindFirstChild(o, k)
	end
	meta.__newindex = function(o: any, k: string, v: any)
		if k == "Parent" then
			setParent(o, v)
		elseif k == "Name" then
			rawset(o, "_name", v)
		elseif k == "CFrame" and PARTS[o._class] then
			rawset(o, "_cf", v)
		elseif k == "Position" and PARTS[o._class] then
			rawset(o, "_cf", CFrame.new(v) * placed(o).Rotation)
		else
			local was = o._p[k]
			o._p[k] = v
			if k == "Part0" or k == "Part1" then
				join(o)
			elseif was ~= v and LOOKS[k] then
				touch(if JOINTS[o._class] and o._p.Part1 then o._p.Part1 else o)
			end
		end
	end
	world.new = new

	-- ── A model file as our instances ────────────────────────────────────────────────────────
	local KEPT = {
		"CFrame",
		"Size",
		"Color",
		"MeshId",
		"TextureID",
		"C0",
		"C1",
		"Transparency",
		"Time",
		"Weight",
		"Loop",
	}
	function world.read(path: string): any
		local twins: { [any]: any } = {}
		local function copy(from: any): any
			local n = new(from.ClassName)
			rawset(n, "_name", from.Name)
			for _, k in KEPT do
				local ok, v = pcall(function()
					return from[k]
				end)
				if ok and v ~= nil then
					if k == "CFrame" and PARTS[from.ClassName] then
						rawset(n, "_cf", v)
					else
						n._p[k] = v
					end
				end
			end
			twins[from] = n
			for _, c in from:GetChildren() do
				setParent(copy(c), n)
			end
			return n
		end
		local whole = roblox.deserializeModel(fs.readFile(path))
		local out = copy(whole[1])
		local function link(from: any)
			local n = twins[from]
			if JOINTS[from.ClassName] then
				for _, k in { "Part0", "Part1" } do
					local ok, v = pcall(function()
						return from[k]
					end)
					if ok and v then
						for a, b in twins do
							if a == v then
								n._p[k] = b
							end
						end
					end
				end
				join(n)
			elseif from.ClassName == "Model" then
				local ok, v = pcall(function()
					return from.PrimaryPart
				end)
				for a, b in twins do
					if ok and a == v then
						n._p.PrimaryPart = b
					end
				end
			end
			for _, c in from:GetChildren() do
				link(c)
			end
		end
		link(whole[1])
		return out
	end

	-- ── The place ────────────────────────────────────────────────────────────────────────────
	local workspace = new("Workspace")
	rawset(workspace, "_name", "Workspace")
	for k, v in opts.attributes do
		workspace._attributes[k] = v
	end
	local camera = new("Camera")
	camera._p.CFrame = CFrame.new(0, 12, 0)
	camera._p.FieldOfView = 70
	setParent(camera, workspace)
	workspace._p.CurrentCamera = camera
	workspace._p.Terrain = new("Terrain")
	world.workspace, world.camera = workspace, camera
	world.tracks = {}

	local storage = new("ReplicatedStorage")
	world.storage = storage
	local assets = new("Folder")
	rawset(assets, "_name", "Assets")
	setParent(assets, storage)
	for _, kind in { "Horses", "Weapons" } do
		local folder = new("Folder")
		rawset(folder, "_name", kind)
		setParent(folder, assets)
		for _, file in fs.readDir(`{ROOT}replicated-assets/Assets/{kind}`) do
			setParent(world.read(`{ROOT}replicated-assets/Assets/{kind}/{file}`), folder)
		end
	end
	-- The soldiers' body, as MapService makes it (measured in Studio: docs/rig/soldier-rig.json).
	do
		local rig = serde.decode("json", fs.readFile("docs/rig/soldier-rig.json")) :: any
		local model = new("Model")
		rawset(model, "_name", "SoldierTemplate")
		local byName: { [string]: any } = {}
		for _, p in rig.bodyParts do
			local part = new("MeshPart")
			part.Name = p.name
			part.Size = Vector3.new(table.unpack(p.size))
			part.Parent = model
			part._p.MeshId = `body/{p.name}`
			byName[p.name] = part
		end
		for _, j in rig.motors do
			if j.name ~= "Musket Grip" then
				local motor = new("Motor6D")
				motor.Name = j.name
				motor.C0, motor.C1 = CFrame.new(table.unpack(j.c0)), CFrame.new(table.unpack(j.c1))
				motor.Part0, motor.Part1 = byName[j.part0], byName[j.part1]
				motor.Parent = byName[j.part1]
			end
		end
		local face = new("Decal")
		face.Name = "face"
		face.Parent = byName.Head
		local humanoid = new("Humanoid")
		humanoid.Parent = model
		new("Animator").Parent = humanoid
		new("Shirt").Parent = model
		new("Pants").Parent = model
		model.Parent = storage
	end

	-- ── Services and modules ─────────────────────────────────────────────────────────────────
	local run: any = {
		PreSimulation = signal(),
		RenderStepped = signal(),
		Heartbeat = signal(),
		PostSimulation = signal(),
		PreAnimation = signal(),
		PreRender = signal(),
		Stepped = signal(),
	}
	function run.IsClient(): boolean
		return true
	end
	function run.IsStudio(): boolean
		return false
	end
	run.IsServer = run.IsStudio
	run.IsRunning = run.IsClient
	function run.BindToRenderStep() end

	local function node(path: string): any
		return setmetatable({}, {
			__index = function(_: any, name: string): any
				if name == "Parent" then
					return node(string.match(path, "^(.*)/[^/]*$") or "")
				elseif name == "WaitForChild" or name == "FindFirstChild" then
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
	local replicated = setmetatable({}, {
		__index = function(_: any, name: string): any
			if name == "Shared" then
				return node("shared")
			elseif name == "FindFirstChild" or name == "WaitForChild" then
				return function(_: any, child: string)
					return if child == "Shared" then node("shared") else M.FindFirstChild(storage, child)
				end
			end
			return M.FindFirstChild(storage, name)
		end,
	})
	local assetService = {
		CreateMeshPartAsync = function(_: any, id: string): any
			local p = new("MeshPart")
			p.MeshId = id
			return p
		end,
		CreateSurfaceAppearanceAsync = function(_: any, maps: any): any
			local s = new("SurfaceAppearance")
			s.ColorMap = maps.ColorMap
			return s
		end,
	}
	local services: { [string]: any } = {
		ReplicatedStorage = replicated,
		Workspace = workspace,
		RunService = run,
		AssetService = assetService,
		UserInputService = setmetatable({ PreferredInput = Enum.PreferredInput.KeyboardAndMouse }, {
			__index = function(_: any, k: string): any
				return if string.match(k, "^Get") then M.GetAttributeChangedSignal else signal()
			end,
		}),
		Players = {
			GetPlayers = function()
				return {}
			end,
			PlayerAdded = signal(),
			PlayerRemoving = signal(),
			LocalPlayer = new("Player"),
		},
		HttpService = {
			JSONDecode = function(_: any, text: string)
				return serde.decode("json", text)
			end,
		},
		ContentProvider = { PreloadAsync = function() end },
	}
	local game: any = setmetatable({
		GetService = function(_: any, name: string): any
			services[name] = services[name] or World.nothing()
			return services[name]
		end,
	}, { __index = services })
	world.game = game

	-- Nothing loads slowly here: what waits, waits no time; what is put off is done between two frames.
	local later: { { at: number, f: any } } = {}
	local tasks = {
		spawn = function(f: any, ...: any): any
			local co = if type(f) == "thread" then f else coroutine.create(f)
			local ok, why = coroutine.resume(co, ...)
			if not ok then
				error(why, 0)
			end
			return co
		end,
		wait = function(): number
			return 0
		end,
		delay = function(seconds: number, f: any)
			table.insert(later, { at = world.clock + seconds, f = f })
		end,
		cancel = function() end,
	} :: any
	tasks.defer = tasks.spawn

	local loaded: { [string]: any } = {}
	local stands = opts.stands or {}
	local function load(path: string): any
		if stands[path] then
			return stands[path]
		elseif loaded[path] ~= nil then
			return loaded[path]
		end
		local here = string.match(path, "^(.*)/[^/]*$") :: string
		local environment = {
			script = node(path),
			workspace = workspace,
			game = game,
			CFrame = CFrame,
			Vector3 = Vector3,
			Vector2 = roblox.Vector2,
			Color3 = Color3,
			Enum = Enum,
			Font = roblox.Font,
			UDim2 = roblox.UDim2,
			UDim = roblox.UDim,
			NumberSequence = roblox.NumberSequence,
			NumberSequenceKeypoint = roblox.NumberSequenceKeypoint,
			ColorSequence = roblox.ColorSequence,
			NumberRange = roblox.NumberRange,
			Content = {
				fromUri = function(uri: string): string
					return uri
				end,
			},
			Instance = {
				new = function(class: string, parent: any): any
					local o = new(class)
					if parent then
						setParent(o, parent)
					end
					return o
				end,
			},
			task = tasks,
			warn = function(...: any)
				print("warn:", ...)
			end,
			os = {
				clock = function(): number
					return world.clock
				end,
				time = function(): number
					return math.floor(world.clock)
				end,
			},
			typeof = function(v: any): string
				return if type(v) == "table" and getmetatable(v) == meta then "Instance" else typeof(v)
			end,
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
		}
		local chunk = luau.load(
			luau.compile(fs.readFile(`{ROOT}{path}.luau`), { optimizationLevel = 2, debugLevel = 1 }),
			{ debugName = path, environment = environment :: any }
		)
		loaded[path] = (chunk :: any)()
		return loaded[path]
	end
	world.load = load
	world.run = run

	-- One frame on: `drawing` is what RenderStepped does; then the Animator, and what is written over it.
	function world.step(dt: number, drawing: () -> ())
		world.clock += dt
		for i = #later, 1, -1 do
			if later[i].at <= world.clock then
				table.remove(later, i).f()
			end
		end
		drawing()
		for i = #world.tracks, 1, -1 do
			local t = world.tracks[i]
			local by = if t.fade > 0 then dt / t.fade else 1
			t.weight = math.clamp(t.weight + (if t.to > t.weight then by else -by), 0, 1)
			t.at += dt * t.rate
			if t.weight <= 0 and t.to == 0 then
				table.remove(world.tracks, i)
			else
				Gaits.write(t.id, t.at, t.weight, t.motors)
			end
		end
		run.PreSimulation:Fire(dt)
	end
	return world
end

return World
