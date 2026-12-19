# Texel layout of the Tripo soccer body: for every texel of the model's own
# texture, what it is (skin, shirt, sleeve, collar, cuff, shorts, sock, kept)
# and where it sits on the body in the coordinates the code kit pages use.
# Usage: python3.13 -I layout.py rigged-plain.glb outdir
import sys, json, struct, zlib
sys.path.insert(0, __import__('os').path.dirname(__file__))
import gl, numpy as np

src, out = sys.argv[1], sys.argv[2]
j, b = gl.load(src)
pr = j['meshes'][0]['primitives'][0]
P = gl.acc(j, b, pr['attributes']['POSITION'])
UVs = gl.acc(j, b, pr['attributes']['TEXCOORD_0'])
JO = gl.acc(j, b, pr['attributes']['JOINTS_0']).astype(int)
WT = gl.acc(j, b, pr['attributes']['WEIGHTS_0'])
IX = gl.acc(j, b, pr['indices']).astype(int).reshape(-1, 3)
sk = j['skins'][0]
inv = gl.acc(j, b, sk['inverseBindMatrices']).reshape(-1, 4, 4)
names = [j['nodes'][n].get('name', '').replace('mixamorig:', '') for n in sk['joints']]
jpos = np.array([np.linalg.inv(m.T)[:3, 3] for m in inv])
J = {n: jpos[k] for k, n in enumerate(names)}

def group(n):
    if n.startswith('Head') or n == 'Neck': return 'head'
    if n.startswith('Spine') or n == 'Hips' and False: return 'trunk'
    if n == 'Hips': return 'hips'
    for s in ('Left', 'Right'):
        if n.startswith(s):
            part = n[len(s):]
            side = 'n' if s == 'Right' else 'f'   # Tripo's right faces the viewer: our near side
            if part == 'Shoulder': return 'trunk'
            if part == 'Arm': return 'arm' + side
            if part == 'ForeArm': return 'fore' + side
            if part.startswith('Hand'): return 'hand' + side
            if part == 'UpLeg': return 'thigh' + side
            if part == 'Leg': return 'calf' + side
            if part.startswith('Foot') or part.startswith('Toe'): return 'foot' + side
    return 'trunk'
GROUPS = ['head', 'trunk', 'hips', 'armn', 'armf', 'foren', 'foref', 'handn', 'handf',
          'thighn', 'thighf', 'calfn', 'calff', 'footn', 'footf']
gidx = np.array([GROUPS.index(group(n)) for n in names])
# Each vertex's share in each group.
share = np.zeros((len(P), len(GROUPS)))
for k in range(4):
    np.add.at(share, (np.arange(len(P)), gidx[JO[:, k]]), WT[:, k])

# The texture at the layout's size.
data, mime = gl.image_bytes(j, b, 0)
open(out + '/texture-2048.jpg', 'wb').write(data)
N = int(sys.argv[3]) if len(sys.argv) > 3 else 1024
import subprocess
subprocess.run(['sips', '-z', str(N), str(N), out + '/texture-2048.jpg', '--out', out + f'/texture-{N}.png', '-s', 'format', 'png'], check=True, capture_output=True)

# Rasterise every triangle into texel space.
pos = np.full((N, N, 3), np.nan, np.float32)
grp = np.zeros((N, N, len(GROUPS)), np.float32)
nrm = np.zeros((N, N, 3), np.float32)
NO = gl.acc(j, b, pr['attributes']['NORMAL'])
T = UVs[IX] * N - 0.5            # texel centres at integers
for t in range(len(IX)):
    a, bb, c = T[t]
    x0, y0 = np.floor(np.minimum(np.minimum(a, bb), c)).astype(int)
    x1, y1 = np.ceil(np.maximum(np.maximum(a, bb), c)).astype(int)
    x0, y0 = max(x0, 0), max(y0, 0); x1, y1 = min(x1, N - 1), min(y1, N - 1)
    if x1 < x0 or y1 < y0: continue
    xs, ys = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
    d = (bb[1] - c[1]) * (a[0] - c[0]) + (c[0] - bb[0]) * (a[1] - c[1])
    if abs(d) < 1e-12: continue
    l0 = ((bb[1] - c[1]) * (xs - c[0]) + (c[0] - bb[0]) * (ys - c[1])) / d
    l1 = ((c[1] - a[1]) * (xs - c[0]) + (a[0] - c[0]) * (ys - c[1])) / d
    l2 = 1 - l0 - l1
    m = (l0 >= -0.02) & (l1 >= -0.02) & (l2 >= -0.02)
    if not m.any(): continue
    i0, i1, i2 = IX[t]
    L = np.stack([l0[m], l1[m], l2[m]], 1)
    pos[ys[m], xs[m]] = L @ P[[i0, i1, i2]]
    grp[ys[m], xs[m]] = L @ share[[i0, i1, i2]]
    nrm[ys[m], xs[m]] = L @ NO[[i0, i1, i2]]
np.savez_compressed(out + '/raster.npz', pos=pos, grp=grp, nrm=nrm, jnames=np.array(names), jpos=jpos)
print('covered', np.isfinite(pos[..., 0]).mean())
