--!strict
--[[
	SoundBank: every sound in the game by name (docs/sound.md says where each one plays). Pure config.

	To put in or replace a clip, change that sound's one `ids` line: "rbxassetid://<number>". With
	several ids, one is picked at random each time. AN EMPTY LIST IS SILENT AND SAFE: the hook stays
	in place and does nothing. Never put in an id nobody has checked; add its row to docs/licenses.md,
	and give "lines" permission to use it first, or Studio refuses to save the place.

	BUILT-IN: shipped inside the Roblox client (rbxasset://sounds), no licence needed. All of these
	are stand-ins, chosen by name and not yet heard: check in Studio.
]]

export type Def = {
	ids: { string },
	volume: number,
	pitch: { number }, -- playback speed, from / to: a random one each time, so repeats don't sound copied
	reach: { number }?, -- studs: full volume within the first, silent past the second; nil = not in the world
	max: number, -- at most this many of it at once (loops: 1)
	gap: number, -- seconds before it may start again
	rank: number, -- 1 to 3: when all voices are busy a higher rank takes the place of a lower one
	seconds: number, -- about how long a clip lasts: its voice is free again after this
	group: string, -- "Battle" (the Sound setting) or "Buttons" (the Buttons setting)
	loop: boolean?,
}

local BUILT_IN = "rbxasset://sounds/"

local function sound(d: { [string]: any }): Def
	return table.freeze({
		ids = table.freeze(d.ids),
		volume = d.volume,
		pitch = table.freeze(d.pitch or { 1, 1 }),
		reach = d.reach and table.freeze(d.reach),
		max = d.max or 1,
		gap = d.gap or 0,
		rank = d.rank or 2,
		seconds = d.seconds or 3,
		group = d.group or "Battle",
		loop = d.loop == true,
	}) :: any
end

local SOUNDS: { [string]: Def } = {
	-- ── Muskets and guns. Near: within 150 studs of the camera; mid: 400; far: beyond ──
	musketNear = sound({
		ids = { "rbxassetid://130729359112925" }, -- "Musket Single Shot Close" (ruqyv)
		volume = 0.5,
		pitch = { 0.93, 1.07 },
		reach = { 10, 1500 },
		max = 14,
		rank = 3,
	}),
	musketMid = sound({
		ids = { "rbxassetid://129944384098631" }, -- "Musket Single Shot Distant" (ruqyv)
		volume = 0.5,
		pitch = { 0.94, 1.05 },
		reach = { 10, 1500 },
		max = 12,
		rank = 2,
	}),
	musketFar = sound({
		ids = { "rbxassetid://129944384098631" }, -- "Musket Single Shot Distant" (ruqyv)
		volume = 0.5,
		pitch = { 0.8, 0.9 },
		reach = { 10, 1500 },
		max = 8,
		rank = 1,
	}),
	-- No fielded unit fires a cannon yet.
	cannonNear = sound({
		ids = { BUILT_IN .. "impact_explosion_03.mp3" }, -- check in Studio
		volume = 0.5,
		pitch = { 0.85, 0.95 },
		reach = { 10, 1500 },
		max = 4,
		rank = 3,
	}),
	cannonMid = sound({
		ids = { BUILT_IN .. "impact_explosion_03.mp3" }, -- check in Studio
		volume = 0.5,
		pitch = { 0.7, 0.8 },
		reach = { 10, 1500 },
		max = 4,
		rank = 3,
	}),
	cannonFar = sound({
		ids = { BUILT_IN .. "bass.wav" }, -- check in Studio
		volume = 0.5,
		pitch = { 0.45, 0.55 },
		reach = { 10, 1500 },
		max = 4,
		rank = 2,
	}),
	-- EMPTY: a ball passing the camera. The two clips are chosen but "lines" has no permission to use
	-- them yet, and Studio won't save the place while they are named here: "Ballista Bullet Whizz" (1)
	-- and (2) by D4RKCR3W, 77736455292000 and 76818267001119 (docs/licenses.md).
	ballWhiz = sound({ ids = {}, volume = 0.5, pitch = { 0.9, 1.15 }, max = 3, gap = 0.15, rank = 2, seconds = 1 }),
	-- EMPTY: a ball striking earth close by. Needs a short dry thud in soil.
	ballDirt = sound({ ids = {}, volume = 0.25, pitch = { 0.9, 1.1 }, reach = { 6, 70 }, max = 2, gap = 0.2, rank = 1 }),
	-- Loading: one small metal click at a time, only close to the men.
	reload = sound({
		ids = { BUILT_IN .. "snap.mp3" }, -- check in Studio; better: a ramrod in a barrel
		volume = 0.07,
		pitch = { 1.2, 1.6 },
		reach = { 8, 60 },
		max = 2,
		gap = 0.35,
		rank = 1,
		seconds = 1,
	}),

	-- ── The march and the horse ──
	marchDrum = sound({
		ids = { "rbxassetid://1842279455" }, -- "Tenor Drum Sounds (b)" (APM Music, licensed for Roblox)
		volume = 0.45,
		reach = { 10, 220 },
		loop = true,
	}),
	marchFeet = sound({
		ids = { "rbxassetid://86035037107172" }, -- "Footsteps on the grass" (tempgz)
		volume = 0.6,
		reach = { 10, 220 },
		loop = true,
	}),
	-- EMPTY, three loops: a troop of horses on grass at a walk, a trot, and a canter or gallop. Until
	-- one is filled, single hoof beats (hoofBeat) stand in for it.
	hoofWalk = sound({ ids = {}, volume = 0.4, reach = { 12, 220 }, loop = true }),
	hoofTrot = sound({ ids = {}, volume = 0.5, reach = { 14, 260 }, loop = true }),
	hoofGallop = sound({ ids = {}, volume = 0.6, reach = { 18, 320 }, loop = true }),
	hoofBeat = sound({
		ids = { BUILT_IN .. "collide.wav" }, -- check in Studio; goes away once the loops above are in
		volume = 0.14,
		pitch = { 0.6, 0.85 },
		reach = { 12, 200 },
		max = 4,
		rank = 1,
		seconds = 0.6,
	}),
	horseFall = sound({
		ids = { BUILT_IN .. "collide.wav" }, -- check in Studio; better: a horse going down
		volume = 0.3,
		pitch = { 0.45, 0.55 },
		reach = { 10, 160 },
		max = 2,
		gap = 0.4,
		seconds = 1.5,
	}),

	-- ── Hand to hand ──
	steel = sound({
		ids = {}, -- was 9119072660 / 9119072674 (store; needs a permission grant in "lines", Dec 24)
		volume = 0.35,
		pitch = { 0.85, 1.2 },
		reach = { 16, 170 },
		max = 3,
		gap = 0.08,
		seconds = 1.5,
	}),
	thrust = sound({
		ids = { BUILT_IN .. "swordlunge.wav" }, -- check in Studio
		volume = 0.3,
		pitch = { 0.8, 1.1 },
		reach = { 16, 150 },
		max = 2,
		gap = 0.1,
		seconds = 1.5,
	}),
	butt = sound({
		ids = { BUILT_IN .. "collide.wav" }, -- check in Studio; better: wood on wood
		volume = 0.3,
		pitch = { 0.9, 1.2 },
		reach = { 16, 150 },
		max = 2,
		gap = 0.1,
		seconds = 1,
	}),
	-- EMPTY: one man's shout or grunt in the fight, 2 to 4 different clips.
	shout = sound({ ids = {}, volume = 0.35, pitch = { 0.9, 1.1 }, reach = { 16, 160 }, max = 2, gap = 1.2 }),
	fall = sound({
		ids = { BUILT_IN .. "collide.wav" }, -- check in Studio; better: a body on grass
		volume = 0.12,
		pitch = { 0.5, 0.65 },
		reach = { 8, 90 },
		max = 2,
		gap = 0.6,
		rank = 1,
		seconds = 1,
	}),

	-- ── Charges ──
	chargeHorse = sound({
		ids = {}, -- was 1838998408 (store; needs a permission grant in "lines", Dec 24)
		volume = 0.7,
		reach = { 40, 500 },
		gap = 6,
		rank = 3,
		seconds = 7,
	}), -- "Bugle Charge" (APM), 7 s; not heard yet
	-- EMPTY: 20 to 40 men yelling as they go in, about 3 s (a drum roll under it is welcome).
	chargeFoot = sound({
		ids = {},
		volume = 0.6,
		pitch = { 0.95, 1.05 },
		reach = { 30, 300 },
		max = 2,
		gap = 1.5,
		rank = 3,
		seconds = 5,
	}),
	unsheath = sound({
		ids = { BUILT_IN .. "unsheath.wav" }, -- the officer's sword; check in Studio
		volume = 0.5,
		pitch = { 0.95, 1.05 },
		reach = { 20, 200 },
		max = 2,
		gap = 0.5,
		rank = 3,
		seconds = 2,
	}),
	impact = sound({
		ids = { BUILT_IN .. "impact_explosion_03.mp3" }, -- check in Studio; better: bodies and gear colliding
		volume = 0.45,
		pitch = { 1.5, 1.8 }, -- fast, so it reads as a thud and not as a gun
		reach = { 25, 350 },
		max = 2,
		gap = 0.4,
		rank = 3,
		seconds = 2,
	}),

	-- ── The match ──
	killTick = sound({
		ids = { BUILT_IN .. "clickfast.wav" }, -- check in Studio
		volume = 0.22,
		pitch = { 1.3, 1.5 },
		max = 2,
		gap = 0.07,
		rank = 2,
		seconds = 0.4,
	}),
	countdown = sound({
		ids = { BUILT_IN .. "button.wav" }, -- check in Studio; better: one drum tap
		volume = 0.35,
		pitch = { 0.9, 0.9 },
		max = 2,
		rank = 3,
		seconds = 1,
	}),
	-- The battle begins: a drum roll (APM), its first 5 s; not heard yet.
	battleStart = sound({
		ids = {} --[[ was 1842251033 (store; permission grant needed) ]],
		volume = 0.6,
		rank = 3,
		gap = 2,
		seconds = 5,
	}),
	victory = sound({
		ids = { BUILT_IN .. "victory.wav" }, -- check in Studio; better: a fife or bugle fanfare
		volume = 0.6,
		rank = 3,
		gap = 3,
		seconds = 8,
	}),
	defeat = sound({
		ids = {}, -- was 9045918379 (store; needs a permission grant in "lines", Dec 24)
		volume = 0.5,
		rank = 3,
		gap = 3,
		seconds = 6,
	}),
	-- EMPTY: a crowd of men cheering, 3 to 5 s, played with the victory sting.
	cheer = sound({ ids = {}, volume = 0.5, rank = 3, gap = 3, seconds = 8 }),
	respawn = sound({
		ids = { BUILT_IN .. "unsheath.wav" }, -- check in Studio; better: a short drum call
		volume = 0.35,
		pitch = { 0.8, 0.8 },
		rank = 3,
		gap = 2,
		seconds = 2,
	}),
	stake = sound({
		ids = { BUILT_IN .. "collide.wav" }, -- check in Studio; better: a mallet on a post
		volume = 0.25,
		pitch = { 1.2, 1.5 },
		reach = { 10, 140 },
		max = 2,
		rank = 1,
		seconds = 0.8,
	}),

	-- ── Take and Hold's points ──
	flagUp = sound({
		ids = { BUILT_IN .. "swordlunge.wav" }, -- check in Studio; better: a rope and cloth going up
		volume = 0.15,
		pitch = { 0.6, 0.7 },
		reach = { 20, 180 },
		max = 2,
		gap = 1,
		rank = 1,
		seconds = 2,
	}),
	flagDown = sound({
		ids = { BUILT_IN .. "swordlunge.wav" }, -- check in Studio; better: cloth coming down
		volume = 0.15,
		pitch = { 0.45, 0.5 },
		reach = { 20, 180 },
		max = 2,
		gap = 1,
		rank = 1,
		seconds = 2,
	}),
	pointTaken = sound({
		ids = { BUILT_IN .. "electronicpingshort.wav" }, -- check in Studio; better: a short horn call, rising
		volume = 0.4,
		pitch = { 1, 1 },
		gap = 0.5,
		rank = 3,
		seconds = 3,
	}),
	pointLost = sound({
		ids = { BUILT_IN .. "electronicpingshort.wav" }, -- check in Studio; better: a short horn call, falling
		volume = 0.4,
		pitch = { 0.5, 0.5 },
		gap = 0.5,
		rank = 3,
		seconds = 3,
	}),

	-- ── Around you ──
	-- EMPTY loop: light wind over open fields, a few birds, nothing that stands out. 30 s or longer.
	wind = sound({ ids = {}, volume = 0.18, loop = true }),
	-- EMPTY loop: a camp fire crackling. 10 s or longer.
	campFire = sound({ ids = {}, volume = 0.5, reach = { 8, 70 }, loop = true }),

	-- ── Buttons and panels (UiSound) ──
	uiClick = sound({
		ids = { BUILT_IN .. "clickfast.wav" }, -- check in Studio; better: a soft wooden click
		volume = 0.4,
		max = 2,
		gap = 0.04,
		seconds = 0.4,
		group = "Buttons",
	}),
	uiConfirm = sound({
		ids = { BUILT_IN .. "button.wav" }, -- check in Studio
		volume = 0.45,
		pitch = { 1.1, 1.1 },
		gap = 0.05,
		seconds = 1,
		group = "Buttons",
	}),
	uiDeny = sound({
		ids = { BUILT_IN .. "button.wav" }, -- check in Studio
		volume = 0.4,
		pitch = { 0.6, 0.6 },
		gap = 0.15,
		seconds = 1,
		group = "Buttons",
	}),
	uiCoin = sound({
		ids = { BUILT_IN .. "electronicpingshort.wav" }, -- check in Studio; better: a coin purse
		volume = 0.35,
		pitch = { 1.4, 1.5 },
		max = 2,
		gap = 0.06,
		rank = 3,
		seconds = 1,
		group = "Buttons",
	}),
	uiReward = sound({
		ids = { BUILT_IN .. "victory.wav" }, -- check in Studio; better: a short bright chime
		volume = 0.35,
		pitch = { 1.25, 1.25 },
		gap = 0.5,
		rank = 3,
		seconds = 5,
		group = "Buttons",
	}),
	uiStar = sound({
		ids = { BUILT_IN .. "electronicpingshort.wav" }, -- check in Studio; better: one clear bell
		volume = 0.4,
		pitch = { 1.8, 1.8 },
		gap = 0.1,
		rank = 3,
		seconds = 1.5,
		group = "Buttons",
	}),
	uiOpen = sound({
		ids = { BUILT_IN .. "clickfast.wav" }, -- check in Studio; better: a page or a drawer
		volume = 0.3,
		pitch = { 0.8, 0.8 },
		gap = 0.1,
		seconds = 0.6,
		group = "Buttons",
	}),
	uiClose = sound({
		ids = { BUILT_IN .. "clickfast.wav" }, -- check in Studio
		volume = 0.3,
		pitch = { 0.65, 0.65 },
		gap = 0.1,
		seconds = 0.6,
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

return SoundBank
