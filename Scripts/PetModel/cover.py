# The plumage under a folded wing, for the cover that hides the folded wing
# painted on a model's flank while the spread wing is out (prep_bird.py).
import numpy as np


def grow(poly, d):
    """A polygon pushed out by d along its vertex normals."""
    poly = np.asarray(poly, float)
    c = poly.mean(0)
    out = []
    n = len(poly)
    area = 0.5 * np.sum(poly[:, 0] * np.roll(poly[:, 1], -1) - np.roll(poly[:, 0], -1) * poly[:, 1])
    s = 1.0 if area > 0 else -1.0
    for i in range(n):
        a, b, cc = poly[i - 1], poly[i], poly[(i + 1) % n]
        e1 = b - a; e2 = cc - b
        n1 = s * np.array([e1[1], -e1[0]]) / max(1e-9, np.linalg.norm(e1))
        n2 = s * np.array([e2[1], -e2[0]]) / max(1e-9, np.linalg.norm(e2))
        m = n1 + n2
        m /= max(1e-9, np.linalg.norm(m))
        cosang = max(0.35, float(m @ n1))
        out.append(b + m * d / cosang)
    return np.array(out)


def _mask(poly, lo, ppu, shape):
    H, W = shape
    xs = lo[0] + (np.arange(W) + 0.5) / ppu
    ys = lo[1] + (np.arange(H) + 0.5) / ppu
    X, Y = np.meshgrid(xs, ys)
    inside = np.zeros(shape, bool)
    x0, y0 = poly[:, 0], poly[:, 1]
    x1, y1 = np.roll(x0, -1), np.roll(y0, -1)
    for a, b, c, d in zip(x0, y0, x1, y1):
        if b == d:
            continue
        cond = (Y >= min(b, d)) & (Y < max(b, d))
        xi = a + (Y - b) * (c - a) / (d - b)
        inside ^= cond & (X < xi)
    return inside


def fill(img, hit, poly, lo, ppu, log=print, grain=1.1):
    """Paint the folded wing's place (poly, a little grown) from the
    plumage above and below it, mirrored across its edges so the feathers
    run on; what neither side reaches is smoothed in from round it.
    `img`/`hit` are side_albedo's (rows bottom to top)."""
    H, W = hit.shape
    region = _mask(grow(poly, 0.008), lo, ppu, hit.shape) & hit
    out = img.copy()
    known = hit & ~region
    gap = 5
    unknown = np.zeros(hit.shape, bool)
    for c in range(W):
        rows = np.where(region[:, c])[0]
        if len(rows) == 0:
            continue
        rb, rt = rows.min(), rows.max()
        r = rows
        frac = (r - rb) / max(1, rt - rb)
        frac = frac * frac * (3 - 2 * frac)
        r_b = rb - (r - rb) - gap
        r_a = rt + (rt - r) + gap
        vb = (r_b >= 0) & (r_b < H)
        va = (r_a >= 0) & (r_a < H)
        vb[vb] &= known[r_b[vb], c]
        va[va] &= known[r_a[va], c]
        wb = vb * (1 - frac) + 1e-6 * vb
        wa = va * frac + 1e-6 * va
        tot = wb + wa
        ok = tot > 0
        col = np.zeros((len(r), 3))
        if ok.any():
            cb = np.where(vb[:, None], img[np.clip(r_b, 0, H - 1), c], 0)
            ca = np.where(va[:, None], img[np.clip(r_a, 0, H - 1), c], 0)
            col[ok] = (cb[ok] * wb[ok, None] + ca[ok] * wa[ok, None]) / tot[ok, None]
        out[r[ok], c] = col[ok]
        unknown[r[~ok], c] = True
    # Smooth fill for what the mirrors missed.
    have = hit & ~unknown
    if unknown.any():
        f = out.copy()
        for _ in range(300):
            acc = np.zeros_like(f); cnt = np.zeros(hit.shape)
            for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                sh = np.roll(have, (dy, dx), (0, 1))
                acc += np.roll(f, (dy, dx), (0, 1)) * sh[..., None]
                cnt += sh
            upd = unknown & (cnt > 0)
            f[upd] = acc[upd] / cnt[upd][:, None]
            have = have | upd
        out[unknown] = f[unknown]
    # The mirrors give the colours; the feathering over them comes from
    # pieces of the plumage round the folded wing (their fine detail only),
    # laid in overlapping tiles, so the place reads as more of the same
    # plumage, not a smooth patch.
    low = blur(out, 18)
    known_patch = hit & ~grow_mask(region, 4)
    detail = img - blur(np.where(hit[..., None], img, low), 10)
    P_ = 40; step = 26
    ii = integral(known_patch)
    ys, xs = np.where(region)
    rows_lo, rows_hi = max(0, ys.min() - 140), min(H - P_, ys.max() + 140)
    cols_lo, cols_hi = max(0, xs.min() - 60), min(W - P_, xs.max() + 60)
    cand = []
    for y in range(rows_lo, rows_hi, 4):
        for x in range(cols_lo, cols_hi, 4):
            if box(ii, y, x, P_) == P_ * P_:
                cand.append((y, x))
    acc = np.zeros_like(img); wsum = np.zeros(hit.shape)
    win = np.outer(np.hanning(P_ + 2)[1:-1], np.hanning(P_ + 2)[1:-1])
    rng = np.random.default_rng(3)
    if cand:
        cand = np.array(cand)
        for y in range(max(0, ys.min() - P_ // 2), min(H - P_, ys.max()), step):
            for x in range(max(0, xs.min() - P_ // 2), min(W - P_, xs.max()), step):
                if not region[y:y + P_, x:x + P_].any():
                    continue
                # A source near in height, so the feathers keep their size and way.
                near = cand[np.abs(cand[:, 0] - y) < 120]
                sy, sx = (near if len(near) else cand)[rng.integers(len(near) if len(near) else len(cand))]
                acc[y:y + P_, x:x + P_] += detail[sy:sy + P_, sx:sx + P_] * win[..., None]
                wsum[y:y + P_, x:x + P_] += win
    tex = acc / np.maximum(wsum, 1e-6)[..., None]
    synth = np.clip(low + grain * tex, 0, 1)
    # Blend in from the edge of the place over a few pixels.
    edge = blur(region.astype(float)[..., None], 5)[..., 0]
    a = np.clip(edge * 2 - 0.2, 0, 1) * region
    out = np.where(region[..., None], out * (1 - a[..., None]) + synth * a[..., None], out)
    # Outside the body: the nearest colour, so sampling at the edge is clean.
    have = hit.copy()
    for _ in range(40):
        if have.all():
            break
        acc = np.zeros_like(out); cnt = np.zeros(hit.shape)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            sh = np.roll(have, (dy, dx), (0, 1))
            acc += np.roll(out, (dy, dx), (0, 1)) * sh[..., None]
            cnt += sh
        upd = ~have & (cnt > 0)
        out[upd] = acc[upd] / cnt[upd][:, None]
        have |= upd
    log('cover: %d pixels refilled, %d smoothed in' % (region.sum(), unknown.sum()))
    return out, region


def blur(img, r):
    """Box blur of radius r, three passes (near Gaussian), edges clamped."""
    out = img.astype(float)
    for _ in range(3):
        for ax in (0, 1):
            n = out.shape[ax]
            pad = [(0, 0)] * out.ndim
            pad[ax] = (r + 1, r)
            c = np.cumsum(np.pad(out, pad, mode='edge'), axis=ax)
            hi = np.take(c, np.arange(2 * r + 1, 2 * r + 1 + n), axis=ax)
            lo = np.take(c, np.arange(0, n), axis=ax)
            out = (hi - lo) / (2 * r + 1)
    return out


def grow_mask(m, r):
    out = m.copy()
    for _ in range(r):
        out = out | np.roll(out, 1, 0) | np.roll(out, -1, 0) | np.roll(out, 1, 1) | np.roll(out, -1, 1)
    return out


def integral(m):
    return np.pad(np.cumsum(np.cumsum(m.astype(np.int64), 0), 1), ((1, 0), (1, 0)))


def box(ii, y, x, n):
    return ii[y + n, x + n] - ii[y, x + n] - ii[y + n, x] + ii[y, x]
