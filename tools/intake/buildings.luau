--!strict
--[[
	buildings: makes the starter pack's houses ready for MapBuilder (docs/take-and-hold.md).
	  lune run tools/intake/buildings <pack.rbxm> list     every model: parts, size
	  lune run tools/intake/buildings <pack.rbxm> make     writes PICKS to src/server-storage/Buildings
	The pack itself (Napoleonic Starter Pack 10748731996, docs/licenses.md) stays out of the repo.

	A pick is stripped to its parts and their textures, turned to face +z, scaled to the footprint
	of its building on the map and set on the ground, everything anchored.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local Millfield = require("../../src/shared/Maps/Millfield")

type Pick = { model: string, turn: number } -- turn: quarter turns that bring its front to +z

-- MapBuilder's name -> the pack's model.
local PICKS: { [string]: Pick } = {}

local KEEP = {
	Part = true,
	WedgePart = true,
	CornerWedgePart = true,
	MeshPart = true,
	UnionOperation = true,
	TrussPart = true,
	Decal = true,
	Texture = true,
	SpecialMesh = true,
	BlockMesh = true,
	CylinderMesh = true,
	SurfaceAppearance = true,
}
local PLINTH = 1.5 -- studs sunk into the ground, which slopes a little

local CF, V3 = (roblox :: any).CFrame, (roblox :: any).Vector3

local function isPart(d: any): boolean
	return d:IsA("BasePart")
end

-- The box round some parts, in the space of `frame`.
local function bounds(parts: { any }, frame: any): (any, any)
	local lo, hi = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
	for _, p in parts do
		local cf = frame:Inverse() * p.CFrame
		local c = { cf:GetComponents() }
		local s = { p.Size.X / 2, p.Size.Y / 2, p.Size.Z / 2 }
		for i = 1, 3 do
			local half = 0
			for j = 1, 3 do
				half += math.abs(c[3 + (i - 1) * 3 + j]) * s[j]
			end
			lo[i] = math.min(lo[i], c[i] - half)
			hi[i] = math.max(hi[i], c[i] + half)
		end
	end
	return lo, hi
end

local function partsOf(model: any): { any }
	local out = {}
	for _, d in model:GetDescendants() do
		if isPart(d) and d.Transparency < 1 then
			table.insert(out, d)
		end
	end
	return out
end

local function footprint(name: string): (number, number)
	for _, b in Millfield.BUILDINGS do
		if b.kind == name or b.kind .. b.look == name then
			local sideways = math.abs(math.sin(b.yaw)) > 0.5
			return if sideways then b.d else b.w, if sideways then b.w else b.d
		end
	end
	error(`no building on the map is called {name}`)
end

local function make(name: string, source: any, pick: Pick): any
	local parts = partsOf(source)
	local turn = CF.Angles(0, pick.turn * math.pi / 2, 0)
	local lo, hi = bounds(parts, turn:Inverse())
	local w, d = footprint(name)
	local k = math.min(w / (hi[1] - lo[1]), d / (hi[3] - lo[3]))
	local middle = V3.new((lo[1] + hi[1]) / 2, lo[2], (lo[3] + hi[3]) / 2)
	local model = (roblox :: any).Instance.new("Model")
	model.Name = name
	for _, p in parts do
		local copy = p:Clone()
		for _, child in copy:GetDescendants() do
			if not KEEP[child.ClassName] or isPart(child) then
				child:Destroy() -- parts inside parts come by themselves
			elseif child:IsA("DataModelMesh") and child.ClassName == "SpecialMesh" then
				child.Offset = child.Offset * k
				if child.MeshId ~= "" then
					child.Scale = child.Scale * k
				end
			elseif child.ClassName == "Texture" then
				child.StudsPerTileU *= k
				child.StudsPerTileV *= k
			end
		end
		local cf = turn * p.CFrame
		local at = (cf.Position - middle) * k
		copy.Size = p.Size * k
		copy.CFrame = CF.new(at.X, at.Y - PLINTH, at.Z) * (cf - cf.Position)
		copy.Anchored = true
		copy.CanTouch = false
		copy.CastShadow = math.max(copy.Size.X, copy.Size.Y, copy.Size.Z) >= 3
		-- Only what is big enough to be a wall stops the officer.
		copy.CanCollide = copy.Size.Y >= 3 and math.max(copy.Size.X, copy.Size.Z) >= 3
		copy.Parent = model
	end
	model.WorldPivot = CF.new(0, 0, 0)
	model:SetAttribute("SourceAssetId", 10748731996)
	model:SetAttribute("Creator", "ChrisCoder100")
	model:SetAttribute("Licence", "Creator Store, free")
	print(
		string.format(
			"%s: %s, %d parts, scale %.2f, %.0f x %.0f x %.0f in %d x %d",
			name,
			pick.model,
			#parts,
			k,
			(hi[1] - lo[1]) * k,
			(hi[2] - lo[2]) * k,
			(hi[3] - lo[3]) * k,
			w,
			d
		)
	)
	return model
end

local roots = (roblox :: any).deserializeModel(fs.readFile(process.args[1]))
local models: { [string]: any } = {}
local function visit(at: any)
	if at.ClassName == "Folder" or (at.ClassName == "Model" and at.Name == "Buildings") then
		for _, child in at:GetChildren() do
			visit(child)
		end
	elseif at.ClassName == "Model" then
		models[at.Name] = at
	end
end
for _, root in roots do
	visit(root)
end

if process.args[2] == "make" then
	fs.writeDir("src/server-storage/Buildings")
	for name, pick in PICKS do
		local model = make(name, assert(models[pick.model], pick.model), pick)
		fs.writeFile(`src/server-storage/Buildings/{name}.rbxm`, (roblox :: any).serializeModel({ model }))
	end
else
	for name, model in models do
		local parts = partsOf(model)
		local lo, hi = bounds(parts, CF.new())
		local size = string.format("%.0f x %.0f x %.0f", hi[1] - lo[1], hi[2] - lo[2], hi[3] - lo[3])
		print(`{name}: {#parts} parts, {size}`)
	end
end
