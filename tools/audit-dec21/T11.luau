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
print("T11 melee engaged")
do local function E(ax,az,af,ar) local s=new{L(1,1,ax,az,af,ar),L(2,2,0,0,0)} local a,b=s.regiments[1],s.regiments[2] local d1,w1=Melee.engaged(a,b,B) local d2,w2=Melee.engaged(b,a,B) return Melee.inContact(a,b,B),d1,w1,d2,w2,Melee.expected(a,b,99,B),Melee.expected(b,a,99,B) end
 print("  frontal",E(0,3,math.pi)) print("  flank",E(-53,-1,math.pi/2)) print("  rear",E(0,-9,0))
 local s=new{L(1,1,0,3,math.pi),L(2,2,0,0,0,{formation="Square"})} print("  square front",Melee.engaged(s.regiments[2],s.regiments[1],B))
 s=new{L(1,1,0,-55,0),L(2,2,0,0,0,{formation="Square"})} print("  square rear contact",Melee.inContact(s.regiments[1],s.regiments[2],B),Melee.engaged(s.regiments[2],s.regiments[1],B)) end
