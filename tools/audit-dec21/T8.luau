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
print("T8 unreachable")
do local g=Grid.new(40,40,10,-200,-200) for i=0,39 do Grid.setCell(g,i,20,"river") end
 local s=new({L(1,1,0,-60,0),L(2,2,0,1900,0)},{grid=g}) Battle.order(s,1,{kind="Move",x=0,z=100}::any)
 local inr=0 for i=1,300 do Battle.step(s) if Grid.terrainAt(g,s.regiments[1].x,s.regiments[1].z)=="river" then inr+=1 end end print("  z",s.regiments[1].z,"ticks in river",inr) end
