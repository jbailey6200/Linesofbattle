"""Pistols in the right hand (the arms' pist_ meshes: held at the grip, muzzle along -Z), on foot and mounted.
draw: out of the belt or the saddle holster; ready: muzzle up; aim; fire (the shot is at 0); reload on foot; stow."""
import numpy as np
def poses(s,st,rein):
    SIDE=(-1.5,-.86,-.04); HOLD=(.45,-.62,-1.22); UPR=(-.18,.97,-.16)
    n=np.array(UPR)/np.linalg.norm(UPR); muz=lambda up:tuple(np.array(HOLD)+n*(1.5+up)+np.array((-.12,0,0)))
    f=lambda **k: st(**k)
    stand=dict(footR=(.52,-3,.12),footL=(-.46,-3,-.12))
    side=dict(yaw=24,footR=(.40,-3,-.45),footL=(-.40,-3,.42),footYawR=6,footYawL=48)
    load=lambda **k: f(waist=(-5,-4,0),head=(-14,4),poleL=(-1,-.5,.1),**stand,**k)
    out={
     'belt':  (f(waist=(-6,14,0),head=(-16,8),**stand),(-.36,-.62,-1.00),(-.42,-.86,.28),(-.5,.5,.7),SIDE),
     'out':   (f(waist=(-2,8,0),**stand),(.30,-.05,-1.25),(-.45,.30,-.84),(0,1,0),SIDE),
     'ready': (f(**stand),(1.05,.10,-1.00),(-.02,.96,-.28),(0,.28,.96),SIDE),
     'breath':(f(waist=(-2,0,0),**stand),(1.05,.05,-1.00),(-.02,.96,-.28),(0,.28,.96),SIDE),
     'level': (f(waist=(-2,22,0),head=(0,-34),poleR=(.8,-1,.1),**side),(.62,.86,-2.00),(0,0,-1),(0,1,0),(-1.15,-.75,.45)),
     'kick':  (f(waist=(3,20,0),head=(2,-32),poleR=(.8,-1,.1),**side),(.64,1.16,-1.80),(0,.55,-.83),(0,.83,.55),(-1.15,-.75,.45)),
     # loading: muzzle up in front of the belt, the left hand does the work
     'hold':  (load(),HOLD,UPR,(0,.2,.97),SIDE),
     'pouch': (load(),HOLD,UPR,(0,.2,.97),(-1.02,-.80,.55)),
     'bite':  (load(),HOLD,UPR,(0,.2,.97),(-.34,1.06,-1.02)),
     'pour':  (load(),HOLD,UPR,(0,.2,.97),muz(.12)),
     'ramup': (load(),HOLD,UPR,(0,.2,.97),muz(.75)),
     'ramdn': (load(),HOLD,UPR,(0,.2,.97),muz(.05)),
     'pan':   (load(),HOLD,(-.45,.30,-.84),(0,1,0),(-.02,-.42,-1.70)),
    }
    out.update({
     'holster':(s(waist=(-20,-4,-4),head=(-12,4)),(.72,-.62,-1.55),(.10,-.90,-.40),(0,-.4,.9),rein),
     'mready': (s(waist=(-2,0,0)),(1.12,.35,-.98),(.02,.96,-.28),(0,.28,.96),rein),
     'mlevel': (s(waist=(-6,14,-2),head=(4,-12),poleR=(.8,-1,.1)),(1.05,.82,-2.05),(.06,-.12,-1),(0,1,0),rein),
     'mkick':  (s(waist=(0,12,-2),head=(4,-10),poleR=(.8,-1,.1)),(1.07,1.14,-1.82),(.04,.48,-.88),(0,.88,.48),rein),
    })
    return out
CL={
 'pistol_draw':[(0,'belt'),(.15,'belt'),(.42,'out'),(.75,'ready')],
 'pistol_ready':[(0,'ready'),(1.2,'breath'),(2.4,'ready')],
 'pistol_aim':[(0,'ready'),(.55,'level')],
 'pistol_fire':[(0,'level'),(.09,'kick'),(.45,'level'),(.7,'level')],
 'pistol_reload':[(0,'level'),(.8,'hold'),(1.3,'pouch'),(1.8,'pouch'),(2.5,'bite'),(2.9,'bite'),(3.6,'pour'),(4.4,'pour'),(4.9,'ramup'),(5.4,'ramdn'),(5.9,'ramup'),(6.4,'ramdn'),
                  (7.0,'ramup'),(7.6,'pan'),(8.4,'pan'),(9.0,'hold'),(9.6,'ready')],
 'pistol_stow':[(0,'ready'),(.35,'out'),(.62,'belt'),(.75,'belt')],
 'ride_pistol_draw':[(0,'holster'),(.15,'holster'),(.70,'mready')],
 'ride_pistol_ready':[(0,'mready'),(1.2,'mready')],
 'ride_pistol_aim':[(0,'mready'),(.55,'mlevel')],
 'ride_pistol_fire':[(0,'mlevel'),(.09,'mkick'),(.30,'mkick'),(.7,'mready')],   # ends muzzle up, where it can be seen, and where the stow begins
 'ride_pistol_stow':[(0,'mready'),(.55,'holster'),(.70,'holster')],
}
