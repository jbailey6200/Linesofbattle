"""What a regiment does between fights (Jeremy, Dec 25: "do the animations"): a square's kneeling men, bayonets out, the
winners' cheer, and light infantry at their stakes. Keys as in drill.py; exported packed to FieldKeys.luau.
In the stake clips the musket's axis is the maul's handle (the game hides the one and shows the other on it).
    python tools/anim/field.py [check]"""
import os,sys; HERE=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,HERE)
import numpy as np, drill, kneel
from drill import MP,ST,mk,st,G,F,FULL,g,MS
fore=('m',F); D=kneel.DROP
# butt on the ground by the right knee, the bayonet at a horse's chest
def plant(y): return mk((.66,-2.93,.32),.02,(-.12,.78+y,-.61),(0,.6,.8))
MP.update({'plant':plant(0),'plant2':plant(.015),
 'up':  mk((1.12,2.5,-.12),1.95*MS,(-.22,1,-.05),(0,0,-1)),            # held up at the balance in his right fist
 'up2': mk((1.40,1.50,-.70),1.95*MS,(-.10,1,-.18),(0,0,-1)),
 'order':mk((-1.18,-2.95,-.75),.02,(.03,1,.02),(0,0,-1)),           # grounded at the left foot
 'maul_low': mk((.10,-.72,-1.30),.55,(-.05,.05,-1),(0,1,0)),
 'maul_top': mk((.30,1.72,-.35),.55,(-.06,.72,.62),(0,-.62,.72)),
 'maul_hit': mk((.05,-.42,-1.42),.55,(-.03,-.40,-.92),(0,.9,-.4)),
 'grab':mk((.0,-1.45,-1.55),1.0,(-1,0,0),(0,1,0)),'heave':mk((.0,-.25,-1.10),1.0,(-1,0,0),(0,1,0)),
})
ST.update({
 'plant': kneel.v(root=(0,-D-.02,0),waist=(-13,-8,0),head=(8,2),poleR=(1,-.6,.4),poleL=(-1,-.5,.1)),
 'plant2':kneel.v(root=(0,-D-.02,0),waist=(-15,-8,0),head=(10,6),poleR=(1,-.6,.4),poleL=(-1,-.5,.1)),
 'cheer': st(root=(0,.12,0),waist=(9,-6,0),head=(14,0),poleR=(1,-.2,0),poleL=(-1,-.2,0)),
 'cheer2':st(root=(0,-.12,0),waist=(2,0,0),head=(8,0),footR=(.55,-3,.1),footL=(-.55,-3,-.1),poleR=(1,-.3,0),poleL=(-1,-.3,0)),
 'fist':  st(root=(0,.12,0),waist=(8,-4,4),head=(14,4),poleR=(1,-.1,.2)),
 'fist2': st(waist=(1,2,0),head=(8,0),poleR=(1,-.5,.3)),
 'low':   st(root=(0,-.20,0),waist=(-24,0,0),head=(-4,0),footR=(.75,-3,.45),footL=(-.6,-3,-.55),footYawR=-20),
 'top':   st(root=(0,-.04,.05),waist=(10,-10,0),head=(-4,0),footR=(.75,-3,.45),footL=(-.6,-3,-.55),footYawR=-20),
 'hit':   st(root=(0,-.32,-.05),waist=(-30,4,0),head=(0,0),footR=(.75,-3,.45),footL=(-.6,-3,-.55),footYawR=-20),
 'bend':  st(root=(0,-.55,.10),waist=(-42,0,0),head=(6,0),footR=(.7,-3,.2),footL=(-.7,-3,-.4)),
 'lift':  st(root=(0,-.10,.10),waist=(-8,0,0),head=(-6,0),footR=(.7,-3,.2),footL=(-.7,-3,-.4)),
})
H1,H2=('m',.95),('m',.25)                              # both hands on the maul's handle
A1,A2=('w',(-1.75,-.55,-.35)),('m',1.95*MS)
TOP=('w',(1.02,2.6,-.12)); MIDF=('w',(1.35,1.50,-.60)); LH=('m',2.35)
CL={
 'brace_down':[(0,'port','kport',g,fore),(.34,'port','half',g,fore),(.80,'plant','plant',('m',1.95),('m',2.85))],
 'brace':     [(0,'plant','plant',('m',1.95),('m',2.85)),(1.5,'plant2','plant2',('m',1.95),('m',2.85)),(3.0,'plant','plant',('m',1.95),('m',2.85))],
 'cheer_musket':[(0,'up2','cheer2',A2,A1),(.34,'up','cheer',A2,A1),(.55,'up','cheer',A2,A1),(1.1,'up2','cheer2',A2,A1)],
 'cheer_fist':[(0,'order','fist2',MIDF,LH),(.30,'order','fist',TOP,LH),(.50,'order','fist',TOP,LH),(1.0,'order','fist2',MIDF,LH)],
 'stake_drive':[(0,'maul_low','low',H1,H2),(.55,'maul_top','top',H1,H2),(.70,'maul_top','top',H1,H2),(.88,'maul_hit','hit',H1,H2),(1.0,'maul_hit','hit',H1,H2),(1.3,'maul_low','low',H1,H2)],
 'stake_pull':[(0,'grab','bend',('m',.35),('m',1.65)),(.35,'grab','bend',('m',.35),('m',1.65)),(.95,'heave','lift',('m',.35),('m',1.65)),(1.15,'heave','lift',('m',.35),('m',1.65)),(1.6,'grab','bend',('m',.35),('m',1.65))],
}
def use(n): drill.K[:]=CL[n]; return CL[n][-1][0]
if __name__=='__main__':
    for n in CL:
        E=use(n); m=[drill.frame(t)[1] for t in np.linspace(0,E,40)]
        print(n,'misses R %.2f L %.2f'%(max(p['missR'] for p in m),max(p['missL'] for p in m)))
    if 'check' in sys.argv: sys.exit()
    from export_scenes import pack,unpack,HEAD,OUT
    from export import ORDER,mot,quat
    FPS,SPAN,L=20,7.0,list(HEAD); L[1]="-- Made by tools/anim/field.py: a square's kneeling men, the cheer, the stakes. Packed as SceneKeys (KeyClips.unpack)."
    for n in CL:
        E=use(n); k=round(E*FPS); out=[]; prev={}
        for i in range(k+1):
            W=drill.frame(i*E/k)[0]
            for j in ORDER:
                a,b,c0,c1=mot(j); tr=c0.inv()*W[a].inv()*W[b]*c1; q=quat(tr.R)
                if j in prev and q@prev[j]<0: q=-q
                prev[j]=q; out+=[pack(x,SPAN) for x in tr.p]+[pack(max(-1,min(1,x)),1) for x in q]
        L.append('D.clips.%s = { fps = %d, seconds = %.2f, packed = "%s" }'%(n,FPS,E,''.join(out)))
    open(os.path.join(OUT,'FieldKeys.luau'),'w').write('\n'.join(L+['return D'])+'\n')
