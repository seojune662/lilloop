# Turn one of Tripo's rigged four-legged animals (plain GLB) into the app's
# bound model, the way prep.py did it for the ginger kitten, but for any of
# the seven animals: one small config per animal (quad_config.json) and
# geometric weights from landmarks, so Tripo's irregular limbs matter only
# for where the joints are and which part is the head, the ears or the tail.
#
#   python3.13 -I prep_quad.py tools_dir config.json actor in.glb out.glb [debug_dir]
#
# Output, in app axes (x ahead, y up, z the near side when it faces right)
# and body heights:
#  - the mesh, its head straightened and its legs set square, standing on y = 0;
#  - weights on the app's own bones (Artwork/Skin.swift `Bone`): the trunk's
#    vertebra bands cloth0..16, neck, head, earL/R, tail0..11, the legs;
#  - bind frames in the rig's conventions (Quadruped.pose);
#  - weightless `mark.*` joints that QuadrupedFigure.Fit reads;
#  - the colour texture as a JPEG.
import sys, json, os, struct, heapq, subprocess, tempfile
sys.path.insert(0, sys.argv[1])
import numpy as np
import gl, splat

cfg_all = json.load(open(sys.argv[2]))
actor = sys.argv[3]
C = dict(cfg_all.get('_defaults', {})); C.update(cfg_all[actor])
src, out = sys.argv[4], sys.argv[5]
dbg = sys.argv[6] if len(sys.argv) > 6 else None
if dbg: os.makedirs(dbg, exist_ok=True)
def log(*a): print(*a, file=sys.stderr)

j, binb = gl.load(src)
prim = j['meshes'][0]['primitives'][0]; A = prim['attributes']
P = gl.acc(j, binb, A['POSITION']).astype(np.float64)
N = gl.acc(j, binb, A['NORMAL']).astype(np.float64)
T = gl.acc(j, binb, A['TEXCOORD_0']).astype(np.float64)
Jt = gl.acc(j, binb, A['JOINTS_0']).astype(np.int64)
Wt = gl.acc(j, binb, A['WEIGHTS_0']).astype(np.float64)
I = gl.acc(j, binb, prim['indices']).reshape(-1).astype(np.int64)
skin = j['skins'][0]
names = [j['nodes'][n].get('name', '').replace('tripo::', '') for n in skin['joints']]
IBM = gl.acc(j, binb, skin['inverseBindMatrices']).reshape(-1, 4, 4).transpose(0, 2, 1)
jp = np.linalg.inv(IBM)[:, :3, 3].copy()
nV, nJ = len(P), len(names)
Wt = Wt / Wt.sum(1, keepdims=True)
Wfull = np.zeros((nV, nJ))
for k in range(4): np.add.at(Wfull, (np.arange(nV), Jt[:, k]), Wt[:, k])
tri = I.reshape(-1, 3)
mat0 = j['materials'][0]
tex_src = j['textures'][mat0['pbrMetallicRoughness']['baseColorTexture']['index']]['source']
tex_bytes, tex_mime = gl.image_bytes(j, binb, tex_src)
tex_small = splat.read_image(tex_bytes, tex_mime, 512)

XF = [np.eye(3), np.zeros(3)]     # Tripo's axes to where the model is now
def joint(spec):
    """A Tripo joint by name, or a point given outright (in Tripo's axes)."""
    if isinstance(spec, str): return jp[names.index(spec)].copy()
    if spec and spec[0] == 'mix':         # part way from one to another
        a_, b_ = joint(spec[1]), joint(spec[2])
        return a_ + spec[3] * (b_ - a_)
    if spec and spec[0] == 'low':         # the middle of the lowest points near (x, z)
        c_ = XF[0] @ np.array([spec[1], 0, spec[2]], float) + XF[1]
        near_ = (np.linalg.norm((P - c_)[:, [0, 2]], axis=1) < spec[3]) & (P[:, 1] < spec[4] if len(spec) > 4 else P[:, 1] < 0.05)
        q_ = P[near_].mean(0); q_[1] = P[near_, 1].min() + 0.01
        return q_
    return XF[0] @ np.array(spec, float) + XF[1]
def group(specs):
    """The share of each point Tripo gives to a list of its joints."""
    idx = [names.index(s) for s in specs if s in names]
    return Wfull[:, idx].sum(1) if idx else np.zeros(nV)
def smooth01(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1); return t * t * (3 - 2 * t)

# The welded surface: the texture's seams cut the file's triangles apart.
key = np.round(P / 1e-5).astype(np.int64)
_, weld = np.unique(key, axis=0, return_inverse=True); weld = weld.reshape(-1)
nW = weld.max() + 1
wt = weld[tri]
E = np.unique(np.sort(np.concatenate([wt[:, [0, 1]], wt[:, [1, 2]], wt[:, [2, 0]]]), 1), axis=0)
E = E[E[:, 0] != E[:, 1]]

# ---------- 1. Axes: ahead from hip to shoulder, level; z the animal's right.
legs_cfg = C['legs']    # {'fore': {'R': [...], 'L': [...]}, 'hind': {...}}, Tripo's own sides
def chain_pts(front, sd):
    spec = legs_cfg['fore' if front else 'hind'][sd]
    return None if spec in (None, 'mirror') else [joint(s) for s in spec]
tops = {}
for front in (True, False):
    for sd in ('R', 'L'):
        c = chain_pts(front, sd)
        if c is not None: tops[(front, sd)] = c[0]
# A pair with one side mirrored: its partner's top across the model's own
# middle, or the pair's mean would turn 'ahead' toward the side it has.
zmid = 0.5 * (P[:, 2].min() + P[:, 2].max())
for front in (True, False):
    for sd, other in (('R', 'L'), ('L', 'R')):
        if (front, sd) not in tops and (front, other) in tops:
            q = tops[(front, other)].copy(); q[2] = 2 * zmid - q[2]
            tops[(front, sd)] = q
hipM = np.mean([p for (fr, _), p in tops.items() if not fr], 0)
shM = np.mean([p for (fr, _), p in tops.items() if fr], 0)
f = shM - hipM; f[1] = 0; f /= np.linalg.norm(f)
if C.get('turn_deg'):
    a = np.radians(C['turn_deg']); c_, s_ = np.cos(a), np.sin(a)
    f = np.array([c_ * f[0] + s_ * f[2], 0, -s_ * f[0] + c_ * f[2]])
up = np.array([0., 1., 0.])
side = np.cross(f, up)
R0 = np.stack([f, up, side])
P = P @ R0.T; N = N @ R0.T; jp = jp @ R0.T
# The legs centred across the body.
ztops = []
for front in (True, False):
    for sd in ('R', 'L'):
        c = chain_pts(front, sd)
        if c is not None: ztops.append(c[0][2])
zc = float(np.mean([z for z in ztops])) if len(ztops) == 4 else 0.0
if len(ztops) < 4:
    # a pair with one side mirrored: centre on the pairs that have both
    pairs = []
    for front in (True, False):
        cR, cL = chain_pts(front, 'R'), chain_pts(front, 'L')
        if cR is not None and cL is not None: pairs.append((cR[0][2] + cL[0][2]) / 2)
    zc = float(np.mean(pairs)) if pairs else float(np.median(P[:, 2]))
P[:, 2] -= zc; jp[:, 2] -= zc
XF = [R0, np.array([0, 0, -zc])]
log('axes: ahead', np.round(f, 3).tolist(), 'centre z', round(zc, 4))
right_z = [chain_pts(fr, 'R')[0][2] for fr in (True, False) if chain_pts(fr, 'R') is not None]
log('  the animal\'s right (near) side tops at z', np.round(right_z, 3).tolist())

# ---------- 2. Regions Tripo's weights tell apart well: head, ears, tail.
m_head = group(C['head_joints'])
m_tail = group(C.get('tail_joints', []))
H = joint(C['head_pivot']) if 'head_pivot' in C else None
ear_specs = C.get('ear_joints') or []
m_ears_tripo = group(sum(ear_specs, []))
m_hn = np.clip(m_head + m_ears_tripo, 0, 1)
fore_tops = [c[0] for c in (chain_pts(True, 'R'), chain_pts(True, 'L')) if c is not None]
S = np.mean(fore_tops, 0); S[2] = 0.0
if H is None:
    hv = P[m_head > 0.6]
    H = np.array([np.percentile(hv[:, 0], 20), np.median(hv[:, 1]), 0.0])
H[2] = 0.0 if C.get('head_pivot_mid', True) else H[2]

def neck_u(Q):
    d = H - S
    return (Q - S) @ d / (d @ d)

# ---------- 3. The head straightened: the face to look ahead, over the chest.
def rot_y(a):
    c_, s_ = np.cos(a), np.sin(a)
    return np.array([[c_, 0, s_], [0, 1, 0], [-s_, 0, c_]])
skull = (m_hn > 0.6) & (neck_u(P) > 0.85)
yaw = 0.0
if C.get('straighten', True):
    pts = P[skull]
    rng = np.random.default_rng(1)
    sub = pts[rng.choice(len(pts), min(700, len(pts)), replace=False)]
    ref = pts[rng.choice(len(pts), min(2500, len(pts)), replace=False)]
    def score(th, piv):
        n = np.array([-np.sin(th), 0, np.cos(th)])
        q = sub - 2 * ((sub - piv) @ n)[:, None] * n
        d2 = ((q[:, None, :] - ref[None, :, :]) ** 2).sum(-1)
        return np.sqrt(d2.min(1)).mean()
    # the plane of symmetry: through the skull's middle, turned by th
    piv = pts.mean(0)
    if C.get('head_yaw') is not None:
        yaw = np.radians(C['head_yaw'])
    else:
        ths = np.radians(np.arange(-88, 89, 2.0))
        sc = [score(t, piv) for t in ths]
        t0 = ths[int(np.argmin(sc))]
        fine = t0 + np.radians(np.arange(-2, 2.01, 0.25))
        yaw = fine[int(np.argmin([score(t, piv) for t in fine]))]
        # The plane's normal is along the face either way: pick the sense
        # in which the face (the skull's far end from the neck) is ahead.
    log('head yaw %.1f deg (symmetry)' % np.degrees(yaw))
    # Tripo's whiskers folded away (as prep.py did for the kitten): they
    # hang from the muzzle like a beard, as thick as the fur spikes, and
    # Tripo often gives them to the neck, so the head would turn without
    # them. Seen with the face turned ahead, what of the lower face stands far
    # out of the skull's ellipsoid, off the midline, is folded back onto the
    # nearest point of the surface it grows from, and goes with the head.
    if 'whiskers' in C:
        wc = C['whiskers']
        sc_pre = C['height'] / (P[:, 1].max() - P[:, 1].min())
        wcen = np.median(pts, 0)
        cy, sy = np.cos(yaw), np.sin(yaw)
        d0 = P - wcen
        Q = np.stack([cy * d0[:, 0] + sy * d0[:, 2], d0[:, 1], -sy * d0[:, 0] + cy * d0[:, 2]], 1)
        Qs = Q[skull]
        wrad = np.percentile(np.abs(Qs - np.median(Qs, 0)), wc.get('pct', 92), axis=0)
        qc = np.median(Qs, 0)
        wq = (Q - qc) / wrad
        outside = np.sqrt((wq * wq).sum(1)) - 1
        wtip = Qs[np.argmax(Qs[:, 0] - 0.6 * np.abs(Qs[:, 2] - qc[2]))]
        whisk = (outside > wc.get('out', 0.12)) & (outside < wc.get('reach', 2.5)) \
            & (Q[:, 1] < wtip[1] + wc.get('up', 0.02) / sc_pre) \
            & (Q[:, 1] > qc[1] - wc.get('below', 1.6) * wrad[1]) \
            & (np.abs(Q[:, 2] - qc[2]) > wc.get('mid', 0.02) / sc_pre) \
            & (Q[:, 0] > qc[0] + wc.get('ahead', -0.02) / sc_pre) & (m_hn > wc.get('hn', -1.0))
        ww = np.zeros(nW, bool); ww[weld[whisk]] = True
        adj_w = [[] for _ in range(nW)]
        for a_, b_ in E: adj_w[a_].append(b_); adj_w[b_].append(a_)
        src_w = -np.ones(nW, int)
        from collections import deque
        dq = deque()
        for v in np.where(ww)[0]:
            for u_ in adj_w[v]:
                if not ww[u_] and src_w[u_] < 0: src_w[u_] = u_; dq.append(u_)
        while dq:
            u_ = dq.popleft()
            for v in adj_w[u_]:
                if ww[v] and src_w[v] < 0: src_w[v] = src_w[u_]; dq.append(v)
        wpos = np.zeros((nW, 3)); np.add.at(wpos, weld, P); wcnt = np.bincount(weld, minlength=nW); wpos /= wcnt[:, None]
        whn = np.zeros(nW); np.maximum.at(whn, weld, m_hn)
        whd = np.zeros(nW); np.maximum.at(whd, weld, m_head)
        roots_w = src_w[weld[whisk]]; ok_w = roots_w >= 0; idx_w = np.where(whisk)[0]
        P[idx_w[ok_w]] = wpos[roots_w[ok_w]]
        m_hn[idx_w[ok_w]] = whn[roots_w[ok_w]]; m_head[idx_w[ok_w]] = whd[roots_w[ok_w]]
        lone = idx_w[~ok_w]
        if len(lone):     # a piece on its own: drawn in to the skull, with the head
            P[lone] = wcen + (P[lone] - wcen) / (1 + outside[lone, None]); m_hn[lone] = 1.0
        log('whiskers folded: %d points (%d on their own), skull radii %s' % (whisk.sum(), len(lone), np.round(wrad * sc_pre, 3).tolist()))
    u = neck_u(P)
    w = smooth01(C.get('twist_from', 0.25), 1.0, u) * np.clip(m_hn * 1.4, 0, 1)
    # A twist about the vertical through each point's own place on the
    # neck's line, all of it at the skull: no shear along the neck.
    piv_pts = S + np.clip(u, 0, 1)[:, None] * (H - S)[None, :]
    ang = yaw * w
    c_, s_ = np.cos(ang), np.sin(ang)
    d = P - piv_pts
    P = piv_pts + np.stack([c_ * d[:, 0] + s_ * d[:, 2], d[:, 1], -s_ * d[:, 0] + c_ * d[:, 2]], 1)
    dn = N
    N = np.stack([c_ * dn[:, 0] + s_ * dn[:, 2], dn[:, 1], -s_ * dn[:, 0] + c_ * dn[:, 2]], 1)
    # Joints of the head with it.
    hidx = [names.index(s) for s in C['head_joints'] + sum(ear_specs, []) if s in names]
    for k in hidx:
        uk = neck_u(jp[k][None])[0]; wk = smooth01(C.get('twist_from', 0.25), 1.0, uk)
        pk = S + np.clip(uk, 0, 1) * (H - S); a = yaw * wk
        jp[k] = pk + rot_y(-a).T @ (jp[k] - pk) if False else pk + np.array([np.cos(a) * (jp[k] - pk)[0] + np.sin(a) * (jp[k] - pk)[2], (jp[k] - pk)[1], -np.sin(a) * (jp[k] - pk)[0] + np.cos(a) * (jp[k] - pk)[2]])
    # Over the middle of the chest.
    skull_z = np.median(P[skull, 2])
    shift = -skull_z * w * C.get('centre_head', 1.0)
    P[:, 2] += shift
    for k in hidx: jp[k][2] -= skull_z * C.get('centre_head', 1.0)
    log('head shifted across by %.3f' % -skull_z)
N /= np.linalg.norm(N, axis=1, keepdims=True)

# ---------- 4. Scale: the top of the animal where the code-built one has it.
top_now = P[:, 1].max() - P[:, 1].min()     # Tripo's models stand on y = 0
scale = C['height'] / top_now
FOOT = C['foot']                  # Quadruped.footHeight, body heights
FOOTm = FOOT / scale              # in the model's units until it is scaled
SIDE_STEP = 0.029 / scale         # the rig puts the near paw ahead by this, the far one back
log('scale %.4f (top %.3f -> %.3f)' % (scale, top_now, C['height']))

# ---------- 5. The legs: joints in the model as Tripo placed them, then
# the square stance the rig stands in, each pair alike.
orig = {}
for front in (True, False):
    for sd in ('R', 'L'):
        orig[(front, sd)] = chain_pts(front, sd)
for front in (True, False):
    for sd, other in (('R', 'L'), ('L', 'R')):
        if orig[(front, sd)] is None:
            o = [p.copy() for p in orig[(front, other)]]
            for p in o: p[2] = -p[2]
            # moved along the body to where this leg's paw is
            orig[(front, sd)] = ('mirror', o)
# A mirrored leg's own paw: the lowest points on its side, near where its
# partner's paw would be.
for key_, val in list(orig.items()):
    if isinstance(val, tuple):
        o = val[1]
        front, sd = key_
        zs = 1.0 if sd == 'R' else -1.0
        low = (P[:, 1] < FOOTm * 2.0) & (zs * P[:, 2] > 0) & (np.abs(P[:, 0] - o[-1][0]) < 0.25)
        dx = (np.median(P[low, 0]) - o[-1][0]) if low.any() else 0.0
        orig[key_] = [p + np.array([dx, 0, 0]) for p in o]
        log('leg', key_, 'mirrored from its partner, moved', round(float(dx), 3))

# Where each paw's sole is and the toe point the rig keeps footHeight over it.
def sole_of(chain):
    a, toe = chain[2], chain[3]
    near = (np.linalg.norm((P - toe)[:, [0, 2]], axis=1) < C.get('paw_reach', 0.08)) & (P[:, 1] < a[1] + 0.02)
    return P[near, 1].min() if near.any() else 0.0
def toe_point(front, chain):
    a, toe = chain[2], chain[3]
    s = sole_of(chain)
    if front and C.get('fore_toe', 'wrist') == 'wrist':
        return np.array([a[0] + 0.002 / scale, s + FOOTm, a[2]])
    return np.array([toe[0], s + FOOTm, toe[2]])
legs = {}
for (front, sd), c in orig.items():
    T0, K0, A0 = c[0], c[1], c[2]
    # A paw off the ground (a step in the model's pose): its toe point given outright.
    given = C.get('toe_pts', {}).get(('fore_' if front else 'hind_') + sd)
    toe = joint(given) if given is not None else toe_point(front, c)
    legs[(front, sd)] = dict(T=T0, K=K0, A=A0, toe=toe, joint_toe=c[3])

def hinge(a, b, l1, l2, pole, give=0.035):
    """Skeleton.hinge, in a leg's own plane (x ahead, y up)."""
    delta = b - a; length = max(1e-4, np.linalg.norm(delta)); axis = delta / length
    full = l1 + l2; soft = give * full; firm = full - soft
    reach = firm + soft * (1 - np.exp((firm - length) / soft)) if length > firm else length
    dd = min(full - 1e-5, max(abs(l1 - l2) + 1e-5, reach))
    x = (l1 * l1 - l2 * l2 + dd * dd) / (2 * dd)
    y = np.sqrt(max(0, l1 * l1 - x * x)) * pole
    return a + axis * (x * length / dd) + np.array([-axis[1], axis[0]]) * y

targets = {}
fits = {}
for front in (True, False):
    LR, LL = legs[(front, 'R')], legs[(front, 'L')]
    def lens(L): return (np.linalg.norm(L['K'] - L['T']), np.linalg.norm(L['A'] - L['K']), np.linalg.norm(L['toe'] - L['A']))
    l = (np.array(lens(LR)) + np.array(lens(LL))) / 2
    def ang(L): return np.arctan2(L['toe'][0] - L['A'][0], L['A'][1] - L['toe'][1])
    key_ = 'fore' if front else 'hind'
    a = C.get('ankle_' + key_)
    a = np.radians(a) if a is not None else (ang(LR) + ang(LL)) / 2
    Tm = (LR['T'] + np.array([1, 1, -1]) * LL['T']) / 2      # the right one's place, the pair's mean
    spread = abs(Tm[2]) * C.get('spread_' + key_, 1.0)
    mode = C.get('toes', 'under')
    if mode == 'own':
        off = ((LR['toe'][0] - LR['T'][0]) + (LL['toe'][0] - LL['T'][0])) / 2
    else:
        off = 0.0
    if C.get('toe_' + key_) is not None: off = C['toe_' + key_] / scale
    fits[key_] = dict(l=l, a=a, spread=spread, off=off, top=Tm.copy())
    for sd, zs in (('R', 1.0), ('L', -1.0)):
        Tt = np.array([Tm[0], Tm[1], zs * spread])
        # Quadruped.pose: at rest a toe is 0.014 ahead of its joint, the near
        # one 0.029 further, the far one 0.029 back.
        toe = np.array([Tt[0] + off + (0.014 + zs * 0.029) / scale, FOOTm, Tt[2]])
        ank2 = np.array([toe[0] - l[2] * np.sin(a), toe[1] + l[2] * np.cos(a)])
        k2 = hinge(np.array([Tt[0], Tt[1]]), ank2, l[0], l[1], -1.0 if front else 1.0)
        targets[(front, sd)] = dict(T=Tt, K=np.array([k2[0], k2[1], Tt[2]]), A=np.array([ank2[0], ank2[1], Tt[2]]), toe=toe)
        got = np.linalg.norm(targets[(front, sd)]['K'] - Tt)
        if abs(got - l[0]) > 0.002 * l[0]:
            log('  note: %s %s thigh %.4f of %.4f (the rig would stretch it)' % (key_, sd, got, l[0]))
    log('%s: lengths %s ankle %.1f deg spread %.3f toe offset %.3f' % (key_, np.round(l * scale, 3).tolist(), np.degrees(a), spread * scale, off * scale))

# ---------- 6. Weights on our bones, on the model as it stands now.
nb, ntail = 17, 12
bones = ['cloth%d' % k for k in range(nb)] + ['neck', 'head', 'earL', 'earR'] + \
    ['tail%d' % k for k in range(ntail)] + \
    ['armL', 'armR', 'elbowL', 'elbowR', 'wristL', 'wristR', 'handL', 'handR',
     'thighL', 'thighR', 'calfL', 'calfR', 'shinL', 'shinR', 'footL', 'footR']
bi = {b: k for k, b in enumerate(bones)}
Wa = np.zeros((nV, len(bones)))
leg_bones = {(True, 'R'): ('armL', 'elbowL', 'wristL', 'handL'), (True, 'L'): ('armR', 'elbowR', 'wristR', 'handR'),
             (False, 'R'): ('thighL', 'calfL', 'shinL', 'footL'), (False, 'L'): ('thighR', 'calfR', 'shinR', 'footR')}

# 6a. The legs, by where each point is along each leg's line of joints.
def along_chain(Q, pts):
    """For each point, the nearest place on the polyline pts: (segment, t, distance)."""
    best = np.full(len(Q), np.inf); seg = np.zeros(len(Q), int); tt = np.zeros(len(Q))
    for k in range(len(pts) - 1):
        a, b = pts[k], pts[k + 1]; d = b - a
        t = np.clip((Q - a) @ d / (d @ d), 0 if k > 0 else -0.6, 1 if k < len(pts) - 2 else 2.0)
        dist = np.linalg.norm(Q - (a + t[:, None] * d), axis=1)
        m = dist < best
        best[m] = dist[m]; seg[m] = k; tt[m] = t[m]
    return seg, tt, best
not_leg = np.clip(m_head + m_tail, 0, 1)
leg_info = {}
for key_, L in legs.items():
    pts = [L['T'], L['K'], L['A'], L['toe'], L['toe'] + np.array([0.0, -FOOTm * 1.2, 0])]
    seg, t, dist = along_chain(P, pts)
    leg_info[key_] = (seg, t, dist)
# Each leg's girth from below its knee or elbow, where it stands apart.
dist_all = np.stack([leg_info[k][2] for k in legs], 1)
nearest = np.argmin(dist_all, 1)
keys = list(legs.keys())
radius = {}
for n_, key_ in enumerate(keys):
    seg, t, dist = leg_info[key_]
    L = legs[key_]
    # the lower half of the shank, below any belly
    low = (nearest == n_) & (seg == 1) & (t > 0.5) & (not_leg < 0.5) & (P[:, 1] < (L['K'][1] + L['A'][1]) / 2)
    r_low = np.percentile(dist[low], 85) if low.sum() > 20 else 0.03 / scale
    radius[key_] = r_low
for front in (True, False):
    r = min(radius[(front, 'R')], radius[(front, 'L')], C.get('max_girth', 0.06) / scale)
    radius[(front, 'R')] = radius[(front, 'L')] = r
    log('fore' if front else 'hind', 'lower radius %.3f' % (r * scale))
for n_, key_ in enumerate(keys):
    front, sd = key_
    seg, t, dist = leg_info[key_]
    r_low = radius[key_]
    # Girth allowed along the leg: wide at the top (the thigh or the upper
    # arm in the body), the measured girth below.
    r_top = min(r_low * C.get('top_girth_' + ('fore' if front else 'hind'), 2.2), C.get('max_top_girth', 0.11) / scale)
    s_par = seg + t   # 0 at the top, 1 at the knee, 2 at the ankle, 3 at the toe point
    r_allow = np.where(seg == 0, r_top + (r_low * 1.35 - r_top) * np.clip(t, 0, 1), r_low * 1.35)
    member = smooth01(r_allow * 1.35, r_allow * 0.9, dist) * (nearest == n_) * (1 - not_leg)
    # Low down, below its ankle, whatever is nearest this leg is its paw.
    ay = legs[key_]['A'][1]
    member = np.maximum(member, smooth01(ay * 1.15, ay * 0.75, P[:, 1]) * (nearest == n_) * (1 - not_leg))
    # The top of each leg goes with the body: Tripo's or ours, the haunch
    # and the shoulder swing out of the trunk if the thigh takes them.
    lo, hi = C.get('keep_' + ('fore' if front else 'hind'), [-0.15, 0.25] if front else [0.0, 0.45])
    member *= smooth01(lo, hi, np.where(seg == 0, t, 1.0))
    up_, mid_, end_, paw_ = leg_bones[key_]
    L = legs[key_]
    # Between the parts of the leg: shared across each joint.
    bw = C.get('joint_blend', 0.12)
    knee_s = 1.0; ankle_s = 2.0
    w_up = 1 - smooth01(knee_s - bw * 1.5, knee_s + bw, s_par)
    w_mid = smooth01(knee_s - bw * 1.5, knee_s + bw, s_par) * (1 - smooth01(ankle_s - bw, ankle_s + bw, s_par))
    w_end = smooth01(ankle_s - bw, ankle_s + bw, s_par)
    # The paw itself: below the toe point and a little above it.
    toe_y = L['toe'][1]
    if C.get('plantigrade_' + ('fore' if front else 'hind'), False):
        w_paw = smooth01(0.55, 0.95, np.where(seg >= 2, np.where(seg == 2, t, 1.0), 0.0))
    else:
        w_paw = smooth01(toe_y + 0.9 * FOOTm, toe_y + 0.15 * FOOTm, P[:, 1]) * (s_par > 1.5)
    w_end2 = w_end * (1 - w_paw); w_paw = w_end * w_paw
    for b, w in ((up_, w_up), (mid_, w_mid), (end_, w_end2), (paw_, w_paw)):
        Wa[:, bi[b]] += member * w
leg_total = Wa.sum(1)

# 6b. Head, neck and ears.
u = neck_u(P)
ears = C.get('ear_joints')
m_ear = [np.zeros(nV), np.zeros(nV)]
ear_base = [None, None]
if ears:
    for k_, spec in enumerate(ears):
        m_ear[k_] = group(spec)
        ear_base[k_] = jp[names.index(spec[0])].copy()
elif C.get('ear_cut') is not None:
    hv = (m_head > 0.5)
    top = P[hv, 1].max()
    cut = top - C['ear_cut'] / scale
    band = C.get('ear_band', 0.012) / scale
    for k_, zs in enumerate((1.0, -1.0)):
        sidem = hv & (zs * P[:, 2] > C.get('ear_gap', 0.005) / scale) & (P[:, 0] < H[0] + C.get('ear_ahead', 0.2) / scale)
        m_ear[k_] = smooth01(cut - band, cut + band, P[:, 1]) * sidem * np.clip(m_head * 1.5, 0, 1)
        inear = sidem & (P[:, 1] > cut) & (P[:, 1] < cut + 2 * band)
        ear_base[k_] = P[inear].mean(0) if inear.any() else np.array([H[0], cut, zs * 0.05])
        ear_base[k_][1] = cut
m_ear_sum = np.clip(m_ear[0] + m_ear[1], 0, 1)
if ears:
    # near/far by where each ear is
    if ear_base[0][2] < ear_base[1][2]:
        m_ear = m_ear[::-1]; ear_base = ear_base[::-1]
hn = m_hn
a0, a1 = C.get('head_from', [0.72, 1.0])
head_share = smooth01(a0, a1, u)
n0, n1 = C.get('neck_from', [0.05, 0.4])
neck_share = smooth01(n0, n1, u) * (1 - head_share)
body_in_head = 1 - head_share - neck_share
Wa[:, bi['head']] += hn * (1 - m_ear_sum) * head_share
Wa[:, bi['neck']] += hn * (1 - m_ear_sum) * neck_share
body_share_from_head = hn * (1 - m_ear_sum) * body_in_head
if C.get('ear_bones', True):
    Wa[:, bi['earL']] += hn * m_ear[0]
    Wa[:, bi['earR']] += hn * m_ear[1]
else:
    Wa[:, bi['head']] += hn * m_ear_sum

# 6c. The tail, along its middle from where it leaves the rump.
rig_tail = C.get('tail_bones', 12) > 0
tail_anchor = None
tw = m_tail * (1 - np.clip(leg_total, 0, 1))
if m_tail.any():
    tww = np.zeros(nW); np.maximum.at(tww, weld, tw)
    Pw = np.zeros((nW, 3)); Pw[weld] = P
    tail_w = tww > 0.02
    adj = [[] for _ in range(nW)]
    for a_, b_ in E:
        if tail_w[a_] and tail_w[b_]:
            d_ = float(np.linalg.norm(Pw[a_] - Pw[b_])); adj[a_].append((b_, d_)); adj[b_].append((a_, d_))
    root_guess = joint(C['tail_root']) if 'tail_root' in C else None
    if root_guess is None:
        root_guess = Pw[tail_w][np.argmax(Pw[tail_w, 0])]
    dd0 = np.where(tail_w, np.linalg.norm(Pw - root_guess, axis=1), np.inf)
    seeds = dd0 < dd0.min() + 0.03
    distw = np.full(nW, np.inf); heap = []
    for v in np.where(seeds)[0]: distw[v] = 0.0; heap.append((0.0, int(v)))
    heapq.heapify(heap)
    while heap:
        dv, v = heapq.heappop(heap)
        if dv > distw[v]: continue
        for u_, w_ in adj[v]:
            nd = dv + w_
            if nd < distw[u_]: distw[u_] = nd; heapq.heappush(heap, (nd, u_))
    corew = tail_w & np.isfinite(distw)
    Lg = np.percentile(distw[corew], 99.7)
    cl = []
    bins = 24
    for b in range(bins):
        m = corew & (distw >= Lg * b / bins) & (distw < Lg * (b + 1) / bins) & (tww > 0.3)
        if m.sum() > 3: cl.append(np.average(Pw[m], 0, weights=tww[m]))
    cl = np.array(cl)
    cs = cl.copy()
    for k in range(1, len(cl) - 1): cs[k] = (cl[k - 1] + 2 * cl[k] + cl[k + 1]) / 4
    cl = cs
    seg_ = np.linalg.norm(np.diff(cl, axis=0), axis=1)
    arc = np.concatenate([[0], np.cumsum(seg_)]); tail_len = arc[-1]
    def along(sv):
        sv = np.clip(sv, 0, tail_len)
        return np.stack([np.interp(sv, arc, cl[:, k]) for k in range(3)], -1)
    dist_v = distw[weld]; core = corew[weld]
    sv = np.zeros(nV); sv[core] = dist_v[core] / Lg * tail_len
    if rig_tail:
        seglen = tail_len / ntail
        tail_anchor = along(np.arange(ntail + 1) * seglen)
        # the first part shares with the rump
        root_keep = smooth01(0.0, C.get('tail_root_blend', 0.5) * seglen, sv)
        for k in range(ntail):
            c_ = (k + 0.5) * seglen
            hat = np.clip(1 - np.abs(sv - c_) / seglen, 0, 1)
            if k == 0: hat = np.where(sv < c_, 1.0, hat)
            if k == ntail - 1: hat = np.where(sv > c_, 1.0, hat)
            Wa[:, bi['tail%d' % k]] += tw * hat * root_keep
        tail_body = tw * (1 - root_keep)
    else:
        tail_body = tw
    log('tail: length %.3f, %d points' % (tail_len * scale, int(core.sum())))
else:
    tail_body = np.zeros(nV)

# 6d. Everything else is the trunk, on the vertebra bands by where it is along the back.
rest = np.clip(1 - Wa.sum(1), 0, 1)
trunk_pts = (rest > 0.5) & (m_head < 0.3) & (m_tail < 0.3)
xa, xb = np.percentile(P[trunk_pts, 0], 0.5), np.percentile(P[trunk_pts, 0], 99.5)
rootX = np.mean([legs[(False, s)]['T'][0] for s in 'RL']) * 0.5 + np.mean([legs[(True, s)]['T'][0] for s in 'RL']) * 0.5
rings = 73
ssum = np.zeros(nb); scnt = np.zeros(nb)
for r in range(rings + 1):
    x = xa + (xb - xa) * r / rings
    k = min(nb - 1, r * nb // (rings + 1))
    ssum[k] += x - rootX; scnt[k] += 1
stations = ssum / np.maximum(1, scnt) + rootX
kf = np.interp(P[:, 0], stations, np.arange(nb))
k0 = np.floor(kf).astype(int); k1 = np.minimum(nb - 1, k0 + 1); fr = kf - k0
for k in range(nb):
    Wa[:, bi['cloth%d' % k]] += rest * ((k0 == k) * (1 - fr) + (k1 == k) * fr)

# 6e. Smoothed over the surface, so no border between parts is a cut.
Ww = np.zeros((nW, len(bones))); cnt = np.bincount(weld, minlength=nW).astype(float)
np.add.at(Ww, weld, Wa); Ww /= cnt[:, None]
for _ in range(C.get('smooth', 4)):
    acc = Ww.copy(); deg = np.ones(nW)
    np.add.at(acc, E[:, 0], Ww[E[:, 1]]); np.add.at(acc, E[:, 1], Ww[E[:, 0]])
    np.add.at(deg, E[:, 0], 1); np.add.at(deg, E[:, 1], 1)
    Ww = acc / deg[:, None]
Wa = Ww[weld]
order = np.argsort(-Wa, 1)[:, :4]
W4 = np.take_along_axis(Wa, order, 1)
W4 = W4 / np.maximum(1e-9, W4.sum(1, keepdims=True))
J4 = order
dom = J4[:, 0]
def bone_colors(d):
    pal = np.zeros((len(bones), 3))
    for k in range(nb): pal[k] = [0.35 + 0.035 * k, 0.35 + 0.035 * k, 0.35 + 0.035 * k]
    pal[bi['neck']] = [0.2, 0.6, 1.0]; pal[bi['head']] = [0.1, 0.2, 0.9]
    pal[bi['earL']] = [0.0, 0.9, 0.9]; pal[bi['earR']] = [0.9, 0.0, 0.9]
    for k in range(ntail): pal[bi['tail%d' % k]] = [0.6 + 0.03 * k, 0.4, 0.1 + 0.05 * k]
    cols = {'arm': [0.9, 0.1, 0.1], 'elbow': [0.95, 0.6, 0.1], 'wrist': [0.95, 0.95, 0.1], 'hand': [0.5, 0.2, 0.1],
            'thigh': [0.1, 0.7, 0.1], 'calf': [0.6, 0.9, 0.3], 'shin': [0.1, 0.5, 0.5], 'foot': [0.3, 0.3, 0.0]}
    for b in bones:
        for k_, c_ in cols.items():
            if b.startswith(k_):
                pal[bi[b]] = np.array(c_) * (1.0 if b.endswith('L') else 0.65)
    return pal[d]

if dbg:
    Pd, Cd = splat.densify(P, I, [bone_colors(dom)], 2)
    splat.sheet(Pd, Cd, os.path.join(dbg, actor + '-weights-before.png'), views=('side', 'front', 'top', 'far'), px=380)

# ---------- 7. The legs into the square stance, by our own weights.
def shortest(a, b):
    a = a / np.linalg.norm(a); b = b / np.linalg.norm(b)
    v = np.cross(a, b); c_ = float(a @ b)
    if c_ > 0.999999: return np.eye(3)
    if c_ < -0.999999: return -np.eye(3)
    vx = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + vx + vx @ vx * (1 / (1 + c_))
Tb = {b: (np.eye(3), np.zeros(3)) for b in bones}
for key_, L in legs.items():
    G = targets[key_]
    o = [L['T'], L['K'], L['A'], L['toe']]
    n_ = [G['T'], G['K'], G['A'], G['toe']]
    for k, b in enumerate(leg_bones[key_]):
        if k < 3:
            Rk = shortest(o[k + 1] - o[k], n_[k + 1] - n_[k])
        else:
            Rk = np.eye(3)
        Tb[b] = (Rk, n_[k] - Rk @ o[k])
newP = np.zeros_like(P); newN = np.zeros_like(N)
for k in range(4):
    for bidx, b in enumerate(bones):
        m = J4[:, k] == bidx
        if not m.any(): continue
        M, t = Tb[b]
        w = W4[m, k:k + 1]
        newP[m] += w * (P[m] @ M.T + t); newN[m] += w * (N[m] @ M.T)
P = newP; N = newN / np.maximum(1e-9, np.linalg.norm(newN, axis=1, keepdims=True))
for key_ in legs: legs[key_] = dict(targets[key_])

# ---------- 8. Scaled and placed: the middle of hip and shoulder at x = -0.014.
P *= scale
for key_ in legs:
    for k in legs[key_]: legs[key_][k] = legs[key_][k] * scale
H = H * scale; S = S * scale
stations = stations * scale; xa *= scale; xb *= scale
if tail_anchor is not None: tail_anchor = tail_anchor * scale
ear_base = [e * scale if e is not None else None for e in ear_base]
hipX = np.mean([legs[(False, s)]['T'][0] for s in 'RL']); shX = np.mean([legs[(True, s)]['T'][0] for s in 'RL'])
dx = -0.014 - (hipX + shX) / 2
shiftv = np.array([dx, 0, 0])
P += shiftv; H += shiftv; S += shiftv
for key_ in legs:
    for k in legs[key_]: legs[key_][k] = legs[key_][k] + shiftv
stations += dx; xa += dx; xb += dx
if tail_anchor is not None: tail_anchor = tail_anchor + shiftv
ear_base = [e + shiftv if e is not None else None for e in ear_base]
# The soles on the floor.
paw_pts = np.isin(J4[:, 0], [bi[b] for b in ('handL', 'handR', 'footL', 'footR')])
ground = P[paw_pts, 1].min() if paw_pts.any() else P[:, 1].min()
P[:, 1] -= ground
log('ground was %.4f; lowest of all now %.4f' % (ground, P[:, 1].min()))

hip_mid = np.array([hipX + dx, np.mean([legs[(False, s)]['T'][1] for s in 'RL']), 0.0])
sh_mid = np.array([shX + dx, np.mean([legs[(True, s)]['T'][1] for s in 'RL']), 0.0])
root = np.array([-0.014, (hip_mid[1] + sh_mid[1]) / 2, 0.0])

# ---------- 9. Bind frames in the rig's conventions.
def segment(a, b):
    d = b - a; y = -d / np.linalg.norm(d)
    x = np.cross(y, np.array([0, 0, 1.]))
    if np.linalg.norm(x) < 1e-3: x = np.array([1., 0, 0]) - y * y[0]
    x /= np.linalg.norm(x); z = np.cross(x, y)
    return np.stack([x, y, z], 1)
frames = {}
def put(name, anchor, M=None):
    F = np.eye(4); F[:3, :3] = np.eye(3) if M is None else M; F[:3, 3] = anchor; frames[name] = F
for k in range(nb): put('cloth%d' % k, root)
put('neck', sh_mid, segment(sh_mid, H))
put('head', H)
for k_, nm in enumerate(('earL', 'earR')):
    put(nm, ear_base[k_] if ear_base[k_] is not None else H)
if tail_anchor is not None:
    for k in range(ntail): put('tail%d' % k, tail_anchor[k], segment(tail_anchor[k], tail_anchor[k + 1]))
    put('tailEnd', tail_anchor[ntail])
else:
    for k in range(ntail): put('tail%d' % k, root)
for key_, (up_, mid_, end_, paw_) in leg_bones.items():
    L = legs[key_]
    put(up_, L['T'], segment(L['T'], L['K'])); put(mid_, L['K'], segment(L['K'], L['A']))
    put(end_, L['A'], segment(L['A'], L['toe'])); put(paw_, L['toe'])

# ---------- 10. Landmarks (no weights).
headmask = J4[:, 0] == bi['head']
hv = P[headmask]
nose = hv[np.argmax(hv[:, 0] - 0.6 * np.abs(hv[:, 2]) - 0.3 * np.abs(hv[:, 1] - H[1]))]
cm = headmask & (np.abs(P[:, 2]) < 0.02) & (P[:, 0] > H[0] + 0.03)
chin = P[cm][np.argmin(P[cm, 1])] if cm.any() else nose - np.array([0.02, 0.04, 0])
body = np.isin(J4[:, 0], [bi['cloth%d' % k] for k in range(nb)])
fore, hind = fits['fore'], fits['hind']
marks = {
    'mark.root': root, 'mark.hip': hip_mid, 'mark.shoulder': sh_mid,
    'mark.backRear': np.array([xa, root[1], 0]), 'mark.backFront': np.array([xb, root[1], 0]),
    'mark.nose': nose, 'mark.chin': chin,
    'mark.spread': np.array([fore['spread'] * scale, hind['spread'] * scale, 0]),
    'mark.ankles': np.array([fore['a'], hind['a'], 0]),
    'mark.toes': np.array([fore['off'] * scale, hind['off'] * scale, 0]),
    'mark.top': np.array([0, P[:, 1].max(), 0]), 'mark.bottom': np.array([0, P[body, 1].min(), 0]),
    'mark.width': np.array([0, 0, np.percentile(np.abs(P[body, 2]), 99.5)]),
    'mark.length': np.array([P[:, 0].min(), P[:, 0].max(), 0]),
}
# How deep the rump is under the hip joint: the rig keeps the joint that
# high when it sits (Quadruped.Study.seat).
rump = body & (P[:, 0] < hip_mid[0] + 0.02) & (P[:, 0] > hip_mid[0] - 0.15)
marks['mark.seat'] = np.array([0, hip_mid[1] - P[rump, 1].min() if rump.any() else 0.2, 0])
log('seat (rump under the hip) %.3f' % marks['mark.seat'][1])
if C.get('gait'):     # cadence against the code animal's steps, and how far it comes down walking
    marks['mark.gait'] = np.array([C['gait'][0], C['gait'][1], 0.0])
if C.get('sit_hock') is not None:   # the hind ankle's angle sitting, radians (hock along the floor)
    marks['mark.hock'] = np.array([C['sit_hock'], 0.0, 0.0])
if C.get('flight'):   # how far its hind paws go toward the code animal's in a leap, from their stance
    marks['mark.flight'] = np.array([C['flight'][0], C['flight'][1], 0.0])
if not rig_tail and m_tail.any():
    tp = P[m_tail > 0.5]
    marks['mark.puff'] = tp.mean(0) if len(tp) else root
order_names = bones + (['tailEnd'] if tail_anchor is not None else []) + list(marks)
for n_, p_ in marks.items(): put(n_, p_)
for n_ in order_names: assert n_ in frames, n_
log('marks:', {k: np.round(v, 3).tolist() for k, v in marks.items()})
log('hip', np.round(hip_mid, 3).tolist(), 'shoulder', np.round(sh_mid, 3).tolist(), 'head', np.round(H, 3).tolist())
for key_ in legs:
    log('  leg', key_, {k: np.round(v, 3).tolist() for k, v in legs[key_].items()})

# ---------- 11. Soft normals: fur spikes lit as the body under them.
key2 = np.round(P / 1e-5).astype(np.int64)
_, weld2 = np.unique(key2, axis=0, return_inverse=True); weld2 = weld2.reshape(-1)
nw2 = weld2.max() + 1
wt2 = weld2[tri]
fn = np.cross(P[tri[:, 1]] - P[tri[:, 0]], P[tri[:, 2]] - P[tri[:, 0]])
acc_n = np.zeros((nw2, 3))
for k in range(3): np.add.at(acc_n, wt2[:, k], fn)
wn = np.zeros((nw2, 3)); np.add.at(wn, weld2, N)
if (acc_n * wn).sum() < 0: acc_n = -acc_n
E2 = np.unique(np.sort(np.concatenate([wt2[:, [0, 1]], wt2[:, [1, 2]], wt2[:, [2, 0]]]), 1), axis=0)
sm = acc_n / np.maximum(1e-12, np.linalg.norm(acc_n, axis=1, keepdims=True))
for _ in range(C.get('soft_iter', 10)):
    s2 = sm.copy()
    np.add.at(s2, E2[:, 0], sm[E2[:, 1]]); np.add.at(s2, E2[:, 1], sm[E2[:, 0]])
    sm = s2 / np.maximum(1e-12, np.linalg.norm(s2, axis=1, keepdims=True))
keep = C.get('soft_keep', 0.2)
N = keep * N + (1 - keep) * sm[weld2]
N /= np.maximum(1e-12, np.linalg.norm(N, axis=1, keepdims=True))

# ---------- 12. The texture, as a JPEG.
size = C.get('texture', 1024)
with tempfile.TemporaryDirectory() as td:
    raw = os.path.join(td, 'in' + ('.png' if tex_mime == 'image/png' else '.jpg'))
    open(raw, 'wb').write(tex_bytes)
    subprocess.run(['/usr/bin/sips', '-z', str(size), str(size), '-s', 'format', 'jpeg', '-s', 'formatOptions',
                    str(C.get('jpeg', 82)), raw, '--out', td + '/o.jpg'], check=True, capture_output=True)
    jpg = open(td + '/o.jpg', 'rb').read()

# ---------- 12b. Pieces dropped whole: what stands out where no animal has
# anything (a clump of Tripo's whiskers off a cheek). Only triangles all of
# whose corners are in it go, so the surface they grow from is left whole.
for dr in C.get('drop', []):
    dom_b = J4[:, 0]
    on = np.isin(dom_b, [bi[b_] for b_ in dr['bones']])
    box = on.copy()
    for ax_, k_ in ((0, 'x'), (1, 'y'), (2, 'z')):
        if k_ + 'min' in dr: box &= P[:, ax_] >= dr[k_ + 'min']
        if k_ + 'max' in dr: box &= P[:, ax_] <= dr[k_ + 'max']
    tri_all = I.reshape(-1, 3)
    gone = box[tri_all].any(1) if dr.get('any') else box[tri_all].all(1)
    if 'longer' in dr:
        # Slivers: triangles stretched between a folded whisker and the
        # face, longer on a side than any of the surface's own.
        edge = np.stack([np.linalg.norm(P[tri_all[:, a_]] - P[tri_all[:, (a_ + 1) % 3]], axis=1) for a_ in range(3)], 1).max(1)
        gone = box[tri_all].any(1) & (edge > dr['longer'])
    tri_keep = tri_all[~gone]
    used = np.zeros(len(P), bool); used[tri_keep.reshape(-1)] = True
    remap = -np.ones(len(P), int); remap[used] = np.arange(used.sum())
    P, N, T, J4, W4 = P[used], N[used], T[used], J4[used], W4[used]
    I = remap[tri_keep].reshape(-1)
    log('dropped %d triangles, %d points (%s)' % (gone.sum(), (~used).sum(), dr.get('why', '')))
    nV = len(P)

# Bits left floating on their own after that: gone too.
if C.get('drop') and C.get('drop_islands', 300):
    keyi = np.round(P / 1e-5).astype(np.int64)
    _, wi = np.unique(keyi, axis=0, return_inverse=True); wi = wi.reshape(-1)
    par = np.arange(wi.max() + 1)
    def fnd(x):
        while par[x] != x:
            par[x] = par[par[x]]; x = par[x]
        return x
    for t_ in wi[I.reshape(-1, 3)]:
        a_ = fnd(t_[0]); par[fnd(t_[1])] = a_; par[fnd(t_[2])] = a_
    rt = np.array([fnd(x) for x in range(len(par))])[wi]
    u_, c_ = np.unique(rt, return_counts=True)
    small = np.isin(rt, u_[c_ < C.get('drop_islands', 300)])
    tri_all = I.reshape(-1, 3)
    tri_keep = tri_all[~small[tri_all].any(1)]
    used = np.zeros(len(P), bool); used[tri_keep.reshape(-1)] = True
    remap = -np.ones(len(P), int); remap[used] = np.arange(used.sum())
    P, N, T, J4, W4 = P[used], N[used], T[used], J4[used], W4[used]
    I = remap[tri_keep].reshape(-1); nV = len(P)
    log('dropped %d floating bits (%d points)' % ((c_ < C.get('drop_islands', 300)).sum(), small.sum()))

# ---------- 13. The GLB, quantized where the app's reader allows.
buf = bytearray(); views = []; accs = []
def add(arr, comp, typ, target=None, minmax=False, norm=False, stride=None):
    while len(buf) % 4: buf.append(0)
    data = np.ascontiguousarray(arr).tobytes()
    v = {'buffer': 0, 'byteOffset': len(buf), 'byteLength': len(data)}
    if target: v['target'] = target
    if stride: v['byteStride'] = stride
    views.append(v); buf.extend(data)
    count = int(arr.shape[0])
    a = {'bufferView': len(views) - 1, 'componentType': comp, 'count': count, 'type': typ}
    if norm: a['normalized'] = True
    if minmax:
        mm = arr[:, :{'VEC3': 3, 'VEC2': 2, 'VEC4': 4}[typ]]
        a['min'] = [float(v_) for v_ in mm.min(0)]; a['max'] = [float(v_) for v_ in mm.max(0)]
    accs.append(a); return len(accs) - 1
iP = add(P.astype(np.float32), 5126, 'VEC3', 34962, True)
n8 = np.zeros((nV, 4), np.int8); n8[:, :3] = np.clip(np.round(N * 127), -127, 127)
iN = add(n8, 5120, 'VEC3', 34962, norm=True, stride=4)
t16 = np.clip(np.round(T * 65535), 0, 65535).astype(np.uint16)
iT = add(t16, 5123, 'VEC2', 34962, norm=True)
iJ = add(J4.astype(np.uint8), 5121, 'VEC4', 34962)
w8 = np.round(W4 * 255).astype(np.int64)
w8[np.arange(nV), 0] += 255 - w8.sum(1)
iW = add(np.clip(w8, 0, 255).astype(np.uint8), 5121, 'VEC4', 34962, norm=True)
iI = add(I.astype(np.uint16 if nV < 65536 else np.uint32), 5123 if nV < 65536 else 5125, 'SCALAR', 34963)
mats = np.stack([np.linalg.inv(frames[n_]).T.reshape(16) for n_ in order_names]).astype(np.float32)
iB = add(mats, 5126, 'MAT4')
while len(buf) % 4: buf.append(0)
views.append({'buffer': 0, 'byteOffset': len(buf), 'byteLength': len(jpg)}); buf.extend(jpg)
imgView = len(views) - 1
nodes = [{'name': n_, 'matrix': [float(v_) for v_ in frames[n_].T.reshape(16)]} for n_ in order_names]
mesh_node = len(nodes); nodes.append({'name': actor, 'mesh': 0, 'skin': 0})
nodes.append({'name': 'Armature', 'children': list(range(len(order_names)))})
doc = {
    'asset': {'version': '2.0', 'generator': 'lil-loop prep_quad.py (from a Tripo rig)'},
    'scene': 0, 'scenes': [{'nodes': [len(nodes) - 1, mesh_node]}], 'nodes': nodes,
    'meshes': [{'primitives': [{'attributes': {'POSITION': iP, 'NORMAL': iN, 'TEXCOORD_0': iT, 'JOINTS_0': iJ,
                                               'WEIGHTS_0': iW}, 'indices': iI, 'material': 0}]}],
    'skins': [{'joints': list(range(len(order_names))), 'inverseBindMatrices': iB}],
    'materials': [{'name': actor, 'doubleSided': True,
                   'pbrMetallicRoughness': {'baseColorTexture': {'index': 0}, 'metallicFactor': 0, 'roughnessFactor': 0.9}}],
    'textures': [{'source': 0, 'sampler': 0}], 'samplers': [{'magFilter': 9729, 'minFilter': 9987}],
    'images': [{'bufferView': imgView, 'mimeType': 'image/jpeg'}],
    'accessors': accs, 'bufferViews': views, 'buffers': [{'byteLength': len(buf)}],
}
js = json.dumps(doc, separators=(',', ':')).encode()
while len(js) % 4: js += b' '
while len(buf) % 4: buf.append(0)
total = 12 + 8 + len(js) + 8 + len(buf)
with open(out, 'wb') as fo:
    fo.write(struct.pack('<III', 0x46546C67, 2, total))
    fo.write(struct.pack('<II', len(js), 0x4E4F534A)); fo.write(js)
    fo.write(struct.pack('<II', len(buf), 0x004E4942)); fo.write(bytes(buf))
log('wrote %s: %d bytes, %d points' % (out, total, nV))

if dbg:
    Pd, Td, Nd, Ld = splat.densify(P, I, [T, N, bone_colors(dom)], 3)
    Cd = splat.sample(tex_small, Td)
    mk = [(root, (1, 0, 0)), (H, (0, 0, 1)), (nose, (0, 1, 0))]
    for key_ in legs:
        for k in ('T', 'K', 'A', 'toe'): mk.append((legs[key_][k], (1, 0.5, 0)))
    if tail_anchor is not None:
        for p_ in tail_anchor: mk.append((p_, (0.5, 0, 1)))
    for e in ear_base:
        if e is not None: mk.append((e, (0, 1, 1)))
    splat.sheet(Pd, Cd, os.path.join(dbg, actor + '-model.png'), views=('side', 'front', 'top', 'far'), px=400, marks=mk, N=Nd)
    splat.sheet(Pd, Ld, os.path.join(dbg, actor + '-weights.png'), views=('side', 'front', 'top', 'far'), px=400, marks=mk)
