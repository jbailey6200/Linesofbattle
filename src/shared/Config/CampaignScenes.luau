--!strict
--[[
	CampaignScenes: a campaign battle's spoken lines and its scenes (docs/campaigns.md, "Scenes and
	voices"). Pure config; the script for people is the Claude Doc "The Crossings: script and scenes".

	lines    id -> who says it, the words (the subtitle), how long it takes, and its clip:
	           clip = "rbxassetid://<number>"; none yet: the subtitle alone
	opening  shots before the fight; the battle waits until a shot with `go` begins, or he skips
	won, lost  shots before the result card; lost by reason (Scenario.outcome), `other` for the rest
	battle   moment (Campaign/Moments) -> line

	A shot goes from one view to another in `seconds`: from, to = where the camera is; at, toAt = what it
	looks at. x and z are the map's, or studs from `of` ("regiment": his; "place": the one that fell);
	the second number is studs above the ground there. wait: seconds before the line is spoken.
	The player is "Lieutenant" in The Crossings (Jeremy, Dec 25), so nobody else is one;
	"Captain" in The Rearguard, with two regiments to command.
]]

local People = require("./People")

export type Line = { who: string, words: string, seconds: number, clip: string? }
export type Spot = { number } -- x, studs up, z
export type Shot = {
	line: string,
	seconds: number,
	from: Spot,
	at: Spot,
	to: Spot,
	toAt: Spot,
	of: string?,
	wait: number?,
	go: boolean?,
}
export type Scenes = {
	lines: { [string]: Line },
	opening: { Shot },
	won: { Shot },
	lost: { [string]: { Shot } },
	battle: { [string]: string },
}

local WHO = People.LIST
local HALE, PIKE, WARD = WHO.hale.name, WHO.pike.name, WHO.ward.name
local WARD2 = WHO.ward2.name -- one battle later

local function line(who: string, words: string, seconds: number, clip: string?): Line
	return { who = who, words = words, seconds = seconds, clip = clip }
end

-- The ending for a crossing kept too long, or his regiment when there is nobody left.
local function lost(of: string, first: string, long: number, last: number): { Shot }
	return {
		{
			line = first,
			of = of,
			wait = 1.5,
			seconds = long,
			from = { 30, 26, -70 },
			at = { 0, 3, 0 },
			to = { 24, 28, -76 },
			toAt = { 0, 3, 0 },
		},
		{
			line = "lost2",
			of = of,
			seconds = last,
			from = { 24, 28, -76 },
			at = { 0, 3, 0 },
			to = { 10, 44, -96 },
			toAt = { 0, 3, 0 },
		},
	}
end

local bridge: Scenes = {
	lines = {
		open1 = line(
			HALE,
			"Lieutenant, the army is strung out along the south road, wagons, wounded and all. It needs ten more minutes.",
			7.5,
			"rbxassetid://95522148787004"
		),
		open2 = line(
			HALE,
			"There are two ways over this river. You have the stone bridge. Ensign Ward has the broad ford, and not enough men to hold it.",
			8.6,
			"rbxassetid://103264748455903"
		),
		open3 = line(
			HALE,
			"Keep them on the far bank until the wagons are clear. Then come and find us.",
			5.6,
			"rbxassetid://82077293431598"
		),
		open4 = line(PIKE, "Drums on the north road, Lieutenant. Here they come.", 3.4, "rbxassetid://140673899133551"),
		wave2 = line(PIKE, "There's more of them! Both crossings again.", 2.8, "rbxassetid://115940606834070"),
		wave3 = line(
			PIKE,
			"Horse and foot, Lieutenant, and they're all going for the ford! Ward can't stop that alone.",
			5.9,
			"rbxassetid://70411484210159"
		),
		wave4 = line(
			PIKE,
			"That's everything they have left. Both crossings, all at once!",
			3.9,
			"rbxassetid://79277011448412"
		),
		fellBridge = line(
			PIKE,
			"They've got the bridge! We take it back now, or not at all.",
			3.6,
			"rbxassetid://123337967899020"
		),
		fellFord = line(
			WARD,
			"The ford's gone, Lieutenant! I need your regiment here, quickly!",
			4.2,
			"rbxassetid://108400100186782"
		),
		retaken = line(PIKE, "It's ours again. Get them back in line.", 2.7, "rbxassetid://86410338350580"),
		worn = line(
			PIKE,
			"There's not many of us left, Lieutenant. There are fresh men at the hamlet.",
			4.4,
			"rbxassetid://127181545846026"
		),
		filled = line(PIKE, "New men. They'll do.", 1.6, "rbxassetid://83605295659214"),
		twoMinutes = line(PIKE, "The last wagons are moving. Two more minutes.", 3.0, "rbxassetid://102703202337391"),
		won1 = line(
			HALE,
			"The wagons are clear, every last one. I wasn't sure you could do it, Lieutenant.",
			5.3,
			"rbxassetid://86008571058734"
		),
		won2 = line(PIKE, "They'll be back by dark. We'd best be gone.", 2.8, "rbxassetid://99231723674786"),
		lostReserve = line(
			PIKE,
			"There's nobody left to send, Lieutenant. We have to go.",
			3.7,
			"rbxassetid://83936459746243"
		),
		lostCrossing = line(
			PIKE,
			"They're over the river. We can't hold them now.",
			2.9,
			"rbxassetid://128358279904311"
		),
		lost2 = line(
			HALE,
			"They're in among the wagons. Get your men out, Lieutenant, and save what you can.",
			5.7,
			"rbxassetid://90976675069367"
		),
	},
	opening = {
		-- High over the south road and the hamlet.
		{
			line = "open1",
			wait = 0.6,
			seconds = 8.6,
			from = { 60, 70, -480 },
			at = { 0, 0, -330 },
			to = { 25, 52, -400 },
			toAt = { 0, 5, -245 },
		},
		-- Along the river, from the stone bridge to the broad ford.
		{
			line = "open2",
			seconds = 9.4,
			from = { -290, 34, -14 },
			at = { -190, 4, 0 },
			to = { 60, 38, -18 },
			toAt = { 190, 2, 0 },
		},
		-- Behind his regiment, over the bridge.
		{
			line = "open3",
			seconds = 6.2,
			from = { -176, 18, -108 },
			at = { -190, 5, 20 },
			to = { -184, 15, -90 },
			toAt = { -190, 6, 60 },
		},
		-- The enemy sets out.
		{
			line = "open4",
			go = true,
			seconds = 4.2,
			from = { -172, 10, 252 },
			at = { -200, 5, 326 },
			to = { -178, 14, 226 },
			toAt = { -200, 5, 306 },
		},
	},
	won = {
		{
			line = "won1",
			of = "regiment",
			wait = 1.5,
			seconds = 7.4,
			from = { 22, 10, 40 },
			at = { 0, 3, 0 },
			to = { 16, 24, 52 },
			toAt = { 0, 3, -20 },
		},
		{
			line = "won2",
			of = "regiment",
			seconds = 3.6,
			from = { 16, 24, 52 },
			at = { 0, 3, -20 },
			to = { 10, 40, 62 },
			toAt = { 0, 3, -60 },
		},
	},
	lost = {
		fallen = lost("place", "lostCrossing", 5.8, 6.4),
		crossings = lost("regiment", "lostCrossing", 5.8, 6.4),
		reserve = lost("regiment", "lostReserve", 5.8, 6.4),
	},
	battle = {
		wave2 = "wave2",
		wave3 = "wave3",
		wave4 = "wave4",
		["fell Stone bridge"] = "fellBridge",
		["fell Broad ford"] = "fellFord",
		retaken = "retaken",
		worn = "worn",
		filled = "filled",
		twoMinutes = "twoMinutes",
	},
}

local rearguard: Scenes = {
	lines = {
		open1 = line(
			HALE,
			"You held that river, so I'm giving you a second regiment, and a captain's rank to go with it.",
			6.3
		),
		open2 = line(
			HALE,
			"The army is strung out behind these woods. Keep the enemy off the crossroads and the sawmill for four minutes.",
			7.4
		),
		open3 = line(
			WARD2,
			"I'm at the sawmill with your second regiment, Captain. They've made me a lieutenant.",
			4.7
		),
		open4 = line(
			HALE,
			"When the four minutes are up, leave the woods and hold the lodge. Don't let them past it.",
			5.7
		),
		open5 = line(PIKE, "Here they come, straight down the road.", 2.5),
		wave2 = line(PIKE, "Two more regiments, Captain. One for us, and one for the sawmill.", 4.3),
		wave3 = line(WARD2, "Two regiments are going past us, Captain, straight for the lodge!", 4.2),
		wave4 = line(PIKE, "One more, coming down the middle. That's the last of them.", 3.4),
		fallBack = line(PIKE, "That's four minutes. Everyone back to the lodge!", 3.0),
		fellCrossroads = line(PIKE, "We've lost the crossroads! We need it back, quickly.", 3.0),
		fellSawmill = line(WARD2, "They've taken the sawmill! Send help if you can, Captain.", 3.8),
		fellLodge = line(PIKE, "They're in the lodge! Throw them out!", 2.3),
		retaken = line(PIKE, "Good. It's ours again.", 1.8),
		worn = line(PIKE, "We're down to a handful, Captain. There are fresh men behind the lodge.", 4.3),
		filled = line(PIKE, "New faces. That's better.", 2.0),
		twoMinutes = line(PIKE, "Two more minutes, Captain. The road behind us is nearly clear.", 4.2),
		won1 = line(HALE, "That's the army out of the woods, Captain, and your two regiments with it.", 4.9),
		won2 = line(WARD2, "There's a village ahead with good stone walls. I'd like to be behind them.", 4.5),
		lostReserve = line(PIKE, "There's no one left to call up, Captain. It's over.", 3.3),
		lostPlace = line(WARD2, "We can't shift them, Captain. There are too many.", 3.2),
		lost2 = line(HALE, "They have the road, and half the army is still on it. Get clear while you can.", 5.3),
	},
	opening = {
		-- His own regiment, at the crossroads.
		{
			line = "open1",
			wait = 0.6,
			seconds = 7.6,
			from = { 30, 15, -92 },
			at = { 0, 4, -20 },
			to = { 18, 12, -74 },
			toAt = { 0, 4, -14 },
		},
		-- Over the crossroads, up the lane the enemy will come by.
		{
			line = "open2",
			seconds = 8.1,
			from = { 14, 52, -84 },
			at = { 0, 2, 0 },
			to = { 8, 40, -52 },
			toAt = { 0, 3, 50 },
		},
		-- The second regiment, at the sawmill.
		{
			line = "open3",
			seconds = 5.4,
			from = { -300, 16, -88 },
			at = { -330, 4, -28 },
			to = { -312, 13, -76 },
			toAt = { -330, 4, -22 },
		},
		-- The lodge.
		{
			line = "open4",
			seconds = 6.4,
			from = { 46, 38, -212 },
			at = { 0, 4, -290 },
			to = { 20, 30, -204 },
			toAt = { 0, 4, -300 },
		},
		-- The enemy sets out.
		{
			line = "open5",
			go = true,
			seconds = 3.2,
			from = { 24, 11, 314 },
			at = { 0, 5, 384 },
			to = { 16, 14, 288 },
			toAt = { 0, 5, 362 },
		},
	},
	won = {
		{
			line = "won1",
			of = "regiment",
			wait = 1.5,
			seconds = 7.1,
			from = { 22, 10, 40 },
			at = { 0, 3, 0 },
			to = { 16, 24, 52 },
			toAt = { 0, 3, -20 },
		},
		{
			line = "won2",
			of = "regiment",
			seconds = 5.2,
			from = { 16, 24, 52 },
			at = { 0, 3, -20 },
			to = { 10, 40, 62 },
			toAt = { 0, 3, -60 },
		},
	},
	lost = {
		fallen = lost("place", "lostPlace", 5.3, 6.0),
		crossings = lost("regiment", "lostPlace", 5.3, 6.0),
		reserve = lost("regiment", "lostReserve", 5.4, 6.0),
	},
	battle = {
		wave2 = "wave2",
		wave3 = "wave3",
		wave4 = "wave4",
		stage2 = "fallBack",
		["fell Crossroads"] = "fellCrossroads",
		["fell Sawmill"] = "fellSawmill",
		["fell South lodge"] = "fellLodge",
		retaken = "retaken",
		worn = "worn",
		filled = "filled",
		["twoMinutes stage2"] = "twoMinutes",
	},
}

local CampaignScenes = {}

-- By "campaign/battle".
CampaignScenes.LIST = { ["valley_road/bridge"] = bridge, ["valley_road/rearguard"] = rearguard } :: { [string]: Scenes }

function CampaignScenes.get(key: any): Scenes?
	return if type(key) == "string" then CampaignScenes.LIST[key] else nil
end

function CampaignScenes.key(campaign: string, battle: string): string
	return `{campaign}/{battle}`
end

-- The shots before a battle's result card; none after he left it himself.
function CampaignScenes.ending(key: any, won: boolean, reason: string): { Shot }
	local s = CampaignScenes.get(key)
	if s == nil or reason == "left" then
		return {}
	end
	return if won then s.won else s.lost[reason] or {}
end

function CampaignScenes.seconds(shots: { Shot }): number
	local n = 0
	for _, shot in shots do
		n += shot.seconds
	end
	return n
end

return CampaignScenes
