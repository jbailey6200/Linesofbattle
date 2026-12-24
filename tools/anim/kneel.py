"""Light infantry on one knee: down, waiting, aiming, firing, and up again to load on his feet. Same key format
as fight.py. The right knee is on the ground, the left foot in front, the left elbow over the left knee."""
import drill, numpy as np
from drill import MP,ST,mk,st,G,F,g,MS
DROP=.70                       # the hips come down this far: the right thigh upright, its knee on the ground
fore=('m',F)
MP.update({
 'kwait':mk((.62,-.38-DROP,-.90),G,(-.42,.62,-.66),(0,1,.3)),     # across the front knee, muzzle up and forward
 'kwait2':mk((.62,-.42-DROP,-.90),G,(-.42,.61,-.66),(0,1,.3)),
 'kaim': mk((.56,.98-DROP,-.86),G,(0,0,-1),(0,1,0)),
 'kkick':mk((.56,1.04-DROP,-.64),G,(0,.10,-1),(0,1,.1)),
})
K_=dict(root=(0,-DROP,0),footR=(.52,-2.76,1.02),footPitchR=-78,footL=(-.52,-3,-.92),footPitchL=0,footYawR=-6,footYawL=4)
def v(**k): d=dict(K_); d.update(k); return st(**d)
ST.update({
 'kwait':v(waist=(-6,-12,0)),
 'kwait2':v(waist=(-8,-12,0),head=(2,6)),
 'kaim':v(yaw=-12,waist=(-3,-44,0),head=(-3,-2),poleR=(1,-.45,.1),poleL=(-.35,-1,0)),
 'half':st(root=(0,-.34,.05),waist=(-14,-10,0),head=(6,0),footR=(.5,-2.92,.72),footPitchR=-34,footPitchL=0,footL=(-.5,-3,-.60)),
 'kport':st(waist=(0,-12,0),footPitchR=0,footPitchL=0),
})
CL={
 'kneel_down':[(0,'port','kport',g,fore),(.32,'port','half',g,fore),(.70,'kwait','kwait',g,fore)],
 'kneel_wait':[(0,'kwait','kwait',g,fore),(1.5,'kwait2','kwait2',g,fore),(3.0,'kwait','kwait',g,fore)],
 'kneel_aim':[(0,'kwait','kwait',g,fore),(.7,'kaim','kaim',g,fore)],
 'kneel_fire':[(0,'kaim','kaim',g,fore),(.07,'kkick','kaim',g,fore),(.45,'kaim','kaim',g,fore),(.7,'kaim','kaim',g,fore)],
 'kneel_up':[(0,'kaim','kaim',g,fore),(.35,'kwait','kwait',g,fore),(.70,'port','half',g,fore),(1.0,'port','kport',g,fore)],
}
def use(n): drill.K[:]=CL[n]; return CL[n][-1][0]
if __name__=='__main__':
    for n in CL:
        E=use(n); m=[(round(t,2),drill.frame(t)[1]) for t in np.linspace(0,E,40)]
        print(n,'R %.2f L %.2f'%(max(p['missR'] for _,p in m),max(p['missL'] for _,p in m)))
