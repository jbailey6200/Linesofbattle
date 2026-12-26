--!strict
--[[
	Take: writes down what a World shows, frame by frame, for page.html: which parts there are and what they
	look like (take.json), and where every bone of every man, horse and gun is (take.bin).
	A bone is a part that moves by itself; the others keep their place on one and are written once, until the
	man changes (a costume).

	take.bin, a frame: how many are seen (u16), then for each its number (u16), costume (u16) and, a bone at a
	time, x y z (f32) and the turn as a quaternion (i16 x4, of 32767).
]]

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local Take = {}

local HIDDEN = -400 -- studs up: parked, not seen
local MOVING = { Sling = true, RamrodWeld = true, Wheel = true } -- welds that something moves

local function quaternion(m: { number }): (number, number, number, number)
	local r00, r01, r02, r10, r11, r12, r20, r21, r22 = m[4], m[5], m[6], m[7], m[8], m[9], m[10], m[11], m[12]
	local trace = r00 + r11 + r22
	if trace > 0 then
		local s = 0.5 / math.sqrt(trace + 1)
		return (r21 - r12) * s, (r02 - r20) * s, (r10 - r01) * s, 0.25 / s
	elseif r00 > r11 and r00 > r22 then
		local s = 2 * math.sqrt(1 + r00 - r11 - r22)
		return 0.25 * s, (r01 + r10) / s, (r02 + r20) / s, (r21 - r12) / s
	elseif r11 > r22 then
		local s = 2 * math.sqrt(1 + r11 - r00 - r22)
		return (r01 + r10) / s, 0.25 * s, (r12 + r21) / s, (r02 - r20) / s
	end
	local s = 2 * math.sqrt(1 + r22 - r00 - r11)
	return (r02 + r20) / s, (r12 + r21) / s, 0.25 * s, (r10 - r01) / s
end

-- What a mesh id or a picture's id is among our own files (tools/film/assets.py), made on first use.
local names: { [string]: string }? = nil
local function nameOf(world: any, id: string): string
	local made = names
	if made == nil then
		made = {} :: { [string]: string }
		local kit = world.load("shared/Config/UniformKit")
		for _, group in { kit.hats, kit.extras, kit.skirts } do
			for item, spec in group do
				made[spec.texture] = `kit_{item}.png`
				for _, p in spec.pieces do
					made[p.mesh] = `kit/{item}/{p.name}`
				end
			end
		end
		for item, spec in world.load("shared/Config/ArmsKit").items do
			made[spec.mesh] = `arms/{item}/{item}`
		end
		for finish, picture in world.load("shared/Config/ArmsKit").finishes do
			made[picture] = `{finish}.png`
		end
		local guns = world.load("shared/Config/GunKit")
		for item, spec in guns.items do
			made[spec.mesh] = `guns/{item}/{item}`
		end
		for paint, picture in guns.paints do
			made[picture] = `{paint}.png`
		end
		local cuts = world.load("shared/Config/UniformAssets")
		for cut, spec in cuts.coats do
			made[`rbxassetid://{spec.shirt}`] = `shirt-{cut}-no-belts.png`
			made[`rbxassetid://{spec.pants}`] = `pants-{cut}-no-belts.png`
		end
		names = made
	end
	return (made :: any)[id] or id
end

local function numbers(cf: any): { number }
	return { cf:GetComponents() }
end

local function round(t: { number }): { number }
	for i, v in t do
		t[i] = math.round(v * 10000) / 10000
	end
	return t
end

local function rgb(c: any): { number }
	return { math.round(c.R * 255), math.round(c.G * 255), math.round(c.B * 255) }
end

-- opts.near: studs from the camera past which nothing small is written.
function Take.new(world: any): any
	local take: any = {}
	local PART = { Part = true, MeshPart = true, WedgePart = true }
	local known: { [any]: any } = {}
	local list: { any } = {}
	local frames: { buffer } = {}
	local notes: { any } = {}

	local function costume(group: any): any
		local parts: { any } = {}
		if PART[group._class] then
			table.insert(parts, group)
		end
		for _, d in group:GetDescendants() do
			if PART[d._class] then
				table.insert(parts, d)
			end
		end
		local bones, boneOf = {}, {}
		local function bone(part: any): (number, any)
			-- (its bone, and its place on it)
			local j = world.held(part)
			if j == nil or j._class == "Motor6D" or MOVING[j._name] then
				if boneOf[part] == nil then
					table.insert(bones, part)
					boneOf[part] = #bones
				end
				return boneOf[part], nil
			end
			local k, on = bone(j._p.Part0)
			local at = if j._class == "WeldConstraint" then j._offset else (j.C0 * j.Transform * j.C1:Inverse())
			return k, if on then on * at else at
		end
		local shirt = group:FindFirstChildOfClass("Shirt")
		local pants = group:FindFirstChildOfClass("Pants")
		local shapes = {}
		for _, p in parts do
			if p.Transparency >= 1 then
				continue
			end
			local k, on = bone(p)
			local inside = p:FindFirstChildOfClass("SpecialMesh")
			local surface = p:FindFirstChildOfClass("SurfaceAppearance")
			local mesh = if inside
				then `special/{inside.MeshId or ""}`
				elseif p._class == "WedgePart" then "wedge"
				elseif p.MeshId ~= "" then nameOf(world, p.MeshId)
				elseif p._p.Shape then string.lower(p._p.Shape.Name)
				else "block"
			local size = p.Size
			local s: any = {
				n = p._name,
				b = k - 1,
				m = mesh,
				s = round({ size.X, size.Y, size.Z }),
				c = rgb(p.Color),
			}
			if on then
				s.o = round(numbers(on))
			end
			if p.Transparency > 0 then
				s.t = p.Transparency
			end
			if surface and surface._p.ColorMap then
				s.p = nameOf(world, surface._p.ColorMap)
			elseif p.TextureID ~= "" then
				s.p = nameOf(world, p.TextureID)
			end
			if surface and surface._p.Color then
				s.c = rgb(surface._p.Color)
			end
			if string.sub(mesh, 1, 5) == "body/" then
				if shirt and shirt._p.ShirtTemplate ~= nil and shirt._p.ShirtTemplate ~= "" then
					s.shirt, s.dye = nameOf(world, shirt._p.ShirtTemplate), rgb(shirt.Color3 or p.Color)
				end
				if pants and pants._p.PantsTemplate ~= nil and pants._p.PantsTemplate ~= "" then
					s.pants = nameOf(world, pants._p.PantsTemplate)
				end
			end
			if p._p.Material and p._p.Material.Name ~= "SmoothPlastic" and p._p.Material.Name ~= "Plastic" then
				s.k = p._p.Material.Name
			end
			table.insert(shapes, s)
		end
		return { bones = bones, shapes = shapes }
	end

	local function group(g: any)
		local e = known[g]
		if e == nil then
			e = { stamp = -1, costumes = {}, bones = {}, keys = {}, now = nil, id = #list, name = g._name, group = g }
			known[g] = e
			table.insert(list, e)
		end
		local stamp = rawget(g, "_stamp") or 0
		if e.stamp ~= stamp then
			e.stamp = stamp
			local c = costume(g)
			local key = serde.encode("json", c.shapes)
			if e.keys[key] == nil then
				e.keys[key] = #e.costumes
				table.insert(e.costumes, key)
				table.insert(e.bones, #c.bones)
			end
			e.now, e.which = c.bones, e.keys[key]
		end
		return e
	end

	--[[
		This frame. sees: is a man at this place to be written (nil: all).
		note: what else page.html wants to know of the frame (camera, light, smoke).
	]]
	function take.frame(note: any, sees: ((at: any) -> boolean)?)
		local seen = {}
		local size = 2
		for _, child in world.workspace._kids do
			local members = if child._class == "Folder"
					and #child._kids > 0
					and child._kids[1]._class == "Model"
				then child._kids
				elseif PART[child._class] or child._class == "Model" or child._class == "Folder" then { child }
				else {}
			for _, g in members do
				local e = group(g)
				local bones = e.now
				if #bones > 0 then
					local at = world.placed(bones[1])
					if at.Y > HIDDEN and (sees == nil or sees(at.Position)) then
						table.insert(seen, e)
						size += 4 + #bones * 20
					end
				end
			end
		end
		local b = buffer.create(size)
		buffer.writeu16(b, 0, #seen)
		local at = 2
		for _, e in seen do
			buffer.writeu16(b, at, e.id)
			buffer.writeu16(b, at + 2, e.which)
			at += 4
			-- (each joint once a frame: a man's bones hang on one another)
			local done: { [any]: any } = {}
			local function placed(part: any): any
				local have = done[part]
				if have then
					return have
				end
				local j = world.held(part)
				local cf
				if j then
					local p = j._p
					if j._class == "WeldConstraint" then
						cf = placed(p.Part0) * j._offset
					else
						cf = placed(p.Part0) * j.C0 * j.Transform * j.C1:Inverse()
					end
				else
					cf = part._cf
				end
				done[part] = cf
				return cf
			end
			for _, part in e.now do
				local cf = placed(part)
				local m = if cf then numbers(cf) else { 0, -500, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }
				buffer.writef32(b, at, m[1])
				buffer.writef32(b, at + 4, m[2])
				buffer.writef32(b, at + 8, m[3])
				local x, y, z, w = quaternion(m)
				for i, q in { x, y, z, w } do
					buffer.writei16(b, at + 10 + i * 2, math.clamp(math.round(q * 32767), -32767, 32767))
				end
				at += 20
			end
		end
		table.insert(frames, b)
		table.insert(notes, note)
	end

	function take.save(folder: string, head: any)
		if not fs.isDir(folder) then
			fs.writeDir(folder)
		end
		local total, starts = 0, {}
		for i, b in frames do
			starts[i] = total
			total += buffer.len(b)
		end
		local all = buffer.create(total)
		for i, b in frames do
			buffer.copy(all, starts[i], b)
		end
		fs.writeFile(`{folder}/take.bin`, all)
		local men = {}
		for _, e in list do
			local costumes = {}
			for _, key in e.costumes do
				table.insert(costumes, key)
			end
			table.insert(
				men,
				`\{"name":{serde.encode("json", e.name)},"bones":{serde.encode("json", e.bones)},"costumes":[{table.concat(
					costumes,
					","
				)}]}`
			)
		end
		head.starts = starts
		head.notes = notes
		local text = serde.encode("json", head)
		fs.writeFile(`{folder}/take.json`, `{string.sub(text, 1, -2)},"men":[{table.concat(men, ",")}]}`)
		return #frames, total
	end
	return take
end

return Take
