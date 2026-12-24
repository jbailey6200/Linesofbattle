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
	coats = table.freeze({
		["line-infantry"] = { shirt = 89535251456650, pants = 130186364008498 }, -- lapelled
		["closed-single"] = { shirt = 123977972232350, pants = 111636176327549 },
		["closed-double"] = { shirt = 84758683495430, pants = 132745369431077 },
		greatcoat = { shirt = 135579210674093, pants = 77025204544618 },
	}),
})
