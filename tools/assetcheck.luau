--!strict
--[[
	assetcheck: asset intake check (bible 8B.1, task 0.6). A Studio COMMAND BAR script, not a game script.

	How to run: open an EMPTY place in Studio (Edit mode, not playing), paste this whole file into
	View > Command Bar and press Enter. Each asset must be in the inventory of the account that is
	logged in to Studio (press "Get" on its Creator Store page first), or LoadAsset fails.

	For every asset in ASSETS it:
	  1. inserts it with InsertService:LoadAsset into Workspace.AssetIntake.<id>_<name>
	  2. lists every Script / LocalScript / ModuleScript, scans its source for require(<number>) and
	     other backdoor markers, then DELETES it
	  3. flags joints that reach outside the asset
	  4. counts parts, MeshParts, sounds and animations, and estimates triangles (EditableMesh where
	     Studio allows it; otherwise "n/a", so use the Creator Store figure in docs/asset-candidates.md)
	  5. checks the attachment its kind needs (hat: HatAttachment, musket: RightGripAttachment,
	     horse: SaddleAttachment and HitchAttachment)
	and prints a PASS / FAIL table. The stripped assets stay in Workspace.AssetIntake to inspect.
	Licence rows (docs/licenses.md) are checked by hand: the command bar cannot read repo files.
]]

local AssetService = game:GetService("AssetService")
local InsertService = game:GetService("InsertService")

type Kind = "horse" | "hat" | "musket" | "weapon" | "coat" | "prop"
type Entry = { id: number, kind: Kind, note: string? }

-- Edit this list for each intake run. Ids and notes: docs/asset-candidates.md.
local ASSETS: { Entry } = {
	{ id = 3381058398, kind = "horse", note = "first pick" },
	{ id = 7915666367, kind = "horse", note = "fallback, under budget" },
	{ id = 4924115616, kind = "horse", note = "far LOD / option C" },
	{ id = 9846597451, kind = "horse" },
	{ id = 8587336685, kind = "musket", note = "ACS kit: meshes only" },
	{ id = 8431554325, kind = "hat", note = "bicorne" },
	{ id = 8277354730, kind = "hat", note = "tricornes" },
	{ id = 11164591248, kind = "hat", note = "shako pack (huge)" },
	{ id = 10949899913, kind = "coat", note = "Shirt/Pants templates" },
}

-- Near-LOD triangle budgets per item (bible 8B.1). nil = no budget for this kind.
local BUDGET: { [Kind]: number? } = { horse = 2500, hat = 300, musket = 400, weapon = 400 }
local REQUIRED: { [Kind]: { string } } = {
	horse = { "SaddleAttachment", "HitchAttachment" },
	hat = { "HatAttachment" },
	musket = { "RightGripAttachment" },
	weapon = { "RightGripAttachment" },
	coat = {},
	prop = {},
}
-- Text that marks a script as dangerous (backdoors, remote code, hidden purchases).
local DANGER: { { pattern: string, label: string } } = {
	{ pattern = "require%s*%(%s*%d+", label = "require(<number>)" },
	{ pattern = "getfenv", label = "getfenv" },
	{ pattern = "setfenv", label = "setfenv" },
	{ pattern = "loadstring", label = "loadstring" },
	{ pattern = "HttpService", label = "HttpService" },
	{ pattern = "PromptPurchase", label = "PromptPurchase" },
	{ pattern = "PromptProductPurchase", label = "PromptProductPurchase" },
	{ pattern = "TeleportService", label = "TeleportService" },
	{ pattern = "\\%d%d%d?\\%d%d%d?\\%d%d%d?", label = "escaped bytes (obfuscation)" },
	{ pattern = string.rep("[%w%+/=]", 200), label = "very long encoded string" },
}
local USE_EDITABLE_MESH = true -- set false if EditableMesh errors slow the run down

type Report = {
	entry: Entry,
	name: string,
	ok: boolean,
	loadError: string?,
	scripts: { string },
	danger: { string },
	outsideJoints: number,
	parts: number,
	meshParts: number,
	sounds: number,
	animations: number,
	keyframes: number,
	tris: number?,
	trisUnknown: number,
	missing: { string },
	fails: { string },
}

local folder = workspace:FindFirstChild("AssetIntake") or Instance.new("Folder")
folder.Name = "AssetIntake"
folder.Parent = workspace

-- Packs reuse the same mesh many times; count each mesh id once. false = unreadable.
local triangleCache: { [string]: number | false } = {}

local function meshTriangles(meshId: string): number?
	if not USE_EDITABLE_MESH or meshId == "" then
		return nil
	end
	local cached = triangleCache[meshId]
	if cached ~= nil then
		return if cached then cached else nil
	end
	local ok, result = pcall(function()
		local editable = AssetService:CreateEditableMeshAsync(Content.fromUri(meshId))
		local count = #editable:GetFaces()
		editable:Destroy()
		return count
	end)
	triangleCache[meshId] = if ok then result :: number else false
	return if ok then result :: number else nil
end

local function check(entry: Entry): Report
	local report: Report = {
		entry = entry,
		name = "?",
		ok = false,
		scripts = {},
		danger = {},
		outsideJoints = 0,
		parts = 0,
		meshParts = 0,
		sounds = 0,
		animations = 0,
		keyframes = 0,
		tris = 0,
		trisUnknown = 0,
		missing = {},
		fails = {},
	}

	local loaded, container = pcall(function()
		return InsertService:LoadAsset(entry.id)
	end)
	if not loaded then
		report.loadError = tostring(container)
		table.insert(report.fails, "load failed (is it in this account's inventory?)")
		return report
	end
	local model = container :: Model
	local first = model:GetChildren()[1]
	report.name = if first then first.Name else model.Name
	model.Name = `{entry.id}_{report.name}`
	model.Parent = folder

	-- 1. Scripts: record, scan, delete.
	for _, inst in model:GetDescendants() do
		if inst:IsA("LuaSourceContainer") then
			table.insert(report.scripts, `{inst.ClassName} {inst:GetFullName()}`)
			local okSource, source = pcall(function()
				return (inst :: any).Source :: string
			end)
			if okSource and type(source) == "string" then
				for _, d in DANGER do
					if string.find(source, d.pattern) then
						table.insert(report.danger, `{d.label} in {inst.Name}`)
					end
				end
			end
		end
	end
	for _, inst in model:GetDescendants() do
		if inst:IsA("LuaSourceContainer") and inst.Parent then
			inst:Destroy()
		end
	end

	-- 2. Everything else.
	local attachments: { [string]: boolean } = {}
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") then
			report.parts += 1
			if inst:IsA("MeshPart") then
				report.meshParts += 1
				local t = meshTriangles(inst.MeshId)
				if t then
					report.tris = (report.tris :: number) + t
				else
					report.trisUnknown += 1
				end
			elseif not inst:FindFirstChildWhichIsA("DataModelMesh") and inst.Transparency < 1 then
				report.tris = (report.tris :: number) + 12
			end
		elseif inst:IsA("SpecialMesh") and inst.MeshType == Enum.MeshType.FileMesh then
			local t = meshTriangles(inst.MeshId)
			if t then
				report.tris = (report.tris :: number) + t
			else
				report.trisUnknown += 1
			end
		elseif inst:IsA("Sound") then
			report.sounds += 1
		elseif inst:IsA("Animation") then
			report.animations += 1
		elseif inst:IsA("KeyframeSequence") then
			report.keyframes += 1
		elseif inst:IsA("Attachment") then
			attachments[inst.Name] = true
		elseif inst:IsA("JointInstance") or inst:IsA("WeldConstraint") then
			local j = inst :: any
			for _, p in { j.Part0, j.Part1 } do
				if p and not p:IsDescendantOf(model) then
					report.outsideJoints += 1
				end
			end
		end
	end

	-- 3. Verdict.
	for _, name in REQUIRED[entry.kind] do
		if not attachments[name] then
			table.insert(report.missing, name)
		end
	end
	if #report.danger > 0 then
		table.insert(report.fails, "dangerous script content (was deleted, but treat the asset as suspect)")
	end
	if report.outsideJoints > 0 then
		table.insert(report.fails, `{report.outsideJoints} joint ends outside the asset`)
	end
	if #report.missing > 0 then
		table.insert(report.fails, "missing " .. table.concat(report.missing, ", ") .. " (add when re-pivoting)")
	end
	local budget = BUDGET[entry.kind]
	if budget and report.trisUnknown == 0 and (report.tris :: number) > budget then
		table.insert(report.fails, `~{report.tris} tris > budget {budget}`)
	end
	report.ok = #report.fails == 0
	return report
end

local reports: { Report } = {}
for _, entry in ASSETS do
	local okRun, result = pcall(check, entry)
	if okRun then
		table.insert(reports, result)
	else
		warn(`[assetcheck] {entry.id} crashed the check: {result}`)
	end
	task.wait() -- let Studio breathe between inserts
end

print(
	"\n[assetcheck] id | kind | name | verdict | scripts removed | parts / meshparts | ~tris | sounds | anims / keyframes"
)
for _, r in reports do
	local tris = if r.trisUnknown > 0 then `{r.tris}+? ({r.trisUnknown} meshes unreadable)` else tostring(r.tris)
	print(
		string.format(
			"%d | %s | %s | %s | %d | %d / %d | %s | %d | %d / %d",
			r.entry.id,
			r.entry.kind,
			r.name,
			if r.ok then "PASS" else "FAIL",
			#r.scripts,
			r.parts,
			r.meshParts,
			tris,
			r.sounds,
			r.animations,
			r.keyframes
		)
	)
	for _, s in r.scripts do
		print("      removed: " .. s)
	end
	for _, d in r.danger do
		warn("      DANGER: " .. d)
	end
	for _, f in r.fails do
		print("      fail: " .. f)
	end
	if r.loadError then
		print("      load error: " .. r.loadError)
	end
end
print("[assetcheck] done. Stripped assets are in Workspace.AssetIntake. Add a docs/licenses.md row for each one used.")
