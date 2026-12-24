--!strict
--[[
	TakeAndHold: every number of the Take and Hold mode (Jeremy Dec 22). Nothing secret: clients may
	read it for the HUD. The rules themselves are Sim/Objectives.

	Jeremy's: worth, only the difference scores, raise and lower times, contested nodes stand still,
	matches of about 15 minutes, 250 points and 25:00 (Dec 22). Not confirmed yet: tickSeconds,
	respawnClear. From the plan (7.6, 7B.17): radius, rates,
	maxCounting, minStrength. Ours: driftSeconds, roster.
]]

local TakeAndHold = {
	-- 3.8 (Dec 24): the camp's bots now run, clash and charge, and at 3.5 their matches averaged 13:45 (24
	-- matches, tools/camptest).
	tickSeconds = 3.8, -- points are counted this often (was 5; with the human walk matches ran 20 min. 48 matches Dec 23: 4 s 17:09, 3.5 s 15:36 average, 1 to the clock, wins 24-24)
	pointsToWin = 250, -- Jeremy, Dec 22; bot matches average about 15 minutes (tools/camptest)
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
	minContest = 4, -- men: fewer than this can't contest a node either (Dec 24)

	-- Regiments a side until players bring their own; `light` of the foot are light infantry (Jeremy
	-- Dec 23: "it'll give cav a Job"): the foot that pairs with the horse, so 2 Line, 1 Light, 1 horse.
	roster = { foot = 3, horse = 1, light = 1 },

	respawnSeconds = 20,
	respawnClear = 200, -- studs round a held node with no enemy, for a regiment to come back there

	-- How the computer sides play it (Sim/HoldPlanner). Studs and seconds.
	ai = {
		planSeconds = 1, -- how often it looks (it seldom changes anything)
		brigadeFoot = 2, -- foot regiments in one pair (Jeremy Dec 22: "minimum 2 ai regiments move and act together")
		partnerRange = 150, -- a pair keeps within this of each other
		together = 200, -- regiments this near each other are one body
		threatRange = 200, -- an enemy this near a node threatens it

		-- Choosing an objective (horse on its own; foot pairs go by the pair list, Balance.ai.tree).
		commitSeconds = 40, -- a group keeps its objective at least this long, unless done or lost
		sticky = 0.8, -- ... and then only leaves it for one worth this much more
		behindCommit = 0.5, -- behind on points and banners: this share of commitSeconds ...
		behindSticky = 0.3, -- ... and this much more is enough
		lostShare = 0.35, -- lost: under this share of the enemy's men at it
		quietSeconds = 6, -- no enemy near (or in range) for this long: that is over
		leastGain = 0.05, -- a node worth less than this isn't worth a march
		horseLeast = 0.2,
		travelSeconds = 90, -- a march this long costs as much as one point of worth
		sameNode = 1.5, -- worth taken off a node another group is on
		pathCost = 1, -- ... a node foot would march past enemy foot to reach
		horseAvoids = 3, -- ... with enemy foot at it, for horse
		horseMeets = 0.3, -- ... with as many of the enemy's horse at it, for horse
		taste = 0.6, -- each group likes some nodes a little more than others, up to this much worth
		horseTaste = 0.5,
		withPlayer = 0.6, -- worth added to a node a player's regiment is at or going to
		withRange = 120, -- ... this near it

		-- The line.
		circle = 45, -- one regiment's middle this near the pole
		meetRange = 260, -- enemy foot this near is met in line
		readyWithin = 25, -- a regiment this near its place is in it
		attackRange = 115, -- it goes in to this from the enemy's middle
		closest = 95, -- ... or to this, when it is longer than theirs
		wingRange = 138, -- a regiment farther than this from every enemy steps on
		standRange = 135, -- foot in sight this near: the whole line halts and fires
		leaveRange = 170, -- ... until none is this near
		dressSeconds = 10, -- the line is worked out afresh at most this often
		enemyMoved = 45, -- ... when the enemy has moved this far
		faceDeg = 35, -- ... or is this far round from its front
		faceRange = 450, -- at a node it faces the enemy foot within this
		closeUp = 35, -- in a fight they close a gap this much wider than it should be
		waitAhead = 40, -- a regiment this far ahead of the last one stands and waits
		behind = 25, -- one this far behind the first may run

		-- Players' regiments.
		guestJoins = 150, -- this near a brigade's regiment, he has a place in its line
		guestLeaves = 400, -- ... until he is this far away (his place stays shown while he is behind)
		partnerLets = 700, -- his partner follows him until he is this far off: then he has left the fight
		startWait = 30, -- s: at the start his pair waits for him this long, or until he moves off
		movedOff = 15, -- ... moved off: this far from where he stood, or on the march
		catchFar = 150, -- he is this far from the nearest of his pair: they wait for him ...
		catchSeconds = 20, -- ... this long, and then his partner comes to him
		guestSeconds = 3, -- they dress their line on him this soon after he halts, comes or goes
		guestCircle = 60, -- he stands this near the pole: the line forms on him there

		touchSeconds = 4, -- lines that only brush each other draw apart after this
		drawApart = 50, -- ... this far
		horseStrikes = 0.6, -- horse goes for foot with this share of its men left or fewer
		restSeconds = 12, -- horse drawn apart from the enemy waits this long before it rides on
		coverSeconds = 25, -- horse that joined the foot stays with it at least this long
		horseReach = 420, -- horse paired with foot raises a banner nobody is near within this of its line
		flankOut = 90, -- horse waits this far off an enemy's flank
		coverOut = 90, -- ... or off the end of its own line's last regiment
		coverBack = 120, -- ... this far behind: nearer, it keeps the enemy's foot in square and quiet
	},
}

export type Start = { role: string, x: number, z: number, facing: number }

--[[
	What each regiment of a side is and where it starts, k = 1 .. foot + horse (foot first, light
	infantry the last of the foot; ids are (k - 1) * 2 + side). `starts` is the map's start spots for
	the side (Millfield.STARTS[side]: the middle outwards, left and right in turn). The line
	regiments take the first spots. Light infantry stands off starts[2]'s end of them, one spot left empty
	(Loose is twice as wide as a line), and the horse beyond it, so the light foot is the one nearest
	the horse and pairs with it (HoldPlanner: the odd foot rides with the horse nearest it) and the
	player's regiment (k = 1) is paired with a line regiment as before. With no light infantry every
	regiment takes spot k as before.
]]
function TakeAndHold.lineUp(starts: { any }, foot: number, horse: number, light: number?): { Start }
	local lights = math.clamp(light or 0, 0, foot)
	local lines = foot - lights
	local out: { Start } = {}
	local function at(k: number, role: string, s: any)
		out[k] = { role = role, x = s.x, z = s.z, facing = s.facing }
	end
	if lights == 0 then
		for k = 1, foot + horse do
			at(k, if k > foot then "Cavalry" else "Line", starts[k])
		end
		return out
	end
	for k = 1, lines do
		at(k, "Line", starts[k])
	end
	-- The spots on starts[2]'s side (the map mirrors the two sides): starts[2], then as far again each.
	local first, step = starts[2], starts[2].x - starts[1].x
	local function right(m: number): any
		return { x = first.x + step * (m - 1), z = first.z, facing = first.facing }
	end
	local m = lines // 2 + 2 -- the spot after the lines' last one on that side, one left empty
	for j = 1, lights do
		at(lines + j, "Light", right(m + 2 * (j - 1)))
	end
	for h = 1, horse do
		at(foot + h, "Cavalry", right(m + 2 * (lights - 1) + h))
	end
	return out
end

return table.freeze(TakeAndHold)
