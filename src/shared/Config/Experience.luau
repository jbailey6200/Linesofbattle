--!strict
--[[
	Experience (docs/lobby-panels.md "Experience"): what a regiment earns in battle and what a star costs.
	First guesses, to be tuned. A battle gives about 200 experience, so all 20 stars take about 57
	battles with one unit type (the plan's 11B.2 pace). What a star does in battle is Config/StatTiers.
]]

return table.freeze({
	-- Earned at the end of a battle by the regiment type the player commanded.
	finish = 100, -- scaled by the share of the battle he commanded
	perKill = 1,
	killCap = 100,
	win = 50,

	-- Star n (1..20) costs firstStar + (n - 1) * stepStar.
	firstStar = 100,
	stepStar = 50,

	-- A regiment's name by the stars it has earned: the last one reached.
	titles = table.freeze({
		table.freeze({ stars = 0, name = "Raw" }),
		table.freeze({ stars = 4, name = "Trained" }),
		table.freeze({ stars = 9, name = "Seasoned" }),
		table.freeze({ stars = 14, name = "Veteran" }),
		table.freeze({ stars = 20, name = "Elite" }),
	}),
})
