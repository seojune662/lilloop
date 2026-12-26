# The fork prop, third build: from the welded, decimated Tripo fork (one
# closed surface), split by colour into plastic and peach; the four tines are
# cut square just before they meet the peach and grown on, straight, to whole
# rounded tips inside the peach; the peach is closed where the tines went in;
# the peach's joint sits at the tine tips, so scaling it keeps it on the fork.
# Usage: python3.13 -I fork3.py in.glb out.glb tmpdir report.json [preview.png]
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import json, numpy as np, meshio, propkit as K
src, dst, tmp, rep = sys.argv[1:5]; preview = sys.argv[5] if len(sys.argv) > 5 else None
os.makedirs(tmp, exist_ok=True); report = {}
P, N, UV, I, rgb, tin = K.load_cast(src, tmp, 'fork')
T = len(I); weld = K.weld_ids(P); A, B, el = K.adjacency(P, I, weld)
area = K.area_of(P, I); C = K.tri_colour(rgb, UV, I)
print(f"fork: {len(P)} points, {T} triangles, signed volume {K.signed_volume(P, I):+.4f}")
# --- plastic or peach, by colour, pulled together along shared edges -------
p = np.clip((C[:, 0] - C[:, 2] - 0.08) / 0.14, 0, 1)
lab = (p > 0.5).astype(int)
for it in range(16):
    toP = np.zeros(T); tot = np.zeros(T)
    np.add.at(toP, A, el * lab[B]); np.add.at(toP, B, el * lab[A]); np.add.at(tot, A, el); np.add.at(tot, B, el)
    new = ((0.45 * p + 0.55 * toP / np.maximum(tot, 1e-12)) > 0.5).astype(int)
    if (new == lab).all(): break
    lab = new
root = K.components(T, A, B, (lab[A] == 0) & (lab[B] == 0))
rs = np.unique(root[lab == 0]); ar = np.array([area[(root == r) & (lab == 0)].sum() for r in rs])
lab[(lab == 0) & (root != rs[np.argmax(ar)])] = 1
root = K.components(T, A, B, (lab[A] == 1) & (lab[B] == 1))
rs = np.unique(root[lab == 1]); ar = np.array([area[(root == r) & (lab == 1)].sum() for r in rs])
for r, a in zip(rs, ar):
    if a < 0.05 * ar.max(): lab[(root == r) & (lab == 1)] = 0
print(f"  plastic {int((lab == 0).sum())} triangles, peach {int((lab == 1).sum())} (one piece each)")
F, Q = I[lab == 0], I[lab == 1]
# --- the head's frame from the four places the tines meet the peach --------
loops, Pw = K.boundary_loops(P, F)
ends = np.array([Pw[[e[0] for e in lp]].mean(0) for lp in loops])
print(f"  tine ends where they meet the peach: {len(loops)}")
assert len(loops) == 4, "expected four tines"
tipc = ends.mean(0)
fpts = P[np.unique(F)]
head = fpts[np.linalg.norm(fpts - tipc, axis=1) < 0.25]
c = head.mean(0); _, _, vt = np.linalg.svd(head - c, full_matrices=False)
nv = vt[2]; d = tipc - c; d -= nv * (d @ nv); d /= np.linalg.norm(d); wv = np.cross(nv, d)
seam_s = np.concatenate([(Pw[[e[0] for e in lp]] - c) @ d for lp in loops])
s_cut = float(seam_s.min() - 0.008)
print(f"  tines along {d.round(3)}, plate normal {nv.round(3)}; seam from s {seam_s.min():.3f} to {seam_s.max():.3f}, cut at {s_cut:.3f}")
# --- cut the plastic square across the tines --------------------------------
P2, N2, UV2, F2, side = K.clip(P, N, UV, F, c + s_cut * d, d)
F2 = F2[~side]
cut, Pw2 = K.boundary_loops(P2, F2)
cs = [((Pw2[[e[0] for e in lp]] - c) @ d) for lp in cut]
print(f"  after the cut: {len(cut)} openings, at s " + ", ".join(f"{x.min():.3f}..{x.max():.3f}" for x in cs))
assert len(cut) == 4 and all(abs(x - s_cut).max() < 1e-6 for x in cs), "the cut should leave four square ends"
# --- grow each tine to a whole tip -------------------------------------------
w2 = K.weld_ids(P2); nrm_of = np.zeros((w2.max() + 1, 3)); nrm_of[w2] = N2
rings_th = [0.38, 0.72, 1.0, 1.22, 1.40, 1.52]
def tine(loop, s_tip):
    ids = [e[0] for e in loop]; Lp = Pw2[ids]; k = len(Lp)
    cc = Lp.mean(0); rel = Lp - cc; rw, rn = rel @ wv, rel @ nv
    width = np.ptp(rw); L_tip = 0.65 * width
    L_straight = (s_tip - s_cut) - L_tip
    ring = [(0.0, 1.0, 1.0)]
    nst = max(2, int(np.ceil(L_straight / 0.02)))
    ring += [(L_straight * j / nst, 1.0, 1.0) for j in range(1, nst + 1)]
    ring += [(L_straight + L_tip * np.sin(t), np.cos(t), np.cos(t) ** 0.55) for t in rings_th]
    R = np.array([[cc + a * d + sw * rw[i] * wv + sn * rn[i] * nv for i in range(k)] for a, sw, sn in ring])
    apex = cc + (L_straight + L_tip) * d
    pts, uvs, tri, key = [], [], [], []
    for i in range(k):                                     # one strip per edge, with that edge's own texture points
        ua, ub = loop[i][1], loop[i][2]
        j = (i + 1) % k
        base = len(pts)
        for r in range(len(ring)):
            pts += [R[r, i], R[r, j]]; uvs += [UV2[ua], UV2[ub]]; key += [(r, i), (r, j)]
        pts.append(apex); uvs.append((UV2[ua] + UV2[ub]) / 2); key.append(('apex', 0))
        for r in range(len(ring) - 1):
            a0, b0, a1, b1 = base + 2 * r, base + 2 * r + 1, base + 2 * r + 2, base + 2 * r + 3
            tri += [[b0, a0, a1], [b0, a1, b1]]
        last = base + 2 * (len(ring) - 1)
        tri.append([last + 1, last, base + 2 * len(ring)])
    pts = np.array(pts); tri = np.array(tri)
    # smooth normals shared by position; the first ring keeps the plastic's own
    fn = np.cross(pts[tri[:, 1]] - pts[tri[:, 0]], pts[tri[:, 2]] - pts[tri[:, 0]])
    acc = {}
    for t, f in zip(tri, fn):
        for v in t: acc[key[v]] = acc.get(key[v], 0) + f
    nr = np.array([acc[kk] / max(np.linalg.norm(acc[kk]), 1e-12) for kk in key])
    for v, kk in enumerate(key):                          # the first ring keeps the plastic's own shading
        if kk[0] == 0: nr[v] = nrm_of[w2[loop[kk[1]][1]]]
    return pts, nr, np.array(uvs), tri, apex, cc, L_straight
# the peach (closed later) decides how far in the tines may go
peach_pts_rest = P[np.unique(Q)]
s_tip = 0.20
report['s_cut'] = s_cut
# --- the peach: drop what lay on the tines, close the openings ---------------
tines_axis = []
for lp in cut:
    Lp = Pw2[[e[0] for e in lp]]; cc = Lp.mean(0)
    tines_axis.append((cc, np.linalg.norm(Lp - cc, axis=1).max()))
qc = P[Q].mean(1)
drop = np.zeros(len(Q), bool)
for cc, r in tines_axis:
    rel = qc - cc; s = rel @ d; rad = np.linalg.norm(rel - s[:, None] * d, axis=1)
    drop |= (s > -0.004) & (s < seam_s.max() - s_cut + 0.015) & (rad < 1.2 * r)
print(f"  peach triangles lying on the tines, dropped: {int(drop.sum())}")
Q2 = Q[~drop]
qloops, Pwq = K.boundary_loops(P, Q2)
flesh = np.median(C[lab == 1], 0)
qt = np.flatnonzero(lab == 1)[np.argmin(np.linalg.norm(C[lab == 1] - flesh * 0.92, axis=1))]
flesh_uv = UV[I[qt]].mean(0)
capsP, capsN, capsUV, capsI = [], [], [], []
off = len(P)
for lp in qloops:
    fp, fnn, fuv, fan = K.fan_cap(Pwq[[e[0] for e in lp]], flesh_uv)
    capsP.append(fp); capsN.append(fnn); capsUV.append(fuv); capsI.append(fan + off); off += len(fp)
print(f"  peach openings closed: {len(qloops)} ({sum(len(l) for l in qloops)} edges)")
PQ = np.concatenate([P] + capsP); NQ = np.concatenate([N] + capsN); UVQ = np.concatenate([UV] + capsUV)
IQ = np.concatenate([Q2] + capsI)
left, _ = K.boundary_loops(PQ, IQ)
print(f"  peach open edges left: {sum(len(l) for l in left)}; signed volume {K.signed_volume(PQ, IQ):+.4f}")
# tips must stay inside the peach at rest
for trial in np.arange(0.20, 0.09, -0.01):
    tips = []
    for lp in cut:
        Lp = Pw2[[e[0] for e in lp]]; cc = Lp.mean(0); tips.append(cc + (trial - s_cut) * d)
    tips = np.array(tips)
    mids = np.array([cc + 0.5 * (trial - s_cut) * d for cc in tips - (trial - s_cut) * d])
    if K.inside(np.concatenate([tips, mids + 0.25 * (tips - mids)]), PQ, IQ).all():
        s_tip = float(trial); break
print(f"  tine tips at s {s_tip:.3f} (inside the peach at rest)")
report['s_tip'] = s_tip
# --- assemble ---------------------------------------------------------------
parts_P = [P2[np.unique(F2)]]; used = np.unique(F2); remap = -np.ones(len(P2), int); remap[used] = np.arange(len(used))
outP, outN, outUV, outJ, outI = [P2[used]], [N2[used]], [UV2[used]], [np.zeros(len(used), int)], [remap[F2]]
count = len(used); tips = []
for lp in cut:
    pts, nr, uvs, tri, apex, cc, Ls = tine(lp, s_tip)
    # first ring: carry on the plastic's own shading
    outP.append(pts); outN.append(nr); outUV.append(uvs); outJ.append(np.zeros(len(pts), int)); outI.append(tri + count); count += len(pts)
    tips.append(apex)
fork_tris = sum(len(x) for x in outI)
usedq = np.unique(IQ); rq = -np.ones(len(PQ), int); rq[usedq] = np.arange(len(usedq)) + count
outP.append(PQ[usedq]); outN.append(NQ[usedq]); outUV.append(UVQ[usedq]); outJ.append(np.ones(len(usedq), int)); outI.append(rq[IQ])
Pf, Nf, UVf, Jf, If = map(np.concatenate, (outP, outN, outUV, outJ, outI))
tips = np.array(tips)
fp = Pf[Jf == 0]; xmax = fp[:, 0].max()
grip = fp[(fp[:, 0] > xmax - 0.30) & (fp[:, 0] < xmax - 0.10)].mean(0)
pivot = tips.mean(0)
joints = [tuple(float(v) for v in np.round(grip, 4)), tuple(float(v) for v in np.round(pivot, 4))]
print(f"  joint fork:fork (grip) {joints[0]}, joint fork:peach (tine tips) {joints[1]}")
size = K.write_rigid_glb(dst, 'fork', ['fork:fork', 'fork:peach'], joints, Pf, Nf, UVf, Jf, If, K.jpeg_of(tin, tmp, 'fork'))
print(f"  {os.path.basename(dst)}: {size} bytes, {len(Pf)} points, {len(If)} triangles (fork {fork_tris}, peach {len(If) - fork_tris})")
report.update(joints=joints, tips=tips.round(4).tolist(), frame={'c': c.tolist(), 'd': d.tolist(), 'w': wv.tolist(), 'n': nv.tolist()},
              triangles=int(len(If)), fork_triangles=int(fork_tris))
json.dump(report, open(rep, 'w'), indent=1)
if preview:
    col = np.where(Jf[If[:, 0]][:, None] == 0, np.array([0.62, 0.66, 0.76]), np.array([0.95, 0.6, 0.2]))
    flat = (np.abs(UVf[If[:, 0]] - UVf[If[:, 1]]).sum(1) < 1e-9) & (np.abs(UVf[If[:, 0]] - UVf[If[:, 2]]).sum(1) < 1e-9)
    col[flat & (Jf[If[:, 0]] == 1)] = (0.85, 0.15, 0.15)
    views = [((0, 0, -1), (0, 1, 0)), ((1, 0, 0), (0, 1, 0)), ((0, 0, -1), (1, 0, 0)), ((-1, 0, 0), (0, 1, 0))]
    rows = []
    for j in (0, 1):
        s = Jf[If[:, 0]] == j
        rows.append(np.concatenate([meshio.raster(Pf, If[s], col[s], r, u, size=360) for r, u in views], 1))
    meshio.write_png(preview, np.concatenate(rows, 0))
