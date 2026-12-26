--!strict
--[[
	SimTypes
	Types shared by the Sim modules: the battle state, one regiment, events, and the shape of the
	Balance table (server: ServerStorage.Balance; tutorial: Config/TutorialBalance).
	Sim modules may only require siblings, so these live here rather than in Shared/Types.
]]

export type Role = "Line" | "Light" | "Cavalry" | "Artillery"
export type Shot = "round" | "canister"
export type SimFormation = "Line" | "Column" | "Square" | "Wedge" | "Loose" | "Limbered" | "Unlimbered"
export type MoraleState = "Steady" | "Shaken" | "Broken" | "Spent"
export type Band = "Front" | "Flank" | "Rear"
export type Weapon = string -- a Balance.weapons key: a Config/Arms id, or "musket" | "rifle" | "pistol" (the issue pieces)
export type WeaponStats = {
	maxRange: number,
	effectiveRange: number,
	reload: number,
	spread: number?,
	misfire: number?,
	power: number?,
	accuracy: number?, -- the tier's (Arsenal)
	hit: number?, -- (test tools)
	draw: number?,
	length: number?,
	handling: number?,
	bayonet: boolean?,
}

-- slide: keep facing (Follow); marchForward: a long move, walked facing the way of travel
export type MoveOrder = {
	x: number,
	z: number,
	facing: number?,
	slide: boolean?,
	marchForward: boolean?,
	wait: number?, -- seconds left before a standing regiment steps off (the word of command)
	brisk: boolean?, -- a charge's turn-away or falter: full pace at once, no word of command
}

export type ChargeState = {
	targetId: number,
	phase: "Run" | "Melee" | "Pursuit" | "Brawl",
	startedAt: number,
	startX: number,
	startZ: number,
	contactAt: number?,
	runup: number, -- studs run before contact (for the charge bonus)
	runFrom: number?, -- when the foot broke from the quick march into the run (wind counts from it)
	locked: boolean?, -- the gap closed to the lock distance (item 19)
	caught: ("march" | "reload")?, -- how the lock caught the target (the impact's multiplier)
	lockedAt: number?,
}

export type Regiment = {
	id: number,
	side: number,
	role: Role,
	weapon: Weapon,
	arms: { [string]: string }?, -- what it carries (Config/Arms: slot -> item id); nil: its unit's first of each
	armTiers: { [string]: number }?, -- slot -> tier 1..4 (Config/Arms TIERS); nil: Standard
	pluggedUntil: number?, -- plug bayonets are in the muzzles until then (Arsenal)
	drawnAt: number?, -- riders with pistols: may fire from this time (Fire)
	gunType: "gun" | "howitzer" | "mortar",
	gun: string?, -- a battery's gun (Config/GunNames); nil: Balance's own numbers
	formation: SimFormation,
	files: number, -- the width ordered (the most files the block shows)
	ranks: number?, -- the depth ordered: as men fall the block keeps it and loses width (Dec 21)
	spacing: number, -- open order, 1 normal .. Formations.MAX_SPACING (item 10)
	men: { [number]: any }?, -- each man's own walk (Men, item 11): Locomotion.State by slot
	-- Center of the front rank, in studs. facing in radians: 0 faces +z, pi/2 faces +x.
	x: number,
	z: number,
	facing: number,
	alive: { boolean }, -- one per slot; bearers are the last two
	startingStrength: number,
	strength: number, -- alive soldiers, bearers excluded
	morale: number,
	moraleState: MoraleState,
	breaks: number,
	reload: number, -- seconds until loaded
	gunReload: { number }, -- artillery: seconds until each gun fires
	shot: Shot?, -- artillery: the load ordered (nil: a bot's guns choose by range)
	turnTo: number?, -- artillery in action: the facing its guns are being turned to
	targetId: number?,
	assignedTargetId: number?, -- the player's Target order (7B.2 priority 1)
	outOfArcSince: number?, -- target stickiness: dropped after 3 s out of the arc
	charging: boolean, -- set by Charge (7B.10)
	chargeTargetId: number?,
	chargeStartedAt: number?, -- for the charge cooldown
	formingTo: SimFormation?, -- an ordered formation change in progress (7B.19)
	formingUntil: number?,
	withdrawing: boolean?, -- left melee by order; contact doesn't stop it until it is clear
	charge: ChargeState?,
	brawl: number?, -- in a free-for-all hand to hand (Brawl): the brawl's id
	brawlSince: number?,
	brawlFacing: number?, -- toward the enemy, for re-forming when it ends
	fighters: { [number]: any }?, -- Brawl.Fighter by slot while in a brawl
	impactTaken: number?, -- men lost to the charge's impact in this brawl
	gunners: { [number]: boolean }?, -- in a brawl: a battery's men who served the guns, by slot
	impactCapMen: number?, -- the most it may lose to impact
	lockedSince: number?, -- locked into a charge, as charger or target (item 19)
	fightingSince: number?, -- in melee since, while locked (falling back needs 3 s)
	heldOrder: any?, -- the last order given while locked, given when the lock ends
	disorderedUntil: number, -- 7B.9
	stakes: { x: number, z: number, facing: number, half: number }?, -- light infantry's row (Stakes)
	staking: { on: boolean, doneAt: number }?, -- planting it, or taking it up
	goneAt: number?, -- wiped out at (battle time), waiting to come back (Respawn)
	refillAt: number?, -- at its camp with men missing: the next ones join it at (battle time; Respawn.REFILL)
	sheltered: boolean?, -- inside its own camp's circle: it can't be shot at or charged, nor shoot (SpawnZone)
	wholeSince: number?, -- in a deathmatch: whole and in its circle since (battle time) ...
	lapsed: boolean?, -- ... for so long that nothing shelters it until it has left the circle (SpawnZone.LINGER)
	respawnNode: number?, -- Take and Hold: the node its player wants to come back at (0: a camp)
	braced: boolean, -- for the label ("BRACED")
	autoCountercharge: boolean,
	waypoints: { MoveOrder }, -- appended moves (7B.18), at most 3
	following: boolean, -- Follow mode (8.7): the regiment follows its officer
	followX: number?,
	followZ: number?,
	followPlannedAt: number,
	followMarching: boolean?, -- Follow: turned round and marching after the officer (item 6)
	holdFire: boolean,
	holdFacing: boolean, -- 7B.1: no auto-face
	lastFacingOrderAt: number,
	facingKept: boolean?, -- a player's ordered facing holds until the next order (no auto-face)
	loadedSince: number?, -- loaded and holding fire since (7B.21)
	commandFireAt: number?, -- a fire-by-command volley goes off at this time
	fireNow: boolean, -- next volley may go beyond effective range (7B.21 comes later)
	spentCounted: boolean, -- tickets already charged for a spent regiment's survivors
	aim: number, -- a base accuracy multiplier (1); experience is in stats.aim
	stats: any, -- Stats.Frozen: tier multipliers frozen at battle start (Config/StatTiers)
	move: MoveOrder?,
	path: { { x: number, z: number } }?, -- waypoints to move.x/z (A*, smoothed)
	pathIndex: number,
	routPath: { { x: number, z: number } }?, -- a rout's way round the river (Routing)
	needsRepath: boolean, -- a wheel moved the front center off its path; re-plan when it steps off
	autoColumn: boolean, -- in Column only for a narrow gap; returns to Line after (7.3)
	marching: boolean,
	pace: number?, -- studs/s it is moving at now: picks up and slows down over about a second (weight)
	autoClear: number?, -- auto-column: seconds the way has been clear (back to line after autoColumnHold)
	layoutCache: any?, -- RegimentSim.layout's last answer and what it was for
	cautiousFire: boolean?, -- a bot (SimpleBots): auto-fire only once half its firing men can reach (Dec 24)
	settleUntil: number?, -- turned about on the spot: no volley until the men have faced round
	skirmishNext: number?, -- Loose: where in its firing men the next aimed shots come from (Fire)
	running: boolean, -- ordered to run (Stamina): full speed, and it tires
	stamina: number, -- 0..100
	lastUnderFireAt: number, -- for recovery (7.5)
	enemyNearSince: number?, -- broken: when an enemy was last within the rally radius
	clearSince: number?,
	cadence: { [string]: number }, -- "<kind>:<attackerId>" -> time of the last morale event
	recentFire: { { from: number, dirX: number, dirZ: number, at: number } }, -- for crossfire
	tally: Tally, -- kills made and men lost in the last 2 minutes (Odds: the streak)
	officerNear: boolean?, -- its human officer stands within balance.officer.near studs: it loads faster
	killed: number?, -- enemy soldiers this regiment has killed this battle (the kills board)
}

-- Kills and losses in time buckets (Odds.recent): bucket i holds the counts of the window stamp[i].
export type Tally = { kills: { number }, losses: { number }, stamp: { number } }

-- Where a wiped-out regiment comes back (Respawn): one spot and the way it faces.
export type Camp = { x: number, z: number, facing: number }

-- Take and Hold (Objectives): a node's pole. rate: how fast the banner moves now, poles a second.
export type HoldNode = {
	id: number,
	name: string,
	x: number,
	z: number,
	worth: number,
	musters: { { Camp } }, -- per side
	banner: number, -- whose banner is on the pole (0: nobody's)
	up: number, -- 0 at the bottom .. 1 at the top
	held: boolean, -- it has been all the way up, and not all the way down since
	contested: boolean, -- both sides are in the circle
	rate: number,
}
export type Hold = {
	nodes: { HoldNode },
	rules: any, -- Config/TakeAndHold
	points: { number },
	sinceTick: number, -- battle ticks since the last scoring tick
}

export type Event =
	{
		kind: "Volley",
		from: number,
		to: number,
		hits: number,
		shooters: number,
		band: Band,
		cover: number, -- the target's covered share
		spread: number?, -- radians, the ball spread (item 9)
		seed: number?, -- for the clients' misses
	}
	| {
		kind: "RoundShot",
		from: number,
		to: number,
		hits: number,
		raking: boolean,
		gx: number, -- the gun
		gz: number,
		sx: number, -- where the ball first grazes
		sz: number,
		heading: number, -- the ball's direction (facing convention)
	}
	| {
		kind: "Shell",
		from: number,
		to: number,
		hits: number, -- (a mortar's: 0, its bomb is still in the air)
		gx: number,
		gz: number,
		bx: number, -- where it bursts
		bz: number,
		flight: number, -- seconds until then
	}
	| {
		kind: "Death",
		regiment: number,
		slot: number,
		cause: "volley" | "ball" | "shell" | "canister" | "melee" | "charge",
		by: number?, -- the regiment whose fire or steel killed him (Dec 24: the kill marker)
	}
	| { kind: "Canister", from: number, to: number, hits: number, gx: number, gz: number, heading: number }
	| { kind: "MoraleState", regiment: number, state: MoraleState }
	| { kind: "Formation", regiment: number, formation: SimFormation, auto: boolean }
	| { kind: "Charge", regiment: number, target: number, what: string } -- what: start, locked, impact, braced, bounce, faltered, missed, pursuit, end, refused, held

export type Bomb = { from: number, x: number, z: number, at: number, toX: number, toZ: number, gun: string? }

export type BattleState = {
	time: number,
	tick: number,
	seed: number,
	rng: any, -- Rng (typed in Rng.luau; kept loose here to avoid a require cycle)
	regiments: { Regiment },
	tickets: { number },
	ticketsFull: number, -- what each side started with (Standard mode: the loss limit)
	lost: { number }, -- soldiers each side has lost so far (colours not counted)
	kills: { [number]: number }?, -- men each regiment has killed so far, by its id (the camp's result)
	camps: { { Camp } }?, -- per side; nil: a wiped-out regiment stays gone
	refill: boolean?, -- regiments get fresh men at their camps (Respawn.REFILL)
	shelterSeconds: number?, -- how long a whole regiment is sheltered in its circle (SpawnZone.LINGER); nil: always
	spawnZone: number?, -- studs round each camp that no enemy enters or shoots into (SpawnZone); nil: none
	sideGrids: { [number]: any }?, -- the grid as each side may walk it (SpawnZone.grid)
	hold: Hold?, -- Take and Hold; nil: every other mode
	orders: { { regimentId: number, kind: string, order: any } },
	events: { Event },
	bombs: { Bomb }?, -- mortar bombs in the air (Artillery)
	balance: Balance,
	grid: any?, -- Grid.Grid (kept loose here; Grid.luau has the type)
	steer: any?, -- Steer.World: what men walk round (item 11)
	clouds: { any }, -- Smoke.Cloud
	weather: { windX: number, windZ: number, shortSmoke: boolean }?,
	spawns: { [number]: { x: number, z: number } }?, -- per side; routers run there (7B.12)
	inMelee: { [number]: boolean }, -- regiments in contact with an enemy this tick
	meleeSides: { [number]: { [number]: boolean } }, -- regiment id -> the sides it is in contact with
	contacts: { [number]: { since: number, last: number } }, -- enemy pairs touching without a fight (Clash)
	deploying: boolean, -- Deploy (10.4): orders and marching only; no AI, fire, melee or morale
	losCache: { [string]: { result: string, at: number, reason: string?, crest: number? } },
	ai: ((state: any) -> ())?, -- called every 1 s at tick step 2
	isHuman: ((regimentId: number) -> boolean)?, -- whether a person commands it (Odds); nil: none do
	-- What a wiped-out regiment comes back as (Respawn; the camp's bots). nil, or nil from it: as it was.
	respawnAs: ((
		state: any,
		r: Regiment
	) -> {
		role: string,
		strength: number,
		stats: any?,
		arms: { [string]: string }?,
		armTiers: { [string]: number }?,
	}?)?,
}

export type Balance = {
	tickets: number,
	tickSeconds: number,
	stamina: {
		walk: number,
		run: number,
		charge: number,
		fight: number,
		restGain: number,
		walkGain: number,
		minRun: number,
		aiRunBeyond: number,
		aiRunAbove: number,
		horse: {
			charge: number,
			fight: number,
			restGain: number,
			walkGain: number,
			aiChargeAbove: number,
			aiRested: number,
		},
	},
	movement: {
		speeds: { [Role]: number },
		columnSpeedMult: number,
		squareSpeedMult: number,
		wheelThresholdDeg: number,
		wheelDegPerSec: number,
		columnTurnDegPerSec: number,
		gunTurnDegPerSec: number,
		horseTurnDegPerSec: number,
		arriveDistance: number,
		sidewaysMult: number,
		backwardsMult: number,
		shortMove: number,
		accelSeconds: number,
		brakeSeconds: number,
		creep: number,
		stepOffSeconds: number,
		aboutFaceSeconds: number,
		terrain: { wood: number, ford: number, roadColumn: number, uphill: number },
	},
	paths: {
		cost: { [string]: number },
		uphillDeg: number,
		uphillCost: number,
		smoothStep: number,
		clearance: number,
		lookAhead: number,
		widthMargin: number,
		autoColumnHold: number,
		stretchAhead: number,
		autoColumnStand: number,
	},
	collision: { springPerSec: number, friendlyHard: boolean },
	weapons: { [Weapon]: WeaponStats },
	blades: { [string]: { length: number, kill: number, speed: number, plug: boolean?, hand: boolean? } },
	tiers: { { accuracy: number, misfire: number, power: number, blade: number } },
	arsenal: {
		reachEdge: number,
		reachSeconds: number,
		plugRange: number,
		plugSeconds: number,
		handling: number,
	},
	volley: {
		nearRange: number,
		nearHit: number,
		farHit: number,
		formationTaken: { [string]: number },
		shakenAim: number,
		shakenReload: number,
		rainReload: number,
		firingRanks: { [string]: number },
		reloadJitter: number,
		skirmishGroup: number?, -- Loose: men who fire together, one after another round the regiment (Fire)
		ball: {
			errorDeg: number,
			bodyRadius: number,
			strike: number,
			strikeMax: number,
			minDeg: number,
			maxDeg: number,
			carryNear: number,
			carryFar: number,
			carryNearRange: number,
			carryFarRange: number,
			carryMax: number,
		},
	},
	arcs: {
		regimentHalfDeg: number,
		columnHalfDeg: number,
		looseHalfDeg: number,
		manHalfDeg: number,
		looseManHalfDeg: number,
		gunHalfDeg: number,
		frontBandDeg: number,
		flankBandDeg: number,
		enfiladeFlank: number,
		enfiladeRear: number,
		enfiladeLoose: number,
	},
	clamps: { offenseMax: number, defenseMin: number, pMin: number, pMax: number, volleyMoraleMax: number },
	mortar: {
		range: number,
		minRange: number,
		interval: number,
		errorDeg: number,
		gravity: number,
		fuse: number,
		radius: number,
		killNear: number,
		killFar: number,
		maxKills: number,
	},
	artillery: {
		limberSeconds: number,
		swapSeconds: number,
		turnOnly: number,
		studsPerYard: number,
		mortarStudsPerYard: number,
		loadByRate: number,
		canisterCurve: number,
		canisterFar: number,
		paceByBarrel: number,
		carryPace: number,
		limberByBarrel: number,
	},
	roundShot: {
		range: number,
		traverseDegPerSec: number,
		interval: number,
		grazeShort: number,
		pathLength: number,
		killRadius: number,
		killChance: number,
		killDecay: number,
		maxKills: number,
		errorDeg: number,
		rakingDeg: number,
		skipStart: number,
		skipLength: number,
		minRange: number,
	},
	canister: {
		range: number,
		coneDeg: number,
		balls: number,
		p: number,
		nearRange: number,
		farFalloff: number,
		curve: number?, -- how the falloff bends (Sim/Ordnance); nil: straight
		flank: number,
	},
	shell: { radius: number, killChance: number, maxKills: number, minRange: number, reload: number },
	height: { hill: number, downhill: number, uphill: number, gunRange: number, gunAim: number },
	defilade: { reverseSlopeBehind: number, reverseSlopeBall: number, deadGroundShell: number },
	los: {
		sampleStep: number,
		partialClearance: number,
		woodsSight: number,
		eye: { [Role]: number },
		gunOverFriendHeight: number,
		cacheSeconds: number,
		partialTaken: number,
	},
	cover: {
		taken: { [string]: number },
		arcDeg: number,
		lookAhead: number,
		moraleMult: number,
		snapDistance: number,
		snapFacingDeg: number,
		snapBehind: number,
	},
	smoke: {
		ahead: number,
		depth: number,
		life: number,
		lifeShort: number,
		drift: number,
		perCloud: number,
		floor: number,
		maxClouds: number,
	},
	facing: { autoFaceAfterOrder: number },
	targeting: { chargeAlert: number, arcGrace: number, tieDistance: number },
	command: {
		holdSeconds: number,
		makeReady: number,
		present: number,
		closeRange: number,
		closeAim: number,
		closeMorale: number,
	},
	charge: {
		infantryRange: number,
		infantrySpeed: number,
		infantryMaxRun: number,
		infantryMaxRunStuds: number,
		infantryRunAt: number,
		infantryLock: number,
		cavalryRange: number,
		cavalrySpeed: number,
		cavalryMaxRun: number,
		cavalryMaxRunStuds: number,
		cavalryLock: number,
		missDisorder: number,
		rushSpeed: number,
		pullBackAfter: number,
		cavalryMinRunup: number,
		horseBeside: number,
		horseClear: number,
		horseSees: number,
		horseStrikes: number,
		horseSafe: number,
		horseGuards: number,
		horsePost: number,
		horseOdds: number,
		horseWorn: number,
		horseBled: number,
		horseBetween: number,
		horseShifts: number,
		horsePatience: number,
		horseLeaves: number,
		horseRidesOut: number,
		horseFinishes: number,
		horseRemnant: number,
		impactKillHorse: { number },
		impactBraced: number,
		impactBracedWedge: number,
		reactionAim: number,
		shockMorale: number,
		falterShort: number,
		braceStrength: number,
		bounceDisorder: number,
		bounceBack: number,
		bonusSeconds: number,
		bonusMult: number,
		runupInfantry: number,
		runupCavalry: number,
		counterchargeRoom: number,
		pursuitSeconds: number,
		pursuitMult: number,
		pursuitDisorder: number,
		contactDisorder: number,
		cooldown: number,
		impactKill: { number },
		impactMinRun: number,
		impactWindow: number,
		impactDefenderShare: number,
		impactDefenderBayonet: number,
		impactFlank: number,
		impactUnready: number,
		impactMarching: number,
		impactCap: number,
		impactLoose: number?, -- a charge's impact on men in Loose ×
		impactCapLoose: number?, -- ... up to this share of them
	},
	melee: {
		interval: number,
		rate: number,
		contact: number,
		values: { [Role]: number },
		cavalryCharging: number,
		shaken: number,
		flank: number,
		rear: number,
		squareVsCavalry: number,
		brawlHorse: number,
		brawlCrew: number?,
		brawlAtHorse: number,
		wrapShare: number,
		routedTaken: number,
		overrun: number,
		loose: number?, -- Loose men's blows and impact ×
		looseTaken: number?, -- blows on Loose men ×
		brawlAt: number,
		clashAfter: number,
		clashLate: number,
		clashReach: number,
		brawlKill: number,
		brawlBehind: number,
		partingBlow: number,
		withdrawMorale: number,
		withdrawDisorder: number,
	},
	officer: { near: number, reload: number },
	bots: {
		runBeyond: number,
		runAbove: number,
		runUntil: number,
		refill: { own: number, away: number, till: number },
		charge: {
			within: number,
			reloading: number,
			worn: number,
			own: number,
			every: number,
			sideEvery: number,
		},
		light: {
			engage: number,
			close: number,
			tooNear: number,
			back: number,
			horse: number,
			horseBack: number,
			again: number,
		},
	},
	disorder: { defense: number, fire: number, morale: number },
	routing: { infantrySpeed: number, cavalrySpeed: number },
	follow: { replanSeconds: number, minGap: number, slide: number, turnDistance: number, turnAngleDeg: number },
	ai: {
		planSeconds: number,
		thinkSeconds: number,
		stagger: number,
		reactionMin: number,
		reactionMax: number,
		switchMargin: number,
		switchSeconds: number,
		standoffShare: number,
		lineGap: number,
		cavalryOut: number,
		horseWaits: number,
		horse: {
			rideOutAfter: { number },
			rideOut: number,
			finishUnder: number,
			lastMen: number,
			restBelow: number,
			restUntil: number,
			counterShare: number,
			colDistance: number,
			wornAhead: number,
			wornEven: number,
			headOnShare: number,
			pinnedWithin: number,
			squareLeave: number,
			waitOff: number,
			waitClear: number,
			guardDead: number,
			guardTurnDeg: number,
			faceReach: number,
			faceOffDeg: number,
			rideCommit: number,
			lead: number,
			wardSwap: number,
			watchSquare: number,
		}?,
		reserveBack: number,
		gunsBack: number,
		gunsOut: number,
		gunSpread: number,
		gunFlankDistance: number,
		returnFire: number,
		atSlot: number,
		lineShift: number,
		lineTurnDeg: number,
		astray: number,
		resendSeconds: number,
		holdWhenEngaged: number,
		advanceFull: number,
		squareRange: number,
		squareCloseDeg: number,
		squareFlankDeg: number,
		squareFront: number,
		squareClose: number,
		leaveSquareSeconds: number,
		withdrawOnLosses: boolean,
		withdrawStrength: number,
		meleeLosing: number,
		meleeHoldMin: number,
		meleeHoldMax: number,
		withdrawDistance: number,
		gunsFleeCavalry: number,
		foot: {
			chargeAheadShare: number,
			chargeEvenShare: number,
			flankWithin: number,
			chargeStamina: number,
			chargeCooldown: number,
			keepFiringUntil: number,
			standAhead: number,
			standEven: number,
			standBehind: number,
			squareFire: number,
			chargeFire: number,
			pairFire: number,
			squareStayWithin: number,
			pairTakesTurns: boolean,
		},
		tree: any?, -- Take and Hold: the pair list's numbers (HoldPlanner.choose)
		weights: { [string]: number },
		odds: {
			radius: number,
			tierStep: number,
			person: number,
			streak: number,
			streakRatio: number,
			streakMin: number,
			streakSeconds: number,
			blown: number,
			blownBelow: number,
			column: number,
			square: number,
			horse: number,
			ahead: number,
			even: number,
			behind: number,
		},
	},
	morale: {
		enabled: boolean, -- off: no morale at all (Jeremy Dec 22)
		start: number,
		casualtyTotal: number,
		massShare: number,
		massLoss: number,
		flank: number,
		rear: number,
		cavalryCharge: number,
		cavalryChargeSquare: number,
		artilleryDeath: number,
		rakingBall: number,
		neighbourBreak: number,
		neighbourRadius: number,
		cadence: number,
		recoveryDelay: number,
		recoveryPerSec: number,
		shaken: number,
		broken: number,
		rallyClearRadius: number,
		rallyClearTime: number,
		rallyTo: number,
		maxBreaks: number,
		spentShare: number,
		crossfireMult: number,
		crossfireMinDeg: number,
		crossfireWindow: number,
	},
}

return {}
