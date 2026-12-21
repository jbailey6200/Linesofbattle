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
print("T17 endless cavalry run") do local s=new{L(1,1,0,0,0,cav),L(2,2,0,110,0,{role="Cavalry",strength=30})} s.regiments[2].autoCountercharge=false
 for _,sp in {false,true} do s=new{L(1,1,0,0,0,cav),L(2,2,0,110,0,cav)} s.regiments[2].autoCountercharge=false local run=0 Battle.order(s,1,{kind="Charge",targetId=2}::any)
 for i=1,300 do s.regiments[2].z+=3.2 if sp and i%20==0 then Battle.order(s,1,{kind="Charge",targetId=2}::any) end Battle.step(s) if s.regiments[1].charging then run+=1 end end print("  reissue",sp,"seconds at charge speed",run/10) end end
