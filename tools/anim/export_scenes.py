"""Exports the paired scenes (scenes.py) to src/client/Render/Anim/SceneKeys1.luau, 2, ... (a script holds
200,000 characters) and their marks and timing to SceneList.luau. One clip a role: <scene>_<role>.
    python tools/anim/export_scenes.py"""
import os,sys; HERE=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,HERE)
import numpy as np, scenes
from export_fight import ORDER,mot,quat,qR,transforms,fmt
from rig import *
import drill
OUT=os.path.join(HERE,'..','..','src','client','Render','Anim'); FPS=20; LIMIT=190000
HEAD=['--!strict','-- Paired melee scenes made in Python (tools/anim/scenes.py, export_scenes.py). Frames as in FightKeys.','local D: any = {}','D.clips = {}']
def clip(n,r):
    E=(scenes.SC[n][r] if r else scenes.IDLE[n])[-1][0]; k=round(E*FPS); rows=[]; prev={}; err=0
    for i in range(k+1):
        W,_=scenes.frame(n,r,i*E/k); tr=transforms(W); row=[]; V={'HumanoidRootPart':T()}
        for j in ORDER:
            q=quat(tr[j].R)
            if j in prev and q@prev[j]<0: q=-q
            prev[j]=q; row.append((tr[j].p,q)); a,b,c0,c1=mot(j); V[b]=V[a]*c0*T(qR(q),tr[j].p)*c1.inv(); err=max(err,np.abs(V[b].p-W[b].p).max())
        rows.append('{j={'+','.join('{'+','.join(fmt(v) for v in (*p,*q))+'}' for p,q in row)+'},rod=false,cart=false},')
    assert err<1e-6,(n,r,err)
    return '\n'.join(['D.clips.%s = { fps = %d, seconds = %.2f, frames = {'%(n+('_'+r if r else ''),FPS,E)]+rows+['} }'])
if __name__=='__main__':
    files=[[clip(n,'') for n in scenes.IDLE]]
    for n,s in scenes.SC.items():
        for r in 'abcd':
            if r in s:
                c=clip(n,r)
                if sum(map(len,files[-1]))+len(c)>LIMIT: files.append([])
                files[-1].append(c)
    for i,f in enumerate(files): open(os.path.join(OUT,'SceneKeys%d.luau'%(i+1)),'w').write('\n'.join(HEAD+f+['return D'])+'\n')
    L=['--!strict','-- Made by tools/anim/export_scenes.py: what each paired scene is (times in seconds).','local SceneList = {}','',
       'export type Scene = { seconds: number, foes: number, contacts: { number }, kill: number?, down: number?, from: number }','',
       'SceneList.D = %s -- studs between the lone man and each man on him'%fmt(scenes.D),'SceneList.SIDE = %d -- degrees round him the second (his left) and the third (his right) stand'%scenes.SIDE,'SceneList.SCENES = {']
    for n,s in scenes.SC.items():
        L.append('\t%s = { seconds = %s, foes = %d, contacts = { %s }, kill = %s, down = %s, from = %s },'%(n,fmt(s['seconds']),sum(r in s for r in 'abc'),', '.join(fmt(c) for c in s['contacts']),fmt(s['kill']) if 'kill' in s else 'nil',fmt(s['down']) if 'down' in s else 'nil',fmt(s.get('from',0))))
    L+=['} :: { [string]: Scene }','','return SceneList']; open(os.path.join(OUT,'SceneList.luau'),'w').write('\n'.join(L)+'\n')
    print([sum(map(len,f)) for f in files])
