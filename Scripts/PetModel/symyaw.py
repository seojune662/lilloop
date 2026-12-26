# Yaw of a bird's head from its own mirror symmetry (degrees, toward +z positive).
import sys; sys.path.insert(0, sys.argv[1])
import numpy as np, gl, birdcfg
def head_yaw(Ph, step=1.0, lim=70):
    rng = np.random.default_rng(0)
    Q = Ph[rng.choice(len(Ph), min(1500, len(Ph)), replace=False)] if len(Ph) > 1500 else Ph
    Q = Q - Q.mean(0)
    best = None
    for deg in np.arange(-lim, lim + step, step):
        t = np.radians(deg); n = np.array([-np.sin(t), 0, np.cos(t)])
        R = Q - 2 * np.outer(Q @ n, n)
        # Offset of the plane: what brings the mirror closest.
        d = np.sqrt(((R[:, None, :] - Q[None, :, :]) ** 2).sum(-1)).min(1)
        e = np.mean(np.minimum(d, 0.05) ** 2)
        if best is None or e < best[0]: best = (e, deg)
    return best[1], best[0]
if __name__ == '__main__':
    actor, src = sys.argv[2], sys.argv[3]
    cfg = birdcfg.CFG[actor]
    j, binb = gl.load(src)
    prim = j['meshes'][0]['primitives'][0]; A = prim['attributes']
    P = gl.acc(j, binb, A['POSITION']).astype(np.float64)
    J = gl.acc(j, binb, A['JOINTS_0']).astype(np.int64); W = gl.acc(j, binb, A['WEIGHTS_0'])
    skin = j['skins'][0]; names = [j['nodes'][n].get('name', '').replace('tripo::', '') for n in skin['joints']]
    lab = birdcfg.labels_of(cfg, names); dom = J[np.arange(len(J)), W.argmax(1)]
    a = np.radians(cfg['turn']); c, s_ = np.cos(a), np.sin(a)
    P = P @ np.array([[c, 0, s_], [0, 1, 0], [-s_, 0, c]]).T
    hm = np.array([lab[d] == 'head' for d in dom])
    print(actor, head_yaw(P[hm]))
