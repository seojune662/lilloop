# Helpers for prep_bird.py: the model's colours seen from the near side, and
# the spread wing made from them.
import struct, subprocess, tempfile, zlib
import numpy as np


def read_image(data, mime, size=None):
    """Decode PNG/JPEG bytes to float RGB (rows top to bottom) with sips."""
    with tempfile.TemporaryDirectory() as td:
        raw = td + '/i' + ('.png' if mime == 'image/png' else '.jpg'); open(raw, 'wb').write(data)
        cmd = ['/usr/bin/sips']
        if size: cmd += ['-z', str(size), str(size)]
        subprocess.run(cmd + ['-s', 'format', 'bmp', raw, '--out', td + '/o.bmp'], check=True, capture_output=True)
        b = open(td + '/o.bmp', 'rb').read()
    off = struct.unpack('<I', b[10:14])[0]; w, h = struct.unpack('<ii', b[18:26]); bpp = struct.unpack('<H', b[28:30])[0]
    rowb = (w * (bpp // 8) + 3) // 4 * 4
    img = np.frombuffer(b[off:off + abs(h) * rowb], np.uint8).reshape(abs(h), rowb)[:, :w * (bpp // 8)].reshape(abs(h), w, bpp // 8)
    if h > 0: img = img[::-1]
    return img[:, :, :3][:, :, ::-1].astype(np.float32) / 255


def write_jpeg(img, path, quality='82'):
    """Float RGB (rows top to bottom) to a JPEG file through a PNG and sips."""
    h, w = img.shape[:2]
    img8 = (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)
    rows = b''.join(b'\x00' + img8[y].tobytes() for y in range(h))
    def chunk(t, d): return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)
    with tempfile.TemporaryDirectory() as td:
        open(td + '/i.png', 'wb').write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0))
                                        + chunk(b'IDAT', zlib.compress(rows, 6)) + chunk(b'IEND', b''))
        subprocess.run(['/usr/bin/sips', '-s', 'format', 'jpeg', '-s', 'formatOptions', quality, td + '/i.png', '--out', path],
                       check=True, capture_output=True)


def sample(img, uv):
    """Bilinear texture lookup, uv in [0, 1] with v down."""
    h, w = img.shape[:2]
    x = np.clip(uv[..., 0] * w - 0.5, 0, w - 1.001); y = np.clip(uv[..., 1] * h - 0.5, 0, h - 1.001)
    x0 = x.astype(int); y0 = y.astype(int); fx = (x - x0)[..., None]; fy = (y - y0)[..., None]
    return ((img[y0, x0] * (1 - fx) + img[y0, x0 + 1] * fx) * (1 - fy)
            + (img[y0 + 1, x0] * (1 - fx) + img[y0 + 1, x0 + 1] * fx) * fy)


def side_albedo(P, T, I, tex, lo, hi, ppu=1600, far=False):
    """Unlit colours of the surface nearest the viewer looking along -z (or
    +z when `far`), over the box lo..hi (x, y). Returns (image, lo, ppu),
    rows bottom to top, and a mask of pixels hit."""
    Z = -P[:, 2] if far else P[:, 2]
    W_ = int((hi[0] - lo[0]) * ppu) + 1; H_ = int((hi[1] - lo[1]) * ppu) + 1
    XY = (P[:, :2] - lo) * ppu
    zb = np.full((H_, W_), -1e9); uvb = np.zeros((H_, W_, 2))
    tri = I.reshape(-1, 3)
    txy = XY[tri]
    keep = (txy[:, :, 0].max(1) >= 0) & (txy[:, :, 0].min(1) < W_) & (txy[:, :, 1].max(1) >= 0) & (txy[:, :, 1].min(1) < H_)
    for t in tri[keep]:
        a, b, c = XY[t]
        x0 = int(max(0, np.floor(min(a[0], b[0], c[0])))); x1 = int(min(W_ - 1, np.ceil(max(a[0], b[0], c[0]))))
        y0 = int(max(0, np.floor(min(a[1], b[1], c[1])))); y1 = int(min(H_ - 1, np.ceil(max(a[1], b[1], c[1]))))
        if x1 < x0 or y1 < y0: continue
        xs, ys = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(d) < 1e-12: continue
        l1 = ((b[1] - c[1]) * (xs - c[0]) + (c[0] - b[0]) * (ys - c[1])) / d
        l2 = ((c[1] - a[1]) * (xs - c[0]) + (a[0] - c[0]) * (ys - c[1])) / d
        l3 = 1 - l1 - l2
        inside = (l1 >= -1e-4) & (l2 >= -1e-4) & (l3 >= -1e-4)
        if not inside.any(): continue
        z = l1 * Z[t[0]] + l2 * Z[t[1]] + l3 * Z[t[2]]
        yy = ys.astype(int); xx = xs.astype(int)
        m = inside & (z > zb[yy, xx])
        if not m.any(): continue
        zb[yy[m], xx[m]] = z[m]
        uvb[yy[m], xx[m]] = l1[m, None] * T[t[0]] + l2[m, None] * T[t[1]] + l3[m, None] * T[t[2]]
    hit = zb > -1e8
    col = sample(tex, uvb)
    col[~hit] = 0
    return col, hit


def lookup(col, lo, ppu, xy):
    """Colour of side_albedo's image at points xy (bilinear)."""
    H_, W_ = col.shape[:2]
    p = (np.asarray(xy) - lo) * ppu - 0.5
    uv = np.stack([(p[..., 0] + 0.5) / W_, (p[..., 1] + 0.5) / H_], -1)
    return sample(col, uv)


def planform(cfg, s):
    """Leading edge (x, ahead of the root) and chord along the span s in 0..1."""
    L, Cr, sw = cfg['span'], cfg['chord'], cfg.get('wrist', 0.42)
    arm = np.clip(s / sw, 0, 1); hand = np.clip((s - sw) / (1 - sw), 0, 1)
    le = Cr * 0.28 + 0.06 * Cr * np.sin(np.pi * arm / 2) * (1 - hand) - cfg.get('sweep', 0.12) * L * hand ** 1.4
    ch = Cr * (1 - 0.12 * arm) * (1 - (1 - cfg.get('tip', 0.3)) * hand ** cfg.get('taper', 1.1))
    r = cfg.get('round', 0.15)
    e = np.clip((s - (1 - r)) / r, 0, 1)
    shrink = ch - ch * np.sqrt(np.clip(1 - 0.94 * e * e, 0, 1))
    return le - 0.4 * shrink, ch - shrink


def resize(img, h, w):
    """Area-ish resample of a float image to h x w (box filter then bilinear)."""
    H, W = img.shape[:2]
    k = max(1, int(min(H / max(1, h), W / max(1, w))))
    if k > 1:
        Hc, Wc = H // k * k, W // k * k
        img = img[:Hc, :Wc].reshape(Hc // k, k, Wc // k, k, -1).mean((1, 3))
    H, W = img.shape[:2]
    ys = (np.arange(h) + 0.5) / h; xs = (np.arange(w) + 0.5) / w
    uv = np.stack(np.meshgrid(xs, ys), -1)
    return sample(img, uv)
