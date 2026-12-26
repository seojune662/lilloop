# Orthographic point-splat pictures of a mesh, for looking at a model while
# preparing it. No window, no Blender: numpy, zlib and sips only.
import struct, zlib, subprocess, tempfile, os
import numpy as np


def png_bytes(rgb):
    h, w = rgb.shape[:2]
    a = np.ascontiguousarray(rgb.astype(np.uint8))
    rows = b''.join(b'\x00' + a[y].tobytes() for y in range(h))
    def chunk(t, d):
        return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)
    return b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0)) + \
        chunk(b'IDAT', zlib.compress(rows, 6)) + chunk(b'IEND', b'')


def read_image(data, mime, size=None):
    """Decode an embedded image (JPEG/PNG bytes) to float RGB in 0..1, top row first."""
    with tempfile.TemporaryDirectory() as td:
        src = os.path.join(td, 'in' + ('.png' if mime == 'image/png' else '.jpg'))
        open(src, 'wb').write(data)
        args = ['/usr/bin/sips']
        if size: args += ['-z', str(size), str(size)]
        args += ['-s', 'format', 'bmp', src, '--out', td + '/o.bmp']
        subprocess.run(args, check=True, capture_output=True)
        b = open(td + '/o.bmp', 'rb').read()
    off = struct.unpack('<I', b[10:14])[0]; w, h = struct.unpack('<ii', b[18:26]); bpp = struct.unpack('<H', b[28:30])[0]
    row = ((w * bpp // 8) + 3) // 4 * 4
    a = np.frombuffer(b[off:off + abs(h) * row], np.uint8).reshape(abs(h), row)[:, :w * (bpp // 8)].reshape(abs(h), w, bpp // 8)
    if h > 0: a = a[::-1]
    return a[:, :, :3][:, :, ::-1].astype(np.float32) / 255


def sample(img, uv):
    h, w = img.shape[:2]
    px = np.clip((uv * [w, h]).astype(int), 0, [w - 1, h - 1])
    return img[px[:, 1], px[:, 0]]


VIEWS = {
    # name: (right axis, up axis, toward-viewer axis)
    'side': (np.array([1., 0, 0]), np.array([0, 1., 0]), np.array([0, 0, 1.])),
    'far': (np.array([-1., 0, 0]), np.array([0, 1., 0]), np.array([0, 0, -1.])),
    'front': (np.array([0, 0, -1.]), np.array([0, 1., 0]), np.array([1., 0, 0])),
    'back': (np.array([0, 0, 1.]), np.array([0, 1., 0]), np.array([-1., 0, 0])),
    'top': (np.array([1., 0, 0]), np.array([0, 0, -1.]), np.array([0, 1., 0])),
    'q34': (np.array([0.707, 0, -0.707]), np.array([0, 1., 0]), np.array([0.707, 0, 0.707])),
}


def render(P, C, view, lo, hi, px=360, r=1, marks=None, N=None):
    """P points, C colours 0..1, view a name in VIEWS, lo/hi the box in the
    view's own (right, up) axes. Shaded a little by normals if given."""
    right, up, toward = VIEWS[view]
    u = P @ right; v = P @ up; d = P @ toward
    W = int(px); H = int(px * (hi[1] - lo[1]) / (hi[0] - lo[0]))
    x = ((u - lo[0]) / (hi[0] - lo[0]) * (W - 1)).astype(int)
    y = ((hi[1] - v) / (hi[1] - lo[1]) * (H - 1)).astype(int)
    col = C.copy()
    if N is not None:
        light = np.clip(N @ (toward * 0.6 + up * 0.6 + right * 0.2) / 1.0, 0, 1)
        col = col * (0.55 + 0.45 * light[:, None])
    img = np.full((H, W, 3), 238, np.float32)
    depth = np.full((H, W), -1e9)
    order = np.argsort(d)          # far first; nearer overwrite
    for dx in range(-r, r + 1):
        for dy in range(-r, r + 1):
            xx = x[order] + dx; yy = y[order] + dy
            ok = (xx >= 0) & (xx < W) & (yy >= 0) & (yy < H)
            xx, yy, oo = xx[ok], yy[ok], order[ok]
            img[yy, xx] = col[oo] * 255
    if marks:
        for (p, c) in marks:
            mx = int((p @ right - lo[0]) / (hi[0] - lo[0]) * (W - 1)); my = int((hi[1] - p @ up) / (hi[1] - lo[1]) * (H - 1))
            for k in range(-3, 4):
                for (a, b) in ((mx + k, my), (mx, my + k)):
                    if 0 <= a < W and 0 <= b < H: img[b, a] = np.array(c) * 255
    return img


def sheet(P, C, path, views=('side', 'front', 'top', 'q34'), px=360, marks=None, N=None, pad=0.05):
    tiles = []
    for vname in views:
        right, up, _ = VIEWS[vname]
        u = P @ right; v = P @ up
        lo = np.array([u.min(), v.min()]) - pad; hi = np.array([u.max(), v.max()]) + pad
        side = max(hi - lo)
        c = (lo + hi) / 2
        lo, hi = c - side / 2, c + side / 2
        tiles.append(render(P, C, vname, lo, hi, px, marks=marks, N=N))
    h = max(t.shape[0] for t in tiles)
    tiles = [np.pad(t, ((0, h - t.shape[0]), (0, 4), (0, 0)), constant_values=255) for t in tiles]
    open(path, 'wb').write(png_bytes(np.concatenate(tiles, 1)))


PALETTE = np.array([
    [0.90, 0.10, 0.10], [0.10, 0.60, 0.10], [0.10, 0.20, 0.90], [0.95, 0.70, 0.05], [0.70, 0.10, 0.80],
    [0.05, 0.75, 0.80], [0.55, 0.35, 0.10], [0.95, 0.45, 0.60], [0.40, 0.40, 0.40], [0.60, 0.80, 0.20],
    [0.20, 0.10, 0.50], [0.90, 0.55, 0.30], [0.30, 0.55, 0.95], [0.80, 0.80, 0.50], [0.10, 0.40, 0.30],
    [0.50, 0.00, 0.20],
])


def label_colors(labels):
    return PALETTE[np.asarray(labels) % len(PALETTE)]


def densify(P, I, attrs, n=4):
    """Points spread over every triangle (a barycentric grid of n steps a
    side), with each attribute array interpolated."""
    tri = I.reshape(-1, 3)
    g = np.array([(a / n, b / n, 1 - a / n - b / n) for a in range(n + 1) for b in range(n + 1 - a)])
    out = [np.einsum('sk,tkd->tsd', g, P[tri]).reshape(-1, P.shape[1])]
    for X in attrs:
        out.append(np.einsum('sk,tkd->tsd', g, X[tri]).reshape(-1, X.shape[1]))
    return out
