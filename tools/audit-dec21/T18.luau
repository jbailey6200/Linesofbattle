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
print("T18 melee id bias") do local w={0,0} for seed=1,400 do local s=new({L(1,1,0,0,0),L(2,2,0,3,math.pi)},{seed=seed}) for i=1,3000 do Battle.step(s) local a,b=s.regiments[1],s.regiments[2] if a.moraleState=="Broken" or a.strength<20 then w[2]+=1 break elseif b.moraleState=="Broken" or b.strength<20 then w[1]+=1 break end end end print("  wins id1/id2",w[1],w[2]) end
