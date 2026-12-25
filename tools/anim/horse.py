"""The game's horse (Assets/Horses/horse_basic) for pictures: its own joints and gaits (horse.json, read from the model),
drawn with plain rounded shapes of each part's size, because the pack's meshes live on Roblox. In studs as drawn in the game:
ground y = 0, facing -Z, the horse's root at x = z = 0."""
import json, os, numpy as np
from rig import *
H=json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'horse.json'))); K=.88        # Horses.SCALE
def cf(c,k=1): return T(np.array(c[3:],float).reshape(3,3),np.array(c[:3],float)*k)
REST={p['name']:cf(p['cf'],K) for p in H['parts']}; ROOT=REST['HumanoidRootPart']
STRIDE=dict(walk=4.2,trot=6.3,canter=10,gallop=14)
SEAT=T(None,(0,6.836,.417))                                                       # a rider's root on the standing horse (Horses.seat, RIDER_UP)
_in=REST['Torso'].inv()*SEAT
def slerp(a,b,u):
    from scipy.spatial.transform import Rotation as Q, Slerp
    return Slerp([0,1],Q.from_matrix(np.stack([a,b])))(u).as_matrix()
def track(g,name,t):
    F=[(k['t'],k['p'][name]) for k in H['clips'][g] if name in k['p']]
    if not F: return T()
    E=H['clips'][g][-1]['t']; t%=E; i=max([j for j in range(len(F)) if F[j][0]<=t] or [len(F)-1]); a=F[i]; b=F[(i+1)%len(F)]; span=(b[0]-a[0])%E or 1; u=min(1,((t-a[0])%E)/span); u=u*u*(3-2*u)
    A,B=cf(a[1],K),cf(b[1],K); return T(slerp(A.R,B.R,u),A.p*(1-u)+B.p*u)
def pose(g,t):
    """part name -> T, and the rider's root as 'Seat'"""
    V={'HumanoidRootPart':ROOT}; left=list(H['joints'])
    while left:
        for j in left:
            if j['p0'] in V: V[j['p1']]=V[j['p0']]*cf(j['c0'],K)*track(g,j['p1'],t)*cf(j['c1'],K).inv(); left.remove(j); break
        else: break
    V['Seat']=V['Torso']*_in; return V
def run(speed,dist): g='gallop' if speed>15.5 else 'canter' if speed>11 else 'trot' if speed>6.5 else 'walk' if speed>.6 else 'idle'; return g,(dist/STRIDE[g]*H['clips'][g][-1]['t'] if g!='idle' else dist)
# part, (from, thickness across and along), (to, ...), colour: rounded shapes in the model's own standing frame, unscaled
BAY,DARK=(.16,.065,.028),(.02,.016,.014)
SHAPES=[('Torso',(0,5.05,-.75),(.98,1.42,1.2),(0,5.15,1.3),(1.0,1.36,1.3),BAY),('torsoback',(0,5.2,1.9),(1.0,1.36,1.2),(0,5.15,3.75),(1.02,1.38,1.25),BAY),
 ('neck',(0,5.5,-1.35),(.72,1.25,1.05),(0,7.15,-3.55),(.44,.62,.60),BAY),('neck',(0,6.75,-1.35),(.12,.45,.5),(0,7.75,-3.35),(.10,.42,.42),DARK),
 ('FakeHead',(0,7.05,-3.75),(.46,.62,.60),(0,6.35,-4.55),(.36,.42,.42),BAY),('FakeHead',(0,6.35,-4.55),(.34,.40,.40),(0,5.75,-5.05),(.29,.33,.30),BAY),
 ('ears',(-.24,7.6,-3.75),(.11,.10,.11),(-.27,8.0,-3.8),(.04,.05,.04),BAY),('ears',(.24,7.6,-3.75),(.11,.10,.11),(.27,8.0,-3.8),(.04,.05,.04),BAY),
 ('tail',(0,5.7,4.95),(.22,.3,.26),(0,2.6,6.0),(.20,.5,.24),DARK)]
for s,U,L,F in((1,'RFLeg1','LFLeg2','RFHoof'),(-1,'LFleg1','RFLeg2','LFHoof')):
    x=.5*s; SHAPES+=[(U,(x,3.9,-.92),(.38,.5,.52),(x,2.45,-.80),(.25,.3,.28),BAY),(L,(x,2.35,-.76),(.24,.26,.25),(x,.75,-.76),(.17,.2,.19),DARK),(F,(x,.62,-.82),(.2,.2,.22),(x,.16,-1.0),(.29,.16,.38),DARK)]
for s,U,L,C,F in((1,'RBLeg1','BRLeg2','BRLeg3','RBHoof'),(-1,'LBLEG1','BLLeg2','BLLeg3','LBHoof')):
    x=.47*s; SHAPES+=[(U,(x,5.0,3.85),(.55,.7,.85),(x,3.8,3.75),(.40,.4,.5),BAY),(L,(x,3.8,3.95),(.30,.36,.42),(x,2.7,4.5),(.22,.25,.25),BAY),(C,(x,2.7,4.5),(.22,.26,.25),(x,.95,4.2),(.17,.2,.19),DARK),(F,(x,.8,4.1),(.2,.2,.22),(x,.16,3.85),(.28,.16,.38),DARK)]
