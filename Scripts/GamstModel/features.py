# Blender headless: body features of a T-posed Tripo person in the cast frame
# (x ahead, y up, z his right), height 1. Usage: -- in.glb out.npy
import bpy, sys, numpy as np, json
argv = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=argv[0])
obj = [o for o in bpy.context.scene.objects if o.type == 'MESH'][0]
P = np.array([v.co for v in obj.data.vertices])
M = np.array(obj.matrix_world)
P = (M[:3, :3] @ P.T).T + M[:3, 3]
R = np.array([[0, -1, 0], [1, 0, 0], [0, 0, 1]], float)   # +90 about Blender Z: glTF front -> +X
B = P @ R.T
G = np.stack([B[:, 0], B[:, 2], -B[:, 1]], axis=1)
G[:, 1] -= G[:, 1].min(); G /= G[:, 1].max()
np.save(argv[1], G)
x, y, z = G.T
f = {}
# arm tip (finger tips) on each side
f["tipR"] = float(z.max()); f["tipL"] = float(-z.min())
# arm centre line: per |z| band beyond 0.2, y centre of the band
def band(sel_side):
    rows = []
    for z0 in np.arange(0.20, 0.50, 0.01):
        s = (sel_side * z >= z0) & (sel_side * z < z0 + 0.01) & (y > 0.55)
        if s.sum() < 10: continue
        rows.append((z0 + 0.005, float(y[s].min()), float(y[s].max()), float(np.median(x[s])), float(x[s].max() - x[s].min())))
    return rows
for name, sg in (("R", 1), ("L", -1)):
    rows = band(sg)
    th = [(r[0], r[2] - r[1]) for r in rows]
    # wrist: thinnest vertical extent between 0.30 and 0.42
    cand = [t for t in th if 0.30 <= t[0] <= 0.43]
    wz, wt = min(cand, key=lambda t: t[1])
    f["wrist" + name] = wz; f["wristThick" + name] = wt
    f["armY" + name] = float(np.median([(r[1] + r[2]) / 2 for r in rows if 0.2 <= r[0] <= 0.33]))
    f["armThick" + name] = float(np.median([r[2] - r[1] for r in rows if 0.2 <= r[0] <= 0.26]))
# torso half width at chest (y 0.6) and the armpit: lowest y where the arm band connects to the torso
for yy in (0.45, 0.55, 0.62, 0.68):
    s = (y >= yy) & (y < yy + 0.01) & (np.abs(z) < 0.25)
    f[f"halfwidth@{yy}"] = float(np.percentile(np.abs(z[s]), 99))
    f[f"depth@{yy}"] = float(x[s].max() - x[s].min())
# crotch: highest y where the legs are two separate runs at the centre (z ~ 0)
crotch = 0
for yy in np.arange(0.20, 0.55, 0.005):
    s = (y >= yy) & (y < yy + 0.005) & (np.abs(z) < 0.03)
    if s.sum() == 0: crotch = yy
f["crotch"] = float(crotch)
# neck: narrowest |z| extent between 0.74 and 0.86
best = (9, 0)
for yy in np.arange(0.74, 0.88, 0.005):
    s = (y >= yy) & (y < yy + 0.005) & (np.abs(z) < 0.15)
    if s.sum() < 10: continue
    w = np.percentile(np.abs(z[s]), 98)
    if w < best[0]: best = (w, yy)
f["neckY"] = float(best[1]); f["neckHalf"] = float(best[0])
# shoulder top: highest y of points at |z| in 0.12..0.16
s = (np.abs(z) > 0.12) & (np.abs(z) < 0.16)
f["shoulderTop"] = float(y[s].max())
# knee: narrowest leg between 0.15 and 0.30 ; ankle: narrowest between 0.04 and 0.12
def legw(y0, y1):
    best = (9, 0)
    for yy in np.arange(y0, y1, 0.005):
        s = (y >= yy) & (y < yy + 0.005) & (z > 0.01) & (z < 0.2)
        if s.sum() < 10: continue
        w = x[s].max() - x[s].min()
        if w < best[0]: best = (w, yy)
    return best
f["ankleY"] = legw(0.04, 0.12)[1]; f["kneeNarrowY"] = legw(0.15, 0.30)[1]
s = (y < 0.05) & (z > 0)
f["toeX"] = float(x[s].max()); f["heelX"] = float(x[s].min()); f["footZ"] = float(np.median(z[s]))
s = (y > 0.25) & (y < 0.3) & (z > 0.01)
f["legZ"] = float((z[s].min() + z[s].max()) / 2)
s = (y > 0.9)
f["headFront"] = float(x[s].max()); f["headBack"] = float(x[s].min())
print("FEATURES", json.dumps({k: round(v, 4) for k, v in f.items()}))
