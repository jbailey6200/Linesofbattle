"""Charge and hand-to-hand clips. Same key format and solver as drill.py; load with use('thrust')."""
import drill, numpy as np
from drill import MP,ST,mk,st,G,F,FULL,g,MS
g2=('m',G+1.0*MS)
MP.update({
 'guard':mk((.60,-.28,-.42),G,(-.16,.20,-1),(0,1,0)),
 'draw': mk((.66,-.26,-.12),G,(-.14,.12,-1),(0,1,0)),
 'lunge':mk((.36,.10,-1.28),G,(-.06,.08,-1),(0,1,0)),
 'parry':mk((.44,.02,-.72),G,(-.62,.62,-.60),(0,1,0)),
 'wind': mk((.62,-.05,-.62),G,(-.05,.92,-.30),(0,.2,1)),
 'butt': mk((.30,.88,-1.22),G,(.40,.10,.90),(0,-1,.1)),
 'hitM': mk((.56,-.30,-.22),G,(-.35,.62,-.60),(0,1,0)),
 'run':  mk((.60,-.18,-.55),G,(-.14,.24,-1),(0,1,0)),
 'run2': mk((.60,-.10,-.50),G,(-.14,.18,-1),(0,1,0)),
})
B=dict(yaw=-32,waist=(-6,-14,0),head=(-2,0),footR=(.55,-3,.62),footL=(-.38,-3,-.55),footYawR=-48,footYawL=-8,poleR=(1,-.7,.6),poleL=(-.5,-1,0),root=(0,-.12,0))
def v(**k): d=dict(B); d.update(k); return st(**d)
ST.update({
 'guard':v(),
 'breath':v(root=(0,-.15,0),waist=(-7,-14,0)),
 'draw':v(root=(0,-.16,.14),waist=(-2,-24,0)),
 'lunge':v(root=(0,-.34,-.42),yaw=-24,waist=(-20,8,0),head=(8,0),footL=(-.36,-3,-1.35)),
 'parry':v(root=(0,-.14,.10),waist=(2,4,4),head=(0,-4)),
 'wind':v(root=(0,-.12,.05),yaw=-34,waist=(0,-26,0)),
 'butt':v(root=(0,-.18,-.35),yaw=8,waist=(-12,24,0),head=(4,0),footR=(.5,-3,-.35),footYawR=-15,footL=(-.42,-3,-.45)),
 'hit':v(root=(.06,-.22,.38),waist=(16,-22,-9),head=(22,14),footR=(.62,-3,.98)),
 'hit2':v(root=(.03,-.26,.26),waist=(-12,-16,-4),head=(-16,6)),
})
# run: one step pair in 0.62 s; feet along the path, lean forward, opposite hips
def rn(R,L,h,tw): return st(root=(0,h,0),yaw=-8+tw,waist=(-16,-10-tw,0),head=(10,0),footR=(.42,)+R,footL=(-.42,)+L,poleR=(1,-.7,.6),poleL=(-.5,-1,0))
ST.update({'r0':rn((-3,-.95),(-2.45,1.15),-.16,5),'r1':rn((-3,-.05),(-2.05,.35),-.22,0),'r2':rn((-2.85,.80),(-2.35,-.75),.02,-4),
           'r3':rn((-2.45,1.15),(-3,-.95),-.16,-5),'r4':rn((-2.05,.35),(-3,-.05),-.22,0),'r5':rn((-2.35,-.75),(-2.85,.80),.02,4)})
q=.62/6
CL={
 'charge':[(i*q,'run' if i%3 else 'run2','r%d'%(i%6),g,('m',F)) for i in range(7)],
 'guard':[(0,'guard','guard',g,('m',F)),(1,'guard','breath',g,('m',F)),(2,'guard','guard',g,('m',F))],
 'thrust':[(0,'guard','guard',g,('m',F)),(.28,'draw','draw',g,('m',F)),(.46,'lunge','lunge',g,('m',F-.35)),(.62,'lunge','lunge',g,('m',F-.35)),(1.05,'guard','guard',g,('m',F))],
 'parry':[(0,'guard','guard',g,('m',F)),(.2,'parry','parry',g,('m',F)),(.36,'parry','parry',g,('m',F)),(.72,'guard','guard',g,('m',F))],
 'butt':[(0,'guard','guard',g,('m',F)),(.32,'wind','wind',g,g2),(.54,'butt','butt',g,g2),(.68,'butt','butt',g,g2),(1.0,'wind','wind',g,g2),(1.3,'guard','guard',g,('m',F))],
 'hit':[(0,'guard','guard',g,('m',F)),(.12,'hitM','hit',g,('m',F)),(.4,'hitM','hit2',g,('m',F)),(.85,'guard','guard',g,('m',F))],
}
def use(n): drill.K[:]=CL[n]; return CL[n][-1][0]
if __name__=='__main__':
    for n in CL:
        E=use(n); m=[(round(t,2),drill.frame(t)[1]) for t in np.linspace(0,E,40)]
        print(n,'R %.2f L %.2f'%(max(p['missR'] for _,p in m),max(p['missL'] for _,p in m)),[t for t,p in m if max(p['missR'],p['missL'])>.08])
