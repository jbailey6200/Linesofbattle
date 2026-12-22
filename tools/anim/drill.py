import numpy as np
from rig import *
# ---- musket poses: (axis point, studs from butt, muzzle dir, top dir)
G=1.584*MS; F=3.0*MS   # trigger grip and fore-end, studs from the butt
FULL=6.25*MS            # butt to muzzle
def mk(at,along,d,up): return musketT(at,along,d,up)
MP={
 'port': mk((.62,-.38,-.92),G,(-.55,.83,-.12),(.1,.1,1)),       # both hands, across the chest
 'aim':  mk((.56,.98,-.86),G,(0,0,-1),(0,1,0)),
 'kick': mk((.56,1.04,-.64),G,(0,.10,-1),(0,1,.1)),
 'prime':mk((.66,-.10,-.85),G,(-.50,.20,-.85),(0,1,0)),            # level at the waist, lock up
 'cast': mk((.42,1.32,-1.22),FULL,(.60,.80,.02),(0,.1,1)),         # butt grounded by the left foot, muzzle at the chest
}
# Shoulder arms (Dec 22, Jeremy: "men still hold the musket weird"): upright in front of the right
# shoulder, the butt cupped in the right hand at the hip, the barrel up past the hat on the outside.
SH_HAND=(1.42,-.62,-.66); SH_ALONG=.30
MP['shoulder']=mk(SH_HAND,SH_ALONG,(-.05,1,.08),(0,0,1))
MP['mid']=mk((.05,.05,-1.15),F,(.12,.97,-.15),(0,.1,1))
MP['cast_seat']=mk((.42,1.29,-1.22),FULL,(.60,.80,.02),(0,.1,1))
S0=dict(root=(0,0,0),yaw=0,waist=(0,0,0),head=(0,0),footR=(.5,-3,0),footL=(-.5,-3,0),footYawR=0,footYawL=0,poleR=(.7,-1,.3),poleL=(-.7,-1,.2))
def st(**k): d=dict(S0); d.update(k); return d
ST={
 'port': st(waist=(0,-12,0),head=(0,0)),
 'aim':  st(yaw=-20,waist=(-3,-40,0),head=(-3,-4),footR=(.62,-3,.42),footL=(-.42,-3,-.42),footYawR=-38,footYawL=-10,poleR=(1,-.45,.1),poleL=(-.35,-1,0)),
 'prime':st(yaw=-8,waist=(-6,-26,0),head=(-20,-10),footR=(.55,-3,.25),footL=(-.45,-3,-.2),footYawR=-20),
 'cast': st(waist=(-4,6,-3),head=(-6,6),footR=(.5,-3,.1),footYawR=-8,poleR=(1,-.35,.1)),
 'ram':  st(waist=(-1,8,3),head=(6,2),footR=(.5,-3,.1),footYawR=-8,poleR=(1,-.1,.15)),
 'shoulder':st(poleR=(1,0,1),poleL=(-1,0,0)),   # no twist in the block arms
 'ramdn':st(root=(0,-.05,0),waist=(-9,6,-4),head=(-12,4),footR=(.5,-3,.1),footYawR=-8,poleR=(1,-.35,.15)),
}
# hand targets: ('m', studs from butt, offset) on the musket; ('b', point) on the upper torso; ('w', point)
g=('m',G); fore=('m',F)
POUCH=('b',(1.02,-.72,.62)); MOUTH=('w',(.38,1.08,-1.02)); PAN=('m',2.12*MS,(0.05,.30,0))
MUZ=('m',FULL+.05); 
rod=lambda s:('m',FULL+s)     # hand on the ramrod, s above the muzzle
ROD_L=3.9*MS*1.15; TOP=.92; LOW=.16
# t, musket, stance, right, left, ramrod state (None hidden, 'stow', ('axis', depth of far end), 'hand'), cartridge
K=[ #  t     musket  stance right left  note
 (0.0,'port','port',g,fore),(0.6,'port','port',g,fore),
 (1.3,'aim','aim',g,fore),(2.4,'aim','aim',g,fore),
 (2.47,'kick','aim',g,fore),(2.85,'aim','aim',g,fore),(3.1,'aim','aim',g,fore),
 # RELOAD starts at 3.1, lasts 20 s
 (4.0,'prime','prime',g,fore),(4.3,'prime','prime',PAN,fore),(4.7,'prime','prime',PAN,fore),   # half cock, open the pan
 (5.6,'prime','prime',POUCH,fore),(6.1,'prime','prime',POUCH,fore),                              # take a cartridge
 (7.0,'prime','prime',MOUTH,fore),(7.5,'prime','prime',MOUTH,fore),                              # bite it
 (8.2,'prime','prime',PAN,fore),(8.9,'prime','prime',PAN,fore),                                  # prime, shut the pan
 (9.45,'mid','cast',('m',F+.55),fore),(10.0,'cast','cast',('m',FULL-.6),('m',FULL-1.45)),                                              # cast about, butt to the ground
 (10.6,'cast','cast',MUZ,('m',FULL-1.2)),(11.5,'cast','ram',('m',FULL+.22),('m',FULL-1.2)),(11.9,'cast','cast',MUZ,('m',FULL-1.2)),  # pour, push the paper in
 (12.4,'cast','cast',('m',FULL-.55,(0,-.22,0)),('m',FULL-1.2)),                                 # hand to the ramrod
 (13.0,'cast','ram',rod(TOP),('m',FULL-1.2)),(13.35,'cast','ram',rod(TOP),('m',FULL-1.2)),       # draw it
 (13.85,'cast_seat','ramdn',rod(LOW),('m',FULL-1.2)),(14.4,'cast','ram',rod(TOP),('m',FULL-1.2)),
 (14.8,'cast_seat','ramdn',rod(LOW),('m',FULL-1.2)),
 (15.25,'cast_seat','ramdn',rod(LOW),('m',FULL-1.2)),
 (15.95,'cast','ram',rod(TOP),('m',FULL-1.2)),(16.35,'cast','ram',rod(TOP),('m',FULL-1.2)),        # out again
 (17.15,'cast','cast',('m',FULL-.55,(0,-.22,0)),('m',FULL-1.2)),(17.55,'cast','cast',('m',FULL-.55,(0,-.22,0)),('m',FULL-1.2)), # return it
 (18.05,'cast','cast',('m',FULL-.7),('m',FULL-1.45)),(18.65,'mid','cast',('m',F+.55),fore),
 (19.45,'prime','prime',g,fore),(19.95,'prime','prime',PAN,fore),(20.35,'prime','prime',PAN,fore),  # full cock
 (20.85,'prime','prime',g,fore),(22.15,'port','port',g,fore),
 (23.05,'port','port',g,fore),
]
END=23.05
SHOULDER_T=30.0   # the shoulder-arms frame, on its own after the drill (export: CL['shoulder'])
K.append((SHOULDER_T,'shoulder','shoulder',('m',SH_ALONG),('w',(-1.5,-.86,-.04))))
def slerp(A,B,u):
    R=A.T@B; c=np.clip((np.trace(R)-1)/2,-1,1); a=np.degrees(np.arccos(c))
    if a<1e-2: return A
    ax=np.array([R[2,1]-R[1,2],R[0,2]-R[2,0],R[1,0]-R[0,1]]); return A@rot(nrm(ax),a*u)
def lerpS(a,b,u): return {k:tuple(np.array(a[k])*(1-u)+np.array(b[k])*u) if isinstance(a[k],tuple) else a[k]*(1-u)+b[k]*u for k in a}
def spot(h,M,UT):
    if h[0]=='m': return onMusket(M,h[1],h[2] if len(h)>2 else (0,0,0))
    if h[0]=='b': return UT.pt(h[1])
    return np.array(h[1],float)
def rodState(t):
    """ramrod: tip distance from the muzzle along the axis (tip inside = negative), or 'stow'."""
    return None
def frame(t):
    i=max(j for j in range(len(K)) if K[j][0]<=t+1e-9); a=K[i]; b=K[min(i+1,len(K)-1)]
    u=0 if b[0]==a[0] else (t-a[0])/(b[0]-a[0]); u=min(1,u); 
    e=smooth(u) if (b[0]-a[0])>.2 else u
    MA,MB=MP[a[1]],MP[b[1]]; M=T(slerp(MA.R,MB.R,e),MA.p*(1-e)+MB.p*e)
    if a[1]!=b[1] and 'cast' in a[1]+b[1] and a[1][:4]!=b[1][:4]:   # swing: lift clear of the ground
        M.p=M.p+np.array([0,.35,-.35])*np.sin(np.pi*e)
    p=lerpS(ST[a[2]],ST[b[2]],e); p['M']=M
    # upper torso needed for body-held targets
    LT=T(rot(Y,p['yaw']),np.array([0,-.8,0])+np.array(p['root'])); w=p['waist']
    a_,b_,c0,c1=MOT['Waist']; UT=LT*c0*T(rot(Y,w[1])@rot(X,w[0])@rot(Z,w[2]))*c1.inv()
    for n,ix in(('rh',3),('lh',4)):
        A,B=spot(a[ix],M,UT),spot(b[ix],M,UT); q=A*(1-e)+B*e
        if a[ix]!=b[ix] and np.linalg.norm(A-B)>.8 and not(a[ix][0]=='m' and b[ix][0]=='m'): q=q+np.array([.22 if n=='rh' else -.2,0,-.18])*np.sin(np.pi*e)  # arc out round the body
        p[n]=q
    # props
    axis=-M.R[:,2]; r=None
    if 12.4<=t<=17.55:
        if t<13.0 or t>16.35: # sliding out of / into its channel under the barrel, held at the top
            s=(p['rh']-onMusket(M,FULL-.55,(0,-.22,0)))@axis; r=('rod',p['rh']+axis*.12-axis*0, axis)
        else: r=('rod',p['rh'],axis)
    cart=p['rh'] if 5.9<=t<=11.6 else None
    W=solve(p); return W,p,r,cart
if __name__=='__main__':
    for t in np.arange(0,END,.1):
        W,p,_,_=frame(t)
        if p['missR']>.02 or p['missL']>.02: print('%.1f missR %.2f missL %.2f'%(t,p['missR'],p['missL']))
