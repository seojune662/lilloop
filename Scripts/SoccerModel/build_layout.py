# Layout.bin for the soccer body (Artwork/Media/Soccer, read by SoccerModel.swift):
# for each texel of its texture, the region, where it is round the body and
# the texture's own light and folds.
#
# Needs Python 3 with numpy (Blender's own works, run with -I):
#   PY=/Applications/Blender.app/Contents/Resources/5.3/python/bin/python3.13
#   $PY -I layout.py Body.glb work 1024      # texels → points on the body (raster.npz)
#   $PY -I regions.py work 1024              # the texture's colours (colour.npz)
#   $PY -I build_layout.py work Layout.bin
# Body.glb is Tripo's rigged export decoded with gltf-transform (copy, then
# dequantize), so it has no compression extensions.
import sys, struct, zlib, subprocess
import numpy as np
d, outbin = sys.argv[1], sys.argv[2]
dbg = sys.argv[3] if len(sys.argv) > 3 else None
R = np.load(d + '/raster.npz'); C = np.load(d + '/colour.npz')
pos, grp, nrm = R['pos'], R['grp'], R['nrm']; tex = C['tex']
names = [str(n) for n in R['jnames']]; jpos = R['jpos']; J = {n: jpos[k] for k, n in enumerate(names)}
N = pos.shape[0]
GROUPS = ['head', 'trunk', 'hips', 'armn', 'armf', 'foren', 'foref', 'handn', 'handf',
          'thighn', 'thighf', 'calfn', 'calff', 'footn', 'footf']
G = {n: k for k, n in enumerate(GROUPS)}
cov = np.isfinite(pos[..., 0]); g = np.argmax(grp, -1); g[~cov] = -1
P = np.nan_to_num(pos)
x, y, z = P[..., 0], P[..., 1], P[..., 2]
r, gg, bl = tex[..., 0], tex[..., 1], tex[..., 2]
mx = tex.max(-1); mn = tex.min(-1)
sat = (mx - mn) / np.maximum(mx, 1e-3)
redness = (r - np.maximum(gg, bl)) / np.maximum(mx, 1e-3)
red = (redness > 0.62) & (mx > 0.10)
dark = ~red & (mx < 0.33) & (sat < 0.5)
skin = ~red & ~dark & (r >= gg) & (gg >= bl * 0.9) & (mx > 0.28)
lin = np.where(tex <= 0.04045, tex / 12.92, ((tex + 0.055) / 1.055) ** 2.4)
lum = lin @ np.array([0.2126, 0.7152, 0.0722])

KEPT, SKIN, SHIRT, SLEEVE, COLLAR, CUFF, SHORTS, SOCK, SHORTSFAR, HAIR, BARE, FOREHEAD, HAIRLINE = range(13)
reg = np.zeros((N, N), np.int32)
def is_(*names): return np.isin(g, [G[n] for n in names])
hipY = (J['LeftUpLeg'][1] + J['RightUpLeg'][1]) / 2
neckY = J['Neck'][1]; headY = J['Head'][1]
head = is_('head'); trunk = is_('trunk'); hips = is_('hips')
arms = is_('armn', 'armf'); fore = is_('foren', 'foref', 'handn', 'handf')
thighs = is_('thighn', 'thighf'); calves = is_('calfn', 'calff'); feet = is_('footn', 'footf')

def binned(values, angles, ok, bins, q, fill):
    """A circular, smoothed per-angle percentile of `values` where `ok`."""
    edges = np.linspace(-np.pi, np.pi, bins + 1)
    out = np.full(bins, np.nan)
    for k in range(bins):
        m = ok & (angles >= edges[k]) & (angles < edges[k + 1])
        if m.sum() >= 8: out[k] = np.percentile(values[m], q)
    if np.isnan(out).all(): out[:] = fill
    idx = np.arange(bins); good = ~np.isnan(out)
    out = np.interp(idx, idx[good], out[good], period=bins)
    sm = (np.roll(out, 1) + 2 * out + np.roll(out, -1)) / 4
    centres = (edges[:-1] + edges[1:]) / 2
    return lambda a: np.interp(a, centres, sm, period=2 * np.pi)

def limb_frame(a, b):
    dd = (b - a) / np.linalg.norm(b - a)
    fx = np.array([1.0, 0, 0]) - dd * dd[0]; fx /= np.linalg.norm(fx)
    fz = np.cross(fx, -dd)
    if fz[2] < 0: fz = -fz
    return dd, fx, fz
def around(m, a, b):
    dd, fx, fz = limb_frame(a, b)
    q = P[m] - a
    along = q @ dd
    rad = q - along[:, None] * dd
    return along, np.arctan2(rad @ fz, rad @ fx)

# --- Neck and collar: a ring along the top of the shirt.
zone = (head | trunk) & (y > neckY - 0.10) & (y < neckY + 0.05)
neckslice = head & skin & (np.abs(y - (neckY + 0.02)) < 0.006)
ncx = (np.percentile(x[neckslice], 3) + np.percentile(x[neckslice], 97)) / 2
ncz = (np.percentile(z[neckslice], 3) + np.percentile(z[neckslice], 97)) / 2
na = np.arctan2(z - ncz, x - ncx)
rn = np.hypot(z - ncz, x - ncx)
neckR = np.percentile(rn[neckslice], 90)
print('neck radius', neckR)
close = rn < neckR + 0.03          # the collar is round the neck, not out on the shoulders
cdark = zone & dark & close & (y > neckY - 0.07) & (y < neckY + 0.01)
lo = binned(y, na, cdark, 24, 8, neckY - 0.03)
hi = binned(y, na, cdark, 24, 92, neckY - 0.015)
width = np.median(hi(np.linspace(-np.pi, np.pi, 48)) - lo(np.linspace(-np.pi, np.pi, 48)))
print('collar width', width)
# Head and neck
reg[head & skin] = SKIN
reg[head & red] = SKIN
ring_lo = lo(na); ring_hi = np.minimum(np.maximum(hi(na), ring_lo + 0.6 * width), ring_lo + 1.6 * width)
neckpart = (head | trunk) & close
above = neckpart & (y > ring_hi)
reg[above] = np.where(dark[above] & head[above], KEPT, SKIN)
band = neckpart & (y >= ring_lo - 0.004) & (y <= ring_hi + 0.004)
reg[band] = np.where(dark[band], COLLAR, np.where(y[band] > (ring_lo[band] + ring_hi[band]) / 2, SKIN, SHIRT))
reg[neckpart & (y < ring_lo - 0.004)] = SHIRT
reg[(head | trunk) & ~close & (y < neckY + 0.03)] = SHIRT
reg[head & (y > neckY + 0.06) & ~skin & ~red] = KEPT
reg[head & (y > neckY + 0.06) & (skin | red)] = SKIN
# --- Sleeves and cuffs, per angle round each upper arm.
for side, gn in (('Right', 'armn'), ('Left', 'armf')):
    sh, el = J[side + 'Arm'], J[side + 'ForeArm']
    L = np.linalg.norm(el - sh)
    m = is_(gn)
    along, a = around(m, sh, el)
    t = along / L
    dk = dark[m] & (t > 0.35)
    c0 = binned(t, a, dk, 16, 5, 0.6)(a); c1 = binned(t, a, dk, 16, 95, 0.69)(a)
    out = np.where(t < c0, SLEEVE, np.where(t <= c1, CUFF, SKIN))
    reg[m] = out
# Forearms and hands are bare; shirt colour painted on them is a mistake.
reg[fore] = SKIN
reg[fore & (red | ~skin)] = BARE
# --- Hips and thighs: shorts down to a hem found per angle, the shirt's
# tail over their top, bare legs below.
for side, gn in (('Right', 'thighn'), ('Left', 'thighf')):
    hp, kn = J[side + 'UpLeg'], J[side + 'Leg']
    m = is_(gn)
    along, a = around(m, hp, kn)
    yl = -along
    dk = dark[m] & (yl < -0.05) & (yl > -0.26)
    hem = binned(yl, a, dk, 16, 2, -0.166)(a)
    top = (y[m] > hipY - 0.07) & (redness[m] > 0.35)
    reg[m] = np.where(yl < hem, SKIN, np.where(top, SHIRT, SHORTS))
reg[hips] = np.where(redness[hips] > 0.35, SHIRT, SHORTS)
# --- Calves: socks up to a top found per angle, bare knees above.
for side, gn in (('Right', 'calfn'), ('Left', 'calff')):
    kn, an = J[side + 'Leg'], J[side + 'Foot']
    m = is_(gn)
    along, a = around(m, kn, an)
    yl = -along
    st = binned(yl, a, red[m], 16, 98, -0.02)(a)
    reg[m] = np.where(yl > st, SKIN, SOCK)
reg[feet] = np.where(red[feet], SOCK, KEPT)
reg[~cov] = KEPT
reg[(reg == SHORTS) & (z < J['Hips'][2])] = SHORTSFAR

# Hair on the scalp, for a shaved head.
# Hair is dark and hardly redder than it is green, highlights and all;
# skin is plainly redder.
front = nrm[..., 0] > 0.55
hairish = ~red & (((r - gg) < 0.05) & (mx < 0.40) | (mx < 0.12))
reg[head & hairish & (y > headY + 0.055) & ~(front & (y < headY + 0.075))] = HAIR
reg[head & hairish & ~front & (y > neckY + 0.04) & np.isin(reg, [KEPT, SKIN])] = HAIR
# The crown is hair throughout.
reg[head & (y > headY + 0.092) & np.isin(reg, [KEPT, SKIN])] = HAIR
# Locks of the fringe hang over the brow: hairish texels joined to the hair
# through other hairish ones, a millimetre at a time (the brows are not).
vox = np.floor(P / 0.0012).astype(np.int64)
key = (vox[..., 0] * 4000 + vox[..., 1]) * 4000 + vox[..., 2]
cand = head & hairish & ((~front & (y > neckY + 0.03)) | (front & (y > headY + 0.005)))
cand_keys = set(np.unique(key[cand]).tolist())
grown = set(np.unique(key[reg == HAIR]).tolist()) & cand_keys | set(np.unique(key[reg == HAIR]).tolist())
steps = [(a * 4000 + b) * 4000 + c for a in (-1, 0, 1) for b in (-1, 0, 1) for c in (-1, 0, 1) if (a, b, c) != (0, 0, 0)]
front_now = grown.copy()
for it in range(60):
    nxt = set()
    for k in front_now:
        for st in steps:
            n = k + st
            if n in cand_keys and n not in grown: nxt.add(n)
    if not nxt: break
    grown |= nxt; front_now = nxt
inhair = np.isin(key, np.fromiter(grown, np.int64)) & cand
added = inhair & (reg != HAIR)
print('fringe locks', added.sum(), 'low ones', (added & (y < headY + 0.05)).sum(), 'iterations', it)
reg[added] = HAIR
# Above the brows the forehead and the shadowed tips of the fringe: skin
# (or left alone) with hair on, the scalp with none.
reg[head & front & (y > headY + 0.05) & np.isin(reg, [KEPT, SKIN])] = FOREHEAD
# Round the rest of the hair, the dark edge it fades out in (sideburns, the
# nape): what it is with hair on, the scalp's colour with none. Not the
# brows or the eyes.
hairvox = set(np.unique(key[reg == HAIR]).tolist())
near = set()
for k0 in hairvox:
    for a_ in range(-4, 5):
        for b_ in range(-4, 5):
            for c_ in range(-4, 5):
                if a_ * a_ + b_ * b_ + c_ * c_ <= 16: near.add(k0 + (a_ * 4000 + b_) * 4000 + c_)
edge = head & np.isin(reg, [KEPT, SKIN]) & (mx < 0.40) & ~(front & (y < headY + 0.05)) & np.isin(key, np.fromiter(near, np.int64))
reg[edge] = HAIRLINE
print('hairline', edge.sum())

# --- Coordinates.
ang = np.zeros((N, N)); hgt = np.zeros((N, N))
shirtm = reg == SHIRT; collarm = reg == COLLAR
collarY = np.percentile(y[shirtm | collarm], 99.7)   # the top of the shirt, by the neck
hemY = np.percentile(y[shirtm], 1.0)
print('collar', collarY, 'hem', hemY, 'hip', hipY)
def code_trunk(yy): return -0.019 + (yy - hemY) * (0.320 + 0.019) / (collarY - hemY)
slab = 0.01; cx_of = {}; cz_of = {}
for y0 in np.arange(hemY - 0.05, collarY + 0.06, slab):
    m = (shirtm | collarm) & (y >= y0) & (y < y0 + slab) & is_('trunk', 'hips', 'head', 'thighn', 'thighf')
    if m.sum() < 20: continue
    cx_of[round(y0, 3)] = (np.percentile(x[m], 2) + np.percentile(x[m], 98)) / 2
    cz_of[round(y0, 3)] = (np.percentile(z[m], 2) + np.percentile(z[m], 98)) / 2
ks = np.array(sorted(cx_of)); cxs = np.array([cx_of[k] for k in ks]); czs = np.array([cz_of[k] for k in ks])
tm = shirtm | collarm
cx = np.interp(y[tm], ks + slab / 2, cxs); cz = np.interp(y[tm], ks + slab / 2, czs)
ang[tm] = np.arctan2(z[tm] - cz, x[tm] - cx); hgt[tm] = code_trunk(y[tm])
for side, gn in (('Right', 'armn'), ('Left', 'armf')):
    sh, el = J[side + 'Arm'], J[side + 'ForeArm']; L = np.linalg.norm(el - sh)
    for rg in (SLEEVE, CUFF):
        m = (reg == rg) & is_(gn)
        if not m.any(): continue
        along, a = around(m, sh, el); t = along / L
        ang[m] = a
        if rg == SLEEVE:
            top = np.percentile(t, 1)
            c0 = binned(t, a, np.ones_like(t, bool), 16, 99, 0.6)(a)
            hgt[m] = np.clip((t - top) / np.maximum(c0 - top, 1e-3), 0, 1)
        else:
            c0 = binned(t, a, np.ones_like(t, bool), 16, 2, 0.6)(a); c1 = binned(t, a, np.ones_like(t, bool), 16, 98, 0.69)(a)
            hgt[m] = np.clip((t - c0) / np.maximum(c1 - c0, 1e-3), 0, 1)
for side, gn, rg in (('Right', 'thighn', SHORTS), ('Left', 'thighf', SHORTSFAR)):
    hp, kn = J[side + 'UpLeg'], J[side + 'Leg']
    m = reg == rg
    along, a = around(m, hp, kn); yl = -along
    hem = binned(yl, a, is_(gn)[m], 16, 1, -0.166)(a)
    ang[m] = a; hgt[m] = np.where(yl < 0, yl * (0.176 / -hem), yl)
for side, gn in (('Right', 'calfn'), ('Left', 'calff')):
    kn, an = J[side + 'Leg'], J[side + 'Foot']
    m = (reg == SOCK) & (is_(gn) | is_('foot' + gn[-1]))
    along, a = around(m, kn, an); yl = -along
    top, low = np.percentile(yl, 99), np.percentile(yl, 0.5)
    ang[m] = a; hgt[m] = -0.045 + (yl - top) * (0.205 / (top - low))

# --- The texture's own light and folds, against the middle of each region,
# with thin strokes (a stray scribble, a seam drawn too dark) filtered out.
shade = np.ones((N, N))
for rg in (SHIRT, SLEEVE, COLLAR, CUFF, SHORTS, SHORTSFAR, SOCK, BARE, HAIR):
    m = (reg == rg) & cov
    if not m.any(): continue
    shade[m] = lum[m] / np.median(lum[m])
def masked_median(img, mask, k):
    pad = np.pad(img, k, mode='edge'); mp = np.pad(mask, k)
    stack = []
    for dy in range(-k, k + 1):
        for dx in range(-k, k + 1):
            v = pad[k + dy:k + dy + N, k + dx:k + dx + N].copy()
            v[~mp[k + dy:k + dy + N, k + dx:k + dx + N]] = np.nan
            stack.append(v)
    return np.nanmedian(np.stack(stack), 0)
cloth = np.isin(reg, [SHIRT, SLEEVE, SHORTS, SHORTSFAR, SOCK]) & cov
med = np.ones((N, N))
for rg in (SHIRT, SLEEVE, SHORTS, SHORTSFAR, SOCK):
    m = (reg == rg) & cov
    mm = masked_median(np.where(m, shade, np.nan), m, 6)
    med[m] = mm[m]
# Keep folds (broad), drop strokes: a texel far darker than its
# neighbourhood takes the neighbourhood's value.
stroke = cloth & (shade < 0.8 * med)
shade[stroke] = med[stroke]
shade = np.clip(shade, 0.25, 2.2)
print('strokes removed', stroke.sum())

# --- Gutters: from the nearest covered texel.
filled = cov.copy(); R2 = reg.copy(); A2 = ang.copy(); H2 = hgt.copy(); S2 = shade.copy()
for it in range(400):
    if filled.all(): break
    newf = filled.copy()
    for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        src = np.roll(np.roll(filled, dy, 0), dx, 1)
        take = ~newf & src
        for arr_ in (R2, A2, H2, S2):
            arr_[take] = np.roll(np.roll(arr_, dy, 0), dx, 1)[take]
        newf |= take
    filled = newf
outside = ~cov & filled
regw = R2.astype(np.uint16) | np.where(outside, 0x100, 0).astype(np.uint16)
angw = np.clip((A2 / (2 * np.pi) + 0.5) * 65535, 0, 65535).astype(np.uint16)
hw = np.where(np.isin(R2, [SLEEVE, CUFF]), H2, H2 + 0.5)
hgtw = np.clip(hw * 65535, 0, 65535).astype(np.uint16)
shw = np.clip(S2 * 16384, 0, 65535).astype(np.uint16)
arr = np.stack([regw, angw, hgtw, shw], -1).astype('<u2')
co = zlib.compressobj(9, zlib.DEFLATED, -15)
payload = co.compress(arr.tobytes()) + co.flush()
open(outbin, 'wb').write(b'SLA4' + struct.pack('<II', N, N) + payload)
print('layout bytes', 12 + len(payload))
for v, n in enumerate(['kept', 'skin', 'shirt', 'sleeve', 'collar', 'cuff', 'shorts', 'sock', 'shortsfar', 'hair', 'bare', 'forehead', 'hairline']):
    print(f'{n:9s} {(R2 == v).sum()}')
