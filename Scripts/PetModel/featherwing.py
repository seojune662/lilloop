# Feathered spread wings for prep_bird.py.
#
# Each flight feather is a blade of its own (secondaries on the arm,
# primaries fanned from the hand), so the wing's edge is made of feathers:
# an owl's fingered primaries and scalloped secondaries, a duck's or a
# puffin's pointed tip, a macaw's long tapered hand. The coverts are a band
# over their bases. Everything is laid out in the wing's plan: `a` out
# from the root along the span, `x` ahead. Both faces are painted on plan
# pictures (the outer face and the underside) from the species' own wing,
# so a texture coordinate is just a place in the plan.
#
# Each feather is tilted across its width, its outer vane up: where two
# neighbours overlap, the one nearer the body lies on top, as the real
# ones do, without stacking the whole wing into a slab.
import numpy as np


def ss(e0, e1, x):
    t = np.clip((np.asarray(x, float) - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


class Feather:
    def __init__(self, kind, index, base, d, length, width, tip='round', tipR=0.8,
                 emarg=0.0, emt=0.7, lead=0.38, bone='hand'):
        self.kind, self.index, self.bone = kind, index, bone
        self.base = np.asarray(base, float)
        self.d = np.asarray(d, float) / np.linalg.norm(d)
        self.n = np.array([-self.d[1], self.d[0]])          # toward the outer (leading) vane
        self.l, self.w = float(length), float(width)
        self.tip, self.tipR, self.emarg, self.emt, self.lead = tip, tipR, emarg, emt, lead

    def half(self, t):
        """Half widths (outer vane, inner vane) at t along the feather."""
        t = np.clip(np.asarray(t, float), 0, 1)
        sh = 0.72 + 0.28 * ss(0.0, 0.22, t)
        if self.tip == 'round':
            r = min(0.6, self.tipR * self.w / self.l)
            u = np.clip((t - (1 - r)) / r, 0, 1)
            sh = sh * np.sqrt(np.clip(1 - u * u, 0, 1))
        else:
            r = min(0.7, self.tipR)
            u = np.clip((t - (1 - r)) / r, 0, 1)
            sh = sh * (1 - u ** 1.7)
        lead = self.lead * self.w * sh
        trail = (1 - self.lead) * self.w * sh
        if self.emarg > 0:
            cut = ss(self.emt - 0.12, self.emt + 0.02, t)
            trail = trail * (1 - self.emarg * cut)
            lead = lead * (1 - 0.55 * self.emarg * cut)
        return lead, trail

    def local(self, A, X):
        """t along, s across (-1 inner edge .. 1 outer edge) and how far
        outside the feather each plan point is (negative inside)."""
        rel = np.stack([A - self.base[0], X - self.base[1]], -1)
        t = rel @ self.d / self.l
        q = rel @ self.n
        lead, trail = self.half(t)
        s = np.where(q >= 0, q / np.maximum(lead, 1e-6), q / np.maximum(trail, 1e-6))
        out = np.maximum.reduce([q - lead, -trail - q, (t - 1) * self.l, -t * self.l])
        return t, s, out

    def outline(self, n=48):
        t = np.linspace(0, 1, n)
        lead, trail = self.half(t)
        c = self.base + np.outer(t * self.l, self.d)
        return np.concatenate([c - trail[:, None] * self.n, (c + lead[:, None] * self.n)[::-1]])


class Layout:
    pass


def layout(w):
    """Every feather of one wing in plan, from the wing's measures and its
    species' feathering (birdcfg WINGS[actor]['feathers'])."""
    F = w['feathers']
    L, Cr, sw = w['span'], w['chord'], w.get('wrist', 0.42)
    aw = sw * L
    le0 = 0.28 * Cr
    lew = le0 + F.get('bulge', 0.05) * Cr
    boff = F.get('bone', 0.12) * Cr
    psi = np.radians(F.get('psi', 8.0))
    hl = F.get('hand', 0.42) * (L - aw)
    hdir = np.array([np.cos(psi), -np.sin(psi)])
    hfwd = np.array([np.sin(psi), np.cos(psi)])
    W = np.array([aw, lew - boff])
    # Primaries: bases along the hand, fanned from straight back (the
    # innermost) to nearly straight out (the outermost), as long as the
    # species' profile has them, the farthest tip at the span.
    nP = F.get('nP', 10)
    prof = np.array(F['prof'], float)
    kk = np.arange(nP) / (nP - 1)
    p0 = F.get('p0', 0.06)
    pb = W + np.outer(p0 + (1 - p0) * kk, hdir * hl)
    th = np.radians(F['th_in'] + (F['th_out'] - F['th_in']) * kk ** F.get('gamma', 1.0))
    pd = np.stack([np.cos(th), -np.sin(th)], -1)
    ok = pd[:, 0] > 0.05
    lmax = np.min((L - pb[ok, 0]) / (prof[ok] * pd[ok, 0]))
    pl = prof * lmax
    tips = pb + pd * pl[:, None]
    gaps = np.linalg.norm(np.diff(tips, axis=0), axis=1)
    sp = np.empty(nP)
    sp[0], sp[-1] = gaps[0], gaps[-1]
    sp[1:-1] = 0.5 * (gaps[:-1] + gaps[1:])
    pw = np.clip(F.get('pov', 1.5) * sp, F.get('pwmin', 0.10) * lmax, F.get('pwmax', 0.24) * lmax)
    # Secondaries: along the arm, pointing back (a little out near the
    # wrist), their tips on a line from the root's trailing edge to the
    # innermost primary's tip.
    nS = F.get('nS', 12)
    a0 = 0.02 * L
    sa = a0 + (aw - a0) * (np.arange(nS) + 0.5) / nS
    def le_arm(a):
        return le0 + (lew - le0) * np.sin(np.pi / 2 * np.clip(a / aw, 0, 1))
    sb = np.stack([sa, le_arm(sa) - boff], -1)
    lean = np.radians(F.get('lean', 12.0)) * (sa / aw) ** 2
    sd = np.stack([np.sin(lean), -np.cos(lean)], -1)
    te0 = le0 - Cr
    tew = tips[0, 1] + F.get('tew', 0.0) * Cr
    te = te0 + (tew - te0) * (sa / aw) ** F.get('tep', 1.0)
    sl = (sb[:, 1] - te) / np.cos(lean)
    swid = F.get('sov', 1.6) * (aw - a0) / nS

    feathers = []
    stip = F.get('stip', 'round')
    for j in range(nS):
        feathers.append(Feather('S', j, sb[j], sd[j], sl[j], swid, tip=stip, tipR=F.get('stipR', 0.9),
                                lead=0.40, bone='arm'))
    fingers = F.get('fingers', 0)
    for k in range(nP):
        point = F.get('ptip', 'round') == 'point' and k >= F.get('pointFrom', 0)
        feathers.append(Feather('P', k, pb[k], pd[k], pl[k], pw[k], tip='point' if point else 'round',
                                tipR=F.get('ppointR', 0.45) if point else F.get('ptipR', 0.85),
                                emarg=F.get('emarg', 0.0) if k >= nP - fingers else 0.0,
                                emt=F.get('emt', 0.62), lead=0.36, bone='hand'))
    # The covert band: from the leading edge back over the feathers' bases,
    # its trailing edge through the tips of the greater coverts.
    cs, cp = F.get('cov', 0.40), F.get('pcov', 0.30)
    lead_pts = [np.array([0.0, le0])]
    trail_pts = []
    bone_pts = [np.array([0.0, le0 - boff])]
    for j in range(nS):
        lead_pts.append(np.array([sa[j], le_arm(sa[j])]))
        trail_pts.append(sb[j] + sd[j] * cs * sl[j])
        bone_pts.append(sb[j])
    trail_pts.insert(0, np.array([0.0, trail_pts[0][1]]))
    for k in range(nP):
        lead_pts.append(pb[k] + hfwd * boff * (1 - 0.7 * kk[k]))
        trail_pts.append(pb[k] + pd[k] * cp * (1 - 0.35 * kk[k]) * pl[k])
        bone_pts.append(pb[k])
    f10 = feathers[-1]
    end = pb[-1] + pd[-1] * cp * 0.65 * pl[-1]
    lead_pts.append(end + f10.n * 0.30 * f10.w)
    trail_pts.append(end - f10.n * 0.40 * f10.w)
    bone_pts.append(end)

    lay = Layout()
    lay.L, lay.Cr, lay.aw, lay.le0 = L, Cr, aw, le0
    lay.W = W
    lay.feathers = feathers
    lay.nS, lay.nP = nS, nP
    lay.lead = np.array(lead_pts)
    lay.trail = np.array(trail_pts)
    lay.bones = np.array(bone_pts)
    lay.cov = (cs, cp)
    lay.tilt = F.get('tilt', 0.07)
    lay.camber = F.get('camber', 0.05)
    lay.curl = F.get('curl', 0.035)
    allp = np.concatenate([f.outline() for f in feathers] + [lay.lead])
    lay.lo = allp.min(0) - 0.01
    lay.hi = allp.max(0) + 0.01
    lay.tip = allp[np.argmax(allp[:, 0])]
    return lay


def height(lay, a, x):
    """The wing's camber and the hand's curl, in plan."""
    a = np.asarray(a, float)
    x = np.asarray(x, float)
    le = np.interp(a, lay.lead[:, 0], lay.lead[:, 1])
    chord = lay.Cr * (1 - 0.35 * np.clip(a / lay.L, 0, 1))
    c = np.clip((le - x) / chord, 0, 1)
    h = lay.camber * chord * np.sin(np.pi * c) * (1 - 0.45 * np.clip(a / lay.L, 0, 1))
    hand = np.clip((a - lay.aw) / (lay.L - lay.aw), 0, 1)
    return h + lay.curl * lay.L * hand * hand


# ---------------------------------------------------------------- geometry

T_ROUND = np.array([0, 0.12, 0.25, 0.38, 0.5, 0.6, 0.7, 0.78, 0.85, 0.9, 0.94, 0.97, 0.99, 1.0])


def mesh(lay, R, mz, arm, hand, uv_top, uv_under):
    """Vertices of one wing on the body: plan (a, x) and height go to
    R + (x, y, mz * a). `uv_top`/`uv_under` take plan points to texture
    coordinates. Bones `arm` and `hand` are joint indices."""
    P, N, T, J, Wt, I = [], [], [], [], [], []
    eps = 0.00025
    stack = 0.00022
    nF = len(lay.feathers)

    def put(pl, y, nrm, uv, wa):
        base = len(P)
        for p_, y_, uv_, w_ in zip(pl, y, uv, wa):
            P.append([R[0] + p_[1], R[1] + y_, R[2] + mz * p_[0]])
            N.append(nrm)
            T.append(uv_)
            J.append([arm, hand, 0, 0])
            Wt.append([1 - w_, w_, 0, 0])
        return base

    def grid(base, rows, cols):
        for r in range(rows - 1):
            for c in range(cols - 1):
                a_ = base + r * cols + c
                I.extend([a_, a_ + cols, a_ + 1, a_ + 1, a_ + cols, a_ + cols + 1])

    hand_w = lambda a: ss(lay.aw - 0.03, lay.aw + 0.04, a)
    for rank, f in enumerate(lay.feathers):
        t = T_ROUND
        lead, trail = f.half(t)
        cols = np.array([-1.0, 0.0, 1.0])
        pts, q = [], []
        for ti, li, tr in zip(t, lead, trail):
            c = f.base + f.d * ti * f.l
            for cc in cols:
                off = li if cc > 0 else tr
                pts.append(c + f.n * cc * off)
                q.append(cc * off)
        pts = np.array(pts)
        q = np.array(q)
        hgt = height(lay, pts[:, 0], pts[:, 1]) + lay.tilt * q + (nF - rank) * stack
        w_ = np.full(len(pts), 1.0 if f.bone == 'hand' else 0.0)
        b = put(pts, hgt + eps, [0, 1, 0], uv_top(pts), w_)
        grid(b, len(t), 3)
        b = put(pts, hgt - eps, [0, -1, 0], uv_under(pts), w_)
        grid(b, len(t), 3)
    # The covert band, over the bases: a top face above every feather and
    # an underside below, closed along the leading edge.
    maxlead = max(f.half(np.array([0.5]))[0][0] for f in lay.feathers)
    maxtrail = max(f.half(np.array([0.5]))[1][0] for f in lay.feathers)
    up = lay.tilt * maxlead + nF * stack + 0.0025
    down = lay.tilt * maxtrail + 0.0025
    n = len(lay.lead)
    rows = 5
    pts = []
    for r in range(rows):
        f_ = r / (rows - 1)
        pts.extend(lay.lead * (1 - f_) + lay.trail * f_)
    pts = np.array(pts)
    base_h = height(lay, pts[:, 0], pts[:, 1])
    # The band thins toward its trailing edge.
    fr = np.repeat(np.arange(rows) / (rows - 1), n)
    thick = 1 - 0.55 * fr
    w_ = hand_w(pts[:, 0])
    b = put(pts, base_h + up * thick, [0, 1, 0], uv_top(pts), w_)
    grid(b, rows, n)
    b = put(pts, base_h - down * thick, [0, -1, 0], uv_under(pts), w_)
    grid(b, rows, n)
    # Leading edge: a rounded strip from the top face to the underside.
    lp = lay.lead
    tang = np.gradient(lp, axis=0)
    tang /= np.linalg.norm(tang, axis=1, keepdims=True)
    fwd = np.stack([-tang[:, 1], tang[:, 0]], -1)
    fwd *= np.sign((fwd[:, 1]).sum() or 1)
    hb = height(lay, lp[:, 0], lp[:, 1])
    ring = [(up, 0.0, 0.0), (0.55 * up, 0.0025, 0.6), (0.0, 0.0035, 1.0), (-0.55 * down, 0.0025, 0.6), (-down, 0.0, 0.0)]
    inner = lp - fwd * 0.004
    b = len(P)
    for k, (yy, ahead, out) in enumerate(ring):
        pl_ = lp + fwd * ahead
        for i in range(n):
            nrm2 = fwd[i] * out
            nrm = np.array([nrm2[1], np.sign(yy) * (1 - out) if yy != 0 else 0.0, mz * nrm2[0]])
            nrm = nrm / max(1e-9, np.linalg.norm(nrm))
            uv = uv_top(inner[i:i + 1])[0] if yy >= 0 else uv_under(inner[i:i + 1])[0]
            P.append([R[0] + pl_[i, 1], R[1] + hb[i] + yy, R[2] + mz * pl_[i, 0]])
            N.append(nrm.tolist())
            T.append(uv)
            J.append([arm, hand, 0, 0])
            ww = float(hand_w(lp[i, 0]))
            Wt.append([1 - ww, ww, 0, 0])
    grid(b, len(ring), n)
    return [np.array(v, float) for v in (P, N, T)] + [np.array(J, np.int64), np.array(Wt, float), np.array(I, np.int64)]


# ---------------------------------------------------------------- painting

def _poly_mask(poly, A, X):
    """Even-odd fill of a plan polygon over pixel centres A, X."""
    inside = np.zeros(A.shape, bool)
    x0, y0 = poly[:, 0], poly[:, 1]
    x1, y1 = np.roll(x0, -1), np.roll(y0, -1)
    for a_, b_, c_, d_ in zip(x0, y0, x1, y1):
        if b_ == d_:
            continue
        cond = (X >= min(b_, d_)) & (X < max(b_, d_))
        xi = a_ + (X - b_) * (c_ - a_) / (d_ - b_)
        inside ^= cond & (A < xi)
    return inside


def _noise(shape, scale_px, rng, octaves=3):
    """Smooth value noise in about -1..1."""
    h, w = shape
    out = np.zeros(shape)
    amp, tot = 1.0, 0.0
    s = scale_px
    for _ in range(octaves):
        gh, gw = int(h / s) + 3, int(w / s) + 3
        g = rng.standard_normal((gh, gw))
        yy = np.arange(h) / s
        xx = np.arange(w) / s
        y0 = yy.astype(int); x0 = xx.astype(int)
        fy = (yy - y0)[:, None]; fx = (xx - x0)[None, :]
        fy = fy * fy * (3 - 2 * fy); fx = fx * fx * (3 - 2 * fx)
        a = g[y0][:, x0]; b = g[y0][:, x0 + 1]; c = g[y0 + 1][:, x0]; d = g[y0 + 1][:, x0 + 1]
        out += amp * ((a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy)
        tot += amp
        amp *= 0.5
        s = max(1.0, s / 2)
    return out / tot


def _mix(a, b, m):
    m = np.asarray(m, float)[..., None]
    return np.asarray(a, float) * (1 - m) + np.asarray(b, float) * m


class Canvas:
    def __init__(self, lay, width, height):
        self.lay, self.W, self.H = lay, width, height
        self.img = np.zeros((height, width, 3))
        self.have = np.zeros((height, width), bool)
        self.ppu = width / (lay.hi[0] - lay.lo[0])
        j = np.arange(width) + 0.5
        i = np.arange(height) + 0.5
        self.A = lay.lo[0] + j / width * (lay.hi[0] - lay.lo[0])
        self.X = lay.hi[1] - i / height * (lay.hi[1] - lay.lo[1])

    def uv(self, pts):
        pts = np.asarray(pts, float)
        u = (pts[:, 0] - self.lay.lo[0]) / (self.lay.hi[0] - self.lay.lo[0])
        v = (self.lay.hi[1] - pts[:, 1]) / (self.lay.hi[1] - self.lay.lo[1])
        return np.stack([u, v], -1)

    def window(self, poly, grow):
        lo = poly.min(0) - grow
        hi = poly.max(0) + grow
        j0 = max(0, int((lo[0] - self.lay.lo[0]) / (self.lay.hi[0] - self.lay.lo[0]) * self.W))
        j1 = min(self.W, int((hi[0] - self.lay.lo[0]) / (self.lay.hi[0] - self.lay.lo[0]) * self.W) + 2)
        i0 = max(0, int((self.lay.hi[1] - hi[1]) / (self.lay.hi[1] - self.lay.lo[1]) * self.H))
        i1 = min(self.H, int((self.lay.hi[1] - lo[1]) / (self.lay.hi[1] - self.lay.lo[1]) * self.H) + 2)
        A, X = np.meshgrid(self.A[j0:j1], self.X[i0:i1])
        return (slice(i0, i1), slice(j0, j1)), A, X

    def feather(self, f, colour, shade=0.30, reach_px=5.0, margin_px=1.6):
        """Paint one feather over what is there, with a soft shadow on what
        lies under its edge."""
        grow = (reach_px + 2) / self.ppu
        win, A, X = self.window(f.outline(), grow)
        t, s, out = f.local(A, X)
        mg = margin_px / self.ppu
        inside = out < mg
        reach = reach_px / self.ppu
        band = (out >= mg) & (out < reach) & self.have[win]
        if shade > 0 and band.any():
            k = 1 - shade * (1 - (out[band] - mg) / (reach - mg))
            sub = self.img[win]
            sub[band] *= k[:, None]
            self.img[win] = sub
        if not inside.any():
            return
        col = colour(f, np.clip(t[inside], 0, 1), np.clip(s[inside], -1, 1), A[inside], X[inside])
        sub = self.img[win]
        sub[inside] = col
        self.img[win] = sub
        hv = self.have[win]
        hv[inside] = True
        self.have[win] = hv

    def fill(self, poly, colour):
        win, A, X = self.window(poly, 2 / self.ppu)
        m = _poly_mask(poly, A, X)
        if not m.any():
            return
        sub = self.img[win]
        sub[m] = colour(A[m], X[m])
        self.img[win] = sub
        hv = self.have[win]
        hv[m] = True
        self.have[win] = hv

    def finish(self):
        """Spread the painted colour into the unpainted margin."""
        img, have = self.img, self.have.copy()
        for _ in range(24):
            if have.all():
                break
            acc = np.zeros_like(img)
            cnt = np.zeros(have.shape)
            for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                sh = np.roll(have, (dy, dx), (0, 1))
                acc += np.roll(img, (dy, dx), (0, 1)) * sh[..., None]
                cnt += sh
            new = (~have) & (cnt > 0)
            img[new] = acc[new] / cnt[new][:, None]
            have |= new
        img[~have] = img[have].mean(0) if have.any() else 0.5
        return np.clip(img, 0, 1)


def _shaft(col, f, t, s, colour, strength, width=0.07):
    m = strength * (1 - ss(width * 0.5, width, np.abs(s))) * (1 - ss(0.7, 1.0, t))
    return _mix(col, colour, m)


def _barbs(col, f, t, s, amp=0.05, period=0.0055):
    v = np.sin(2 * np.pi * (t * f.l - np.abs(s) * f.w * 0.45) / period)
    return col * (1 + amp * v)[:, None]


def _edge(col, s, dark=0.86):
    return col * (1 - (1 - dark) * ss(0.82, 1.0, np.abs(s)))[:, None]


def _bars(col, f, t, s, colour, period, width, strength, phase=0.0, wave=0.0):
    """Dark bands across a feather, counted from its tip so neighbours line up."""
    d = (1 - t) * f.l + phase + wave * s * f.w
    v = 0.5 + 0.5 * np.cos(2 * np.pi * d / period)
    m = strength * ss(1 - width - 0.12, 1 - width + 0.06, v)
    return _mix(col, colour, m)


def palette(actor, face, rng, lay):
    """Colour functions for the flight feathers, the covert rows and the
    marginal coverts of one face of a species' wing."""
    jit = {}

    def j(f, amt=0.05):
        key = (f.kind, f.index)
        if key not in jit:
            jit[key] = 1 + amt * rng.standard_normal()
        return jit[key]

    nS = lay.nS
    if actor == 'owl':
        # Colours from the model's own folded wing (median 0.35/0.24/0.16,
        # light parts 0.46/0.34/0.25): tawny flight feathers with dark bars,
        # dark-streaked coverts; below, buff with fainter bars.
        if face == 'top':
            def flight(f, t, s, A, X):
                base = np.array([0.40, 0.295, 0.19]) if f.kind == 'P' else np.array([0.42, 0.31, 0.20])
                col = np.tile(base * j(f), (len(t), 1))
                col = _mix(col, col * np.array([1.12, 1.10, 1.05]), (s > 0) * 0.5)
                wob = 0.006 * np.sin(2 * np.pi * (A / 0.09 + 0.37 * f.index)) + 0.008 * (_noise_at(A, X, rng, 0.02) - 0.5)
                col = _bars(col, f, t, s, [0.19, 0.125, 0.075], 0.050, 0.36, 0.58, phase=0.011 * f.index + wob, wave=0.35)
                if f.kind == 'P':
                    col = _mix(col, [0.22, 0.155, 0.10], ss(0.82, 1.0, t) * 0.6)
                else:
                    col = _mix(col, [0.50, 0.41, 0.29], ss(0.93, 1.0, t) * 0.6)
                col = col * (1 + 0.10 * (_noise_at(A, X, rng, 0.006) - 0.5))[:, None]
                col = _shaft(col, f, t, s, [0.24, 0.16, 0.10], 0.45)
                return _edge(_barbs(col, f, t, s), s)
            def covert(f, t, s, A, X, row):
                col = np.tile(np.array([0.34, 0.24, 0.155]) * j(f, 0.10), (len(t), 1))
                streak = (1 - ss(0.12, 0.34, np.abs(s))) * ss(0.2, 0.5, t)
                col = _mix(col, [0.17, 0.11, 0.065], streak * 0.85)
                spots = ss(0.5, 0.8, np.abs(s)) * ss(0.2, 0.8, 0.5 + 0.5 * np.sin(2 * np.pi * t * f.l / 0.024 + f.index))
                col = _mix(col, [0.52, 0.40, 0.27], spots * 0.6)
                col = col * (1 + 0.16 * (_noise_at(A, X, rng, 0.005) - 0.5))[:, None]
                return _edge(col, s, 0.88)
            def margin(A, X):
                # Small mottled coverts: a few scales of noise, turned off the grid.
                c, s_ = 0.8, 0.6
                n = (0.5 * _noise_at(A, X, rng, 0.011) + 0.3 * _noise_at(c * A - s_ * X + 3.1, s_ * A + c * X, rng, 0.0052)
                     + 0.2 * _noise_at(s_ * A + c * X, c * X - s_ * A + 7.7, rng, 0.0024))
                return _mix(np.tile([0.34, 0.24, 0.155], (len(A), 1)), [0.17, 0.11, 0.065], np.clip((n - 0.38) * 2.2, 0, 1) * 0.75)
        else:
            def flight(f, t, s, A, X):
                col = np.tile(np.array([0.62, 0.53, 0.39]) * j(f, 0.03), (len(t), 1))
                wob = 0.006 * np.sin(2 * np.pi * (A / 0.09 + 0.37 * f.index))
                col = _bars(col, f, t, s, [0.36, 0.28, 0.19], 0.054, 0.32, 0.6, phase=0.011 * f.index + wob, wave=0.3)
                col = _mix(col, [0.40, 0.32, 0.23], ss(0.84, 1.0, t) * 0.5)
                col = _shaft(col, f, t, s, [0.78, 0.70, 0.56], 0.35)
                return _edge(_barbs(col, f, t, s, 0.03), s, 0.92)
            def covert(f, t, s, A, X, row):
                col = np.tile(np.array([0.64, 0.55, 0.41]) * j(f, 0.03), (len(t), 1))
                col = _mix(col, [0.42, 0.31, 0.20], (1 - ss(0.06, 0.16, np.abs(s))) * ss(0.4, 0.7, t) * 0.6)
                if f.kind == 'P' and f.index < 4 and row == 0:
                    # The dark carpal patch under the wrist.
                    col = _mix(col, [0.22, 0.15, 0.09], ss(0.40, 0.65, t) * (1 - ss(0.6, 0.95, np.abs(s))) * 0.85)
                return _edge(col, s, 0.9)
            def margin(A, X):
                return np.tile([0.63, 0.54, 0.40], (len(A), 1))
    elif actor == 'mallard':
        if face == 'top':
            def flight(f, t, s, A, X):
                if f.kind == 'P':
                    col = np.tile(np.array([0.50, 0.47, 0.44]) * j(f, 0.03), (len(t), 1))
                    col = _mix(col, col * 0.78, (s > 0) * 0.8)
                    col = _mix(col, [0.34, 0.32, 0.30], ss(0.7, 1.0, t) * 0.6)
                    col = _shaft(col, f, t, s, [0.80, 0.77, 0.72], 0.6)
                    return _edge(_barbs(col, f, t, s, 0.04), s)
                if f.index < 3:
                    # Tertials: long and grey-brown, over the speculum's inner end.
                    col = np.tile(np.array([0.60, 0.55, 0.50]) * j(f, 0.03), (len(t), 1))
                    col = _mix(col, [0.40, 0.33, 0.27], (s > 0.2) * 0.6)
                    col = _shaft(col, f, t, s, [0.30, 0.26, 0.22], 0.4)
                    return _edge(col, s)
                # The speculum: iridescent blue, a black bar, a white tip.
                hue = 0.5 + 0.5 * np.sin(9 * t + 2.0 * f.index)
                col = _mix(np.tile([0.13, 0.24, 0.70], (len(t), 1)), [0.30, 0.20, 0.64], hue * 0.5)
                col = _mix(col, [0.05, 0.05, 0.07], ss(0.76, 0.80, t))
                col = _mix(col, [0.95, 0.95, 0.93], ss(0.89, 0.92, t))
                return _edge(col, s, 0.8)
            def covert(f, t, s, A, X, row):
                col = np.tile(np.array([0.58, 0.54, 0.50]) * j(f, 0.03), (len(t), 1))
                if f.kind == 'S' and f.index >= 3 and row == 0:
                    # Greater coverts over the speculum: a white bar, a black edge.
                    col = _mix(col, [0.95, 0.95, 0.93], ss(0.62, 0.66, t))
                    col = _mix(col, [0.06, 0.06, 0.07], ss(0.84, 0.87, t))
                return _edge(col, s, 0.84)
            def margin(A, X):
                return np.tile([0.57, 0.53, 0.49], (len(A), 1))
        else:
            def flight(f, t, s, A, X):
                col = np.tile(np.array([0.80, 0.80, 0.79]) * j(f, 0.02), (len(t), 1))
                col = _mix(col, [0.60, 0.60, 0.60], ss(0.75, 1.0, t) * (0.6 if f.kind == 'P' else 0.2))
                if f.kind == 'S':
                    col = _mix(col, [0.95, 0.95, 0.94], ss(0.88, 0.92, t))
                col = _shaft(col, f, t, s, [0.94, 0.94, 0.92], 0.4)
                return _edge(_barbs(col, f, t, s, 0.03), s, 0.9)
            def covert(f, t, s, A, X, row):
                return _edge(np.tile(np.array([0.96, 0.96, 0.95]) * j(f, 0.01), (len(t), 1)), s, 0.94)
            def margin(A, X):
                return np.tile([0.90, 0.90, 0.89], (len(A), 1))
    elif actor == 'parrot':
        if face == 'top':
            def flight(f, t, s, A, X):
                if f.kind == 'P':
                    col = np.tile(np.array([0.07, 0.21, 0.55]) * j(f, 0.04), (len(t), 1))
                    col = _mix(col, [0.06, 0.10, 0.30], (s < -0.15) * ss(0.15, 0.4, t) * 0.75)
                    col = _mix(col, [0.05, 0.13, 0.42], ss(0.62, 1.0, t) * 0.7)
                else:
                    col = np.tile(np.array([0.08, 0.27, 0.60]) * j(f, 0.04), (len(t), 1))
                    col = _mix(col, [0.07, 0.14, 0.38], (s < -0.2) * 0.55)
                    col = _mix(col, [0.07, 0.20, 0.56], ss(0.75, 1.0, t) * 0.5)
                col = _shaft(col, f, t, s, [0.04, 0.08, 0.22], 0.5)
                return _edge(_barbs(col, f, t, s, 0.05), s, 0.82)
            def covert(f, t, s, A, X, row):
                c = [[0.08, 0.33, 0.66], [0.10, 0.38, 0.58], [0.13, 0.40, 0.46]][row]
                col = np.tile(np.array(c) * j(f, 0.04), (len(t), 1))
                return _edge(col, s, 0.82)
            def margin(A, X):
                return np.tile([0.14, 0.40, 0.42], (len(A), 1))
        else:
            def flight(f, t, s, A, X):
                col = np.tile(np.array([0.76, 0.60, 0.15]) * j(f, 0.03), (len(t), 1))
                col = _mix(col, [0.34, 0.29, 0.12], ss(0.66, 1.0, t) * 0.8)
                col = _shaft(col, f, t, s, [0.97, 0.88, 0.50], 0.4)
                return _edge(_barbs(col, f, t, s, 0.04), s, 0.86)
            def covert(f, t, s, A, X, row):
                col = np.tile(np.array([0.95, 0.72, 0.14]) * j(f, 0.03), (len(t), 1))
                col = _mix(col, [0.97, 0.62, 0.10], ss(0.6, 1.0, t) * 0.3)
                return _edge(col, s, 0.88)
            def margin(A, X):
                return np.tile([0.93, 0.70, 0.15], (len(A), 1))
    elif actor == 'puffin':
        if face == 'top':
            def flight(f, t, s, A, X):
                col = np.tile(np.array([0.115, 0.105, 0.10]) * j(f, 0.05), (len(t), 1))
                col = _mix(col, col * 0.75, ss(0.7, 1.0, t))
                col = _shaft(col, f, t, s, [0.26, 0.25, 0.24], 0.45)
                return _edge(_barbs(col, f, t, s, 0.08), s, 0.8)
            def covert(f, t, s, A, X, row):
                col = np.tile(np.array([0.08, 0.08, 0.09]) * j(f, 0.06), (len(t), 1))
                col = _mix(col, [0.14, 0.15, 0.18], ss(0.3, 0.8, t) * (1 - np.abs(s)) * 0.6)
                return _edge(col, s, 0.75)
            def margin(A, X):
                return np.tile([0.085, 0.085, 0.095], (len(A), 1))
        else:
            def flight(f, t, s, A, X):
                col = np.tile(np.array([0.36, 0.35, 0.34]) * j(f, 0.03), (len(t), 1))
                col = _mix(col, [0.22, 0.21, 0.21], ss(0.72, 1.0, t) * 0.7)
                col = _shaft(col, f, t, s, [0.52, 0.51, 0.50], 0.4)
                return _edge(_barbs(col, f, t, s, 0.04), s, 0.88)
            def covert(f, t, s, A, X, row):
                col = np.tile(np.array([0.44, 0.43, 0.42]) * j(f, 0.03), (len(t), 1))
                col = _mix(col, [0.60, 0.59, 0.58], (1 - ss(0.2, 0.5, np.abs(s))) * ss(0.3, 0.6, t) * 0.7)
                return _edge(col, s, 0.86)
            def margin(A, X):
                return np.tile([0.40, 0.39, 0.38], (len(A), 1))
    else:
        raise KeyError(actor)
    return flight, covert, margin


_NOISE_CACHE = {}


def _noise_at(A, X, rng, scale):
    """Value noise in 0..1 sampled at plan points (for mottling)."""
    key = scale
    if key not in _NOISE_CACHE:
        _NOISE_CACHE[key] = rng.standard_normal((512, 512))
    g = _NOISE_CACHE[key]
    u = (A / scale) % 511
    v = (X / scale) % 511
    u0 = u.astype(int); v0 = v.astype(int)
    fu = u - u0; fv = v - v0
    fu = fu * fu * (3 - 2 * fu); fv = fv * fv * (3 - 2 * fv)
    val = ((g[v0, u0] * (1 - fu) + g[v0, u0 + 1] * fu) * (1 - fv) + (g[v0 + 1, u0] * (1 - fu) + g[v0 + 1, u0 + 1] * fu) * fv)
    return 0.5 + 0.35 * val


def paint(lay, actor, face, width, height, seed=7):
    """One face of the wing in plan: the flight feathers in the order they
    lie (the lowest first for the outer face, the highest first for the
    underside), then the coverts over their bases."""
    rng = np.random.default_rng(seed + (0 if face == 'top' else 101))
    cv = Canvas(lay, width, height)
    flight, covert, margin = palette(actor, face, rng, lay)
    order = list(lay.feathers)
    if face == 'top':
        order = order[::-1]
    for f in order:
        cv.feather(f, flight, shade=0.32 if face == 'top' else 0.16)
    # Covert rows: greater over the flight feathers, median over the
    # greater, lesser over the median; each the shape of the feather it
    # covers, shorter.
    cs, cp = lay.cov
    rows = [1.0, 0.62, 0.36]
    seq = list(lay.feathers)
    if face == 'top':
        seq = seq[::-1]
    for row, frac in enumerate(rows):
        for f in seq:
            c = cs if f.kind == 'S' else cp * (1 - 0.35 * f.index / max(1, lay.nP - 1))
            g = Feather(f.kind, f.index, f.base, f.d, max(0.004, c * frac * f.l * 1.02), f.w * (1.08 - 0.12 * row),
                        tip='round', tipR=0.7, lead=f.lead, bone=f.bone)
            cv.feather(g, lambda gg, t, s, A, X, row=row: covert(gg, t, s, A, X, row), shade=0.16 if face == 'top' else 0.08,
                       reach_px=3.5)
    # The marginal coverts along the leading edge, ahead of the bones.
    poly = np.concatenate([lay.lead, lay.bones[::-1]])
    cv.fill(poly, margin)
    return cv.finish(), cv
