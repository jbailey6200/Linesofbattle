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
print("T4 spent regiment pins + double tickets")
do local s=new{L(1,1,0,0,0),L(2,2,0,2,math.pi),L(3,2,0,120,math.pi)}
 local r2=s.regiments[2]; r2.breaks=2; r2.morale=5; s.regiments[3].holdFire=true
 Battle.step(s) print("  state",r2.moraleState,"left",r2.strength,"tickets",s.tickets[2])
 local vol=0 for i=1,1200 do for _,e in Battle.step(s) do if e.kind=="Volley" and e.from==1 then vol+=1 end end end
 print("  120s: victor volleys at the enemy in front",vol,"spent left",r2.strength,"tickets",s.tickets[2],"r3 strength",s.regiments[3].strength)
 local c=new{L(1,1,0,0,0),L(3,2,0,120,math.pi)} c.regiments[2].holdFire=true vol=0
 for i=1,1200 do for _,e in Battle.step(c) do if e.kind=="Volley" and e.from==1 then vol+=1 end end end print("  control without the spent regiment: volleys",vol)
end
