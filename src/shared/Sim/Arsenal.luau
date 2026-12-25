--!strict
--[[
	Arsenal: what the weapons a regiment carries do in battle (Jeremy, Dec 24: "based only in reality"; docs/weapon-stats.md).
	The Sim asks here instead of reading Balance.weapons itself, so a weapon's tier is always counted.
	- gun: the firearm's numbers with its tier in them. blade: what the men fight with hand to hand (the butt, for a gun
	  that takes no bayonet).
	- blow / impact / reachEdge: a blow's kill chance against that of the unit type's issue weapon, which is 1: the
	  bayonet on a line musket for foot, the curved sabre for horse. So Balance.melee stays tuned as it was. A foot sabre
	  (`hand`: held, not on the muzzle) is set against the horse's sabre, blade against blade, and reaches without the gun.
	- plug bayonets: stepPlugs notes who has them fixed; plugged says a regiment can't fire.
	A regiment's arms are `arms` (Config/Arms: slot -> id) and `armTiers` (slot -> 1..4, nil: Standard). Pure Luau.
]]

local SimTypes = require("./SimTypes")

type Regiment = SimTypes.Regiment
type Balance = SimTypes.Balance

local Arsenal = {}

Arsenal.STANDARD = 2

export type Gun = SimTypes.WeaponStats
export type Blade = { length: number, kill: number, speed: number, plug: boolean?, hand: boolean? }

-- Which slot holds the piece a regiment fires with.
local function firingSlot(r: Regiment): string
	if r.role ~= "Cavalry" then
		return "musket"
	end
	return if r.arms and r.arms.carbine then "carbine" else "pistol"
end

function Arsenal.tier(r: Regiment, slot: string): number
	local tiers = r.armTiers
	return if tiers and tiers[slot] then tiers[slot] else Arsenal.STANDARD
end

-- What a regiment fires: the weapon id its arms say, or its unit type's issue piece. (RegimentSim.new)
function Arsenal.firearm(role: string?, arms: { [string]: string }?): string
	local a: any = arms or {}
	if role == "Cavalry" then
		-- Horse without a carbine or pistols never fires; canFire asks for `draw`, so "musket" says that.
		return if a.carbine ~= nil then a.carbine elseif a.pistol ~= nil then a.pistol else "musket"
	elseif role ~= "Artillery" and a.musket ~= nil then
		return a.musket
	end
	return if role == "Light" then "rifle" else "musket"
end

-- Worked out once for each Balance table, weapon and tier.
local made: { [any]: { [string]: { [number]: Gun } } } = setmetatable({}, { __mode = "k" }) :: any

function Arsenal.gunAt(balance: Balance, id: string, tier: number): Gun
	local ofBalance = made[balance.weapons]
	if ofBalance == nil then
		ofBalance = {}
		made[balance.weapons] = ofBalance
	end
	local ofId = ofBalance[id]
	if ofId == nil then
		ofId = {}
		ofBalance[id] = ofId
	end
	local known = ofId[tier]
	if known then
		return known
	end
	local base = balance.weapons[id] or balance.weapons.musket
	local t = balance.tiers and balance.tiers[tier]
	local out = table.clone(base)
	if t then
		out.accuracy = t.accuracy
		out.spread = (base.spread or 1) / t.accuracy
		out.misfire = math.min((base.misfire or 0) * t.misfire, 0.9)
		out.power = (base.power or 1) * t.power
	end
	ofId[tier] = out
	return out
end

function Arsenal.gun(r: Regiment, balance: Balance): Gun
	return Arsenal.gunAt(balance, r.weapon, Arsenal.tier(r, firingSlot(r)))
end

-- What the men of a regiment fight with, and that weapon's tier.
function Arsenal.blade(r: Regiment, balance: Balance): (Blade, number)
	local id = r.arms and r.arms.blade
	local held = if id then balance.blades[id] else nil
	local inHand = held ~= nil and held.hand == true
	if r.role ~= "Cavalry" and not inHand and (balance.weapons[r.weapon] or {} :: any).bayonet == false then
		return balance.blades.butt, Arsenal.tier(r, "musket")
	end
	local issue = if r.role == "Cavalry" then "side_sabre" else "side_bayonet"
	return balance.blades[id or issue] or balance.blades[issue], Arsenal.tier(r, "blade")
end

local function issueOf(r: Regiment, balance: Balance): Blade
	return balance.blades[if r.role == "Cavalry" then "side_sabre" else "side_bayonet"]
end

-- A blow's worth against the issue weapon's: Kill x Speed, a heavier gun under a bayonet being slower.
function Arsenal.blow(r: Regiment, balance: Balance): number
	if balance.blades == nil or r.role == "Artillery" then
		return 1
	end
	local b, tier = Arsenal.blade(r, balance)
	local issue = if b.hand then balance.blades.side_sabre else issueOf(r, balance)
	local mult = (b.kill / issue.kill) * (b.speed / issue.speed)
	if r.role ~= "Cavalry" and not b.hand then
		local gun, bess = balance.weapons[r.weapon], balance.weapons.musket
		mult *= (gun.handling or 1) / (bess.handling or 1)
	end
	local t = balance.tiers[tier].blade
	return mult * t * t
end

-- The charge's impact: the point (or the edge) with the run behind it, so Kill counts and Speed doesn't.
function Arsenal.impact(r: Regiment, balance: Balance): number
	if balance.blades == nil or r.role == "Artillery" then
		return 1
	end
	local b, tier = Arsenal.blade(r, balance)
	return b.kill / issueOf(r, balance).kill * balance.tiers[tier].blade
end

-- How far a man reaches past what his unit type's issue weapon does, in points of the Reach score (inches / 1.08).
local function overreach(r: Regiment, balance: Balance): number
	if r.role == "Artillery" then
		return 0
	end
	local b = Arsenal.blade(r, balance)
	local inches = b.length
	local issue = issueOf(r, balance).length
	if r.role ~= "Cavalry" then
		inches += if b.hand then 0 else balance.weapons[r.weapon].length or 0
		issue += balance.weapons.musket.length or 0
	end
	return (inches - issue) / 1.08
end

-- The longer weapon strikes first: what a's first blows on b are multiplied by.
function Arsenal.reachEdge(a: Regiment, b: Regiment, balance: Balance): number
	if balance.blades == nil then
		return 1
	end
	return math.clamp(1 + balance.arsenal.reachEdge * (overreach(a, balance) - overreach(b, balance)) / 100, 0.5, 1.5)
end

-- What running costs the men with this gun on their shoulder (stamina spent, x).
function Arsenal.load(r: Regiment, balance: Balance): number
	if balance.arsenal == nil or r.role == "Cavalry" or r.role == "Artillery" then
		return 1
	end
	local gun, bess = balance.weapons[r.weapon], balance.weapons.musket
	if gun.handling == nil or bess.handling == nil then
		return 1
	end
	return 1 + balance.arsenal.handling * (bess.handling / gun.handling - 1)
end

function Arsenal.hasPlug(r: Regiment, balance: Balance): boolean
	return r.role ~= "Cavalry"
		and r.role ~= "Artillery"
		and r.arms ~= nil
		and r.arms.blade ~= nil
		and balance.blades ~= nil
		and Arsenal.blade(r, balance).plug == true
end

-- Its plug bayonets are in the muzzles: nobody can fire.
function Arsenal.plugged(r: Regiment, now: number): boolean
	return r.pluggedUntil ~= nil and now < r.pluggedUntil
end

return Arsenal
