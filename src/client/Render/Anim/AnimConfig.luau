--!strict
--[[
	AnimConfig (round 3): the soldier clips (KeyClips: aim, fire, reload) in the game. Every tweakable
	number is here; ENABLED = false brings back the old Poses everywhere.
]]

local AnimConfig = {
	ENABLED = true,
	-- Studs from the camera: men nearer play the clips, further out the old poses. 120 is how far men
	-- are posed at all (SoldierRenderer NEAR), so the hold doesn't change part way out (Dec 22: at 90
	-- the stiff-armed old poses took over, a visible pop).
	NEAR = 120,
	BLEND = 0.2, -- seconds to blend from one clip (or the old pose) into the next
	OFFSET = 0.05, -- each man's reload runs this share of the reload early or late, at most (not one robot)
	AIM_SECONDS = 0.7, -- port to aim, as the aim clip is made
}

return AnimConfig
