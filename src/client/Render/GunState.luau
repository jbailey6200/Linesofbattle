--!strict
--[[
	GunState: what each battery on the field is doing, as GunDrill wants it (its State): the phase and when
	it began, each gun's last shot and how long loading takes now. Fed by SnapshotController from the
	snapshots and the shot events. Pure, so Lune tests it.
]]

local GunDrill = require("./Anim/GunDrill")

local GunState = {}

GunState.MORTAR_INTERVAL = 22 -- the same for a mortar (Balance.mortar.interval)
GunState.INTERVAL = 15 -- seconds a full crew takes to load (display copy of Balance.roundShot.interval)

export type Track = {
	phase: GunDrill.Phase,
	since: number, -- when the phase began
	shots: { [number]: number }, -- per gun, when it last fired
}

GunState.byRegiment = {} :: { [number]: Track }

function GunState.reset()
	table.clear(GunState.byRegiment)
end

-- A battery's formation and whether it is changing, from a snapshot. The formation is where it is going.
function GunState.update(id: number, formation: string, changing: boolean, now: number)
	local limbered = formation == "Limbered"
	if not limbered and formation ~= "Unlimbered" then
		GunState.byRegiment[id] = nil
		return
	end
	local phase: GunDrill.Phase = if changing
		then (if limbered then "Limbering" else "Unlimbering")
		else (if limbered then "Limbered" else "Unlimbered")
	local track = GunState.byRegiment[id]
	if track == nil then
		-- (Not changing when first seen: long done.)
		GunState.byRegiment[id] = { phase = phase, since = if changing then now else now - 60, shots = {} }
	elseif track.phase ~= phase then
		local done = (track.phase == "Limbering" and phase == "Limbered")
			or (track.phase == "Unlimbering" and phase == "Unlimbered")
		local back = (track.phase == "Limbering" and phase == "Unlimbering")
			or (track.phase == "Unlimbering" and phase == "Limbering")
		track.phase = phase
		-- Done: the phase's clock runs on from the change's start (the team is still parking then).
		-- Turned back half way: it has as much to undo as it had done.
		if back then
			track.since = now - math.max(0, GunDrill.CHANGE - (now - track.since))
		elseif done then
			track.since += GunDrill.CHANGE
		else
			track.since = now
		end
		if phase ~= "Unlimbered" then
			table.clear(track.shots)
		end
	end
end

function GunState.fired(id: number, gun: number, now: number)
	local track = GunState.byRegiment[id]
	if track then
		track.shots[gun] = now
	end
end

-- GunDrill's state for gun k, which stands `x` along the front (Battery.gunX) and loads at `rate`
-- (Battery.loadRate of the men it has left).
function GunState.of(id: number, k: number, x: number, rate: number, now: number, mortar: boolean?): GunDrill.State?
	local track = GunState.byRegiment[id]
	if track == nil then
		return nil
	end
	local shot = track.shots[k]
	return {
		phase = track.phase,
		t = now - track.since,
		since = if shot then now - shot else nil,
		reload = (if mortar then GunState.MORTAR_INTERVAL else GunState.INTERVAL) / math.max(rate, 0.1),
		side = if x < 0 then 1 else -1, -- (the rules' x runs to the left: BatteryDrill.place)
	}
end

return GunState
