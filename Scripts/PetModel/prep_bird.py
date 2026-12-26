# Turn one of Tripo's rigged birds (plain GLB) into the app's bound model.
# App axes: x ahead, y up, z the near side when it faces right; units are
# body heights, the ground at y = 0, the rig's hip pivot at x = -0.038.
# Every point is weighted on the app's own bones (Artwork/Skin.swift
# `Bone`) from landmarks, with Tripo's own weights used only to tell the
# parts apart. Joints named `mark.*` carry no weight: they are landmarks
# the app fits its rig to (Artwork/Cast/BirdFigure.swift).
#
#   python3.13 -I prep_bird.py tools_dir actor in.glb out.glb [report.json]
import sys, json, struct, os, subprocess, tempfile
sys.path.insert(0, sys.argv[1])
import numpy as np
import gl, birdcfg

actor, src, out = sys.argv[2], sys.argv[3], sys.argv[4]
report_path = sys.argv[5] if len(sys.argv) > 5 else None
cfg = birdcfg.CFG[actor]; jcfg = birdcfg.JOINTS[actor]
log = lambda *a: print(*a, file=sys.stderr)

j, binb = gl.load(src)
prim = j['meshes'][0]['primitives'][0]; A = prim['attributes']
P = gl.acc(j, binb, A['POSITION']).astype(np.float64)
N = gl.acc(j, binb, A['NORMAL']).astype(np.float64)
T = gl.acc(j, binb, A['TEXCOORD_0']).astype(np.float64)
J = gl.acc(j, binb, A['JOINTS_0']).astype(np.int64)
Wt = gl.acc(j, binb, A['WEIGHTS_0']).astype(np.float64)
I = gl.acc(j, binb, prim['indices']).reshape(-1).astype(np.int64)
skin = j['skins'][0]
names = [j['nodes'][n].get('name', '').replace('tripo::', '') for n in skin['joints']]
IBM = gl.acc(j, binb, skin['inverseBindMatrices']).reshape(-1, 4, 4).transpose(0, 2, 1)
jp = np.linalg.inv(IBM)[:, :3, 3].copy()
nJ = len(names); nV = len(P)
Wt = Wt / Wt.sum(1, keepdims=True)
dom = J[np.arange(nV), Wt.argmax(1)]
lab_of_joint = birdcfg.labels_of(cfg, names)
lab = np.array([lab_of_joint[d] for d in dom])
def at(name): return jp[names.index(name)].copy()

# ---------- 1. Facing +x.
a = np.radians(cfg['turn']); c, s_ = np.cos(a), np.sin(a)
Ry = np.array([[c, 0, s_], [0, 1, 0], [-s_, 0, c]])
P = P @ Ry.T; N = N @ Ry.T; jp = jp @ Ry.T

# ---------- 2. Welded surface (texture seams split Tripo's triangles).
key = np.round(P / 1e-5).astype(np.int64)
_, weld = np.unique(key, axis=0, return_inverse=True); weld = weld.reshape(-1)
nw = weld.max() + 1
tri = I.reshape(-1, 3); wt = weld[tri]
E = np.unique(np.sort(np.concatenate([wt[:, [0, 1]], wt[:, [1, 2]], wt[:, [2, 0]]]), 1), axis=0)
E = E[E[:, 0] != E[:, 1]]
def smooth_field(F, iters, keep=0.0):
    """Average a per-vertex field over welded neighbours, `iters` times."""
    Fw = np.zeros((nw,) + F.shape[1:]); cnt = np.bincount(weld, minlength=nw).astype(float)
    np.add.at(Fw, weld, F); Fw /= cnt.reshape((-1,) + (1,) * (F.ndim - 1))
    deg = np.bincount(E.ravel(), minlength=nw).astype(float)
    for _ in range(iters):
        acc = np.zeros_like(Fw)
        np.add.at(acc, E[:, 0], Fw[E[:, 1]]); np.add.at(acc, E[:, 1], Fw[E[:, 0]])
        nb = acc / np.maximum(1, deg).reshape((-1,) + (1,) * (F.ndim - 1))
        Fw = keep * Fw + (1 - keep) * (0.5 * Fw + 0.5 * nb)
    return Fw[weld]

# ---------- 3. Head straightened (yaw about the neck), then scale.
headm = lab == 'head'
C = P[headm].mean(0)
hv = P[headm]
# Which way the head looks: the upright plane it is mirrored about.
import symyaw
yaw = np.radians(symyaw.head_yaw(P[headm])[0])   # toward +z is positive
S = at(jcfg['shoulder']); H = at(jcfg['head'])
log('head yaw before %.1f deg' % np.degrees(yaw))
if abs(np.degrees(yaw)) > 4:
    axis_at = np.array([H[0], 0, H[2]])
    # How much of the turn each point takes: all of it over the skull,
    # less down the neck, none on the body.
    u = (P - S) @ (C - S) / np.dot(C - S, C - S)
    near_axis = np.linalg.norm((P - S) - np.outer(u, C - S), axis=1) < 1.4 * np.linalg.norm(C - S)
    share = np.clip((u - 0.15) / 0.6, 0, 1); share = share * share * (3 - 2 * share)
    share = np.where(headm, 1.0, share * near_axis * np.isin(lab, ['head', 'neck', 'trunk']))
    share = np.clip(smooth_field(share, 4), 0, 1)
    def turn_pts(Q, ang, pivot):
        cc, ss = np.cos(ang), np.sin(ang)
        q = Q - pivot
        return np.stack([q[:, 0] * cc + q[:, 2] * ss, q[:, 1], -q[:, 0] * ss + q[:, 2] * cc], 1) + pivot
    # Rotating about +y by -yaw*share brings the bill ahead.
    ang = yaw * share
    cc, ss = np.cos(ang), np.sin(ang)
    q = P - axis_at
    P = np.stack([q[:, 0] * cc + q[:, 2] * ss, q[:, 1], -q[:, 0] * ss + q[:, 2] * cc], 1) + axis_at
    N = np.stack([N[:, 0] * cc + N[:, 2] * ss, N[:, 1], -N[:, 0] * ss + N[:, 2] * cc], 1)
    # The skull also sits a little to one side: bring it over the midline.
    dz = -C[2]
    P[:, 2] += share * dz
    for k, n in enumerate(names):
        if lab_of_joint[k] == 'head':
            jp[k] = turn_pts(jp[k:k + 1], yaw, axis_at)[0]; jp[k, 2] += dz
    C = P[headm].mean(0); hv = P[headm]
    log('head yaw after %.1f deg' % symyaw.head_yaw(P[headm], lim=20)[0])

ground = P[:, 1].min()
P[:, 1] -= ground; jp[:, 1] -= ground
top = P[:, 1].max()
length = P[:, 0].max() - P[:, 0].min()
s = cfg['height'] / top
if actor == 'parrot':
    s = np.sqrt(cfg['height'] / top * 1.12 / length)
P *= s; jp *= s
log('scale %.4f -> height %.3f length %.3f' % (s, P[:, 1].max(), P[:, 0].max() - P[:, 0].min()))
def at(name): return jp[names.index(name)].copy()

# ---------- 4. Landmarks.
C = P[headm].mean(0); hv = P[headm]
bill = hv[np.argmax(hv[:, 0] - 0.3 * np.abs(hv[:, 1] - C[1]))]
S = at(jcfg['shoulder']); S[2] = 0
H = at(jcfg['head']); H[2] = 0
legs = {}
for side in ('N', 'F'):
    K = at(jcfg['knee' + side]); Aa = at(jcfg['ankle' + side])
    K[1] += jcfg.get('kneeLift', 0) * 1.0
    m = lab == 'leg' + side
    sole = P[m, 1].min()
    toe = P[m][np.argmax(P[m, 0])]
    legs[side] = dict(K=K, A=np.array([Aa[0], sole + 0.02, Aa[2]]), toe=toe, mask=m)
feet_x = np.mean([legs[k]['A'][0] for k in legs])
mid_z = np.mean([legs[k]['A'][2] for k in legs])
# The rig's toes at rest average 0.023 ahead of its hip pivot.
calf = np.mean([np.linalg.norm(legs[k]['K'] - legs[k]['A']) for k in legs])
L = calf / 0.56
l1, l2 = 0.65 * L, 0.56 * L
def hinge(a, b, l1, l2, pole):
    d = b - a; ln = max(1e-4, np.linalg.norm(d)); ax = d / ln
    full = l1 + l2; soft = 0.035 * full; firm = full - soft
    reach = firm + soft * (1 - np.exp((firm - ln) / soft)) if ln > firm else ln
    dd = min(full - 1e-5, max(abs(l1 - l2) + 1e-5, reach))
    x = (l1 * l1 - l2 * l2 + dd * dd) / (2 * dd); y = np.sqrt(max(0, l1 * l1 - x * x)) * pole
    return a + ax * (x * ln / dd) + np.array([-ax[1], ax[0]]) * y
Kmean = np.mean([legs[k]['K'][:2] for k in legs], 0)
best = None
for hy in np.linspace(Kmean[1], Kmean[1] + 1.2 * L, 241):
    hip2 = np.array([feet_x - 0.023, hy])
    knee = hinge(hip2, np.array([feet_x, 0.02]), l1, l2, -1)
    err = np.linalg.norm(knee - Kmean)
    if best is None or err < best[0]: best = (err, hy)
hip = np.array([feet_x - 0.023, best[1], mid_z])
log('legs: calf %.3f L %.3f hip y %.3f knee error %.4f' % (calf, L, best[1], best[0]))
# Place: the hip pivot at x = -0.038, the legs centred across.
shift = np.array([-0.038 - hip[0], 0, -mid_z])
P += shift; jp += shift; hip += shift; S += shift * [1, 1, 0]; H += shift * [1, 1, 0]
C += shift; bill += shift
for k in legs:
    for q in ('K', 'A', 'toe'): legs[k][q] = legs[k][q] + shift
log('hip', np.round(hip, 3), 'shoulder', np.round(S, 3), 'head', np.round(H, 3), 'skull', np.round(C, 3), 'bill', np.round(bill, 3))

# ---------- 5. Weights on our bones.
wcfg = getattr(birdcfg, 'WINGS', {}).get(actor, {})
kind = wcfg.get('kind')
bones = ['trunk', 'neck', 'head', 'thighL', 'calfL', 'footL', 'thighR', 'calfR', 'footR']
if jcfg.get('nape'): bones += ['pelvis']
if kind in ('limb', 'sheet'): bones += ['elbowL', 'elbowR']
if kind == 'sheet': bones += ['wristL', 'wristR', 'handL', 'handR']
bi = {b: k for k, b in enumerate(bones)}
Wa = np.zeros((nV, len(bones)))
def ss(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1); return t * t * (3 - 2 * t)
# Head and neck along the neck's line, inside what Tripo calls head or neck
# and a little round it.
hn = np.isin(lab, ['head', 'neck'])
from_hn = np.full(nV, np.inf)
hnP = P[hn]
# Distance to the nearest head/neck point, by blocks.
for st in range(0, nV, 4000):
    blk = P[st:st + 4000]
    d = np.sqrt(((blk[:, None, :] - hnP[None, ::7, :]) ** 2).sum(-1)).min(1)
    from_hn[st:st + 4000] = d
mask = np.where(hn, 1.0, 1 - ss(0.0, 0.05, from_hn))
# Where Tripo gave only the crown to the head (the owl's), the whole ball of
# the head around the skull's middle.
if jcfg.get('headBall'):
    rb = jcfg['headBall']
    mask = np.maximum(mask, 1 - ss(rb, 1.25 * rb, np.linalg.norm(P - C, axis=1)))
axis = C - S
u = (P - S) @ axis / np.dot(axis, axis)
uH = np.dot(H - S, axis) / np.dot(axis, axis)
wH = ss(uH - 0.12, uH + 0.18, u) * mask
wN = ss(*jcfg.get('neckFrom', (-0.2, 0.15)), u) * mask * (1 - wH)
# The neck is a column round its own line: the breast in front of it and
# the back behind stay with the body when it bends.
if jcfg.get('neckR'):
    nr = jcfg['neckR']
    perp = np.linalg.norm((P - S) - np.outer(u, axis), axis=1)
    wN *= 1 - ss(nr, 1.6 * nr, perp)
Wa[:, bi['head']] = wH; Wa[:, bi['neck']] = wN
# A head that turns past a half turn (the owl's): the upper neck on a link
# of its own (the app's `pelvis` slot, which birds do not use), so three
# joins share the turn.
if jcfg.get('nape'):
    up_ = ss(*jcfg['nape'], u)
    Wa[:, bi['pelvis']] = wN * up_
    Wa[:, bi['neck']] = wN * (1 - up_)
# Legs: foot below the ankle, shank between it and the heel, thigh above,
# the thigh going over into the body.
for side, sfx in (('N', 'L'), ('F', 'R')):
    g = legs[side]; m = g['mask']
    y = P[:, 1]
    # The toes reach ahead of (and behind) the ankle a little above the
    # floor: there the foot's share reaches higher, so none of the web
    # follows the shank.
    th = g['A'][1] + 0.6 * np.maximum(0, np.abs(P[:, 0] - g['A'][0]) - 0.015)
    foot = 1 - ss(th - 0.008, th + 0.008, y)
    shank = (1 - foot) * (1 - ss(g['K'][1] - 0.012, g['K'][1] + 0.012, y))
    thigh = (1 - foot - shank) * (1 - ss(g['K'][1], g['K'][1] + 0.07, y))
    Wa[:, bi['foot' + sfx]] += m * foot
    Wa[:, bi['calf' + sfx]] += m * shank
    Wa[:, bi['thigh' + sfx]] += m * thigh
# A wing Tripo parted from the body (a flipper, a chick's stub) follows one
# bone hinged where it joins the body.
wings = {}
if kind == 'limb':
    for side, sfx in (('N', 'L'), ('F', 'R')):
        root = at(wcfg['root'][side])
        m = lab == 'wing' + side
        dist = np.where(m, np.linalg.norm(P - root, axis=1), -1)
        tip = P[np.argmax(dist)]
        ax = tip - root; u = (P - root) @ ax / (ax @ ax)
        Wa[:, bi['elbow' + sfx]] += m * ss(-0.04, 0.22, u) * (1 - Wa.sum(1))
        wings[sfx] = dict(root=root, wrist=root + 0.5 * ax, tip=tip)
        log('wing', sfx, 'root', np.round(root, 3), 'tip', np.round(tip, 3), 'points', int(m.sum()))
rest = np.clip(1 - Wa.sum(1), 0, 1)
Wa[:, bi['trunk']] += rest
Wa = smooth_field(Wa, 3, keep=0.0)
Wa = np.clip(Wa, 0, None); Wa /= Wa.sum(1, keepdims=True)
order = np.argsort(-Wa, 1)[:, :4]
W4 = np.take_along_axis(Wa, order, 1); W4 /= W4.sum(1, keepdims=True); J4 = order

# ---------- 6. Soft normals (fur spikes and feather edges turn every way).
fn = np.cross(P[tri[:, 1]] - P[tri[:, 0]], P[tri[:, 2]] - P[tri[:, 0]])
acc_n = np.zeros((nw, 3))
for k in range(3): np.add.at(acc_n, wt[:, k], fn)
wn = np.zeros((nw, 3)); np.add.at(wn, weld, N)
if (acc_n * wn).sum() < 0: acc_n = -acc_n
sm = acc_n / np.maximum(1e-12, np.linalg.norm(acc_n, axis=1, keepdims=True))
for _ in range(int(os.environ.get('SOFT_ITER', '6'))):
    s2 = sm.copy(); np.add.at(s2, E[:, 0], sm[E[:, 1]]); np.add.at(s2, E[:, 1], sm[E[:, 0]])
    sm = s2 / np.maximum(1e-12, np.linalg.norm(s2, axis=1, keepdims=True))
keepN = float(os.environ.get('SOFT_KEEP', '0.35'))
N = keepN * N + (1 - keepN) * sm[weld]
N /= np.linalg.norm(N, axis=1, keepdims=True)

# ---------- 6b. Spread wings made apart, for wings that are part of the body.
import wingbake, cover
mat0 = j['materials'][0]
ti = j['textures'][mat0['pbrMetallicRoughness']['baseColorTexture']['index']]['source']
data, mime = gl.image_bytes(j, binb, ti)
TEX = int(os.environ.get('TEX', '1024')); Q = os.environ.get('JPEG_Q', '82')
page = wingbake.read_image(data, mime, TEX)
extra = []
cover_centre = None
if kind == 'sheet':
    import featherwing as fw
    full = wingbake.read_image(data, mime)
    if 'quad' in wcfg:
        FB, FT, BT, TP = [np.array(q, float) for q in wcfg['quad']]
        fold_poly = np.array([FB, FT, BT, TP])
    else:
        bottom_pts, top_pts = wcfg['bottom'], wcfg['top']
        FT = np.array(top_pts[0][1:], float)
        fold_poly = np.array([p_[1:] for p_ in bottom_pts] + [p_[1:] for p_ in top_pts[::-1]], float)
    if 'fold' in wcfg:
        fold_poly = np.array(wcfg['fold'], float)
    # The body seen from the near side round the folded wing, for the
    # plumage that covers the folded wing while it is spread (`cover`).
    lo = fold_poly.min(0) - 0.07; hi = fold_poly.max(0) + 0.07
    lo[1] = max(lo[1], 0.0)
    ppu = 1600
    side_img, hit = wingbake.side_albedo(P, T, I, full, lo, hi, ppu)
    cover_img, cover_mask = cover.fill(side_img, hit, fold_poly, lo, ppu, log, wcfg.get('grain', 1.1))
    fm = cover_mask & hit
    log('fold colour median', np.round(np.median(side_img[fm], 0), 3), 'p20', np.round(np.percentile(side_img[fm], 20, 0), 3),
        'p80', np.round(np.percentile(side_img[fm], 80, 0), 3))
    # The spread wing: every feather in plan, both faces painted.
    lay = fw.layout(wcfg)
    FW = (page.shape[1] - 32) // 2
    PH = int(np.clip(FW * (lay.hi[1] - lay.lo[1]) / (lay.hi[0] - lay.lo[0]), 160, 320))
    top_img, canvas = fw.paint(lay, actor, 'top', FW, PH)
    under_img, _ = fw.paint(lay, actor, 'under', FW, PH)
    # Cover picture: the box lo..hi, rows top to bottom, at most 512 wide.
    cw = int(min(page.shape[1] - 16, (hi[0] - lo[0]) * 700)); chh = int(cw * (hi[1] - lo[1]) / (hi[0] - lo[0]))
    cov_small = wingbake.resize(cover_img[::-1], chh, cw)
    # The page: the model's texture, then a row with the wing's two faces,
    # then a row with the cover; each picture with a margin of its own
    # edge colours.
    G = 8
    def padded(img):
        return np.pad(img, ((G, G), (G, G), (0, 0)), mode='edge')
    H0 = page.shape[0]
    row1 = np.concatenate([padded(top_img), padded(under_img)], 1)
    row2 = padded(cov_small)
    width = page.shape[1]
    def widen(r):
        if r.shape[1] < width:
            r = np.pad(r, ((0, 0), (0, width - r.shape[1]), (0, 0)), mode='edge')
        return r
    row1 = widen(row1); row2 = widen(row2)
    page = np.concatenate([page, row1, row2], 0)
    Htot = page.shape[0]
    T = T * [1, H0 / Htot]
    def placer(r0, c0, h, w):
        def f(uv):
            uv = np.asarray(uv, float)
            return np.stack([(c0 + uv[:, 0] * w) / width, (r0 + uv[:, 1] * h) / Htot], -1)
        return f
    uv_top = lambda pts: placer(H0 + G, G, PH, FW)(canvas.uv(pts))
    uv_under = lambda pts: placer(H0 + G, FW + 3 * G, PH, FW)(canvas.uv(pts))
    uv_cover = placer(H0 + row1.shape[0] + G, G, chh, cw)
    # The wings: from the shoulder under the folded wing's front, outer
    # face up, straight out to the side.
    R0 = np.array([FT[0] - 0.02, FT[1] - 0.06, 0.0])
    slab = (np.abs(P[:, 0] - R0[0]) < 0.03) & (np.abs(P[:, 1] - R0[1]) < 0.03)
    inside_fold = fw._poly_mask(cover.grow(fold_poly, 0.02), P[:, 0], P[:, 1])
    cover_centre = np.array([fold_poly[:, 0].mean(), fold_poly[:, 1].mean(), 0.0])
    tri3 = I.reshape(-1, 3)
    for side, sfx, mz in (('N', 'L', 1.0), ('F', 'R', -1.0)):
        half = np.percentile(mz * P[slab, 2], 98)
        R = R0 + [0, 0, mz * 0.82 * half]
        wings[sfx] = dict(root=R, wrist=R + [lay.W[1], 0, mz * lay.W[0]], tip=R + [lay.tip[1], 0, mz * lay.tip[0]])
        extra.append(fw.mesh(lay, R, mz, bi['elbow' + sfx], bi['wrist' + sfx], uv_top, uv_under))
        log('wing', sfx, 'root', np.round(R, 3), 'span', wcfg['span'], 'feathers', len(lay.feathers),
            'points', len(extra[-1][0]))
        # The cover: the body's surface over the folded wing, copied a
        # little outside it and painted with the plumage round it. It
        # hangs on its own bone (hand), which the app keeps inside the
        # body while the wing is folded and brings out as it spreads.
        pick = inside_fold & (mz * N[:, 2] > 0.15) & (mz * P[:, 2] > 0.02) & ~np.isin(lab, ['legN', 'legF', 'head'])
        keep = pick[tri3].all(1)
        idx = np.unique(tri3[keep])
        remap = -np.ones(len(P), np.int64); remap[idx] = np.arange(len(idx))
        cP = P[idx] + N[idx] * 0.004
        cuv = np.stack([(P[idx, 0] - lo[0]) / (hi[0] - lo[0]), (hi[1] - P[idx, 1]) / (hi[1] - lo[1])], -1)
        cJ = np.tile([bi['hand' + sfx], 0, 0, 0], (len(idx), 1)); cW = np.tile([1.0, 0, 0, 0], (len(idx), 1))
        extra.append([cP, N[idx].copy(), uv_cover(cuv), cJ, cW, remap[tri3[keep]].reshape(-1)])
        log('cover', sfx, '%d points, %d triangles' % (len(idx), keep.sum()))
    log('page', page.shape, 'plan', PH, 'cover', (chh, cw))
    debug_dir = os.environ.get('WING_DEBUG')
    if debug_dir:
        dbg = side_img.copy()
        edge_m = cover_mask & ~cover.grow_mask(~cover_mask, 1) if False else (cover_mask ^ cover.grow_mask(cover_mask, 2))
        dbg[edge_m] = [1, 0, 0]
        for q_ in fold_poly:
            r_, c_ = int((q_[1] - lo[1]) * ppu), int((q_[0] - lo[0]) * ppu)
            dbg[max(0, r_ - 6):r_ + 6, max(0, c_ - 6):c_ + 6] = [0, 1, 0]
        # 0.05 grid
        for gx in np.arange(np.ceil(lo[0] / 0.05) * 0.05, hi[0], 0.05):
            dbg[:, int((gx - lo[0]) * ppu)] = [0.3, 0.3, 1] if abs(gx) > 1e-6 else [1, 1, 0]
        for gy in np.arange(np.ceil(lo[1] / 0.05) * 0.05, hi[1], 0.05):
            dbg[int((gy - lo[1]) * ppu)] = [0.3, 0.3, 1]
        wingbake.write_jpeg(dbg[::-1], os.path.join(debug_dir, actor + '-fold.jpg'), '85')
        wingbake.write_jpeg(page, os.path.join(debug_dir, actor + '-page.jpg'), '88')

# A parted wing that is an open shell (the chick's): a copy of it stays on
# the body, a little inside, to be seen where the wing lifts away.
if kind == 'limb' and wcfg.get('plug'):
    lifted = np.zeros(len(P), bool)
    for sfx in ('L', 'R'):
        lifted |= Wa[:, bi['elbow' + sfx]] > 0.25
    idx = np.where(lifted)[0]
    remap = -np.ones(len(P), np.int64); remap[idx] = np.arange(len(idx))
    tri3 = I.reshape(-1, 3)
    keep = lifted[tri3].all(1)
    pP = P[idx] - N[idx] * wcfg.get('inset', 0.008)
    pP[:, 2] *= wcfg.get('squeeze', 0.92)
    pJ = np.tile([bi['trunk'], 0, 0, 0], (len(idx), 1)); pW = np.tile([1.0, 0, 0, 0], (len(idx), 1))
    extra.append([pP, N[idx].copy(), T[idx].copy(), pJ, pW, remap[tri3[keep]].reshape(-1)])
    log('plug: %d points, %d triangles under the wings' % (len(idx), keep.sum()))

# ---------- 7. Frames (identity axes at each landmark) and marks.
frames = {}
def put(name, p):
    F = np.eye(4); F[:3, 3] = p; frames[name] = F
put('trunk', hip); put('neck', S); put('head', H)
if jcfg.get('nape'): put('pelvis', S)
for side, sfx in (('N', 'L'), ('F', 'R')):
    g = legs[side]
    put('thigh' + sfx, np.array([hip[0], hip[1], g['K'][2]])); put('calf' + sfx, g['K']); put('foot' + sfx, g['A'])
body = Wa[:, bi['trunk']] > 0.5
marks = {
    'mark.hip': hip, 'mark.shoulder': S, 'mark.head': H, 'mark.skull': C, 'mark.bill': bill,
    'mark.kneeL': legs['N']['K'], 'mark.kneeR': legs['F']['K'], 'mark.ankleL': legs['N']['A'], 'mark.ankleR': legs['F']['A'],
    'mark.toeL': legs['N']['toe'], 'mark.toeR': legs['F']['toe'],
    'mark.legs': np.array([L, 0, 0]),
    'mark.top': np.array([0, P[:, 1].max(), 0]), 'mark.front': np.array([P[:, 0].max(), 0, 0]),
    'mark.back': np.array([P[:, 0].min(), 0, 0]), 'mark.width': np.array([0, 0, np.percentile(np.abs(P[body, 2]), 99)]),
    'mark.bottom': np.array([0, P[body, 1].min(), 0]),
}
for sfx, w in wings.items():
    put('elbow' + sfx, w['root'])
    if kind == 'sheet':
        put('wrist' + sfx, w['wrist'])
        put('hand' + sfx, cover_centre)
        marks['mark.cover' + sfx] = cover_centre
    marks['mark.wingRoot' + sfx] = w['root']; marks['mark.wrist' + sfx] = w['wrist']; marks['mark.wingTip' + sfx] = w['tip']
if kind == 'sheet': marks['mark.sheet'] = np.array([wcfg['span'], wcfg.get('wrist', 0.42), wcfg['chord']])
for n_, p_ in marks.items(): put(n_, p_)
order_names = bones + list(marks)

# ---------- 8. Texture: 1024 JPEG.
with tempfile.TemporaryDirectory() as td:
    wingbake.write_jpeg(page, td + '/o.jpg', Q)
    jpeg = open(td + '/o.jpg', 'rb').read()
for eP, eN, eT, eJ, eW, eI in extra:
    eI = np.asarray(eI, np.int64) + len(P)
    P = np.concatenate([P, eP]); N = np.concatenate([N, eN]); T = np.concatenate([T, eT])
    J4 = np.concatenate([J4, eJ]); W4 = np.concatenate([W4, eW]); I = np.concatenate([I, eI])

# ---------- 9. Write the GLB.
buf = bytearray(); views = []; accs = []
def add(arr, comp, typ, target=None, minmax=False):
    while len(buf) % 4: buf.append(0)
    d = np.ascontiguousarray(arr).tobytes()
    views.append({'buffer': 0, 'byteOffset': len(buf), 'byteLength': len(d), **({'target': target} if target else {})})
    buf.extend(d)
    a_ = {'bufferView': len(views) - 1, 'componentType': comp, 'count': int(arr.shape[0]), 'type': typ}
    if minmax: a_['min'] = [float(v) for v in arr.min(0)]; a_['max'] = [float(v) for v in arr.max(0)]
    accs.append(a_); return len(accs) - 1
iP = add(P.astype(np.float32), 5126, 'VEC3', 34962, True)
iN = add(N.astype(np.float32), 5126, 'VEC3', 34962)
iT = add(T.astype(np.float32), 5126, 'VEC2', 34962)
iJ = add(J4.astype(np.uint8), 5121, 'VEC4', 34962)
iW = add(W4.astype(np.float32), 5126, 'VEC4', 34962)
iI = add(I.astype(np.uint32), 5125, 'SCALAR', 34963)
mats = np.stack([np.linalg.inv(frames[n_]).T.reshape(16) for n_ in order_names]).astype(np.float32)
iB = add(mats, 5126, 'MAT4')
while len(buf) % 4: buf.append(0)
views.append({'buffer': 0, 'byteOffset': len(buf), 'byteLength': len(jpeg)}); buf.extend(jpeg)
imgView = len(views) - 1
nodes = [{'name': n_, 'matrix': [float(v) for v in frames[n_].T.reshape(16)]} for n_ in order_names]
mesh_node = len(nodes); nodes.append({'name': actor, 'mesh': 0, 'skin': 0})
nodes.append({'name': 'Armature', 'children': list(range(len(order_names)))})
doc = {
    'asset': {'version': '2.0', 'generator': 'lil-loop prep_bird.py (from Tripo rig)'},
    'scene': 0, 'scenes': [{'nodes': [len(nodes) - 1, mesh_node]}], 'nodes': nodes,
    'meshes': [{'primitives': [{'attributes': {'POSITION': iP, 'NORMAL': iN, 'TEXCOORD_0': iT, 'JOINTS_0': iJ, 'WEIGHTS_0': iW},
                                'indices': iI, 'material': 0}]}],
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
with open(out, 'wb') as fo:
    fo.write(struct.pack('<III', 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(buf)))
    fo.write(struct.pack('<II', len(js), 0x4E4F534A)); fo.write(js)
    fo.write(struct.pack('<II', len(buf), 0x004E4942)); fo.write(bytes(buf))
rep = {'actor': actor, 'scale': s, 'verts': nV, 'bytes': os.path.getsize(out),
       'marks': {k: np.round(v, 4).tolist() for k, v in marks.items()},
       'bounds': [P.min(0).round(3).tolist(), P.max(0).round(3).tolist()]}
print(json.dumps(rep))
if report_path: json.dump(rep, open(report_path, 'w'), indent=1)
