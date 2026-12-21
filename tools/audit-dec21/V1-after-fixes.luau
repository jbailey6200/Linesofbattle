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
local Cl=Interp
local Morale=require("../../src/shared/Sim/Morale")
local Disorder=require("../../src/shared/Sim/Disorder")
local Poses=require("../../src/client/Render/Poses")
print("V1 charge ordered while forming square")
do local s=new{L(1,1,0,0,0),L(2,2,0,60,math.pi)} for _,r in s.regiments do r.holdFire=true end
 Battle.order(s,1,{kind="Formation",formation="Square"}::any) for i=1,55 do Battle.step(s) end
 Battle.order(s,1,{kind="Charge",targetId=2}::any)
 for i=1,60 do for _,e in Battle.step(s) do if e.kind=="Charge" then print("  t",s.time,e.what) end end
 local r=s.regiments[1] if i%6==0 then print("   ",s.time,r.formation,"charging",r.charge~=nil,"z",r.z) end if r.charge==nil and i>1 then break end end end
local function engaged() local s=new{L(1,1,0,0,0),L(2,2,0,40,math.pi)} for _,r in s.regiments do r.holdFire=true end
 Battle.order(s,1,{kind="Move",x=0,z=120,facing=0}::any)
 for i=1,300 do Battle.step(s) if s.inMelee[1] then break end end Battle.step(s) return s end
print("V2 move order through the enemy once stopped at contact; V3 shift move out; V5 follow; plain withdraw")
for _,c in {{"through",{kind="Move",x=0,z=120,facing=0}},{"plain back",{kind="Move",x=0,z=-60,facing=0}},{"shift back",{kind="Move",x=0,z=-60,facing=0,append=true}}} do
 local s=engaged() local r=s.regiments[1] local z,m,n=r.z,r.morale,r.strength
 Battle.order(s,1,c[2]::any) Battle.step(s) print("  "..c[1],"start z",z,"men",n,"->",r.strength,"morale",m,"->",r.morale,"withdrawing",r.withdrawing)
 for i=1,200 do Battle.step(s) end print("     after 20 s z",r.z,"men",r.strength,r.moraleState,"enemy z",s.regiments[2].z) end
print("V10 breaks while forming square")
do local s=new{L(1,1,0,0,0),L(2,2,0,300,math.pi)} local r=s.regiments[1] Battle.order(s,1,{kind="Formation",formation="Square"}::any) for i=1,10 do Battle.step(s) end r.morale=0 for i=1,60 do Battle.step(s) end print("  ",r.moraleState,r.formation,"z",r.z) end
print("V4 real clock function, server loses time at t=5")
for _,lost in {0,0.3,0.7,1.0} do local off=nil local out={} local bt=0
 for i=1,300 do local now=i*0.1 bt=if now<=5 then now else now-lost
  if not(now>5 and now<=5+lost) then off=Interp.clockOffset(off,now+0.05+(i%3)*0.01,bt) end
  if i==50 or i==60 or i==80 or i==120 or i==300 then table.insert(out,string.format("t%d draw-server %.2f",i/10,(now+0.05-off-0.2)-bt)) end end
 print("  lost",lost,table.concat(out," | ")) end
print("V6 morale cap with disorder")
do local s=new{L(1,1,0,0,0),L(2,2,0,60,math.pi)} local r=s.regiments[1] Disorder.set(r,0,10) print("  ",Morale.fireLoss(r,2,{kills=40,band="Front"}::any,0,B)) end
print("V7 reload pose at the volley, by slot and age")
for _,age in {0.6,10,19.9} do local mn,mx=9,-9 for slot=1,80 do local a=Poses.sample("reload",age,slot,20).rs mn=math.min(mn,a) mx=math.max(mx,a) end print("   age",age,"arm",mn,mx) end
