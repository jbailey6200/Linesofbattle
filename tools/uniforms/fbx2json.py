import bpy, json, sys
argv = sys.argv[sys.argv.index("--")+1:]
src, dst = argv
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=src)
out = {}
dg = bpy.context.evaluated_depsgraph_get()
for ob in bpy.context.scene.objects:
    if ob.type != 'MESH': continue
    me = ob.evaluated_get(dg).to_mesh()
    me.calc_loop_triangles()
    mw = ob.matrix_world
    uvl = me.uv_layers.active.data if me.uv_layers.active else None
    verts, uvs, tris = [], [], []
    for t in me.loop_triangles:
        idx = []
        for li in t.loops:
            v = mw @ me.vertices[me.loops[li].vertex_index].co
            verts.append([round(v.x,5), round(v.y,5), round(v.z,5)])
            uv = uvl[li].uv if uvl else (0,0)
            uvs.append([round(uv[0],5), round(uv[1],5)])
            idx.append(len(verts)-1)
        tris.append(idx)
    out[ob.name] = {"v": verts, "uv": uvs, "t": tris}
json.dump(out, open(dst, "w"))
print("OBJECTS", {k: len(v["t"]) for k, v in out.items()})
