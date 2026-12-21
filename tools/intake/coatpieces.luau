--!strict
--[[
	Coat pieces (bible 9B, D26): turns one figure of an EddieOff1c1al uniform pack into a coat asset
	the SoldierFactory can weld onto our rigs. Studio command bar (or the MCP), in a local intake
	place built from tools/intake/place.project.json with the packs loaded into
	ServerStorage.IntakeInbox (named pack_<asset id>).

	For each entry in PICKS it finds the first figure (a Model with a Humanoid) whose torso colour
	signature matches and stores every part under each limb (Torso, arms, legs; never the head) in a
	Model named after the limb, with its CFrame relative to that limb. Scripts, sounds, joints and anything over 3.2 studs long (muskets,
	swords, poles) are left behind. The result goes to
	ServerStorage.IntakeOut as <name>, with SourceAssetId, Creator and Licence attributes; then save
	the place and run `lune run tools/intake/extract build/intake.rbxl`.
]]

local ServerStorage = game:GetService("ServerStorage")

type Pick = { pack: number, signature: string, name: string }

local PICKS: { Pick } = {
	{ pack = 11326199539, signature = "Institutional white/Maroon/Really black", name = "coat_swiss_line" },
	{ pack = 12488727148, signature = "Institutional white/Gold/Bronze", name = "coat_austrian_line" },
	{ pack = 11780670985, signature = "Institutional white/Black metallic/Bronze", name = "coat_grenadier" },
}

local LIMBS = { "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg" }
local MAX_PIECE = 3.2 -- longer pieces are kit (muskets, swords, poles), not the coat

local function signature(fig: Model): string
	local torso = fig:FindFirstChild("Torso") :: BasePart?
	local counts: { [string]: number } = {}
	for _, d in fig:GetDescendants() do
		if d:IsA("BasePart") and d.Parent ~= fig and torso and (d.Position - torso.Position).Magnitude < 1.6 then
			counts[d.BrickColor.Name] = (counts[d.BrickColor.Name] or 0) + 1
		end
	end
	local list = {}
	for k, v in counts do
		table.insert(list, { k, v })
	end
	table.sort(list, function(a: any, b: any): boolean
		return a[2] > b[2] or (a[2] == b[2] and a[1] < b[1])
	end)
	local sig = {}
	for i = 1, math.min(3, #list) do
		table.insert(sig, list[i][1])
	end
	return table.concat(sig, "/")
end

-- Every piece under a limb, stored relative to it (the pack's figures are anchored NPCs: their
-- pieces sit under each limb part, with no welds). Long kit is left behind.
local function extract(fig: Model, pick: Pick): (Model, number)
	local out = Instance.new("Model")
	out.Name = pick.name
	out:SetAttribute("SourceAssetId", pick.pack)
	out:SetAttribute("Creator", "EddieOff1c1al")
	out:SetAttribute("Licence", "Creator Store, free")
	local kitDropped = 0
	for _, name in LIMBS do
		local limb = fig:FindFirstChild(name) :: BasePart?
		if limb then
			local holder = Instance.new("Model")
			holder.Name = name
			for _, nb in limb:GetDescendants() do
				if nb:IsA("BasePart") then
					if math.max(nb.Size.X, nb.Size.Y, nb.Size.Z) > MAX_PIECE then
						kitDropped += 1
					else
						local piece = nb:Clone()
						for _, c in piece:GetChildren() do
							local keep = c:IsA("Texture")
								or c:IsA("Decal")
								or c:IsA("SurfaceAppearance")
								or c:IsA("SpecialMesh")
							if not keep then
								c:Destroy()
							end
						end
						piece.CFrame = limb.CFrame:ToObjectSpace(nb.CFrame)
						piece.Anchored = false
						piece.CanCollide = false
						piece.CanTouch = false
						piece.CanQuery = false
						piece.Massless = true
						piece.Parent = holder
					end
				end
			end
			holder.Parent = out
		end
	end
	return out, kitDropped
end

local inbox = ServerStorage:FindFirstChild("IntakeInbox")
local outFolder = ServerStorage:FindFirstChild("IntakeOut")
assert(inbox and outFolder, "needs ServerStorage.IntakeInbox and IntakeOut")
local report = {}
for _, pick in PICKS do
	local pack = inbox:FindFirstChild(`pack_{pick.pack}`)
	local found: Model? = nil
	if pack then
		for _, d in pack:GetDescendants() do
			if d:IsA("Model") and d:FindFirstChildOfClass("Humanoid") and signature(d) == pick.signature then
				found = d
				break
			end
		end
	end
	if found then
		local old = outFolder:FindFirstChild(pick.name)
		if old then
			old:Destroy()
		end
		local coat, dropped = extract(found, pick)
		coat.Parent = outFolder
		local counts = {}
		local total = 0
		for _, limb in coat:GetChildren() do
			table.insert(counts, `{limb.Name} {#limb:GetChildren()}`)
			total += #limb:GetChildren()
		end
		table.insert(report, `{pick.name}: {total} pieces ({table.concat(counts, ", ")}), kit dropped {dropped}`)
	else
		table.insert(report, `{pick.name}: NO FIGURE matching {pick.signature} in pack_{pick.pack}`)
	end
end
return table.concat(report, "\n")
