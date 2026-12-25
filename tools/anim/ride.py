"""Mounted clips: rider on the soldier rig, sabre in the right hand (own weld, blade along -Z), reins in the left."""
import numpy as np
from rig import *
from drill import st,lerpS,slerp
def sab(p,d,up=(0,1,0)):
    d=nrm(np.array(d,float)); z=-d; y=np.array(up,float); y=nrm(y-(y@z)*z); x=np.cross(y,z); return T(np.stack([x,y,z],1),np.array(p,float))
SEAT=dict(footR=(1.22,-2.35,-.50),footL=(-1.22,-2.35,-.50),footYawR=-14,footYawL=14,poleR=(1,-.6,.4),poleL=(-.6,-1,.1))
def s(**k): d=dict(SEAT); d.update(k); return st(**d)
REIN=(-.55,-.60,-1.15)
R={ # stance, right hand, blade dir, edge-up, left hand
 'carry': (s(waist=(0,-4,0)),(1.50,-.40,-1.00),(.05,.92,-.38),(0,.38,.92),REIN),
 'bob': (s(root=(0,-.08,0),waist=(-3,-4,0),head=(2,0)),(1.50,-.47,-1.00),(.05,.90,-.42),(0,.42,.90),REIN),
 'point': (s(root=(0,.06,-.08),waist=(-15,16,0),head=(11,-8)),(1.05,.80,-2.10),(-.06,.04,-1),(0,1,0),(-.55,-.50,-1.35)),
 'pointb': (s(root=(0,-.04,-.06),waist=(-18,16,0),head=(13,-8)),(1.05,.70,-2.10),(-.06,.08,-1),(0,1,0),(-.55,-.50,-1.35)),
 'windR': (s(waist=(2,-26,-4),head=(0,14)),(1.75,1.70,.05),(.30,.66,.69),(0,-.6,.7),REIN),
 'cutR':  (s(waist=(-16,-6,-24),head=(-14,-16)),(1.90,-.10,-.78),(.62,-.62,-.48),(0,.5,-1),REIN),
 'endR':  (s(waist=(-12,-26,-20),head=(-10,-10)),(1.72,-.62,.30),(.40,-.55,.73),(0,1,.5),REIN),
 'windL': (s(waist=(2,34,4),head=(0,-10)),(.05,.95,-1.65),(-.70,.68,.22),(0,1,0),REIN),
 'cutL':  (s(waist=(-14,44,18),head=(-14,14)),(-.72,.10,-1.42),(-.72,-.58,-.38),(0,1,0),(-.62,-.45,-.95)),
 # Hacking down at men on foot (Jeremy Dec 22: bending over slightly and hacking at infantry)
 'upR': (s(waist=(-3,-14,-2),head=(-4,6)),(1.62,2.00,-.25),(.12,.80,.58),(0,-.58,.80),REIN),
 'upRb': (s(root=(0,-.06,0),waist=(-6,-13,-3),head=(-3,5)),(1.62,1.92,-.28),(.12,.84,.53),(0,-.53,.84),REIN),
 'ovR':   (s(root=(.08,-.02,-.06),waist=(-20,-10,-16),head=(-8,-6)),(1.85,1.15,-.85),(.42,.78,-.46),(0,.5,.8),(-.15,-.60,-1.10)),
 'hackR': (s(root=(.12,-.06,-.10),waist=(-28,-6,-28),head=(0,-12)),(2.05,-.55,-1.55),(.42,-.58,-.70),(0,.7,-.7),(-.40,-.62,-1.10)),
 'sinkR': (s(root=(.12,-.08,-.10),waist=(-31,-8,-30),head=(0,-12)),(2.08,-.80,-1.40),(.38,-.74,-.55),(0,.7,-.7),(-.40,-.64,-1.08)),
 'lowR': (s(root=(.08,-.05,-.05),waist=(-20,-24,-20),head=(-6,-8)),(2.10,-.80,.05),(.22,-.62,.75),(0,.75,.6),(-.40,-.60,-1.10)),
 'upL':   (s(waist=(-8,26,4),head=(-10,14)),(.95,2.05,-.95),(.35,.78,.50),(0,-.5,.8),REIN),
 'ovL':   (s(root=(-.06,-.02,-.06),waist=(-20,34,12),head=(-8,16)),(.35,1.45,-1.85),(-.40,.78,-.48),(0,.5,.8),(-.45,-.60,-.80)),
 'hackL': (s(root=(-.14,-.08,-.12),waist=(-40,46,34),head=(0,18)),(-1.25,-.45,-1.62),(-.66,-.58,-.48),(0,.7,-.7),(-.62,-.66,-.60)),
 'sinkL': (s(root=(-.14,-.10,-.12),waist=(-41,48,36),head=(0,18)),(-1.32,-.58,-1.56),(-.62,-.68,-.40),(0,.7,-.7),(-.62,-.66,-.58)),
 'lowL':  (s(root=(-.10,-.06,-.08),waist=(-30,54,17),head=(-6,10)),(-1.42,-.66,-1.0),(-.55,-.60,.58),(0,.75,.6),(-.66,-.62,-.42)),
 'swingL':(s(root=(-.04,-.03,-.06),waist=(-16,26,6),head=(-4,8)),(-.10,.55,-2.05),(-.62,.42,-.66),(0,.8,.5),REIN),
 'crossL':(s(waist=(-14,10,0),head=(-4,4)),(1.05,1.25,-1.75),(.15,.85,-.50),(0,.4,.9),REIN),   # up over the horse's neck, clear of his own chest
 'liftL': (s(waist=(-14,20,0),head=(8,-6)),(.60,1.20,-1.45),(-.30,.62,-.72),(0,1,.4),REIN),
 'hit':   (s(root=(.05,-.05,.10),waist=(14,-14,-10),head=(20,10)),(1.35,-.10,-.30),(.55,.70,.30),(0,0,1),(-.30,-.30,-.90)),
}
CL={
 'ride_sit':[(0,'carry'),(1.2,'bob'),(2.4,'carry')],
 'ride_trot':[(0,'carry'),(.25,'bob'),(.5,'carry')],
 'ride_charge':[(0,'point'),(.3,'pointb'),(.6,'point')],
 'ride_cut_right':[(0,'point'),(.30,'windR'),(.46,'cutR'),(.60,'endR'),(1.0,'carry')],
 'ride_cut_left':[(0,'point'),(.12,'liftL'),(.32,'windL'),(.50,'cutL'),(.60,'cutL'),(.74,'swingL'),(.87,'crossL'),(1.05,'carry')],
 'ride_raise':[(0,'upR'),(.3,'upRb'),(.6,'upR')],
 'ride_hack_right':[(0,'point'),(.28,'upR'),(.35,'upR'),(.41,'ovR'),(.48,'hackR'),(.58,'sinkR'),(.72,'lowR'),(1.10,'upR')],
 'ride_hack_left':[(0,'point'),(.28,'upL'),(.35,'upL'),(.41,'ovL'),(.48,'hackL'),(.58,'sinkL'),(.70,'lowL'),(.81,'swingL'),(.93,'crossL'),(1.10,'upR')],
 'ride_hit':[(0,'carry'),(.12,'hit'),(.32,'hit'),(.75,'carry')],
}
# A cut lands edge first: the blade's back (its up) is turned away from the way its point is moving.
def lead(names):
    tips=[np.array(R[n][1],float)+2.6*nrm(np.array(R[n][2],float)) for n in names]
    for i,n in enumerate(names):
        v=tips[max(i,1)]-tips[max(i,1)-1]
        R[n]=(*R[n][:3],tuple(-nrm(v)),R[n][4])
keep={n:R[n][3] for n in ('windR','windL')}
lead(['windR','cutR','endR']); lead(['windL','cutL'])
for n,u in keep.items(): R[n]=(*R[n][:3],u,R[n][4])   # wound up, the edge faces the way it will go
import lance, pistol, hand   # the same riders with a lance, pistols on foot and mounted, the infantry sabre
for m in (lance,pistol,hand): R.update(m.poses(s,st,REIN)); CL.update(m.CL)
import along as AL
SWORD=lambda n: n.startswith(('hand_','ride_')) and 'pistol' not in n
LOOSE=('hgrasp',)   # his fist on a hilt still in its scabbard: the hand goes where it can
_done={}; _keys={}
def _arms(clip):
    """per key of a sword clip: shoulder turn from the torso, elbow, wrist bend, wrist twist"""
    if clip in _done: return _done[clip]
    out=[]; near=None
    for _,n in CL[clip]:
        if n not in _keys:
            A=R[n]; p=dict(A[0]); p['rh']=A[1]; p['lh']=A[4]; p['M']=T(); W=solve(p); UT=W['UpperTorso']; S=(UT*MOT['RightShoulder'][2]).p
            _keys[n]=AL.solve_key(S,UT,A[1],A[2],A[3],p['poleR'],near)
        near=_keys[n][0]; out.append(_keys[n])
    _done[clip]=out; return out
cur=['ride_sit']
def frame(t):
    n=cur[0]; K=CL[n]; i=max(j for j in range(len(K)) if K[j][0]<=t+1e-9); k=min(i+1,len(K)-1); a=K[i]; b=K[k]
    u=0 if a[0]==b[0] else (t-a[0])/(b[0]-a[0]); e=smooth(u) if not b[1].startswith(('cut','hack','jab','hcut','hstab')) else u*u
    A,B=R[a[1]],R[b[1]]; p=lerpS(A[0],B[0],e); SA,SB=sab(A[1],A[2],A[3]),sab(B[1],B[2],B[3])
    h=np.array(A[1])*(1-e)+np.array(B[1])*e; S=T(slerp(SA.R,SB.R,e),h)
    p['rh']=h; p['lh']=np.array(A[4])*(1-e)+np.array(B[4])*e; p['M']=S; W=solve(p)
    if SWORD(n):
        ka,kb=_arms(n)[i],_arms(n)[k]; mid=lambda q: ka[q]*(1-e)+kb[q]*e
        def joint(name,Rj): m0,m1,c0,c1=MOT[name]; W[m1]=W[m0]*c0*(Rj if isinstance(Rj,T) else T(Rj))*c1.inv()
        joint('RightShoulder',slerp(ka[0],kb[0],e)); joint('RightElbow',rot(X,mid(1))); joint('RightWrist',AL.wrist(mid(2),mid(3)))
        H=W['RightHand']; W['Musket']=H*T(None,AL.GRIP); p['missR']=0; return W,p,None,None
    hand=W['RightHand']; W['Musket']=T(S.R,hand.pt((0,-.17,0)) if n.startswith('lance') else hand.p)   # a shaft runs across the front of the fist, not hidden inside it
    return W,p,None,None
if __name__=='__main__':
    for n in CL:
        cur[0]=n; m=[frame(t)[1] for t in np.linspace(0,CL[n][-1][0],30)]
        print(n,'R %.2f L %.2f'%(max(q['missR'] for q in m),max(q['missL'] for q in m)))
    for n,q in _keys.items(): print('%-8s elbow %3.0f wrist %4.0f twist %4.0f | hand off %.2f, blade off %2.0f, edge off %3.0f'%(n,*q[1:]))
