"""Small GLB reader shared by the diagnosis scripts (numpy)."""
import json, struct
import numpy as np

def load(path):
    data = open(path, 'rb').read()
    jl = struct.unpack_from('<I', data, 12)[0]
    doc = json.loads(data[20:20 + jl])
    bl = struct.unpack_from('<I', data, 20 + jl)[0]
    binary = data[28 + jl:28 + jl + bl]
    return doc, binary

def accessor(doc, binary, i):
    a = doc['accessors'][i]; v = doc['bufferViews'][a['bufferView']]
    width = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}[a['type']]
    dt = {5126: np.float32, 5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5120: np.int8, 5122: np.int16}[a['componentType']]
    csize = np.dtype(dt).itemsize
    stride = v.get('byteStride', width * csize)
    start = v.get('byteOffset', 0) + a.get('byteOffset', 0)
    n = a['count']
    raw = np.frombuffer(binary, dtype=np.uint8, count=stride * (n - 1) + width * csize, offset=start)
    out = np.lib.stride_tricks.as_strided(raw, shape=(n, width * csize), strides=(stride, 1)).copy()
    arr = out.view(dt).reshape(n, width)
    if a.get('normalized'):
        arr = arr.astype(np.float64) / np.iinfo(dt).max
    return arr

def mesh(path):
    doc, binary = load(path)
    prim = doc['meshes'][0]['primitives'][0]
    at = prim['attributes']
    pos = accessor(doc, binary, at['POSITION']).astype(np.float64)
    uv = accessor(doc, binary, at['TEXCOORD_0']).astype(np.float64)
    idx = accessor(doc, binary, prim['indices']).reshape(-1, 3).astype(np.int64)
    return doc, binary, pos, uv, idx

def weld(pos, tol=0.0):
    if tol > 0:
        key = np.round(pos / tol).astype(np.int64)
    else:
        key = pos
    _, inv = np.unique(key, axis=0, return_inverse=True)
    return inv.reshape(-1)

def edges_open(idx, inv):
    t = inv[idx]
    e = np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]])
    e.sort(axis=1)
    _, counts = np.unique(e, axis=0, return_counts=True)
    return np.bincount(counts)
