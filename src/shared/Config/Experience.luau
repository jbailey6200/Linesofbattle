--!strict
--[[
	Experience (docs/lobby-panels.md "Experience"): what a regiment earns in battle and what a star costs.
	First guesses, to be tuned. A battle gives about 200 experience, so all 24 stars take about 60
	battles with one unit type. What a star does in battle is Config/StatTiers, and `men` for Size.
]]

return table.freeze({
	-- Earned at the end of a battle by the regiment type the player commanded.
	finish = 100, -- scaled by the share of the battle he commanded
	perKill = 1,
	killCap = 100,
	win = 50,

	-- Star n (1..24) costs firstStar + (n - 1) * stepStar.
	firstStar = 100,
	stepStar = 35,

	-- Men in the regiment by its Size stars (Jeremy Dec 23: stars make a regiment bigger). Two new
	-- 40-man lines apart by numbers alone (tools/tiertest men): 42 men win 59%, 44 71%, 46 79%,
	-- 48 85%, 60 99%. All five other skills at 5 stars win 79%, so size stays at 48.
	men = table.freeze({
		Line = table.freeze({ 40, 42, 44, 46, 48 }),
		Light = table.freeze({ 40, 42, 44, 46, 48 }),
		Cavalry = table.freeze({ 30, 32, 33, 35, 36 }), -- the same shares; not measured
	}),

	-- A regiment's name by the stars it has earned: the last one reached.
	titles = table.freeze({
		table.freeze({ stars = 0, name = "Raw" }),
		table.freeze({ stars = 5, name = "Trained" }),
		table.freeze({ stars = 10, name = "Seasoned" }),
		table.freeze({ stars = 17, name = "Veteran" }),
		table.freeze({ stars = 24, name = "Elite" }),
	}),
})
