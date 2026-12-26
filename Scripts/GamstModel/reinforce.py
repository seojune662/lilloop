"""Reinforce one of Gamst's outfit models where its rig is weakest: the hands.

Bone heat on joints placed from the rider's landmarks gave both shirts'
fingers their first segment on the hand and the Barcelona shirt's knuckles
outside the hand altogether. This measures every finger on the mesh (its
points, its axis, the crotches either side, the tip) and places its joints
by standard phalanx proportions, then:

- weighs each finger past its knuckle to a joint of its own
  ("gamst:<Side><Finger>"), blended over the knuckle and between
  neighbouring fingers, for a fist that the app curls at the knuckles;
- bends the rest of each finger, and the thumb, into the outfit's own hold,
  in the file: the Korea shirt's hands half closed (each finger at its
  middle and end joints, the thumb in across the index), so that a turn at
  the knuckles alone closes them into fists; the Barcelona shirt's right
  hand round the fork's handle and its left round the can, as he holds them
  all through "peach".

The Mixamo joints stay where they were (the app reads its hand's axes from
them), and every weight off the hands stays as it was.

usage: python3.13 -I reinforce.py in.glb out.glb report.json korea|barcelona
"""
import json, math, struct, sys
import numpy as np

FINGERS = ['Index', 'Middle', 'Ring', 'Pinky']
# Phalanges (mm): proximal, middle, distal; the pad past the bone; and where
# the dorsal web is along the proximal one (Buryanov and Kotiuk's means).
PHAL = {'Index': (39.8, 22.4, 15.8), 'Middle': (44.6, 26.3, 17.4), 'Ring': (41.4, 25.7, 17.3),
        'Pinky': (32.7, 18.1, 16.4)}
THUMB = (46.0, 32.0, 22.0)   # metacarpal, proximal, distal
PAD, WEB = 3.0, 0.40


# MARK: GLB in and out

def read_glb(path):
    data = open(path, 'rb').read()
    jl, _ = struct.unpack_from('<II', data, 12)
    doc = json.loads(data[20:20 + jl])
    bl, _ = struct.unpack_from('<II', data, 20 + jl)
    binary = data[28 + jl:28 + jl + bl]
    acc, views = doc['accessors'], doc['bufferViews']

    def read(i):
        a = acc[i]; v = views[a['bufferView']]
        width = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}[a['type']]
        dt = {5126: np.float32, 5121: np.uint8, 5123: np.uint16, 5125: np.uint32}[a['componentType']]
        item = width * np.dtype(dt).itemsize; stride = v.get('byteStride', item)
        start = v.get('byteOffset', 0) + a.get('byteOffset', 0)
        buf = np.frombuffer(binary, np.uint8, stride * (a['count'] - 1) + item, start)
        idx = np.arange(a['count'])[:, None] * stride + np.arange(item)[None, :]
        out = np.frombuffer(buf[idx].tobytes(), dt).astype(np.float64)
        if a.get('normalized'):
            out = out / {np.uint8: 255.0, np.uint16: 65535.0}[dt]
        return out.reshape(a['count'], width) if width > 1 else out

    prim = doc['meshes'][0]['primitives'][0]; at = prim['attributes']
    skin = doc['skins'][0]
    m = {
        'doc': doc,
        'P': read(at['POSITION']), 'N': read(at['NORMAL']), 'UV': read(at['TEXCOORD_0']),
        'J': read(at['JOINTS_0']).astype(np.int64), 'W': read(at['WEIGHTS_0']),
        'I': read(prim['indices']).astype(np.int64).reshape(-1, 3),
        'IBM': read(skin['inverseBindMatrices']).reshape(-1, 4, 4),
        'names': [doc['nodes'][j]['name'] for j in skin['joints']],
    }
    img = doc['images'][0]; iv = views[img['bufferView']]
    m['image'] = binary[iv.get('byteOffset', 0):iv.get('byteOffset', 0) + iv['byteLength']]
    m['W'] /= np.maximum(m['W'].sum(1, keepdims=True), 1e-9)
    return m


def joint_positions(m):
    # glTF matrices are column-major: the inverse bind's inverse is the joint's frame.
    return {n.replace('mixamorig:', ''): np.linalg.inv(M.T)[:3, 3] for n, M in zip(m['names'], m['IBM'])}


def write_glb(m, path):
    """The layout reencode.py writes and the app reads: one interleaved block
    (position, normal f32; uv u16 normalized; joints u8; weights u8
    normalized), indices, inverse binds, the JPEG as it was."""
    doc = m['doc']
    P, N, UV, J, W, I = m['P'], m['N'], m['UV'], m['J'], m['W'], m['I']
    n = len(P)
    assert J.max() < 256 and UV.min() >= -1e-4 and UV.max() <= 1.0001
    out = bytearray()

    def align():
        while len(out) % 4: out.append(0)

    def q(w):
        s = w.sum() or 1.0
        f = w / s * 255; r = np.floor(f).astype(int)
        for k in np.argsort(-(f - r))[:255 - r.sum()]: r[k] += 1
        return r

    block = np.zeros(n, dtype=[('p', '<f4', 3), ('n', '<f4', 3), ('t', '<u2', 2), ('j', 'u1', 4), ('w', 'u1', 4)])
    block['p'] = P; block['n'] = N
    block['t'] = np.clip(np.round(UV * 65535), 0, 65535)
    block['j'] = J
    block['w'] = np.array([q(w) for w in W])
    vstart = len(out); out += block.tobytes(); vlen = len(out) - vstart; align()
    istart = len(out)
    big = n > 65535
    out += I.reshape(-1).astype('<u4' if big else '<u2').tobytes(); ilen = len(out) - istart; align()
    mstart = len(out); out += m['IBM'].reshape(-1, 16).astype('<f4').tobytes(); mlen = len(out) - mstart; align()
    tstart = len(out); out += m['image']; tlen = len(m['image']); align()
    doc['bufferViews'] = [
        {'buffer': 0, 'byteOffset': vstart, 'byteLength': vlen, 'byteStride': 36, 'target': 34962},
        {'buffer': 0, 'byteOffset': istart, 'byteLength': ilen, 'target': 34963},
        {'buffer': 0, 'byteOffset': mstart, 'byteLength': mlen},
        {'buffer': 0, 'byteOffset': tstart, 'byteLength': tlen},
    ]
    doc['accessors'] = [
        {'bufferView': 0, 'byteOffset': 0, 'componentType': 5126, 'count': n, 'type': 'VEC3',
         'min': P.min(0).tolist(), 'max': P.max(0).tolist()},
        {'bufferView': 0, 'byteOffset': 12, 'componentType': 5126, 'count': n, 'type': 'VEC3'},
        {'bufferView': 0, 'byteOffset': 24, 'componentType': 5123, 'normalized': True, 'count': n, 'type': 'VEC2'},
        {'bufferView': 0, 'byteOffset': 28, 'componentType': 5121, 'count': n, 'type': 'VEC4'},
        {'bufferView': 0, 'byteOffset': 32, 'componentType': 5121, 'normalized': True, 'count': n, 'type': 'VEC4'},
        {'bufferView': 1, 'componentType': 5125 if big else 5123, 'count': int(I.size), 'type': 'SCALAR'},
        {'bufferView': 2, 'componentType': 5126, 'count': len(m['IBM']), 'type': 'MAT4'},
    ]
    prim = doc['meshes'][0]['primitives'][0]
    prim['attributes'] = {'POSITION': 0, 'NORMAL': 1, 'TEXCOORD_0': 2, 'JOINTS_0': 3, 'WEIGHTS_0': 4}
    prim['indices'] = 5
    doc['skins'][0]['inverseBindMatrices'] = 6
    doc['images'] = [{'bufferView': 3, 'mimeType': 'image/jpeg'}]
    doc['buffers'] = [{'byteLength': len(out)}]
    js = json.dumps(doc, separators=(',', ':')).encode()
    while len(js) % 4: js += b' '
    glb = struct.pack('<III', 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(out))
    glb += struct.pack('<II', len(js), 0x4E4F534A) + js + struct.pack('<II', len(out), 0x004E4942) + bytes(out)
    open(path, 'wb').write(glb)
    return len(glb)


def add_joint(m, name, at, parent, turn=None):
    """A joint of the skin at `at` (its axes turned by `turn`, a rotation
    matrix, or the model's own), a child of the node of joint `parent`.
    Only its name and inverse bind matter to the app."""
    doc = m['doc']
    skin = doc['skins'][0]
    node = len(doc['nodes'])
    doc['nodes'].append({'name': name, 'translation': [float(v) for v in at]})
    pnode = skin['joints'][m['names'].index(parent)]
    doc['nodes'][pnode].setdefault('children', []).append(node)
    # Kept in world space by the app; the node's own translation is only for viewers.
    skin['joints'].append(node)
    m['names'].append(name)
    R = np.eye(3) if turn is None else np.asarray(turn, float)
    M = np.eye(4); M[:3, :3] = R.T; M[:3, 3] = -R.T @ np.asarray(at, float)
    m['IBM'] = np.concatenate([m['IBM'], M.T[None]], axis=0)
    return len(m['names']) - 1


# MARK: Measuring the hands

def smooth(a, b, x):
    u = np.clip((x - a) / (b - a), 0, 1)
    return u * u * (3 - 2 * u)


def hand_frame(pos, side):
    """Rows: across the knuckles toward the index, along the fingers, and
    their cross product; and the wrist."""
    wrist = pos[side + 'Hand']; knuckle = pos[side + 'HandMiddle1']
    y = knuckle - wrist; y /= np.linalg.norm(y)
    x = pos[side + 'HandIndex1'] - pos[side + 'HandPinky1']; x -= x.dot(y) * y; x /= np.linalg.norm(x)
    return wrist, np.stack([x, y, np.cross(x, y)])


def raster_mask(L, I, box, size=900, pad=0.06):
    """Which pixels the triangles cover, drawn flat on the hand's (x, y)."""
    x0, x1, y0, y1 = box
    span = max(x1 - x0, y1 - y0) * (1 + 2 * pad); cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    px = (L[:, 0] - cx) / span * size + size / 2; py = size / 2 - (L[:, 1] - cy) / span * size
    mask = np.zeros((size, size), bool)
    for a, b, c in I:
        xs = np.array([px[a], px[b], px[c]]); ys = np.array([py[a], py[b], py[c]])
        xa, xb = max(int(xs.min()), 0), min(int(np.ceil(xs.max())), size - 1)
        ya, yb = max(int(ys.min()), 0), min(int(np.ceil(ys.max())), size - 1)
        if xa > xb or ya > yb: continue
        gx, gy = np.meshgrid(np.arange(xa, xb + 1) + 0.5, np.arange(ya, yb + 1) + 0.5)
        d = (xs[1] - xs[0]) * (ys[2] - ys[0]) - (xs[2] - xs[0]) * (ys[1] - ys[0])
        if abs(d) < 1e-12: continue
        w1 = ((gx - xs[0]) * (ys[2] - ys[0]) - (xs[2] - xs[0]) * (gy - ys[0])) / d
        w2 = ((xs[1] - xs[0]) * (gy - ys[0]) - (gx - xs[0]) * (ys[1] - ys[0])) / d
        inside = (w1 >= -1e-6) & (w2 >= -1e-6) & (1 - w1 - w2 >= -1e-6)
        mask[ya:yb + 1, xa:xb + 1] |= inside
    col = lambda x: int((x - cx) / span * size + size / 2)
    row = lambda y: int(size / 2 - (y - cy) / span * size)
    return mask, col, row


def measure_hand(m, pos, main, side):
    """Each finger's joints (MCP, PIP, DIP, TIP), radius and axis, and the
    thumb's (CMC, MCP, IP, TIP), in model space."""
    P, I = m['P'], m['I']
    wrist, R = hand_frame(pos, side)
    hand = np.array([n.startswith(side + 'Hand') for n in main])
    L = (P - wrist) @ R.T
    axes = {}
    for f in FINGERS:
        S = L[np.array([n.startswith(side + 'Hand' + f) for n in main])]
        c = S.mean(0); u = np.linalg.svd(S - c)[2][0]
        axes[f] = (c, u if u[1] > 0 else -u)
    tri = hand[I].any(1)
    box = (float(L[hand, 0].min()), float(L[hand, 0].max()), float(L[hand, 1].min()), float(L[hand, 1].max()))
    mask, col, row = raster_mask(L, I[tri], box)

    def ax_x(f, y):
        c, u = axes[f]
        return c[0] + (y - c[1]) * u[0] / u[1]

    # Scanning down from the tips, the row where background stops showing
    # between two fingers' axes (closed for 2 mm on) is their crotch.
    crotch = {}
    for a, b in zip(FINGERS, FINGERS[1:]):
        top = min(axes[a][0][1] + 0.5 * (box[3] - axes[a][0][1]), axes[b][0][1] + 0.5 * (box[3] - axes[b][0][1]))
        y, closed, found = top, 0, None
        while y > 0.02:
            xa, xb = sorted((ax_x(a, y), ax_x(b, y)))
            r, ca, cb = row(y), col(xa), col(xb)
            gap = cb - ca >= 4 and (~mask[r, ca + 1:cb]).sum() >= 2
            closed = 0 if gap else closed + 1
            if closed * 0.0004 >= 0.002:
                found = y + closed * 0.0004; break
            y -= 0.0004
        crotch[(a, b)] = found
    # Each finger's own points: nearer its axis than any other's, out past the palm.
    dist = np.stack([np.linalg.norm((L - c) - np.outer((L - c) @ u, u), axis=1) for c, u in (axes[f] for f in FINGERS)])
    owner = np.argmin(dist, axis=0)
    out, scales = {}, []
    for k, f in enumerate(FINGERS):
        c, u = axes[f]
        web = float(np.mean([v for (a, b), v in crotch.items() if f in (a, b)]))
        t = (L - c) @ u
        mine = hand & (owner == k) & (L[:, 1] > 0.7 * web)
        tip_t = float(t[mine].max())
        p, mm, d = PHAL[f]
        web_t = (web - c[1]) / u[1]
        scale = (tip_t - web_t) / ((1 - WEB) * p + mm + d + PAD)
        mcp = web_t - WEB * p * scale
        ts = {'MCP': mcp, 'PIP': mcp + p * scale, 'DIP': mcp + (p + mm) * scale, 'TIP': tip_t}
        radius = float(np.percentile(dist[k][mine & (t > web_t)], 80))
        out[f] = {'joints': {j: wrist + R.T @ (c + v * u) for j, v in ts.items()},
                  'radius': radius, 'dir': R.T @ u}
        scales.append(scale)
    # The thumb: its tip is its points' furthest along the rig's own thumb
    # line; its joints by proportion back from there, the last turned to
    # end at its base by the wrist.
    scale = float(np.mean(scales))
    seeds = np.array([n.startswith(side + 'HandThumb') for n in main])
    d = pos[side + 'HandThumb4'] - pos[side + 'HandThumb2']; d /= np.linalg.norm(d)
    tip = P[seeds][np.argmax((P[seeds] - wrist) @ d)]
    near = seeds & (np.linalg.norm(P - tip, axis=1) < (THUMB[1] + THUMB[2] + PAD) * scale)
    c = P[near].mean(0); u = np.linalg.svd(P[near] - c)[2][0]
    if (tip - c) @ u < 0: u = -u
    ip = tip - (THUMB[2] + PAD) * scale * u
    mcp = ip - THUMB[1] * scale * u
    base = pos[side + 'HandThumb1']
    cmc = mcp + (base - mcp) / np.linalg.norm(base - mcp) * THUMB[0] * scale
    radius = float(np.percentile(np.linalg.norm((P[near] - c) - np.outer((P[near] - c) @ u, u), axis=1), 80))
    out['Thumb'] = {'joints': {'CMC': cmc, 'MCP': mcp, 'IP': ip, 'TIP': tip}, 'radius': radius, 'dir': u}
    out['frame'] = (wrist, R)
    out['crotch'] = {f'{a}-{b}': v for (a, b), v in crotch.items()}
    out['mm_per_unit'] = 1 / scale
    return out


# MARK: Weights along a chain

def along(P, chain):
    """For each point, its distance from a polyline and how far along it
    the nearest place is (0 at the first joint, negative before it)."""
    best = np.full(len(P), np.inf); s_best = np.zeros(len(P)); run = 0.0
    for a, b in zip(chain, chain[1:]):
        d = b - a; ln = np.linalg.norm(d); d = d / ln
        t = (P - a) @ d
        tc = np.clip(t, 0 if run > 0 else -np.inf, ln)
        dist = np.linalg.norm(P - (a + np.outer(tc, d)), axis=1)
        better = dist < best
        best[better] = dist[better]; s_best[better] = run + tc[better]
        run += ln
    return best, s_best


def chain_shares(s, lengths, blends):
    """How much of each point goes with each segment past each joint:
    cumulative smoothsteps over the joints, differenced."""
    marks = np.cumsum([0.0] + list(lengths[:-1]))
    past = [smooth(mk - b, mk + b, s) for mk, b in zip(marks, blends)]
    shares = []
    for k in range(len(past)):
        nxt = past[k + 1] if k + 1 < len(past) else 0
        shares.append(past[k] - nxt)
    return 1 - past[0], shares


# MARK: Posing a chain in the file

def rot(axis, angle):
    a = axis / np.linalg.norm(axis); c, s = math.cos(angle), math.sin(angle)
    K = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]])
    return np.eye(3) * c + s * K + (1 - c) * np.outer(a, a)


def chain_transforms(joints, axes, angles, start=None):
    """Rigid transforms (R, t) of each segment past each joint, each joint
    turning everything after it about where the joints before have moved
    it, its axis carried with them. `start` is a transform already applied
    before the first joint."""
    out = []
    R, t = (np.eye(3), np.zeros(3)) if start is None else start
    for j, ax, ang in zip(joints, axes, angles):
        Rj = rot(R @ ax, ang)
        pj = R @ j + t
        R = Rj @ R; t = Rj @ (t - pj) + pj
        out.append((R.copy(), t.copy()))
    return out


def blend_pose(P, N, w0, shares, transforms):
    """Linear blend: w0 stays, each share goes with its segment."""
    Q = P * w0[:, None]; M = N * w0[:, None]
    for w, (R, t) in zip(shares, transforms):
        Q += w[:, None] * (P @ R.T + t)
        M += w[:, None] * (N @ R.T)
    return Q, M / np.maximum(np.linalg.norm(M, axis=1, keepdims=True), 1e-9)


# MARK: The outfit's holds

# Angles (degrees) at the knuckle, middle and end joints of each finger, and
# at the thumb's base (across the palm, and in), middle and end joints.
HOLDS = {
    # Hooked, as he clutches his hair; a turn at the knuckles closes the fist.
    'korea': {'Right': {'fingers': (0, 88, 52), 'thumb': (34, 18, 34, 38)},
              'Left': {'fingers': (0, 88, 52), 'thumb': (34, 18, 34, 38)}},
    # The fork's handle in his right fist; the can round in his left.
    'barcelona': {'Right': {'fingers': (72, 92, 48), 'thumb': (40, 24, 34, 36)},
                  'Left': {'fingers': (38, 44, 20), 'thumb': (28, 10, 14, 10)}},
}
# The fist the app closes the Korea shirt's hands into: each finger's turn
# at its knuckle (degrees, index to little: a fist closes more toward the
# little finger), and the thumb's laid across the index and middle fingers'
# middle bones (found, `thumb_over`).
FIST = {'korea': (86, 92, 97, 102)}


def kabsch(A, B, w):
    """The rotation taking the vectors A (rows) nearest to B, weighted."""
    H = (A * w[:, None]).T @ B
    U, _, Vt = np.linalg.svd(H)
    d = np.sign(np.linalg.det(Vt.T @ U.T))
    return Vt.T @ np.diag([1, 1, d]) @ U.T


def thumb_over(hand, into, chains, posed, radius):
    """The thumb's turn about its base that lays its last two joints over
    the middle bones of the index and middle fingers in the fist, on the
    outside (the way the palm faces), as a fist holds it."""
    cmc = chains['Thumb'][0]
    ip, tip = posed['Thumb'][2], posed['Thumb'][3]
    r_t = radius['Thumb']
    def over(f, k=0.5):
        pip, dip = posed[f + 'Fist'][1], posed[f + 'Fist'][2]
        return pip + k * (dip - pip) + into * (radius[f] + 0.85 * r_t)
    target_ip, target_tip = over('Index', 0.35), over('Middle', 0.55)
    A = np.stack([ip - cmc, tip - cmc]); B = np.stack([target_ip - cmc, target_tip - cmc])
    R = kabsch(A, B, np.array([1.0, 1.4]))
    miss = [float(np.linalg.norm(R @ a + cmc - (b + cmc))) for a, b in zip(A, B)]
    return R, miss


def reinforce(m, outfit, report, holds_override=None):
    pos = joint_positions(m)
    names = m['names']
    main_j = m['J'][np.arange(len(m['J'])), m['W'].argmax(1)]
    main = np.array([names[j].replace('mixamorig:', '') for j in main_j])
    P, N = m['P'].copy(), m['N'].copy()
    J, W = m['J'], m['W']
    newP, newN = P.copy(), N.copy()
    fist = FIST.get(outfit)
    report['hands'] = {}
    added = {}
    for side in ('Right', 'Left'):
        hand = measure_hand(m, pos, main, side)
        wrist, R = hand['frame']
        palm = R[2]
        hand_j = names.index('mixamorig:' + side + 'Hand')
        mine = {k for k, n in enumerate(names) if n.startswith('mixamorig:' + side + 'Hand')}
        held = np.array([sum(W[i, k] for k in range(4) if J[i, k] in mine) for i in range(len(P))])
        idx = np.where(held > 1e-4)[0]
        X = P[idx]
        # Which way the palm faces: the thumb's tip lies on that side of the
        # knuckles. (The app's hand frame says the same: -z on the near
        # hand, +z on the far.)
        tip_side = (hand['Thumb']['joints']['TIP'] - hand['Index']['joints']['MCP']) @ palm
        into = palm if tip_side > 0 else -palm
        chains = {f: [hand[f]['joints'][k] for k in ('MCP', 'PIP', 'DIP', 'TIP')] for f in FINGERS}
        chains['Thumb'] = [hand['Thumb']['joints'][k] for k in ('CMC', 'MCP', 'IP', 'TIP')]
        order = FINGERS + ['Thumb']
        radius = {f: hand[f]['radius'] for f in order}
        # How near each point is to each finger and the thumb, soft.
        dist, s = {}, {}
        for f, ch in chains.items():
            dist[f], s[f] = along(X, ch)
        D = np.stack([dist[f] / radius[f] for f in order])
        prox = np.exp(-(D - D.min(0)) / 0.35); prox /= prox.sum(0)
        holds = (holds_override or HOLDS[outfit])[side]
        # Bend each finger and the thumb into the hold, in the file.
        Q = np.zeros_like(X); M = np.zeros_like(X)
        share, axis, posed = {}, {}, {}
        for k, f in enumerate(order):
            ch = chains[f]; r = radius[f]
            lengths = [np.linalg.norm(b - a) for a, b in zip(ch, ch[1:])]
            blends = [1.6 * r, 0.55 * r, 0.45 * r] if f == 'Thumb' else [0.75 * r, 0.45 * r, 0.4 * r]
            w0, shares = chain_shares(s[f], lengths, blends)
            # Across the finger, so that a turn the right way takes it toward the palm.
            dirn = (ch[-1] - ch[0]) / np.linalg.norm(ch[-1] - ch[0])
            ax = np.cross(dirn, into); ax /= np.linalg.norm(ax)
            axis[f] = ax
            if f == 'Thumb':
                a_cmc, a_in, a_mcp, a_ip = [math.radians(v) for v in holds['thumb']]
                # At its base the thumb comes across the palm and in toward the index.
                across = hand['Index']['joints']['MCP'] - ch[0]; across /= np.linalg.norm(across)
                if np.cross(across, dirn) @ into < 0: across = -across
                toward = np.cross(dirn, hand['Index']['joints']['MCP'] - ch[0]); toward /= np.linalg.norm(toward)
                base = rot(toward, a_in) @ rot(across, a_cmc)
                first = (base, ch[0] - base @ ch[0])
                tf = [first] + chain_transforms(ch[1:3], [ax, ax], [a_mcp, a_ip], start=first)
            else:
                tf = chain_transforms(ch[:3], [ax, ax, ax], [math.radians(v) for v in holds['fingers']])
            q, n = blend_pose(X, N[idx], w0, shares, tf)
            Q += prox[k][:, None] * q; M += prox[k][:, None] * n
            share[f] = prox[k] * (1 - w0)       # how much of each point goes past the first joint
            # The chain's joints as the hold leaves them.
            posed[f] = [ch[0]] + [tf[j][0] @ ch[j + 1] + tf[j][1] for j in range(3)]
        newP[idx] = Q
        newN[idx] = M / np.maximum(np.linalg.norm(M, axis=1, keepdims=True), 1e-9)
        entry = {
            'mm_per_unit': round(hand['mm_per_unit'], 1),
            'crotches': {k: round(v, 4) for k, v in hand['crotch'].items()},
            'joints': {f: {k: [round(float(c), 5) for c in v] for k, v in hand[f]['joints'].items()} for f in order},
            'radius': {f: round(radius[f], 4) for f in order},
            'palm_toward': [round(float(c), 3) for c in into],
        }
        # The fist (Korea): each finger's turn at its knuckle, and the
        # thumb's at its base laid over the fingers it closes on. Each is
        # a joint of its own where the finger turns ("gamst:RightIndex"),
        # and the same joint as the fist turns it ("gamst:RightIndexFist").
        runtime = {}
        if fist:
            for f, deg in zip(FINGERS, fist):
                Rf = rot(axis[f], math.radians(deg))
                mcp = chains[f][0]
                runtime[f] = (mcp, Rf)
                posed[f + 'Fist'] = [mcp + Rf @ (p - mcp) for p in posed[f]]
            Rt, miss = thumb_over(hand, into, chains, posed, radius)
            runtime['Thumb'] = (chains['Thumb'][0], Rt)
            angle = math.degrees(math.acos(max(-1, min(1, (np.trace(Rt) - 1) / 2))))
            entry['fist'] = {'fingers': list(fist), 'thumb_turn_deg': round(angle, 1),
                             'thumb_miss': [round(v, 4) for v in miss]}
            for f, (at, Rf) in runtime.items():
                jn = f'gamst:{side}{f}'
                added[jn] = add_joint(m, jn, at, 'mixamorig:' + side + 'Hand')
                added[jn + 'Fist'] = add_joint(m, jn + 'Fist', at, 'mixamorig:' + side + 'Hand', turn=Rf)
        report['hands'][side] = entry
        # Weights: the hand's share of each point stays with the hand except
        # what goes past a joint the app turns, which goes to that joint.
        for row, i in enumerate(idx):
            h = held[i]
            weights = {}
            for k in range(4):
                if W[i, k] > 0 and J[i, k] not in mine:
                    weights[J[i, k]] = weights.get(J[i, k], 0) + W[i, k]
            rest = h
            for f in runtime:
                part = h * share[f][row]
                if part > 1e-4:
                    weights[added[f'gamst:{side}{f}']] = part; rest -= part
            weights[hand_j] = weights.get(hand_j, 0) + max(0.0, rest)
            top = sorted(weights.items(), key=lambda kv: -kv[1])[:4]
            tot = sum(v for _, v in top) or 1
            J[i] = [k for k, _ in top] + [0] * (4 - len(top))
            W[i] = [v / tot for _, v in top] + [0] * (4 - len(top))
    m['P'], m['N'] = newP, newN
    report['added'] = {k: int(v) for k, v in added.items()}
    return m


if __name__ == '__main__':
    src, dst, rep, outfit = sys.argv[1:5]
    override = json.loads(sys.argv[5]) if len(sys.argv) > 5 else None
    m = read_glb(src)
    report = {'source': src, 'outfit': outfit}
    reinforce(m, outfit, report, override)
    size = write_glb(m, dst)
    report['bytes'] = size
    json.dump(report, open(rep, 'w'), indent=1)
    print(json.dumps({k: report[k] for k in ('outfit', 'bytes', 'added')}))
