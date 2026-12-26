--!strict
--[[
	SoundBank: every sound in the game by name (docs/sound.md says where each one plays). Pure config.

	To put in or replace a clip, change that sound's one `ids` line: "rbxassetid://<number>". With
	several ids, one is picked at random each time. AN EMPTY LIST IS SILENT AND SAFE: the hook stays
	in place and does nothing. Never put in an id nobody has checked; add its row to docs/licenses.md,
	and give "lines" permission to use it first, or Studio refuses to save the place.

	All but the muskets and the marching feet come from the two libraries Roblox licenses for every
	game, Pro Sound Effects and APM Music. They were chosen by title and description: check in Studio
	(tools/soundcheck.luau measures them). BUILT-IN: shipped inside the Roblox client.
]]

local Loudness = require("./Loudness")

export type Def = {
	ids: { string },
	loud: number, -- how loud it plays, in Studio's PlaybackLoudness (0 to 1000): a volley near by is 250
	pitch: { number }, -- playback speed, from / to: a random one each time, so repeats don't sound copied
	reach: { number }?, -- studs: full volume within the first, silent past the second; nil = not in the world
	max: number, -- at most this many of it at once (loops: 1)
	gap: number, -- seconds before it may start again
	rank: number, -- 1 to 3: when all voices are busy a higher rank takes the place of a lower one
	seconds: number, -- about how long a clip lasts: its voice is free again after this
	group: string, -- "Battle" (the Sound setting) or "Buttons" (the Buttons setting)
	loop: boolean?,
	cut: boolean?, -- a longer clip: faded out after `seconds`
}

local BUILT_IN = "rbxasset://sounds/"

local function sound(d: { [string]: any }): Def
	return table.freeze({
		ids = table.freeze(d.ids),
		loud = d.loud,
		pitch = table.freeze(d.pitch or { 1, 1 }),
		reach = d.reach and table.freeze(d.reach),
		max = d.max or 1,
		gap = d.gap or 0,
		rank = d.rank or 2,
		seconds = d.seconds or 3,
		group = d.group or "Battle",
		loop = d.loop == true,
		cut = d.cut == true,
	}) :: any
end

local SOUNDS: { [string]: Def } = {
	-- ── Muskets and guns. Near: within 150 studs of the camera; mid: 400; far: beyond ──
	-- "Musket Single Shot Close" (ruqyv); one in four is the distant one, as if from further down the line, and
	-- the pitch goes further either way, so a volley isn't one shot copied
	musketNear = sound({
		ids = {
			"rbxassetid://130729359112925",
			"rbxassetid://130729359112925",
			"rbxassetid://130729359112925",
			"rbxassetid://129944384098631",
		},
		loud = 250,
		pitch = { 0.86, 1.13 },
		reach = { 10, 1500 },
		max = 14,
		rank = 3,
	}),
	-- "Musket Single Shot Distant" (ruqyv), also far off and slower
	musketMid = sound({
		ids = { "rbxassetid://129944384098631" },
		loud = 100,
		pitch = { 0.88, 1.1 },
		reach = { 10, 1500 },
		max = 12,
		rank = 2,
	}),
	musketFar = sound({
		ids = { "rbxassetid://129944384098631" },
		loud = 90,
		pitch = { 0.8, 0.9 },
		reach = { 10, 1500 },
		max = 8,
		rank = 1,
	}),
	-- A rider's pistol: the same shot, lighter
	pistolNear = sound({
		ids = { "rbxassetid://130729359112925" },
		loud = 150,
		pitch = { 1.25, 1.42 },
		reach = { 10, 600 },
		max = 8,
		rank = 2,
		seconds = 2,
	}),
	-- Big booms with a soft crack and a tail
	cannonNear = sound({
		ids = { "rbxassetid://9114362943", "rbxassetid://9114363084", "rbxassetid://9114363087" },
		loud = 450,
		pitch = { 0.92, 1.05 },
		reach = { 25, 1800 },
		max = 4,
		rank = 3,
		seconds = 5,
	}),
	cannonMid = sound({
		ids = { "rbxassetid://9114363528", "rbxassetid://9114363540", "rbxassetid://9114363548" },
		loud = 300,
		pitch = { 0.82, 0.92 },
		reach = { 25, 1800 },
		max = 4,
		rank = 3,
		seconds = 5,
	}),
	-- Dull explosions a long way off
	cannonFar = sound({
		ids = { "rbxassetid://9114362114", "rbxassetid://9114361853", "rbxassetid://9114361856" },
		loud = 130,
		pitch = { 0.9, 1.05 },
		reach = { 25, 1800 },
		max = 4,
		rank = 2,
		seconds = 4,
	}),
	-- A gun firing canister: a harder, ragged blast
	canister = sound({
		ids = { "rbxassetid://9114361763", "rbxassetid://9114361755" },
		loud = 400,
		pitch = { 1, 1.12 },
		reach = { 25, 1500 },
		max = 3,
		rank = 3,
		seconds = 5,
	}),
	-- A mortar throwing its bomb: the same blast, deep
	mortar = sound({
		ids = { "rbxassetid://9114361763", "rbxassetid://9114361755" },
		loud = 380,
		pitch = { 0.68, 0.76 },
		reach = { 25, 1500 },
		max = 3,
		rank = 3,
		seconds = 6,
	}),
	-- Its bomb bursting
	bombBurst = sound({
		ids = {
			"rbxassetid://9116973350",
			"rbxassetid://9116973611",
			"rbxassetid://9116973593",
			"rbxassetid://9116973852",
		},
		loud = 420,
		pitch = { 0.8, 0.95 },
		reach = { 30, 1500 },
		max = 3,
		rank = 3,
		seconds = 2,
	}),
	-- Earth coming down after a burst or a round shot close by
	debris = sound({
		ids = { "rbxassetid://9114034537" },
		loud = 50,
		pitch = { 0.9, 1.1 },
		reach = { 10, 160 },
		max = 2,
		gap = 0.4,
		rank = 1,
		seconds = 4,
	}),
	-- A round shot striking the ground
	shotDirt = sound({
		ids = {
			"rbxassetid://9118688006",
			"rbxassetid://9118688017",
			"rbxassetid://9118616114",
			"rbxassetid://9118616398",
		},
		loud = 140,
		pitch = { 0.65, 0.85 },
		reach = { 14, 260 },
		max = 3,
		gap = 0.05,
		rank = 2,
		seconds = 1,
	}),
	-- A musket ball passing the camera
	ballWhiz = sound({
		ids = { "rbxassetid://9113634361", "rbxassetid://9113634444", "rbxassetid://9113634517" },
		loud = 150,
		pitch = { 0.9, 1.15 },
		max = 3,
		gap = 0.15,
		rank = 2,
		seconds = 1,
	}),
	-- A musket ball striking earth close by
	ballDirt = sound({
		ids = { "rbxassetid://9118598279", "rbxassetid://9118598469", "rbxassetid://9118598729" },
		loud = 40,
		pitch = { 1, 1.2 },
		reach = { 6, 70 },
		max = 2,
		gap = 0.2,
		rank = 1,
		seconds = 1,
	}),
	-- Loading: one small metal click at a time, only close to the men
	reload = sound({
		ids = { BUILT_IN .. "snap.mp3" },
		loud = 23,
		pitch = { 1.2, 1.6 },
		reach = { 8, 60 },
		max = 2,
		gap = 0.35,
		rank = 1,
		seconds = 1,
	}),

	-- ── The guns' crews ──
	-- The rammer in the barrel
	gunRam = sound({
		ids = { "rbxassetid://9120891443", "rbxassetid://9120892084", "rbxassetid://9120891730" },
		loud = 80,
		pitch = { 0.75, 0.9 },
		reach = { 10, 130 },
		max = 2,
		gap = 0.25,
		rank = 1,
		seconds = 1,
	}),
	-- The round going in
	gunLoad = sound({
		ids = { "rbxassetid://9116973855", "rbxassetid://9116973840", "rbxassetid://9116974047" },
		loud = 60,
		pitch = { 0.9, 1 },
		reach = { 10, 120 },
		max = 2,
		gap = 0.4,
		rank = 1,
		seconds = 2,
	}),
	-- The trail lifted onto the limber, or dropped off it
	limber = sound({
		ids = { "rbxassetid://9113967209", "rbxassetid://9120796401" },
		loud = 90,
		pitch = { 0.7, 0.85 },
		reach = { 12, 160 },
		max = 2,
		gap = 0.5,
		rank = 2,
		seconds = 2,
	}),
	-- Loop: the gun carriages rolling
	gunWheels = sound({
		ids = { "rbxassetid://9112778661" },
		loud = 80,
		reach = { 14, 220 },
		loop = true,
	}),

	-- ── The march and the horse ──
	-- "Tenor Drum Sounds (b)" (APM)
	marchDrum = sound({
		ids = { "rbxassetid://1842279455" },
		loud = 90,
		reach = { 10, 220 },
		loop = true,
	}),
	-- The same, everywhere: the enemy's drums in a campaign's scene, coming nearer (BattleSound.drums)
	sceneDrums = sound({
		ids = { "rbxassetid://1842279455" },
		loud = 150,
		loop = true,
	}),
	-- "Footsteps on the grass" (tempgz)
	marchFeet = sound({
		ids = { "rbxassetid://86035037107172" },
		loud = 45,
		reach = { 10, 220 },
		loop = true,
	}),
	-- Three loops: hooves on hard dirt, the same quicker, and hooves prancing, quicker still
	hoofWalk = sound({
		ids = { "rbxassetid://9114128012" },
		loud = 45,
		pitch = { 0.85, 0.85 },
		reach = { 12, 220 },
		loop = true,
	}),
	hoofTrot = sound({
		ids = { "rbxassetid://9114128012" },
		loud = 70,
		pitch = { 1.2, 1.2 },
		reach = { 14, 260 },
		loop = true,
	}),
	hoofGallop = sound({
		ids = { "rbxassetid://9114127078" },
		loud = 100,
		pitch = { 1.5, 1.5 },
		reach = { 18, 320 },
		loop = true,
	}),
	-- Over the loops, a few more horses here and there, so a troop is not one animal
	hoofBeat = sound({
		ids = { "rbxassetid://9114128071", "rbxassetid://9114128509", "rbxassetid://9114128595" },
		loud = 70,
		pitch = { 1, 1.4 },
		reach = { 12, 220 },
		max = 3,
		rank = 1,
		seconds = 3,
	}),
	-- A horse going down
	horseFall = sound({
		ids = { "rbxassetid://9114126591" },
		loud = 200,
		pitch = { 0.8, 0.95 },
		reach = { 12, 180 },
		max = 2,
		gap = 0.3,
		seconds = 3,
	}),
	-- A horse in pain or fright (recorded pitched down: played faster)
	horseCry = sound({
		ids = {
			"rbxassetid://9113636149",
			"rbxassetid://9113636283",
			"rbxassetid://9113636346",
			"rbxassetid://9113635297",
		},
		loud = 110,
		pitch = { 1.3, 1.5 },
		reach = { 12, 180 },
		max = 2,
		gap = 1.5,
		seconds = 2.5,
		cut = true,
	}),
	-- A horse standing about
	horseSnort = sound({
		ids = { "rbxassetid://9113636057", "rbxassetid://9113636194", "rbxassetid://9113636328" },
		loud = 40,
		pitch = { 1.2, 1.4 },
		reach = { 8, 80 },
		gap = 4,
		rank = 1,
		seconds = 2,
	}),

	-- ── Hand to hand ──
	steel = sound({
		ids = {
			"rbxassetid://9119072660",
			"rbxassetid://9119072674",
			"rbxassetid://9119747138",
			"rbxassetid://9119747120",
			"rbxassetid://9119747163",
		},
		loud = 160,
		pitch = { 0.88, 1.15 },
		reach = { 16, 170 },
		max = 3,
		gap = 0.08,
		seconds = 1.5,
	}),
	thrust = sound({
		ids = { "rbxassetid://9113484620", "rbxassetid://9113514100", "rbxassetid://9113487470" },
		loud = 100,
		pitch = { 0.9, 1.1 },
		reach = { 16, 150 },
		max = 2,
		gap = 0.1,
		seconds = 1,
	}),
	butt = sound({
		ids = { "rbxassetid://9120888980", "rbxassetid://9120888847", "rbxassetid://9113485712" },
		loud = 110,
		pitch = { 0.9, 1.1 },
		reach = { 16, 150 },
		max = 2,
		gap = 0.1,
		seconds = 1,
	}),
	-- One man's shout or grunt in the fight
	shout = sound({
		ids = {
			"rbxassetid://9120415730",
			"rbxassetid://9120415788",
			"rbxassetid://9120415873",
			"rbxassetid://9120416707",
			"rbxassetid://9120417141",
			"rbxassetid://9120417872",
		},
		loud = 80,
		pitch = { 0.9, 1.1 },
		reach = { 16, 160 },
		max = 2,
		gap = 1.2,
		seconds = 1,
	}),
	-- Now and then, one of the men who fall
	cry = sound({
		ids = {
			"rbxassetid://9125652443",
			"rbxassetid://9125652949",
			"rbxassetid://9125651609",
			"rbxassetid://9125652956",
		},
		loud = 80,
		pitch = { 0.9, 1.08 },
		reach = { 12, 140 },
		max = 1,
		gap = 2.5,
		rank = 1,
		seconds = 1.5,
	}),
	fall = sound({
		ids = {
			"rbxassetid://9113469691",
			"rbxassetid://9113469775",
			"rbxassetid://9113469779",
			"rbxassetid://9113469796",
		},
		loud = 70,
		pitch = { 0.9, 1.1 },
		reach = { 8, 100 },
		max = 2,
		gap = 0.4,
		rank = 1,
		seconds = 1,
	}),

	-- ── Charges ──
	-- "Bugle Charge" (APM)
	chargeHorse = sound({
		ids = { "rbxassetid://1838998408" },
		loud = 150,
		reach = { 40, 500 },
		gap = 6,
		rank = 3,
		seconds = 7,
	}),
	-- Men yelling as they go in
	chargeFoot = sound({
		ids = { "rbxassetid://9114013719", "rbxassetid://9114013718", "rbxassetid://9114013892" },
		loud = 170,
		pitch = { 0.95, 1.05 },
		reach = { 30, 300 },
		max = 2,
		gap = 1.5,
		rank = 3,
		seconds = 5,
	}),
	-- The officer's sword
	unsheath = sound({
		ids = { "rbxassetid://9119747260", "rbxassetid://9119747269" },
		loud = 130,
		pitch = { 0.95, 1.05 },
		reach = { 20, 200 },
		max = 2,
		gap = 0.5,
		rank = 3,
		seconds = 3,
	}),
	-- Bodies and gear colliding: one deep thud
	impact = sound({
		ids = { "rbxassetid://9114036511" },
		loud = 320,
		pitch = { 0.95, 1.1 },
		reach = { 25, 350 },
		max = 2,
		gap = 0.4,
		rank = 3,
		seconds = 2,
	}),

	-- ── My regiment's orders (SoundRules.call) ──
	-- Foot and guns: a few beats of the drum
	callDrum = sound({
		ids = { "rbxassetid://1840271646" },
		loud = 110,
		reach = { 30, 260 },
		gap = 5,
		rank = 2,
		seconds = 2.6,
		cut = true,
	}),
	-- Cavalry and light infantry: a short bugle call
	callBugle = sound({
		ids = { "rbxassetid://1840120155", "rbxassetid://1842335210" },
		loud = 80,
		reach = { 30, 260 },
		gap = 5,
		rank = 2,
		seconds = 3,
	}),

	-- ── A campaign battle's warnings ──
	-- An attack has set out: a drum roll, its first 2 s
	attack = sound({
		ids = { "rbxassetid://1842251033" },
		loud = 170,
		pitch = { 1.08, 1.08 },
		gap = 2,
		rank = 3,
		seconds = 2.2,
		cut = true,
	}),
	-- The enemy holds one of your places: a bugle, quick and high
	fallen = sound({
		ids = { "rbxassetid://1842335210" },
		loud = 150,
		pitch = { 1.18, 1.18 },
		gap = 2,
		rank = 3,
		seconds = 3,
	}),

	-- ── The match ──
	killTick = sound({
		ids = { BUILT_IN .. "clickfast.wav" },
		loud = 34,
		pitch = { 1.3, 1.5 },
		max = 2,
		gap = 0.07,
		rank = 2,
		seconds = 0.4,
	}),
	-- One drum beat a second
	countdown = sound({
		ids = { "rbxassetid://9125514393" },
		loud = 130,
		pitch = { 1, 1 },
		max = 2,
		rank = 3,
		seconds = 1,
	}),
	-- A drum roll (APM), its first 5 s
	battleStart = sound({
		ids = { "rbxassetid://1842251033" },
		loud = 200,
		gap = 2,
		rank = 3,
		seconds = 5,
		cut = true,
	}),
	-- "Heraldic Fanfare" (APM)
	victory = sound({
		ids = { "rbxassetid://1845391871" },
		loud = 170,
		gap = 3,
		rank = 3,
		seconds = 7,
	}),
	-- "Seconds Til Defeat (sting)" (APM)
	defeat = sound({
		ids = { "rbxassetid://9045918379" },
		loud = 110,
		gap = 3,
		rank = 3,
		seconds = 6,
	}),
	-- Men cheering, with the victory
	cheer = sound({
		ids = { "rbxassetid://9114360476", "rbxassetid://9114360647" },
		loud = 120,
		gap = 3,
		rank = 3,
		seconds = 8,
	}),
	-- "Bugle Call (a)" (APM): your regiment is back
	respawn = sound({
		ids = { "rbxassetid://1842335206" },
		loud = 100,
		gap = 2,
		rank = 3,
		seconds = 4,
	}),
	-- A mallet on a post
	stake = sound({
		ids = { "rbxassetid://9125573400", "rbxassetid://9125573849", "rbxassetid://9120889557" },
		loud = 90,
		pitch = { 0.85, 1 },
		reach = { 10, 140 },
		max = 2,
		rank = 1,
		seconds = 1,
	}),

	-- ── Take and Hold's points ──
	-- Cloth in the wind
	flagUp = sound({
		ids = { "rbxassetid://9114461101", "rbxassetid://9114461164" },
		loud = 35,
		pitch = { 0.95, 1.1 },
		reach = { 20, 180 },
		max = 2,
		gap = 1,
		rank = 1,
		seconds = 3,
	}),
	flagDown = sound({
		ids = { "rbxassetid://9114461305", "rbxassetid://9114461561" },
		loud = 30,
		pitch = { 0.8, 0.9 },
		reach = { 20, 180 },
		max = 2,
		gap = 1,
		rank = 1,
		seconds = 2,
	}),
	-- A short bugle call; lost: another, slower and lower
	pointTaken = sound({
		ids = { "rbxassetid://1842368482" },
		loud = 120,
		gap = 0.5,
		rank = 3,
		seconds = 3,
	}),
	pointLost = sound({
		ids = { "rbxassetid://1840120074" },
		loud = 100,
		pitch = { 0.78, 0.78 },
		gap = 0.5,
		rank = 3,
		seconds = 5,
	}),

	-- ── Around you ──
	-- Loop, on the field: open country, a few birds far off
	wind = sound({
		ids = { "rbxassetid://9112832288" },
		loud = 12,
		loop = true,
	}),
	-- Loop, in camp: birds nearer by
	campAir = sound({
		ids = { "rbxassetid://9112750833" },
		loud = 14,
		loop = true,
	}),
	-- Loop: the camp fire
	campFire = sound({
		ids = { "rbxassetid://9112780212" },
		loud = 30,
		reach = { 8, 70 },
		loop = true,
	}),
	-- Now and then in camp: an anvil, a hammer, an axe
	campWork = sound({
		ids = { "rbxassetid://9113133597", "rbxassetid://9114754246", "rbxassetid://9113225734" },
		loud = 45,
		pitch = { 0.92, 1.05 },
		reach = { 20, 200 },
		gap = 6,
		rank = 1,
		seconds = 3,
		cut = true,
	}),

	-- ── Buttons and panels (UiSound) ──
	uiClick = sound({
		ids = { BUILT_IN .. "clickfast.wav" },
		loud = 80,
		max = 2,
		gap = 0.04,
		seconds = 0.4,
		group = "Buttons",
	}),
	-- One knock on wood
	uiConfirm = sound({
		ids = { "rbxassetid://9125573576" },
		loud = 75,
		pitch = { 1.2, 1.2 },
		gap = 0.05,
		seconds = 1,
		group = "Buttons",
	}),
	uiDeny = sound({
		ids = { BUILT_IN .. "button.wav" },
		loud = 100,
		pitch = { 0.6, 0.6 },
		gap = 0.15,
		seconds = 1,
		group = "Buttons",
	}),
	-- Coins
	uiCoin = sound({
		ids = { "rbxassetid://9113849492", "rbxassetid://9113849651" },
		loud = 80,
		pitch = { 1, 1.1 },
		max = 2,
		gap = 0.06,
		rank = 3,
		seconds = 1,
		group = "Buttons",
	}),
	-- The opening of a fanfare (APM)
	uiReward = sound({
		ids = { "rbxassetid://1842415022" },
		loud = 100,
		gap = 0.5,
		rank = 3,
		seconds = 4.5,
		group = "Buttons",
		cut = true,
	}),
	-- One clear bell
	uiStar = sound({
		ids = { "rbxassetid://9126073001" },
		loud = 70,
		gap = 0.1,
		rank = 3,
		seconds = 1.5,
		group = "Buttons",
	}),
	-- "Heraldic Bugle" (APM): a promotion
	uiRank = sound({
		ids = { "rbxassetid://1845415163" },
		loud = 110,
		gap = 2,
		rank = 3,
		seconds = 5,
		group = "Buttons",
	}),
	-- A pack: its crate opened
	uiCrate = sound({
		ids = { "rbxassetid://9113967209" },
		loud = 90,
		gap = 0.3,
		seconds = 2,
		group = "Buttons",
	}),
	-- Paper, for panels and notes
	uiOpen = sound({
		ids = { "rbxassetid://9117231544" },
		loud = 50,
		pitch = { 1.05, 1.05 },
		gap = 0.1,
		seconds = 1,
		group = "Buttons",
	}),
	uiClose = sound({
		ids = { "rbxassetid://9117231359" },
		loud = 45,
		pitch = { 1.15, 1.15 },
		gap = 0.1,
		seconds = 1,
		group = "Buttons",
	}),
	-- A small order given in battle: a tap
	uiOrder = sound({
		ids = { "rbxassetid://9125573849" },
		loud = 35,
		pitch = { 1.4, 1.5 },
		gap = 0.12,
		seconds = 1,
		group = "Buttons",
	}),
	uiNote = sound({
		ids = { "rbxassetid://9117231479" },
		loud = 55,
		pitch = { 1.2, 1.2 },
		gap = 0.3,
		seconds = 1,
		group = "Buttons",
	}),
}

local SoundBank = {}

SoundBank.SOUNDS = table.freeze(SOUNDS)

function SoundBank.get(name: string): Def?
	return SOUNDS[name]
end

-- Has this sound a clip yet?
function SoundBank.has(name: string): boolean
	local d = SOUNDS[name]
	return d ~= nil and #d.ids > 0
end

-- The volume a clip plays at to be this loud. Quiet clips are turned up at most MOST times.
SoundBank.MOST = 4
function SoundBank.volume(id: string, loud: number): number
	return math.min(loud / (Loudness[id] or Loudness.UNKNOWN), SoundBank.MOST)
end

return SoundBank
