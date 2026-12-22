--!strict
--[[
	Theme (bible 9.3): fonts, palette and spacing for every screen.
	Touch targets are at least 56 px tall in battle (9.2) and 44 px anywhere; text at least 14 pt.
]]

local Theme = table.freeze({
	Colors = table.freeze({
		Background = Color3.fromRGB(24, 22, 20),
		Surface = Color3.fromRGB(46, 42, 36),
		SurfaceOn = Color3.fromRGB(150, 112, 44), -- armed or toggled on
		Disabled = Color3.fromRGB(70, 66, 60),
		Text = Color3.fromRGB(245, 238, 222),
		TextDim = Color3.fromRGB(170, 162, 148),
		Stroke = Color3.fromRGB(205, 170, 96),
		Ghost = Color3.fromRGB(240, 220, 120),
	}),
	Fonts = table.freeze({
		Title = Enum.Font.GothamBold,
		Body = Enum.Font.GothamMedium,
	}),
	TextSizes = table.freeze({ Title = 22, Body = 16, Small = 14 }),
	Touch = table.freeze({ Battle = 56, Min = 44 }),
	Corner = UDim.new(0, 8),
	Padding = 6,
	DisplayOrder = table.freeze({ Hud = 10, Toast = 50, Modal = 100 }),
	SmallScreen = 600,
	-- The battle HUD's "belt plate" look (docs/ui-concept/SPEC.md).
	Belt = table.freeze({
		Pipeclay = Color3.fromHex("ECE5D3"),
		Brass = Color3.fromHex("CFA24A"),
		DarkBrass = Color3.fromHex("6B4C1A"),
		Lacquer = Color3.fromHex("15171A"),
		Red = Color3.fromHex("97302B"),
		Blue = Color3.fromHex("2B4476"),
		Enamel = Color3.fromHex("1C2433"),
		TitleFont = Enum.Font.Bodoni,
		LabelFont = Enum.Font.Garamond,
		DesignHeight = 900, -- the HUD is laid out for a 900 px tall screen and scaled from there
	}),
})

return Theme
