--!strict
--[[
	ArmsKit (tools/arms, Config/ArmsKit): puts the arms models in a soldier's hands. SoldierFactory calls
	ArmsKit.musket when it dresses a man on foot and ArmsKit.sabre when he mounts. An infantry sabre hangs at
	his hip (hang), and ArmsKit.draw puts it in his fist and the musket on his back.

	- Each weapon is one mesh, and all share one small picture a finish. A mesh is made once
	  (AssetService:CreateMeshPartAsync) and cloned. Nothing waits for it: until it is there, or if it
	  fails, or if it has no id yet, the man keeps the old musket or sabre, and is armed when it arrives.
	- The new musket takes the old one's place and name on the same joint ("Musket", and "Bayonet" on
	  it), so the clips, the smoke's fade, the stowing and the tumble all work as before.
	- The clips (tools/anim) hold a musket with its barrel along -Z and its top along +Y, as ours are made,
	  so ours goes in as it is, its barrel on the old one's line. (The old mesh itself lay on its side.)
]]

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

ReplicatedStorage:WaitForChild("Shared", 10)
local Config = require(ReplicatedStorage.Shared.Config.ArmsKit)
local WeaponStats = require(ReplicatedStorage.Shared.Config.WeaponStats)
local KeyClips = require(script.Parent.Anim.KeyClips)

local ArmsKit = {}

-- What a man carries: Config/Arms ids.
export type Carried = { musket: string?, blade: string?, pistol: string?, finish: string? }

-- Ours were made to one true scale. A true musket looks thin on these broad men (Jeremy, Dec 24), so all
-- arms are drawn larger: this is the line musket's size, its muzzle about half a stud past the old one's.
ArmsKit.SIZE = 1.05
-- A short gun grows a little more than a long one: it still reads from afar, and its muzzle stays near
-- the loading hand, which the clips put at the old musket's.
local LINE, EVEN = 5.6, 0.35
local BARREL = Vector3.new(0.023, -0.137, 0) * KeyClips.MUSKET_SCALE -- the old barrel's line, from its grip
local BARREL_UP = 0.125 -- our barrel's middle above our grip
-- Where a blade sits on the end of the barrel, from the muzzle: a socket goes round it, a sword
-- bayonet hangs on its right side.
local SOCKET = Vector3.new(0, BARREL_UP, 0.18)
local ON_SIDE: { [string]: Vector3 } = {
	side_sword_bayonet = Vector3.new(0.11, 0.11, 0.08),
	side_plug_bayonet = Vector3.new(0, BARREL_UP, 0), -- its grip goes into the barrel, up to the guard
}
-- Pistols are drawn larger than the rest: at the guns' size a rider's vanished in his square fist (Dec 24, seen in
-- Studio). The barrel and lock sit on top of the fist and ahead of it.
local PISTOL = 1.47
local IN_FIST = Vector3.new(0, 0.25, -0.2)
-- A rider's pistol when it isn't in his hand: on his right thigh, muzzle down, the lock outward. (On his back the
-- knapsack hid it.)
local THIGH = CFrame.fromMatrix(Vector3.new(0.62, 0.45, -0.05), Vector3.new(1, 0, 0), Vector3.new(0, 0, -1))
local OVER_COAT = Vector3.new(0.17, 0, 0) -- a greatcoat's skirt covers the thigh: outside it (model attribute LongCoat)

-- An infantry sabre (WeaponStats `hand`): in its scabbard at his left hip, from the lower torso's middle, the
-- hilt forward, the point down and back (tools/anim/hand.py HIP).
local SCABBARD = { side_briquet = "eq_briquet_scabbard" } :: { [string]: string }
local HIP: CFrame
do
	local back = Vector3.new(0.04, 0.6, -0.8).Unit
	local up = Vector3.new(0, 0.8, 0.6)
	up = (up - back * up:Dot(back)).Unit
	HIP = CFrame.fromMatrix(Vector3.new(-1.22, 0.3, -0.62), up:Cross(back), up, back)
end
-- His musket slung while the sabre is out: across his back, muzzle up behind the right shoulder; its grip from
-- the upper torso's middle, behind the knapsack if he wears one (model attribute Knapsack).
local ACROSS = CFrame.fromMatrix(
	Vector3.zero,
	Vector3.new(0.78, -0.62, 0).Unit,
	Vector3.new(0, 0, 1),
	Vector3.new(-0.62, -0.78, 0).Unit
)
local SLUNG, SLUNG_PACK = Vector3.new(-0.9, -0.65, 0.67), Vector3.new(-0.9, -0.65, 1.29)

-- The size a gun and the blade on its end are drawn at.
function ArmsKit.gunSize(id: string): number
	return ArmsKit.SIZE * math.clamp((LINE / Config.items[id].size.Z) ^ EVEN, 0.88, 1.2)
end

local templates: { [string]: MeshPart | false } = {} -- false: failed or no id, skipped for good
local loading: { [string]: boolean } = {}
local waiting: { [Model]: () -> () } = setmetatable({}, { __mode = "k" }) :: any

local function template(id: string): MeshPart?
	local made = templates[id]
	if made ~= nil then
		return if made then made else nil
	end
	local item = Config.items[id]
	if item == nil or item.mesh == "" then
		templates[id] = false
		return nil
	end
	if not loading[id] then
		loading[id] = true
		task.spawn(function()
			local ok, part = pcall(function()
				return AssetService:CreateMeshPartAsync(Content.fromUri(item.mesh))
			end)
			if ok and part then
				local mp = part :: MeshPart
				mp.Anchored, mp.Massless = false, true
				mp.CanCollide, mp.CanQuery, mp.CanTouch = false, false, false
				mp.CollisionGroup = "Soldiers"
				mp.Color = Color3.new(1, 1, 1)
				mp.Material = Enum.Material.SmoothPlastic
				templates[id] = mp
			else
				warn(`[ArmsKit] {id} did not load, the old one is carried: {part}`)
				templates[id] = false
			end
			loading[id] = nil
			local list = table.clone(waiting)
			for model, again in list do
				waiting[model] = nil
				if model.Parent then
					again()
				end
			end
		end)
	end
	return nil
end

-- Not made yet, but on its way.
local function coming(id: string): boolean
	return templates[id] == nil and loading[id] == true
end

-- Its mesh is made, or on its way (false: it has no id, or failed).
function ArmsKit.ready(id: string): boolean
	return template(id) ~= nil or coming(id)
end

local function make(id: string, name: string, finish: string?, size: number, old: BasePart?): MeshPart?
	local from = template(id)
	if from == nil then
		return nil
	end
	local p = from:Clone()
	p.Name = name
	p.Size = Config.items[id].size * size
	p.TextureID = Config.finishes[finish or "fin_plain"] or Config.finishes.fin_plain
	p:SetAttribute("Arm", id)
	if old then
		p.Transparency = old.Transparency
		p.LocalTransparencyModifier = old.LocalTransparencyModifier
	end
	return p
end

-- Is this part already the arm asked for? Then only its finish may change.
local function already(p: Instance?, id: string, finish: string?): boolean
	if p == nil or not p:IsA("MeshPart") or p:GetAttribute("Arm") ~= id then
		return false
	end
	p.TextureID = Config.finishes[finish or "fin_plain"] or Config.finishes.fin_plain
	return true
end

-- One to look at (the regiment window's pictures), or nil while its mesh is on the way.
function ArmsKit.copy(id: string, finish: string?): MeshPart?
	local p = make(id, id, finish, 1, nil)
	if p then
		p.Anchored = true
	end
	return p
end

-- Every mesh a battle can need, made now.
function ArmsKit.preload()
	for id in Config.items do
		if string.sub(id, 1, 3) ~= "eq_" then
			template(id)
		end
	end
	for _, id in SCABBARD do
		template(id)
	end
end

local function weld(name: string, to: BasePart, part: BasePart, at: CFrame): Weld
	local w = Instance.new("Weld")
	w.Name = name
	w.Part0, w.Part1, w.C0 = to, part, at
	w.Parent = part
	return w
end

-- The same place on a model drawn at another scale.
local function scaled(at: CFrame, scale: number): CFrame
	return CFrame.new(at.Position * scale) * at.Rotation
end

-- The joint of the infantry sabre he wears, or nil.
function ArmsKit.hand(model: Model): Motor6D?
	local sabre = model:FindFirstChild("HandSabre")
	return if sabre then sabre:FindFirstChild("Hand Grip") :: Motor6D? else nil
end

--[[
	His infantry sabre in his fist and the musket slung (out), or the sabre in its scabbard and the musket on
	its grip. Returns what is needed to bring the two there smoothly: the sabre's place in his fist as it was
	at the hip, and the sling's weld with its place before and after. Nothing if he is so already.
]]
export type Sling = { weld: Weld, from: CFrame, to: CFrame }
function ArmsKit.draw(model: Model, out: boolean): (CFrame?, Sling?)
	local sabre = model:FindFirstChild("HandSabre")
	if sabre == nil or not sabre:IsA("BasePart") then
		return nil, nil
	end
	local grip = sabre:FindFirstChild("Hand Grip") :: Motor6D
	local hip = sabre:FindFirstChild("HipWeld") :: Weld
	local gun = model:FindFirstChild("Musket") :: BasePart?
	local gunGrip = model:FindFirstChild("Musket Grip", true) :: Motor6D?
	local torso = model:FindFirstChild("UpperTorso") :: BasePart?
	local sling = gun and gun:FindFirstChild("Sling") :: Weld?
	if not out then
		grip.Enabled, hip.Enabled = false, true
		grip.Transform = CFrame.identity
		if sling then
			sling:Destroy()
		end
		if gunGrip then
			gunGrip.Enabled = true
		end
		return nil, nil
	end
	if grip.Enabled then
		return nil, nil
	end
	local hand = grip.Part0 :: BasePart
	local from = hand.CFrame:ToObjectSpace(sabre.CFrame) * grip.C1 -- (C0 is nothing)
	hip.Enabled, grip.Enabled = false, true
	if gun == nil or gunGrip == nil or torso == nil then
		return from, nil
	end
	local scale = model:GetScale()
	local item = Config.items[gun:GetAttribute("Arm") :: string]
	local middle = if item then item.middle * ArmsKit.gunSize(gun:GetAttribute("Arm") :: string) else Vector3.zero
	local at = CFrame.new(if model:GetAttribute("Knapsack") then SLUNG_PACK else SLUNG) * ACROSS * CFrame.new(middle)
	local was = torso.CFrame:ToObjectSpace(gun.CFrame)
	gunGrip.Enabled = false
	return from, { weld = weld("Sling", torso, gun, was), from = was, to = scaled(at, scale) }
end

-- No infantry sabre on him.
function ArmsKit.unhand(model: Model)
	ArmsKit.draw(model, false)
	for _, name in { "HandSabre", "Scabbard" } do
		local p = model:FindFirstChild(name)
		if p then
			p:Destroy()
		end
	end
end

--[[
	An officer's sword in his fist (Render/NamedMan), on the joint the infantry sabre's clips move; nil takes it
	away. Asked every frame: it is there as soon as its mesh is.
]]
function ArmsKit.sword(model: Model, id: string?)
	local have = model:FindFirstChild("HandSabre")
	if id and have and have:GetAttribute("Arm") == id then
		return
	end
	local hand = model:FindFirstChild("RightHand")
	local sword = if id
			and hand
			and hand:IsA("BasePart")
		then make(id, "HandSabre", nil, ArmsKit.SIZE * model:GetScale(), nil)
		else nil
	if have and (id == nil or sword) then
		have:Destroy()
	end
	if id and sword then
		local grip = Instance.new("Motor6D")
		grip.Name = "Hand Grip"
		grip.Part0, grip.Part1 = hand :: BasePart, sword
		grip.C1 = CFrame.new(-Config.items[id].middle * ArmsKit.SIZE * model:GetScale())
		grip.Parent = sword
		sword.Parent = model
	end
end

-- An infantry sabre in its scabbard at his hip. True once it is there; nil: no mesh, he fights with the
-- issue bayonet; false: on its way.
local function hang(model: Model, id: string, finish: string?): boolean?
	local case = SCABBARD[id]
	local hip = model:FindFirstChild("LowerTorso")
	local hand = model:FindFirstChild("RightHand")
	if case == nil or not (hip and hip:IsA("BasePart") and hand and hand:IsA("BasePart")) then
		return nil
	end
	if
		already(model:FindFirstChild("HandSabre"), id, finish)
		and already(model:FindFirstChild("Scabbard"), case, finish)
	then
		ArmsKit.draw(model, false)
		return true
	end
	ArmsKit.unhand(model)
	local scale = model:GetScale()
	local ready, readyCase = template(id), template(case)
	if ready == nil or readyCase == nil then
		return if coming(id) or coming(case) then false else nil
	end
	for name, which in { HandSabre = id, Scabbard = case } :: { [string]: string } do
		local p = make(which, name, finish, ArmsKit.SIZE * scale, nil) :: MeshPart
		local middle = Config.items[which].middle * ArmsKit.SIZE
		weld("HipWeld", hip, p, scaled(HIP * CFrame.new(middle), scale))
		if name == "HandSabre" then
			local grip = Instance.new("Motor6D")
			grip.Name = "Hand Grip"
			grip.Enabled = false
			grip.Part0, grip.Part1 = hand, p
			grip.C1 = CFrame.new(-middle * scale)
			grip.Parent = p
		end
		p.Parent = model
	end
	return true
end

--[[
	The musket and its bayonet, on the "Musket Grip" joint. oldGrip is the joint's C1 on the old musket (at
	scale 1). Returns the frame that turns a place on the old musket into the same place on this one, for the
	ramrod, or nil while the old one is still carried.
]]
function ArmsKit.musket(model: Model, grip: Motor6D, oldGrip: CFrame, carried: Carried, done: (CFrame) -> ())
	local id = carried.musket or "wpn_musket_line"
	local blade = carried.blade or "side_bayonet"
	local item = Config.items[id]
	if item == nil then
		return
	end
	waiting[model] = nil
	ArmsKit.draw(model, false) -- the musket on its grip while it is changed
	local scale, size = model:GetScale(), ArmsKit.gunSize(id)
	-- Our mesh's middle, seen from the grip in the old musket's own axes.
	local place = CFrame.new(BARREL + (item.middle - Vector3.new(0, BARREL_UP, 0)) * size)
	local old = model:FindFirstChild("Musket") :: BasePart?
	if not already(old, id, carried.finish) then
		local gun = make(id, "Musket", carried.finish, size * scale, old)
		if gun == nil then
			if coming(id) then
				waiting[model] = function()
					ArmsKit.musket(model, grip, oldGrip, carried, done)
				end
			end
			return
		end
		local rod = model:FindFirstChild("Ramrod")
		local rodWeld = rod and rod:FindFirstChild("RamrodWeld")
		grip.Part1 = gun
		local inverse = place:Inverse()
		grip.C1 = CFrame.new(inverse.Position * scale) * inverse.Rotation
		gun.Parent = model
		if rodWeld and rodWeld:IsA("Weld") then
			rodWeld.Part0 = gun
		end
		for _, name in { "MusketMetal", "Bayonet" } do
			local p = model:FindFirstChild(name)
			if p then
				p:Destroy()
			end
		end
		if old then
			old:Destroy()
		end
		done(inverse * oldGrip:Inverse())
	end
	local gun = model:FindFirstChild("Musket") :: BasePart?
	local fixed = model:FindFirstChild("Bayonet")
	local stats = WeaponStats.get(id)
	-- An infantry sabre hangs at his hip, and nothing goes on the muzzle.
	local bladeStats = WeaponStats.get(blade)
	if bladeStats and bladeStats.hand then
		local worn = hang(model, blade, carried.finish)
		if worn ~= nil then
			if fixed then
				fixed:Destroy()
			end
			if not worn then
				waiting[model] = function()
					ArmsKit.musket(model, grip, oldGrip, carried, done)
				end
			end
			return
		end
		blade = "side_bayonet"
	else
		ArmsKit.unhand(model)
	end
	if gun and stats and stats.bayonet == false then
		if fixed then
			fixed:Destroy() -- this gun takes none (a fowler, most rifles)
		end
		return
	end
	if gun and not already(fixed, blade, carried.finish) then
		local b = make(blade, "Bayonet", carried.finish, size * scale, gun)
		if fixed and (b or fixed:GetAttribute("Arm") ~= nil) then
			fixed:Destroy()
		end
		if b then
			local side = ON_SIDE[blade] or SOCKET
			local at = Vector3.new(0, 0, -item.tip) + side + Config.items[blade].middle - item.middle
			local fix = Instance.new("Weld")
			fix.Part0, fix.Part1 = gun, b
			fix.C0 = CFrame.new(at * size * scale)
			fix.Parent = b
			b.Parent = model
		elseif coming(blade) then
			waiting[model] = function()
				ArmsKit.musket(model, grip, oldGrip, carried, done)
			end
		end
	end
end

-- His pistol on his thigh (what he picked, if anything), once its mesh is there.
local function holster(model: Model, carried: Carried)
	local worn = model:FindFirstChild("BeltPistol")
	local id = carried.pistol
	local item = if id then Config.items[id] else nil
	local scale = model:GetScale()
	local at = if item then THIGH * CFrame.new(item.middle * PISTOL) else CFrame.identity
	if model:GetAttribute("LongCoat") then
		at += OVER_COAT
	end
	local place = CFrame.new(at.Position * scale) * at.Rotation
	if id and already(worn, id, carried.finish) then
		local fix = (worn :: Instance):FindFirstChildOfClass("Weld")
		if fix then
			fix.C0 = place
		end
		return
	end
	if worn then
		worn:Destroy()
	end
	local leg = model:FindFirstChild("RightUpperLeg")
	if id == nil or item == nil or leg == nil or not leg:IsA("BasePart") then
		return
	end
	local pistol = make(id, "BeltPistol", carried.finish, PISTOL * scale, nil)
	if pistol then
		local fix = Instance.new("Weld")
		fix.Part0, fix.Part1 = leg, pistol
		fix.C0 = place
		fix.Parent = pistol
		pistol.Parent = model
	elseif coming(id) and waiting[model] == nil then
		waiting[model] = function()
			holster(model, carried)
		end
	end
end

-- A rider's sword or lance on his "Sabre Grip" joint, its point along -Z, edge down, as the mounted clips expect,
-- and his pistol on his thigh.
function ArmsKit.sabre(model: Model, grip: Motor6D, carried: Carried)
	local id = carried.blade or "side_sabre"
	local item = Config.items[id]
	if item == nil then
		return
	end
	waiting[model] = nil
	if already(model:FindFirstChild("Sabre"), id, carried.finish) then
		holster(model, carried)
		return
	end
	local sword = make(id, "Sabre", carried.finish, ArmsKit.SIZE * model:GetScale(), nil)
	if sword == nil then
		if coming(id) then
			waiting[model] = function()
				ArmsKit.sabre(model, grip, carried)
			end
		end
		return
	end
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") and string.sub(p.Name, 1, 5) == "Sabre" then
			sword.Transparency = if p.Name == "SabreGrip" then sword.Transparency else p.Transparency
			p:Destroy()
		end
	end
	grip.Part1 = sword
	grip.C0 = CFrame.identity
	grip.C1 = CFrame.new(-item.middle * ArmsKit.SIZE * model:GetScale())
	sword.Parent = model
	holster(model, carried)
end

-- A pistol on the "Pistol Grip" joint, muzzle along -Z, as the pistol clips expect. False until its mesh is there.
function ArmsKit.pistol(model: Model, grip: Motor6D, id: string, finish: string?): boolean
	local item = Config.items[id]
	if item == nil then
		return false
	end
	local held = model:FindFirstChild("Pistol")
	if already(held, id, finish) then
		return true
	end
	local pistol = make(id, "Pistol", finish, PISTOL * model:GetScale(), nil)
	if pistol == nil then
		return false
	end
	if held then
		held:Destroy()
	end
	grip.Part1 = pistol
	grip.C0 = CFrame.identity
	grip.C1 = CFrame.new(-(item.middle * PISTOL + IN_FIST) * model:GetScale())
	pistol.Parent = model
	return true
end

return ArmsKit
