--!strict
--[[
	SceneLight: a campaign battle's own light and weather (Config/SceneCasts `light`), going slowly from one to
	another as the battle goes on. Each client changes only its own Lighting. After it the field's own light is
	put back as CampController had it.
	Values are Lighting's, Atmosphere's and Clouds' own.
]]

local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local SceneLight = {}

export type Light = { [string]: any }

-- top, outdoor, ambient, color, decay: 0 to 255.
SceneLight.LIGHTS = {
	-- The sun just up over the river's end, gold in the mist.
	dawn = {
		clock = 6.75,
		bright = 2.4,
		ambient = { 74, 70, 82 },
		outdoor = { 138, 128, 136 },
		top = { 255, 198, 140 },
		density = 0.4,
		haze = 2.6,
		glare = 0.6,
		color = { 224, 200, 178 },
		decay = { 214, 150, 104 },
		clouds = 0.55,
	},
	morning = {
		clock = 9,
		bright = 2.5,
		ambient = { 78, 80, 86 },
		outdoor = { 142, 142, 146 },
		top = { 255, 232, 204 },
		density = 0.33,
		haze = 1.8,
		glare = 0.25,
		color = { 206, 208, 210 },
		decay = { 168, 150, 136 },
		clouds = 0.6,
	},
	-- Late in the woods: the last of the light, red in the trees.
	evening = {
		clock = 17.35,
		bright = 2.2,
		ambient = { 78, 66, 70 },
		outdoor = { 140, 118, 118 },
		top = { 255, 172, 112 },
		density = 0.38,
		haze = 2.4,
		glare = 0.5,
		color = { 214, 172, 148 },
		decay = { 196, 112, 78 },
		clouds = 0.62,
	},
	dusk = {
		clock = 18.05,
		bright = 1.4,
		ambient = { 58, 58, 80 },
		outdoor = { 92, 90, 116 },
		top = { 236, 150, 120 },
		density = 0.42,
		haze = 2.6,
		glare = 0.2,
		color = { 128, 118, 142 },
		decay = { 142, 88, 88 },
		clouds = 0.75,
	},
} :: { [string]: Light }

-- Between two of them (names), u from 0 to 1.
function SceneLight.between(from: string, to: string, u: number): Light
	local a, b = SceneLight.LIGHTS[from], SceneLight.LIGHTS[to]
	local out = {}
	for k, v in a do
		if type(v) == "table" then
			out[k] = {
				v[1] + (b[k][1] - v[1]) * u,
				v[2] + (b[k][2] - v[2]) * u,
				v[3] + (b[k][3] - v[3]) * u,
			}
		else
			out[k] = v + (b[k] - v) * u
		end
	end
	return out
end

local was: { () -> () }? = nil

local function rgb(c: { number }): Color3
	return Color3.fromRGB(math.round(c[1]), math.round(c[2]), math.round(c[3]))
end

function SceneLight.put(l: Light)
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	local clouds = Workspace.Terrain:FindFirstChildOfClass("Clouds")
	local wanted: { { any } } = {
		{ Lighting, "ClockTime", l.clock },
		{ Lighting, "Brightness", l.bright },
		{ Lighting, "Ambient", rgb(l.ambient) },
		{ Lighting, "OutdoorAmbient", rgb(l.outdoor) },
		{ Lighting, "ColorShift_Top", rgb(l.top) },
	}
	if atmosphere then
		table.insert(wanted, { atmosphere, "Density", l.density })
		table.insert(wanted, { atmosphere, "Haze", l.haze })
		table.insert(wanted, { atmosphere, "Glare", l.glare })
		table.insert(wanted, { atmosphere, "Color", rgb(l.color) })
		table.insert(wanted, { atmosphere, "Decay", rgb(l.decay) })
	end
	if clouds then
		table.insert(wanted, { clouds, "Cover", l.clouds })
	end
	local first = was == nil
	local undo: { () -> () } = {}
	for _, w in wanted do
		local on, name = w[1], w[2]
		if first then
			local before = on[name]
			table.insert(undo, function()
				on[name] = before
			end)
		end
		on[name] = w[3]
	end
	if first then
		was = undo
	end
end

function SceneLight.off()
	for _, f in was or {} do
		f()
	end
	was = nil
end

return SceneLight
