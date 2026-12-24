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
		["bearskin"] = { model = 117320884407926, texture = 86093381381924 },
		["bicorne"] = { model = 122452931423553, texture = 114994730207444 },
		["cuirass"] = { model = 71998088831058, texture = 114145385039753 },
		["double-sash"] = { model = 125448503366902, texture = 81651768436737 },
		["dragoon-helmet"] = { model = 118319767490472, texture = 121047576447339 },
		["field-cap"] = { model = 133929551155541, texture = 135305883559400 },
		["fur-crested-helmet"] = { model = 86428447885360, texture = 128849044096356 },
		["greatcoat"] = { model = 105463459036585, texture = 84759257962277 },
		["grenadier"] = { model = 129547257329321, texture = 86402989286716 },
		["highland-bonnet"] = { model = 91503707579227, texture = 81836563565553 },
		["knapsack"] = { model = 106160744161956, texture = 74525965596382 },
		["round-hat"] = { model = 88092466555338, texture = 109311575580330 },
		["sash"] = { model = 125692738090144, texture = 75430836759842 },
		["shako-scooped"] = { model = 94445737809965, texture = 83403562468431 },
		["shako-straight"] = { model = 135214375773636, texture = 112259876245319 },
		["tricorne"] = { model = 119602927011715, texture = 113694853868687 },
	}),
	coats = table.freeze({
		["line-infantry"] = { shirt = 89535251456650, pants = 130186364008498 }, -- lapelled
		["closed-single"] = { shirt = 123977972232350, pants = 111636176327549 },
		["closed-double"] = { shirt = 84758683495430, pants = 132745369431077 },
		greatcoat = { shirt = 135579210674093, pants = 77025204544618 },
	}),
})
