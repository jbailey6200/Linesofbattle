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

local Balance = {
	tickets = 500,
	tickSeconds = 0.1,

	movement = {
		speeds = { Line = 8, Light = 10, Cavalry = 12, Artillery = 6 },
		columnSpeedMult = 1.3,
		wheelThresholdDeg = 30,
		wheelDegPerSec = 15,
		columnTurnDegPerSec = 90,
		arriveDistance = 0.5,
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
	},

	collision = {
		springPerSec = 4, -- share of the overlap removed per second (soft spring)
		friendlyHard = true, -- friends are separated fully each tick, so they never pass through
	},

	weapons = {
		musket = { maxRange = 200, effectiveRange = 150, reload = 20 },
		rifle = { maxRange = 260, effectiveRange = 220, reload = 25 },
	},

	volley = {
		nearRange = 25,
		nearHit = 0.13,
		farHit = 0.025,
		formationTaken = { Line = 1.0, Column = 1.2, Square = 1.3, Loose = 0.5, Cavalry = 1.1 },
		shakenAim = 0.8,
		shakenReload = 1.25,
		rainReload = 1.15,
		firingRanks = { Line = 2, Column = 1 },
	},

	arcs = {
		regimentHalfDeg = 35,
		columnHalfDeg = 15,
		looseHalfDeg = 90,
		gunHalfDeg = 30,
		fileFullDeg = 12,
		fileObliqueDeg = 25,
		obliqueAim = 0.85,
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

	roundShot = {
		range = 400,
		interval = 15,
		grazeShort = 30,
		pathLength = 60,
		killRadius = 1.5,
		killChance = 0.6,
		killDecay = 0.65,
		maxKills = 4,
		errorDeg = 3,
		rakingDeg = 20,
		skipStart = 40, -- the ball rises over heads from here (after passing the aim point)
		skipLength = 8,
		minRange = 30,
	},

	shell = {
		radius = 6,
		killChance = 0.25,
		maxKills = 8,
		minRange = 80,
		reload = 20,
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
		closeRange = 50,
		closeAim = 1.2,
		closeMorale = 5,
	},

	morale = {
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
