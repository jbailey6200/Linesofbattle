"""How near the weapons come at each contact of the sword scenes, what they pass through, and the shift of the hands that
would make them touch (paste into sword_scenes.MEET).   python meet.py [scene part]"""
import sys, numpy as np, scenes as Q, ride
from scenes import SC, ROLES, MARK, seg, world, frame
from rig import *
def near(P,O):
    s=np.linspace(0,1,80)[:,None]; A=P[0]*(1-s)+P[1]*s; B=O[0]*(1-s)+O[1]*s; D=A[:,None]-B[None]; L=np.linalg.norm(D,axis=2); i,j=np.unravel_index(L.argmin(),L.shape); return L[i,j],B[j]-A[i]
def arms(n,r,t): W=world(r,frame(n,r,t)[0]); return seg(W['Musket'],r.endswith('_s')),W
if __name__=='__main__':
  for n,S in SC.items():
      if len(sys.argv)>1 and sys.argv[1] not in n: continue
      roles=[r for r in ROLES if r in S]
      if not any(r.endswith('_s') for r in roles): continue
      for f in roles:
          if f[0]=='d': continue
          for d in roles:
              if d[0]!='d' or (f[-1]!='s' and d[-1]!='s'): continue
              line=[]; done=set()
              for c in S['contacts']:
                  g,v=min((near(arms(n,f,t)[0],arms(n,d,t)[0]) for t in(c-.02,c,c+.03)),key=lambda x:x[0]); R=rot(Y,MARK[f[0]]); w=R.T@v if False else v
                  q=world(f,{'x':T()})['x'].R.T@v; line.append('%.2f:%.2f (%s)'%(c,g,','.join('%.2f'%x for x in q)))
              worst=(9,0,'')
              for t in np.arange(0,(S.get('kill') or S['seconds'])-.1,.05):
                  A,WA=arms(n,f,t); B,WB=arms(n,d,t)
                  for M,W,who in((A,WB,f+' in '+d),(B,WA,d+' in '+f)):
                      for part,h in(('Head',.6),('UpperTorso',.9)):
                          g=near(M,(W[part].pt((0,-h,0)),W[part].pt((0,h,0))))[0]; worst=min(worst,(g-(.6 if part=='Head' else .8),t,who+' '+part))
              print('%-13s %-4s on %-4s'%(n,f,d),' '.join(line),' | nearest a body %.2f at %.2f, %s'%worst)
