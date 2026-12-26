# Blender (background): import a Tripo GLB, merge seam-split points, decimate
# to a triangle budget, smooth normals, export GLB with the original images.
import bpy, sys, time
argv = sys.argv[sys.argv.index("--") + 1:]
src, dst, target = argv[0], argv[1], int(argv[2])
bpy.ops.wm.read_factory_settings(use_empty=True)
t = time.time()
bpy.ops.import_scene.gltf(filepath=src, merge_vertices=True)
meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
assert len(meshes) == 1, len(meshes)
obj = meshes[0]
me = obj.data
tris = sum(len(p.vertices) - 2 for p in me.polygons)
print(f"[dec] imported {src}: verts {len(me.vertices)} faces {len(me.polygons)} tris {tris} in {time.time()-t:.1f}s", flush=True)
for img in bpy.data.images:
    print(f"[dec] image {img.name} {img.size[0]}x{img.size[1]}", flush=True)
bpy.context.view_layer.objects.active = obj
obj.select_set(True)
t = time.time()
mod = obj.modifiers.new("dec", 'DECIMATE')
mod.decimate_type = 'COLLAPSE'
mod.ratio = min(1.0, target / tris)
mod.use_collapse_triangulate = True
bpy.ops.object.modifier_apply(modifier="dec")
me = obj.data
print(f"[dec] decimated: verts {len(me.vertices)} faces {len(me.polygons)} in {time.time()-t:.1f}s", flush=True)
try:
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.customdata_custom_splitnormals_clear()
    bpy.ops.object.mode_set(mode='OBJECT')
except Exception as e:
    bpy.ops.object.mode_set(mode='OBJECT')
    print("[dec] no custom normals to clear:", e, flush=True)
for p in me.polygons:
    p.use_smooth = True
# The object's own transform (Tripo writes none) folded into the points.
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
t = time.time()
bpy.ops.export_scene.gltf(filepath=dst, export_format='GLB', use_selection=False, export_normals=True,
                          export_texcoords=True, export_tangents=False, export_materials='EXPORT',
                          export_image_format='AUTO', export_apply=True, export_yup=True)
print(f"[dec] exported {dst} in {time.time()-t:.1f}s", flush=True)
