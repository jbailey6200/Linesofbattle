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
print("T20 artillery target order") do local s=new{L(1,1,0,0,0,{role="Artillery",strength=20,guns=5}),L(2,2,-60,200,math.pi),L(3,2,60,260,math.pi)} for _,r in s.regiments do r.holdFire=r.id~=1 end Battle.order(s,1,{kind="Target",targetId=3}::any) local c={} for i=1,600 do for _,e in Battle.step(s) do if e.kind=="RoundShot" then c[e.to]=(c[e.to] or 0)+1 end end end print("  shots at assigned 3:",c[3] or 0,"at 2:",c[2] or 0) end
