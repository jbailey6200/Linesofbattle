--!strict
--[[
	Experience (docs/lobby-panels.md "Experience"): what a star costs. A battle gives about 200 (Economy.PAY: mostly
	for kills), so all 20 stars take about 46 battles with one unit type, the first of them only one. What a star does in
	battle is Config/StatTiers.
]]

return table.freeze({
	-- Star n (1..20) costs firstStar x growth ^ (n - 1): early stars come fast and each later one takes longer
	-- (Jeremy, Dec 24: "logarithmic, basically"). 10,250 or so for all of them.
	firstStar = 100,
	growth = 1.15,

	-- A regiment's name by the stars it has earned: the last one reached.
	titles = table.freeze({
		table.freeze({ stars = 0, name = "Raw" }),
		table.freeze({ stars = 4, name = "Trained" }),
		table.freeze({ stars = 9, name = "Seasoned" }),
		table.freeze({ stars = 14, name = "Veteran" }),
		table.freeze({ stars = 20, name = "Elite" }),
	}),
})
