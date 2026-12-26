# Minimal plain-GLB reader/writer with numpy (no compression extensions).
import json, struct
import numpy as np
CT = {5126: np.float32, 5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5120: np.int8, 5122: np.int16}
W = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}
def load(path):
    b = open(path, 'rb').read()
    L = struct.unpack('<I', b[12:16])[0]
    j = json.loads(b[20:20 + L])
    off = 20 + L
    BL = struct.unpack('<I', b[off:off + 4])[0]
    binb = b[off + 8: off + 8 + BL]
    return j, binb
def acc(j, binb, i):
    a = j['accessors'][i]; v = j['bufferViews'][a['bufferView']]
    dt = np.dtype(CT[a['componentType']]); w = W[a['type']]
    off = v.get('byteOffset', 0) + a.get('byteOffset', 0); n = a['count']
    stride = v.get('byteStride', w * dt.itemsize)
    if stride == w * dt.itemsize:
        arr = np.frombuffer(binb, dtype=dt, count=n * w, offset=off).reshape(n, w)
    else:
        arr = np.stack([np.frombuffer(binb, dtype=dt, count=w, offset=off + k * stride) for k in range(n)])
    arr = arr.astype(np.float64) if a['componentType'] == 5126 else arr.astype(np.int64)
    if a.get('normalized'):
        arr = arr / {5121: 255., 5123: 65535., 5120: 127., 5122: 32767.}[a['componentType']]
    return arr
def image_bytes(j, binb, k):
    im = j['images'][k]; v = j['bufferViews'][im['bufferView']]
    o = v.get('byteOffset', 0); return binb[o:o + v['byteLength']], im.get('mimeType')
