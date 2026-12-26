# Look at a Tripo model turned into the app's axes, its joints marked.
#   python3 -I look.py tools_dir model.glb out.png hipA,hipB shoulderA,shoulderB [joint,joint...]
import sys
sys.path.insert(0, sys.argv[1])
import numpy as np
import gl, splat

j, binb = gl.load(sys.argv[2])
prim = j['meshes'][0]['primitives'][0]; A = prim['attributes']
P = gl.acc(j, binb, A['POSITION']); N = gl.acc(j, binb, A['NORMAL']); T = gl.acc(j, binb, A['TEXCOORD_0'])
skin = j['skins'][0]
names = [j['nodes'][n].get('name', '').replace('tripo::', '') for n in skin['joints']]
IBM = gl.acc(j, binb, skin['inverseBindMatrices']).reshape(-1, 4, 4).transpose(0, 2, 1)
jp = np.linalg.inv(IBM)[:, :3, 3]
def at(n): return jp[names.index(n)]
hips = [at(n) for n in sys.argv[4].split(',')]; shs = [at(n) for n in sys.argv[5].split(',')]
f = np.mean(shs, 0) - np.mean(hips, 0); f[1] = 0; f /= np.linalg.norm(f)
up = np.array([0, 1., 0]); side = np.cross(f, up)
R = np.stack([f, up, side])
P = P @ R.T; N = N @ R.T; jp = jp @ R.T
mat = j['materials'][0]['pbrMetallicRoughness']['baseColorTexture']['index']
data, mime = gl.image_bytes(j, binb, j['textures'][mat]['source'])
img = splat.read_image(data, mime, 512)
I = gl.acc(j, binb, prim['indices']).reshape(-1)
Pd, Td, Nd = splat.densify(P, I, [T, N], 3)
C = splat.sample(img, Td)
marks = []
want = sys.argv[6].split(',') if len(sys.argv) > 6 else names
for k, n in enumerate(names):
    if n in want:
        marks.append((jp[k], splat.PALETTE[k % 16]))
        print('%-20s %s' % (n, np.round(jp[k], 3).tolist()))
splat.sheet(Pd, C, sys.argv[3], views=('side', 'front', 'top', 'far'), px=420, marks=marks, N=Nd)
