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
print("T3 AI horse near a routed regiment")
do local s=new({L(1,1,0,0,0,cav),L(2,2,0,90,0)},{spawns={[1]={x=0,z=-400},[2]={x=0,z=90}}})
 local p=AIPlanner.new(1,3) p.log={} ; s.ai=AIPlanner.hook{p}
 s.regiments[2].morale=5
 local c={} for i=1,1200 do for _,e in Battle.step(s) do if e.kind=="Charge" then c[e.what]=(c[e.what] or 0)+1 end end end
 print("  target",s.regiments[2].moraleState,s.regiments[2].strength,"horse",AIPlanner.actionOf(p,1),s.regiments[1].x,s.regiments[1].z) for k,v in c do print("  ",k,v) end print("  "..table.concat(p.log::any,"; ")) end
