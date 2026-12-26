--!strict
--[[
	CampaignScenes: a campaign battle's spoken lines and its scenes (docs/campaigns.md, "Scenes and
	voices"). Pure config; the script for people is the Claude Doc "The Crossings: script and scenes".

	lines    id -> who says it, the words (the subtitle), how long it takes, and its clip:
	           clip = "rbxassetid://<number>"; none yet: the subtitle alone
	opening  shots before the fight; the battle waits until a shot with `go` begins, or he skips
	won, lost  shots before the result card; lost by reason (Scenario.outcome), `other` for the rest
	letter   what he is sent after his first win of it
	battle   moment (Campaign/Moments) -> line

	A shot goes from one view to another in `seconds`: from, to = where the camera is; at, toAt = what it
	looks at. x and z are the map's, or studs from `of` ("regiment": his; "place": the one that fell);
	the second number is studs above the ground there. wait: seconds before the line is spoken.
	`of` "friend" is the named man's regiment beside him (left out if nobody of it stands). along: set out along
	that regiment's front, wherever it looks (Campaign/Shots). count: how many marched out, and how many stand.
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
	along: boolean?,
	count: boolean?,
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
	costly: { Shot }, -- won, but with too many lost (the second star)
	lost: { [string]: { Shot } },
	battle: { [string]: string },
	letter: Letter?, -- after its first win (UI/Letter), and on the campaign's map from then on
}
export type Letter = { to: string, words: { string }, from: string, button: string, line: string?, seconds: number }

local WHO = People.LIST
local HALE, PIKE, WARD = WHO.hale.name, WHO.pike.name, WHO.ward.name
local WARD2 = WHO.ward2.name -- one battle later

local function line(who: string, words: string, seconds: number, clip: string?): Line
	return { who = who, words = words, seconds = seconds, clip = clip }
end

-- The ending for a crossing kept too long, or his regiment when there is nobody left: the camera draws back.
local function lost(of: string, first: string, long: number, last: number): { Shot }
	local men = of == "regiment"
	return {
		if men
			then {
				line = first,
				of = of,
				along = true,
				wait = 1.5,
				music = "defeat",
				seconds = long,
				from = { 0.75, 4.6, 15 },
				at = { 0.1, 6, 0 },
				to = { 0.45, 5.4, 17.5 },
				toAt = { 0.05, 5.4, 0 },
				lens = 42,
			}
			else {
				line = first,
				of = of,
				wait = 1.5,
				music = "defeat",
				seconds = long,
				from = { 18, 11, -44 },
				at = { 0, 3, 0 },
				to = { 22, 16, -56 },
				toAt = { 0, 3, 0 },
				lens = 55,
			},
		{
			line = "lost2",
			of = of,
			steady = true,
			seconds = last,
			from = if men then { 14, 9, -30 } else { 22, 16, -56 },
			at = { 0, 3, 0 },
			to = { 10, 52, -104 },
			toAt = { 0, 3, 0 },
			lens = 55,
			toLens = 62,
		},
	}
end

-- Past the men who are left, at their height, from one end of their front to the other; then what is said to him,
-- the colours over them, and the friend beside him.
type Said = { line: string, seconds: number, wait: number? }
local function ending(music: string, hale: Said, last: Said, ward: Said): { Shot }
	return {
		{
			of = "regiment",
			along = true,
			count = true,
			music = music,
			steady = true,
			seconds = 6.6,
			from = { 1.15, 5.4, 9.5 },
			at = { 0.62, 4.6, 0 },
			to = { -0.5, 5.4, 9.5 },
			toAt = { -1.02, 4.6, 0 },
			lens = 48,
		},
		{
			line = hale.line,
			wait = hale.wait,
			of = "regiment",
			along = true,
			seconds = hale.seconds,
			from = { 0.35, 5.2, 13 },
			at = { 0, 8.5, -2 },
			to = { 0.15, 17, 26 },
			toAt = { 0, 6, -4 },
			lens = 52,
		},
		{
			line = ward.line,
			wait = ward.wait,
			of = "friend",
			along = true,
			seconds = ward.seconds,
			from = { 0.36, 5.5, 13 },
			at = { 0, 5, 1 },
			to = { 0.24, 5.4, 11.5 },
			toAt = { 0, 5, 1 },
			lens = 42,
		},
		{
			line = last.line,
			wait = last.wait,
			of = "regiment",
			along = true,
			steady = true,
			seconds = last.seconds,
			from = { -0.2, 9, -20 },
			at = { 0, 7, 30 },
			to = { -0.4, 36, -60 },
			toAt = { 0, 2, 40 },
			lens = 58,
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
		won3 = line(WARD, "I was frightened the whole time, Lieutenant. Does that ever stop?", 4),
		costly1 = line(HALE, "The wagons are clear, Lieutenant. I counted your men on my way here. I'm sorry.", 5.9),
		costly2 = line(WARD, "I wrote down their names, Lieutenant. All of them. Somebody should.", 4),
		pressed = line(WARD, "We can't hold the ford! Lieutenant, they are breaking through!", 4),
		relieved = line(WARD, "You came! Stand fast, lads, we're not alone!", 3.3),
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
		letter = line(
			HALE,
			"Lieutenant. The last wagon was over the hill before noon. There are people on this road tonight because you stayed at the river, and most of them will never know your name. I do. I wrote to headquarters, and the answer came faster than my supper. You are a captain from this evening. A second regiment comes with the rank. I have given it to Mr. Ward, who asked to serve under nobody else. Rest your men while you can. We hold the woods next. Hale.",
			25.2
		),
		lost2 = line(
			HALE,
			"They're in among the wagons. Get your men out, Lieutenant, and save what you can.",
			5.7,
			"rbxassetid://90976675069367"
		),
	},
	letter = {
		to = "Lieutenant,",
		words = {
			"The last wagon was over the hill before noon. There are people on this road tonight because you stayed at the river, and most of them will never know your name. I do.",
			"I wrote to headquarters, and the answer came faster than my supper. You are a captain from this evening. A second regiment comes with the rank. I have given it to Mr. Ward, who asked to serve under nobody else.",
			"Rest your men while you can. We hold the woods next.",
		},
		from = "Hale",
		button = "Take command",
		line = "letter",
		seconds = 34,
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
			at = { -190, 4, -46 },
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
			at = { -190, 4.5, 60 },
			to = { -196, 9.5, -65 },
			toAt = { -190, 4.5, 60 },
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
	won = ending(
		"triumph",
		{ line = "won1", seconds = 6.4, wait = 0.4 },
		{ line = "won2", seconds = 4.6, wait = 0.6 },
		{ line = "won3", seconds = 5.4, wait = 0.5 }
	),
	costly = ending(
		"dawn",
		{ line = "costly1", seconds = 7, wait = 0.6 },
		{ line = "won2", seconds = 4.6, wait = 0.6 },
		{ line = "costly2", seconds = 5.6, wait = 0.5 }
	),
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
		pressed = "pressed",
		relieved = "relieved",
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
		won3 = line(
			WARD2,
			"At the river I asked you if the fear ever stops. It doesn't, Captain. You just stop listening to it.",
			6
		),
		costly1 = line(HALE, "The army is out of the woods, Captain. Too many of yours are not.", 4.5),
		costly2 = line(WARD2, "At the river I would have run. Not one of them ran today, Captain. Not one.", 4.6),
		lastStand = line(WARD2, "If this is where we stand, Captain, I'm glad it's with you.", 3.8),
		lostReserve = line(PIKE, "There's no one left to call up, Captain. It's over.", 3.3),
		lostPlace = line(WARD2, "We can't shift them, Captain. There are too many.", 3.2),
		lost2 = line(HALE, "They have the road, and half the army is still on it. Get clear while you can.", 5.3),
	},
	opening = {
		-- 0:00 The crossroads at the end of the day, into the sun.
		{
			title = { chapter = "Chapter Two", name = "The Rearguard" },
			music = "dawn",
			steady = true,
			seconds = 6,
			from = { 60, 6.2, 35 },
			at = { -60, 10, 8 },
			to = { 56.5, 9.5, 37 },
			toAt = { -80, 13, 8 },
			lens = 48,
		},
		-- 0:06 Along his front rank, a watch fire behind them.
		{
			line = "open1",
			wait = 0.5,
			steady = true,
			seconds = 3.6,
			from = { 26, 5.4, -20 },
			at = { 17, 4.8, -29 },
			to = { 12, 5.4, -20 },
			toAt = { 3, 4.8, -29 },
			lens = 50,
		},
		-- 0:09 The colours, and the lane they are to hold.
		{
			seconds = 3.6,
			from = { -13, 8, -52 },
			at = { -2, 8, -28 },
			to = { -8, 17, -62 },
			toAt = { 0, 5, 30 },
			lens = 58,
		},
		-- 0:13 Behind the woods the army goes by, by torchlight.
		{
			line = "open2",
			wait = 0.4,
			steady = true,
			seconds = 3.6,
			from = { -128, 5.2, -488 },
			at = { -142, 5, -506 },
			to = { -126, 5.2, -489 },
			toAt = { -134, 5, -506 },
			lens = 52,
		},
		-- 0:16 Up over it: there is no end to it.
		{
			seconds = 4.6,
			from = { -60, 12, -478 },
			at = { -120, 4, -506 },
			to = { -44, 34, -466 },
			toAt = { -190, 0, -508 },
			lens = 56,
		},
		-- 0:21 Lieutenant Ward at the sawmill, before his colours.
		{
			line = "open3",
			wait = 0.4,
			seconds = 5.4,
			from = { -323, 5.6, -19 },
			at = { -330, 5, -31 },
			to = { -325, 5.4, -20.5 },
			toAt = { -330, 5, -31 },
			lens = 45,
		},
		-- 0:26 The lodge, its fires, and the torches going by beyond.
		{
			line = "open4",
			wait = 0.3,
			seconds = 6.4,
			from = { -11, 5, -246 },
			at = { -36, 5.5, -285 },
			to = { -4, 11, -236 },
			toAt = { -36, 6, -290 },
			lens = 50,
		},
		-- 0:33 Over their shoulders, up the lane. Nothing. Then drums.
		{
			music = "none",
			drums = 0.12,
			seconds = 3.4,
			from = { -6, 9.5, -52 },
			at = { 0, 5, 90 },
			to = { -6, 9.5, -48 },
			toAt = { 0, 5, 90 },
			lens = 40,
		},
		-- 0:36 Between the pines: colours, hats, ranks.
		{
			line = "open5",
			wait = 2,
			drums = 0.5,
			steady = true,
			seconds = 5,
			from = { -4, 5.4, 122 },
			at = { 0, 7, 260 },
			to = { -4, 5.4, 126 },
			toAt = { 0, 7, 260 },
			lens = 22,
		},
		-- 0:41 All of them, from behind, and the crossroads at the lane's end.
		{
			drums = 1,
			seconds = 3.6,
			from = { 14, 26, 392 },
			at = { 0, 4, 90 },
			to = { 10, 48, 384 },
			toAt = { 0, 4, 40 },
			lens = 27,
		},
		-- 0:45 And who is in their way.
		{
			music = "stand",
			drums = 0.12,
			seconds = 3.4,
			from = { 12, 5.2, -14 },
			at = { -1, 6.5, -30 },
			to = { 10, 5.2, -12.5 },
			toAt = { -1, 6.5, -30 },
			lens = 55,
		},
		-- 0:48 Who stands where.
		{
			order = true,
			seconds = 5.8,
			from = { -60, 120, -170 },
			at = { -60, 0, 0 },
			to = { -40, 126, -170 },
			toAt = { -50, 0, 0 },
		},
	},
	won = ending(
		"triumph",
		{ line = "won1", seconds = 6.2, wait = 0.4 },
		{ line = "won2", seconds = 6.2, wait = 0.6 },
		{ line = "won3", seconds = 7, wait = 0.5 }
	),
	costly = ending(
		"dawn",
		{ line = "costly1", seconds = 6.4, wait = 0.6 },
		{ line = "won2", seconds = 6.2, wait = 0.6 },
		{ line = "costly2", seconds = 6.4, wait = 0.5 }
	),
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
		lastStand = "lastStand",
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

-- Seconds the letter after a first win may lie open; 0: there is none.
function CampaignScenes.letterSeconds(key: any, first: boolean): number
	local s = CampaignScenes.get(key)
	return if first and s and s.letter then s.letter.seconds else 0
end

-- The shots before a battle's result card; none after he left it himself.
function CampaignScenes.ending(key: any, won: boolean, reason: string, costly: boolean?): { Shot }
	local s = CampaignScenes.get(key)
	if s == nil or reason == "left" then
		return {}
	end
	return if won and costly then s.costly elseif won then s.won else s.lost[reason] or {}
end

function CampaignScenes.seconds(shots: { Shot }): number
	local n = 0
	for _, shot in shots do
		n += shot.seconds
	end
	return n
end

return CampaignScenes
