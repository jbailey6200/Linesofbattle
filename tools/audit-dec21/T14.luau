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
print("T14 waypoints") do local m=IM.new(1) IM.setRegimentPosition(m,{x=0,z=0}) local t=0
 for k=1,5 do t+=10 IM.pointerDown(m,{x=0,y=0},{x=0,z=0},{kind="own",regimentId=1},t) IM.pointerMove(m,{x=50,y=0},{x=0,z=k*20}) for _,i in IM.pointerUp(m,{x=0,z=k*20},{kind="ground"},true,t+1) do if i.order then print("  shift-drag",k,"append",i.order.append) end end end end
