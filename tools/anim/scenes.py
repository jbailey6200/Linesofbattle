"""Paired melee scenes (Jeremy Dec 25: "link the opposing model so each is a little scene in and of itself").

A scene is one clock and one clip per role. Every man stands on his own mark (MARKS: x, z, facing), and his
clip carries his steps, so the game only has to put the men on their marks and start both clips together.
Roles: a = the man who gets the better of it, d = the other. opp() turns a point in the other man's frame
into this man's, so a blade can be aimed at a chest. A role's sword version is `<role>_s` (sword_scenes.py). Same key format and solver as drill.py, plus:
- stance keys: tilt (pitch, roll of the whole body, for falls), step (lift of a foot that moves);
- an ease per key: how he comes INTO it: 's' smooth, 'hit' speeding up into a contact, 'out' slowing from one.
"""
import sys
import numpy as np, drill
from rig import *
from drill import mk, spot, slerp, G, F, FULL
D=7.4                     # studs between the two marks: a bayonet's lunge
TIP=7.72                  # studs from the butt to the bayonet's point
def opp(p): return (-p[0],p[1],-D-p[2])
S0=dict(root=(0,0,0),yaw=-32,waist=(-6,-14,0),head=(-2,0),footR=(.55,-3,.62),footL=(-.38,-3,-.55),footYawR=-48,footYawL=-8,
        footPitchR=0,footPitchL=0,poleR=(1,-.7,.6),poleL=(-.5,-1,0),tilt=(0,0))
def st(dz=0,**k):
    """A stance; dz moves the whole man along his facing (negative: forward)."""
    d=dict(S0); d.update(k)
    for n in('root','footR','footL'): x=d[n]; d[n]=(x[0],x[1],x[2]+dz)
    return d
def at(grip,point,up=(0,1,0)):
    """The musket held at `grip`, its point aimed at `point`."""
    return mk(grip,G,tuple(np.array(point,float)-np.array(grip,float)),up)
g=('m',G); f=('m',F); w=lambda *p:('w',p)
GUARD=at((.62,-.34,-.36),(.10,1.75,-6.3)); ON=st(root=(0,-.12,0))
BREATH=st(root=(0,-.17,.02),waist=(-8,-14,0))
END=lambda t:(t,GUARD,ON,g,f)

def key(t,M,S,r=g,l=f,ease='s'): return (t,M,S,r,l,ease)
SC={}
# ---- 1. thrust, parry, riposte, parry -------------------------------------------------------------
SC['exchange']=dict(seconds=2.8,contacts=[.46,1.42],a=[
 key(0,GUARD,ON),
 key(.28,at((.74,-.30,.16),(.10,1.1,-5.9)),st(root=(0,-.2,.22),waist=(-2,-26,0))),
 key(.46,at((.42,.05,-1.02),(.12,.55,-7.2)),st(root=(0,-.32,-.42),yaw=-24,waist=(-18,6,0),head=(8,0),footL=(-.36,-3,-1.35)),ease='hit'),
 key(.60,at((.50,.25,-1.0),(1.9,2.0,-6.7)),st(root=(.06,-.30,-.40),yaw=-30,waist=(-14,-6,-5),head=(6,8),footL=(-.36,-3,-1.35)),ease='out'),
 key(.95,at((.62,-.1,-.45),(.9,2.1,-6.2)),st(root=(0,-.16,.15),waist=(-4,-16,0),footL=(-.38,-3,-.45))),
 key(1.26,at((.66,-.2,-.25),(.5,1.9,-6.1)),st(.35,root=(0,-.22,.1),waist=(-2,-18,0))),
 key(1.42,at((.52,.1,-.62),(-1.3,2.3,-5.4)),st(.45,root=(0,-.2,.12),waist=(0,4,4),head=(0,-6)),ease='hit'),
 key(1.56,at((.46,.2,-.66),(-2.3,2.7,-4.9)),st(.45,root=(-.04,-.2,.1),waist=(-2,14,6),head=(0,-12)),ease='out'),
 key(1.95,at((.54,-.1,-.5),(-.6,2.0,-6.1)),st(.4,root=(0,-.16,0))),
 key(2.5,GUARD,BREATH), key(2.8,GUARD,ON)],
 d=[
 key(0,GUARD,ON),
 key(.30,at((.66,-.26,-.2),(.35,1.9,-6.1)),st(root=(0,-.2,.12),waist=(-2,-20,0),head=(2,0))),
 key(.46,at((.50,.08,-.64),(-1.25,2.2,-5.4)),st(root=(0,-.18,.16),waist=(0,4,4),head=(0,-6)),ease='hit'),
 key(.60,at((.44,.2,-.68),(-2.4,2.6,-4.8)),st(root=(-.05,-.18,.12),waist=(-2,16,6),head=(0,-12)),ease='out'),
 key(.86,at((.6,-.05,-.4),(-1.0,1.9,-5.9)),st(root=(0,-.2,.1),waist=(-2,-10,2))),
 key(1.16,at((.74,-.30,.16),(.1,1.0,-5.9)),st(root=(0,-.2,.22),waist=(-2,-28,0))),
 key(1.42,at((.42,.05,-1.02),(.1,.6,-7.5)),st(-.3,root=(0,-.34,-.42),yaw=-24,waist=(-20,8,0),head=(8,0),footL=(-.36,-3,-1.35)),ease='hit'),
 key(1.56,at((.52,.28,-1.05),(1.9,2.0,-7.0)),st(-.3,root=(.06,-.3,-.38),yaw=-30,waist=(-14,-6,-5),head=(6,8),footL=(-.36,-3,-1.35)),ease='out'),
 key(1.95,at((.62,-.1,-.45),(.8,2.0,-6.2)),st(root=(0,-.16,.1),waist=(-4,-16,0))),
 key(2.5,GUARD,BREATH), key(2.8,GUARD,ON)])
# ---- 2. muskets locked, a shoving match, thrown apart ----------------------------------------------
def lock(z,tw=0,h=0,lean=0): return at((.86,-.30+h,z-1.12),(-4.1,4.35+h,z-1.05+tw),(0,.1,1))
def push(dz,p=-14,y=-.3,r=0,fl=-1.0,fr=.95): return st(dz+.3,root=(0,y,0),yaw=-16,waist=(p,6,r),head=(10,0),footL=(-.42,-3,fl),footR=(.52,-3,fr),footYawR=-30)
SC['bind']=dict(seconds=3.0,contacts=[.42],a=[
 key(0,GUARD,ON),
 key(.22,at((.70,-.2,-.4),(-1.2,3.6,-5.0)),st(-.7,root=(0,-.2,0),waist=(-10,-14,0),footL=(-.38,-2.8,-1.0))),
 key(.42,lock(-2.45),push(-2.45),ease='hit'),
 key(.80,lock(-2.15,0,.05),push(-2.15,-10,-.34)),
 key(1.20,lock(-2.55,0,.1),push(-2.5,-18,-.36,3)),
 key(1.50,lock(-2.40,0,.05),push(-2.4,-13,-.42,-2)),
 key(1.72,lock(-3.05,0,.25),push(-2.75,-24,-.26,0,-1.2,1.2),ease='hit'),
 key(1.95,at((.7,.2,-3.6),(-2.6,3.6,-6.8)),push(-2.6,-16,-.24),ease='out'),
 key(2.45,at((.64,-.3,-1.5),(.1,1.7,-7.2)),st(-1.1,root=(0,-.16,0))),
 key(3.0,GUARD,ON)],
 d=[
 key(0,GUARD,ON),
 key(.22,at((.70,-.2,-.4),(-1.2,3.6,-5.0)),st(-.6,root=(0,-.2,0),waist=(-10,-14,0),footL=(-.38,-2.8,-.9))),
 key(.42,lock(-2.45),push(-2.45),ease='hit'),
 key(.80,lock(-2.75,0,.05),push(-2.7,-18,-.32,3)),
 key(1.20,lock(-2.35,0,.05),push(-2.35,-8,-.38)),
 key(1.50,lock(-2.50,0,.05),push(-2.45,-14,-.38,2)),
 key(1.72,lock(-1.80,0,.35),push(-1.95,8,-.26,-3),ease='hit'),
 key(1.95,at((.9,.35,-1.6),(-2.2,5.2,-3.2)),st(-.9,root=(.05,-.2,.35),yaw=-20,waist=(16,-6,-8),head=(14,8),footR=(.6,-3,.9),footL=(-.4,-2.75,-.2)),ease='out'),
 key(2.20,at((.85,.05,-.5),(-.8,3.8,-4.6)),st(.35,root=(.05,-.28,.2),waist=(4,-14,-5),head=(4,4),footR=(.6,-3,1.0),footL=(-.4,-3,-.3))),
 key(2.60,at((.66,-.3,-.3),(.1,1.8,-6.2)),st(.15,root=(0,-.2,.05))),
 key(3.0,GUARD,ON)])
# ---- 3. the kill: beats the musket aside, runs him through, wrenches free ---------------------------
SC['kill_thrust']=dict(seconds=3.4,contacts=[.26,.66],kill=.66,a=[
 key(0,GUARD,ON),
 key(.14,at((.60,-.1,-.45),(1.0,2.2,-6.1)),st(root=(0,-.16,.02),waist=(-4,-22,0))),
 key(.26,at((.52,-.02,-.6),(-.7,1.5,-6.2)),st(-.1,root=(0,-.2,0),waist=(-6,-2,2)),ease='hit'),
 key(.46,at((.74,-.28,.05),(.0,.5,-6.0)),st(-.2,root=(0,-.26,.2),waist=(-2,-28,0))),
 key(.66,at((.40,.0,-1.12),(-.1,-.25,-7.3)),st(-.35,root=(0,-.38,-.45),yaw=-22,waist=(-22,10,0),head=(10,0),footL=(-.36,-3,-1.45)),ease='hit'),
 key(.82,at((.38,-.02,-1.42),(-.1,-.35,-7.65)),st(-.55,root=(0,-.42,-.5),yaw=-20,waist=(-24,12,0),head=(12,0),footL=(-.36,-3,-1.45),footR=(.55,-3,.75)),ease='out'),
 key(1.18,at((.38,.06,-1.40),(-.1,-.40,-7.6)),st(-.55,root=(0,-.38,-.48),yaw=-20,waist=(-22,12,0),head=(10,0),footL=(-.36,-3,-1.45),footR=(.55,-3,.75))),
 key(1.45,at((.74,-.1,.1),(.1,.35,-6.2)),st(-.2,root=(0,-.2,.3),waist=(6,-22,0),head=(2,0),footL=(-.38,-3,-.9)),ease='hit'),
 key(1.75,at((.68,-.3,.0),(.1,.9,-6.2)),st(.1,root=(0,-.16,.1),waist=(-4,-18,0))),
 key(2.4,at((.64,-.36,-.3),(.1,-.4,-6.3)),st(root=(0,-.14,0),head=(-22,4))),
 key(3.4,GUARD,ON)],
 d=[
 key(0,GUARD,ON),
 key(.18,at((.62,-.3,-.4),(.2,1.8,-6.2)),st(root=(0,-.16,.04))),
 key(.26,at((.66,-.22,-.45),(1.0,1.9,-6.1)),st(root=(.02,-.16,.04),waist=(-4,-20,0)),ease='hit'),
 key(.42,at((.85,-.1,-.5),(3.4,1.7,-4.9)),st(root=(.08,-.18,.1),waist=(0,-34,-4),head=(0,10)),ease='out'),
 key(.60,at((.86,-.15,-.5),(3.0,1.8,-5.0)),st(root=(.06,-.2,.12),waist=(-2,-32,-4),head=(-2,14))),
 key(.70,at((.95,-.3,-.75),(3.3,1.2,-5.2)),st(root=(0,-.12,.42),yaw=-14,waist=(-34,-4,0),head=(-22,0),footL=(-.42,-3,-.35),footR=(.5,-3,.55),footYawR=-25),g,w(-.15,-.35,-1.15),ease='hit'),
 key(.86,at((1.1,-.75,-1.0),(3.6,-.9,-5.6)),st(root=(0,-.08,.62),yaw=-8,waist=(-46,4,0),head=(-26,0),footL=(-.42,-2.95,-.2),footR=(.5,-3,.7),footYawR=-20),g,w(-.15,-.42,-1.05),ease='out'),
 key(1.18,at((1.35,-1.75,-1.3),(4.2,-2.9,-6.2)),st(root=(0,-.16,.62),yaw=-8,waist=(-42,0,3),head=(-8,0),footL=(-.42,-3,-.2),footR=(.5,-3,.7),footYawR=-20),w(.45,-.55,-.95),w(-.2,-.45,-1.05)),
 key(1.45,mk((1.6,-2.85,-1.6),G,(.55,-.02,-1),(1,.15,.2)),st(root=(0,-.22,.40),yaw=-6,waist=(-30,0,-4),head=(-16,6),footL=(-.42,-3,-.3),footR=(.5,-3,.7),footYawR=-15),w(.35,-.62,-.62),w(-.25,-.50,-.68),ease='hit'),
 key(1.85,mk((1.6,-2.88,-1.6),G,(.55,-.02,-1),(1,.15,.2)),st(root=(0,-.70,.20),yaw=-4,waist=(-20,0,4),head=(-20,-6),footL=(-.45,-2.75,1.1),footR=(.48,-2.75,1.1),footYawR=-6,footYawL=4,footPitchR=-70,footPitchL=-70),w(.32,-1.10,-.70),w(-.25,-.98,-.72),ease='hit'),
 key(2.25,mk((1.6,-2.88,-1.6),G,(.55,-.02,-1),(1,.15,.2)),st(root=(-.04,-.74,.16),yaw=-4,waist=(-8,4,-7),head=(10,10),footL=(-.45,-2.75,1.1),footR=(.48,-2.75,1.1),footYawR=-6,footYawL=4,footPitchR=-70,footPitchL=-70),w(.32,-1.05,-.68),w(-.25,-.98,-.72)),
 key(2.72,mk((1.6,-2.88,-1.6),G,(.55,-.02,-1),(1,.15,.2)),st(root=(-.25,-1.62,-.55),yaw=6,tilt=(-80,0),waist=(-3,4,4),head=(-70,30),footL=(-.55,-2.75,1.05),footR=(.45,-2.75,1.1),footYawR=-6,footYawL=6,footPitchR=-80,footPitchL=-80,poleR=(1,.4,0),poleL=(-1,.4,0)),w(1.35,-2.72,-1.9),w(-1.35,-2.72,-2.3),ease='hit'),
 key(2.84,mk((1.6,-2.88,-1.6),G,(.55,-.02,-1),(1,.15,.2)),st(root=(-.25,-1.55,-.58),yaw=6,tilt=(-80,0),waist=(1,4,4),head=(-62,32),footL=(-.55,-2.75,1.1),footR=(.45,-2.75,1.15),footYawR=-6,footYawL=6,footPitchR=-80,footPitchL=-80,poleR=(1,.4,0),poleL=(-1,.4,0)),w(1.35,-2.72,-1.9),w(-1.35,-2.72,-2.3),ease='out'),
 key(3.0,mk((1.6,-2.88,-1.6),G,(.55,-.02,-1),(1,.15,.2)),st(root=(-.25,-1.65,-.58),yaw=6,tilt=(-84,0),waist=(-2,4,4),head=(-74,34),footL=(-.55,-2.78,1.15),footR=(.45,-2.78,1.2),footYawR=-6,footYawL=6,footPitchR=-84,footPitchL=-84,poleR=(1,.4,0),poleL=(-1,.4,0)),w(1.35,-2.75,-1.9),w(-1.35,-2.75,-2.3)),
 key(3.4,mk((1.6,-2.88,-1.6),G,(.55,-.02,-1),(1,.15,.2)),st(root=(-.25,-1.65,-.58),yaw=6,tilt=(-84,0),waist=(-2,4,4),head=(-74,34),footL=(-.55,-2.78,1.15),footR=(.45,-2.78,1.2),footYawR=-6,footYawL=6,footPitchR=-84,footPitchL=-84,poleR=(1,.4,0),poleL=(-1,.4,0)),w(1.35,-2.75,-1.9),w(-1.35,-2.75,-2.3))])

# ---- 4. the kill with the butt: parries, steps inside, and the other goes over on his back -----------
GND=mk((1.75,-2.88,-1.2),G,(.35,-.02,-1),(1,.15,.2))      # a dropped musket on the grass
def back(y,z,p,h,**k): return st(root=(.05,y,z),yaw=-14,tilt=(p,0),waist=(4,0,0),head=(h,-10),footYawR=-14,footYawL=-10,**k)
SC['kill_butt']=dict(seconds=3.4,contacts=[.36,1.02],kill=1.02,a=[
 key(0,GUARD,ON),
 key(.22,at((.66,-.26,-.2),(.35,1.9,-6.1)),st(root=(0,-.2,.12),waist=(-2,-20,0))),
 key(.36,at((.50,.08,-.64),(-1.25,2.2,-5.4)),st(root=(0,-.18,.1),waist=(0,4,4),head=(0,-6)),ease='hit'),
 key(.52,mk((.55,.0,-1.5),G,(-.45,1,-.35),(0,.2,1)),st(-1.0,root=(0,-.2,0),waist=(-4,-10,0),footL=(-.38,-3,-1.0),footR=(.55,-3,.3))),
 key(.80,mk((.72,.25,-3.2),G,(-.08,.75,.55),(0,.2,1)),st(-2.9,root=(0,-.2,.1),yaw=-40,waist=(0,-30,0),footL=(-.38,-3,-.8),footR=(.55,-3,.75)),l=('m',G+1.0*MS)),
 key(1.02,mk((.30,1.05,-4.75),G,(.30,.10,.95),(0,-1,.1)),st(-3.65,root=(0,-.2,-.1),yaw=8,waist=(-12,26,0),head=(4,0),footR=(.5,-3,-.55),footYawR=-15,footL=(-.42,-3,-.1)),l=('m',G+1.0*MS),ease='hit'),
 key(1.16,mk((-.05,1.0,-4.85),G,(.65,.10,.75),(0,-1,.1)),st(-3.65,root=(0,-.2,-.15),yaw=14,waist=(-12,34,0),head=(0,-10),footR=(.5,-3,-.55),footYawR=-15,footL=(-.42,-3,-.1)),l=('m',G+1.0*MS),ease='out'),
 key(1.60,mk((.62,.0,-3.4),G,(-.30,1,-.2),(0,.2,1)),st(-2.7,root=(0,-.14,0),head=(-20,0))),
 key(2.10,at((.64,-.36,-1.5),(.1,-.5,-7.6)),st(-1.2,root=(0,-.14,0),head=(-20,0))),
 key(2.80,GUARD,ON), key(3.4,GUARD,ON)],
 d=[
 key(0,GUARD,ON),
 key(.18,at((.74,-.30,.16),(.10,1.1,-5.9)),st(root=(0,-.2,.22),waist=(-2,-26,0))),
 key(.36,at((.42,.05,-1.02),(.12,.55,-7.2)),st(root=(0,-.32,-.42),yaw=-24,waist=(-18,6,0),head=(8,0),footL=(-.36,-3,-1.35)),ease='hit'),
 key(.50,at((.50,.25,-1.0),(2.3,2.0,-6.5)),st(root=(.06,-.30,-.40),yaw=-30,waist=(-14,-6,-5),head=(6,8),footL=(-.36,-3,-1.35)),ease='out'),
 key(.80,at((.80,.1,-.6),(3.0,2.2,-5.4)),st(root=(.06,-.22,-.05),yaw=-30,waist=(4,-20,-4),head=(8,6),footL=(-.38,-3,-.9))),
 key(1.00,at((.84,.1,-.5),(3.2,2.4,-5.2)),st(root=(.06,-.2,.1),yaw=-28,waist=(8,-18,-4),head=(12,4),footL=(-.38,-3,-.6))),
 key(1.12,at((1.1,.2,-.5),(5.0,2.6,-3.6)),back(-.18,.45,12,48,footL=(-.42,-3,-.45),footR=(.55,-3,.62)),g,w(-1.3,.5,-.9),ease='hit'),
 key(1.40,mk((1.5,-1.2,-.7),G,(.5,.2,-1),(1,.15,.2)),back(-.55,1.15,42,62,footL=(-.42,-2.75,-.75),footR=(.55,-3,.35)),w(1.7,-.5,.6),w(-1.6,-.4,.4)),
 key(1.66,GND,back(-1.55,1.6,84,84,footL=(-.45,-2.35,-.75),footR=(.55,-2.7,-.45),footPitchL=30,footPitchR=20),w(1.8,-2.6,1.3),w(-1.75,-2.6,1.5),ease='hit'),
 key(1.78,GND,back(-1.46,1.62,82,78,footL=(-.45,-2.3,-.75),footR=(.55,-2.6,-.45),footPitchL=30,footPitchR=20),w(1.8,-2.65,1.3),w(-1.75,-2.65,1.5),ease='out'),
 key(2.05,GND,back(-1.55,1.62,86,86,footL=(-.55,-2.75,-.75),footR=(.70,-2.78,-.62),footPitchL=70,footPitchR=60),w(1.8,-2.75,1.2),w(-1.75,-2.75,1.4)),
 key(3.4,GND,back(-1.55,1.62,86,86,footL=(-.55,-2.75,-.75),footR=(.70,-2.78,-.62),footPitchL=70,footPitchR=60),w(1.8,-2.75,1.2),w(-1.75,-2.75,1.4))])

# ---- two and three on one ---------------------------------------------------------------------------
SIDE=75                   # degrees round the lone man the second (his left) and third (his right) stand
MARK={'a':0,'b':SIDE,'c':-SIDE}
def turned(phi,k,dt=0):
    """A key played facing phi degrees to the left, dt later."""
    R=rot(Y,phi); v=lambda x:tuple(R@np.array(x,float)); t,M,S,r,l,e=k; S=dict(S)
    for n in('root','footR','footL','poleR','poleL'): S[n]=v(S[n])
    for n in('yaw','footYawR','footYawL'): S[n]=S[n]+phi
    S['head']=(S['head'][0],S['head'][1]+phi); h=lambda x:('w',v(x[1])) if x[0]=='w' else x
    return (t+dt,T(R@M.R,R@M.p),S,h(r),h(l),e)
def part(name,role,t0,t1,dt=0,phi=0): return [turned(phi,k,dt) for k in SC[name][role] if t0-1e-6<=k[0]<=t1+1e-6]
def idle(t,phi=0): return turned(phi,key(t,GUARD,BREATH))
def prowl(t,x=.35): return key(t,at((.62+x,-.36,-.36),(.10,1.3,-6.3)),st(root=(x,-.2,0),footR=(.55+x,-3,.62),footL=(-.38+x,-3,-.55)))
on=lambda t:key(t,GUARD,ON)
# He keeps two off: parries the front man, turns, parries the flank.
SC['press_two']=dict(seconds=3.0,contacts=[.46,1.46],a=part('exchange','a',0,.95)+[idle(1.5),prowl(2.2,-.25),on(3.0)],
 b=[on(0),prowl(.6)]+part('exchange','a',0,.95,1.0)[1:]+[on(3.0)],
 d=part('exchange','d',0,.60)+[turned(30,key(.92,at((.6,-.05,-.4),(-1.0,1.9,-5.9)),ON))]+part('exchange','d',.30,.60,1.0,SIDE)+[idle(2.05,SIDE),turned(30,key(2.55,GUARD,ON)),on(3.0)])
# He parries the front man and the one on his flank runs him through before he can turn.
SC['kill_two']=dict(seconds=3.8,contacts=[.46,1.06],kill=1.06,a=part('exchange','a',0,.95)+[idle(1.5),key(2.4,at((.64,-.36,-.3),(.1,-.2,-6.3)),st(root=(0,-.14,0),head=(-16,0))),on(3.8)],
 b=[on(0),prowl(.35)]+part('kill_thrust','a',.46,3.4,.4),
 d=part('exchange','d',0,.60)+[turned(22,key(.90,at((.62,-.1,-.45),(-.6,2.0,-5.9)),ON)),turned(34,key(1.02,at((.70,-.15,-.5),(.8,1.9,-5.9)),ON))]+part('kill_thrust','d',.70,3.4,.4,40))
# Three round him: he turns from one to the next, always a parry behind.
SC['press_three']=dict(seconds=4.0,contacts=[.46,1.46,2.66],a=SC['press_two']['a'][:-1]+[idle(3.0),on(4.0)],b=SC['press_two']['b'][:-1]+[prowl(3.0,.25),on(4.0)],
 c=[on(0),prowl(.7,-.3),idle(1.5),prowl(2.0,.2)]+part('exchange','a',0,.95,2.2)[1:]+[on(4.0)],
 d=SC['press_two']['d'][:-3]+[idle(1.95,SIDE),turned(0,key(2.2,at((.6,-.1,-.4),(.4,2.2,-5.9)),ON))]+part('exchange','d',.30,.60,2.2,-SIDE)+[idle(3.25,-SIDE),turned(-35,key(3.6,GUARD,ON)),on(4.0)])
SC['kill_three']=dict(seconds=4.8,contacts=[.46,1.46,2.06],kill=2.06,a=part('exchange','a',0,.95)+[idle(1.5),prowl(2.2,-.25),key(3.4,at((.64,-.36,-.3),(.1,-.2,-6.3)),st(root=(0,-.14,0),head=(-16,0))),on(4.8)],
 b=[on(0),prowl(.6)]+part('exchange','a',0,.95,1.0)[1:]+[idle(2.6),key(3.4,at((.64,-.36,-.3),(.1,-.2,-6.3)),st(root=(0,-.14,0),head=(-16,0))),on(4.8)],
 c=[on(0),prowl(.7,-.3),prowl(1.35,.1)]+part('kill_thrust','a',.46,3.4,1.4),
 d=part('press_two','d',0,1.60)+[turned(35,key(1.90,at((.62,-.1,-.45),(.2,2.0,-5.9)),ON)),turned(10,key(2.02,at((.70,-.15,-.5),(.8,1.9,-5.9)),ON))]+part('kill_thrust','d',.70,3.4,1.4,0))

for n_,f_ in (('kill_butt',.36),('kill_two',.46),('kill_three',1.46)): SC[n_]['from']=f_   # a death comes in here: the blow lands within .7 s
for n_,f_ in (('kill_thrust',2.72),('kill_butt',1.66),('kill_two',3.12),('kill_three',4.12)): SC[n_]['down']=f_   # his body is on the grass
IDLE={'scene_guard':[key(0,GUARD,ON),key(1,GUARD,BREATH),key(2,GUARD,ON)]}   # on guard between scenes
EASE={'s':smooth,'hit':lambda u:u**2.2,'out':lambda u:1-(1-u)**2.4}
def frame(name,role,t):
    """One man of a scene at t: (world parts, pose) in his own mark's frame, like drill.frame."""
    K=IDLE[name] if name in IDLE else SC[name][role]
    if isinstance(K,str): ride.cur[0]=K; return ride.frame(min(max(t,0),ride.CL[K][-1][0]))[:2]   # a sword's
    t=min(max(t,0),K[-1][0])
    i=max(j for j in range(len(K)) if K[j][0]<=t+1e-9); a=K[i]; b=K[min(i+1,len(K)-1)]
    u=0 if b[0]==a[0] else (t-a[0])/(b[0]-a[0]); e=float(EASE[b[5]](min(1,max(0,u))))
    M=T(slerp(a[1].R,b[1].R,e),a[1].p*(1-e)+b[1].p*e)
    p=drill.lerpS(a[2],b[2],e); p['M']=M
    for n in('footR','footL'):   # a foot that travels is lifted
        q=np.array(b[2][n])-np.array(a[2][n]); d=np.hypot(q[0],q[2])
        if d>.3 and a[2]['tilt']==(0,0)==b[2]['tilt'] and b[2]['root'][1]>-.6: p[n]=(p[n][0],p[n][1]+min(.32,d*.3)*np.sin(np.pi*e),p[n][2])
    tl=p['tilt']; LT=T(rot(Y,p['yaw'])@rot(X,tl[0])@rot(Z,tl[1]),np.array([0,-.8,0])+np.array(p['root'])); v=p['waist']
    _,_,c0,c1=MOT['Waist']; UT=LT*c0*T(rot(Y,v[1])@rot(X,v[0])@rot(Z,v[2]))*c1.inv()
    for n,ix in(('rh',3),('lh',4)): p[n]=spot(a[ix],M,UT)*(1-e)+spot(b[ix],M,UT)*e
    return solve(p),p
def world(role,W):
    """A man's parts in the scene's frame: d stands at the origin facing -Z, a faces him from D studs off."""
    if role[0]=='d': return W
    R=T(rot(Y,MARK[role[0]]))*T(rot(Y,180),(0,0,-D)); return {k:R*v for k,v in W.items()}
BLADE=3.05                # studs from the middle of the hand to a foot sabre's point, about
def seg(M,sword=False):
    if sword: return M.pt((0,0,0)),M.pt((0,0,-BLADE+.24))
    return M.pt(AX+np.array([0,0,3.08*MS])),M.pt(AX+np.array([0,0,3.08*MS-TIP]))
ROLES=('a','b','c','d','a_s','b_s','c_s','d_s')
def last(n,r): K=SC[n][r]; return ride.CL[K][-1][0] if isinstance(K,str) else K[-1][0]
def gap(P,Q):
    """Shortest distance between two muskets (segments)."""
    s=np.linspace(0,1,60)[:,None]; A=P[0]*(1-s)+P[1]*s; B=Q[0]*(1-s)+Q[1]*s; return np.linalg.norm(A[:,None]-B[None],axis=2).min()
sys.modules.setdefault("scenes",sys.modules[__name__])
import ride, sword_scenes   # (adds the sword's scenes and roles to SC)
IDLE.update(sword_scenes.IDLE)
if __name__=='__main__':
    for n,s in SC.items():
        if len(sys.argv)>1 and sys.argv[1] not in n: continue
        roles=[r for r in ROLES if r in s]
        for r in roles:
            assert abs(last(n,r)-s['seconds'])<1e-6,(n,r,last(n,r))
            if r.endswith('_s'): continue
            assert all(x[0]<y[0] for x,y in zip(s[r],s[r][1:])),(n,r)
            bad=[(t,p) for t,p in((t,frame(n,r,t)[1]) for t in np.arange(0,s['seconds']+.01,.05)) if max(p['missR'],p['missL'])>.12 and not s.get('kill')]
            if bad: print(n,r,'hand misses:',' '.join('%.2f:R%.2f,L%.2f'%(t,p['missR'],p['missL']) for t,p in bad[:6]))
        arm=lambda r,t:seg(world(r,frame(n,r,t)[0])['Musket'],r.endswith('_s'))
        for d in roles:
            if d[0]!='d': continue
            for f in roles:
                if f[0]=='d': continue
                g_=[(t,gap(arm(f,t),arm(d,t))) for c in s['contacts'] for t in(c-.03,c,c+.03)]; print('%-13s %-4s on %-4s'%(n,f,d),'weapons apart at each contact:',' '.join('%.2f'%min(x[1] for x in g_[3*i:3*i+3]) for i in range(len(s['contacts']))))
