# Software rasterizer for quick looks at a GLB (Tripo's or a prepared one).
# python3 -I render.py tools_dir in.glb out.png view [mode] [size]
#   view: side (look along -z, x right) | back-side | front (look along -x) | top | iso | yaw:<deg>
#   mode: tex | joint | joint:<name substring>
import sys, struct, zlib, os, subprocess, tempfile
sys.path.insert(0, sys.argv[1])
import numpy as np
import gl
src, out, view = sys.argv[2], sys.argv[3], sys.argv[4]
mode = sys.argv[5] if len(sys.argv) > 5 else 'tex'
S = int(sys.argv[6]) if len(sys.argv) > 6 else 600
j, binb = gl.load(src)
prim = j['meshes'][0]['primitives'][0]; A = prim['attributes']
P = gl.acc(j, binb, A['POSITION']); N = gl.acc(j, binb, A['NORMAL']); T = gl.acc(j, binb, A['TEXCOORD_0'])
I = gl.acc(j, binb, prim['indices']).reshape(-1, 3)
J = gl.acc(j, binb, A['JOINTS_0']); W = gl.acc(j, binb, A['WEIGHTS_0'])
skin = j['skins'][0]; names = [j['nodes'][n].get('name', '') for n in skin['joints']]
def rot(view):
    if view == 'side': return np.eye(3)
    if view == 'back-side': return np.diag([-1., 1, -1])
    if view == 'front':  # look at the face of a +x facing model: screen x = -z? viewer at +x looking -x, screen right = -z
        return np.array([[0, 0, -1.], [0, 1, 0], [1, 0, 0]])
    if view == 'top': return np.array([[1., 0, 0], [0, 0, -1], [0, 1, 0]])
    if view.startswith('yaw:'):
        a = np.radians(float(view[4:])); c, s = np.cos(a), np.sin(a)
        return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
    if view == 'iso':
        a = np.radians(35); c, s = np.cos(a), np.sin(a)
        return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
R = rot(view)
TURN = float(os.environ.get('TURN', '0'))
if TURN:
    a = np.radians(TURN); c, s = np.cos(a), np.sin(a)
    R = R @ np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
Q = P @ R.T; Nq = N @ R.T
# texture
if mode == 'tex':
    mat = j['materials'][0]; ti = mat['pbrMetallicRoughness']['baseColorTexture']['index']
    data, m = gl.image_bytes(j, binb, j['textures'][ti]['source'])
    with tempfile.TemporaryDirectory() as td:
        raw = td + '/i' + ('.png' if m == 'image/png' else '.jpg'); open(raw, 'wb').write(data)
        subprocess.run(['/usr/bin/sips', '-s', 'format', 'bmp', raw, '--out', td + '/o.bmp'], check=True, capture_output=True)
        b = open(td + '/o.bmp', 'rb').read()
    off = struct.unpack('<I', b[10:14])[0]; w_, h_ = struct.unpack('<ii', b[18:26]); bpp = struct.unpack('<H', b[28:30])[0]
    rowb = (w_ * (bpp // 8) + 3) // 4 * 4
    img = np.frombuffer(b[off:off + abs(h_) * rowb], np.uint8).reshape(abs(h_), rowb)[:, :w_ * (bpp // 8)].reshape(abs(h_), w_, bpp // 8)
    if h_ > 0: img = img[::-1]
    img = img[:, :, :3][:, :, ::-1].astype(np.float32) / 255
    th, tw = img.shape[:2]
    def colors(uv):
        px = np.clip((uv * [tw, th]).astype(int), 0, [tw - 1, th - 1]); return img[px[:, 1], px[:, 0]]
elif mode.startswith('label:'):
    import birdcfg
    cfg = birdcfg.CFG[mode[6:]]
    lab = birdcfg.labels_of(cfg, names)
    dom = J[np.arange(len(J)), W.argmax(1)]
    vc = np.array([birdcfg.COLORS[lab[d]] for d in dom])
else:
    dom = J[np.arange(len(J)), W.argmax(1)]
    rng = np.random.default_rng(3); pal = rng.uniform(0.15, 1, (len(names), 3))
    if mode.startswith('joint:') or mode.startswith('wsum:'):
        keys = set(mode.split(':', 1)[1].split(','))
        keys |= {'tripo::' + k for k in keys}
        hit = np.array([n in keys for n in names])
        sel = (W * hit[J]).sum(1)
        if os.environ.get('THRESH'): sel = (sel > float(os.environ['THRESH'])).astype(float)
        vc = np.stack([0.3 + 0.7 * sel, 0.3 * np.ones_like(sel), 0.3 + 0.7 * (1 - sel)], 1)
    else:
        vc = pal[dom]
lo = Q[:, :2].min(0); hi = Q[:, :2].max(0); span = (hi - lo).max() * 1.06; mid = (lo + hi) / 2
def px(q): return (q[:, :2] - mid) / span * S + S / 2
XY = px(Q)
img_out = np.ones((S, S, 3), np.float32) * 0.93
zb = np.full((S, S), -1e9)
light = np.array([-0.4, 0.75, 0.5]); light /= np.linalg.norm(light)
for t in I:
    a, b_, c = XY[t]
    x0 = int(max(0, np.floor(min(a[0], b_[0], c[0])))); x1 = int(min(S - 1, np.ceil(max(a[0], b_[0], c[0]))))
    y0 = int(max(0, np.floor(min(a[1], b_[1], c[1])))); y1 = int(min(S - 1, np.ceil(max(a[1], b_[1], c[1]))))
    if x1 < x0 or y1 < y0: continue
    xs, ys = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
    d = (b_[1] - c[1]) * (a[0] - c[0]) + (c[0] - b_[0]) * (a[1] - c[1])
    if abs(d) < 1e-12: continue
    l1 = ((b_[1] - c[1]) * (xs - c[0]) + (c[0] - b_[0]) * (ys - c[1])) / d
    l2 = ((c[1] - a[1]) * (xs - c[0]) + (a[0] - c[0]) * (ys - c[1])) / d
    l3 = 1 - l1 - l2
    inside = (l1 >= -1e-4) & (l2 >= -1e-4) & (l3 >= -1e-4)
    if not inside.any(): continue
    z = l1 * Q[t[0], 2] + l2 * Q[t[1], 2] + l3 * Q[t[2], 2]
    yy = ys.astype(int); xx = xs.astype(int)
    m = inside & (z > zb[yy, xx])
    if not m.any(): continue
    if mode == 'tex':
        uv = (l1[m, None] * T[t[0]] + l2[m, None] * T[t[1]] + l3[m, None] * T[t[2]])
        col = colors(uv)
    else:
        col = np.tile((vc[t[0]] + vc[t[1]] + vc[t[2]]) / 3, (m.sum(), 1))
    n = Nq[t].mean(0); n /= max(1e-9, np.linalg.norm(n))
    sh = 0.55 + 0.45 * max(0.0, float(n @ light))
    zb[yy[m], xx[m]] = z[m]; img_out[yy[m], xx[m]] = col * sh
if os.environ.get('GRID'):
    step = float(os.environ.get('GRID'))
    def tox(v): return int((v - mid[0]) / span * S + S / 2)
    def toy(v): return int((v - mid[1]) / span * S + S / 2)
    lo_w = mid - span / 2; hi_w = mid + span / 2
    for axis_, lo_, hi_ in ((0, lo_w[0], hi_w[0]), (1, lo_w[1], hi_w[1])):
        for k in range(int(np.floor(lo_ / step)), int(np.ceil(hi_ / step)) + 1):
            v = (tox if axis_ == 0 else toy)(k * step)
            if not (0 <= v < S): continue
            col = np.array([0.1, 0.1, 0.1]) if k == 0 else np.array([0.9, 0.1, 0.1]) if k % 2 == 0 else np.array([0.2, 0.5, 1.0])
            if axis_ == 0: img_out[:, v] = img_out[:, v] * 0.4 + col * 0.6
            else: img_out[v, :] = img_out[v, :] * 0.4 + col * 0.6
    print('grid: x', np.round(lo_w[0], 3), '..', np.round(hi_w[0], 3), 'y', np.round(lo_w[1], 3), '..', np.round(hi_w[1], 3))
img8 = (np.clip(img_out[::-1], 0, 1) * 255).astype(np.uint8)
rows = b''.join(b'\x00' + img8[y].tobytes() for y in range(S))
def chunk(t, d): return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)
open(out, 'wb').write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', S, S, 8, 2, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(rows, 6)) + chunk(b'IEND', b''))
print('wrote', out)
