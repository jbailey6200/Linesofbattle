--!strict
--[[
	Experience (docs/lobby-panels.md "Experience"): what a regiment earns in battle and what a star costs.
	First guesses, to be tuned. A battle gives about 200 experience, so all 22 stars take about 51
	battles with one unit type. What a star does in battle is Config/StatTiers, and `men` for Size.
]]

return table.freeze({
	-- Earned at the end of a battle by the regiment type the player commanded.
	finish = 100, -- scaled by the share of the battle he commanded
	perKill = 1,
	killCap = 100,
	win = 50,

	-- Star n (1..22) costs firstStar + (n - 1) * stepStar.
	firstStar = 100,
	stepStar = 35,

	-- Men in the regiment by its Size stars (Jeremy Dec 23). Three stars, the first one given.
	men = table.freeze({
		Line = table.freeze({ 25, 40, 60 }),
		Light = table.freeze({ 10, 20, 30 }),
		Cavalry = table.freeze({ 10, 20, 30 }),
	}),

	-- A regiment's name by the stars it has earned: the last one reached.
	titles = table.freeze({
		table.freeze({ stars = 0, name = "Raw" }),
		table.freeze({ stars = 5, name = "Trained" }),
		table.freeze({ stars = 10, name = "Seasoned" }),
		table.freeze({ stars = 16, name = "Veteran" }),
		table.freeze({ stars = 22, name = "Elite" }),
	}),
})
