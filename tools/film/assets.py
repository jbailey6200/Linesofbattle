"""The game's own meshes for the film tool: each piece of tools/uniforms/game, tools/arms/game and tools/guns/game as
triangles in Roblox axes, filling a box one stud each way about its middle (as a MeshPart fills its Size), with the
pictures they wear. Needs bpy.
    python assets.py <out dir>"""
import sys, json, shutil
from pathlib import Path
import bpy, numpy as np
OUT=Path(sys.argv[1]); OUT.mkdir(parents=True,exist_ok=True); TOOLS=Path(__file__).resolve().parent.parent
index={}; blob=bytearray()
def take(path,group):
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.fbx(filepath=str(path))
    for o in [o for o in bpy.data.objects if o.type=='MESH']:
        me=o.data; me.calc_loop_triangles(); w=np.array(o.matrix_world); n=len(me.vertices)
        co=np.empty(n*3); me.vertices.foreach_get('co',co); P=co.reshape(-1,3)@w[:3,:3].T+w[:3,3]; P=np.stack([-P[:,0],P[:,2],P[:,1]],1)
        lo,hi=P.min(0),P.max(0); size=np.maximum(hi-lo,1e-6); P=(P-(lo+hi)/2)/size
        t=np.array([list(t.loops) for t in me.loop_triangles]).ravel(); vi=np.empty(len(me.loops),int); me.loops.foreach_get('vertex_index',vi)
        N=np.empty(len(me.loops)*3); me.corner_normals.foreach_get('vector',N); N=N.reshape(-1,3)@np.linalg.inv(w[:3,:3]); N=np.stack([-N[:,0],N[:,2],N[:,1]],1); N/=np.maximum(np.linalg.norm(N,axis=1),1e-9)[:,None]
        uv=np.zeros(len(me.loops)*2)
        if me.uv_layers: me.uv_layers[0].data.foreach_get('uv',uv)
        V=np.concatenate([P[vi],N,uv.reshape(-1,2)],1).astype('f4')[t]
        # (the axes above mirror nothing: x and the swap of y and z turn it over twice; the faces keep their winding)
        U,inv=np.unique(np.round(V,5),axis=0,return_inverse=True); inv=inv.ravel()
        a=U[inv[0::3],:3]*size; b=U[inv[1::3],:3]*size; c=U[inv[2::3],:3]*size
        flip=np.einsum('ij,ij->i',np.cross(b-a,c-a),U[inv[0::3],3:6]).sum()<0
        I=inv.reshape(-1,3); I=I[:,::-1] if flip else I
        name=f'{group}/{path.stem}/{o.name.split(".")[0]}'
        index[name]=dict(v=len(blob),n=len(U),i=len(blob)+U.astype("f4").nbytes,t=I.size,size=[round(float(x),4) for x in size],mid=[round(float(x),4) for x in (lo+hi)/2]); blob.extend(U.astype('f4').tobytes()); blob.extend(I.astype('u4').tobytes())
for p in sorted((TOOLS/'uniforms'/'game').glob('*/*.fbx')): take(p,'kit'); shutil.copy(p.with_suffix('.png'),OUT/f'kit_{p.stem}.png')
for p in sorted((TOOLS/'arms'/'game').glob('*.fbx')): take(p,'arms')
for p in sorted((TOOLS/'guns'/'game').glob('gun_*.fbx'))+sorted((TOOLS/'guns'/'game').glob('limber_*.fbx')): take(p,'guns')
for p in (TOOLS/'arms'/'game').glob('fin_*.png'): shutil.copy(p,OUT)
for p in (TOOLS/'guns'/'game').glob('*.png'): shutil.copy(p,OUT)
for p in (TOOLS/'uniforms'/'out').glob('*-no-belts.png'): shutil.copy(p,OUT)
(OUT/'meshes.bin').write_bytes(blob); (OUT/'meshes.json').write_text(json.dumps(index)); print(len(index),'pieces',len(blob)//1024,'KB')
