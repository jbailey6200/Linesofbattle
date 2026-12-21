--!strict
--[[
	Step-0 performance test, client (bible 8.1, task 0.2).
	Spawns 250 / 500 / 1,000 soldiers as option A, B or C, marches them, fires every 20 s and shows
	fps, 95th-percentile frame time, Stats:GetTotalMemoryUsageMb() and moving BaseParts on screen.
	One RenderStepped loop drives everything (skill performance-optimization.md).

	Everything here is client-only: no remotes, so the numbers are rendering and Lua cost only.
]]

local RunService = game:GetService("RunService")

local Army = require(script.Army)
local FrameStats = require(script.FrameStats)
local Overlay = require(script.Overlay)
local Ragdolls = require(script.Ragdolls)
local Rigs = require(script.Rigs)
local Vfx = require(script.Vfx)

local DEFAULT_OPTION: Rigs.Option = "A"
local DEFAULT_COUNT = 250
local STATS_INTERVAL = 0.5
-- Seconds of frames ignored after a rebuild, so the build hitch is not counted.
local SETTLE_SECONDS = 2

type View = { name: string, position: Vector3, lookAt: Vector3 }
local VIEWS: { View } = {
	{ name = "overview", position = Vector3.new(0, 330, -420), lookAt = Vector3.new(0, 0, -40) },
	{ name = "behind the line", position = Vector3.new(0, 55, -330), lookAt = Vector3.new(0, 5, -60) },
	{ name = "close", position = Vector3.new(40, 14, -170), lookAt = Vector3.new(0, 4, -100) },
	{ name = "flank", position = Vector3.new(560, 70, 0), lookAt = Vector3.new(0, 0, 0) },
}

local option: Rigs.Option = DEFAULT_OPTION
local count = DEFAULT_COUNT
local viewIndex = 1
local settleUntil = 0
local lastResult = "No capture yet. Rec 3m runs a 3-minute capture (Gate 0)."

local camera = workspace.CurrentCamera

local function applyView()
	local view = VIEWS[viewIndex]
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(view.position, view.lookAt)
end

local function refreshButtons()
	Overlay.setActive(option, count, Vfx.enabled, FrameStats.isCapturing(), Ragdolls.enabled)
end

-- Seconds since the test started (sum of frame dts).
local elapsed = 0

local function rebuild()
	Army.build(option, count, elapsed)
	FrameStats.reset()
	settleUntil = elapsed + SETTLE_SECONDS
	refreshButtons()
	print(`[PerfTest] built option {option}, {Army.soldierCount()} soldiers`)
end

Overlay.build({
	onOption = function(newOption: string)
		if FrameStats.isCapturing() then
			return
		end
		option = newOption :: Rigs.Option
		rebuild()
	end,
	onCount = function(newCount: number)
		if FrameStats.isCapturing() then
			return
		end
		count = newCount
		rebuild()
	end,
	onCamera = function()
		viewIndex = viewIndex % #VIEWS + 1
		applyView()
	end,
	onSmoke = function()
		Vfx.enabled = not Vfx.enabled
		refreshButtons()
	end,
	onRagdolls = function()
		Ragdolls.enabled = not Ragdolls.enabled
		refreshButtons()
	end,
	onCapture = function()
		if FrameStats.isCapturing() then
			return
		end
		FrameStats.startCapture()
		refreshButtons()
	end,
})

applyView()
rebuild()

local sinceStats = 0
RunService.RenderStepped:Connect(function(dt: number)
	elapsed += dt
	local now = elapsed
	if now >= settleUntil then
		FrameStats.push(dt)
	end
	-- Keep the camera ours even if something resets it.
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		applyView()
	end
	Army.update(now, camera.CFrame.Position)
	Ragdolls.step(now)

	sinceStats += dt
	if sinceStats < STATS_INTERVAL then
		return
	end
	sinceStats = 0

	local fps, p95 = FrameStats.rolling()
	local soldiers = Army.soldierCount()
	Overlay.setStats(
		string.format(
			"%s | %d soldiers | %.1f fps | p95 %.1f ms | mem %.0f MB\nmoving parts %d (%d per soldier) | view %s | smoke %s | ragdolls %s",
			Army.option(),
			soldiers,
			fps,
			p95,
			FrameStats.memoryMb(),
			Army.movingParts(),
			Rigs.MOVING_PARTS[Army.option()],
			VIEWS[viewIndex].name,
			if Vfx.enabled then "on" else "off",
			if Ragdolls.enabled
				then string.format("%d/%d active, %d so far", Ragdolls.active(), Ragdolls.cap(), Ragdolls.started())
				else "off"
		)
	)

	local result = FrameStats.pollCapture()
	if result then
		lastResult = string.format(
			"3-min capture %s x%d: p95 %.1f ms | avg %.1f fps | peak mem %.0f MB | %s",
			Army.option(),
			soldiers,
			result.p95Ms,
			result.avgFps,
			result.peakMemoryMb,
			if result.p95Ms <= 33 then "PASS (<= 33 ms)" else "FAIL (> 33 ms)"
		)
		print("[PerfTest] " .. lastResult)
		refreshButtons()
	end
	if FrameStats.isCapturing() then
		local left = FrameStats.CAPTURE_SECONDS - FrameStats.captureElapsed()
		Overlay.setCapture(string.format("Recording... %d s left (switching is locked)", math.max(0, math.ceil(left))))
	else
		Overlay.setCapture(lastResult)
	end
end)
