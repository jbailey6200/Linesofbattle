local S="../../src/shared/Sim/"
local Battle=require("../../src/shared/Sim/Battle")
local B=require("../../src/server-storage/Balance") :: any
local Charge=require("../../src/shared/Sim/Charge")
local Melee=require("../../src/shared/Sim/Melee")
local Sim=require("../../src/shared/Sim/RegimentSim")
local Grid=require("../../src/shared/Sim/Grid")
local AIPlanner=require("../../src/shared/Sim/AIPlanner")
local IM=require("../../src/client/Input/InputMachine")
local Interp=require("../../src/shared/Net/Interpolation")
local function new(regs,extra) local c={seed=5,balance=B,regiments=regs} for k,v in extra or {} do c[k]=v end return Battle.new(c :: any) end
local function L(id,side,x,z,f,o) local t={id=id,side=side,strength=80,x=x,z=z,facing=f} for k,v in o or {} do t[k]=v end return t end
local cav={role="Cavalry",strength=30}
print("T22 broken charger reaching contact")
do local s=new{L(1,1,0,0,0,cav),L(2,2,0,60,math.pi)} s.regiments[2].holdFire=true
 Battle.order(s,1,{kind="Charge",targetId=2}::any) for i=1,12 do Battle.step(s) end s.regiments[1].morale=10
 for i=1,40 do for _,e in Battle.step(s) do if e.kind=="Charge" or e.kind=="MoraleState" then print("  ",s.time,e.kind,(e::any).regiment,(e::any).what or (e::any).state) end end end print("  enemy men left",s.regiments[2].strength,"morale",s.regiments[2].morale) end
