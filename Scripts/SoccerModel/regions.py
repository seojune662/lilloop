# Regions of the soccer body's texture from colour and body part.
import sys
sys.path.insert(0, __import__('os').path.dirname(__file__))
import numpy as np, subprocess, struct, zlib

out = sys.argv[1]; N = int(sys.argv[2]) if len(sys.argv) > 2 else 1024
R = np.load(out + '/raster.npz')
pos, grp, nrm = R['pos'], R['grp'], R['nrm']
names = list(R['jnames']); jpos = R['jpos']; J = {n: jpos[k] for k, n in enumerate(names)}
GROUPS = ['head', 'trunk', 'hips', 'armn', 'armf', 'foren', 'foref', 'handn', 'handf',
          'thighn', 'thighf', 'calfn', 'calff', 'footn', 'footf']

def read_png(path):
    # sips → raw RGBA via a tiny PPM conversion
    subprocess.run(['sips', '-s', 'format', 'bmp', path, '--out', path + '.bmp'], check=True, capture_output=True)
    d = open(path + '.bmp', 'rb').read()
    off = struct.unpack('<I', d[10:14])[0]; w, h = struct.unpack('<ii', d[18:26]); bpp = struct.unpack('<H', d[28:30])[0]
    row = ((w * bpp // 8) + 3) // 4 * 4
    a = np.frombuffer(d[off:off + row * abs(h)], np.uint8).reshape(abs(h), row)[:, :w * bpp // 8].reshape(abs(h), w, bpp // 8)
    if h > 0: a = a[::-1]
    return a[..., [2, 1, 0]].astype(np.float32) / 255
tex = read_png(out + f'/texture-{N}.png')
covered = np.isfinite(pos[..., 0])
g = np.argmax(grp, -1); g[~covered] = -1
r, gg, bl = tex[..., 0], tex[..., 1], tex[..., 2]
mx = tex.max(-1); mn = tex.min(-1); sat = (mx - mn) / np.maximum(mx, 1e-3)
red = (r > 0.22) & (r > 1.7 * gg) & (r > 1.7 * bl) & (sat > 0.55)
dark = (mx < 0.30) & (sat < 0.45)
skinc = (r > gg) & (gg > bl * 0.92) & ~red & (mx > 0.25) & (sat > 0.12) & (sat < 0.62)
np.savez_compressed(out + '/colour.npz', red=red, dark=dark, skin=skinc, tex=tex)
names_g = GROUPS
for k, n in enumerate(names_g):
    m = g == k
    if not m.any(): continue
    print(f"{n:7s} n={m.sum():6d} red={red[m].mean():.2f} dark={dark[m].mean():.2f} skin={skinc[m].mean():.2f} other={(~(red|dark|skinc))[m].mean():.2f}  y={np.nanmin(pos[m][:,1]):.3f}..{np.nanmax(pos[m][:,1]):.3f}")
