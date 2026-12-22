import bpy,sys,numpy as np,time
sys.path.insert(0,'/tmp/anim'); from rig import *; import drill
from mathutils import Matrix
C=np.array([[1,0,0],[0,0,-1],[0,1,0]],float)   # roblox -> blender
bpy.ops.wm.read_factory_settings(use_empty=True); sc=bpy.context.scene
mats={}
def mat(n,c,r=.75,m=0):
    if n in mats: return mats[n]
    x=bpy.data.materials.new(n); x.use_nodes=True; b=x.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value=(*c,1); b.inputs['Roughness'].default_value=r; b.inputs['Metallic'].default_value=m; x.diffuse_color=(*c,1); mats[n]=x; return x
SK=mat('skin',(.62,.38,.25)); RED=mat('red',(.22,.012,.02)); BLK=mat('blk',(.012,.013,.016)); WHT=mat('wht',(.62,.66,.72)); WOOD=mat('wood',(.09,.035,.018)); STEEL=mat('steel',(.42,.45,.5),.35,.7); GOLD=mat('gold',(.5,.28,.03),.5); GRY=mat('gry',(.12,.12,.14)); BRN=mat('brn',(.07,.04,.028)); GRN=mat('grn',(.01,.07,.03)); PAPER=mat('paper',(.8,.72,.5))
objs=[]   # (obj, partname, local CF, size)
def box(part,size,m,loc=(0,0,0),R=None,bev=.03,cyl=False):
    if cyl: bpy.ops.mesh.primitive_cylinder_add(radius=.5,depth=1,vertices=16)
    else: bpy.ops.mesh.primitive_cube_add(size=1)
    o=bpy.context.object; 
    S=np.diag(size)@C.T   # mesh coords in blender axes -> roblox local
    M=np.eye(4); M[:3,:3]=S; o.data.transform(Matrix(M.tolist())); o.data.materials.append(m)
    if np.linalg.det(M[:3,:3])<0: o.data.flip_normals()
    if bev: b=o.modifiers.new('b','BEVEL'); b.width=bev; b.segments=2
    o.rotation_mode='QUATERNION'; objs.append((o,part,T(R,loc))); return o
for s,n in((1,'Right'),(-1,'Left')):
    box(n+'UpperArm',(1.0,1.169,1.0),RED); box(n+'LowerArm',(1.0,.6,1.0),RED,(0,.226,0)); box(n+'LowerArm',(1.04,.42,1.04),BLK,(0,-.23,0)); box(n+'Hand',(.96,.3,.96),SK,bev=.06)
    box(n+'UpperArm',(1.06,.12,1.06),GRN,(0,.56,0))
    box(n+'UpperLeg',(1,1.0,1),WHT,(0,.1,0)); box(n+'UpperLeg',(1.02,.5,1.02),BLK,(0,-.36,0)); box(n+'LowerLeg',(1.04,1.193,1.04),BLK); box(n+'Foot',(1.06,.3,1.1),BLK,(0,0,-.03))
box('LowerTorso',(2,.42,1.02),WHT); box('UpperTorso',(2.0,1.6,1.0),RED); box('UpperTorso',(1.1,1.5,.05),BLK,(0,.05,-.5)); box('UpperTorso',(.9,.5,.06),WHT,(0,-.55,-.5))
for a in(1,-1): box('UpperTorso',(.26,2.05,.05),WHT,(0,-.02,-.55),rot(Z,42*a),bev=0)
box('UpperTorso',(1.6,1.5,.65),BRN,(0,.05,.85)); box('UpperTorso',(.6,2.0,.6),GRY,(0,1.02,.82),rot(Z,90),cyl=True,bev=0); box('UpperTorso',(.95,.6,.35),BLK,(1.0,-.92,.55),rot(Y,90))
box('UpperTorso',(1.2,.3,1.1),BLK,(0,.85,0))
box('Head',(1.196,1.203,1.198),SK,bev=.12)
for a in(1,-1): box('Head',(.1,.26,.04),BLK,(.2*a,.1,-.6),bev=0)
box('Head',(.5,.1,.08),BRN,(0,-.2,-.61)); box('Head',(.34,.05,.04),BLK,(0,-.36,-.6),bev=0); box('Head',(1.23,.5,1.0),BRN,(0,.2,.13))
box('Head',(1.45,1.3,1.45),BLK,(0,1.05,.08),cyl=True,bev=0); box('Head',(1.52,.16,1.52),GOLD,(0,1.66,.08),cyl=True,bev=0); box('Head',(1.5,.12,1.5),GOLD,(0,.5,.08),cyl=True,bev=0); box('Head',(1.2,.06,.6),BLK,(0,.42,-.75))
box('Head',(.45,.9,.45),GOLD,(-.55,2.2,.15),cyl=True,bev=0); box('Head',(.4,.6,.4),GRN,(-.55,2.9,.15),cyl=True,bev=0)
# musket (axis at AX in the scaled root frame); butt at +z
def mz(a,b): return ((3.08*MS)-(a+b)/2)
def seg(a,b,w,h,m,dy=0,dx=0,**k): box('Musket',(w,h,(b-a)) if not k.get('cyl') else (w,(b-a),h),m,(AX[0]+dx,AX[1]+dy,mz(a,b)),k.pop('R',None) if not k.get('cyl') else rot(X,90),**{q:v for q,v in k.items() if q!='R'})
seg(0,.95,.17,.42,WOOD,-.1); seg(.8,1.75,.16,.24,WOOD,-.03); seg(1.7,4.6,.15,.17,WOOD,-.03); seg(1.55,FULLL:=drill.FULL,.13,.13,STEEL,.09,cyl=True,bev=0)
seg(1.5,1.95,.05,.16,STEEL,.03,.1); seg(1.5,1.62,.05,.22,STEEL,.2,.12); seg(drill.FULL-.15,drill.FULL+1.2,.05,.09,STEEL,.09,.10,bev=0); seg(drill.FULL-.3,drill.FULL-.05,.17,.17,STEEL,.09); 
rodo=box('Rod',(.07,drill.ROD_L,.07),STEEL,cyl=True,bev=0); cart=box('Cart',(.13,.42,.13),PAPER,cyl=True,bev=0)
bpy.ops.mesh.primitive_plane_add(size=60,location=(0,0,-3)); bpy.context.object.data.materials.append(mat('grass',(.06,.12,.03)))
w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True; w.node_tree.nodes['Background'].inputs[0].default_value=(.45,.58,.75,1); w.node_tree.nodes['Background'].inputs[1].default_value=.9
l=bpy.data.lights.new('s','SUN'); l.energy=4.2; l.angle=.05; lo=bpy.data.objects.new('s',l); lo.rotation_euler=(.8,-.35,-.25); sc.collection.objects.link(lo)
cam=bpy.data.cameras.new('c'); co=bpy.data.objects.new('c',cam); sc.collection.objects.link(co); sc.camera=co; cam.lens=50
def look(eye,at):
    e=C@np.array(eye,float); a=C@np.array(at,float); f=nrm(a-e); r=nrm(np.cross(f,[0,0,1])); u=np.cross(r,f)
    M=np.eye(4); M[:3,:3]=np.stack([r,u,-f],1); M[:3,3]=e; co.matrix_world=Matrix(M.tolist())
def pose(t):
    W,p,r,c=drill.frame(t); W['Rod']=None; W['Cart']=None
    if r: 
        h,ax=r[1],r[2]; x=nrm(np.cross(ax,[.3,0,1])); R=np.stack([x,ax,np.cross(x,ax)],1); W['Rod']=T(R,h-ax*(drill.ROD_L/2-.12))
    if c is not None:
        W['Cart']=T(W['RightHand'].R@rot(X,90),W['RightHand'].pt((0,-.1,-.55)))
    for o,part,L in objs:
        w=W.get(part); o.hide_render=w is None
        if w is None: continue
        m=w*L; M=np.eye(4); M[:3,:3]=C@m.R@C.T@C  # mesh is in roblox-local axes
        M[:3,:3]=C@m.R; M[:3,3]=C@m.p; o.matrix_world=Matrix(M.tolist())
    return W
sc.render.engine='CYCLES'; sc.cycles.device='CPU'; sc.cycles.samples=12; sc.cycles.use_denoising=True; sc.cycles.max_bounces=3; sc.view_settings.view_transform='Standard'
VIEWS={'front':((-3.4,1.4,-9.8),(-.1,.55,-.3)),'right':((10,1.2,-2.5),(0,.55,-.4)),'left':((-9,1.2,-5),(0,.55,-.4))}
def shot(path,view,W=480,H=560,samples=12):
    sc.render.resolution_x=W; sc.render.resolution_y=H; sc.cycles.samples=samples; look(*VIEWS[view]); sc.render.filepath=path; sc.render.image_settings.file_format='JPEG' ; bpy.ops.render.render(write_still=True)
