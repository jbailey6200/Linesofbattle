--!strict
--[[
	UniformAssets: the Roblox ids of the new uniform set (tools/uniforms, flat-uniforms 2c36ca5),
	uploaded private to Jeremy's account with his yes (Dec 24, 6:03 PM card). Every upload goes in
	here at once and is committed, so nothing is ever uploaded twice. model: the item's FBX as a
	Model; texture: its PNG (a SurfaceAppearance ColorMap). Coat pictures: shirt/pants.
]]

return table.freeze({
	items = table.freeze({
		["shako-flared"] = { model = 130317532206505, texture = 79687255174328 },
		["cross-belts"] = { model = 96918061314061, texture = 100551741032422 },
	}),
	coats = table.freeze({}),
})
