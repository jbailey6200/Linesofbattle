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
print("T6 volley into friend's melee")
do local s=new{L(1,1,0,0,0),L(2,2,0,2,math.pi),L(3,1,-130,2,math.pi/2)} s.regiments[3].assignedTargetId=2 local n,k=0,0
 for i=1,600 do for _,e in Battle.step(s) do if e.kind=="Volley" and e.from==3 and e.to==2 and s.inMelee[2] and s.inMelee[1] then n+=1 k+=e.hits end end end print("  volleys into melee",n,"kills",k) end
