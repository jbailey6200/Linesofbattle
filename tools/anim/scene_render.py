"""Pictures of the paired scenes (scenes.py) on the game's own uniforms and weapons (tools/uniforms, tools/arms).
    python scene_render.py <out prefix> <view> <W> <H> <samples> <scene:t> ...
A scene's men carry the bayonet where the scene has that version of the role; `scene/sbs:t` names the weapon of a, b.. d
in turn (s sword, b bayonet). Cavalry's scenes (cav_scenes.py): the rider first, s sabre or l lance, then the man on
foot or the other rider: `pass_kill/lb:t`; their horses are plain rounded stand-ins (horse.py). Needs bpy. One JPEG a job, in order. Views: side, front34, back34, or ex,ey,ez,ax,ay,az,lens."""
import os, sys, tempfile, numpy as np, bpy
from pathlib import Path
from mathutils import Matrix
HERE=Path(__file__).resolve().parent; TOOLS=HERE.parent; sys.path.insert(0,str(HERE))
import scenes, cav_scenes as cav, horse
from rig import *
out,view,W0,H0,SMP=sys.argv[1],sys.argv[2],int(sys.argv[3]),int(sys.argv[4]),int(sys.argv[5]); JOBS=[(a.split(':')[0],float(a.split(':')[1])) for a in sys.argv[6:]]
def cast(job):
    n,_,mask=job.partition('/')
    if n in cav.SC: b=['q','r'] if 'q_s' in cav.SC[n] else ['r','d']; mask=(mask+'ss')[:2]; b.sort(key='rqd'.index); return n,{x:(x if x+m=='db' else x+'_'+m) for x,m in zip(b,mask)}
    S=scenes.SC[n]; there=[r for r in 'abcd' if r in S or r+'_s' in S]
    return n,{r:(r+'_s' if (r+'_s' in S and (r not in S or mask[i:i+1]=='s')) else r) for i,r in enumerate(there)}
C=np.array([[1,0,0],[0,0,-1],[0,1,0]],float)   # roblox -> blender
bpy.ops.wm.read_factory_settings(use_empty=True); sc=bpy.context.scene
objs={k:[] for k in 'abcdrq'}
def put(o,co):
    for v,q in zip(o.data.vertices,co): v.co=q
def weapon(role,n,at=None,part='Musket',kit='b',place=None):
    before=set(bpy.data.objects); bpy.ops.import_scene.fbx(filepath=str(TOOLS/'arms'/'game'/f'{n}.fbx')); o=[o for o in bpy.data.objects if o not in before and o.type=='MESH'][0]
    w=np.array(o.matrix_world); P=np.array([w[:3,:3]@np.array(v.co)+w[:3,3] for v in o.data.vertices]); Q=np.stack([-P[:,0],P[:,2],P[:,1]],1); tip=Q[:,2].min(); L=Q[:,2].max()-tip
    if at==0 or n[:3]=='eq_': size,shift=1.05,np.zeros(3)
    elif at is None: size=1.05*min(1.2,max(.88,(5.6/L)**.35)); shift=np.zeros(3)
    else: size,tip0=at; shift=np.array([0,.125,tip0+.18])
    V_=(Q+shift-np.array([0,.125,0]))*size+np.array([-.3234+.023,.1384-.137,1.4963])*MS
    if place is not None: V_=((Q+shift)*size)@place.R.T+place.p          # its own grip at `place` on the part (ArmsKit)
    elif at==0: V_=Q*1.05
    put(o,V_); o.data.flip_normals(); o.data.update(); o.rotation_mode='QUATERNION'
    img=bpy.data.images.load(str(TOOLS/'arms'/'game'/'fin_plain.png'),check_existing=True); nt=o.data.materials[0].node_tree; t=nt.nodes.new('ShaderNodeTexImage'); t.image=img
    b=[x for x in nt.nodes if x.type=='BSDF_PRINCIPLED'][0]; nt.links.new(t.outputs[0],b.inputs['Base Color']); objs[role].append((o,part,kit)); return size,tip
R=TOOLS/'uniforms'; keep=sys.argv; sys.argv=['x',str(R/'out'),str(R/'game'),tempfile.gettempdir(),'none']; ns={'__name__':'u'}
exec((R/'render_variants.py').read_text().split('OUT.mkdir(parents')[0].replace('Path(__file__)','Path("%s")'%(R/'render_variants.py')),ns); sys.argv=keep
tempfile.tempdir=tempfile.mkdtemp()
GR=(40,74,46); IV=(220,214,196); BK=(34,34,37); W_=(236,234,226); RD=(176,34,38); BL=(44,60,122); GO=(222,182,52)
MEN={'a':('line-infantry','shako-flared','cross-belts knapsack',(RD,GR,IV,BK,W_,GR),dict(cord=W_,plume=GR,felt=BK,strap=W_)),
     'd':('closed-double','shako-scooped','cross-belts knapsack',(BL,RD,W_,BK,W_,RD),dict(cord=RD,plume=RD,felt=BK,strap=W_))}
MEN['b']=MEN['c']=MEN['a']; CAST=[cast(n) for n,_ in JOBS]; MEN['r']=('closed-double','dragoon-helmet','cross-belts',(BL,RD,IV,BK,GO,RD),dict(cord=GO,plume=RD,felt=BK,strap=W_)); MEN['q']=('closed-double','dragoon-helmet','cross-belts',(GR,RD,IV,BK,GO,RD),dict(cord=GO,plume=W_,felt=BK,strap=W_))
if any(n in cav.SC for n,_ in CAST): MEN['d']=MEN['a']
USED=sorted({r for _,k in CAST for r in k}); ARMED={(r,'l' if q.endswith('_l') else 's' if q.endswith('_s') else 'b') for _,k in CAST for r,q in k.items()}
def mat(n,c):
    m=bpy.data.materials.new(n); m.use_nodes=True; m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(*c,1); m.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value=.9; return m
def horse_of(role):
    """rounded shapes on the horse's own joints, a saddle and its cloth"""
    coat=dict(r=(.15,.06,.026),q=(.055,.028,.017))[role]
    def shape(part,A,B,c,world=False):
        import bmesh
        b=bmesh.new()
        for p,rad in(A,B):
            q=bmesh.ops.create_uvsphere(b,u_segments=20,v_segments=12,radius=1)['verts']
            for v in q: v.co=C@(np.array(p)+np.array(rad)*np.array(tuple(v.co)))
        h=bmesh.ops.convex_hull(b,input=b.verts[:]); bmesh.ops.delete(b,geom=list({x for x in h['geom_interior']+h['geom_unused'] if isinstance(x,bmesh.types.BMVert)}),context='VERTS')
        me=bpy.data.meshes.new(part); b.to_mesh(me); b.free(); o=bpy.data.objects.new(part,me); sc.collection.objects.link(o)
        R0=horse.REST[part].inv(); put(o,[R0.pt((C.T@np.array(tuple(v.co)))*(1 if world else horse.K)) for v in me.vertices]); me.polygons.foreach_set('use_smooth',[True]*len(me.polygons)); me.materials.append(mat('h',c)); o.rotation_mode='QUATERNION'; objs[role].append((o,'Horse/'+part,''))
    for part,p0,r0,p1,r1,c in horse.SHAPES: shape(part,(p0,r0),(p1,r1),coat if c==horse.BAY else c)
    y=5.42; cl=tuple((np.array(MEN[role][3][0])/255)**2.2)
    shape('Torso',((0,y-.62,-.35),(1.02,.75,.25)),((0,y-.62,1.05),(1.02,.75,.25)),cl,True); shape('Torso',((0,y+.12,-.2),(.45,.22,.2)),((0,y+.16,.95),(.5,.26,.2)),(.045,.022,.012),True)
for role,(coat,hat,ex,look_,dye) in MEN.items():
    if role not in USED: continue
    before=set(bpy.data.objects); ns['soldier'](sc,'spot',0,coat+'-no-belts',hat,ex,ns['SKINS']['abdcrq'.index(role)%len(ns['SKINS'])],look_,0,0,dye); bpy.context.view_layer.update(); REST=ns['rs'].REST
    for o in [o for o in bpy.data.objects if o not in before and o.type=='MESH']:
        base=o.name.split('.')[0]; part=next((p for p in sorted(REST,key=len,reverse=True) if base.endswith(p)),None); w=o.matrix_world.copy(); vs=[w@v.co for v in o.data.vertices]
        if part is None: part='Head' if sum(v.z for v in vs)/len(vs)>1.0 else 'UpperTorso'
        c=np.array(REST[part][0],float); o.parent=None; put(o,[(-q.x-c[0],q.z-c[1],q.y-c[2]) for q in vs]); o.data.update(); o.rotation_mode='QUATERNION'; objs[role].append((o,part,''))
    if (role,'b') in ARMED: weapon(role,'side_bayonet',weapon(role,'wpn_musket_line'))
    if role in 'rq':
        horse_of(role)
        for kit,n in(('s','side_sabre'),('l','lance_british')):
            if (role,kit) in ARMED: weapon(role,n,0,'Musket',kit)
    elif (role,'s') in ARMED:                               # the sabre in his fist, its scabbard, the musket slung (ArmsKit's places)
        weapon(role,'side_briquet',0,'Musket','s'); bk=nrm([.04,.6,-.8]); up=np.array([0,.8,.6]); up=nrm(up-bk*(up@bk))
        weapon(role,'eq_briquet_scabbard',None,'LowerTorso','s',T(np.stack([np.cross(up,bk),up,bk],1),(-1.22,.3,-.62)))
        sl=T(np.stack([nrm([.78,-.62,0]),[0,0,1],nrm([-.62,-.78,0])],1),(-.9,-.65,1.29)); weapon(role,'side_bayonet',weapon(role,'wpn_musket_line',None,'UpperTorso','s',sl),'UpperTorso','s',sl)
bpy.ops.mesh.primitive_plane_add(size=300,location=(0,0,-3)); bpy.context.object.data.materials.append(mat('grass',(.09,.17,.05)))
w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True; w.node_tree.nodes['Background'].inputs[0].default_value=(.45,.58,.75,1); w.node_tree.nodes['Background'].inputs[1].default_value=.9
l=bpy.data.lights.new('s','SUN'); l.energy=4.2; l.angle=.05; lo=bpy.data.objects.new('s',l); lo.rotation_euler=(.75,-.5,-.25); sc.collection.objects.link(lo)
cam=bpy.data.cameras.new('c'); co=bpy.data.objects.new('c',cam); sc.collection.objects.link(co); sc.camera=co
VIEWS={'pass':(-10.5,3.2,-12.5,1.2,1.6,-1.5,30),'passR':(15,3.5,-9,1.5,1.4,-1,32),'side':(13.5,2.2,-5.6,0,-.2,-3.7,38),'front34':(9.5,3.4,-12.5,0,-.5,-3.3,36),'back34':(10.5,3.0,4.2,0,-.4,-3.4,36)}
V=VIEWS.get(view) or tuple(map(float,view.split(',')))
def look(eye,to):
    e=C@np.array(eye,float); a=C@np.array(to,float); f=nrm(a-e); r=nrm(np.cross(f,[0,0,1])); u=np.cross(r,f); M=np.eye(4); M[:3,:3]=np.stack([r,u,-f],1); M[:3,3]=e; co.matrix_world=Matrix(M.tolist())
look(V[:3],V[3:6]); cam.lens=V[6]
r=sc.render; r.engine='CYCLES'; sc.cycles.device='CPU'; sc.cycles.samples=SMP; sc.cycles.use_denoising=True; sc.cycles.max_bounces=3; sc.view_settings.view_transform='Standard'
r.threads_mode='FIXED'; r.threads=1; r.use_persistent_data=True; r.resolution_x=W0; r.resolution_y=H0; r.image_settings.file_format='JPEG'; r.image_settings.quality=92
for i,(n,t) in enumerate(JOBS):
    n,men=CAST[i]
    for role in USED:
        q_=men.get(role,''); kit='l' if q_.endswith('_l') else 's' if q_.endswith('_s') else 'b'
        P=None if role not in men else cav.world(n,q_,t) if n in cav.SC else scenes.world(role,scenes.frame(n,q_,t)[0])
        for o,part,k in objs[role]:
            o.hide_render=P is None or k not in ('',kit)
            if P: q=P[part]; M=np.eye(4); M[:3,:3]=C@q.R; M[:3,3]=C@q.p; o.matrix_world=Matrix(M.tolist())
    r.filepath=f'{out}{i}.jpg'; bpy.ops.render.render(write_still=True)
