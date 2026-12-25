"""Sword against bayonet and sword against sword (Jeremy, Dec 25), added to scenes.SC: a role's sword version is `<role>_s`.
The blade goes through ride.py's sword clips (along.solve_key), so a new grip there only needs a new export.
In the scenes for two and three on one every role has both versions, with the same moments and the same place of
contact: any mix of swords and bayonets fits together."""
import numpy as np, ride, scenes as Q
from scenes import SC, st, part, turned, w, SIDE
from rig import *
SH=(-1.40,-.60,-.12); FWD=(-1.10,.02,-.98); AFT=(-1.48,-.48,.48)     # his left hand: by the scabbard, thrown forward, thrown back
def ss(dz=0,**k): return st(dz,**{**dict(yaw=22,waist=(-7,4,0),head=(-2,0),footR=(.46,-3,-.66),footL=(-.42,-3,.58),footYawR=4,footYawL=42,poleR=(1,-.6,.3),poleL=(-1,-.3,.5),root=(0,-.14,0)),**k})
def side(S,x,k=1):
    """The stance x studs to his right (off the line of the other's point); the feet go k of the way."""
    q=dict(S); q['root']=(S['root'][0]+x,*S['root'][1:])
    for f in('footR','footL'): q[f]=(S[f][0]+x*k,*S[f][1:])
    return q
def aside(K,X):
    """Keys of a move with the man off the line by X[i]; the hand goes half as far."""
    return [(k[0],side(k[1],x),(k[2][0]+x*.5,*k[2][1:]),k[3],k[4],(k[5][0]+x,*k[5][1:])) for k,x in zip(K,X)]
def sk(t,S,h,d,up=None,lh=SH,dz=0):
    """t, stance, hand, blade, the blade's back (None: away from the way the point travels, so a cut lands edge first), left
    hand. dz as in st, for the hands."""
    return (t,S,(h[0],h[1],h[2]+dz),tuple(nrm(np.array(d,float))),up,(lh[0],lh[1],lh[2]+dz))
def sturn(phi,k,dt=0):
    R=rot(Y,phi); v=lambda x:None if x is None else tuple(R@np.array(x,float)); S=turned(phi,(0,T(),k[1],w(0,0,0),w(0,0,0),'s'))[2]
    return (k[0]+dt,S,v(k[2]),v(k[3]),v(k[4]),v(k[5]))
def cut_(K,t0,t1,dt=0,phi=0): return [sturn(phi,k,dt) for k in K if t0-1e-6<=k[0]<=t1+1e-6]
UPR=(0,.82,.55)
def sg(t,dz=0,x=0): return sk(t,ss(dz,footR=(.46+x,-3,-.66),footL=(-.42+x,-3,.58),root=(x,-.14,0)),(1.10+x,.05,-1.55),(-.16,.55,-.82),UPR,dz=dz)
def held(K,t,by=.05):
    """The key at t twice: ride.py runs a sword on through its keys, so a blade that is stopped has to stand still."""
    i=min(range(len(K)),key=lambda i:abs(K[i][0]-t)); return K[:i+1]+[(K[i][0]+by,)+K[i][1:]]+K[i+1:]
MEET={('hand_sb_probe_a',1.24):(-.75,.3,.1),('hand_ss_exchange_a',1.70):(-.6,-.15,.25),('hand_ss_exchange_d',1.70):(-.6,.15,.25)}                   # (clip, second) -> how far the hand is moved so that the blades touch (meet.py)
def add(scene,role,K):
    n='hand_%s_%s'%(scene,role); K=sorted(K,key=lambda k:k[0]); tip=[np.array(k[2])+2.9*np.array(k[3]) for k in K]; CL=[]
    for i,k in enumerate(K):
        by=next((v for (c,t),v in MEET.items() if c==n and -.001<=k[0]-t<=.051),(0,0,0)); k=(*k[:2],tuple(np.array(k[2])+by),*k[3:])
        up=k[4]
        if up is None: d=tip[i]-tip[i-1]; up=tuple(-d) if np.linalg.norm(d)>.05 else (0,1,0)
        name='%s#%d'%(n,i); ride.R[name]=(k[1],k[2],k[3],up,k[5]); CL.append((k[0],name))
    ride.CL[n]=CL; SC.setdefault(scene,{})[role+'_s']=n
# ---- the moves -------------------------------------------------------------------------------------------------------
HIGH=((1.75,1.85,-.20),(.10,.72,.68)); OVER=((1.55,1.45,-1.20),(.02,.82,-.55))
# a cut from out of reach: two steps in, met at .46, thrown up, back out by .95
CUT=[sg(0), sk(.24,ss(-.3,root=(0,-.10,.10),waist=(2,-26,-5),head=(-2,4),footR=(.46,-3,-.9)),*HIGH,(0,-.68,.72),FWD,-.3),
 sk(.37,ss(-.8,root=(0,-.16,-.15),waist=(-10,-8,-4),footR=(.46,-3,-1.1)),*OVER,(0,.5,.8),SH,-.8),
 sk(.46,ss(-1.35,root=(0,-.28,-.36),waist=(-18,10,2),head=(6,0),footR=(.46,-3,-1.25)),(.95,.95,-2.05),(-.22,.22,-.93),None,AFT,-1.35),
 sk(.62,ss(-1.25,root=(0,-.22,-.15),waist=(-6,0,-3),head=(2,2),footR=(.46,-3,-1.15)),(1.25,1.05,-1.75),(.25,.80,-.55),UPR,SH,-1.25),
 sg(.95,-.5)]
CUT=held(aside(CUT,(0,-.75,-.9,-.7,-.4,0)),.46)
# the parry: across his front, met at .46, the other's weapon carried up and off to his left
PARRY=[sg(0), sk(.30,ss(root=(0,-.18,.10),waist=(-4,0,0)),(1.20,.05,-1.40),(-.10,.70,-.70),UPR,SH),
 sk(.46,ss(.35,root=(.42,-.20,.30),waist=(4,14,3),head=(0,-6),footR=(.75,-3,-.6)),(.95,.45,-1.50),(-.80,.42,-.42),(.2,.8,.5),AFT),
 sk(.62,ss(.25,root=(.30,-.18,.22),waist=(4,20,4),head=(0,-8),footR=(.75,-3,-.6)),(.45,.80,-1.45),(-.80,.60,-.10),(.3,.7,.5),AFT)]
PARRY=held(PARRY,.46)
# the run through: from .46, the point home at .66, wrenched out at 1.45
STAB=[sg(0), sk(.14,ss(-.3),(1.25,.25,-1.45),(.15,.70,-.70),UPR,SH,-.3),
 sk(.26,ss(-.7,root=(0,-.18,-.1),waist=(-8,14,2)),(.65,.35,-1.75),(-.55,.35,-.75),None,SH,-.7),
 sk(.46,ss(-1.25,root=(0,-.20,.10),waist=(-2,-30,0),head=(0,2),footR=(.46,-3,-.8)),(1.35,.25,-.55),(-.12,.04,-1),(0,1,0),FWD,-1.25),
 sk(.66,ss(-1.85,root=(0,-.36,-.45),waist=(-18,20,0),head=(8,0),footR=(.46,-3,-1.35)),(.75,.45,-2.35),(-.10,-.10,-1),(0,1,0),AFT,-1.85),
 sk(.84,ss(-2.0,root=(0,-.40,-.52),waist=(-22,24,0),head=(10,0),footR=(.46,-3,-1.40)),(.70,.35,-2.45),(-.08,-.10,-1),(0,1,0),AFT,-2.0),
 sk(1.18,ss(-2.0,root=(0,-.36,-.50),waist=(-20,22,0),head=(8,0),footR=(.46,-3,-1.40)),(.70,.35,-2.40),(-.08,-.10,-1),(0,1,0),AFT,-2.0),
 sk(1.45,ss(-1.55,root=(0,-.18,.25),waist=(4,-24,0),head=(2,0),footR=(.46,-3,-.9)),(1.35,.20,-.50),(-.05,.06,-1),(0,1,0),FWD,-1.55),
 sg(1.85,-.9), sk(2.5,ss(-.2,head=(-16,0)),(1.25,-.25,-1.35),(-.05,-.10,-1),(0,1,0),SH,-.2)]
STAB=aside(STAB,(0,.45,.6,.4,0,0,0,0,0,0))
# the cut that kills: his guard beaten aside at .26, a step inside it, down across him at .64
SLASH=[sg(0), sk(.12,ss(-.4),(1.40,.60,-1.45),(.25,.85,-.45),UPR,SH,-.4),
 sk(.26,ss(-.7,root=(0,-.18,-.12),waist=(-8,16,2)),(.65,.45,-1.85),(-.55,.30,-.78),None,SH,-.7),
 sk(.42,ss(-1.6,root=(0,-.12,.05),waist=(0,-22,-5),head=(-2,4)),(1.75,1.75,-.45),(.10,.80,.55),(0,-.6,.8),FWD,-1.6),
 sk(.54,ss(-2.0,root=(0,-.18,-.18),waist=(-10,-8,-4),footR=(.46,-3,-.9)),*OVER,(0,.5,.8),SH,-2.0),
 sk(.64,ss(-2.3,root=(0,-.32,-.42),waist=(-22,14,2),head=(6,0),footR=(.46,-3,-1.25)),(.85,.75,-2.10),(-.30,-.02,-.95),None,AFT,-2.3),
 sk(.80,ss(-2.3,root=(0,-.34,-.42),waist=(-24,34,3),head=(4,2),footR=(.46,-3,-1.25)),(-.12,-.28,-1.72),(-.72,-.50,-.48),None,AFT,-2.3),
 sk(1.05,ss(-2.2,root=(0,-.24,-.2),waist=(-14,24,2),head=(0,0),footR=(.46,-3,-1.0)),(.35,-.20,-1.70),(-.45,.05,-.88),(0,1,0),SH,-2.2),
 sg(1.6,-1.3), sk(2.3,ss(-.3,head=(-16,0)),(1.25,-.25,-1.35),(-.05,-.10,-1),(0,1,0),SH,-.3)]
SLASH=aside(SLASH,(0,.45,.65,.5,.2,0,0,0,0,0))
# deaths with the sword in hand: forward over his knees (the bayonet man's own fall), and flat on his back
_h={.70:((1.25,.10,-.95),(.55,.25,-.80)),.86:((1.35,-.25,-.95),(.50,-.10,-.85)),1.18:((1.35,-.55,-.75),(.35,-.60,-.70)),1.45:((1.30,-.70,-.45),(.30,-.55,-.78)),
    1.85:((1.35,-1.45,-.55),(.35,-.42,-.84)),2.25:((1.35,-1.45,-.50),(.35,-.42,-.84)),2.72:((1.50,-2.55,-1.75),(.35,-.05,-.93)),2.84:((1.50,-2.50,-1.78),(.35,-.05,-.93)),3.0:((1.50,-2.60,-1.78),(.35,-.04,-.93)),3.4:((1.50,-2.60,-1.78),(.35,-.04,-.93))}
FALL=[sk(k[0],k[2],*_h[round(k[0],2)],(0,1,0),k[4][1]) for k in SC['kill_thrust']['d'] if k[0]>.65]
_b={1.12:((1.45,.55,-.90),(.65,.55,-.50)),1.40:((1.75,-.30,.15),(.80,.45,-.30)),1.66:((1.80,-2.45,1.25),(.75,.10,-.60)),1.78:((1.80,-2.50,1.25),(.75,.05,-.62)),2.05:((1.80,-2.62,1.2),(.75,.0,-.62)),3.4:((1.80,-2.62,1.2),(.75,.0,-.62))}
BACK=[sk(k[0]-.42,k[2],*_b[round(k[0],2)],(0,1,0),k[4][1]) for k in SC['kill_butt']['d'] if k[0]>1.05]
OPEN=[sg(0), sk(.18,ss(root=(0,-.16,.04)),(.80,.25,-1.60),(-.38,.55,-.74),UPR,SH), sk(.25,ss(root=(0,-.16,.04)),(.80,.25,-1.60),(-.38,.55,-.74),UPR,SH),                                  # his guard is beaten aside
 sk(.32,ss(root=(.02,-.16,.06),waist=(-2,-6,0)),(1.35,.10,-1.45),(.35,.60,-.70),UPR,SH),
 sk(.44,ss(root=(.08,-.18,.14),waist=(2,-26,-4),head=(0,8)),(1.80,.20,-.80),(.85,.35,-.35),UPR,(-1.2,-.1,-.7))]
def lone(K,name): SC[name]=K
def scene(name,seconds,contacts,kill=None,down=None,from_=0):
    d=dict(seconds=seconds,contacts=contacts)
    if kill: d.update(kill=kill,down=down)
    if from_: d['from']=from_
    SC[name]=d
# ---- sword (a) against bayonet (d) -------------------------------------------------------------------------------------
over=Q.at((.80,1.05,-1.25),(-4.3,2.75,-2.1),(0,.1,1))                                                                # the musket held up across, to catch a cut
def brace(dz,p,y=-.2): return Q.push(dz-.3,p,y,0,-.75,.8)
scene('sb_press',3.2,[.46,1.02])
SC['sb_press']['d']=part('exchange','a',0,.60)+[Q.key(.84,Q.at((.80,.75,-1.05),(-3.4,3.4,-3.0),(0,.1,1)),brace(0,-4)),Q.key(1.02,over,brace(0,4,-.3),ease='hit'),Q.key(1.12,over,brace(.15,8,-.42),ease='out'),
 Q.key(1.34,Q.at((.80,.75,-2.35),(-4.3,2.6,-2.9),(0,.1,1)),brace(-.85,-20,-.2),ease='hit'),Q.key(1.52,Q.at((.80,.55,-1.95),(-3.6,2.9,-3.6),(0,.1,1)),brace(-.7,-12),ease='out'),Q.key(2.1,Q.at((.66,-.3,-.5),(.1,1.8,-6.3)),st(-.15,root=(0,-.18,0))),Q.key(2.7,Q.GUARD,Q.BREATH),Q.key(3.2,Q.GUARD,Q.ON)]
add('sb_press','a',PARRY+[sk(.80,ss(-1.3,root=(0,-.10,.05),waist=(2,-24,-5),head=(-2,4)),*HIGH,(0,-.68,.72),FWD,-1.3),sk(.92,ss(-2.0,root=(0,-.16,-.15),waist=(-8,-8,-4),footR=(.46,-3,-1.0)),*OVER,(0,.5,.8),SH,-2.0),
 sk(1.02,ss(-2.4,root=(0,-.26,-.32),waist=(-16,8,2),head=(4,0),footR=(.46,-3,-1.2)),(1.0,1.45,-1.85),(-.22,.12,-.95),None,AFT,-2.4),sk(1.12,ss(-2.4,root=(0,-.28,-.34),waist=(-18,8,2),head=(4,0),footR=(.46,-3,-1.2)),(1.0,1.40,-1.80),(-.20,.18,-.95),(0,1,0),AFT,-2.4),
 sk(1.34,ss(-2.0,root=(.05,-.12,.25),waist=(16,-10,-6),head=(12,6),footR=(.46,-3,-.6),footL=(-.42,-3,.95)),(1.45,1.35,-.95),(.25,.90,-.20),UPR,(-1.3,.1,-.7),-2.0),
 sk(1.62,ss(-.9,root=(.05,-.24,.2),waist=(4,-8,-4),head=(4,2),footL=(-.42,-3,.95)),(1.30,.35,-1.20),(.05,.80,-.55),UPR,SH,-.9),sg(2.2,-.1),sg(3.2)])
# the bayonet man keeps him off: a jab beaten to one side, then one to the other
scene('sb_probe',2.8,[.46,1.24])
SC['sb_probe']['d']=part('exchange','a',0,.60)+[Q.key(.96,Q.at((.72,-.25,.0),(-.4,1.2,-6.0)),st(-.15,root=(0,-.2,.18),waist=(-2,-26,0))),Q.key(1.24,Q.at((.46,.0,-1.0),(-.1,.5,-7.1)),st(-.15,root=(0,-.32,-.36),yaw=-24,waist=(-18,6,0),head=(8,0),footL=(-.36,-3,-1.3)),ease='hit'),
 Q.key(1.38,Q.at((.50,.1,-.95),(-1.7,1.2,-6.8)),st(-.15,root=(-.04,-.30,-.34),yaw=-20,waist=(-14,14,4),head=(6,-6),footL=(-.36,-3,-1.3)),ease='out'),Q.key(1.85,Q.at((.64,-.3,-.35),(-.1,1.6,-6.3)),Q.ON),Q.key(2.4,Q.GUARD,Q.BREATH),Q.key(2.8,Q.GUARD,Q.ON)]
add('sb_probe','a',PARRY+[sk(.98,ss(.35,root=(0,-.18,.05),waist=(-4,10,0)),(.75,.45,-1.55),(-.45,.70,-.55),UPR,SH,.35),sk(1.24,ss(.45,root=(0,-.2,.08),waist=(-2,-10,-2)),(1.25,.15,-1.45),(-.05,.55,-.85),(-.5,.6,.5),AFT,.45),
 sk(1.38,ss(.45,root=(.05,-.2,.06),waist=(0,-22,-3)),(1.65,.20,-1.15),(.45,.55,-.70),(-.5,.6,.5),AFT,.45),sg(1.9,.3),sg(2.8)])
scene('sb_kill_cut',3.0,[.26,.64],.64,1.24); add('sb_kill_cut','a',SLASH+[sg(3.0)])
SC['sb_kill_cut']['d']=part('kill_thrust','d',0,.60)+[(*k[:5],k[5]) for k in part('kill_butt','d',1.12,3.4,-.42)]
SC['sb_kill_cut']['d'][-1]=(3.0,)+SC['sb_kill_cut']['d'][-1][1:]
scene('sb_kill_stab',3.4,[.26,.66],.66,2.72); add('sb_kill_stab','a',STAB+[sg(3.4)]); SC['sb_kill_stab']['d']=SC['kill_thrust']['d']
# the swordsman runs on to the bayonet
scene('bs_kill',3.4,[.66],.66,2.72); SC['bs_kill']['a']=SC['kill_thrust']['a']
add('bs_kill','d',[sg(0),sk(.24,ss(-.2,root=(0,-.12,.05),waist=(2,-22,-5),head=(-2,4)),*HIGH,(0,-.68,.72),FWD,-.2),sk(.52,ss(-.35,root=(0,-.14,-.05),waist=(0,-18,-4),head=(0,4)),(1.70,1.80,-.45),(.10,.85,.45),(0,-.5,.8),FWD,-.35)]+FALL)
# ---- sword against sword -------------------------------------------------------------------------------------------------
scene('ss_exchange',3.2,[.46,1.08,1.70])
add('ss_exchange','a',CUT[:-1]+cut_([sk(k[0],{**k[1],**{n:(k[1][n][0],k[1][n][1],k[1][n][2]-1.15) for n in('root','footR','footL')}},k[2],k[3],k[4],k[5],-1.15) for k in PARRY[1:]],.3,.62,.62)+
 [sk(1.48,ss(-1.35,root=(0,-.14,.02),waist=(-2,34,4),head=(0,-8)),(-.10,1.10,-1.45),(-.70,.66,.25),(0,1,.3),AFT,-1.35),sk(1.70,ss(-1.5,root=(0,-.26,-.3),waist=(-14,2,0),head=(4,0),footR=(.46,-3,-1.1)),(.55,.40,-2.10),(-.30,.10,-1),None,FWD,-1.5),
 sk(1.86,ss(-1.4,root=(0,-.2,-.1),waist=(-6,-12,-2),footR=(.46,-3,-1.0)),(1.55,.40,-1.60),(.40,.45,-.80),UPR,SH,-1.4),sg(2.4,-.5),sg(3.2)])
add('ss_exchange','d',PARRY+[sk(.84,ss(-.2,root=(0,-.10,.10),waist=(2,-26,-5),head=(-2,4)),*HIGH,(0,-.68,.72),FWD,-.2),sk(.97,ss(-.35,root=(0,-.16,-.15),waist=(-10,-8,-4),footR=(.46,-3,-.9)),*OVER,(0,.5,.8),SH,-.35),
 sk(1.08,ss(-.4,root=(0,-.28,-.36),waist=(-18,10,2),head=(6,0),footR=(.46,-3,-1.2)),(.95,.95,-2.05),(-.22,.22,-.93),None,AFT,-.4),sk(1.24,ss(-.3,root=(0,-.22,-.1),waist=(-6,0,-3),head=(2,2),footR=(.46,-3,-1.0)),(1.25,1.05,-1.70),(.25,.80,-.55),UPR,SH,-.3),
 sk(1.54,ss(.1,root=(0,-.18,.08)),(1.15,.15,-1.50),(-.10,.75,-.65),UPR,SH,.1),sk(1.70,ss(.15,root=(0,-.2,.12),waist=(0,-14,-3)),(1.35,.10,-1.45),(-.15,.72,-.68),(-.6,.5,.5),SH,.15),sk(1.86,ss(.15,root=(.04,-.18,.1),waist=(2,-24,-4)),(1.70,.20,-1.05),(.35,.80,-.50),(-.6,.5,.5),SH,.15),
 sg(2.4,.1),sg(3.2)])
# hilts locked, face to face, till one throws the other off
def lk(t,dz,p,x=0,y=0,lh=(-.9,.35,-1.35)): return sk(t,ss(dz,root=(0,-.26,0),waist=(p,14,0),head=(8,0),footR=(.46,-3,-.95),footL=(-.42,-3,.95)),(.16+x,.60+y,-1.30),(-.42,.86,-.22),(.3,.4,.85),lh,dz)
scene('ss_lock',3.0,[.42])
add('ss_lock','a',[sg(0),sk(.22,ss(-1.0,waist=(-4,-8,-2)),(1.45,.95,-1.30),(.05,.92,-.35),UPR,SH,-1.0),lk(.42,-2.0,-14),lk(.8,-1.75,-8,0,.05),lk(1.2,-2.2,-20,0,.1),lk(1.5,-2.0,-13),lk(1.72,-2.6,-26,.1,.2,(-.8,.5,-2.0)),
 sk(1.95,ss(-2.2,waist=(-14,6,0),footR=(.46,-3,-.9)),(1.0,.55,-1.90),(-.25,.70,-.65),UPR,SH,-2.2),sg(2.5,-.8),sg(3.0)])
add('ss_lock','d',[sg(0),sk(.22,ss(-1.0,waist=(-4,-8,-2)),(1.45,.95,-1.30),(.05,.92,-.35),UPR,SH,-1.0),lk(.42,-2.0,-14),lk(.8,-2.25,-20,0,.05),lk(1.2,-1.8,-6),lk(1.5,-2.0,-14),lk(1.72,-1.45,10,.05,.2),
 sk(1.95,ss(-.6,root=(.05,-.16,.3),waist=(18,-12,-8),head=(14,8),footL=(-.42,-3,.95)),(1.65,1.05,-.60),(.45,.85,-.05),UPR,(-1.5,.3,-.6),-.6),sk(2.25,ss(.35,root=(.03,-.26,.15),waist=(2,-6,-4),footL=(-.42,-3,.9)),(1.30,.30,-1.25),(.0,.75,-.62),UPR,SH,.35),sg(2.65,.1),sg(3.0)])
scene('ss_kill_cut',3.0,[.26,.64],.64,1.24); add('ss_kill_cut','a',SLASH+[sg(3.0)]); add('ss_kill_cut','d',OPEN+[k if k[0]<2.9 else (3.0,)+k[1:] for k in BACK])
scene('ss_kill_stab',3.4,[.26,.66],.66,2.72); add('ss_kill_stab','a',STAB+[sg(3.4)]); add('ss_kill_stab','d',OPEN+FALL)
# ---- the sword versions of two and three on one ---------------------------------------------------------------------------
look=lambda t,phi=0:sturn(phi,sk(t,ss(head=(-14,0)),(1.20,-.20,-1.40),(-.05,-.05,-1),(0,1,0),SH))
g_=lambda t,phi=0,x=0:sturn(phi,sg(t,0,x))
near_=aside(PARRY,(0,0,-.22,-.22,-.15))            # with a third man behind his shoulder he gives less ground
P2=[*cut_(PARRY,0,.62),g_(.92,30),*cut_(near_,.30,.62,1.0,SIDE)]
add('press_two','a',CUT+[g_(1.5),g_(2.2,0,-.25),g_(3.0)]); add('press_two','b',[g_(0),g_(.6,0,.35)]+cut_(CUT,.2,.95,1.0)+[g_(3.0)])
add('press_two','d',P2+[g_(2.05,SIDE),g_(2.55,30),g_(3.0)])
add('kill_two','a',CUT+[g_(1.5),look(2.4),g_(3.8)]); add('kill_two','b',[g_(0),g_(.35,0,.35)]+cut_(STAB,.46,2.5,.4)+[g_(3.8)])
add('kill_two','d',cut_(PARRY,0,.62)+[g_(.96,34)]+cut_(FALL,.7,3.4,.4,40))
add('press_three','a',CUT+[g_(1.5),g_(2.2,0,-.25),g_(4.0)]); add('press_three','b',[g_(0),g_(.6,0,.35)]+cut_(CUT,.2,.95,1.0)+[g_(3.0,0,.25),g_(4.0)])
add('press_three','c',[g_(0),g_(.7,0,-.3),g_(1.5),g_(2.0,0,.2)]+cut_(CUT,.2,.95,2.2)+[g_(4.0)])
add('press_three','d',P2+[g_(1.95,SIDE),g_(2.2,0)]+cut_(PARRY,.30,.62,2.2,-SIDE)+[g_(3.25,-SIDE),g_(3.6,-35),g_(4.0)])
add('kill_three','a',CUT+[g_(1.5),g_(2.2,0,-.25),look(3.4),g_(4.8)]); add('kill_three','b',[g_(0),g_(.6,0,.35)]+cut_(CUT,.2,.95,1.0)+[g_(2.6),look(3.4),g_(4.8)])
add('kill_three','c',[g_(0),g_(.7,0,-.3),g_(1.35,0,.1)]+cut_(STAB,.46,2.5,1.4)+[g_(4.8)])
add('kill_three','d',P2+[g_(1.96,20)]+cut_(FALL,.7,3.4,1.4,0))
ride.LOOPS=(*ride.LOOPS,'hand_scene_guard')
IDLE={'hand_scene_guard':[sg(0),sk(1,ss(root=(0,-.17,0),waist=(-8,4,0)),(1.10,-.01,-1.55),(-.16,.57,-.80),(0,.78,.6),SH),sg(2)]}
for n,K in IDLE.items(): add('_',n,K); ride.CL[n]=ride.CL.pop('hand___'+n); IDLE[n]=n
del SC['_']
