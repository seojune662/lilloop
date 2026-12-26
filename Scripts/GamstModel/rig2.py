# Blender (background): put Gamst in the cast's frame (facing +x, one body
# height tall, his right at +z), give him a Mixamo-named skeleton placed on
# measured landmarks, weight it by bone heat, and export a skinned GLB.
# Usage: Blender -b --factory-startup --python rig.py -- in.glb out.glb report.json
import bpy, sys, math, json, mathutils
import numpy as np
argv = sys.argv[sys.argv.index("--") + 1:]
src, dst, report_path = argv[:3]
adjust = json.loads(argv[3]) if len(argv) > 3 else {}
ARM_DY = adjust.get("arm_dy", 0.0)      # arm height against the rider's 0.745
WRIST_DZ = adjust.get("wrist_dz", 0.0)  # thinnest wrist band against the rider's 0.385
NECK_DY = adjust.get("neck_dy", 0.0)    # narrowest neck against the rider's 0.825
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
obj = [o for o in bpy.context.scene.objects if o.type == 'MESH'][0]
for o in bpy.context.scene.objects: o.select_set(False)
bpy.context.view_layer.objects.active = obj
obj.select_set(True)
bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')
obj.rotation_mode = 'XYZ'
obj.rotation_euler = (0, 0, math.radians(90))   # glTF front (+z) -> Blender +X
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
zs = [v.co.z for v in obj.data.vertices]
low, top = min(zs), max(zs)
s = 1.0 / (top - low)
obj.location = (0, 0, -low * s); obj.scale = (s, s, s)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
# One surface: the file splits its points at every texture seam, and bone
# heat solved on separate pieces gives the two sides of a seam different
# weights, so the skin tears there as soon as it bends. Welded, the seams
# stay in the texture coordinates (they are per corner) and the export
# splits the points again with equal weights.
import bmesh
bm = bmesh.new(); bm.from_mesh(obj.data)
before = len(bm.verts)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
bm.to_mesh(obj.data); bm.free(); obj.data.update()
print("[rig] welded", before, "->", len(obj.data.vertices), "points", flush=True)

# Joints in the cast frame (x ahead, y up, z his right); left = mirrored z.
C = {
    "Hips": (-0.020, 0.395, 0), "Spine": (-0.030, 0.455, 0), "Spine1": (-0.030, 0.540, 0),
    "Spine2": (-0.030, 0.625, 0), "Neck": (-0.015, 0.795, 0), "Head": (-0.010, 0.840, 0),
    "HeadTop_End": (-0.010, 1.000, 0),
}
SIDE = {
    "Shoulder": (-0.016, 0.752, 0.045), "Arm": (-0.030, 0.745, 0.135), "ForeArm": (-0.025, 0.744, 0.262),
    "Hand": (-0.021, 0.745, 0.365),
    "HandThumb1": (-0.008, 0.765, 0.385), "HandThumb2": (0.000, 0.786, 0.405),
    "HandThumb3": (0.004, 0.801, 0.419), "HandThumb4": (0.006, 0.818, 0.429),
    "HandIndex1": (-0.008, 0.773, 0.448), "HandIndex2": (-0.008, 0.773, 0.468),
    "HandIndex3": (-0.008, 0.773, 0.481), "HandIndex4": (-0.008, 0.773, 0.492),
    "HandMiddle1": (-0.008, 0.756, 0.450), "HandMiddle2": (-0.008, 0.756, 0.472),
    "HandMiddle3": (-0.008, 0.756, 0.487), "HandMiddle4": (-0.008, 0.756, 0.4995),
    "HandRing1": (-0.008, 0.739, 0.448), "HandRing2": (-0.008, 0.739, 0.469),
    "HandRing3": (-0.008, 0.739, 0.483), "HandRing4": (-0.008, 0.739, 0.495),
    "HandPinky1": (-0.008, 0.722, 0.445), "HandPinky2": (-0.008, 0.722, 0.459),
    "HandPinky3": (-0.008, 0.722, 0.468), "HandPinky4": (-0.008, 0.722, 0.4755),
    "UpLeg": (-0.010, 0.375, 0.078), "Leg": (-0.030, 0.215, 0.088), "Foot": (-0.032, 0.072, 0.097),
    "ToeBase": (0.055, 0.020, 0.105), "Toe_End": (0.105, 0.020, 0.105),
}
# The outfit's own arm height, wrist and neck (features.py), the rest as the rider's.
for n in ("Neck", "Head", "HeadTop_End"):
    x0, y0, z0 = C[n]; C[n] = (x0, y0 + NECK_DY, z0)
for n in list(SIDE):
    x0, y0, z0 = SIDE[n]
    if n.startswith("Hand") or n in ("Shoulder", "Arm", "ForeArm"):
        y0 += ARM_DY
        if n.startswith("Hand"): z0 += WRIST_DZ
        elif n == "ForeArm": z0 += WRIST_DZ / 2
    SIDE[n] = (x0, y0, z0)
PARENT = {"Spine": "Hips", "Spine1": "Spine", "Spine2": "Spine1", "Neck": "Spine2", "Head": "Neck",
          "HeadTop_End": "Head"}
SIDE_PARENT = {"Shoulder": "Spine2", "Arm": "Shoulder", "ForeArm": "Arm", "Hand": "ForeArm",
               "UpLeg": "Hips", "Leg": "UpLeg", "Foot": "Leg", "ToeBase": "Foot", "Toe_End": "ToeBase"}
for f in ("Thumb", "Index", "Middle", "Ring", "Pinky"):
    SIDE_PARENT[f"Hand{f}1"] = "Hand"
    for k in (2, 3, 4): SIDE_PARENT[f"Hand{f}{k}"] = f"Hand{f}{k-1}"
joints, parent = {}, {}
for n, p in C.items():
    joints[n] = p; parent[n] = PARENT.get(n)
for side, sg in (("Right", 1), ("Left", -1)):
    for n, (x, y, z) in SIDE.items():
        joints[side + n] = (x, y, sg * z)
        par = SIDE_PARENT[n]
        parent[side + n] = par if par in C else side + par
def bl(p): return mathutils.Vector((p[0], -p[2], p[1]))   # cast -> Blender
CHILD = {"Hips": "Spine", "Spine2": "Neck", "Hand": "HandMiddle1", "Head": "HeadTop_End"}
leaf = {n for n in joints if n.endswith("_End") or n.endswith("4")}

arm_data = bpy.data.armatures.new("Armature")
arm = bpy.data.objects.new("Armature", arm_data)
bpy.context.scene.collection.objects.link(arm)
for o in bpy.context.scene.objects: o.select_set(False)
bpy.context.view_layer.objects.active = arm
arm.select_set(True)
bpy.ops.object.mode_set(mode='EDIT')
eb = {}
order = sorted(joints, key=lambda n: (0 if parent[n] is None else 1))
def depth(n): return 0 if parent[n] is None else 1 + depth(parent[n])
for n in sorted(joints, key=depth):
    b = arm_data.edit_bones.new("mixamorig:" + n)
    b.head = bl(joints[n])
    eb[n] = b
for n, b in eb.items():
    if parent[n]: b.parent = eb[parent[n]]
    kids = [k for k in joints if parent[k] == n]
    base = n.replace("Right", "").replace("Left", "")
    pick = None
    if base in CHILD:
        pick = (n.replace(base, "") + CHILD[base]) if n.replace(base, "") + CHILD[base] in joints else CHILD[base]
    elif len(kids) == 1: pick = kids[0]
    if pick and pick in joints:
        b.tail = bl(joints[pick])
    else:
        d = (b.head - eb[parent[n]].head) if parent[n] else mathutils.Vector((0, 0, 1))
        if n == "HeadTop_End": d = mathutils.Vector((0, 0, 1))
        b.tail = b.head + d.normalized() * 0.02
    if (b.tail - b.head).length < 1e-4: b.tail = b.head + mathutils.Vector((0, 0, 0.01))
    b.use_connect = False
    b.use_deform = n not in leaf
bpy.ops.object.mode_set(mode='OBJECT')

for o in bpy.context.scene.objects: o.select_set(False)
obj.select_set(True); arm.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.parent_set(type='ARMATURE_AUTO')

# Points bone heat left without a weight go wholly to the nearest bone.
me = obj.data
groups = {g.index: g.name for g in obj.vertex_groups}
deform = [n for n in joints if n not in leaf]
seg = []
for n in deform:
    b = arm_data.bones["mixamorig:" + n]
    seg.append((n, np.array(b.head_local), np.array(b.tail_local)))
empty = 0
for v in me.vertices:
    tot = sum(g.weight for g in v.groups)
    if tot > 1e-6: continue
    p = np.array(v.co); best, bd = None, 1e9
    for n, a, c in seg:
        d = c - a; t = max(0, min(1, np.dot(p - a, d) / max(1e-12, np.dot(d, d))))
        dist = np.linalg.norm(p - (a + d * t))
        if dist < bd: best, bd = n, dist
    obj.vertex_groups["mixamorig:" + best].add([v.index], 1.0, 'REPLACE')
    empty += 1
bpy.context.view_layer.objects.active = obj
for o in bpy.context.scene.objects: o.select_set(False)
obj.select_set(True)
bpy.ops.object.vertex_group_limit_total(group_select_mode='ALL', limit=4)
bpy.ops.object.vertex_group_normalize_all(group_select_mode='ALL', lock_active=False)

# Report: how many points each bone mostly holds.
held = {}
for v in me.vertices:
    if not v.groups: continue
    g = max(v.groups, key=lambda g: g.weight)
    held[obj.vertex_groups[g.group].name] = held.get(obj.vertex_groups[g.group].name, 0) + 1
rep = {"verts": len(me.vertices), "tris": sum(len(p.vertices) - 2 for p in me.polygons), "empty_fixed": empty,
       "held": dict(sorted(held.items(), key=lambda kv: -kv[1]))}
json.dump(rep, open(report_path, "w"), indent=1)
print("[rig]", json.dumps({k: rep[k] for k in ("verts", "tris", "empty_fixed")}), flush=True)
bpy.ops.export_scene.gltf(filepath=dst, export_format='GLB', use_selection=False, export_yup=True,
                          export_texcoords=True, export_normals=True, export_tangents=False,
                          export_materials='EXPORT', export_skins=True, export_animations=False,
                          export_morph=False, export_apply=False, export_image_format='AUTO')
bpy.ops.wm.save_as_mainfile(filepath=dst.replace('.glb', '.blend'))
print("[rig] exported", dst, flush=True)
