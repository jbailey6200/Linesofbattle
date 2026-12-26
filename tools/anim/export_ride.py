"""Exports Motor6D.Transform keys (position + quaternion xyzw) for the soldier rig as a Luau module, and checks the round trip."""
import sys, os; HERE=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,HERE)
import numpy as np, drill, ride
from rig import *
ORDER=['Root','Waist','Neck','RightShoulder','RightElbow','RightWrist','LeftShoulder','LeftElbow','LeftWrist','RightHip','RightKnee','RightAnkle','LeftHip','LeftKnee','LeftAnkle','Sabre Grip']
def mot(n):
    if n=='Sabre Grip': return 'RightHand','Musket',T(),T()
    a,b,c0,c1=MOT[n]
    return a,b,c0,c1
def quat(R):
    w=np.sqrt(max(0,1+np.trace(R)))/2
    if w>1e-3: q=np.array([R[2,1]-R[1,2],R[0,2]-R[2,0],R[1,0]-R[0,1],0])/(4*w); q[3]=w; return q
    i=int(np.argmax(np.diag(R))); q=np.zeros(4); j,k=(i+1)%3,(i+2)%3; s=np.sqrt(max(1e-12,1+R[i,i]-R[j,j]-R[k,k]))*2; q[i]=s/4; q[j]=(R[j,i]+R[i,j])/s; q[k]=(R[k,i]+R[i,k])/s; q[3]=(R[k,j]-R[j,k])/s; return q
def qR(q):
    x,y,z,w=q; return np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])
def transforms(W): 
    out={}
    for n in ORDER:
        a,b,c0,c1=mot(n); out[n]=c0.inv()*W[a].inv()*W[b]*c1
    return out
def clip(t0,t1,fps):
    n=round((t1-t0)*fps); fr=[]; prev={}; err=0
    for i in range(n+1):
        W,p,rod,cart=ride.frame(t0+i/fps); tr=transforms(W); row=[]
        V={'HumanoidRootPart':T()}
        for j in ORDER:
            q=quat(tr[j].R)
            if j in prev and q@prev[j]<0: q=-q
            prev[j]=q; row.append((tr[j].p,q)); a,b,c0,c1=mot(j); V[b]=V[a]*c0*T(qR(q),tr[j].p)*c1.inv()
            err=max(err,np.abs(V[b].p-W[b].p).max(),np.abs(V[b].R-W[b].R).max())
        M=W['Musket']; r=None
        if rod:
            ax=rod[2]; c=rod[1]-ax*(drill.ROD_L/2-.12); r=(M.inv().pt(c), M.R.T@ax)
        fr.append((row,r,cart is not None))
    return fr,err
SLOW=('lance_sit','pistol_ready','ride_pistol_ready','pistol_reload')   # 10 frames a second are enough
CL={k:(0,v[-1][0],10 if k in SLOW else 20) for k,v in ride.CL.items()}
FILES={'RideKeys':lambda n:n.startswith('ride_') and 'pistol' not in n,'LanceKeys':lambda n:n.startswith('lance_'),'PistolKeys':lambda n:'pistol' in n,'HandKeys':lambda n:n.startswith('hand_') and not n.startswith('hand_off_')}   # a script holds 200,000 letters at most
f=lambda x:('%.3f'%x).rstrip('0').rstrip('.').replace('-0.','-.').replace('0.','.',1) if abs(x)<1 and abs(x)>=.0005 else (('%.3f'%x).rstrip('0').rstrip('.') if abs(x)>=.0005 else '0')
def fmt(x):
    s='%.3f'%x; s=s.rstrip('0').rstrip('.'); return '0' if s in('-0','') else s
if __name__=='__main__':
  for name,want in FILES.items():
    L=['--!strict','-- Keyframes with a one-handed weapon: riders with sabre, lance or pistol, pistols on foot, and the infantry sabre (the weapon on a Sabre Grip joint from RightHand, C0 = C1 = identity, blade along -Z) made in Blender/Python from docs/rig/soldier-rig.json (musket scaled 0.82).','-- Each frame: per joint in JOINTS order {x,y,z,qx,qy,qz,qw} = Motor6D.Transform. rod: ramrod centre and','-- axis in the Musket root space, or false. cart: paper cartridge shown in the right hand.','local D: any = {}','D.MUSKET_SCALE = %.2f'%MS,'D.ROD_LENGTH = %.3f'%drill.ROD_L,'D.JOINTS = { '+', '.join('"%s"'%j for j in ORDER)+' }','D.clips = {}']
    for n,(a,b,fps) in ((n,v) for n,v in CL.items() if want(n)):
        ride.cur[0]=n; fr,e=clip(a,b,fps); print(n,len(fr),'round trip error %.1e'%e)
        L.append('D.clips.%s = { fps = %d, seconds = %.2f, frames = {'%(n,fps,b-a))
        for row,r,c in fr:
            j=','.join('{'+','.join(fmt(v) for v in (*p,*q))+'}' for p,q in row)
            L.append('{j={%s},rod=%s,cart=%s},'%(j,'false' if r is None else '{'+','.join(fmt(v) for v in (*r[0],*r[1]))+'}','true' if c else 'false'))
        L.append('} }')
    L.append('return D'); open(os.path.join(HERE,name+'.luau'),'w').write('\n'.join(L)+'\n')
