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
local Morale=require("../../src/shared/Sim/Morale") local Dis=require("../../src/shared/Sim/Disorder")
print("T10 cap") do local s=new{L(1,1,0,0,0),L(2,2,0,30,0)} local r=s.regiments[2] Dis.set(r,0,5) print("  one volley costs",Morale.fireLoss(r,1,{kills=20,band="Rear"},0,B)*Dis.morale(r,0,B),"cap",B.clamps.volleyMoraleMax) end
print("T21 stale fire-by-command after a rout")
do local s=new{L(1,1,0,0,0),L(2,2,0,190,math.pi)} s.regiments[2].holdFire=true s.regiments[1].holdFire=true for i=1,60 do Battle.step(s) end
 Battle.order(s,1,{kind="FireNow"}::any) Battle.step(s) print("  commandFireAt",s.regiments[1].commandFireAt) s.regiments[1].morale=5 Battle.step(s) s.regiments[1].x=0 local first
 for i=1,600 do for _,e in Battle.step(s) do if e.kind=="MoraleState" and e.regiment==1 then print("  ",s.time,e.state,"pending",s.regiments[1].commandFireAt) end end end end
