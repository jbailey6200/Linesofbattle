--!strict
--[[
	FrameStats (perf test): rolling fps and 95th-percentile frame time, plus a 3-minute capture
	for Gate 0 (bible 13, M0): p95 frame time, average fps and peak client memory over the capture.
]]

local Stats = game:GetService("Stats")

local WINDOW = 300 -- frames in the rolling window
local CAPTURE_SECONDS = 180

local FrameStats = {}

export type Capture = { p95Ms: number, avgFps: number, peakMemoryMb: number, frames: number }

local ring: { number } = table.create(WINDOW, 0)
local ringCount = 0
local ringIndex = 0

local capturing = false
local captureFrames: { number } = {}
local captureElapsed = 0
local capturePeakMemory = 0

local function percentile(values: { number }, count: number, p: number): number
	if count == 0 then
		return 0
	end
	local sorted: { number } = table.create(count, 0)
	for i = 1, count do
		sorted[i] = values[i]
	end
	table.sort(sorted)
	return sorted[math.clamp(math.ceil(count * p), 1, count)]
end

function FrameStats.reset()
	ringCount = 0
	ringIndex = 0
end

-- Call once per frame with the frame's dt in seconds.
function FrameStats.push(dt: number)
	ringIndex = ringIndex % WINDOW + 1
	ring[ringIndex] = dt
	ringCount = math.min(ringCount + 1, WINDOW)
	if capturing then
		table.insert(captureFrames, dt)
		captureElapsed += dt
	end
end

function FrameStats.memoryMb(): number
	return Stats:GetTotalMemoryUsageMb()
end

-- Rolling (fps, p95 ms) over the last WINDOW frames.
function FrameStats.rolling(): (number, number)
	if ringCount == 0 then
		return 0, 0
	end
	local total = 0
	for i = 1, ringCount do
		total += ring[i]
	end
	return ringCount / total, percentile(ring, ringCount, 0.95) * 1000
end

function FrameStats.startCapture()
	capturing = true
	table.clear(captureFrames)
	captureElapsed = 0
	capturePeakMemory = FrameStats.memoryMb()
end

function FrameStats.isCapturing(): boolean
	return capturing
end

function FrameStats.captureElapsed(): number
	return captureElapsed
end

-- Call a few times a second; returns the result once the capture is complete.
function FrameStats.pollCapture(): Capture?
	if not capturing then
		return nil
	end
	capturePeakMemory = math.max(capturePeakMemory, FrameStats.memoryMb())
	if captureElapsed < CAPTURE_SECONDS then
		return nil
	end
	capturing = false
	local count = #captureFrames
	return {
		p95Ms = percentile(captureFrames, count, 0.95) * 1000,
		avgFps = count / captureElapsed,
		peakMemoryMb = capturePeakMemory,
		frames = count,
	}
end

FrameStats.CAPTURE_SECONDS = CAPTURE_SECONDS

return FrameStats
