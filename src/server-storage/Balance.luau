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
