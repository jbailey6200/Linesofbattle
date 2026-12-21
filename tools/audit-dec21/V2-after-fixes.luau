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
for _,c in {{45,50,{}},{110,30,cav}} do
 local s=new{L(1,1,0,0,0,c[3]),L(2,2,0,c[1],math.pi)} for _,r in s.regiments do r.holdFire=true end
 local r=s.regiments[1] local form=if r.role=="Cavalry" then "Column" else "Square"
 Battle.order(s,1,{kind="Formation",formation=form}::any) for i=1,c[2] do Battle.step(s) end
 print(r.role,"forming",r.formingTo,"until",r.formingUntil,"now",s.time)
 Battle.order(s,1,{kind="Charge",targetId=2}::any)
 for i=1,60 do local ev=Battle.step(s) for _,e in ev do if e.kind=="Charge" then print("  t",s.time,e.what,r.formation,"charging",r.charge~=nil,"z",r.z,"enemy men",s.regiments[2].strength) end end
  if r.formation==form and r.charge then print("  t",s.time,"now",form,"and still charging, z",r.z) break end end end
