--!strict
--[[
	Two-client check (M1 task 1.3, "2 clients see the same battle"). Test harness only: it is built into
	tools/netcheck's place, never into the game.

	Run from Studio's command bar (or the MCP), in a place built from tools/netcheck:
	  game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(2, "NetCheck")

	The server records its own battle summary for ticks 400..440, each client reports the summaries of
	the snapshots it decoded in that window, and the test passes when both clients got snapshots and
	every tick a client got matches the server within the 0.05-stud position step.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StudioTestService = game:GetService("StudioTestService")

local ok, args = pcall(function()
	return StudioTestService:GetTestArgs()
end)
if not ok or args ~= "NetCheck" then
	return
end

-- Start the fighting after a 3 s Deploy, as before the match loop existed.
require(game:GetService("ServerScriptService").Server.Services.MatchService).setTimers(3, 15 * 60, 20)

local BattleService = require(game:GetService("ServerScriptService").Server.Services.BattleService)

local FIRST, LAST = 400, 440
local ORIGIN = 1600

local report = Instance.new("RemoteEvent")
report.Name = "NetCheckReport"
report.Parent = ReplicatedStorage

type Summary = { [number]: { x: number, z: number, strength: number } }
local serverTicks: { [number]: Summary } = {}
local clientReports: { [Player]: { [number]: Summary } } = {}

RunService.Heartbeat:Connect(function()
	local state = BattleService.current()
	if state and state.tick >= FIRST and state.tick <= LAST and serverTicks[state.tick] == nil then
		local s: Summary = {}
		for _, r in state.regiments do
			s[r.id] = { x = r.x + ORIGIN, z = r.z + ORIGIN, strength = r.strength }
		end
		serverTicks[state.tick] = s
	end
end)

report.OnServerEvent:Connect(function(player: Player, data: any)
	clientReports[player] = data
end)

-- Wait for both clients, then for their reports (up to 90 s).
local deadline = os.clock() + 90
while os.clock() < deadline do
	local n = 0
	for _ in clientReports do
		n += 1
	end
	if n >= 2 then
		break
	end
	task.wait(0.5)
end

local lines: { string } = {}
local passed = true
local clients = 0
local firstMismatch: string? = nil
for player, ticks in clientReports do
	clients += 1
	local compared, mismatches = 0, 0
	for tickKey, summary in ticks do
		local tick = tonumber(tickKey) :: number
		local truth = serverTicks[tick]
		if truth then
			compared += 1
			for id, r in truth do
				local c = summary[tostring(id)] or summary[id]
				if c == nil or math.abs(c.x - r.x) > 0.05 or math.abs(c.z - r.z) > 0.05 or c.strength ~= r.strength then
					mismatches += 1
					if firstMismatch == nil then
						firstMismatch = if c == nil
							then `tick {tick} regiment {id} missing`
							else string.format(
								"tick %d regiment %d: client %.2f,%.2f,%d server %.2f,%.2f,%d",
								tick,
								id,
								c.x,
								c.z,
								c.strength,
								r.x,
								r.z,
								r.strength
							)
					end
				end
			end
		end
	end
	if compared == 0 or mismatches > 0 then
		passed = false
	end
	table.insert(lines, `{player.Name}: {compared} ticks compared, {mismatches} mismatches`)
end
if firstMismatch then
	table.insert(lines, firstMismatch)
end
if clients < 2 then
	passed = false
	table.insert(lines, `only {clients} client report(s)`)
end
local result = (if passed then "PASS " else "FAIL ") .. table.concat(lines, "; ")
print("[NetCheck] " .. result)
StudioTestService:EndTest(result)
