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
print("T9 square")
do local s=new{L(1,1,0,0,0,cav),L(2,2,0,110,math.pi)} s.regiments[2].holdFire=true Battle.order(s,1,{kind="Charge",targetId=2}::any)
 local done=false for i=1,60 do local r=s.regiments[1] if not done and r.charge and 110-r.z<10 then Battle.order(s,2,{kind="Formation",formation="Square"}::any) done=true end
 for _,e in Battle.step(s) do if e.kind=="Charge" then print("  t",s.time,e.what,"dist",math.floor(110-r.z)) end end end print("  horse left",s.regiments[1].strength)
 local s2=new{L(1,1,0,0,0),L(2,2,0,55,math.pi)} s2.regiments[2].holdFire=true Battle.order(s2,1,{kind="Charge",targetId=2}::any) Battle.step(s2) Battle.order(s2,1,{kind="Formation",formation="Square"}::any) for i=1,20 do Battle.step(s2) end print("  square charging?",s2.regiments[1].formation,s2.regiments[1].charging,"z",s2.regiments[1].z) end
