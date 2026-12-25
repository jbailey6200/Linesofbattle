--!strict
--[[
	Stamina (Jeremy Dec 22: "they need to walk unless they are told to run", with a stamina bar).
	A regiment marches at the walk. Ordered to run (the Pace order) it moves at its full speed and
	spends stamina; it gets it back standing still, and more slowly at the walk. Out of stamina it
	drops to the walk by itself, and cannot run or charge again until it has minRun back. A charge's
	run and hand to hand spend it too, and horse pays more for both and rests slower (stamina.horse),
	so a charge is something it has to save up for. The Stamina stat (Config/StatTiers) scales what is spent.
	Pure: no engine calls.
]]

local Arsenal = require("./Arsenal")
local GunNames = require("../Config/GunNames")
local SimTypes = require("./SimTypes")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState
type Balance = SimTypes.Balance

local Stamina = {}

Stamina.FULL = 100

-- May it break into a run, or start a charge, now?
function Stamina.canRun(r: Regiment, balance: Balance): boolean
	if GunNames.isCarried(r.gun) then
		return false -- (four men with a mortar between them)
	end
	return r.stamina >= balance.stamina.minRun
end

-- The Pace order. Returns whether the regiment runs now.
function Stamina.order(r: Regiment, run: boolean, balance: Balance): boolean
	r.running = run and Stamina.canRun(r, balance)
	return r.running
end

-- The speed multiplier for a march (not a charge, which has its own speeds).
function Stamina.paceMult(r: Regiment, balance: Balance): number
	return if r.running then 1 else balance.stamina.walk
end

function Stamina.step(state: BattleState, r: Regiment, dt: number)
	local s = state.balance.stamina
	if r.strength <= 0 then
		r.stamina, r.running = Stamina.FULL, false
		return
	end
	local own = if r.role == "Cavalry" then s.horse else s
	local spend = 0
	local charge = r.charge
	if r.brawl ~= nil or state.inMelee[r.id] then
		spend = own.fight
	elseif charge ~= nil then
		spend = if charge.runFrom ~= nil then own.charge else 0
	elseif r.marching and r.moraleState == "Broken" then
		spend = 0
	elseif r.marching and r.running then
		spend = s.run
	end
	if spend > 0 then
		r.stamina = math.max(0, r.stamina - spend * r.stats.stamina * Arsenal.load(r, state.balance) * dt)
		if r.stamina <= 0 then
			r.running = false -- blown: back to the walk
		end
	else
		local gain = if r.marching or charge ~= nil then own.walkGain else own.restGain
		r.stamina = math.min(Stamina.FULL, r.stamina + gain * dt)
	end
end

return Stamina
