--!strict
--[[
	Client bootstrap (bible 4.3).
	Requires every controller, calls init(controllers) on all of them, then start() on all of them.
	SnapshotController owns the one RenderStepped loop and drives the renderers from it.
]]

local BOOT_ORDER: { string } = {
	"SettingsController",
	"SnapshotController",
	"SoldierFactory",
	"SoldierRenderer",
	"Mounts",
	"FlagController",
	"VfxController",
	"LabelController",
	"CameraController",
	"SpyglassController",
	"InputController",
	"HoldController",
	"HudController",
	"UnitTestController",
	"CampController",
	"CampPeople",
	"ShopController",
	"TutorialController",
	"PlayerListController",
	"CampaignController",
	"BrigadeController",
}

local controllersFolder = script:FindFirstChild("Controllers")
assert(controllersFolder, "Client bootstrap: Controllers folder is missing")

local controllers: { [string]: any } = {}
for _, name in BOOT_ORDER do
	local moduleScript = controllersFolder:FindFirstChild(name)
	assert(moduleScript and moduleScript:IsA("ModuleScript"), `Client bootstrap: missing controller {name}`)
	controllers[name] = (require :: any)(moduleScript)
end

for _, name in BOOT_ORDER do
	controllers[name].init(controllers)
end

for _, name in BOOT_ORDER do
	controllers[name].start()
end
