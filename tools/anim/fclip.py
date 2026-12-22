import sys
exec(open('/tmp/anim/render.py').read())
import fight
k,n=int(sys.argv[1]),int(sys.argv[2]); sc.render.threads_mode='FIXED'; sc.render.threads=1
VIEWS['clip']=((-7.5,1.5,-9.2),(-.2,.25,-.7)); cam.lens=42
Q=[('charge','Charge')]*4+[('guard','On guard'),('thrust','Thrust'),('thrust','Thrust'),('parry','Parry'),('thrust','Thrust'),('butt','Musket butt'),('guard','On guard'),('hit','Hit'),('guard','On guard')]
F=[]; 
for c,l in Q:
    E=fight.CL[c][-1][0]; N=round(E*20); F+=[(c,i/20*E/(N/20),l) for i in range(N)]
if k==0: open('/tmp/anim/lab.txt','w').write('\n'.join(x[2] for x in F))
for i in range(k,len(F),n):
    fight.use(F[i][0]); pose(F[i][1]); shot('/tmp/anim/e/%04d.jpg'%i,'clip',460,520,6)
