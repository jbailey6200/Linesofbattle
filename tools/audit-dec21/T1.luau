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
print("T1 broken charger")
do local s=new{L(1,1,0,0,0,cav),L(2,2,0,110,math.pi,{strength=80})}
 s.regiments[2].holdFire=true
 Battle.order(s,1,{kind="Charge",targetId=2} :: any) for i=1,5 do Battle.step(s) end
 local r=s.regiments[1]; r.morale=10
 for i=1,40 do local e=Battle.step(s) for _,x in e do if x.kind=="Charge" or x.kind=="MoraleState" then print(string.format("  t%.1f z=%.0f %s",s.time,r.z,x.kind),(x::any).regiment,(x::any).what or (x::any).state, r.moraleState) end end end
 print("  enemy left",s.regiments[2].strength)
end
