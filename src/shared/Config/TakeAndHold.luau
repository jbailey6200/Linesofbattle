--!strict
--[[
	TakeAndHold: every number of the Take and Hold mode (Jeremy Dec 22). Nothing secret: clients may
	read it for the HUD. The rules themselves are Sim/Objectives.

	Jeremy's: worth, only the difference scores, raise and lower times, contested nodes stand still,
	matches of about 15 minutes. Proposals he hasn't confirmed: tickSeconds, pointsToWin,
	battleSeconds, respawnClear, respawnSeconds. From the plan (7.6, 7B.17): radius, rates,
	maxCounting, minStrength. Ours: driftSeconds, roster.
]]

local TakeAndHold = {
	tickSeconds = 5, -- points are counted this often
	pointsToWin = 250, -- Jeremy, Dec 22; computer matches average a little under 15 minutes (tools/holdtest)
	battleSeconds = 25 * 60, -- then the side with more points wins

	primaryWorth = 2,
	secondaryWorth = 1,

	radius = 60, -- studs: a regiment is in the node when its centre is
	raiseSeconds = 10, -- one regiment of foot, bottom to top
	lowerSeconds = 10, -- ... an enemy's banner, top to bottom
	driftSeconds = 30, -- a banner left half way: the whole pole's worth, back to how it was
	rates = { Line = 1, Light = 1, Cavalry = 0.5, Artillery = 0 }, -- by role, of one regiment
	maxCounting = 3, -- regiments that add up
	minStrength = 0.25, -- under this share of its men a regiment can't move a banner (it still contests)

	roster = { foot = 3, horse = 1 }, -- regiments a side until players bring their own

	respawnSeconds = 20,
	respawnClear = 200, -- studs round a held node with no enemy, for a regiment to come back there

	-- How the computer sides play it (Sim/HoldPlanner).
	ai = {
		planSeconds = 2,
		threatRange = 200, -- an enemy this near a node threatens it
		standRange = 120, -- foot with an enemy in sight this near stands and fires
		leastGain = 0.05, -- a regiment that adds less than this to a node's worth isn't sent there
		sticky = 0.4, -- how much a regiment prefers the node it is already on its way to
		travelSeconds = 60, -- a march this long costs as much as one point of worth
		horseAvoids = 1.5, -- worth taken off a node with enemy foot at it, for horse
		touchSeconds = 4, -- lines that only brush each other draw apart after this
		drawApart = 50, -- ... this far
		flankOut = 90, -- horse with nothing to take waits this far off an enemy's flank
	},
}

return table.freeze(TakeAndHold)
