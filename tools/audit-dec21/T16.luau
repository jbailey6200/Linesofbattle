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
print("T16 perf 8v8") do local regs={} for sd=1,2 do for k=1,8 do local role=k<=4 and "Line" or k<=5 and "Light" or k<=7 and "Cavalry" or "Artillery" table.insert(regs,L((sd-1)*8+k,sd,(k-4.5)*115,sd==1 and 0 or 400,sd==1 and 0 or math.pi,{role=role,strength=role=="Line" and 80 or role=="Light" and 40 or role=="Cavalry" and 30 or 20,guns=role=="Artillery" and 5 or nil})) end end
 for _,grid in {false,true} do local g=nil if grid then g=Grid.new(160,120,10,-800,-600) for j=40,80 do for i=60,75 do Grid.setCell(g,i,j,"wood") end end end
 local s=new(regs,{grid=g}) s.ai=AIPlanner.hook{AIPlanner.new(1,1),AIPlanner.new(2,1)} local mx,t0,over=0,os.clock(),0 for i=1,1800 do local c=os.clock() Battle.step(s) local d=os.clock()-c mx=math.max(mx,d) if d>0.016 then over+=1 end end print(string.format("  grid %s mean %.2f ms max %.1f ms, ticks over 16ms: %d",tostring(grid),(os.clock()-t0)/1800*1000,mx*1000,over)) end end
