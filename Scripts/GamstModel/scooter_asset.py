# Scooter for the app: decimated Tripo scooter in the scooter frame (front +x,
# y up, z its right, ground at y=0, file units: 1.0 long), handlebar turned
# straight, wheels split off. Written as a "rigged" GLB the app's RiggedModel
# reads: joint 0 = body, 1 = front wheel (at its axle), 2 = rear wheel.
# Usage: python3.13 -I scooter_asset.py in.glb out.glb tmpdir [tex] [quality]
import json, struct, sys, os, subprocess, numpy as np
src, dst, tmp = sys.argv[1:4]
size = int(sys.argv[4]) if len(sys.argv) > 4 else 1024
quality = sys.argv[5] if len(sys.argv) > 5 else '86'
data = open(src, 'rb').read()
jl, _ = struct.unpack_from('<II', data, 12); doc = json.loads(data[20:20 + jl])
bl, _ = struct.unpack_from('<II', data, 20 + jl); binary = data[28 + jl:28 + jl + bl]
acc, views = doc['accessors'], doc['bufferViews']
def read(i):
    a = acc[i]; v = views[a['bufferView']]
    width = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}[a['type']]
    dt = {5126: np.float32, 5121: np.uint8, 5123: np.uint16, 5125: np.uint32}[a['componentType']]
    stride = v.get('byteStride', width * np.dtype(dt).itemsize)
    start = v.get('byteOffset', 0) + a.get('byteOffset', 0)
    assert stride == width * np.dtype(dt).itemsize
    return np.frombuffer(binary, dt, a['count'] * width, start).reshape(a['count'], width) if width > 1 else \
        np.frombuffer(binary, dt, a['count'], start)
prim = doc['meshes'][0]['primitives'][0]; at = prim['attributes']
P = read(at['POSITION']).astype(np.float64); N = read(at['NORMAL']).astype(np.float64)
UV = read(at['TEXCOORD_0']).astype(np.float64); I = read(prim['indices']).astype(np.int64).reshape(-1, 3)
flip = np.array([-1.0, 1.0, -1.0])
P = P * flip; N = N * flip
# Handlebar straight: turn what is above the column's top section about the
# vertical through its middle, fully above 0.74, blended from 0.70.
cx, angle = 0.1975, np.radians(-38.7)
def turn(Q, k):
    c, s = np.cos(angle * k), np.sin(angle * k)
    x, z = Q[:, 0] - cx * (Q is P), Q[:, 2]
    out = Q.copy()
    out[:, 0] = x * c + z * s + cx * (Q is P); out[:, 2] = -x * s + z * c
    return out
k = np.clip((P[:, 1] - 0.70) / 0.04, 0, 1)
k = k * k * (3 - 2 * k)
up = k > 0
Pn = P.copy(); Nn = N.copy()
for kk in np.unique(np.round(k[up], 3)):
    m = up & (np.abs(k - kk) < 0.0006)
    c, s = np.cos(angle * kk), np.sin(angle * kk)
    x, z = P[m, 0] - cx, P[m, 2]
    Pn[m, 0] = x * c + z * s + cx; Pn[m, 2] = -x * s + z * c
    nx, nz = N[m, 0], N[m, 2]
    Nn[m, 0] = nx * c + nz * s; Nn[m, 2] = -nx * s + nz * c
P, N = Pn, Nn
# The bar also rolled about 6 degrees (one grip higher): level it about the
# axis along the scooter through the bar's middle, with the same blend.
cy, roll = 0.806, np.radians(6.06)
Pn = P.copy(); Nn = N.copy()
for kk in np.unique(np.round(k[up], 3)):
    m = up & (np.abs(k - kk) < 0.0006)
    c, s = np.cos(roll * kk), np.sin(roll * kk)
    y, z = P[m, 1] - cy, P[m, 2]
    Pn[m, 1] = y * c - z * s + cy; Pn[m, 2] = y * s + z * c
    ny, nz = N[m, 1], N[m, 2]
    Nn[m, 1] = ny * c - nz * s; Nn[m, 2] = ny * s + nz * c
P, N = Pn, Nn
for sg in (1, -1):
    g = (P[:, 1] > 0.7) & (sg * P[:, 2] > 0.12)
    print("grip", sg, "centre", P[g].mean(0).round(4))
# Wheels: only what goes round the axle. The tyre (its dark rubber inside
# the tread's circle) spins whole; anything else inside that circle spins
# if the ring it lies on (its distance from the axle and its depth) is
# filled most of the way round, so the fork's legs, the mudguards and the
# swingarm, which cover only an arc of theirs, stay with the frame. Then
# each point takes the side most of its neighbours are on, so every part
# moves as one piece.
import io
mat0 = doc['materials'][0]['pbrMetallicRoughness']['baseColorTexture']['index']
img0 = doc['images'][doc['textures'][mat0]['source']]
iv0 = views[img0['bufferView']]
os.makedirs(tmp, exist_ok=True)
ext0 = '.jpg' if img0.get('mimeType') == 'image/jpeg' else '.png'
open(os.path.join(tmp, 'colour' + ext0), 'wb').write(binary[iv0.get('byteOffset', 0):iv0.get('byteOffset', 0) + iv0['byteLength']])
subprocess.run(['/usr/bin/sips', '-Z', '1024', '-s', 'format', 'bmp', os.path.join(tmp, 'colour' + ext0), '--out', os.path.join(tmp, 'colour.bmp')],
               check=True, stdout=subprocess.DEVNULL)
bmp = open(os.path.join(tmp, 'colour.bmp'), 'rb').read()
off = struct.unpack_from('<I', bmp, 10)[0]; bw, bh = struct.unpack_from('<ii', bmp, 18); bpp = struct.unpack_from('<H', bmp, 28)[0] // 8
row = (bw * bpp + 3) & ~3
pix = np.frombuffer(bmp, np.uint8, row * abs(bh), off).reshape(abs(bh), row)[:, :bw * bpp].reshape(abs(bh), bw, bpp)
if bh > 0: pix = pix[::-1]
rgb = pix[:, :, [2, 1, 0]].astype(np.float64) / 255
H0, W0 = rgb.shape[:2]
colour = rgb[np.clip((UV[:, 1] * H0).astype(int), 0, H0 - 1), np.clip((UV[:, 0] * W0).astype(int), 0, W0 - 1)]
dark = colour.max(1) < 0.22
# Axles and tread radii fitted to the lower half of each tyre's outer edge
# on the original (tools/axles.py): residuals under a millimetre.
wheels = [(+0.3649, 0.1372, 0.1332), (-0.3479, 0.1492, 0.1491)]
# The tyre's own depth (the middle of its tread and half its width), from
# the original's tread near the ground.
middles = [-0.0035, 0.0044]
half = 0.031
cls = np.zeros(len(P), np.int64)
_, weld = np.unique(np.round(P, 6), axis=0, return_inverse=True)
weld = weld.reshape(-1)
E = np.concatenate([weld[I][:, [0, 1]], weld[I][:, [1, 2]], weld[I][:, [2, 0]]])
E = np.unique(np.sort(E, axis=1), axis=0)
nw = weld.max() + 1
for j, (ax, ay, R) in enumerate(wheels, start=1):
    r = np.hypot(P[:, 0] - ax, P[:, 1] - ay)
    zc = np.abs(P[:, 2] - middles[j - 1])
    # Inside the tread and between the tyre's walls: tyre, rim and hub.
    # The fork's legs pass outside the walls, the mudguard over the tread.
    spin = (r < R + 0.002) & (zc < half)
    near = (r < R + 0.012) & (zc < 0.07)
    s_w = np.zeros(nw); c_w = np.zeros(nw, bool)
    np.maximum.at(s_w, weld, spin.astype(float)); np.maximum.at(c_w, weld, near)
    for _ in range(2):
        tot = np.zeros(nw); cnt = np.zeros(nw)
        np.add.at(tot, E[:, 0], s_w[E[:, 1]]); np.add.at(tot, E[:, 1], s_w[E[:, 0]])
        np.add.at(cnt, E[:, 0], 1); np.add.at(cnt, E[:, 1], 1)
        share = tot / np.maximum(cnt, 1)
        s_w = np.where(c_w & (share >= 0.75), 1.0, np.where(share <= 0.25, 0.0, s_w))
        s_w[~c_w] = 0
    spin = (s_w[weld] > 0.5) & near
    cls[spin] = j
    print("wheel", j, "spin", int(spin.sum()), "of", int(near.sum()), "near it")
# A triangle goes with the class most of its corners have; corners of
# another class are copied.
tc = cls[I]
major = np.where((tc[:, 0] == tc[:, 1]) | (tc[:, 0] == tc[:, 2]), tc[:, 0], tc[:, 1])
newP, newN, newUV, newJ, newI = [P], [N], [UV], [cls], I.copy()
extra = {}
count = len(P)
for t in range(len(I)):
    for c in range(3):
        v = I[t, c]
        if cls[v] == major[t]: continue
        key = (v, major[t])
        if key not in extra:
            extra[key] = count; count += 1
            newP.append(P[v:v + 1]); newN.append(N[v:v + 1]); newUV.append(UV[v:v + 1]); newJ.append(np.array([major[t]]))
        newI[t, c] = extra[key]
P = np.concatenate(newP); N = np.concatenate(newN); UV = np.concatenate(newUV); J = np.concatenate(newJ); I = newI
print("verts", len(P), "tris", len(I), "per class", [int((J == j).sum()) for j in range(3)],
      "tris per class", [int((major == j).sum()) for j in range(3)])
np.savez(os.path.join(tmp, 'scooter-classes.npz'), P=P, J=J, I=I)
# Joints: body at the origin, wheels at their axles (z = 0).
joints = [(0.0, 0.0, 0.0), (wheels[0][0], wheels[0][1], 0.0), (wheels[1][0], wheels[1][1], 0.0)]
names = ['scooter:body', 'scooter:frontWheel', 'scooter:rearWheel']
# Texture: base colour to a JPEG through sips.
mat = doc['materials'][0]['pbrMetallicRoughness']['baseColorTexture']['index']
img = doc['images'][doc['textures'][mat]['source']]
iv = views[img['bufferView']]
raw = binary[iv.get('byteOffset', 0):iv.get('byteOffset', 0) + iv['byteLength']]
os.makedirs(tmp, exist_ok=True)
ext = '.jpg' if img.get('mimeType') == 'image/jpeg' else '.png'
tin, tout = os.path.join(tmp, 'scooter-in' + ext), os.path.join(tmp, 'scooter-out.jpg')
open(tin, 'wb').write(raw)
subprocess.run(['/usr/bin/sips', '-Z', str(size), '-s', 'format', 'jpeg', '-s', 'formatOptions', quality, tin, '--out', tout],
               check=True, stdout=subprocess.DEVNULL)
jpeg = open(tout, 'rb').read()
out = bytearray()
def align():
    while len(out) % 4: out.append(0)
n = len(P)
UV = np.clip(UV, 0, 1)
vb = np.zeros(n, dtype=[('p', '<f4', 3), ('n', '<f4', 3), ('uv', '<u2', 2), ('j', 'u1', 4), ('w', 'u1', 4)])
vb['p'] = P; vb['n'] = N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
vb['uv'] = np.round(UV * 65535).astype(np.uint16)
vb['j'][:, 0] = J; vb['w'][:, 0] = 255
vstart = len(out); out += vb.tobytes(); vlen = len(out) - vstart; align()
istart = len(out); out += I.astype('<u4').tobytes(); ilen = len(out) - istart; align()
mstart = len(out)
for (x, y, z) in joints:
    m = np.eye(4); m[0, 3], m[1, 3], m[2, 3] = -x, -y, -z
    out += m.T.astype('<f4').tobytes()      # column-major
mlen = len(out) - mstart; align()
tstart = len(out); out += jpeg; tlen = len(jpeg); align()
nodes = [{'name': nm, 'translation': list(j)} for nm, j in zip(names, joints)]
nodes[0]['children'] = [1, 2]
nodes[1]['translation'] = [joints[1][0], joints[1][1], 0.0]; nodes[2]['translation'] = [joints[2][0], joints[2][1], 0.0]
nodes.append({'name': 'scooter', 'mesh': 0, 'skin': 0})
gdoc = {
    'asset': {'version': '2.0', 'generator': 'lil_loop scooter_asset.py'},
    'scene': 0, 'scenes': [{'nodes': [0, 3]}], 'nodes': nodes,
    'skins': [{'joints': [0, 1, 2], 'inverseBindMatrices': 6}],
    'meshes': [{'primitives': [{'attributes': {'POSITION': 0, 'NORMAL': 1, 'TEXCOORD_0': 2, 'JOINTS_0': 3, 'WEIGHTS_0': 4},
                                'indices': 5, 'material': 0}]}],
    'materials': [{'name': 'scooter', 'pbrMetallicRoughness': {'baseColorTexture': {'index': 0}, 'metallicFactor': 0.0, 'roughnessFactor': 1.0}}],
    'textures': [{'source': 0}], 'images': [{'bufferView': 3, 'mimeType': 'image/jpeg'}],
    'buffers': [{'byteLength': len(out)}],
    'bufferViews': [
        {'buffer': 0, 'byteOffset': vstart, 'byteLength': vlen, 'byteStride': 36, 'target': 34962},
        {'buffer': 0, 'byteOffset': istart, 'byteLength': ilen, 'target': 34963},
        {'buffer': 0, 'byteOffset': mstart, 'byteLength': mlen},
        {'buffer': 0, 'byteOffset': tstart, 'byteLength': tlen}],
    'accessors': [
        {'bufferView': 0, 'byteOffset': 0, 'componentType': 5126, 'count': n, 'type': 'VEC3',
         'min': P.min(0).tolist(), 'max': P.max(0).tolist()},
        {'bufferView': 0, 'byteOffset': 12, 'componentType': 5126, 'count': n, 'type': 'VEC3'},
        {'bufferView': 0, 'byteOffset': 24, 'componentType': 5123, 'normalized': True, 'count': n, 'type': 'VEC2'},
        {'bufferView': 0, 'byteOffset': 28, 'componentType': 5121, 'count': n, 'type': 'VEC4'},
        {'bufferView': 0, 'byteOffset': 32, 'componentType': 5121, 'normalized': True, 'count': n, 'type': 'VEC4'},
        {'bufferView': 1, 'componentType': 5125, 'count': I.size, 'type': 'SCALAR'},
        {'bufferView': 2, 'componentType': 5126, 'count': 3, 'type': 'MAT4'}],
}
js = json.dumps(gdoc, separators=(',', ':')).encode()
while len(js) % 4: js += b' '
glb = struct.pack('<III', 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(out)) + struct.pack('<II', len(js), 0x4E4F534A) + js
glb += struct.pack('<II', len(out), 0x004E4942) + bytes(out)
open(dst, 'wb').write(glb)
print(os.path.basename(dst), 'file', len(glb), 'texture', tlen, 'bounds', P.min(0).round(3), P.max(0).round(3))
