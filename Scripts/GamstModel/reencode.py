"""Re-encode a decoded Tripo GLB for the app: texture as a 1024 JPEG (via sips),
UVs as normalized ushort, weights as normalized ubyte. Everything else as it was.
usage: python3 -I reencode.py in.glb out.glb tmpdir [size] [quality]"""
import json, struct, sys, os, subprocess, math

src, dst, tmp = sys.argv[1], sys.argv[2], sys.argv[3]
size = int(sys.argv[4]) if len(sys.argv) > 4 else 1024
quality = sys.argv[5] if len(sys.argv) > 5 else '82'
data = open(src, 'rb').read()
magic, version, total = struct.unpack_from('<III', data, 0)
assert magic == 0x46546C67
jl, jt = struct.unpack_from('<II', data, 12)
doc = json.loads(data[20:20 + jl])
bl, bt = struct.unpack_from('<II', data, 20 + jl)
binary = data[28 + jl:28 + jl + bl]
acc, views = doc['accessors'], doc['bufferViews']

def read(i):
    a = acc[i]; v = views[a['bufferView']]
    width = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}[a['type']]
    fmt = {5126: 'f', 5121: 'B', 5123: 'H', 5125: 'I', 5120: 'b', 5122: 'h'}[a['componentType']]
    csize = struct.calcsize(fmt)
    stride = v.get('byteStride', width * csize)
    start = v.get('byteOffset', 0) + a.get('byteOffset', 0)
    out = []
    for k in range(a['count']):
        out.append(struct.unpack_from('<' + fmt * width, binary, start + k * stride))
    return out

prim = doc['meshes'][0]['primitives'][0]
at = prim['attributes']
pos, nor, uv = read(at['POSITION']), read(at['NORMAL']), read(at['TEXCOORD_0'])
joi, wei = read(at['JOINTS_0']), read(at['WEIGHTS_0'])
idx = read(prim['indices'])
ibm = read(doc['skins'][0]['inverseBindMatrices'])
n = len(pos)
assert max(max(j) for j in joi) < 256

def q_weights(w):
    s = sum(w) or 1.0
    f = [x / s * 255 for x in w]
    r = [int(math.floor(x)) for x in f]
    rest = 255 - sum(r)
    order = sorted(range(4), key=lambda k: f[k] - r[k], reverse=True)
    for k in order[:rest]:
        r[k] += 1
    return r

out = bytearray()
def align4():
    while len(out) % 4: out.append(0)

# Interleaved vertex block: position f32x3, normal f32x3, uv u16x2 norm, joints u8x4, weights u8x4 norm.
stride = 12 + 12 + 4 + 4 + 4
vstart = len(out)
uvmin = [min(u[0] for u in uv), min(u[1] for u in uv)]
uvmax = [max(u[0] for u in uv), max(u[1] for u in uv)]
assert uvmin[0] >= -1e-4 and uvmin[1] >= -1e-4 and uvmax[0] <= 1.0001 and uvmax[1] <= 1.0001, (uvmin, uvmax)
for k in range(n):
    out += struct.pack('<3f', *pos[k])
    out += struct.pack('<3f', *nor[k])
    out += struct.pack('<2H', *[max(0, min(65535, int(round(c * 65535)))) for c in uv[k]])
    out += struct.pack('<4B', *joi[k])
    out += struct.pack('<4B', *q_weights(wei[k]))
vlen = len(out) - vstart
align4()
istart = len(out)
big = n > 65535
for t in idx:
    out += struct.pack('<I' if big else '<H', t[0])
ilen = len(out) - istart
align4()
mstart = len(out)
for m in ibm:
    out += struct.pack('<16f', *m)
mlen = len(out) - mstart
align4()

# Texture through sips.
_tex = doc['materials'][0]['pbrMetallicRoughness']['baseColorTexture']['index']; img = doc['images'][doc['textures'][_tex]['source']]
iv = views[img['bufferView']]
raw = binary[iv.get('byteOffset', 0):iv.get('byteOffset', 0) + iv['byteLength']]
os.makedirs(tmp, exist_ok=True)
name = os.path.splitext(os.path.basename(dst))[0]
ext = '.jpg' if img.get('mimeType') == 'image/jpeg' else '.png'
tin, tout = os.path.join(tmp, name + '-in' + ext), os.path.join(tmp, name + '-out.jpg')
open(tin, 'wb').write(raw)
subprocess.run(['/usr/bin/sips', '-Z', str(size), '-s', 'format', 'jpeg', '-s', 'formatOptions', quality, tin, '--out', tout],
               check=True, stdout=subprocess.DEVNULL)
jpeg = open(tout, 'rb').read()
tstart = len(out)
out += jpeg
tlen = len(jpeg)
align4()

newviews = [
    {'buffer': 0, 'byteOffset': vstart, 'byteLength': vlen, 'byteStride': stride, 'target': 34962},
    {'buffer': 0, 'byteOffset': istart, 'byteLength': ilen, 'target': 34963},
    {'buffer': 0, 'byteOffset': mstart, 'byteLength': mlen},
    {'buffer': 0, 'byteOffset': tstart, 'byteLength': tlen},
]
pa = acc[at['POSITION']]
newacc = [
    {'bufferView': 0, 'byteOffset': 0, 'componentType': 5126, 'count': n, 'type': 'VEC3', 'min': pa.get('min'), 'max': pa.get('max')},
    {'bufferView': 0, 'byteOffset': 12, 'componentType': 5126, 'count': n, 'type': 'VEC3'},
    {'bufferView': 0, 'byteOffset': 24, 'componentType': 5123, 'normalized': True, 'count': n, 'type': 'VEC2'},
    {'bufferView': 0, 'byteOffset': 28, 'componentType': 5121, 'count': n, 'type': 'VEC4'},
    {'bufferView': 0, 'byteOffset': 32, 'componentType': 5121, 'normalized': True, 'count': n, 'type': 'VEC4'},
    {'bufferView': 1, 'componentType': 5125 if big else 5123, 'count': len(idx), 'type': 'SCALAR'},
    {'bufferView': 2, 'componentType': 5126, 'count': len(ibm), 'type': 'MAT4'},
]
prim['attributes'] = {'POSITION': 0, 'NORMAL': 1, 'TEXCOORD_0': 2, 'JOINTS_0': 3, 'WEIGHTS_0': 4}
prim['indices'] = 5
doc['skins'][0]['inverseBindMatrices'] = 6
doc['accessors'] = newacc
doc['bufferViews'] = newviews
doc['images'] = [{'bufferView': 3, 'mimeType': 'image/jpeg'}]; doc['textures'] = [{'source': 0}]; doc.pop('samplers', None); doc['materials'] = [{'name': 'gamst', 'pbrMetallicRoughness': {'baseColorTexture': {'index': 0}, 'metallicFactor': 0.0, 'roughnessFactor': 1.0}}]
doc['buffers'] = [{'byteLength': len(out)}]
js = json.dumps(doc, separators=(',', ':')).encode()
while len(js) % 4: js += b' '
glb = struct.pack('<III', 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(out))
glb += struct.pack('<II', len(js), 0x4E4F534A) + js
glb += struct.pack('<II', len(out), 0x004E4942) + bytes(out)
open(dst, 'wb').write(glb)
print(os.path.basename(dst), n, 'verts', len(idx) // 3, 'tris', 'texture', tlen, 'bytes', 'file', len(glb))
