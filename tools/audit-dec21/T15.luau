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
print("T15 player leaves on hold fire") do for _,h in {true,false} do local s=new{L(1,1,0,0,0),L(2,2,0,300,math.pi)} s.ai=AIPlanner.hook{AIPlanner.new(1,1),AIPlanner.new(2,1)} s.regiments[1].holdFire=h local a,b=0,0 for i=1,3000 do for _,e in Battle.step(s) do if e.kind=="Volley" then if e.from==1 then a+=1 else b+=1 end end end end print("  hold",h,"volleys",a,b) end end
