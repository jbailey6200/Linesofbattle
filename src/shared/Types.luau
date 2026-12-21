--!strict
--[[
	Types
	Every shared type (bible 5.1). M0 holds the self-contained types; the rest arrive with M1.
]]

export type Role = "Line" | "Light" | "Cavalry" | "Artillery"

export type Formation = "Line" | "Column" | "Square" | "Loose" | "Wedge" | "Limbered" | "Unlimbered" | "Garrison"

export type MoraleState = "Steady" | "Shaken" | "Broken" | "Spent"

export type OrderKind =
	"Move"
	| "Charge"
	| "Follow"
	| "Halt"
	| "Formation"
	| "FireMode"
	| "FireNow"
	| "Refill"
	| "Target"
	| "Garrison"
	| "HoldFacing"
	| "AutoCountercharge"
	| "AutoSkirmish"

-- append = add as a waypoint (7B.18); on = toggle value
export type Order = {
	kind: OrderKind,
	x: number?,
	z: number?,
	facing: number?,
	formation: Formation?,
	holdFire: boolean?,
	targetId: number?,
	append: boolean?,
	on: boolean?,
}

-- Vector2 in Sim is a plain table so the same code runs in Lune and in Roblox.
export type Vec2 = { x: number, z: number }

return {}
