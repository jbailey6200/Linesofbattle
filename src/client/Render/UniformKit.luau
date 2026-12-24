--!strict
--[[
	UniformKit (tools/uniforms/README.md "Dressing one R15 block man", Config/UniformKit): puts the new
	uniform set's pieces on a soldier rig. SoldierFactory.dress calls UniformKit.wear for every foot
	soldier on the R15 path while UIConfig.NEW_UNIFORMS is on.

	- Each MeshId is made once (AssetService:CreateMeshPartAsync) into a template: size from the config,
	  its item's texture as a SurfaceAppearance (ColorMap, AlphaMode Overlay), DoubleSided, no collision,
	  query or touch, massless. Every piece after that is a clone. A mesh that fails to load is skipped
	  for good (the man goes without that piece); a texture that fails leaves the piece plain-coloured.
	- Loading is never waited for inside dress: a rig whose pieces aren't all made yet wears what is
	  there and is dressed again when the rest arrive (at most twice a second while meshes load).
	- A piece is welded to its body part at the config's offset from that part's centre (Roblox axes,
	  the man faces -Z). MeshPart.Color is its dye (Catalog.PIECE_SLOT); "fixed" pieces keep their
	  picture's colours.
	- The pieces live in one Model, "Kit", under the rig, keyed by what is worn: a pooled rig dressed in
	  the same items again keeps its pieces and is only re-dyed; a different look removes them first.
	  No piece is ever worn twice.
	- If ReplicatedStorage.Assets.KitLooks has a SurfaceAppearance named after an item (set up in
	  Studio), it is used in place of the runtime one.
]]

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

ReplicatedStorage:WaitForChild("Shared", 10)
local Catalog = require(ReplicatedStorage.Shared.Config.Catalog)
local KitConfig = require(ReplicatedStorage.Shared.Config.UniformKit)

local UniformKit = {}

type Piece = { name: string, mesh: string, part: string, offset: Vector3, size: Vector3 }
type Item = { texture: string, pieces: { Piece } }

-- What a man wears: Config/UniformKit item names, a colour per look slot, and lighter (bots, with
-- UIConfig.BOTS_LIGHTER: tiny pieces left off).
export type Wear = { items: { string }, colours: { [string]: Color3 }, light: boolean? }

-- Pieces smaller than this (their largest side, studs) are left off a lighter man: cockades, buckles.
UniformKit.LIGHT_MIN = 0.35
-- The turn of every piece on its part. The Studio test (Dec 23) wore them unturned; if a whole set
-- ever comes in facing the wrong way, this is the one place to fix it.
UniformKit.TURN = CFrame.identity
-- Fit on the game's own rig (Dec 24 Studio look check): hats a little higher so the brims clear the
-- eyes; the cross-belt straps a little longer and higher so they run over the shoulders.
UniformKit.HAT_LIFT = 0.14
UniformKit.STRAP_FIT = { lift = 0.09, stretch = 1.1 }
local REDRESS_EVERY = 0.5 -- seconds between re-dressing men whose pieces have just loaded
local PLAIN = Color3.fromRGB(236, 234, 226)

local ITEMS: { [string]: Item } = {}
local TEXTURE_OF: { [string]: string } = {} -- mesh id -> its item's texture
local ITEM_OF: { [string]: string } = {} -- mesh id -> its item's name
for _, group in { KitConfig.hats, KitConfig.extras, KitConfig.skirts } :: { any } do
	for name, item in group do
		ITEMS[name] = item
		for _, p in item.pieces do
			TEXTURE_OF[p.mesh] = item.texture
			ITEM_OF[p.mesh] = name
		end
	end
end

local templates: { [string]: MeshPart | false } = {} -- false: failed, skipped for good
local loading: { [string]: boolean } = {}
local looks: { [string]: SurfaceAppearance | false } = {} -- texture -> its SurfaceAppearance
local lookLoading: { [string]: boolean } = {}
local waiting: { [Model]: Wear } = setmetatable({}, { __mode = "k" }) :: any
local redressQueued = false
local warned = false

-- Every item name the config knows (UniformKit.has("shako-flared")).
function UniformKit.has(name: string): boolean
	return ITEMS[name] ~= nil
end

local function surface(texture: string, itemName: string): SurfaceAppearance?
	while lookLoading[texture] do
		task.wait()
	end
	local cached = looks[texture]
	if cached ~= nil then
		return if cached then cached else nil
	end
	lookLoading[texture] = true
	local found: SurfaceAppearance? = nil
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local made = assets and assets:FindFirstChild("KitLooks")
	local preset = made and made:FindFirstChild(itemName)
	if preset and preset:IsA("SurfaceAppearance") then
		found = preset:Clone()
	else
		local ok, sa = pcall(function()
			return AssetService:CreateSurfaceAppearanceAsync({ ColorMap = Content.fromUri(texture) })
		end)
		if ok and sa then
			found = sa
		else
			warn(`[UniformKit] texture {texture} ({itemName}) did not load: {sa}`)
		end
	end
	if found then
		pcall(function()
			(found :: SurfaceAppearance).AlphaMode = Enum.AlphaMode.Overlay
		end)
	end
	looks[texture] = found or false
	lookLoading[texture] = nil
	return found
end

local redressAll: () -> () = function() end

local function load(meshId: string)
	if templates[meshId] ~= nil or loading[meshId] then
		return
	end
	loading[meshId] = true
	task.spawn(function()
		local ok, part = pcall(function()
			return AssetService:CreateMeshPartAsync(Content.fromUri(meshId))
		end)
		if not ok or part == nil then
			if not warned then
				warned = true
				warn(`[UniformKit] mesh {meshId} ({ITEM_OF[meshId]}) did not load, worn without it: {part}`)
			end
			templates[meshId] = false
			loading[meshId] = nil
			return
		end
		local mp = part :: MeshPart
		mp.Anchored = false
		mp.CanCollide, mp.CanQuery, mp.CanTouch = false, false, false
		mp.Massless = true
		mp.CollisionGroup = "Soldiers"
		mp.Color = PLAIN
		pcall(function()
			mp.DoubleSided = true
		end)
		local sa = surface(TEXTURE_OF[meshId], ITEM_OF[meshId] or "")
		if sa then
			sa:Clone().Parent = mp
		end
		templates[meshId] = mp
		loading[meshId] = nil
		if not redressQueued then
			redressQueued = true
			task.delay(REDRESS_EVERY, function()
				redressQueued = false
				redressAll()
			end)
		end
	end)
end

-- Starts making every piece's template now (SoldierFactory.start), so the first battle has them.
function UniformKit.preload()
	for meshId in TEXTURE_OF do
		load(meshId)
	end
end

local function keyOf(wear: Wear): string
	return table.concat(wear.items, "+") .. (if wear.light then "|light" else "")
end

local function dye(kit: Instance, colours: { [string]: Color3 })
	for _, p in kit:GetChildren() do
		local slot = p:GetAttribute("Slot")
		if type(slot) == "string" and p:IsA("BasePart") then
			p.Color = colours[slot] or PLAIN
		end
	end
end

-- Takes the pieces off (a rig going back to the old uniform, or a cavalryman).
function UniformKit.clear(model: Model)
	waiting[model] = nil
	local kit = model:FindFirstChild("Kit")
	if kit then
		kit:Destroy()
	end
end

-- Puts the wear on the rig's model (replacing what it wore unless it is the same items).
function UniformKit.wear(model: Model, wear: Wear)
	local key = keyOf(wear)
	local kit = model:FindFirstChild("Kit")
	if kit and kit:GetAttribute("KitKey") == key and kit:GetAttribute("Complete") == true then
		waiting[model] = nil
		dye(kit, wear.colours)
		return
	end
	if kit then
		kit:Destroy()
	end
	local holder = Instance.new("Model")
	holder.Name = "Kit"
	holder:SetAttribute("KitKey", key)
	local scale = model:GetScale()
	local complete = true
	for _, itemName in wear.items do
		local item = ITEMS[itemName]
		for _, piece in if item then item.pieces else {} do
			local biggest = math.max(piece.size.X, piece.size.Y, piece.size.Z)
			local body = model:FindFirstChild(piece.part)
			if (wear.light and biggest < UniformKit.LIGHT_MIN) or not (body and body:IsA("BasePart")) then
				continue
			end
			local template = templates[piece.mesh]
			if template == nil then
				complete = false
				load(piece.mesh)
			elseif template then
				local p = template:Clone()
				p.Name = piece.name
				local offset = piece.offset
				local size = piece.size
				if piece.part == "Head" then
					offset += Vector3.new(0, UniformKit.HAT_LIFT, 0)
				elseif itemName == "cross-belts" and piece.name == "strap" then
					offset += Vector3.new(0, UniformKit.STRAP_FIT.lift, 0)
					size = Vector3.new(size.X, size.Y * UniformKit.STRAP_FIT.stretch, size.Z)
				end
				p.Size = size * scale
				local slot = Catalog.PIECE_SLOT[piece.name]
				if slot then
					p:SetAttribute("Slot", slot)
				end
				local w = Instance.new("Weld")
				w.Name = "KitWeld"
				w.Part0, w.Part1 = body, p
				w.C0 = CFrame.new(offset * scale) * UniformKit.TURN
				w.Parent = p
				p.CFrame = body.CFrame * w.C0
				p.Parent = holder
			end
		end
	end
	-- Bare hands: the coat pictures paint the R15 hands in coat colour, so a skin-coloured block sits
	-- over each hand (2 parts; Dec 24 look check).
	local head = model:FindFirstChild("Head")
	for _, name in { "LeftHand", "RightHand" } do
		local hand = model:FindFirstChild(name)
		if hand and hand:IsA("BasePart") and head and head:IsA("BasePart") then
			local cover = Instance.new("Part")
			cover.Name = "HandCover"
			cover.Size = hand.Size * 1.06
			cover.Color = head.Color
			cover.Material = Enum.Material.SmoothPlastic
			cover.CanCollide, cover.CanQuery, cover.CanTouch, cover.Massless = false, false, false, true
			cover.CastShadow = false
			local w = Instance.new("Weld")
			w.Part0, w.Part1 = hand, cover
			w.Parent = cover
			cover.CFrame = hand.CFrame
			cover.Parent = holder
		end
	end
	holder:SetAttribute("Complete", complete)
	dye(holder, wear.colours)
	holder.Parent = model
	waiting[model] = if complete then nil else wear
end

-- Men dressed before all their pieces were made: dress them again with what has arrived.
redressAll = function()
	local list: { { m: Model, w: Wear } } = {}
	for m, w in waiting do
		table.insert(list, { m = m, w = w })
	end
	for _, e in list do
		if e.m.Parent ~= nil then
			UniformKit.wear(e.m, e.w)
		else
			waiting[e.m] = nil
		end
	end
end

-- Pieces a man in this wear has (from the config; the part count of docs and Studio checks).
function UniformKit.count(wear: Wear): number
	local n = 0
	for _, itemName in wear.items do
		local item = ITEMS[itemName]
		for _, piece in if item then item.pieces else {} do
			local biggest = math.max(piece.size.X, piece.size.Y, piece.size.Z)
			if not (wear.light and biggest < UniformKit.LIGHT_MIN) then
				n += 1
			end
		end
	end
	return n
end

return UniformKit
