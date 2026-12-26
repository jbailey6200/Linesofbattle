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
	A line may run on over a cut: a shot without one leaves him speaking. title: the chapter's card over the
	picture; order: the order of battle, drawn on parchment (UI/OrderCard). lens, toLens: degrees up and down
	(70 is the game's); steady: no easing in and out; shake: studs it trembles.
	music: a mood of Sound/MusicBank from this shot on ("none": silence); drums: how near the enemy's drums are,
	0 to 1, from here on; sound: a slot of SoundBank, once, at its beginning.
	The player is "Lieutenant" in The Crossings (Jeremy, Dec 25), so nobody else is one;
	"Captain" in The Rearguard, with two regiments to command.
]]

local People = require("./People")

export type Line = { who: string, words: string, seconds: number, clip: string? }
export type Spot = { number } -- x, studs up, z
export type Shot = {
	line: string?,
	seconds: number,
	from: Spot,
	at: Spot,
	to: Spot,
	toAt: Spot,
	of: string?,
	wait: number?,
	go: boolean?,
	lens: number?,
	toLens: number?,
	steady: boolean?,
	shake: number?,
	title: { chapter: string, name: string }?,
	order: boolean?,
	music: string?,
	drums: number?,
	sound: string?,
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
		-- 0:00 The river at first light, into the sun; birds go up from the reeds.
		{
			title = { chapter = "Chapter One", name = "The Crossings" },
			music = "dawn",
			steady = true,
			seconds = 6,
			from = { -300, 14, 6 },
			at = { -190, 3, 2 },
			to = { -262, 10, 4 },
			toAt = { -150, 14, 2 },
			lens = 48,
		},
		-- 0:06 Low beside the army's column, as it passes.
		{
			line = "open1",
			wait = 0.7,
			steady = true,
			seconds = 4.6,
			from = { 13, 5.2, -347 },
			at = { -2, 4.5, -300 },
			to = { 12.5, 5.4, -343 },
			toAt = { -2, 4.5, -297 },
			lens = 52,
		},
		-- 0:10 Up over it: how long it is.
		{
			seconds = 4.4,
			from = { -26, 10, -262 },
			at = { -4, 3, -300 },
			to = { -34, 30, -250 },
			toAt = { -8, 0, -345 },
			lens = 60,
		},
		-- 0:15 The stone bridge and his regiment.
		{
			line = "open2",
			wait = 0.3,
			seconds = 4.3,
			from = { -232, 12, -70 },
			at = { -190, 4, 0 },
			to = { -222, 10, -62 },
			toAt = { -190, 4, 0 },
			lens = 55,
		},
		-- 0:19 Ensign Ward at the ford, before his colours.
		{
			seconds = 4.9,
			from = { 197, 5.6, -30 },
			at = { 190, 5, -42 },
			to = { 195, 5.4, -31.5 },
			toAt = { 190, 5, -42 },
			lens = 45,
		},
		-- 0:24 Along the front rank: bayonets go on.
		{
			line = "open3",
			wait = 0.7,
			steady = true,
			seconds = 3.6,
			from = { -212, 5.4, -38.5 },
			at = { -204, 4.8, -46 },
			to = { -200, 5.4, -38.5 },
			toAt = { -192, 4.8, -46 },
			lens = 50,
		},
		-- 0:28 The colours go up, and the camera with them: that is all there are.
		{
			seconds = 4.2,
			from = { -190, 6, -33 },
			at = { -190, 8, -46 },
			to = { -190, 31, -2 },
			toAt = { -190, 2, -56 },
			lens = 60,
		},
		-- 0:32 Over their shoulders into the mist. Nothing. Then drums.
		{
			music = "none",
			drums = 0.12,
			seconds = 3.4,
			from = { -196, 9.5, -69 },
			at = { -190, 9, 60 },
			to = { -196, 9.5, -65 },
			toAt = { -190, 9, 60 },
			lens = 40,
		},
		-- 0:35 The rise beyond the river: colours, then hats, then ranks.
		{
			line = "open4",
			wait = 1.9,
			drums = 0.5,
			steady = true,
			seconds = 5.6,
			from = { -203, 5.2, 334 },
			at = { -200, 6, 440 },
			to = { -203, 5.2, 338 },
			toAt = { -200, 6, 440 },
			lens = 20,
		},
		-- 0:41 The whole of them, from behind: the river, and that thin red line beyond it.
		{
			drums = 1,
			seconds = 3.6,
			from = { -166, 20, 592 },
			at = { -168, 4, 160 },
			to = { -164, 38, 588 },
			toAt = { -168, 4, 120 },
			lens = 38,
		},
		-- 0:45 And the few in their way.
		{
			music = "stand",
			drums = 0.12,
			seconds = 3.4,
			from = { -178, 5.2, -30 },
			at = { -191, 6.5, -46 },
			to = { -180, 5.2, -28.5 },
			toAt = { -191, 6.5, -46 },
			lens = 55,
		},
		-- 0:48 Who stands where.
		{
			order = true,
			seconds = 5.6,
			from = { -60, 120, -150 },
			at = { -10, 0, 20 },
			to = { -40, 126, -150 },
			toAt = { 0, 0, 20 },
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
