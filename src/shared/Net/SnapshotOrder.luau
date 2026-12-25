--!strict
--[[
	SnapshotOrder: which snapshots a client may use, and what a keyframe may say about who is alive.
	Snapshots travel unreliably, so one can arrive after a newer one, or after the (reliable) record of a
	death that it doesn't know of yet. Pure Luau: SnapshotController and the Lune specs use the same code.
]]

local SnapshotOrder = {}

local WRAP = 65536 -- ticks travel as a u16

-- Is tick `a` later than tick `b`?
function SnapshotOrder.newer(a: number, b: number): boolean
	local ahead = (a - b) % WRAP
	return ahead > 0 and ahead < WRAP / 2
end

--[[
	A keyframe's alive mask of one regiment at `tick`, less the men whose deaths came later than it
	(diedAt: slot -> the tick of his last Death record). Forgets the deaths the keyframe already knows of.
]]
function SnapshotOrder.mask(mask: { boolean }, tick: number, diedAt: { [number]: number }): { boolean }
	local out = table.clone(mask)
	for slot, at in diedAt do
		if SnapshotOrder.newer(at, tick) then
			out[slot] = false
		else
			diedAt[slot] = nil
		end
	end
	return out
end

return SnapshotOrder
