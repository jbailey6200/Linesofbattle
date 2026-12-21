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
print("T2 charge spam from the flank, vs single charge")
for _,spam in {false,true} do local tot,n,imp,left=0,30,0,0
 for seed=1,n do local s=new({L(1,1,-112,-2,math.pi/2,cav),L(2,2,0,0,0)},{seed=seed}) s.regiments[2].holdFire=true
 Battle.order(s,1,{kind="Charge",targetId=2}::any)
 local t0=nil
 for i=1,90 do 
  if spam and t0 and i%3==0 then Battle.order(s,1,{kind="Charge",targetId=2}::any) end
  for _,e in Battle.step(s) do if e.kind=="Charge" and e.what=="impact" then imp+=1 t0=t0 or i end end
  if t0 and i==t0+30 then tot+=80-s.regiments[2].strength end end end
 print("  spam",spam,"impacts/battle",imp/n,"mean killed within 3s of first impact",tot/n) end
