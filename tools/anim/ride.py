"""Mounted clips: rider on the soldier rig, sabre in the right hand (own weld, blade along -Z), reins in the left."""
import numpy as np
from rig import *
from drill import st,lerpS,slerp
def sab(p,d,up=(0,1,0)):
    d=nrm(np.array(d,float)); z=-d; y=np.array(up,float); y=nrm(y-(y@z)*z); x=np.cross(y,z); return T(np.stack([x,y,z],1),np.array(p,float))
SEAT=dict(footR=(1.22,-2.35,-.50),footL=(-1.22,-2.35,-.50),footYawR=-14,footYawL=14,poleR=(1,-.6,.4),poleL=(-.6,-1,.1))
def s(**k): d=dict(SEAT); d.update(k); return st(**d)
REIN=(-.22,-.52,-1.02)
R={ # stance, right hand, blade dir, edge-up, left hand
 'carry': (s(waist=(-2,0,0)),(1.00,-.45,-.62),(.06,1,-.10),(0,0,1),REIN),
 'bob':   (s(root=(0,-.10,0),waist=(-5,0,0),head=(3,0)),(1.00,-.52,-.62),(.06,1,-.14),(0,0,1),REIN),
 'point': (s(root=(0,.10,-.12),waist=(-24,14,0),head=(18,-6)),(.92,.72,-1.72),(-.05,.06,-1),(0,1,0),(-.22,-.45,-1.25)),
 'pointb':(s(root=(0,-.02,-.10),waist=(-28,14,0),head=(21,-6)),(.92,.60,-1.74),(-.05,.10,-1),(0,1,0),(-.22,-.45,-1.25)),
 'windR': (s(waist=(4,-30,-6),head=(0,14)),(1.25,1.70,.35),(.20,.62,.75),(0,1,-.5),REIN),
 'cutR':  (s(waist=(-16,-6,-24),head=(-14,-16)),(1.90,-.10,-.78),(.62,-.62,-.48),(0,.5,-1),REIN),
 'endR':  (s(waist=(-12,-26,-20),head=(-10,-10)),(1.72,-.62,.30),(.40,-.55,.73),(0,1,.5),REIN),
 'windL': (s(waist=(2,34,4),head=(0,-10)),(.05,.95,-1.65),(-.70,.68,.22),(0,1,0),REIN),
 'cutL':  (s(waist=(-14,44,18),head=(-14,14)),(-.72,.10,-1.42),(-.72,-.58,-.38),(0,1,0),(-.62,-.45,-.95)),
 # Hacking down at men on foot (Jeremy Dec 22: bending over slightly and hacking at infantry)
 'upR':   (s(waist=(-10,-20,-6),head=(-8,6)),(1.45,1.75,.05),(.12,.62,.78),(0,1,-.6),REIN),
 'upRb':  (s(root=(0,-.08,0),waist=(-14,-18,-7),head=(-6,5)),(1.45,1.66,.02),(.10,.70,.70),(0,1,-.6),REIN),
 'ovR':   (s(root=(.08,-.02,-.06),waist=(-20,-10,-16),head=(-8,-6)),(1.85,1.15,-.85),(.42,.78,-.46),(0,.5,.8),(-.15,-.60,-1.10)),
 'hackR': (s(root=(.14,-.08,-.12),waist=(-40,-8,-40),head=(0,-14)),(2.12,-.85,-1.55),(.46,-.62,-.63),(0,.7,-.7),(-.05,-.66,-1.10)),
 'sinkR': (s(root=(.14,-.10,-.12),waist=(-42,-10,-42),head=(0,-14)),(2.14,-1.05,-1.48),(.42,-.72,-.55),(0,.7,-.7),(-.05,-.68,-1.08)),
 'lowR':  (s(root=(.10,-.06,-.06),waist=(-27,-30,-27),head=(-8,-8)),(2.25,-1.05,-.05),(.22,-.62,.75),(0,.75,.6),(-.10,-.60,-1.10)),
 'upL':   (s(waist=(-8,26,4),head=(-10,14)),(.55,1.80,-.75),(.42,.66,.62),(0,1,-.6),REIN),
 'ovL':   (s(root=(-.06,-.02,-.06),waist=(-20,34,12),head=(-8,16)),(-.15,1.25,-1.45),(-.48,.78,-.40),(0,.5,.8),(-.45,-.60,-.80)),
 'hackL': (s(root=(-.14,-.08,-.12),waist=(-40,46,34),head=(0,18)),(-1.25,-.45,-1.62),(-.66,-.58,-.48),(0,.7,-.7),(-.62,-.66,-.60)),
 'sinkL': (s(root=(-.14,-.10,-.12),waist=(-41,48,36),head=(0,18)),(-1.32,-.58,-1.56),(-.62,-.68,-.40),(0,.7,-.7),(-.62,-.66,-.58)),
 'lowL':  (s(root=(-.10,-.06,-.08),waist=(-30,54,17),head=(-6,10)),(-1.42,-.66,-1.0),(-.55,-.60,.58),(0,.75,.6),(-.66,-.62,-.42)),
 'crossL':(s(waist=(-14,10,0),head=(-4,4)),(.62,1.15,-1.45),(.25,.85,-.45),(0,.4,.9),REIN),   # up over the horse's neck, clear of his own chest
 'liftL': (s(waist=(-14,20,0),head=(8,-6)),(.60,1.20,-1.45),(-.30,.62,-.72),(0,1,.4),REIN),
 'hit':   (s(root=(.05,-.05,.10),waist=(14,-14,-10),head=(20,10)),(1.35,-.10,-.30),(.55,.70,.30),(0,0,1),(-.30,-.30,-.90)),
}
CL={
 'ride_sit':[(0,'carry'),(1.2,'bob'),(2.4,'carry')],
 'ride_trot':[(0,'carry'),(.25,'bob'),(.5,'carry')],
 'ride_charge':[(0,'point'),(.3,'pointb'),(.6,'point')],
 'ride_cut_right':[(0,'point'),(.30,'windR'),(.46,'cutR'),(.60,'endR'),(1.0,'carry')],
 'ride_cut_left':[(0,'point'),(.12,'liftL'),(.32,'windL'),(.50,'cutL'),(.64,'cutL'),(1.05,'carry')],
 'ride_raise':[(0,'upR'),(.3,'upRb'),(.6,'upR')],
 'ride_hack_right':[(0,'point'),(.28,'upR'),(.35,'upR'),(.41,'ovR'),(.48,'hackR'),(.58,'sinkR'),(.72,'lowR'),(1.10,'upR')],
 'ride_hack_left':[(0,'point'),(.28,'upL'),(.35,'upL'),(.41,'ovL'),(.48,'hackL'),(.58,'sinkL'),(.72,'lowL'),(.90,'crossL'),(1.10,'upR')],
 'ride_hit':[(0,'carry'),(.12,'hit'),(.32,'hit'),(.75,'carry')],
}
# A cut lands edge first: the blade's back (its up) is turned away from the way its point is moving.
def lead(names):
    tips=[np.array(R[n][1],float)+2.6*nrm(np.array(R[n][2],float)) for n in names]
    for i,n in enumerate(names):
        v=tips[max(i,1)]-tips[max(i,1)-1]
        R[n]=(*R[n][:3],tuple(-nrm(v)),R[n][4])
lead(['windR','cutR','endR']); lead(['windL','cutL'])
import lance, pistol, hand   # the same riders with a lance, pistols on foot and mounted, the infantry sabre
for m in (lance,pistol,hand): R.update(m.poses(s,st,REIN)); CL.update(m.CL)
import along as AL
SWORD=lambda n: n.startswith(('hand_','ride_')) and 'pistol' not in n
LOOSE=('hgrasp',)   # his fist on a hilt still in its scabbard: the one key not in line
_done={}
def _arms(clip):
    """per key of a sword clip: shoulder turn from the torso, elbow, the blade's roll in the fist"""
    if clip in _done: return _done[clip]
    out=[]; seen={}; near=None
    for _,n in CL[clip]:
        if n not in seen:
            A=R[n]; p=dict(A[0]); p['rh']=A[1]; p['lh']=A[4]; p['M']=T(); W=solve(p); UT=W['UpperTorso']; S=(UT*MOT['RightShoulder'][2]).p
            if n in LOOSE: Rel=UT.R.T@W['RightUpperArm'].R; q=W['RightUpperArm'].R.T@W['RightLowerArm'].R; th=float(np.degrees(np.arctan2(q[2,1],q[1,1]))); roll=None
            else:
                Rel,th,hand,miss=AL.solve_key(S,UT,A[1],A[2],p['poleR'],near); roll=AL.roll_for(UT.R@Rel@rot(X,th),A[3]); near=Rel
            seen[n]=(Rel,th,roll)
        out.append(list(seen[n]))
    rolls=[o[2] for o in out if o[2] is not None]
    for o in out: o[2]=rolls[0] if o[2] is None else o[2]
    for a,b in zip(out,out[1:]): b[2]=a[2]+(b[2]-a[2]+180)%360-180
    _done[clip]=out; return out
cur=['ride_sit']
def frame(t):
    n=cur[0]; K=CL[n]; i=max(j for j in range(len(K)) if K[j][0]<=t+1e-9); k=min(i+1,len(K)-1); a=K[i]; b=K[k]
    u=0 if a[0]==b[0] else (t-a[0])/(b[0]-a[0]); e=smooth(u) if not b[1].startswith(('cut','hack','jab','hcut','hstab')) else u*u
    A,B=R[a[1]],R[b[1]]; p=lerpS(A[0],B[0],e); SA,SB=sab(A[1],A[2],A[3]),sab(B[1],B[2],B[3])
    h=np.array(A[1])*(1-e)+np.array(B[1])*e; S=T(slerp(SA.R,SB.R,e),h)
    p['rh']=h; p['lh']=np.array(A[4])*(1-e)+np.array(B[4])*e; p['M']=S; W=solve(p)
    if SWORD(n):
        ka,kb=_arms(n)[i],_arms(n)[k]; UT=W['UpperTorso']
        def joint(name,Rj): m0,m1,c0,c1=MOT[name]; W[m1]=W[m0]*c0*T(Rj)*c1.inv()
        joint('RightShoulder',slerp(ka[0],kb[0],e)); joint('RightElbow',rot(X,ka[1]*(1-e)+kb[1]*e)); joint('RightWrist',np.eye(3))
        H=W['RightHand']; W['Musket']=T(H.R@AL.grip(ka[2]*(1-e)+kb[2]*e),H.p); p['missR']=0; return W,p,None,None
    hand=W['RightHand']; W['Musket']=T(S.R,hand.pt((0,-.17,0)) if n.startswith('lance') else hand.p)   # a shaft runs across the front of the fist, not hidden inside it
    return W,p,None,None
if __name__=='__main__':
    for n in CL:
        cur[0]=n; m=[frame(t) for t in np.linspace(0,CL[n][-1][0],30)]
        off=max(np.degrees(np.arccos(np.clip(W['RightHand'].R[:,1]@W['Musket'].R[:,2],-1,1))) for W,_,_,_ in m) if SWORD(n) else -1
        print(n,'R %.2f L %.2f'%(max(q[1]['missR'] for q in m),max(q[1]['missL'] for q in m)),'blade off the forearm %.1f deg'%off if off>=0 else '')
