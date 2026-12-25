"""Cavalry's paired scenes (Jeremy, Dec 25: "cav charge animations with lance and sword and then the fight from horseback
against both"). One clock, one clip a role, as in scenes.py:
  r        a horseman, r_s with a sabre (clip ride_<scene>_r), r_l with a lance (lance_<scene>_r)
  d, d_s   the man on foot with a bayonet, or a sword (<scene>_d, hand_<scene>_d)
  q_s, q_l the other horseman in the rr_ scenes
Kinds: 'pass', the horse rides by at V and the man on foot stands on the rider's right, LANE from his line; the blow lands
at `contacts[0]`, when he is REACH ahead. 'halt', the horse stands and the man has his mark beside it. 'rr', two horsemen
halted right side to right side; 'rrpass', riding by each other.
The world is the man on foot's own frame (or q's, his root UP above the ground's man): he faces -Z.
The blades cross at a given place in space (thru), whatever the two men carry, so any mix fits."""
import sys, numpy as np, ride, scenes as Q, horse
from scenes import at, st, w, g, f, part, turned
from sword_scenes import ss, sk, sg, held, SH, FWD, AFT, UPR, BACK, FALL
from ride import s, REIN
from rig import *
UP=3.84; V=26.; LANE=2.7; REACH=dict(s=5.0,l=7.3); CON=.46; GRIP_L=T(None,(0,-.17,0))
SIDE=4.7; OFF=48.6; AWAY=6.4                       # riders side by side; where the man on foot stands from a halted horse
HALT=T(rot(Y,180+OFF),(0,UP,-AWAY)); BESIDE=T(rot(Y,180),(SIDE,0,0))
loc=lambda p,M=HALT: tuple(M.inv().pt(np.array(p,float)))      # a place in the man's frame, seen from the saddle
wor=lambda p,M=HALT: tuple(M.pt(np.array(p,float)))
def thru(h,p): return tuple(nrm(np.array(p,float)-np.array(h,float)))
SC={}; LAN={}
def scene(name,kind,seconds,contacts,kill=None,down=None,dead='d'): SC[name]=dict(kind=kind,seconds=seconds,contacts=contacts,**(dict(kill=kill,down=down,dead=dead) if kill else {}))
def sabre(name,role,K):
    """keys: t, stance, hand, blade, back of the blade or None (edge leads), left hand"""
    n='ride_%s_%s'%(name,role); CL=[]; tip=[np.array(k[2],float)+3*nrm(np.array(k[3],float)) for k in K]
    for i,k in enumerate(K):
        up=k[4]
        if up is None: d=tip[i]-tip[i-1]; up=tuple(-d) if np.linalg.norm(d)>.05 else (0,1,0)
        ride.R['%s#%d'%(n,i)]=(k[1],k[2],k[3],up,k[5] if len(k)>5 else REIN); CL.append((k[0],'%s#%d'%(n,i)))
    ride.CL[n]=CL; SC[name][role+'_s']=n
def lance(name,role,K):
    """keys: t, stance, hand, shaft, left hand, how far toward the point he holds it, ease"""
    n='lance_%s_%s'%(name,role); LAN[n]=[(*k,*(REIN,0,'s')[len(k)-4:]) for k in K]; SC[name][role+'_l']=n
def lanced(n,t):
    K=LAN[n]; t=min(max(t,0),K[-1][0]); i=max(j for j in range(len(K)) if K[j][0]<=t+1e-9); a=K[i]; b=K[min(i+1,len(K)-1)]; u=0 if a[0]==b[0] else max(0,(t-a[0])/(b[0]-a[0]))
    e=u*u*(2-u) if b[6]=='hit' else 1-(1-u)**2 if b[6]=='out' else u*u*(3-2*u); p=ride.lerpS(a[1],b[1],e); A,B=(ride.sab(k[2],k[3],(0,1,0) if abs(k[3][1])<.9 else (0,0,-1)) for k in(a,b))
    h=np.array(a[2])*(1-e)+np.array(b[2])*e; S=T(ride.slerp(A.R,B.R,e),h); p['rh']=h; p['lh']=np.array(a[4])*(1-e)+np.array(b[4])*e; p['M']=S; W=ride.solve(p)
    W['Musket']=T(S.R,W['RightHand'].pt((0,-.17,0))+S.R@np.array([0,0,a[5]*(1-e)+b[5]*e])); return W,p
def foot(name,K,KS):
    SC[name]['d']=K; n='hand_%s_d'%name; Q.sword_scenes.add('_'+name,'d',KS); ride.CL[n]=ride.CL.pop('hand__%s_d'%name); del Q.SC['_'+name]; SC[name]['d_s']=n
def frame(name,role,t):
    K=SC[name][role]
    if isinstance(K,str): return lanced(K,t) if K in LAN else (ride.cur.__setitem__(0,K),ride.frame(min(max(t,0),ride.CL[K][-1][0]))[:2])[1]
    keep=Q.SC.get(name); Q.SC[name]=SC[name]; W=Q.frame(name,role,t); Q.SC[name]=keep
    if keep is None: del Q.SC[name]
    return W
def place(name,role,t):
    """Where the root of the man in this role is in the world, and his horse's (gait, seconds) if he rides."""
    k=SC[name]['kind']; wp=role[-1]; dead=SC[name].get('dead')==role[0]; T0=SC[name]['contacts'][0]
    if role[0]=='d': return T(),None
    if k=='pass': z=-REACH[wp]+V*(t-T0); return T(rot(Y,180),(LANE,UP,z)),('gallop',z)
    if k=='halt': return HALT,('idle',t)
    if k=='rr': return (T(None,(0,UP,0)) if role[0]=='q' else T(rot(Y,180),(SIDE,UP,0))),('idle',t+(role[0]=='q')*2)
    z=V*(t-T0)-1.6
    return (T(None,(0,UP,-z)) if role[0]=='q' else T(rot(Y,180),(SIDE-.3,UP,z))),('gallop',z+(role[0]=='q')*5)
def world(name,role,t):
    """every part of the man (and 'Horse/<part>') in the world"""
    W=frame(name,role,t)[0]; M,h=place(name,role,t); O={}
    if h:
        H=horse.pose(h[0],h[1]/horse.STRIDE['gallop']*.6 if h[0]=='gallop' else h[1]); B=M*T(None,(0,-UP-3,0))*T(None,(0,0,-.417))
        for k,v in H.items(): O['Horse/'+k]=B*v
        M=M*T(None,H['Seat'].p-horse.pose('idle',0)['Seat'].p)                      # he goes up and down with the horse
    for k,v in W.items(): O[k]=M*v
    return O
# ==== the charge ========================================================================================================
LEAN=dict(root=(.02,.05,-.10),waist=(-22,8,-4),head=(16,-6)); LL=(-.62,-.45,-1.35)
RUN=(s(**LEAN),(1.35,.55,-2.15),(.04,-.10,-1),(0,1,0),LL)                                                          # sabre at the point
def ahead(t,wp,p=(0,.45,-.2),back=0): return (LANE+p[0]*-1,p[1]-UP,-REACH[wp]+V*(t-CON)-(p[2]+back))                # a place on the man, from the saddle, at t
# how far the man struck has been thrown back by t
def thrown(t): u=np.clip((t-CON)/.62,0,1); return 5.0*(1-(1-u)**2)
def after(t,wp,p=(0,.45,-.2)): q=ahead(t,wp,p); return (q[0],q[1]-.6*np.clip((t-CON)/.4,0,1),q[2]-thrown(t))
scene('pass_kill','pass',2.6,[.46],.46,1.0); scene('pass_miss','pass',2.2,[.46])
def ridepast(kill):
    K=[(0,*RUN)]; h=(1.55,.75,-.95); K.append((.22,s(root=(.05,-.02,-.02),waist=(-14,-20,-10),head=(6,8)),h,thru(h,ahead(.46,'s')),(0,1,0),REIN))
    S=lambda y,yaw,r=-26:s(root=(.12,-.06,-.10),waist=(y,yaw,r),head=(4,-6)); LH=(-.45,-.50,-1.05)
    if kill:
        h=(1.95,-.45,-2.0); K.append((.46,S(-32,10),h,thru(h,ahead(.46,'s')),(0,1,0),LH))
        for t,h,S_ in((.55,(2.15,-.60,-1.35),S(-30,-4)),(.66,(2.20,-.55,-.30),S(-24,-22)),(.78,(2.05,-.45,.75),S(-12,-40,-20))): K.append((t,S_,h,thru(h,after(t,'s')),(0,1,0),LH))
        K+=[(.95,s(root=(.05,-.02,0),waist=(-4,-34,-10),head=(-2,14)),(1.85,.10,.95),(.18,-.10,.98),(0,1,0),REIN)]
    else:
        p=ahead(.46,'s',(-.75,1.75,-1.3)); h=(1.95,.15,-1.75); K+=[(.46,S(-26,6),h,thru(h,p),None,LH),(.50,S(-26,6),h,thru(h,p),None,LH),(.64,S(-10,-24,-12),(1.95,1.15,-.55),(.35,.80,-.30),(0,-.3,.9),REIN),
            (.80,S(-6,-34,-10),(1.75,1.15,.45),(.25,.80,.45),(0,-.5,.8),REIN)]
    return K+[(1.35,s(waist=(-5,-13,-3),head=(-3,5)),(1.62,1.70,-.30),(.12,.90,.40),(0,-.40,.90),REIN),(SC['pass_kill' if kill else 'pass_miss']['seconds'],*RUN)]
for n in(1,0): sabre('pass_kill' if n else 'pass_miss','r',ridepast(n))
CO=(s(root=(0,.06,-.10),waist=(-22,10,0),head=(17,-6)),(1.30,-.25,-1.00),(0,-.05,-1),(-.22,-.45,-1.25))              # the lance couched
def lancepast(kill):
    S=lambda y,yaw,r=-14:s(root=(.08,-.04,-.12),waist=(y,yaw,r),head=(10,-4)); LH=(-.30,-.50,-1.2); h=(1.45,-.10,-.55); p=ahead(.46,'l'); K=[(0,*CO),(.24,S(-22,-8),h,thru(h,p),LH)]
    if kill:
        h=(1.70,-.30,-1.45); K.append((.46,S(-32,14),h,thru(h,p),LH,0,'hit'))
        for t,h,S_ in((.56,(1.95,-.40,-.95),S(-30,4)),(.66,(2.15,-.40,-.35),S(-24,-14)),(.78,(2.20,-.30,.45),S(-14,-32))): K.append((t,S_,h,thru(h,after(t,'l')),LH))
        K+=[(.96,s(waist=(-4,-36,-8),head=(-2,14)),(1.95,.05,.75),(.42,-.22,.88),REIN,0,'out'),(1.30,s(waist=(-4,-24,-4),head=(-2,8)),(1.85,.25,.10),(.62,.55,.40),REIN)]
    else:
        p=ahead(.46,'l',(-.75,1.75,-1.3)); h=(1.65,.0,-1.25); K+=[(.46,S(-26,10),h,thru(h,p),LH,0,'hit'),(.60,S(-12,-10,-8),(1.75,.55,-.75),(.34,.52,-.78),LH,0,'out'),(.85,s(waist=(-6,-22,-4),head=(0,8)),(1.80,.40,-.25),(.45,.70,-.40),REIN)]
    return K+[(1.8,s(waist=(-8,-10,0),head=(0,6)),(1.60,-.05,-.60),(.06,.62,-.78),REIN),(SC['pass_kill' if kill else 'pass_miss']['seconds'],*CO)]
for n in(1,0): lance('pass_kill' if n else 'pass_miss','r',lancepast(n))
# the man run through: braced, then carried off his feet and thrown on his back
def slid(k,d,dt=0,lift=0):
    t,M,S,r,l,e=k; v=np.array([0,lift,d]); S=dict(S)
    for n in('root','footR','footL'): S[n]=tuple(np.array(S[n])+v)
    h=lambda x:('w',tuple(np.array(x[1])+v)) if x[0]=='w' else x
    return (t+dt,T(M.R,M.p+v),S,h(r),h(l),e)
def slids(k,d,dt=0,lift=0):
    v=np.array([0,lift,d]); S=dict(k[1])
    for n in('root','footR','footL'): S[n]=tuple(np.array(S[n])+v)
    return (k[0]+dt,S,tuple(np.array(k[2])+v),k[3],k[4],tuple(np.array(k[5])+v))
KB=[k for k in Q.SC['kill_butt']['d'] if k[0]>1.05]                                        # struck, falling, on his back, a bounce, still
FLY=[(.52,.7,.12),(.74,2.6,.35),(.96,3.9,0),(1.06,4.4,0),(1.30,5.0,0),(2.6,5.0,0)]
BR=Q.key(.20,at((.66,-.15,-.55),(.30,2.6,-6.0)),st(root=(0,-.30,.12),waist=(-10,-16,0),head=(4,0))); BR2=Q.key(.44,at((.66,-.05,-.60),(.40,2.9,-5.8)),st(root=(0,-.34,.20),waist=(-6,-16,0),head=(8,0)))
foot('pass_kill',[Q.key(0,Q.GUARD,Q.ON),BR,BR2]+[slid(k,z,t-k[0],y) for k,(t,z,y) in zip(KB,FLY)],
 [sg(0),sk(.20,ss(root=(0,-.26,.10),waist=(-6,0,0)),(1.15,.40,-1.40),(-.20,.72,-.66),UPR,SH),sk(.44,ss(root=(0,-.32,.20),waist=(2,-6,0),head=(6,0)),(1.15,.85,-1.25),(-.35,.80,-.45),UPR,FWD)]+[slids(k,z,t-k[0],y) for k,(t,z,y) in zip(BACK,FLY)])
# the man who gets clear: weapon up to turn the point over him, thrown sideways off the horse's line, up again
C0=(-.75,1.75,-1.3)
def duck(x,y,p,r,**k): return dict(root=(x,y,.15),waist=(p,-10,r),head=(6,10),**k)
FL=dict(footR=(-.55,-3,.75),footL=(-2.1,-3,-.35)); FM=dict(footR=(-1.5,-3,.8),footL=(-2.9,-3,-.3))
foot('pass_miss',[Q.key(0,Q.GUARD,Q.ON),Q.key(.24,at((.55,.35,-.80),(-1.2,3.2,-5.2)),st(root=(-.25,-.30,.10),waist=(-6,-14,4),head=(6,0))),
 Q.key(.46,at((.10,1.20,-1.05),(-4.6,3.95,-2.4),(0,.1,1)),st(**duck(-1.0,-.55,-14,10,**FL)),ease='hit'),Q.key(.52,at((.10,1.12,-1.0),(-4.6,3.85,-2.4),(0,.1,1)),st(**duck(-1.1,-.62,-14,12,**FL))),
 Q.key(.72,at((-1.4,.35,-.7),(-6.2,3.0,-2.6),(0,.1,1)),st(**duck(-2.4,-.95,-26,20,**FM)),ease='out'),Q.key(1.05,at((-1.5,-.1,-.6),(-3.6,2.6,-5.4)),st(**duck(-2.3,-.55,-14,6,**FM))),
 Q.key(1.6,Q.shift(Q.GUARD,-1.0) if hasattr(Q,'shift') else at((-.38,-.34,-.36),(-.9,1.75,-6.3)),st(root=(-1.0,-.14,0),footR=(-.45,-3,.62),footL=(-1.38,-3,-.55))),Q.key(2.2,Q.GUARD,Q.ON)],
 [sg(0),sk(.24,ss(root=(-.25,-.26,.10)),(1.05,.75,-1.35),(-.40,.80,-.45),UPR,SH),sk(.46,ss(**duck(-1.0,-.50,-10,10,**FL)),(.35,1.45,-1.25),thru((.35,1.45,-1.25),C0),UPR,(-2.2,.2,-.6)),sk(.52,ss(**duck(-1.1,-.58,-10,12,**FL)),(.30,1.38,-1.2),thru((.30,1.38,-1.2),(-.8,1.65,-1.3)),UPR,(-2.3,.1,-.6)),
  sk(.72,ss(**duck(-2.4,-.95,-26,20,**FM)),(-1.1,.55,-1.3),(-.45,.70,-.55),UPR,(-3.9,-.7,-.6)),sk(1.05,ss(**duck(-2.3,-.55,-14,6,**FM)),(-1.2,.15,-1.4),(-.20,.70,-.70),UPR,(-3.7,-.6,-.1)),sg(1.6,0,-1.0),sg(2.2)])
# ==== the horse halted, a man on foot by its right shoulder ===============================================================
SIT=(s(waist=(-5,-13,-3),head=(-3,5)),(1.62,1.10,-.90),(.10,.86,-.50),UPR,REIN)                                     # sabre up, between moves
LSIT=(s(waist=(-8,-16,-3),head=(0,10)),(1.55,.35,-.30),thru((1.55,.35,-.30),loc((0,.9,-2.6))),REIN,1.0)              # lance shortened, its point at him
C1=wor((2.2,-1.1,-2.1)); C2=(.05,2.45,-1.25)                                                                        # his thrust beaten down; the rider's cut caught overhead
down_=lambda y,yaw,r=-22,x=.10:s(root=(x,-.05,-.08),waist=(y,yaw,r),head=(4,-8)); LH=(-.45,-.50,-1.05)
def cut(t,p,h=(2.0,.75,-1.75),S=None): return (t,S or down_(-22,-2),h,thru(h,p),None,LH)
def windup(t): return (t,s(waist=(-2,-18,-2),head=(-4,8)),(1.65,2.0,-.20),(.10,.80,.60),(0,-.6,.8),REIN)
def dead_stop(k,by=.05): return [k,(k[0]+by,*k[1:])]
def sweep(t,p,S=None): h=(1.75,.30,-1.05); return dead_stop((t,S or down_(-14,2,-16),h,thru(h,p),None,REIN))
def jab(t,p,h=(1.75,.25,-1.05),out=0,S=None,grip=.6): return (t,S or down_(-24,6,-14),h,thru(h,p),LH,grip,'hit')
def draw(t,p,grip=1.2): h=(1.55,.50,.25); return (t,s(waist=(-2,-30,-4),head=(0,16)),h,thru(h,p),REIN,grip)
scene('halt_press','halt',3.2,[.46,1.30])
sabre('halt_press','r',[(0,*SIT),(.24,s(waist=(-2,-16,-4),head=(0,8)),(1.75,1.05,-.55),(.50,.80,-.33),UPR,REIN)]+sweep(.46,loc(C1))+[(.70,down_(-10,-14,-14),(1.95,-.10,-.55),(.62,-.45,-.64),(0,.8,-.4),REIN),windup(1.08)]+dead_stop(cut(1.30,loc(C2)))
 +[(1.55,down_(-10,-10,-12),(1.85,1.15,-1.1),(.35,.82,-.45),UPR,REIN),(2.2,*SIT),(3.2,*SIT)])
lance('halt_press','r',[(0,*LSIT),(.24,s(waist=(-4,-18,-4),head=(0,10)),(1.60,.55,-.55),thru((1.60,.55,-.55),loc((-1.4,2.4,-2.2))),REIN,1.0),(.46,down_(-14,0,-14),(1.70,.25,-.85),thru((1.70,.25,-.85),loc(C1)),REIN,1.0,'hit'),
 (.64,down_(-12,-8,-14),(1.72,.15,-.75),thru((1.72,.15,-.75),loc((.9,.2,-2.6))),REIN,1.0,'out'),draw(1.02,loc((.1,2.0,-.9)),2.2),jab(1.30,loc(C2)),(1.55,down_(-12,-8,-10),(1.65,.75,-.55),thru((1.65,.75,-.55),loc((.4,3.6,-1.4))),REIN,1.0,'out'),(2.2,*LSIT),(3.2,*LSIT)])
def aim(gp,p,up=(0,1,0)): p=np.array(p,float); q=np.array(gp,float); return at(gp,tuple(q+(p-q)*3),up)
UPG=(.62,-.30,-.40); READY=at(UPG,(-1.5,3.0,-5.4)); RON=st(root=(0,-.14,0),head=(10,0),waist=(-2,-14,0))
RS=lambda t,x=0:sk(t,ss(root=(x,-.14,0),head=(10,0),waist=(-3,4,0)),(1.10+x,.30,-1.50),(-.14,.68,-.72),UPR)
OV=(.80,1.75,-1.05)                                                                                                    # both hands high, the musket across over his hat
foot('halt_press',[Q.key(0,READY,RON),Q.key(.26,at((.74,-.35,.10),(-1.5,2.4,-5.4)),st(root=(0,-.24,.20),waist=(0,-26,0),head=(8,0))),
 Q.key(.46,aim((.44,.45,-1.0),C1),st(root=(0,-.26,-.40),yaw=-24,waist=(-10,6,0),head=(14,0),footL=(-.36,-3,-1.35)),ease='hit'),Q.key(.62,at((.52,-.05,-.95),(2.3,-.6,-6.0)),st(root=(.04,-.30,-.36),yaw=-28,waist=(-16,-6,-5),head=(16,6),footL=(-.36,-3,-1.35)),ease='out'),
 Q.key(1.02,at((.80,.75,-.75),(-2.4,4.2,-4.0),(0,.1,1)),st(root=(0,-.22,.05),waist=(-2,-8,0),head=(12,0),footL=(-.38,-3,-.7))),
 Q.key(1.30,aim(OV,C2,(0,.1,1)),st(root=(0,-.34,.08),waist=(2,2,0),head=(12,0)),ease='hit'),Q.key(1.42,aim((.80,1.62,-1.0),(.05,2.3,-1.2),(0,.1,1)),st(root=(0,-.46,.14),waist=(4,2,0),head=(10,0)),ease='out'),
 Q.key(1.75,at((.72,.55,-.70),(-1.0,4.2,-4.8)),st(root=(0,-.2,.1),waist=(-2,-8,0),head=(10,0))),Q.key(2.5,READY,RON),Q.key(3.2,READY,RON)],
 [RS(0),sk(.26,ss(root=(0,-.18,.12),waist=(-4,-26,0),head=(8,0)),(1.45,.55,-.70),(-.10,.45,-.90),UPR,FWD)]+held([sk(.46,ss(-.8,root=(0,-.16,-.3),waist=(-8,14,0),head=(14,0),footR=(.46,-3,-1.1)),(.85,1.10,-2.0),thru((.85,1.10,-2.0),(C1[0],C1[1],C1[2]+.95)),(0,1,0),AFT,-.8)],.46)+
 [sk(.64,ss(-.7,root=(0,-.18,-.2),waist=(-8,-2,0),head=(12,2),footR=(.46,-3,-1.0)),(1.45,.25,-1.85),(.45,-.10,-.88),(0,1,0),SH,-.7),sk(1.02,ss(root=(0,-.18,0),waist=(-2,4,0),head=(12,0)),(1.25,1.20,-1.15),(-.45,.85,-.25),UPR,SH)]+held([sk(1.30,ss(root=(0,-.30,.10),waist=(2,8,0),head=(12,0)),(1.15,1.95,-1.05),thru((1.15,1.95,-1.05),C2),(0,.6,.8),AFT)],1.30)+
 [sk(1.62,ss(root=(0,-.2,.08),head=(10,0)),(1.25,1.10,-1.2),(.0,.90,-.42),UPR,SH),RS(2.4),RS(3.2)])
# the rider strikes the weapon aside and cuts (or runs) him down
scene('halt_kill','halt',3.0,[.28,.70],.70,1.24); HIT=(.10,1.05,-1.0); STEP=-.8
sabre('halt_kill','r',[(0,*SIT)]+sweep(.28,loc(C1),)[:1]+[(.44,down_(-10,-10,-10),(1.95,.75,-.40),(.75,.55,-.30),UPR,REIN),(.57,s(waist=(-4,-14,-6),head=(-4,6)),(1.70,1.95,-.45),(.12,.88,.45),(0,-.5,.85),REIN),
 (.70,down_(-30,-2,-28,.12),(2.10,-.10,-1.75),thru((2.10,-.10,-1.75),loc(HIT)),None,LH),(.80,down_(-33,-10,-30,.12),(2.15,-.75,-1.30),(.42,-.84,-.35),None,LH),(.95,down_(-20,-26,-20),(2.2,-.70,.10),(.30,-.60,.74),(0,.75,.6),LH),
 (1.45,s(waist=(-8,-18,-8),head=(-10,-8)),(1.72,.30,-.60),(.25,.50,-.80),UPR,REIN),(3.0,s(waist=(0,-4,0)),(1.50,-.40,-1.00),(.05,.92,-.38),(0,.38,.92),REIN)])
lance('halt_kill','r',[(0,*LSIT),(.28,down_(-12,0,-12),(1.68,.30,-.80),thru((1.68,.30,-.80),loc(C1)),REIN,1.0,'hit'),draw(.50,loc((-.3,1.3,-.6)),2.6),(.70,down_(-32,12,-20,.12),(1.95,-.25,-1.55),thru((1.95,-.25,-1.55),loc((0,.55,-.9))),LH,0,'hit'),
 (.80,down_(-33,14,-22,.12),(1.95,-.35,-1.60),thru((1.95,-.35,-1.60),loc((0,.1,-.45))),LH,0,'out'),(1.06,s(waist=(0,-30,-4),head=(-6,10)),(1.65,.35,.35),thru((1.65,.35,.35),loc((0,-1.2,.6))),REIN,.6),(1.7,s(waist=(-6,-14,-6),head=(-10,-4)),(1.6,.1,-.5),(.30,-.10,-.95),REIN,.4),(3.0,s(waist=(-2,0,0)),(1.72,-.42,-.98),(.03,1,.05),REIN,0)])
def by(K,dt): return [(k[0]+dt,*k[1:]) for k in K]
foot('halt_kill',[Q.key(0,READY,RON)]+[slid(k,STEP) for k in [Q.key(.17,at((.60,-.1,-.6),(-1.7,2.7,-5.4)),st(root=(0,-.18,-.05),waist=(-6,-8,0),head=(10,0))),Q.key(.28,aim((.52,.30,-.80),(C1[0],C1[1],C1[2]-STEP)),st(root=(0,-.2,-.12),waist=(-8,0,0),head=(12,0),footL=(-.36,-3,-.8)),ease='hit'),
 Q.key(.44,at((.80,-.15,-.6),(3.2,.3,-5.4)),st(root=(.06,-.24,0),waist=(-4,-30,-5),head=(12,14),footL=(-.36,-3,-.8)),ease='out'),Q.key(.62,at((.85,-.05,-.5),(3.2,1.2,-5.2)),st(root=(.05,-.26,.12),waist=(4,-24,-4),head=(18,8)))]+part('kill_butt','d',1.12,3.0,-.42)+[(3.0,)+Q.SC['kill_butt']['d'][-1][1:]]],
 [RS(0)]+[slids(k,STEP) for k in [sk(.18,ss(root=(0,-.16,0),waist=(-6,6,0),head=(10,0)),(1.0,.70,-1.65),(-.20,.55,-.80),UPR,SH),sk(.28,ss(root=(0,-.16,0),waist=(-6,6,0),head=(10,0)),(.95,.95,-1.70),thru((.95,.95,-1.70),(C1[0],C1[1],C1[2]-STEP)),UPR,SH),
 sk(.44,ss(root=(.06,-.20,.10),waist=(0,-24,-4),head=(12,8)),(1.75,.15,-.95),(.80,.10,-.55),UPR,FWD),sk(.60,ss(root=(.05,-.24,.14),waist=(4,-20,-4),head=(18,6)),(1.70,.30,-.80),(.70,.45,-.50),UPR,FWD)]+[k if k[0]<2.9 else (3.0,)+k[1:] for k in BACK]])
# the man on foot puts the cut by and runs his point up under the rider's arm; the rider goes out of the saddle on the far side
scene('halt_fall','halt',3.2,[.30,.72],.72,1.66,'r'); RIB=(.72,-.10,-.30); FARM=HALT
def spill(K,L):
    """struck at .72, he folds over his own side, slides off to his left and lies on his back (feet keep the saddle till .98)"""
    GY=-UP-1.55; lie=dict(yaw=62,tilt=(84,0),waist=(2,0,0),footYawR=62,footYawL=62)
    P=[(.72,s(root=(-.08,-.02,.05),waist=(-4,-8,14),head=(14,12)),(1.75,.75,-.30),(.55,.60,-.58),(-.55,-.10,-.95)),(.86,s(root=(-.22,-.04,.08),waist=(-22,4,24),head=(-20,14)),(1.35,.35,-.95),(.65,.05,-.75),(.45,-.25,-.75)),
       (1.12,s(root=(-.75,-.12,.12),waist=(-20,10,36),head=(-24,10),footR=(1.0,-1.9,-.55),footL=(-1.55,-2.5,-.40)),(.55,.0,-1.45),(.50,-.45,-.74),(-.75,-.90,-.95)),
       (1.40,st(root=(-2.1,-1.6,.25),yaw=20,tilt=(10,52),waist=(-14,0,14),head=(-10,10),footR=(-.6,-2.9,-.7),footL=(-2.0,-4.2,-.3),footYawR=20,footYawL=20,poleR=(1,.2,-.4),poleL=(-1,.2,-.4)),(-.9,-1.0,-1.1),(.60,-.30,-.74),(-3.3,-2.2,-.5)),
       (1.66,st(root=(-3.0,GY,.35),yaw=30,tilt=(20,78),waist=(-4,0,8),head=(-6,16),footR=(-1.0,GY-.5,-.5),footL=(-1.05,GY-.6,.6),footYawR=30,footYawL=30,poleR=(.3,1,-.2),poleL=(.3,1,-.2)),(-3.0,GY-.6,-1.7),(.75,-.02,-.66),(-4.2,GY-.8,-1.5)),
       (1.80,st(root=(-3.05,GY+.10,.35),yaw=30,tilt=(22,80),waist=(-2,0,4),head=(-2,14),footR=(-1.0,GY-.3,-.5),footL=(-1.05,GY-.5,.6),footYawR=30,footYawL=30,poleR=(.3,1,-.2),poleL=(.3,1,-.2)),(-3.0,GY-.6,-1.7),(.75,-.02,-.66),(-4.2,GY-.8,-1.5)),
       (2.05,st(root=(-3.05,GY,.35),yaw=30,tilt=(20,82),waist=(-4,0,6),head=(-6,18),footR=(-.9,GY-.45,-.5),footL=(-.95,GY-.65,.7),footYawR=30,footYawL=30,poleR=(.3,1,-.2),poleL=(.3,1,-.2)),(-3.0,GY-.9,-1.7),(.75,-.01,-.66),(-4.2,GY-.95,-1.5))]
    P.append((3.2,*P[-1][1:]))
    return K+([(t,S,h,d,l,0,'s') for t,S,h,d,l in P] if L else [(t,S,h,d,(0,1,0),l) for t,S,h,d,l in P])
sabre('halt_fall','r',spill([(0,*SIT),(.14,s(waist=(-2,-18,-2),head=(-4,8)),(1.65,1.9,-.30),(.10,.85,.50),(0,-.6,.8),REIN),cut(.30,loc(C2)),(.46,down_(-14,-12,-16),(1.95,.70,-1.15),(.72,.20,-.66),UPR,REIN)],0))
lance('halt_fall','r',spill([(0,*LSIT),draw(.12,loc((.1,1.6,-.6))),jab(.30,loc(C2)),(.48,down_(-12,-10,-10),(1.75,.75,-.55),(.62,.40,-.68),REIN,.8,'out')],1))
foot('halt_fall',[Q.key(0,READY,RON),Q.key(.16,at((.80,.95,-.85),(-2.8,4.0,-3.6),(0,.1,1)),st(root=(0,-.24,.05),waist=(0,-4,0),head=(12,0))),Q.key(.30,aim(OV,C2,(0,.1,1)),st(root=(0,-.34,.08),waist=(2,2,0),head=(12,0)),ease='hit'),
 Q.key(.50,at((.74,-.20,.05),wor((1.0,-.2,-.6))),st(root=(0,-.28,.20),waist=(2,-26,0),head=(12,0))),Q.key(.72,at((.42,.55,-1.15),wor(RIB)),st(-.45,root=(0,-.22,-.45),yaw=-22,waist=(-8,10,0),head=(16,0),footL=(-.36,-3,-1.45)),ease='hit'),
 Q.key(.88,at((.40,.62,-1.25),wor((.45,.0,-.25))),st(-.5,root=(0,-.22,-.48),yaw=-22,waist=(-8,12,0),head=(16,0),footL=(-.36,-3,-1.45)),ease='out'),Q.key(1.12,at((.72,-.1,.05),(.4,2.2,-6.0)),st(-.1,root=(0,-.2,.25),waist=(4,-22,0),head=(10,0),footL=(-.38,-3,-.9)),ease='hit'),
 Q.key(1.7,at((.64,-.36,-.3),(.1,.4,-6.3)),st(root=(0,-.14,0),head=(-8,0))),Q.key(3.2,Q.GUARD,Q.ON)],
 [RS(0),sk(.16,ss(root=(0,-.2,.04),head=(12,0)),(1.25,1.45,-1.15),(-.50,.84,-.20),UPR,SH),sk(.30,ss(root=(0,-.30,.10),waist=(2,8,0),head=(12,0)),(1.15,1.95,-1.05),thru((1.15,1.95,-1.05),C2),(0,.6,.8),AFT),
 sk(.52,ss(-.9,root=(0,-.22,.1),waist=(0,-28,0),head=(12,0),footR=(.46,-3,-.9)),(1.45,.55,-.35),thru((1.45,.55,-1.25),wor(RIB)),(0,1,0),FWD,-.9),sk(.72,ss(-2.0,root=(0,-.10,-.35),waist=(-4,22,0),head=(18,0),footR=(.46,-3,-1.3)),(.75,1.75,-1.75),thru((.75,1.75,-3.75),wor(RIB)),(0,1,0),AFT,-2.0),
 sk(.88,ss(-2.1,root=(0,-.10,-.38),waist=(-4,24,0),head=(18,0),footR=(.46,-3,-1.3)),(.72,1.85,-1.8),thru((.72,1.85,-3.9),wor((.5,0,-.25))),(0,1,0),AFT,-2.1),sk(1.14,ss(-1.4,root=(0,-.16,.2),waist=(4,-22,0),head=(10,0),footR=(.46,-3,-.8)),(1.4,.45,-.6),(-.05,.35,-.93),(0,1,0),FWD,-1.4),sg(1.9,-.3),sg(3.2)])
# ==== two horsemen, right side to right side ==============================================================================
opp=lambda p:(SIDE-p[0],p[1],-p[2])                                                                                     # the other's place, seen from here
RSIT=(s(waist=(-5,-22,-2),head=(-2,-24)),(1.62,.95,-.85),(.12,.84,-.53),UPR,REIN)
RL=(s(waist=(-6,-30,-3),head=(0,-20)),(1.55,.45,.35),thru((1.55,.45,.35),(3.4,.8,-1.7)),REIN,2.2)                       # the lance shortened to half
E1=(2.35,1.35,-.75); E2=(2.35,1.35,.75)
W1=lambda t:(t,s(waist=(2,-34,-2),head=(0,-16)),(1.75,1.75,.15),(.20,.78,.60),(0,-.6,.8),REIN)
def rcut(t,p,z=-.5): h=(1.80,.95,z); return dead_stop((t,s(root=(.06,0,0),waist=(-10,-30,-12),head=(2,-30)),h,thru(h,p),None,REIN))
def rpar(t,p,z=-.55): h=(1.70,.35,z); return dead_stop((t,s(waist=(0,-34,6),head=(4,-34)),h,thru(h,p),UPR,REIN))
def ljab(t,p,z=.1,gr=2.0): h=(1.65,.55,z); return (t,s(root=(.05,0,0),waist=(-10,-24,-10),head=(2,-26)),h,thru(h,p),REIN,gr,'hit')
def lpar(t,p,z=.2): h=(1.62,.35,z); return (t,s(waist=(0,-36,4),head=(4,-30)),h,thru(h,p),REIN,2.2,'hit')
MID=lambda t:(t,s(waist=(-2,-28,-2),head=(0,-24)),(1.68,.95,-.60),(.25,.88,-.40),UPR,REIN); LM=lambda t:(t,s(waist=(-2,-38,-2),head=(0,-20)),(1.55,.55,.75),thru((1.55,.55,.75),(3.4,1.3,-1.3)),REIN,2.4)
P1=(2.35,1.25,0.)
scene('rr_press','rr',3.2,[.46,1.30])
for ro,first in(('r',1),('q',0)):
    A=[(0,*RSIT),W1(.28) if first else MID(.26)]+(rcut if first else rpar)(.46,P1)+[(.72,s(waist=(0,-26,-4),head=(0,-24)),(1.75,1.10,-.45),(.35,.88,-.25),UPR,REIN),MID(1.10) if first else W1(1.10)]+(rpar if first else rcut)(1.30,P1)+[(1.65,s(waist=(0,-26,-4),head=(0,-24)),(1.72,1.05,-.6),(.28,.88,-.35),UPR,REIN),(2.3,*RSIT),(3.2,*RSIT)]
    B=[(0,*RL),LM(.26)]+[(ljab if first else lpar)(.46,P1)]+[(.66,s(waist=(-2,-32,-2),head=(0,-24)),(1.60,.70,.35),thru((1.60,.70,.35),(3.2,2.2,-.9)),REIN,2.2,'out'),LM(1.08),(lpar if first else ljab)(1.30,P1),(1.55,s(waist=(-2,-32,-2),head=(0,-24)),(1.60,.70,.35),thru((1.60,.70,.35),(3.2,2.0,-1.1)),REIN,2.2,'out'),(2.3,*RL),(3.2,*RL)]
    sabre('rr_press',ro,A); lance('rr_press',ro,B)
scene('rr_kill','rr',3.2,[.28,.72],.72,1.66,'q'); CH=opp((.35,.55,-.45))
sabre('rr_kill','r',[(0,*RSIT)]+rcut(.28,P1)[:1]+[(.44,s(waist=(-2,-34,0),head=(0,-22)),(1.85,.85,.05),(.75,.65,-.05),UPR,REIN),(.58,s(waist=(0,-46,-2),head=(0,-14)),(1.60,.75,.75),thru((1.60,.75,.75),CH),(0,1,0),REIN),
 (.72,s(root=(.10,0,0),waist=(-14,-34,-20),head=(6,-30)),(2.10,.70,-.10),thru((2.10,.70,-.10),CH),(0,1,0),REIN),(.88,s(root=(.10,0,0),waist=(-15,-34,-22),head=(6,-30)),(2.12,.62,-.12),thru((2.12,.62,-.12),opp((.1,.25,-.2))),(0,1,0),REIN),(1.10,s(waist=(2,-46,-2),head=(-2,-14)),(1.60,.70,.80),(.75,.05,-.66),(0,1,0),REIN),(1.8,s(waist=(-4,-16,-4),head=(-8,-26)),(1.6,.3,-.7),(.25,.45,-.85),UPR,REIN),(3.2,*RSIT)])
# (Drawn back past the hip, then in at a slant across his own horse: the point comes at the man from behind his
# shoulder, so the shaft is seen from every side; straight across or overhand only its butt showed. Dec 25)
SL=opp((.30,.50,-.40)); BK=(1.95,.95,1.55); IN=(2.30,.90,.95)
lance('rr_kill','r',[(0,*RL),ljab(.28,P1,.15,2.2),(.54,s(root=(.05,0,0),waist=(2,-44,0),head=(0,-18)),BK,thru(BK,SL),REIN,2.9),(.72,s(root=(.10,0,0),waist=(-6,-40,-8),head=(4,-24)),IN,thru(IN,SL),REIN,1.2,'hit'),(.92,s(root=(.10,0,0),waist=(-8,-40,-10),head=(6,-24)),(2.32,.85,.85),thru((2.32,.85,.85),opp((.15,.15,-.15))),REIN,1.2,'out'),(1.20,s(waist=(2,-46,-2),head=(-2,-14)),BK,thru(BK,(4.4,.7,-1.6)),REIN,2.4),(1.9,*RL),(3.2,s(waist=(-2,0,0)),(1.72,-.42,-.98),(.03,1,.05),REIN,0)])
sabre('rr_kill','q',spill([(0,*RSIT)]+rpar(.28,P1)[:1]+[(.44,s(waist=(4,-30,6),head=(6,-26)),(1.70,.95,.30),(.60,.75,.25),UPR,REIN)],0)); lance('rr_kill','q',spill([(0,*RL),lpar(.28,P1),(.46,s(waist=(4,-32,6),head=(6,-24)),(1.60,.75,.55),(.62,.72,.10),REIN,1.4,'out')],1))
# at the gallop, right hand to right hand: the blades meet as they pass; or one of them is swept out of the saddle
scene('rr_pass','rrpass',2.0,[.46]); scene('rr_pass_kill','rrpass',2.2,[.46],.46,.62,'q')
RUNR=(s(root=(0,.04,-.08),waist=(-16,-10,-4),head=(10,-6)),(1.60,1.55,-.55),(.06,.86,-.50),UPR,LL)                 # at the gallop, sabre up
LRUN=(s(root=(0,.06,-.10),waist=(-20,-4,-4),head=(14,-10)),(1.45,.10,-.60),thru((1.45,.10,-.60),(3.0,.6,-8)),(-.22,-.45,-1.25))
PP=(2.2,1.15,-1.6); BODY=(4.3,.45,-3.3)
TRAIL=[(.62,s(root=(.08,0,0),waist=(-10,-36,-14),head=(4,-30)),(2.05,.45,-.10),(.80,-.05,.60),None,REIN),(.80,s(waist=(-4,-40,-8),head=(0,-20)),(1.85,.35,.70),(.35,.10,.93),UPR,REIN),(1.25,s(waist=(-6,-18,-4),head=(0,2)),(1.65,1.35,-.20),(.10,.90,.35),UPR,REIN)]
for n,ro,p,E in(('rr_pass','r',PP,2.0),('rr_pass','q',PP,2.0),('rr_pass_kill','r',BODY,2.2)):
    k=ro=='q'; h=(1.95,.85,-1.35)
    sabre(n,ro,[(0,*RUNR),(.24,s(waist=(-8,-30,-4),head=(4,-10)),(1.75,1.75,.10),(.22,.76,.62),(0,-.6,.8),REIN),(.46,s(root=(.08,0,-.05),waist=(-20,-8,-14),head=(8,-22)),h,thru(h,p),None,LH)]+([(.50,s(root=(.08,0,-.05),waist=(-20,-10,-14),head=(8,-22)),h,thru(h,p),None,LH)] if n=='rr_pass' else [])+TRAIL+[(E,*RUNR)])
    h=(1.70,.45,-.95); q=np.array(h)
    lance(n,ro,[(0,*LRUN),(.26,s(root=(0,.05,-.08),waist=(-18,-14,-6),head=(12,-14)),(1.50,.25,-.35),thru((1.50,.25,-.35),p),LL,.6),(.46,s(root=(.06,0,-.10),waist=(-26,6,-12),head=(12,-18)),h,thru(h,p),LH,.6,'hit'),
     (.62,s(waist=(-12,-20,-8),head=(6,-24)),(1.85,.45,-.30),(.86,.05,-.30) if n!='rr_pass' else (.62,.55,-.40),REIN,.6,'out'),(.82,s(waist=(-6,-34,-6),head=(2,-20)),(1.90,.40,.40),(.70,.20,.68),REIN,.4),(1.35,s(waist=(-8,-14,-2),head=(4,0)),(1.65,.10,-.45),(.10,.60,-.80),REIN),(E,*LRUN)])
REEL=lambda L:[(.46,s(root=(-.05,-.02,.10),waist=(8,14,14),head=(16,20)),(1.55,1.2,-.4),(.65,.70,-.20),(-.40,-.30,-.90)),(.62,s(root=(-.25,-.02,.25),waist=(26,22,24),head=(24,16)),(1.45,.9,.25),(.80,.45,.40),(-.75,.10,-.70)),(2.2,s(root=(-.35,-.05,.35),waist=(34,24,30),head=(26,14)),(1.45,.5,.45),(.80,.2,.55),(-.95,.10,-.55))]
sabre('rr_pass_kill','q',[(0,*RUNR),(.30,s(waist=(-6,-24,-4),head=(4,-10)),(1.75,1.70,-.15),(.20,.82,.45),(0,-.6,.8),REIN)]+[(t,S,h,d,UPR,l) for t,S,h,d,l in REEL(0)])
lance('rr_pass_kill','q',[(0,*LRUN),(.30,s(root=(0,.05,-.08),waist=(-18,-12,-6),head=(12,-14)),(1.50,.25,-.40),(.30,.15,-.94),LL,.4)]+[(t,S,h,d,l,0,'out') for t,S,h,d,l in REEL(1)])
