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
print("T13 clock after a 1 s hitch") do local h={} for k=1,3 do table.insert(h,{serverTime=9.7+k*0.1,regiments={{id=1,x=(9.7+k*0.1)*8,z=0,facing=0}}}) end
 for _,lost in {0,0.3,0.7} do local wall=10+lost local rt=wall-0.2 local p=(Interp.sample(h::any,rt)::any)[1] print("  lost",lost,"drawn x",p.x,"newest server x",80) end end
