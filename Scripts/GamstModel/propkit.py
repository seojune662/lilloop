# Geometry helpers for the rigid props (fork, chair): welded topology, colour
# labels, plane clipping, boundary loops, caps, inside tests, GLB writing.
import os, json, struct, subprocess, numpy as np, meshio

def load_cast(path, tmp, name):
    """A decimated Tripo GLB in the cast frame (front +x): points, normals, uv, triangles, colour image."""
    m = meshio.read_glb(path)
    P, N = m['P'], m['N']
    P = np.stack([P[:, 2], P[:, 1], -P[:, 0]], 1); N = np.stack([N[:, 2], N[:, 1], -N[:, 0]], 1)
    rgb, tin = meshio.image_rgb(m['image'], m['mime'], tmp, name, 1024)
    return P, N, m['UV'].copy(), m['I'].copy(), rgb, tin

def weld_ids(P, tol=1e-6):
    _, w = np.unique(np.round(P / tol), axis=0, return_inverse=True)
    return w.reshape(-1)

def adjacency(P, I, weld):
    """Pairs of triangles sharing a welded edge, with the edge's length."""
    T = len(I); Tw = weld[I]
    E = np.concatenate([Tw[:, [0, 1]], Tw[:, [1, 2]], Tw[:, [2, 0]]]); E.sort(1)
    tid = np.tile(np.arange(T), 3)
    order = np.lexsort((E[:, 1], E[:, 0])); Es, ts = E[order], tid[order]
    same = (Es[1:] == Es[:-1]).all(1)
    Pw = np.zeros((weld.max() + 1, 3)); Pw[weld] = P
    el = np.linalg.norm(Pw[Es[:-1][same][:, 0]] - Pw[Es[:-1][same][:, 1]], axis=1)
    return ts[:-1][same], ts[1:][same], el

def components(T, A, B, keep):
    """Connected pieces over the triangle pairs where keep is true (smallest triangle id names a piece)."""
    lab = np.arange(T); a, b = A[keep], B[keep]
    while True:
        old = lab.copy(); mn = np.minimum(lab[a], lab[b])
        np.minimum.at(lab, a, mn); np.minimum.at(lab, b, mn); lab = lab[lab]
        if (lab == old).all(): return lab

def tri_colour(rgb, UV, I):
    w7 = np.array([[1, 0, 0], [0, 1, 0], [0, 0, 1], [1/3, 1/3, 1/3], [.5, .5, 0], [0, .5, .5], [.5, 0, .5]])
    return sum(meshio.sample(rgb, (UV[I] * w[None, :, None]).sum(1)) for w in w7) / len(w7)

def area_of(P, I):
    return 0.5 * np.linalg.norm(np.cross(P[I[:, 1]] - P[I[:, 0]], P[I[:, 2]] - P[I[:, 0]]), axis=1)

def clip(P, N, UV, I, origin, normal, eps=1e-9):
    """Cut every triangle the plane crosses; returns new P, N, UV, I and each triangle's side (True: in front)."""
    d = (P - origin) @ normal; d = np.where(np.abs(d) < eps, eps, d); pos = d > 0
    side = pos[I]; allpos = side.all(1); allneg = (~side).all(1)
    nv = len(P); extra = []; cache = {}
    def cut(a, b):
        key = (min(a, b), max(a, b))
        if key not in cache:
            t = d[a] / (d[a] - d[b])
            n = N[a] + t * (N[b] - N[a])
            extra.append((P[a] + t * (P[b] - P[a]), n / max(np.linalg.norm(n), 1e-12), UV[a] + t * (UV[b] - UV[a])))
            cache[key] = nv + len(extra) - 1
        return cache[key]
    tris, sides = [I[allpos], I[allneg]], [np.ones(allpos.sum(), bool), np.zeros(allneg.sum(), bool)]
    new, nside = [], []
    for t in np.flatnonzero(~allpos & ~allneg):
        v = I[t]; s = pos[v]
        lone = int(np.flatnonzero(s)[0]) if s.sum() == 1 else int(np.flatnonzero(~s)[0])
        a, b, c = v[lone], v[(lone + 1) % 3], v[(lone + 2) % 3]
        ab, ac = cut(a, b), cut(a, c)
        new += [[a, ab, ac], [ab, b, c], [ab, c, ac]]; nside += [bool(pos[a]), not pos[a], not pos[a]]
    if new:
        tris.append(np.array(new)); sides.append(np.array(nside))
    if extra:
        P = np.concatenate([P, np.array([e[0] for e in extra])]); N = np.concatenate([N, np.array([e[1] for e in extra])])
        UV = np.concatenate([UV, np.array([e[2] for e in extra])])
    return P, N, UV, np.concatenate(tris), np.concatenate(sides)

def boundary_loops(P, I, tol=1e-6):
    """Open edges of a triangle set, chained into loops in the direction the triangles run them.
    Returns loops of (welded id, unwelded a, unwelded b) per edge, and welded positions."""
    w = weld_ids(P, tol); Tw = w[I]
    he = np.concatenate([Tw[:, [0, 1]], Tw[:, [1, 2]], Tw[:, [2, 0]]])
    hu = np.concatenate([I[:, [0, 1]], I[:, [1, 2]], I[:, [2, 0]]])
    have = set(map(tuple, he.tolist()))
    nxt = {}
    for (a, b), (ua, ub) in zip(he.tolist(), hu.tolist()):
        if (b, a) not in have: nxt.setdefault(a, []).append((b, ua, ub))
    loops = []
    while nxt:
        a0 = next(iter(nxt)); a = a0; loop = []
        while True:
            outs = nxt.get(a)
            if not outs: break
            b, ua, ub = outs.pop()
            if not outs: del nxt[a]
            loop.append((a, ua, ub)); a = b
            if b == a0: break
        if len(loop) >= 3: loops.append(loop)
    Pw = np.zeros((w.max() + 1, 3)); Pw[w] = P
    return loops, Pw

def fan_cap(Lp, uv):
    """Flat cap over a loop (points in the loop's direction): points, normals, uv, triangles (local)."""
    c = Lp.mean(0); k = len(Lp)
    fp = np.concatenate([c[None], Lp])
    fan = np.array([[0, (i + 1) % k + 1, i + 1] for i in range(k)])
    fn = np.cross(fp[fan[:, 1]] - fp[fan[:, 0]], fp[fan[:, 2]] - fp[fan[:, 0]]).sum(0)
    fn = fn / max(np.linalg.norm(fn), 1e-12)
    return fp, np.repeat(fn[None], k + 1, 0), np.repeat(np.asarray(uv)[None], k + 1, 0), fan

def inside(points, P, I):
    """Ray parity against a closed triangle set (three ray directions, majority)."""
    v0, v1, v2 = P[I[:, 0]], P[I[:, 1]], P[I[:, 2]]
    e1, e2 = v1 - v0, v2 - v0
    res = []
    for q in points:
        votes = 0
        for ddir in (np.array([0.577, 0.577, 0.577]), np.array([-0.3, 0.9, 0.31]), np.array([0.8, -0.2, -0.56])):
            ddir = ddir / np.linalg.norm(ddir)
            h = np.cross(ddir, e2); a = (e1 * h).sum(1); ok = np.abs(a) > 1e-12
            f = np.where(ok, 1 / np.where(ok, a, 1), 0); s = q - v0
            u = f * (s * h).sum(1); qv = np.cross(s, e1); v = f * (qv @ ddir); t = f * (e2 * qv).sum(1)
            hits = ok & (u >= 0) & (v >= 0) & (u + v <= 1) & (t > 1e-9)
            votes += int(hits.sum()) % 2
        res.append(votes >= 2)
    return np.array(res)

def signed_volume(P, I):
    return (np.cross(P[I[:, 0]], P[I[:, 1]]) * P[I[:, 2]]).sum() / 6

def jpeg_of(tin, tmp, kind, size=512, quality='86'):
    tout = os.path.join(tmp, kind + '-out.jpg')
    subprocess.run(['/usr/bin/sips', '-Z', str(size), '-s', 'format', 'jpeg', '-s', 'formatOptions', quality, tin, '--out', tout],
                   check=True, stdout=subprocess.DEVNULL)
    return open(tout, 'rb').read()

def write_rigid_glb(dst, kind, names, joints, P, N, UV, J, I, jpeg):
    """Two-joint rigid GLB as CastFigure's RiggedModel reads it (joint 1 a child of joint 0)."""
    tj = J[I]; assert ((tj[:, 0] == tj[:, 1]) & (tj[:, 1] == tj[:, 2])).all(), "a triangle spans two joints"
    out = bytearray()
    def align():
        while len(out) % 4: out.append(0)
    n = len(P)
    vb = np.zeros(n, dtype=[('p', '<f4', 3), ('n', '<f4', 3), ('uv', '<u2', 2), ('j', 'u1', 4), ('w', 'u1', 4)])
    vb['p'] = P; vb['n'] = N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
    vb['uv'] = np.round(np.clip(UV, 0, 1) * 65535).astype(np.uint16); vb['j'][:, 0] = J; vb['w'][:, 0] = 255
    vstart = len(out); out += vb.tobytes(); vlen = len(out) - vstart; align()
    istart = len(out); out += I.astype('<u4').tobytes(); ilen = len(out) - istart; align()
    mstart = len(out)
    for (x, y, z) in joints:
        mm = np.eye(4); mm[0, 3], mm[1, 3], mm[2, 3] = -x, -y, -z
        out += mm.T.astype('<f4').tobytes()
    mlen = len(out) - mstart; align()
    tstart = len(out); out += jpeg; tlen = len(jpeg); align()
    nodes = [{'name': names[0], 'translation': [float(v) for v in joints[0]], 'children': [1]},
             {'name': names[1], 'translation': [float(joints[1][k] - joints[0][k]) for k in range(3)]},
             {'name': kind, 'mesh': 0, 'skin': 0}]
    gdoc = {
        'asset': {'version': '2.0', 'generator': 'lil_loop propkit.py'},
        'scene': 0, 'scenes': [{'nodes': [0, 2]}], 'nodes': nodes,
        'skins': [{'joints': [0, 1], 'inverseBindMatrices': 6}],
        'meshes': [{'primitives': [{'attributes': {'POSITION': 0, 'NORMAL': 1, 'TEXCOORD_0': 2, 'JOINTS_0': 3, 'WEIGHTS_0': 4},
                                    'indices': 5, 'material': 0}]}],
        'materials': [{'name': kind, 'pbrMetallicRoughness': {'baseColorTexture': {'index': 0}, 'metallicFactor': 0.0, 'roughnessFactor': 1.0}}],
        'textures': [{'source': 0}], 'images': [{'bufferView': 3, 'mimeType': 'image/jpeg'}],
        'buffers': [{'byteLength': len(out)}],
        'bufferViews': [
            {'buffer': 0, 'byteOffset': vstart, 'byteLength': vlen, 'byteStride': 36, 'target': 34962},
            {'buffer': 0, 'byteOffset': istart, 'byteLength': ilen, 'target': 34963},
            {'buffer': 0, 'byteOffset': mstart, 'byteLength': mlen},
            {'buffer': 0, 'byteOffset': tstart, 'byteLength': tlen}],
        'accessors': [
            {'bufferView': 0, 'byteOffset': 0, 'componentType': 5126, 'count': n, 'type': 'VEC3', 'min': P.min(0).tolist(), 'max': P.max(0).tolist()},
            {'bufferView': 0, 'byteOffset': 12, 'componentType': 5126, 'count': n, 'type': 'VEC3'},
            {'bufferView': 0, 'byteOffset': 24, 'componentType': 5123, 'normalized': True, 'count': n, 'type': 'VEC2'},
            {'bufferView': 0, 'byteOffset': 28, 'componentType': 5121, 'count': n, 'type': 'VEC4'},
            {'bufferView': 0, 'byteOffset': 32, 'componentType': 5121, 'normalized': True, 'count': n, 'type': 'VEC4'},
            {'bufferView': 1, 'componentType': 5125, 'count': I.size, 'type': 'SCALAR'},
            {'bufferView': 2, 'componentType': 5126, 'count': 2, 'type': 'MAT4'}],
    }
    js = json.dumps(gdoc, separators=(',', ':')).encode()
    while len(js) % 4: js += b' '
    glb = struct.pack('<III', 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(out))
    glb += struct.pack('<II', len(js), 0x4E4F534A) + js + struct.pack('<II', len(out), 0x004E4942) + bytes(out)
    open(dst, 'wb').write(glb)
    return len(glb)
