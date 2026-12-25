"""Swords held straight with the wrist (Jeremy, Dec 25): the blade goes on from the forearm, never across it.
A key's blade direction is therefore the forearm's; the hand comes as near its place as the arm allows. Between keys the
shoulder, the elbow and the blade's roll turn, so the blade stays in line all the way through."""
import numpy as np
from rig import *
OFF=np.array([.5,-.728,0])
HEAD=(np.array([0,1.586,0]),np.array([.60,.62,.60])); TORSO=(np.array([0,.2,0]),np.array([.95,1.0,.45]))
def _inside(P,box,pad):
    c,h=box; d=np.minimum(h+pad-np.abs(P-c),0).min(axis=-1); m=(h+pad-np.abs(P-c)).min(axis=-1); return np.where(d<0,0,m)
def solve_key(S,UT,h,d,pole,near=None):
    """shoulder turn from the torso, elbow angle: the forearm along d, the hand near h, clear of head and chest."""
    d=nrm(np.array(d,float)); h=np.array(h,float); y=-d
    a=np.cross(y,[1,0,0]) if abs(y[0])<.9 else np.cross(y,[0,0,1]); a=nrm(a); b=np.cross(y,a)
    best=None; pole=nrm(np.array(pole,float))
    for phi in np.radians(np.arange(0,360,6)):
        x=np.cos(phi)*a+np.sin(phi)*b; Rf=np.stack([x,y,np.cross(x,y)],1)
        for th in np.arange(0,136,5.):
            R=Rf@rot(X,-th); el=S+R@OFF; hand=el+LO*d
            P=UT.inv(); pts=np.stack([P.pt(el),P.pt(el+.45*d),P.pt(hand),P.pt(hand+.6*d),P.pt(hand+1.4*d)])
            c=((hand-h)**2).sum()+3*_inside(pts[:3],TORSO,.30).sum()+3*_inside(pts,HEAD,.30).sum()
            e=nrm(el-S+1e-9); c+=.12*(1-e@pole)
            Rel=UT.R.T@R
            c+=.25*max(0,x@UT.R[:,0]*-1)          # the hand not turned inside out
            if near is not None: c+=.05*np.arccos(np.clip((np.trace(near.T@Rel)-1)/2,-1,1))**2
            if best is None or c<best[0]: best=(c,Rel,th,hand,np.linalg.norm(hand-h))
    return best[1:]
BASE=np.stack([[1.,0,0],[0,0,-1.],[0,1.,0]],1)   # sabre axes in the hand: its -Z (point) along the hand's -Y
def grip(roll): return rot(Y,roll)@BASE
def roll_for(Rhand,up):
    """degrees about the forearm that bring the blade's back nearest `up`"""
    v=(Rhand.T@np.array(up,float)); k=(Rhand@BASE)[:,1]; b=BASE[:,1]
    return float(np.degrees(np.arctan2(np.cross(b,v)[1],b@v-b[1]*v[1])))
