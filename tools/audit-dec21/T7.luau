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
print("T7 march through enemy line")
do local s=new{L(1,1,0,0,0),L(2,2,0,40,math.pi)} s.regiments[2].holdFire=true
 Battle.order(s,1,{kind="Move",x=0,z=120,facing=0}::any) for i=1,200 do Battle.step(s) end
 local r=s.regiments[1] print("  z after 20s",r.z,"str",r.strength,r.moraleState,"enemy z",s.regiments[2].z) end
