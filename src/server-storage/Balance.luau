--!strict
--[[
	Balance
	Every battle number the Sim uses (bible 7.3, 7.4, 7.5, 7B.1). Secret: lives in ServerStorage only and
	is passed into Sim/Battle as a table, so clients never see it. The shape is Sim/SimTypes.Balance.
	The tutorial uses Shared/Config/TutorialBalance with the same shape.

	All values are starting estimates for battlesim to tune. Angles are in degrees, distances in studs,
	times in seconds.
]]

local function deepFreeze<T>(t: T): T
	for _, value in t :: any do
		if type(value) == "table" and not table.isfrozen(value) then
			deepFreeze(value)
		end
	end
	return table.freeze(t :: any)
end

--[[
	The weapons (Jeremy, Dec 24: "based only in reality"). Every number comes from the real piece: docs/weapon-stats.md
	and tools/arms/weapon_stats.py say where from, and which are estimates. On the ground 1 real yard is 1.5 studs, a real
	50 yard hit chance gives the spread, and the load type gives the seconds (cartridge x1, loose powder x1.25,
	military rifle x1.67, patched rifle x2.5 of a musket's 20 s). Keys are Config/Arms ids.
	- misfire: the share of trigger pulls with no shot. power: the ball's energy, the line musket's = 1: how often it
	  carries on through a man. length: inches without the bayonet, for the reach hand to hand. handling: the score, a
	  light gun tires a running man less. bayonet: takes one (without it the men fight with the butt).
	- draw: seconds halted before a rider's pistol or carbine is up.
]]
local PISTOL_DRAW = 1.5
local WEAPONS: { [string]: any } = {
	wpn_musket_line = {
		effectiveRange = 150,
		maxRange = 200,
		reload = 20,
		spread = 1,
		misfire = 0.15,
		power = 1,
		length = 55.36,
		handling = 56,
		bayonet = true,
	},
	wpn_line_potsdam = {
		effectiveRange = 150,
		maxRange = 200,
		reload = 20,
		spread = 1,
		misfire = 0.15,
		power = 0.67,
		length = 56.44,
		handling = 59,
		bayonet = true,
	},
	wpn_line_springfield = {
		effectiveRange = 150,
		maxRange = 200,
		reload = 20,
		spread = 1,
		misfire = 0.15,
		power = 0.84,
		length = 57.36,
		handling = 51,
		bayonet = true,
	},
	wpn_musket_long = {
		effectiveRange = 150,
		maxRange = 200,
		reload = 20,
		spread = 1,
		misfire = 0.15,
		power = 0.8,
		length = 59.6,
		handling = 50,
		bayonet = true,
	},
	wpn_musket_light = {
		effectiveRange = 150,
		maxRange = 200,
		reload = 20,
		spread = 1.03,
		misfire = 0.15,
		power = 0.76,
		length = 55.28,
		handling = 54,
		bayonet = true,
	},
	wpn_musket_short = {
		effectiveRange = 112,
		maxRange = 149,
		reload = 20,
		spread = 1.2,
		misfire = 0.15,
		power = 0.82,
		length = 41.16,
		handling = 68,
		bayonet = true,
	},
	wpn_short_pioneer = {
		effectiveRange = 112,
		maxRange = 149,
		reload = 20,
		spread = 1.15,
		misfire = 0.15,
		power = 0.69,
		length = 44.04,
		handling = 64,
		bayonet = true,
	},
	wpn_short_paget = {
		effectiveRange = 75,
		maxRange = 100,
		reload = 20,
		spread = 1.5,
		misfire = 0.15,
		power = 0.43,
		length = 31.32,
		handling = 100,
		bayonet = false,
	},
	wpn_short_blunderbuss = {
		effectiveRange = 38,
		maxRange = 51,
		reload = 25,
		spread = 1.71,
		misfire = 0.15,
		power = 0.48,
		length = 36.72,
		handling = 73,
		bayonet = false,
	},
	wpn_light_fowler = {
		effectiveRange = 120,
		maxRange = 160,
		reload = 25,
		spread = 0.97,
		misfire = 0.15,
		power = 0.63,
		length = 52.92,
		handling = 78,
		bayonet = false,
	},
	wpn_long_jezail = {
		effectiveRange = 150,
		maxRange = 200,
		reload = 33.4,
		spread = 0.97,
		misfire = 0.15,
		power = 0.47,
		length = 77.76,
		handling = 57,
		bayonet = false,
	},
	wpn_rifle = {
		effectiveRange = 300,
		maxRange = 400,
		reload = 33.4,
		spread = 0.63,
		misfire = 0.18,
		power = 0.55,
		length = 45.62,
		handling = 57,
		bayonet = true,
	},
	wpn_rifle_harpers = {
		effectiveRange = 300,
		maxRange = 400,
		reload = 33.4,
		spread = 0.63,
		misfire = 0.18,
		power = 0.34,
		length = 49.68,
		handling = 57,
		bayonet = false,
	},
	wpn_rifle_jaeger = {
		effectiveRange = 225,
		maxRange = 300,
		reload = 50,
		spread = 0.65,
		misfire = 0.18,
		power = 0.51,
		length = 36.72,
		handling = 57,
		bayonet = false,
	},
	wpn_rifle_long = {
		effectiveRange = 300,
		maxRange = 400,
		reload = 50,
		spread = 0.61,
		misfire = 0.18,
		power = 0.28,
		length = 63.72,
		handling = 60,
		bayonet = false,
	},
	wpn_rifle_long_double = {
		effectiveRange = 225,
		maxRange = 300,
		reload = 50,
		spread = 0.65,
		misfire = 0.18,
		power = 0.22,
		length = 54,
		handling = 51,
		bayonet = false,
	},
	pist_american = {
		effectiveRange = 30,
		maxRange = 40,
		reload = 25,
		spread = 5,
		misfire = 0.15,
		power = 0.17,
		draw = PISTOL_DRAW,
	},
	pist_sea = {
		effectiveRange = 30,
		maxRange = 40,
		reload = 25,
		spread = 5,
		misfire = 0.15,
		power = 0.19,
		draw = PISTOL_DRAW,
	},
	pist_french = {
		effectiveRange = 15,
		maxRange = 20,
		reload = 25,
		spread = 6,
		misfire = 0.15,
		power = 0.12,
		draw = PISTOL_DRAW,
	},
	pist_spanish = {
		effectiveRange = 30,
		maxRange = 40,
		reload = 25,
		spread = 5,
		misfire = 0.15,
		power = 0.26,
		draw = PISTOL_DRAW,
	},
	pist_duelling = {
		effectiveRange = 38,
		maxRange = 51,
		reload = 25,
		spread = 2,
		misfire = 0.08,
		power = 0.15,
		draw = PISTOL_DRAW,
	},
	pist_brass = {
		effectiveRange = 18,
		maxRange = 24,
		reload = 25,
		spread = 7.5,
		misfire = 0.15,
		power = 0.19,
		draw = PISTOL_DRAW,
	},
}
-- What a regiment fires when nothing says what it carries (bots of old, tests, a battery's guards): the issue pieces.
WEAPONS.musket = WEAPONS.wpn_musket_line
WEAPONS.rifle = WEAPONS.wpn_rifle
WEAPONS.pistol = WEAPONS.pist_american

-- Hand to hand. length: inches (a bayonet's: past the muzzle). kill: % of landed blows that put a man out.
-- speed: how quick it is, the officer's sabre 100. plug: it goes in the muzzle, so the gun can't fire while it is fixed.
-- hand: a foot sabre, held instead of a bayonet (Sim/Arsenal).
local BLADES: { [string]: any } = {
	side_bayonet = { length = 17.1, kill = 70, speed = 18 },
	side_sword_bayonet = { length = 23.6, kill = 70, speed = 16 },
	side_pioneer_bayonet = { length = 23.6, kill = 70, speed = 16 },
	side_plug_bayonet = { length = 13.9, kill = 70, speed = 18, plug = true },
	side_briquet = { length = 28.8, kill = 50, speed = 96, hand = true },
	side_sabre = { length = 38.9, kill = 60, speed = 85 },
	side_sabre_french = { length = 40, kill = 63, speed = 75 },
	side_heavy_sword = { length = 40, kill = 60, speed = 69 },
	side_cuirassier = { length = 44.3, kill = 85, speed = 60 },
	side_sabre_officer = { length = 36.7, kill = 50, speed = 100 },
	lance_french = { length = 98.3, kill = 90, speed = 27 },
	lance_british = { length = 108, kill = 90, speed = 25 },
	-- No bayonet: the butt of the gun (est: a clubbed musket stuns more than it kills).
	butt = { length = 0, kill = 35, speed = 18 },
}

local Balance = {
	tickets = 500,
	tickSeconds = 0.1,

	-- Jeremy Dec 22: men walk unless told to run. movement.speeds are the RUN; the walk is this
	-- share of it (line 5.4 studs/s, about the quick step; Dec 23, was 7.8: a jog). Per second: a run spends `run` (a full bar is 25 s, about 325
	-- studs for the line), a charge's run `charge`, hand to hand `fight`; standing gives back
	-- `restGain` (empty to full in 25 s), walking `walkGain`. Empty, it walks, and it cannot run or
	-- charge again under minRun. The AI runs to a place over aiRunBeyond studs off while it has
	-- aiRunAbove left (so it arrives with wind to fight).
	--
	-- Horse has its own costs (Dec 22): a full-length charge takes about a third of the bar and 8 s
	-- of hand to hand a quarter, and it comes back slower than the foot's, so a horse regiment has
	-- one good charge in it, then walks back and rests about half a minute. The AI's horse picks a
	-- fight only over aiChargeAbove, and once below it rests until aiRested.
	stamina = {
		walk = 0.45, -- Dec 23: was 0.6
		run = 4,
		charge = 6,
		fight = 2,
		restGain = 4,
		walkGain = 1.5,
		minRun = 25,
		aiRunBeyond = 120, -- Dec 23: was 220 (at the slower walk the AI runs its longer approaches)
		aiRunAbove = 60,
		horse = { charge = 10, fight = 3, restGain = 2, walkGain = 1, aiChargeAbove = 65, aiRested = 95 },
	},

	movement = {
		-- The run. Dec 23 (weight): Line 12, Light 14 (were 13, 16); Jeremy Dec 21 had 8/10/12/6.
		speeds = { Line = 12, Light = 14, Cavalry = 19, Artillery = 14 },
		columnSpeedMult = 1.15, -- Dec 23: was 1.3 (a column only a little quicker than a line)
		squareSpeedMult = 0.3,
		wheelThresholdDeg = 30,
		wheelDegPerSec = 30, -- the block's turn and auto-face (Dec 23: was 50; 15 before that)
		columnTurnDegPerSec = 45, -- Dec 23: was 90
		gunTurnDegPerSec = 14, -- limbered guns: the leaders, 28 studs ahead, swing round at a trot (24 whipped the guns wide)
		horseTurnDegPerSec = 50, -- horse comes about quicker than a line of men (the old 50)
		arriveDistance = 0.5,
		-- Moving like people (Jeremy Dec 21): speed by direction against the facing, and how far a
		-- move may be before the men turn and march forwards instead of stepping sideways or back.
		sidewaysMult = 0.6,
		backwardsMult = 0.45,
		shortMove = 15,
		-- Weight (Jeremy Dec 23: "Super fast, turn on a dime. Like the terminator"): a regiment
		-- takes accelSeconds to reach its pace and brakeSeconds to stop (braking onto its spot, at
		-- least `creep` studs/s), waits for the word of command (stepOffSeconds, 0.6..1.4 of it per
		-- regiment, x Discipline) before stepping off, and an about-face on the spot holds its fire
		-- aboutFaceSeconds while the men face round (less for a smaller turn).
		accelSeconds = 1.2,
		brakeSeconds = 1.0,
		creep = 1.5,
		stepOffSeconds = 0.8,
		aboutFaceSeconds = 2.2,
		terrain = { wood = 0.5, ford = 0.5, roadColumn = 1.25, uphill = 0.8 },
	},

	paths = {
		-- Cost per stud of each terrain class (nil/absent = impassable). Speeds are in movement.terrain.
		cost = { open = 1, road = 0.8, wood = 2, ford = 2, sunken = 1.1, bridge = 1 },
		uphillDeg = 10, -- steeper than this costs ×1.25 and moves ×0.8
		uphillCost = 1.25,
		smoothStep = 2.5,
		clearance = 3, -- smoothed legs keep this far from dearer or impassable cells
		lookAhead = 25, -- studs ahead checked for a gap narrower than the front (auto-column)
		widthMargin = 2.5,
		autoColumnHold = 4, -- seconds clear of the gap before an auto-column re-forms line on the march (Dec 23)
		stretchAhead = 80, -- an auto-column marching on stays in column while another gap lies this far along its way (a village: Dec 23)
		autoColumnStand = 6, -- seconds a halted auto-column stands before it opens into line (the AI halts and sends on again within a few s)
	},

	collision = {
		springPerSec = 4, -- share of the overlap removed per second (soft spring)
		friendlyHard = true, -- friends are separated fully each tick, so they never pass through
	},

	weapons = WEAPONS,
	blades = BLADES,
	-- What a weapon's tier does (Config/Arms TIERS: 1 Cracked, 2 Standard, 3 Fine, 4 Masterwork): never its range or
	-- load type. accuracy: tighter, and fewer balls high or low; misfire: x the share; power: x; blade: x Kill and x Speed.
	tiers = {
		{ accuracy = 0.8, misfire = 2, power = 0.9, blade = 0.8 },
		{ accuracy = 1, misfire = 1, power = 1, blade = 1 },
		{ accuracy = 1.1, misfire = 0.7, power = 1.05, blade = 1.1 },
		{ accuracy = 1.25, misfire = 0.4, power = 1.1, blade = 1.25 },
	},
	-- The rules for them (Sim/Arsenal).
	arsenal = {
		reachEdge = 0.6, -- the longer weapon strikes first: blows in the first reachSeconds x (1 + this x the difference / 100)
		reachSeconds = 3,
		plugRange = 40, -- plug bayonets go in with an enemy this near ...
		plugSeconds = 6, -- ... and take this long to pull out again before anyone can fire
		handling = 0.4, -- running costs x (1 + this x how much heavier than the line musket, as a share)
	},

	volley = {
		nearRange = 25,
		nearHit = 0.13,
		farHit = 0.04,
		-- Loose: on top of its 10-stud spacing, which already lets about half the balls through
		-- (tools/duel, Light.spec).
		formationTaken = { Line = 1.0, Column = 1.2, Square = 1.3, Loose = 0.5, Cavalry = 0.7 }, -- Loose 1.0, then 0.88 until Dec 24 (tuned at 40 men; the rifle had a hit bonus then)
		shakenAim = 0.8,
		shakenReload = 1.25,
		rainReload = 1.15,
		firingRanks = { Line = 2, Column = 1, Loose = 2 },
		reloadJitter = 0.15, -- each reload is up to 15% shorter or longer
		-- Loose order fires aimed shots man by man, not volleys: this many at a time, round the
		-- regiment, each man still once a reload (40 men, 40 s: 4 shots every 4 s).
		skirmishGroup = 4,
		-- A ball per shooter (stage 2 item 7): angle error, body radius, and the chance a ball
		-- that passes within the radius strikes (going high or low), times base(range).
		ball = {
			errorDeg = 8,
			bodyRadius = 1,
			strike = 2.6, -- 1.46 until Dec 22: a 25-man volley at 80-120 studs dropped only 1 or 2
			strikeMax = 0.9,
			minDeg = 0.5,
			maxDeg = 30,
			-- Carrying on through a struck man: carryNear at carryNearRange studs or less, falling to
			-- carryFar at carryFarRange.
			carryNear = 0.5,
			carryFar = 0.2,
			carryMax = 2, -- men one ball can strike
			carryNearRange = 30,
			carryFarRange = 200,
		},
	},

	arcs = {
		-- Dec 24 (Jeremy): a regiment in Line or Column may fire at a target within 45° of its front,
		-- and every firing man whose own angle to the target's centre is within manHalfDeg of the
		-- front aims at that centre (no oblique penalty); men beyond it hold their shot.
		regimentHalfDeg = 45,
		columnHalfDeg = 45,
		looseHalfDeg = 90,
		manHalfDeg = 45,
		-- A skirmisher's own cone (Dec 24): a Loose screen is ~200 studs wide, and with 45° a man
		-- nearly all of it bore at 100 studs and outshot a line (Line v Light went 14-3 to 3-10).
		looseManHalfDeg = 28,
		gunHalfDeg = 30,
		frontBandDeg = 60,
		flankBandDeg = 135,
		enfiladeFlank = 1.5,
		enfiladeRear = 1.5,
		enfiladeLoose = 1.2,
	},

	clamps = {
		offenseMax = 2.0,
		defenseMin = 0.30,
		pMin = 0.01,
		pMax = 0.30,
		volleyMoraleMax = 30,
	},

	artillery = { -- horse artillery (Dec 24): it limbers up to move and unlimbers to fire (Sim/Battery)
		limberSeconds = 6, -- either way
		swapSeconds = 5, -- a loaded gun told to take the other shot draws its charge first
		-- Every gun's own numbers come from its real figures (Sim/Ordnance, Config/GunStats).
		studsPerYard = 0.6, -- the British 6-pounder's 651 yards are 390 studs, its canister's 372 are 223
		mortarStudsPerYard = 0.3, -- (the 10-inch threw 2,536 yards)
		loadByRate = 0.6, -- a gun of half the 6-pounder's rate loads in 1.5 times its time, not twice
		canisterCurve = 2, -- thins out fast, then slowly: about as before inside 115 studs, and a few balls beyond
		canisterFar = 0.08, -- of its full strength at the end of its reach
		paceByBarrel = 0.15, -- a barrel twice as heavy moves 10% slower
		carryPace = 0.65, -- the small mortar on its crew's arms: 4.1 studs/s, where foot walk 5.4 and a team 6.3
		limberByBarrel = 0.25, -- ... and takes 19% longer to limber
		turnOnly = 12, -- studs: guns in action given a move this short only turn to its facing
	},

	roundShot = {
		range = 400,
		traverseDegPerSec = 12, -- a standing battery turns toward an enemy outside its arc
		interval = 15,
		grazeShort = 30,
		pathLength = 60,
		killRadius = 2.2,
		killChance = 0.85,
		killDecay = 0.65,
		maxKills = 4,
		errorDeg = 3,
		rakingDeg = 20,
		skipStart = 40, -- the ball rises over heads from here (after passing the aim point)
		skipLength = 8,
		minRange = 30,
	},

	canister = { -- 7.4, 7B.15: guns switch to it on their own inside 120 studs
		range = 120,
		coneDeg = 30, -- full cone
		balls = 40, -- per gun: binomial(40, p × falloff)
		-- Dec 24: 0.05 until a player could pick it. Then it hit no better than round shot at 60 studs and
		-- nobody 4 times in 10 at 90; now it is the better load inside about 100, 3 to 1 at 30.
		p = 0.1,
		nearRange = 20, -- full strength at or inside this
		farFalloff = 0.25, -- at 120 studs
		flank = 1.3, -- into the flank or rear
	},

	shell = {
		radius = 6,
		killChance = 0.25,
		maxKills = 8,
		minRange = 80,
		reload = 20,
	},

	-- Mortars (Jeremy Dec 24: "mortars should arc", "and do area damage"): a bomb thrown high at 45 degrees at
	-- where the target stands now; it bursts when it comes down, whoever is there by then.
	mortar = {
		range = 380,
		minRange = 90,
		interval = 22, -- seconds to load with a full crew
		errorDeg = 2, -- aim error, sideways and in range: 10 studs at 300
		gravity = 60, -- studs/s²: 3.2 s in the air and 75 studs up at 300
		fuse = 0.4, -- seconds from the order to the shot (the match comes down first, GunClips.SHOT)
		radius = 13, -- studs of the burst
		killNear = 0.6, -- of dying beside it, falling evenly to killFar at the edge
		killFar = 0.1,
		maxKills = 10, -- a bomb, over every enemy regiment in reach of it
	},

	height = {
		hill = 6, -- studs of height difference that count as a hill (7B.5)
		downhill = 1.1,
		uphill = 0.9,
		gunRange = 1.2,
		gunAim = 0.7, -- aim error multiplier for guns on a hill
	},

	defilade = {
		reverseSlopeBehind = 10, -- the crest is at least this far in front of the target
		reverseSlopeBall = 0.3,
		deadGroundShell = 0.7,
	},

	los = {
		sampleStep = 5,
		partialClearance = 2,
		woodsSight = 40,
		eye = { Line = 5, Light = 5, Cavalry = 8, Artillery = 4 },
		gunOverFriendHeight = 8,
		cacheSeconds = 1,
		partialTaken = 0.75,
	},

	cover = {
		taken = { none = 1, hedge = 0.75, wall = 0.5, earthwork = 0.45, woods = 0.6, building = 0.35, crops = 1 },
		arcDeg = 70,
		lookAhead = 5,
		moraleMult = 0.7,
		snapDistance = 15,
		snapFacingDeg = 45,
		snapBehind = 2,
	},

	smoke = {
		ahead = 15,
		depth = 20,
		life = 12,
		lifeShort = 8,
		drift = 1,
		perCloud = 0.85,
		floor = 0.6,
		maxClouds = 40,
	},

	facing = {
		autoFaceAfterOrder = 10, -- seconds a player's facing order wins over auto-face
	},

	targeting = {
		chargeAlert = 80, -- an enemy charging us within this range is the target (7B.2)
		arcGrace = 3, -- keep a target this long after it leaves the arc
		tieDistance = 5, -- nearer by less than this counts as a tie
	},

	command = {
		holdSeconds = 5,
		makeReady = 0.8,
		present = 0.6,
		closeRange = 100, -- 50 until Dec 24: a volley held for the officer's word is worth it at firing range
		closeAim = 1.25, -- 1.2 until Dec 24 (aim at the centre)
		closeMorale = 5,
	},

	charge = {
		-- Reach: the nearest enemy man within this of the charger's front, and visible (7B.10, item 19).
		-- Foot may charge from 120 studs (Dec 22): it marches quick (the march speed) until the
		-- gap is runAt, then breaks into the run, so a target that moves off in time gets clear.
		infantryRange = 120,
		infantrySpeed = 18, -- the run
		infantryRunAt = 60,
		infantryMaxRun = 10, -- seconds of wind in the run (÷ the Stamina stat)
		infantryMaxRunStuds = 200, -- a charge that hasn't locked by then has missed
		infantryLock = 30, -- gap at which both sides are committed (item 19; 20-40 tested)
		cavalryRange = 120,
		cavalrySpeed = 32,
		cavalryMaxRun = 8,
		cavalryMaxRunStuds = 240,
		cavalryLock = 45,
		missDisorder = 4, -- a missed charge re-forms
		rushSpeed = 6, -- a locked target's foot steps in to meet the charge
		pullBackAfter = 3, -- seconds of fighting before a locked regiment may fall back
		-- What the AI's foot may charge is by its pair's Odds now: ai.foot (docs/ai-decision-tree.md).
		-- (aiOutnumber 0.75 until Dec 22, 0 on Dec 23; aiCloseIn 80 until Dec 22, then 0.)
		cavalryMinRunup = 30,
		-- How the AI uses its horse (HorsePlan, Dec 22). Studs unless it says otherwise.
		horseBeside = 60, -- it waits this far off the end of the foot it covers
		horseClear = 190, -- ... and no nearer to enemy foot than this (they fire at 150, and form square for horse at 140 from the end of their line)
		horseSees = 260, -- it rides out at an opening this near
		horseStrikes = 80, -- ... to this far from its prey, and charges
		horseSafe = 120, -- ... if no other enemy foot is this near that spot
		horseGuards = 90, -- enemy horse this near our foot's flank or rear is met
		horsePost = 80, -- ... or this near where the horse is posted
		horseOdds = 0.6, -- it takes on horse only with this share of its men or more
		horseWorn = 0.5, -- foot down to this share of the horse's men is charged head-on
		horseBled = 0.7, -- a flank or rear is ridden for once the muskets have it down to this share
		horseBetween = 120, -- seconds from one charge of its own choosing to the next
		horseShifts = 80, -- it keeps its waiting place until a better one is this far off
		horsePatience = 25, -- seconds it goes after one prey
		horseLeaves = 40, -- seconds it leaves alone one that formed square or got away
		horseRidesOut = 130, -- out of a fight, before it goes back to its place
		horseFinishes = 0.35, -- it stays to finish an enemy under this share of its own men
		horseRemnant = 8, -- men: this few fight it out
		reactionAim = 1.2, -- the target's point-blank reaction volley
		shockMorale = 10, -- Steady charger arriving on a Shaken target
		falterShort = 20,
		braceStrength = 0.8,
		bounceDisorder = 8,
		bounceBack = 40,
		bonusSeconds = 3,
		bonusMult = 2,
		runupInfantry = 15,
		runupCavalry = 30,
		counterchargeRoom = 20,
		pursuitSeconds = 6,
		pursuitMult = 2,
		pursuitDisorder = 5,
		contactDisorder = 3,
		cooldown = 30, -- (10 until Dec 22) seconds from one charge's start to the next (not in the bible: D36)
		-- Impact (Jeremy Dec 22: "many should die if they get charged into first"): each charger who
		-- reaches a man at a run in the first impactWindow seconds kills him with this chance, by
		-- the charger's Bayonet tier (aimed at 15/19/23/27/32% of an equal 40-man regiment).
		impactKill = { 0.165, 0.2325, 0.282, 0.318, 0.345 },
		-- Horsemen ride a man down and go on through at one more (Brawl), so their chance per man is
		-- higher; a steady line in its ranks facing them takes less.
		impactKillHorse = { 0.42, 0.51, 0.576, 0.624, 0.66 },
		impactBraced = 0.7,
		impactBracedWedge = 0.95, -- ... by horse in a wedge
		impactMinRun = 15, -- studs run before contact to get it
		impactWindow = 3,
		impactDefenderShare = 0.55, -- defenders surging to meet it deal this share of theirs (charge v a fresh loaded line 46%, 200 seeds)
		impactDefenderBayonet = 0.25, -- the target's Bayonet tier 5 takes off up to this share
		impactFlank = 1.5, -- caught in the flank or rear
		impactUnready = 1.25, -- caught reloading (on the march: impactMarching, and no surge to meet it)
		impactMarching = 1.5,
		impactCap = 0.5, -- at most this share of a regiment falls to impact
		-- Light infantry in Loose (Jeremy Dec 23: "susceptible to cavalry and infantry charges"): a
		-- charge, horse or foot, kills this many times as many at impact, up to this share of it.
		impactLoose = 1.6,
		impactCapLoose = 0.75,
	},

	melee = {
		interval = 0.5,
		rate = 0.012,
		contact = 3,
		values = { Line = 1.0, Light = 0.6, Cavalry = 0.8, Artillery = 0.3 },
		cavalryCharging = 1.6,
		shaken = 0.8,
		flank = 1.5,
		rear = 2,
		squareVsCavalry = 0.25,
		wrapShare = 0.25,
		routedTaken = 1.5,
		overrun = 2, -- 7B.15: an enemy in contact with a battery kills crews at melee ×2
		-- Loose order hand to hand (7.2: melee ×0.6): a skirmisher's blows and impact ×loose, blows on
		-- him ×looseTaken (no rank beside him).
		loose = 0.6,
		looseTaken = 1.3,
		-- The brawl (Jeremy Dec 22: a clash, everyone piles in): a foot charge dissolves both blocks
		-- at brawlAt studs; each landed blow kills with brawlKill (× Bayonet, × charge bonus).
		brawlAt = 20,
		-- Two enemy regiments that touch for clashAfter seconds go at each other hand to hand, charge or
		-- no charge (Clash, Dec 24: they stood locked together for minutes); clashLate when one of them is
		-- marching out of it. clashReach: studs between men
		-- for one beside a fight already on to be drawn into it.
		clashAfter = 3,
		clashLate = 8,
		clashReach = 4,
		brawlKill = 0.13,
		brawlBehind = 1.5, -- a blow on a man from behind
		brawlHorse = 2.25, -- a horseman's blow (1.4 until Dec 24, tuned at 30 horse; they ride 20 now)
		brawlAtHorse = 1.2, -- a man on foot's blow on a horseman
		brawlCrew = 0.4, -- a gunner's blow, with a rammer or a handspike
		partingBlow = 0.13, -- falling back: each man next to an enemy risks a parting blow
		withdrawMorale = 10, -- 7B.11: an ordered withdrawal from melee (cavalry pays half)
		withdrawDisorder = 3, -- 7B.9: leaving melee disorders (the bible gives no length; as charge contact)
	},

	-- The player's officer (Dec 24): standing within `near` studs of his regiment, it loads in this share
	-- of the time.
	officer = { near = 25, reload = 0.9 },

	-- The field camp's simple bots (SimpleBots).
	bots = {
		-- They run to a goal more than runBeyond studs off once they have runAbove stamina, until they
		-- are down to runUntil, near it or in a fight.
		runBeyond = 120,
		runAbove = 60,
		runUntil = 25,
		-- An opening a bot of line infantry charges at, now and then (Jeremy's old complaint was
		-- "everyone charges a ton"): foot within `within` studs with `reloading` seconds or more to load, or
		-- worn to `worn` of its men, or caught on its flank or rear; with `own` of its men at least,
		-- and not within `every` seconds of its own last charge (in this life or the one before) nor
		-- `sideEvery` of any bot's of its side.
		charge = { within = 50, reloading = 6, worn = 0.4, own = 0.75, every = 120, sideEvery = 120 },
		-- Light infantry (one bot a side) fights at arm's length: goes for an enemy within `engage`, stands
		-- at about `close`, steps `back` off from foot nearer than `tooNear`, and runs horseBack from horse
		-- within `horse`, unless its stakes are in the way; `again` seconds between two steps back. (Until Dec 25
		-- 230, 185, 125 and 70: it was on the move two thirds of a battle and each man fired three times.)
		-- Worn under `own` of its men, with no enemy within `away` studs by man, it goes back to its camp for
		-- fresh men (Respawn.REFILL) until it has `till` of them.
		refill = { own = 0.3, away = 130, till = 0.9 },
		light = { engage = 330, close = 220, tooNear = 90, back = 50, horse = 160, horseBack = 110, again = 5 },
	},

	disorder = {
		defense = 0.7, -- hits taken ÷ 0.7
		fire = 0.7,
		morale = 1.2,
	},

	routing = { infantrySpeed = 11, cavalrySpeed = 20 },

	-- slide: speed share when drifting after the officer. An officer further than turnDistance and
	-- more than turnAngleDeg off the regiment's front: it turns round and marches after him (Dec 22).
	follow = { replanSeconds = 1, minGap = 5, slide = 0.8, turnDistance = 20, turnAngleDeg = 100 },

	ai = { -- 7.8
		planSeconds = 5,
		thinkSeconds = 1,
		stagger = 0.1,
		reactionMin = 0.5,
		reactionMax = 1.5,
		switchMargin = 0.15,
		switchSeconds = 3,
		standoffShare = 0.8, -- of effective range, from the enemy's center
		lineGap = 15,
		cavalryOut = 40,
		horseWaits = 40, -- the horse rides out once its foot is within the standoff + this of the enemy
		-- The cavalry list of the AI decision tree (docs/ai-decision-tree.md, HorsePlan, Dec 23). * = guess to tune.
		horse = {
			rideOutAfter = { 6, 10 }, -- seconds of hand to hand (each regiment its own) before it rides out
			rideOut = 130, -- studs it rides out, toward its partner, then rests
			finishUnder = 0.35, -- ... unless the enemy in the fight is under this share of our men
			lastMen = 8, -- ... or we are down to this many: they fight it out
			restBelow = 65, -- stamina under this: it rests behind its partner ...
			restUntil = 95, -- ... until back to this
			counterShare = 0.6, -- enemy horse after our partner is met with this share of its men or more; else the partner squares
			colDistance = 90, -- foot in column or on the march this near is charged at any odds
			wornAhead = 0.7, -- * Ahead: a flank or rear of foot worn to this share of its men
			wornEven = 0.6, -- * Even: ... to this share
			headOnShare = 0.5, -- Ahead or Even: foot down to this share of our men, head-on
			pinnedWithin = 120, -- * Ahead or Even: the flank of a fresh line our foot's fire holds in place, this near
			squareLeave = 40, -- seconds it leaves alone prey that formed square in time
			waitOff = 60, -- otherwise it waits this far off its partner's open flank (from the end of its line)
			waitClear = 190, -- ... and at least this far from enemy foot (they fire at 150)
			-- Commitment (Dec 23 Studio watch: AI horse faced a new way every few seconds, riding short
			-- legs here and there). It waits beside where its partner will stand, facing as the line faces:
			guardDead = 40, -- studs: a waiting place that moved less than this is the same place (it stands)
			guardTurnDeg = 40, -- ... and a front less than this round the same front
			faceReach = 200, -- a standing horse turns only to an enemy this near it ...
			faceOffDeg = 60, -- ... that is more than this off its front
			rideCommit = 8, -- seconds: a ride at prey is carried on this long unless the prey is gone, squares or out of sight
			lead = 150, -- partner marching to a place farther than this: it waits this far along its partner's way
			wardSwap = 200, -- a partner back from the camp takes its horse back once within this of the one it guards
			watchSquare = 20, -- seconds prey that formed square is kept in sight from where the horse reined in
		},
		reserveBack = 60,
		gunsBack = 20,
		gunsOut = 20, -- gap between the line's left end and the battery
		gunSpread = 30,
		returnFire = 0.25, -- target value for an enemy that is firing at us
		gunFlankDistance = 90, -- the horse's waiting point off an enemy battery's flank
		atSlot = 10,
		lineShift = 25, -- a line of battle that would move less than this ...
		lineTurnDeg = 8, -- ... and turn less than this stays where it is
		astray = 25, -- not marching and this far from its slot: sent there again ...
		resendSeconds = 8, -- ... but not sooner than this after the last time
		holdWhenEngaged = 60, -- (20 until Dec 22: at the walk two lines danced back and forth) a regiment with a target in range stays put unless its slot is farther
		advanceFull = 100,
		-- Square (Dec 23, AIPolicy.cavalryThreat): only for horse charging it, riding at it (heading
		-- within squareCloseDeg of its nearest man) on its flank or rear within squareRange or from
		-- the front within squareFront, or standing within squareClose; out of it once no horse has threatened it for leaveSquareSeconds.
		-- (Was any horse within 140 off its flank, and out only when none was within 150 for 6 s:
		-- foot stood in square nearly a third of the match.)
		squareRange = 240,
		squareCloseDeg = 30,
		squareFlankDeg = 40,
		squareFront = 120,
		squareClose = 50,
		leaveSquareSeconds = 3,
		-- Jeremy Dec 22: troops stay till they're gone. Off: the AI never pulls a regiment out for its
		-- losses (nor out of a losing brawl); true brings back the withdrawal below.
		withdrawOnLosses = false,
		withdrawStrength = 0.35,
		meleeLosing = 0.5, -- in melee: gives up only under this share of the enemy's men in the fight
		meleeHoldMin = 6, -- ... and not before 6-10 s of fighting (each regiment its own)
		meleeHoldMax = 10,
		withdrawDistance = 150,
		gunsFleeCavalry = 100,
		-- Infantry, when fighting (docs/ai-decision-tree.md, AIPolicy). * the spec's guesses, to tune.
		foot = {
			chargeAheadShare = 0.3, -- * Ahead: charges a regiment of this share of its men or fewer (spec 0.5: 35 charges a match)
			chargeEvenShare = 0, -- * Even: no head-on charge on a weaker regiment (guns and close flanks only). Spec 0.4, then 0.2: too many charges; 0 gave 1.0 a minute over 96 matches, Dec 23
			flankWithin = 50, -- a flank or rear (or, Behind, guns) this near is charged
			chargeStamina = 25, -- no charge with less wind than this
			chargeCooldown = 30, -- seconds from its last charge
			keepFiringUntil = 30, -- the partner of a charger fires at its target until our men are this near it
			standAhead = 80, -- * how close it stands to the enemy it fires at, Ahead
			standEven = 120, -- Even: the line the general lays (standoffShare × effective range)
			standBehind = 150, -- * Behind or Swamped: the edge of effective range
			squareFire = 0.5, -- * target value: an enemy square within musket range (above returnFire)
			chargeFire = 0.4, -- * target value: the one its partner is charging
			pairFire = 0.2, -- * target value: the pair's shared target (below returnFire)
			pairTakesTurns = true, -- * one of a pair charges while the other fires (not within chargeCooldown of the other's charge)
			squareStayWithin = 0, -- 0: off. The spec's leave rule: a square also stays while horse is this near
		},
		-- Take and Hold, the pair list (docs/ai-decision-tree.md, Step 2; HoldPlanner.choose). (*) are
		-- the spec's guesses to tune; the rest is what the game already used.
		tree = {
			closeUp = 80, -- (*) studs between a pair's two foot (nearest men) before it closes up
			retreatStep = 40, -- (*) a fighting retreat steps back this far, facing the enemy, then fires
			retreatMax = 100, -- (*) ... this far in all
			retreatFriends = 300, -- (*) ... only with a friendly pair this near
			retreatEvery = 60, -- (*) ... and at most once in this many seconds
			retreatSpeed = 0.5, -- (*) under this share of its speed (stepping back walks at movement.backwardsMult)
			retreatPause = 6, -- (*) s it stands and fires between two steps back
			retreatAt = 150, -- (*) it has reached its friends this near them (ai.partnerRange)
			helpRadius = 400, -- (*) a pair Behind or Swamped this near calls; the nearest free pair answers
			holdNodeEnemy = 200, -- (*) ... unless it holds a node with an enemy this near it
			meetRadius = 260, -- an enemy this near: drop any march, face them and fight
			tieDistance = 100, -- (*) two enemy pairs within this of the same distance: the best Odds for us
			takeLevel = 1, -- 1: line 6 also when level on points and banners, not only behind (0: behind only; 48 matches Dec 23: 20:07 -> 17:13)
			wayWidth = 150, -- (*) a node this near the way to the enemy is "on the way"
			partnerGap = 15, -- with a player: his AI partner stands this far off his open side (ai.lineGap)
			standOff = { Ahead = 80, Even = 120, Behind = 150, Swamped = 150 }, -- (*) a line goes in to this from the enemy
		},
		-- Steadiness (Jeremy Dec 23: "they moved so erratically couldn't even tell kinda what they were
		-- doing"): anyone watching should tell what a regiment is doing from how it moves. Real threats
		-- still get a quick reaction. on = false goes back to the churn (HOLD_TUNE="ai.steady.on=false").
		steady = {
			on = true,
			bandMargin = 0.1, -- a pair's band changes only once its Odds are this share past the edge ...
			bandSeconds = 4, -- ... for this long
			bandAtOnce = 0.3, -- ... or at once this share past it (a real turn of the fight)
			stepSeconds = 6, -- a pair keeps its line of the list this long, unless danger calls
			closeUpEnd = 0.75, -- closing up goes on until the gap is under this share of tree.closeUp
			meetLeave = 40, -- a fight goes on until the enemy foot is tree.meetRadius + this off
			commitSeconds = 7, -- a regiment that set off keeps on to its place this long, unless something real happens
			deadZone = 18, -- studs: a place that moved less than this is the same place
			faceDeadDeg = 20, -- ... and a front less than this round the same front
			retargetSeconds = 6, -- it keeps shooting at one regiment this long while it can
			helpKeep = 1.25, -- a pair going to help keeps on while its caller calls, within helpRadius × this
			approachSwing = 45, -- degrees: an attack laid afresh turns its side of the enemy at most this much (no walking round a house and back)
		},
		weights = {
			HoldPosition = 1,
			AdvanceToSlot = 0.9,
			EngageTarget = 0.8,
			FormSquare = 1.3,
			LeaveSquare = 1.0,
			Charge = 1.0,
			Withdraw = 1.4,
		},
		-- The Odds (docs/ai-decision-tree.md, Step 1): our power / theirs near a pair. * = a guess to tune.
		odds = {
			radius = 260, -- counts every regiment within this of the pair (the AI's reach to meet enemy foot)
			tierStep = 0.1, -- * skill: each average stat tier above 1 adds this
			person = 1.2, -- * a regiment a person commands
			streak = 1.4, -- * ... on a streak
			streakRatio = 2, -- * a streak: kills over this many times losses ...
			streakMin = 5, -- * ... and at least this many kills ...
			streakSeconds = 120, -- * ... in the last this many seconds
			blown = 0.6, -- out of wind ...
			blownBelow = 25, -- ... stamina under this
			column = 0.7, -- in column or on the march
			square = 0.5, -- in square, against foot
			horse = 1.5, -- * horse, while the enemy foot is not in square
			ahead = 1.5, -- bands: Ahead at this or more ...
			even = 0.75, -- ... Even from this ...
			behind = 0.5, -- ... Behind from this; Swamped under it
		},
	},

	morale = {
		-- Jeremy Dec 22: "Troops will stay till they're gone." Off: no morale loss, no Shaken, no
		-- routing or breaking; a regiment fights until its last man or until its player pulls it
		-- back. True brings the whole morale model back.
		enabled = false,
		start = 100,
		casualtyTotal = 60,
		massShare = 0.12,
		massLoss = 8,
		flank = 12,
		rear = 20,
		cavalryCharge = 15,
		cavalryChargeSquare = 3,
		artilleryDeath = 1.5,
		rakingBall = 4,
		neighbourBreak = 10,
		neighbourRadius = 100,
		cadence = 10,
		recoveryDelay = 5,
		recoveryPerSec = 1.5,
		shaken = 60,
		broken = 25,
		rallyClearRadius = 120,
		rallyClearTime = 8,
		rallyTo = 45,
		maxBreaks = 3,
		spentShare = 0.15,
		crossfireMult = 1.25,
		crossfireMinDeg = 60,
		crossfireWindow = 10,
	},
}

return deepFreeze(Balance)
