"""Swords held as a man holds them (Jeremy, Dec 25: "should be straight wit the wrist", then "something about them still is
unnatural"). The grip lies inside the fist: the blade leaves past the thumb in line with the hand, the guard is round the
knuckles, and the wrist bends to bring hand and blade toward the line of the forearm. Shoulder, elbow and wrist are solved
together for each key and turned between keys, so the sword never moves in the fist."""
import numpy as np
from scipy.optimize import least_squares
from rig import *
GRIP=np.array([0,0,-.24])        # the sword in the hand: its middle this far toward the thumb, the guard at the fist's edge
WRIST=T(None,(0,-.5009,0)); PALM=T(None,(0,.125,0)).inv(); HALF=.2586   # the rig's elbow and wrist joints
EASY=-58                         # degrees the wrist bends when nothing asks otherwise: the blade 32 off the forearm
HEAD=(np.array([0,1.586,0]),np.array([.60,.62,.60])); TORSO=(np.array([0,.2,0]),np.array([.95,1.0,.45]))
def wrist(wp,wt):
    """The wrist joint's turn. A bent block hand would sink a corner into the cuff, so it slides out of the sleeve as it bends."""
    b=np.sin(np.radians(abs(wp))); return T(rot(Y,wt)@rot(X,wp),rot(Y,wt)@np.array([0,-.30*b,-.125*b]))   # and stays on the forearm's middle
def rv(v):
    a=np.linalg.norm(v); return np.eye(3) if a<1e-9 else rot(np.array(v)/a,np.degrees(a))
def hand(S,R,th,wp,wt):
    """elbow, hand frame"""
    U=T(R,S)*T(None,(-.5,.3943,0)).inv(); L=U*T(None,(0,-.3342,0))*T(rot(X,th))*T(None,(0,HALF,0)).inv()
    return (U*T(None,(0,-.3342,0))).p, L, L*WRIST*wrist(wp,wt)*PALM
def _in(P,box,pad): return max(0,(box[1]+pad-np.abs(P-box[0])).min())
def solve_key(S,UT,h,d,up,pole,near=None):
    """(shoulder turn from the torso, elbow, wrist bend, wrist twist): the sword along d with its back toward up, the hand
    near h, the elbow toward pole, clear of head and chest."""
    d=nrm(np.array(d,float)); up=np.array(up,float); up=nrm(up-(up@d)*d); h=np.array(h,float); pole=nrm(np.array(pole,float)); I=UT.inv()
    def res(q):
        R=UT.R@rv(q[:3]); el,L,H=hand(S,R,*q[3:]); p=[I.pt(x) for x in (el,L.p,H.p)]
        out=[*(2*(H.p-h)),*(4*(-H.R[:,2]-d)),*(1.1*(H.R[:,1]-up)),.5*(q[4]-EASY)/60,.6*q[5]/40,1.2*max(0,q[3]-85)/40,.5*(1-nrm(el-S+1e-9)@pole),
             *(4*_in(x,TORSO,.38) for x in p),*(4*_in(x,HEAD,.42) for x in p),.6*max(0,-(R[:,0]@UT.R[:,0]))]
        return out+([.12*x for x in (rv(q[:3])-near).ravel()] if near is not None else [0]*9)
    lo,hi=[-7]*3+[2,-78,-45],[7]*3+[125,15,45]; best=None
    for ax in (0,60,120,170):
        for tw in (-40,30):
            for th in (20,80):
                a=rot(Y,tw)@rot(X,ax); w=np.array([a[2,1]-a[1,2],a[0,2]-a[2,0],a[1,0]-a[0,1]]); an=np.arccos(np.clip((np.trace(a)-1)/2,-1,1)); w=nrm(w+1e-9)*an
                r=least_squares(res,[*w,th,-50,0],bounds=(lo,hi),x_scale=[1,1,1,50,50,50],max_nfev=60)
                if best is None or r.cost<best.cost: best=r
    q=best.x; H=hand(S,UT.R@rv(q[:3]),*q[3:])[2]
    return rv(q[:3]),q[3],q[4],q[5],float(np.linalg.norm(H.p-h)),float(np.degrees(np.arccos(np.clip(-H.R[:,2]@d,-1,1)))),float(np.degrees(np.arccos(np.clip(H.R[:,1]@up,-1,1))))
