"""An officer on foot with his sword (Dec 26: Ward, Render/NamedMan): at the carry, pointing, waving his men on, shouting to
them, giving the word to fire, cheering. And men in a scene (Campaign/Extras): walking wounded, carriers, a bayonet fixed.
Sword clips are more of ride.py's, the rest as field.py's; exported packed to OfficerKeys.luau.
    python tools/anim/officer.py [check]"""
import os,sys; HERE=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,HERE)
import numpy as np
SH=(-1.36,-.60,-.10)      # his left hand on the scabbard
HANG=(-1.52,-.88,-.06)
def poses(st):
    B=dict(footR=(.52,-3,.10),footL=(-.48,-3,-.12),footYawR=-14,footYawL=10,poleR=(1,-.5,.3),poleL=(-1,-.3,.4))
    f=lambda **k: st(**{**B,**k})
    W=dict(footR=(.52,-3,.62),footL=(-.46,-3,-.72),root=(0,-.16,-.10))          # a stride forward
    return {
     'ocarry': (f(),(1.40,-.44,-.72),(-.06,1,.10),(0,-.1,1),SH),
     'ocarryb':(f(root=(0,-.03,0),waist=(1.5,2,0),head=(0,14)),(1.40,-.48,-.70),(-.06,1,.13),(0,-.13,1),SH),
     'ocarryc':(f(root=(0,-.01,0),waist=(-1,-3,0),head=(-3,-20)),(1.40,-.45,-.72),(-.06,1,.10),(0,-.1,1),SH),
     # up over his head, and the point down at them
     'oraise': (f(root=(0,.02,0),waist=(5,-8,-3),head=(12,4)),(1.42,2.28,-.30),(-.10,1,-.10),(0,.1,1),(-1.35,-.35,-.45)),
     'oraiseb':(f(root=(0,-.02,0),waist=(3,-6,-3),head=(9,0)),(1.42,2.20,-.36),(-.08,1,-.16),(0,.16,1),(-1.35,-.38,-.45)),
     'opoint': (f(**W,waist=(-9,16,2),head=(8,-10)),(.98,1.02,-2.20),(-.03,.10,-1),(0,1,.1),(-1.45,-.15,.45)),
     'oshout': (f(**W,waist=(-13,17,2),head=(16,-10)),(.98,1.06,-2.20),(-.03,.16,-1),(0,1,.16),(-1.45,-.20,.50)),
     # come on: the blade swept back and forward over his shoulder
     'oback':  (f(root=(0,-.02,.10),waist=(4,-24,-4),head=(6,26)),(1.70,1.95,.05),(.25,.62,.74),(0,-.74,.62),(-1.20,.20,-.95)),
     'osweep': (f(**W,waist=(-8,6,0),head=(8,0)),(1.25,1.95,-1.35),(.05,.80,-.60),(0,.6,.8),(-1.45,-.25,.30)),
     # half round to his men, his left hand beckoning, then by his mouth
     'ocall':  (f(yaw=48,waist=(2,34,0),head=(6,30),footR=(.62,-3,-.30),footL=(-.55,-3,.30),footYawR=30,footYawL=62,poleL=(-1,-.2,-.3)),(1.30,-.30,-.95),(.10,.72,-.68),(0,.68,.72),(-1.72,1.55,-.15)),
     'ocallb': (f(yaw=48,waist=(-3,30,0),head=(2,30),footR=(.62,-3,-.30),footL=(-.55,-3,.30),footYawR=30,footYawL=62,poleL=(-1,-.2,-.3)),(1.30,-.36,-.95),(.10,.68,-.72),(0,.72,.68),(-.95,.55,-1.45)),
     # the word to fire: hard down
     'odown':  (f(root=(0,-.12,-.06),waist=(-14,8,3),head=(12,-4)),(1.15,-.05,-1.80),(-.02,-.30,-.95),(0,.95,-.3),(-1.42,-.40,.30)),
    }
CL={
 'hand_off_carry':[(0,'ocarry'),(1.3,'ocarryb'),(2.1,'ocarryb'),(3.3,'ocarryc'),(4.2,'ocarryc'),(5.2,'ocarry')],
 'hand_off_raise':[(0,'ocarry'),(.34,'oraise'),(.9,'oraiseb'),(1.6,'oraise')],
 'hand_off_fire':[(0,'oraise'),(.17,'odown'),(.75,'odown'),(1.35,'ocarry')],
 'hand_off_point':[(0,'ocarry'),(.32,'oraise'),(.62,'oraiseb'),(.84,'opoint'),(1.05,'oshout'),(1.40,'opoint'),(1.70,'oshout'),(2.1,'opoint'),(2.7,'ocarry')],
 'hand_off_wave':[(0,'ocarry'),(.30,'oback'),(.42,'oback'),(.62,'osweep'),(.80,'opoint'),(1.0,'opoint'),(1.30,'oback'),(1.40,'oback'),(1.60,'osweep'),(1.78,'opoint'),(2.1,'oshout'),(2.8,'ocarry')],
 'hand_off_call':[(0,'ocarry'),(.45,'ocall'),(.75,'ocallb'),(1.05,'ocall'),(1.35,'ocallb'),(1.65,'ocall'),(1.95,'ocallb'),(2.6,'ocarry')],
 'hand_off_cheer':[(0,'oraiseb'),(.30,'oraise'),(.55,'oback'),(.70,'oback'),(1.05,'oraiseb')],
}
LOOPS=('hand_off_carry','hand_off_cheer')
# ── men in a scene ───────────────────────────────────────────────────────────────────────────
import drill
from drill import MP,ST,mk,st,G,F,FULL,g,MS
W1,W2=('w',(-.55,-.30,-.98)),('w',(.62,-.18,-.98))
def step(R,L,h,**k): return st(**{**dict(root=(0,h,0),footR=(.45,)+R,footL=(-.45,)+L,poleR=(1,-.5,.3),poleL=(-1,-.4,.3)),**k})
MP['away']=mk((.6,-40,-.4),G,(0,1,0),(0,0,1))            # nothing in his hands (the renderer hides the musket)
# a musket for a crutch, muzzle down under his right arm
def crutch(z): return mk((1.42,-2.9,z),FULL,(-.03,-1,.02*z),(0,0,-1))
for i,z in enumerate((-.75,-.30,.20,-.20)): MP['crutch%d'%i]=crutch(z)
HURT=dict(waist=(-16,6,6),head=(-12,-6))
ST.update({
 'limp0':step((-2.72,-.55),(-3,.45),-.10,**HURT),'limp1':step((-2.95,-.15),(-3,.05),-.06,**{**HURT,'waist':(-13,2,2)}),
 'limp2':step((-3,.35),(-2.70,-.35),-.24,**{**HURT,'waist':(-22,-3,-5)}),'limp3':step((-2.88,.10),(-3,-.55),-.18,**{**HURT,'waist':(-19,2,0)}),
 'hurt': st(waist=(-13,5,4),head=(-14,8),poleL=(-1,-.4,.3)),'hurt2':st(root=(0,-.05,0),waist=(-16,5,5),head=(-18,4),poleL=(-1,-.4,.3)),
 'load': st(waist=(7,0,0),head=(-6,0),poleR=(1,-.7,.2),poleL=(-1,-.7,.2)),'load2':st(root=(0,-.05,0),waist=(5,0,2),head=(-8,3),poleR=(1,-.7,.2),poleL=(-1,-.7,.2)),
 'lead': st(waist=(-3,0,0),head=(0,0),poleR=(1,-.5,.3),poleL=(-1,-.4,.3)),
 'fixlow':st(root=(0,-.07,0),waist=(-12,34,0),head=(-22,12),poleR=(1,-.35,.1),poleL=(-1,-.3,.2)),
 'fixtop':st(waist=(-2,4,-2),head=(-8,6),poleR=(1,-.35,.1),poleL=(-1,-.3,.2)),
 # a drummer's body; one on a wagon's bench, and a hurt man in the bed of it (the legs of both go with them)
 'drum': st(root=(0,-.02,0),waist=(3,-3,0),head=(-4,4),poleR=(1,-.35,.2),poleL=(-1,-.35,.2)),
 'sit':  st(root=(0,0,0),footR=(.50,-2.05,-1.45),footL=(-.50,-2.05,-1.55),waist=(-9,0,0),head=(-4,6),poleR=(1,-.5,.2),poleL=(-1,-.5,.2)),
 'sit2': st(root=(0,-.03,0),footR=(.50,-2.05,-1.45),footL=(-.50,-2.05,-1.55),waist=(-12,3,2),head=(-7,-14),poleR=(1,-.5,.2),poleL=(-1,-.5,.2)),
 'slump':st(root=(0,0,0),footR=(.55,-1.75,-1.75),footL=(-.50,-1.35,-1.35),waist=(-20,6,7),head=(-20,-10),poleR=(1,-.5,.2),poleL=(-1,-.5,.2)),
 'slump2':st(root=(0,-.03,0),footR=(.55,-1.75,-1.75),footL=(-.50,-1.35,-1.35),waist=(-24,4,9),head=(-26,-4),poleR=(1,-.5,.2),poleL=(-1,-.5,.2)),
 'look':  st(waist=(0,26,0),head=(-4,34)),
})
SIDE=('w',(-.62,-.46,-.66)); HIPB=('b',(-.12,-.52,-.96)); HL=('m',FULL-1.5)
BUN1,BUN2=('w',(.62,-.42,-1.12)),('w',(-.62,-.42,-1.12))
K={
 # he hobbles on it, his right leg hurt: one step pair in 1.25 s, 5 studs/s
 'limp':[(0,'crutch0','limp0',('m',FULL-2.35),SIDE),(.31,'crutch1','limp1',('m',FULL-2.35),SIDE),(.62,'crutch2','limp2',('m',FULL-2.35),SIDE),(.94,'crutch3','limp3',('m',FULL-2.35),SIDE),(1.25,'crutch0','limp0',('m',FULL-2.35),SIDE)],
 # his left arm hurt: he holds it against him
 'arm_hurt':[(0,'away','hurt',('w',(-.40,-.12,-.94)),('w',(.42,.02,-.80))),(.7,'away','hurt2',('w',(-.40,-.16,-.94)),('w',(.42,-.02,-.80))),(1.4,'away','hurt',('w',(-.40,-.12,-.94)),('w',(.42,.02,-.80)))],
 'bundle':[(0,'away','load',BUN1,BUN2),(.62,'away','load2',('w',(.62,-.47,-1.10)),('w',(-.62,-.47,-1.10))),(1.24,'away','load',BUN1,BUN2)],
 'drum':[(0,'away','drum',('w',(.40,-.66,-1.10)),('w',(-.62,-.24,-.98))),(.14,'away','drum',('w',(.44,-.30,-1.0)),('w',(-.60,-.30,-1.0))),(.27,'away','drum',('w',(.44,-.24,-.98)),('w',(-.52,-.66,-1.10))),(.41,'away','drum',('w',(.44,-.30,-1.0)),('w',(-.60,-.30,-1.0))),(.54,'away','drum',('w',(.40,-.66,-1.10)),('w',(-.62,-.24,-.98)))],
 'sit':[(0,'away','sit',('w',(.40,-.42,-1.05)),('w',(-.40,-.42,-1.05))),(1.3,'away','sit2',('w',(.40,-.48,-1.03)),('w',(-.40,-.46,-1.03))),(2.6,'away','sit',('w',(.40,-.42,-1.05)),('w',(-.40,-.42,-1.05)))],
 'sit_hurt':[(0,'away','slump',('w',(-.40,-.12,-.94)),('w',(.42,.02,-.80))),(1.6,'away','slump2',('w',(-.40,-.16,-.94)),('w',(.42,-.02,-.80))),(3.2,'away','slump',('w',(-.40,-.12,-.94)),('w',(.42,.02,-.80)))],
 'lead':[(0,'away','lead',('w',(1.38,.62,-1.02)),('w',(-1.5,-.86,-.04))),(.62,'away','lead',('w',(1.38,.55,-1.05)),('w',(-1.5,-.86,-.04))),(1.24,'away','lead',('w',(1.38,.62,-1.02)),('w',(-1.5,-.86,-.04)))],
 # the bayonet out of its scabbard at his left hip, on the muzzle, a turn, and the musket up again
 'fix':[(0,'port','port',g,('m',F)),(.45,'mid','cast',('m',F+.55),('m',F)),(.95,'cast','cast',('m',FULL-.6),('m',FULL-1.45)),(1.45,'cast','fixlow',HIPB,HL),(1.70,'cast','fixlow',HIPB,HL),(2.25,'cast','fixtop',('m',FULL+.35),HL),(2.45,'cast','fixtop',('m',FULL+.02),HL),(2.70,'cast','fixtop',('m',FULL+.02,(.10,0,0)),HL),(3.15,'cast','cast',('m',FULL-.7),('m',FULL-1.45)),(3.6,'mid','cast',('m',F+.55),('m',F)),(4.1,'port','port',g,('m',F))],
}
def use(n): drill.K[:]=K[n]; return K[n][-1][0]
if __name__=='__main__':
    import ride,export_ride
    for n in K:
        E=use(n); m=[(round(t,2),drill.frame(t)[1]) for t in np.linspace(0,E,40)]
        print(n,'misses R %.2f L %.2f'%(max(p['missR'] for _,p in m),max(p['missL'] for _,p in m)),[t for t,p in m if max(p['missR'],p['missL'])>.12][:8])
    for n in CL:
        ride.cur[0]=n; [ride.frame(t) for t in np.linspace(0,CL[n][-1][0],5)]
    for n,q in ride._keys.items():
        if n[0]=='o' and n in ride.R and abs(q[4])>.1: print('%-8s hand off %.2f, blade off %2.0f'%(n,q[4],q[5]))
    if 'check' in sys.argv: sys.exit()
    from export_scenes import pack,HEAD,OUT
    from export import ORDER,mot,quat
    SPAN,L=60.0,list(HEAD); L[1]='-- Made by tools/anim/officer.py: an officer with his sword, and the men of a scene. Packed (KeyClips.unpack).'
    SPAN=7.0
    for n in (*CL,*K):
        sword=n in CL; order=export_ride.ORDER if sword else ORDER; mo=export_ride.mot if sword else mot
        E=CL[n][-1][0] if sword else use(n); ride.cur[0]=n; fps=20 if E<4.5 else 12; k=round(E*fps); out=[]; prev={}
        for i in range(k+1):
            W=(ride if sword else drill).frame(min(i*E/k,E-1e-9 if i==k else E))[0]
            for j in order:
                a,b,c0,c1=mo(j); tr=c0.inv()*W[a].inv()*W[b]*c1; q=quat(tr.R)
                if j in prev and q@prev[j]<0: q=-q
                prev[j]=q; out+=[pack(max(-SPAN,min(SPAN,x)),SPAN) for x in tr.p]+[pack(max(-1,min(1,x)),1) for x in q]
        L.append('D.clips.%s = { fps = %d, seconds = %.2f, packed = "%s" }'%(n,fps,E,''.join(out)))
    open(os.path.join(OUT,'OfficerKeys.luau'),'w').write('\n'.join(L+['return D'])+'\n')
