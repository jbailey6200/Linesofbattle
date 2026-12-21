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
print("T5 AI guns, shots in 300 s")
for _,sc in {"1line","3line"} do local regs={} local n=sc=="1line" and 1 or 3
 for k=1,n do table.insert(regs,L(k,1,(k-(n+1)/2)*115,0,0)) table.insert(regs,L(10+k,2,(k-(n+1)/2)*115,400,math.pi)) end table.insert(regs,L(20,1,0,-60,0,{role="Artillery",strength=20,guns=5}))
 local shots,N=0,3 for seed=1,N do local s=new(regs,{seed=seed}) s.ai=AIPlanner.hook{AIPlanner.new(1,seed),AIPlanner.new(2,seed)}
 for i=1,3000 do for _,e in Battle.step(s) do if e.kind=="RoundShot" or e.kind=="Canister" then shots+=1 end end end if seed==1 then for _,r in s.regiments do print("    ",r.id,r.role,math.floor(r.x),math.floor(r.z),r.strength,r.moraleState) end end end
 print("  ",sc,"gun shots per battle",shots/N) end
