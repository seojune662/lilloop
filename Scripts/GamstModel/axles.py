import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np, glbmesh
doc, b = glbmesh.load(sys.argv[1])
HP = glbmesh.accessor(doc, b, doc['meshes'][0]['primitives'][0]['attributes']['POSITION']).astype(np.float64) * np.array([-1.0, 1, -1])
for name, (cx, cy) in (('front', (0.3595, 0.1562)), ('rear', (-0.3476, 0.1611))):
    near = (np.hypot(HP[:, 0] - cx, HP[:, 1] - cy) < 0.2) & (np.abs(HP[:, 2]) < 0.015)
    Q = HP[near]
    for it in range(6):
        r = np.hypot(Q[:, 0] - cx, Q[:, 1] - cy); th = np.degrees(np.arctan2(Q[:, 1] - cy, Q[:, 0] - cx))
        pts = []
        for a in np.arange(-170, -10, 2.0):
            s = (th >= a) & (th < a + 2) & (r < 0.19)
            if s.any(): pts.append(Q[s][np.argmax(r[s])][:2])
        X = np.array(pts)
        A = np.stack([2 * X[:, 0], 2 * X[:, 1], np.ones(len(X))], 1)
        sol = np.linalg.lstsq(A, (X ** 2).sum(1), rcond=None)[0]
        cx, cy = sol[0], sol[1]; R = np.sqrt(sol[2] + cx ** 2 + cy ** 2)
    res = np.hypot(X[:, 0] - cx, X[:, 1] - cy) - R
    print(f"{name}: centre ({cx:.4f}, {cy:.4f}) tread radius {R:.4f} lowest point {cy - R:.4f} residual sd {res.std():.4f} max {np.abs(res).max():.4f}")
    # the same centre seen from the hub: concentric rings of the rim?
