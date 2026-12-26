# Blender (background): a Tripo outfit as the cast reads it. Keeps only the
# UV map the colour texture is drawn with (exported as TEXCOORD_0), merges
# seam-split points, decimates to a triangle budget, smooth normals.
# Usage: Blender -b --factory-startup --python outfit_prep.py -- in.glb out.glb tris
import bpy, sys, time
argv = sys.argv[sys.argv.index("--") + 1:]
src, dst, target = argv[0], argv[1], int(argv[2])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src, merge_vertices=True)
meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
assert len(meshes) == 1, len(meshes)
obj = meshes[0]; me = obj.data
# Which UV map feeds the base colour image?
mat = obj.data.materials[0]; nt = mat.node_tree
bsdf = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
img_node = bsdf.inputs['Base Color'].links[0].from_node
while img_node.type != 'TEX_IMAGE':
    img_node = next(i.links[0].from_node for i in img_node.inputs if i.links)
used = None
vec = img_node.inputs['Vector']
if vec.links:
    n = vec.links[0].from_node
    while n.type != 'UVMAP' and any(i.links for i in n.inputs):
        n = next(i.links[0].from_node for i in n.inputs if i.links)
    if n.type == 'UVMAP': used = n.uv_map
names = [uv.name for uv in me.uv_layers]
if used is None: used = names[0]
print("[prep] uv layers", names, "colour uses", used, "image", img_node.image.name, img_node.image.size[:], flush=True)
for name in names:
    if name != used: me.uv_layers.remove(me.uv_layers[name])
me.uv_layers[used].name = "UVMap"
me.uv_layers.active = me.uv_layers["UVMap"]
if vec.links: nt.links.remove(vec.links[0])
# One closed surface first: the file splits its points along texture seams,
# and a collapse run on the split pieces opens cracks along every seam.
# The texture coordinates are per corner and survive the weld.
import bmesh
bm = bmesh.new(); bm.from_mesh(me)
before = len(bm.verts)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
bm.to_mesh(me); bm.free(); me.update()
print("[prep] welded", before, "->", len(me.vertices), "points", flush=True)
tris = sum(len(p.vertices) - 2 for p in me.polygons)
bpy.context.view_layer.objects.active = obj; obj.select_set(True)
mod = obj.modifiers.new("dec", 'DECIMATE'); mod.decimate_type = 'COLLAPSE'
mod.ratio = min(1.0, target / tris); mod.use_collapse_triangulate = True
bpy.ops.object.modifier_apply(modifier="dec")
me = obj.data
try:
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.customdata_custom_splitnormals_clear(); bpy.ops.object.mode_set(mode='OBJECT')
except Exception as e:
    bpy.ops.object.mode_set(mode='OBJECT'); print("[prep] no custom normals:", e, flush=True)
for p in me.polygons: p.use_smooth = True
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
print(f"[prep] {tris} -> {sum(len(p.vertices) - 2 for p in me.polygons)} tris, {len(me.vertices)} verts", flush=True)
bpy.ops.export_scene.gltf(filepath=dst, export_format='GLB', use_selection=False, export_normals=True,
                          export_texcoords=True, export_tangents=False, export_materials='EXPORT',
                          export_image_format='AUTO', export_apply=True, export_yup=True)
print("[prep] exported", dst, flush=True)
