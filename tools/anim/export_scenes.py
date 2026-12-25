"""Exports the paired scenes (scenes.py, sword_scenes.py, and cavalry's in cav_scenes.py) to src/client/Render/Anim/SceneKeys1.luau, 2, ... (a script holds
200,000 characters) and their marks and timing to SceneList.luau. One clip a role: <scene>_<role>, and
hand_<scene>_<role> for the man with a sword, ride_<scene>_<role> and lance_<scene>_<role> for a horseman. Each clip is one string (KeyClips.unpack): two letters a number,
far less memory on a phone than a table a joint a frame.
    python tools/anim/export_scenes.py"""
import os,sys; HERE=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,HERE)
import numpy as np, scenes, cav_scenes as cav
from export_fight import ORDER,mot,quat,qR,fmt
import export_ride
from rig import *
import drill
OUT=os.path.join(HERE,'..','..','src','client','Render','Anim'); FPS=20; LIMIT=190000
HEAD=['--!strict','-- Paired melee scenes made in Python (tools/anim/scenes.py, export_scenes.py). Frames as in FightKeys.','local D: any = {}','D.clips = {}']
B=91; SPAN=7.0            # a position is within SPAN studs of 0; a quaternion's number within 1
def pack(x,span):
    n=int(round((x/span+1)/2*(B*B-1))); assert 0<=n<B*B,x
    return ''.join(chr(c+36 if c+35>=92 else c+35) for c in divmod(n,B))      # '#' to '~' without the backslash
def unpack(a,span): n=[ord(c)-36 if ord(c)>92 else ord(c)-35 for c in a]; return ((n[0]*B+n[1])/(B*B-1)*2-1)*span
def falls(n,r):
    """When a horseman's feet leave the stirrups (None: never)."""
    s=cav.SC.get(n,{}); return s['kill']+.2 if s.get('dead')==r[:1] and r[0] in 'rq' and s['down']-s['kill']>.5 else None
def clip(n,r):
    ridden=n in cav.SC; horseman=ridden and r[0] in 'rq'; F=cav if ridden else scenes
    sword=n.startswith('hand_') or r.endswith('_s') or horseman; E=F.SC[n]['seconds'] if r else 2; k=round(E*FPS); out=[]; prev={}; err=0; mo=export_ride.mot if sword else mot
    name=n if not r else ('%s_%s_%s'%(('lance' if r[-1]=='l' else 'ride') if horseman else 'hand',n,r[0]) if sword else '%s_%s'%(n,r))
    for i in range(k+1):
        W,_=F.frame(n,r,i*E/k); V={'HumanoidRootPart':T()}
        for j in ORDER+['Sabre Grip'] if sword and 'Sabre Grip' not in ORDER else ORDER:
            if sword and j==ORDER[-1] and j!='Sabre Grip': continue
            a,b,c0,c1=mo(j); tr=c0.inv()*W[a].inv()*W[b]*c1; q=quat(tr.R)
            if j in prev and q@prev[j]<0: q=-q
            prev[j]=q; t=[pack(x,SPAN) for x in tr.p]+[pack(max(-1,min(1,x)),1) for x in q]; out+=t
            u=[unpack(x,SPAN) for x in t[:3]]; v=np.array([unpack(x,1) for x in t[3:]]); V[b]=V[a]*c0*T(qR(v/np.linalg.norm(v)),u)*c1.inv(); err=max(err,np.abs(V[b].p-W[b].p).max())
    assert err<.02,(name,err)
    off=falls(n,r) if r else None
    return 'D.clips.%s = { fps = %d, seconds = %.2f, %spacked = "%s" }'%(name,FPS,E,'falls = %.2f, '%off if off else '',''.join(out))
if __name__=='__main__':
    from multiprocessing import Pool
    todo=[(n,'') for n in scenes.IDLE]+[(n,r) for n,s in scenes.SC.items() for r in scenes.ROLES if r in s]
    todo+=[(n,r) for n,s in cav.SC.items() for r in('r_s','r_l','q_s','q_l','d','d_s') if r in s]; files=[[]]
    with Pool(4) as pool: made=pool.starmap(clip,todo,1)
    for c in made:
        if sum(map(len,files[-1]))+len(c)>LIMIT: files.append([])
        files[-1].append(c)
    for i,f in enumerate(files): open(os.path.join(OUT,'SceneKeys%d.luau'%(i+1)),'w').write('\n'.join(HEAD+f+['return D'])+'\n')
    L=['--!strict','-- Made by tools/anim/export_scenes.py: what each paired scene is (times in seconds).','local SceneList = {}','',
       'export type Scene = { seconds: number, foes: number, contacts: { number }, kill: number?, down: number?, from: number, arms: { [string]: string } }','',
       '-- arms: what the man in each role may carry, b a bayonet, s a sword (his clip is then hand_<scene>_<role>).',
       'SceneList.D = %s -- studs between the lone man and each man on him'%fmt(scenes.D),'SceneList.SIDE = %d -- degrees round him the second (his left) and the third (his right) stand'%scenes.SIDE,'SceneList.SCENES = {']
    for n,s in scenes.SC.items():
        L.append('\t%s = { seconds = %s, foes = %d, contacts = { %s }, kill = %s, down = %s, from = %s, arms = { %s } },'%(n,fmt(s['seconds']),sum(r in s or r+'_s' in s for r in 'abc'),', '.join(fmt(c) for c in s['contacts']),fmt(s['kill']) if 'kill' in s else 'nil',fmt(s['down']) if 'down' in s else 'nil',fmt(s.get('from',0)),', '.join('%s = "%s"'%(r,('b' if r in s else '')+('s' if r+'_s' in s else '')) for r in 'abcd' if r in s or r+'_s' in s)))
    L+=['} :: { [string]: Scene }','',"-- Cavalry's scenes (RideScenes): r a horseman, d the man on foot or q the other horseman; dead: which of them dies.",
        'export type Ride = { kind: string, seconds: number, contacts: { number }, kill: number?, down: number?, dead: string? }',
        'SceneList.PASS_SPEED = %s -- studs/s a horse goes by at'%fmt(cav.V),"SceneList.PASS_LANE = %s -- studs the man on foot stands to the right of the horse's line"%fmt(cav.LANE),
        'SceneList.PASS_REACH = %s -- studs he is ahead of the rider as the sabre meets him'%fmt(cav.REACH['s']),'SceneList.PASS_REACH_LANCE = %s'%fmt(cav.REACH['l']),
        'SceneList.HALT_AWAY = %s -- studs from a halted rider to the man on foot'%fmt(cav.AWAY),"SceneList.HALT_OFF = %s -- degrees to the right of the horse's head he stands"%fmt(cav.OFF),
        'SceneList.SIDE_BY_SIDE = %s -- studs between two riders halted right side to right side'%fmt(cav.SIDE),'SceneList.RIDES = {']
    for n,s in cav.SC.items(): L.append('\t%s = { kind = "%s", seconds = %s, contacts = { %s }, kill = %s, down = %s, dead = %s },'%(n,s['kind'],fmt(s['seconds']),', '.join(fmt(c) for c in s['contacts']),fmt(s['kill']) if 'kill' in s else 'nil',fmt(s['down']) if 'down' in s else 'nil','"%s"'%s['dead'] if 'dead' in s else 'nil'))
    L+=['} :: { [string]: Ride }','','return SceneList']; open(os.path.join(OUT,'SceneList.luau'),'w').write('\n'.join(L)+'\n')
    print([sum(map(len,f)) for f in files])
