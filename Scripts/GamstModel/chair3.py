# The chair prop, third build: from the welded, decimated Tripo chair, cut
# exactly on a level plane through the gas column (no triangle crosses it),
# both openings closed. Joint 0 (the root) is the column, star and casters on
# the ground under the column; joint 1, its child, the seat with its arms and
# back about the column's cut, so the seat swivels on a base that stays put.
# Usage: python3.13 -I chair3.py in.glb out.glb tmpdir report.json [cut_y]
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import json, numpy as np, meshio, propkit as K
src, dst, tmp, rep = sys.argv[1:5]; cut_y = float(sys.argv[5]) if len(sys.argv) > 5 else None
os.makedirs(tmp, exist_ok=True)
P, N, UV, I, rgb, tin = K.load_cast(src, tmp, 'chair')
print(f"chair: {len(P)} points, {len(I)} triangles, bbox {P.min(0).round(3)} .. {P.max(0).round(3)}, signed volume {K.signed_volume(P, I):+.4f}")
# where the column is thinnest between the star and the seat
ys = np.arange(0.10, 0.30, 0.005); widths = []
for y in ys:
    e = np.concatenate([I[:, [0, 1]], I[:, [1, 2]], I[:, [2, 0]]])
    a, b = P[e[:, 0]], P[e[:, 1]]; cross = (a[:, 1] - y) * (b[:, 1] - y) < 0
    if not cross.any(): widths.append(np.inf); continue
    t = (y - a[cross, 1]) / (b[cross, 1] - a[cross, 1]); q = a[cross] + t[:, None] * (b[cross] - a[cross])
    widths.append(max(np.ptp(q[:, 0]), np.ptp(q[:, 2])))
for y, wd in zip(ys, widths): print(f"  y {y:.3f}: cross-section width {wd:.3f}")
if cut_y is None:
    ok = [(wd, y) for y, wd in zip(ys, widths) if 0.18 <= y <= 0.25]
    cut_y = round(min(ok)[1], 3)
print(f"  cut at y {cut_y}")
P2, N2, UV2, I2, side = K.clip(P, N, UV, I, np.array([0, cut_y, 0]), np.array([0, 1.0, 0]))
seat, base = I2[side], I2[~side]
C = K.tri_colour(rgb, UV2, I2)
outP, outN, outUV, outJ, outI = [], [], [], [], []
count = 0; report = {'cut_y': cut_y}
for j, tris in enumerate((base, seat)):
    used = np.unique(tris); remap = -np.ones(len(P2), int); remap[used] = np.arange(len(used)) + count
    outP.append(P2[used]); outN.append(N2[used]); outUV.append(UV2[used]); outJ.append(np.full(len(used), j)); outI.append(remap[tris])
    count += len(used)
    loops, Pw = K.boundary_loops(P2, tris)
    on_cut = [lp for lp in loops if np.abs(Pw[[e[0] for e in lp]][:, 1] - cut_y).max() < 1e-6]
    sel = (~side if j == 0 else side)
    # cap colour: the colour of the column just next to the cut
    near = np.flatnonzero(sel & (np.abs(P2[I2].mean(1)[:, 1] - cut_y) < 0.02))
    med = np.median(C[near], 0); t = near[np.argmin(np.linalg.norm(C[near] - med, axis=1))]
    uvc = UV2[I2[t]].mean(0)
    for lp in on_cut:
        fp, fnn, fuv, fan = K.fan_cap(Pw[[e[0] for e in lp]], uvc)
        outP.append(fp); outN.append(fnn); outUV.append(fuv); outJ.append(np.full(len(fp), j)); outI.append(fan + count); count += len(fp)
    print(f"  part {j}: {len(tris)} triangles, {len(loops)} openings ({len(on_cut)} on the cut, closed)")
    report[f'part{j}_openings_on_cut'] = len(on_cut)
Pf, Nf, UVf, Jf, If = map(np.concatenate, (outP, outN, outUV, outJ, outI))
col = Pf[(Jf == 0) & (Pf[:, 1] > cut_y - 0.03)]
cx, cz = float(np.median(col[:, 0])), float(np.median(col[:, 2]))
names = ['chair:base', 'chair:seat']
joints = [(round(cx, 4), 0.0, round(cz, 4)), (round(cx, 4), cut_y, round(cz, 4))]
size = K.write_rigid_glb(dst, 'chair', names, joints, Pf, Nf, UVf, Jf, If, K.jpeg_of(tin, tmp, 'chair'))
for j in range(2):
    s = Jf == j; print(f"  joint {names[j]} at {joints[j]}, bbox {Pf[s].min(0).round(3)} .. {Pf[s].max(0).round(3)}")
print(f"  {os.path.basename(dst)}: {size} bytes, {len(Pf)} points, {len(If)} triangles")
report.update(joints=joints, triangles=int(len(If)), bbox=[Pf.min(0).tolist(), Pf.max(0).tolist()])
json.dump(report, open(rep, 'w'), indent=1)
