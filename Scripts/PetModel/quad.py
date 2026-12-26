# Side view (near side, looking along -z) of a prepared bird with a 0.1 grid
# (black lines at x = 0 and y = 0) and an outline drawn over it.
#   python3 -I quad.py tools_dir in.glb out.png "x,y;x,y;..." [side=near|far]
import sys, struct, zlib, subprocess, tempfile
sys.path.insert(0, sys.argv[1])
import numpy as np
import gl
src, out = sys.argv[2], sys.argv[3]
poly = [tuple(map(float, p.split(','))) for p in sys.argv[4].split(';') if p.strip()] if len(sys.argv) > 4 else []
far = len(sys.argv) > 5 and sys.argv[5] == 'far'
j, binb = gl.load(src)
prim = j['meshes'][0]['primitives'][0]; A = prim['attributes']
P = gl.acc(j, binb, A['POSITION']).astype(np.float64); T = gl.acc(j, binb, A['TEXCOORD_0'])
N = gl.acc(j, binb, A['NORMAL'])
I = gl.acc(j, binb, prim['indices']).reshape(-1, 3)
if far: P = P * [1, 1, -1]; N = N * [1, 1, -1]
data, m = gl.image_bytes(j, binb, j['textures'][j['materials'][0]['pbrMetallicRoughness']['baseColorTexture']['index']]['source'])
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
x0w, x1w = P[:, 0].min() - 0.03, P[:, 0].max() + 0.03
y0w, y1w = -0.03, P[:, 1].max() + 0.03
S = 900
k = S / max(x1w - x0w, y1w - y0w)
W_, H_ = int((x1w - x0w) * k), int((y1w - y0w) * k)
def tp(x, y): return (np.asarray(x) - x0w) * k, (np.asarray(y) - y0w) * k
XY = np.stack(tp(P[:, 0], P[:, 1]), 1)
out_img = np.ones((H_, W_, 3), np.float32) * 0.93
zb = np.full((H_, W_), -1e9)
for t in I:
    a, b_, c = XY[t]
    xa = int(max(0, np.floor(min(a[0], b_[0], c[0])))); xb = int(min(W_ - 1, np.ceil(max(a[0], b_[0], c[0]))))
    ya = int(max(0, np.floor(min(a[1], b_[1], c[1])))); yb = int(min(H_ - 1, np.ceil(max(a[1], b_[1], c[1]))))
    if xb < xa or yb < ya: continue
    xs, ys = np.meshgrid(np.arange(xa, xb + 1) + 0.5, np.arange(ya, yb + 1) + 0.5)
    d = (b_[1] - c[1]) * (a[0] - c[0]) + (c[0] - b_[0]) * (a[1] - c[1])
    if abs(d) < 1e-12: continue
    l1 = ((b_[1] - c[1]) * (xs - c[0]) + (c[0] - b_[0]) * (ys - c[1])) / d
    l2 = ((c[1] - a[1]) * (xs - c[0]) + (a[0] - c[0]) * (ys - c[1])) / d
    l3 = 1 - l1 - l2
    inside = (l1 >= -1e-4) & (l2 >= -1e-4) & (l3 >= -1e-4)
    if not inside.any(): continue
    z = l1 * P[t[0], 2] + l2 * P[t[1], 2] + l3 * P[t[2], 2]
    yy = ys.astype(int); xx = xs.astype(int)
    mm = inside & (z > zb[yy, xx])
    if not mm.any(): continue
    uv = l1[mm, None] * T[t[0]] + l2[mm, None] * T[t[1]] + l3[mm, None] * T[t[2]]
    px = np.clip((uv * [tw, th]).astype(int), 0, [tw - 1, th - 1])
    zb[yy[mm], xx[mm]] = z[mm]; out_img[yy[mm], xx[mm]] = img[px[:, 1], px[:, 0]]
for v in np.arange(np.ceil(x0w * 10), np.floor(x1w * 10) + 1):
    X = int((v / 10 - x0w) * k)
    col = np.array([0, 0, 0]) if v == 0 else np.array([0.9, 0.1, 0.1]) if v % 5 == 0 else np.array([0.3, 0.55, 1])
    out_img[:, X] = out_img[:, X] * 0.4 + col * 0.6
for v in np.arange(np.ceil(y0w * 10), np.floor(y1w * 10) + 1):
    Y = int((v / 10 - y0w) * k)
    col = np.array([0, 0, 0]) if v == 0 else np.array([0.9, 0.1, 0.1]) if v % 5 == 0 else np.array([0.3, 0.55, 1])
    out_img[Y, :] = out_img[Y, :] * 0.4 + col * 0.6
def dot(x, y, col, r=3):
    X, Y = tp(x, y); X, Y = int(X), int(Y)
    out_img[max(0, Y - r):Y + r + 1, max(0, X - r):X + r + 1] = col
for i in range(len(poly)):
    (xa, ya), (xb, yb) = poly[i], poly[(i + 1) % len(poly)]
    for t in np.linspace(0, 1, 400):
        dot(xa + (xb - xa) * t, ya + (yb - ya) * t, (1, 0.95, 0), 1)
for i, (x, y) in enumerate(poly):
    dot(x, y, (1, 0, 1) if i == 0 else (0, 1, 0), 4)
img8 = (np.clip(out_img[::-1], 0, 1) * 255).astype(np.uint8)
rows = b''.join(b'\x00' + img8[y].tobytes() for y in range(H_))
def chunk(t, d): return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)
open(out, 'wb').write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', W_, H_, 8, 2, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(rows, 6)) + chunk(b'IEND', b''))
print('wrote', out, 'x', round(x0w, 3), round(x1w, 3), 'y', round(y0w, 3), round(y1w, 3), 'px/unit', round(k, 1))
