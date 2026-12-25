"""Infantry sabre on foot (the arms' side_briquet: grip in the fist, blade along -Z, edge down), the musket slung on his back.
Twins of fight.py's clips, same lengths and moments of contact, so the brawl picks them the same way: charge, guard, cut
(for the thrust), stab (for the butt stroke), parry, hit; and draw, played backwards to sheathe it."""
import numpy as np
import fight
HIP=(-1.22,-.50,-.62); HANG=(-.04,-.60,.80); HANG_UP=(0,.80,.60)   # the hilt at his left hip, the blade down and back (ArmsKit.HIP)
SH=(-1.40,-.60,-.12)       # his left hand by the scabbard
FWD=(-1.10,.02,-.98); AFT=(-1.48,-.48,.48)   # and thrown forward or back against the sword arm
def poses(s,st,rein):
    B=dict(yaw=22,waist=(-7,4,0),head=(-2,0),footR=(.46,-3,-.66),footL=(-.42,-3,.58),footYawR=4,footYawL=42,poleR=(1,-.6,.3),poleL=(-1,-.3,.5),root=(0,-.14,0))
    f=lambda **k: st(**{**B,**k})
    def run(i,up):   # arms against legs, as a man runs: the left swings right through, the sword arm pumps a little
        w=np.cos(np.pi*i/3); g={k:v for k,v in fight.ST['r%d'%i].items() if k not in('poleR','poleL','yaw','waist')}
        return (g|dict(yaw=0,waist=(-15,-5-9*w,0),poleR=(1,-.4,.4),poleL=(-1,-.3,.5)),(1.55,.62+up,-1.22+.20*w),(.10,.80,-.55-.10*w),(0,.55,.80),(-1.24-.14*w*-1,-.34+.18*w,-.18-.70*w))
    out={
     'hguard': (f(),(1.10,.05,-1.55),(-.16,.55,-.82),(0,.82,.55),SH),
     'hbreath':(f(root=(0,-.17,0),waist=(-8,4,0)),(1.10,-.01,-1.55),(-.16,.57,-.80),(0,.78,.6),SH),
     # the cut: up over the right shoulder, down across his man to the left
     'hhigh':  (f(root=(0,-.10,.10),waist=(2,-26,-5),head=(-2,4)),(1.75,1.85,-.20),(.10,.72,.68),(0,-.68,.72),FWD),
     'hover':  (f(root=(0,-.18,-.18),waist=(-10,-8,-4)),(1.55,1.45,-1.20),(.02,.82,-.55),(0,.5,.8),SH),
     'hcut':   (f(root=(0,-.32,-.42),waist=(-22,14,2),head=(6,0),footR=(.46,-3,-1.25)),(.80,.62,-2.15),(-.30,-.22,-.93),(0,1,0),AFT),
     'hlow':   (f(root=(0,-.32,-.42),waist=(-24,30,3),head=(4,2),footR=(.46,-3,-1.25)),(-.12,-.28,-1.72),(-.72,-.50,-.48),(0,1,0),AFT),
     # the stab: drawn back beside him, then his whole weight behind the point
     'hback':  (f(root=(0,-.18,.14),waist=(-2,-30,0),head=(0,2)),(1.35,.30,-.42),(-.14,.06,-1),(0,1,0),FWD),
     'hstab':  (f(root=(0,-.36,-.48),waist=(-18,22,0),head=(8,0),footR=(.46,-3,-1.35)),(.80,.85,-2.45),(-.05,-.05,-1),(0,1,0),AFT),
     'hparry': (f(root=(0,-.14,.10),waist=(2,2,3),head=(0,-3)),(.95,.52,-1.30),(-.80,.55,-.22),(.2,.8,.5),SH),
     'hhit':   (f(root=(.06,-.22,.36),waist=(16,-16,-9),head=(20,12),footL=(-.42,-3,.95)),(1.35,-.10,-.75),(.42,.72,-.40),(0,.4,.9),(-1.25,-.20,-.60)),
     'hhit2':  (f(root=(.03,-.26,.24),waist=(-12,-8,-4),head=(-16,6)),(1.15,-.10,-1.05),(.10,.70,-.60),(0,.6,.8),SH),
     # out of the scabbard, across his body and up
     'hgrasp': (f(yaw=4,waist=(-6,40,0),head=(-14,14),poleR=(.3,.1,-1)),(-.85,-.30,-1.15),HANG,HANG_UP,(-1.38,-.62,-.18)),
     'hpull':  (f(yaw=6,waist=(-6,26,0),head=(-6,8),poleR=(.8,-.2,-1)),(.15,.15,-1.75),(-.72,-.62,-.25),(0,.5,-.85),SH),
     'hsweep': (f(yaw=3,waist=(-10,6,0),head=(0,2)),(.95,.85,-1.95),(-.42,.45,-.78),(0,.8,.6),SH),
    }
    for i in range(6): out['hr%d'%i]=run(i,0 if i%3 else .08)
    return out
q=fight.q
CL={
 'hand_charge':[(i*q,'hr%d'%(i%6)) for i in range(7)],
 'hand_guard':[(0,'hguard'),(1,'hbreath'),(2,'hguard')],
 'hand_cut':[(0,'hguard'),(.26,'hhigh'),(.33,'hhigh'),(.39,'hover'),(.47,'hcut'),(.60,'hlow'),(.70,'hlow'),(1.05,'hguard')],
 'hand_stab':[(0,'hguard'),(.28,'hback'),(.36,'hback'),(.49,'hstab'),(.68,'hstab'),(1.0,'hback'),(1.3,'hguard')],
 'hand_parry':[(0,'hguard'),(.2,'hparry'),(.36,'hparry'),(.72,'hguard')],
 'hand_hit':[(0,'hguard'),(.12,'hhit'),(.4,'hhit2'),(.85,'hguard')],
 'hand_draw':[(0,'hgrasp'),(.12,'hgrasp'),(.32,'hpull'),(.46,'hsweep'),(.60,'hr0')],
}
