"""Soldier drill: poses solved on the real rig (Roblox space, HRP origin). Hinge elbows, 3-DOF shoulders."""
import json, os, numpy as np
RIG=json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','..','docs','rig','soldier-rig.json')))
MS=0.82                      # musket scale (real proportion: about 0.9 of a man's height)
AX=np.array([-0.31,0.10,0])*MS   # barrel/stock axis in the musket root's space
def rot(ax,deg):
    a=np.radians(deg);c,s=np.cos(a),np.sin(a);x,y,z=ax
    return np.array([[c+x*x*(1-c),x*y*(1-c)-z*s,x*z*(1-c)+y*s],[y*x*(1-c)+z*s,c+y*y*(1-c),y*z*(1-c)-x*s],[z*x*(1-c)-y*s,z*y*(1-c)+x*s,c+z*z*(1-c)]])
X,Y,Z=np.eye(3)
def nrm(v): return v/np.linalg.norm(v)
def smooth(u): u=np.clip(u,0,1); return u*u*u*(u*(6*u-15)+10)
class T:
    def __init__(s,R=None,p=None): s.R=np.eye(3) if R is None else R; s.p=np.zeros(3) if p is None else np.array(p,float)
    def __mul__(s,o): return T(s.R@o.R,s.R@o.p+s.p)
    def inv(s): return T(s.R.T,-s.R.T@s.p)
    def pt(s,v): return s.R@np.array(v)+s.p
def cf(a): a=np.array(a,float); return T(a[3:].reshape(3,3),a[:3])
MOT={m['name']:(m['part0'],m['part1'],cf(m['c0']),cf(m['c1'])) for m in RIG['motors']}
def musketT(at,along,d,up):
    """Musket root so that the axis point `along` studs from the butt (scaled) is at `at`, muzzle along d, top toward up."""
    d=nrm(np.array(d,float)); z=-d; y=np.array(up,float); y=nrm(y-(y@z)*z); x=np.cross(y,z)
    R=np.stack([x,y,z],1); loc=AX+np.array([0,0,3.08*MS-along]); return T(R,np.array(at,float)-R@loc)
def onMusket(M,along,off=(0,0,0)): return M.pt(AX+np.array([0,0,3.08*MS-along])+np.array(off))
UP=np.array([0,-.728,0]); LO=.885
def arm(S,Rb,side,target,pole):
    """Returns (upperArm rotation, elbow angle, miss). S shoulder pivot world, side +1 right."""
    off=np.array([.5*side,-.728,0]); v=target-S; L=np.linalg.norm(v)
    f=lambda th: np.linalg.norm(off+rot(X,th)@np.array([0,-LO,0]))
    lo,hi=0.,150.; Lc=np.clip(L,f(150),f(0))
    for _ in range(40):
        m=(lo+hi)/2
        if f(m)>Lc: lo=m
        else: hi=m
    th=(lo+hi)/2; h=nrm(off+rot(X,th)@np.array([0,-LO,0])); d=nrm(v)
    ax=np.cross(h,d); 
    R0=np.eye(3) if np.linalg.norm(ax)<1e-9 else rot(nrm(ax),np.degrees(np.arctan2(np.linalg.norm(ax),h@d)))
    # swivel about d: elbow toward pole (closed form)
    e=R0@off; e=e-(e@d)*d; q=np.array(pole,float); q=q-(q@d)*d
    a=np.degrees(np.arctan2(np.cross(e,q)@d,e@q)); return rot(d,a)@R0,th,abs(L-Lc)
def solve(p):
    """p: dict root(pos), rootYaw, waist(pitch,yaw,roll), head(pitch,yaw), hips R/L (pitch,knee), M musket T, rh, lh targets, poles. -> world parts"""
    W={}; W['HumanoidRootPart']=T()
    def joint(name,Rj): 
        a,b,c0,c1=MOT[name]; W[b]=W[a]*c0*T(Rj)*c1.inv()
    tl=p.get('tilt',(0,0)); W['LowerTorso']=T(rot(Y,p['yaw'])@rot(X,tl[0])@rot(Z,tl[1]),np.array([0,-.8,0])+np.array(p['root']))
    w=p['waist']; joint('Waist',rot(Y,w[1])@rot(X,w[0])@rot(Z,w[2]))
    h=p['head']; UT=W['UpperTorso']; 
    joint('Neck',UT.R.T@rot(Y,h[1])@rot(X,h[0]))
    for s,n in((1,'Right'),(-1,'Left')):
        # leg: foot target by 2-bone in the sagittal plane
        foot=np.array(p['foot'+n[0]],float); a,b,c0,c1=MOT[n+'Hip']; S=(W[a]*c0).p
        an=foot+np.array([0,.252,0]); v=an-S; a1,b1=.822,.926; L=min(np.linalg.norm(v),a1+b1-1e-4)
        k=180-np.degrees(np.arccos(np.clip((a1*a1+b1*b1-L*L)/(2*a1*b1),-1,1)))
        a0=np.degrees(np.arccos(np.clip((a1*a1+L*L-b1*b1)/(2*a1*L),-1,1)))
        fy=p['footYaw'+n[0]]; Rl=rot(Y,fy); vl=Rl.T@v; pitch=np.degrees(np.arctan2(-vl[2],-vl[1])); roll=np.degrees(np.arctan2(vl[0],np.hypot(vl[1],vl[2])))
        # thigh forward (toward -Z) is +pitch about X
        Rth=Rl@rot(Z,roll)@rot(X,pitch+a0); joint(n+'Hip',W[a].R.T@Rth); joint(n+'Knee',rot(X,-k)); joint(n+'Ankle',W[n+'LowerLeg'].R.T@Rl@rot(X,p.get('footPitch'+n[0],0)))  # footPitch: toes down when kneeling
        S=(UT*MOT[n+'Shoulder'][2]).p; tgt=p['rh' if s>0 else 'lh']
        R,th,miss=arm(S,UT.R,s,tgt,p['pole'+n[0]]); joint(n+'Shoulder',UT.R.T@R); joint(n+'Elbow',rot(X,th)); joint(n+'Wrist',np.eye(3))
        p['miss'+n[0]]=miss
    W['Musket']=p['M']; return W
