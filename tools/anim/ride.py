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
 'windL': (s(waist=(2,34,4),head=(0,-10)),(-.10,1.45,-.95),(-.62,.55,.55),(0,1,0),REIN),
 'cutL':  (s(waist=(-14,44,18),head=(-14,14)),(-.72,.10,-1.42),(-.72,-.58,-.38),(0,1,0),(-.62,-.45,-.95)),
 # Hacking down at men on foot (Jeremy Dec 22: bending over slightly and hacking at infantry)
 'upR':   (s(waist=(-10,-20,-6),head=(-8,6)),(1.45,1.75,.05),(.12,.62,.78),(0,1,-.6),REIN),
 'upRb':  (s(root=(0,-.08,0),waist=(-14,-18,-7),head=(-6,5)),(1.45,1.66,.02),(.10,.70,.70),(0,1,-.6),REIN),
 'hackR': (s(root=(.10,-.06,-.10),waist=(-30,-12,-26),head=(-6,-14)),(2.02,-.50,-1.28),(.22,-.80,-.55),(0,.55,-.8),(-.10,-.62,-1.15)),
 'lowR':  (s(root=(.10,-.06,-.06),waist=(-27,-30,-27),head=(-8,-8)),(2.25,-1.05,-.05),(.22,-.62,.75),(0,.75,.6),(-.10,-.60,-1.10)),
 'upL':   (s(waist=(-8,26,4),head=(-10,14)),(.55,1.80,-.75),(.42,.66,.62),(0,1,-.6),REIN),
 'hackL': (s(root=(-.10,-.06,-.10),waist=(-32,44,16),head=(-4,16)),(-.98,-.48,-1.66),(-.34,-.78,-.52),(0,.55,-.8),(-.62,-.62,-.55)),
 'lowL':  (s(root=(-.10,-.06,-.08),waist=(-30,54,17),head=(-6,10)),(-1.42,-.66,-1.0),(-.55,-.60,.58),(0,.75,.6),(-.66,-.62,-.42)),
 'hit':   (s(root=(.05,-.05,.10),waist=(14,-14,-10),head=(20,10)),(1.35,-.10,-.30),(.55,.70,.30),(0,0,1),(-.30,-.30,-.90)),
}
CL={
 'ride_sit':[(0,'carry'),(1.2,'bob'),(2.4,'carry')],
 'ride_trot':[(0,'carry'),(.25,'bob'),(.5,'carry')],
 'ride_charge':[(0,'point'),(.3,'pointb'),(.6,'point')],
 'ride_cut_right':[(0,'point'),(.30,'windR'),(.46,'cutR'),(.60,'endR'),(1.0,'carry')],
 'ride_cut_left':[(0,'point'),(.32,'windL'),(.50,'cutL'),(.64,'cutL'),(1.05,'carry')],
 'ride_raise':[(0,'upR'),(.3,'upRb'),(.6,'upR')],
 'ride_hack_right':[(0,'point'),(.30,'upR'),(.36,'upR'),(.48,'hackR'),(.60,'lowR'),(.72,'lowR'),(1.10,'upR')],
 'ride_hack_left':[(0,'point'),(.30,'upL'),(.36,'upL'),(.48,'hackL'),(.60,'lowL'),(.72,'lowL'),(1.10,'upR')],
 'ride_hit':[(0,'carry'),(.12,'hit'),(.32,'hit'),(.75,'carry')],
}
cur=['ride_sit']
def frame(t):
    K=CL[cur[0]]; i=max(j for j in range(len(K)) if K[j][0]<=t+1e-9); a=K[i]; b=K[min(i+1,len(K)-1)]
    u=0 if a[0]==b[0] else (t-a[0])/(b[0]-a[0]); e=smooth(u) if not b[1].startswith(('cut','hack')) else u*u
    A,B=R[a[1]],R[b[1]]; p=lerpS(A[0],B[0],e); SA,SB=sab(A[1],A[2],A[3]),sab(B[1],B[2],B[3])
    h=np.array(A[1])*(1-e)+np.array(B[1])*e; S=T(slerp(SA.R,SB.R,e),h)
    p['rh']=h; p['lh']=np.array(A[4])*(1-e)+np.array(B[4])*e; p['M']=S; W=solve(p)
    hand=W['RightHand']; W['Musket']=T(S.R,hand.p); return W,p,None,None
if __name__=='__main__':
    for n in CL:
        cur[0]=n; m=[frame(t)[1] for t in np.linspace(0,CL[n][-1][0],30)]
        print(n,'R %.2f L %.2f'%(max(q['missR'] for q in m),max(q['missL'] for q in m)))
