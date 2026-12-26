# Print a rigged GLB's skeleton: each joint, its parent, its bind position,
# how many points it dominates and where they are. Usage:
#   python3 -I inspect.py tools_dir model.glb
import sys
sys.path.insert(0, sys.argv[1])
import numpy as np
import gl

j, binb = gl.load(sys.argv[2])
prim = j['meshes'][0]['primitives'][0]; A = prim['attributes']
P = gl.acc(j, binb, A['POSITION'])
J = gl.acc(j, binb, A['JOINTS_0']); W = gl.acc(j, binb, A['WEIGHTS_0'])
skin = j['skins'][0]; nodes = j['nodes']
names = [nodes[n].get('name', '') for n in skin['joints']]
IBM = gl.acc(j, binb, skin['inverseBindMatrices']).reshape(-1, 4, 4).transpose(0, 2, 1)
Bw = np.linalg.inv(IBM); jp = Bw[:, :3, 3]
parent = {}
for i, n in enumerate(nodes):
    for c in n.get('children', []): parent[c] = i
dom = J[np.arange(len(J)), W.argmax(1)]
print('verts', len(P), 'tris', gl.acc(j, binb, prim['indices']).size // 3)
print('bounds', np.round(P.min(0), 3), np.round(P.max(0), 3))
for k, n in enumerate(skin['joints']):
    p = parent.get(n); pn = nodes[p].get('name', '') if p is not None else '-'
    m = dom == k
    box = (np.round(P[m].min(0), 2).tolist(), np.round(P[m].max(0), 2).tolist()) if m.any() else ''
    print('%2d %-26s <- %-26s at %s  n=%5d %s' % (k, names[k], pn, np.round(jp[k], 3).tolist(), int(m.sum()), box))
for i, n in enumerate(nodes):
    if 'mesh' in n or 'skin' in n or n.get('children'):
        if any(key in n for key in ('translation', 'rotation', 'scale', 'matrix')):
            print('node', i, n.get('name'), {k: n[k] for k in ('translation', 'rotation', 'scale', 'matrix') if k in n})
mat = j['materials'][0]
print('material', {k: v for k, v in mat.items() if k != 'name'})
for im in j.get('images', []):
    v = j['bufferViews'][im['bufferView']]
    print('image', im.get('mimeType'), v['byteLength'])
print('extensions', j.get('extensionsUsed'), j.get('extensionsRequired'))
