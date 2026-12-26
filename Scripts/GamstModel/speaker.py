# Is each voiced stretch of the two clips Gamst? A diagonal-Gaussian voice
# model of the isolated broadcast around them (minus the clips' own minutes)
# against one of everything else in the clips, scored per frame (LLR).
import numpy as np
sr, n, h, nf = 16000, 512, 160, 40
def mel(f): return 2595 * np.log10(1 + f / 700)
def imel(m): return 700 * (10 ** (m / 2595) - 1)
pts = imel(np.linspace(mel(80), mel(7000), nf + 2)); bins = np.floor((n + 1) * pts / sr).astype(int)
fb = np.zeros((nf, n // 2 + 1))
for i in range(nf):
    a, b, c = bins[i], bins[i + 1], bins[i + 2]
    fb[i, a:b] = (np.arange(a, b) - a) / max(1, b - a); fb[i, b:c] = (c - np.arange(b, c)) / max(1, c - b)
dct = np.cos(np.pi / nf * (np.arange(nf)[:, None] + 0.5) * np.arange(1, 16)[None, :])
def frames(x):
    k = 1 + (len(x) - n) // h
    fr = x[np.arange(n)[None, :] + h * np.arange(k)[:, None]] * np.hamming(n)
    p = np.abs(np.fft.rfft(fr)) ** 2
    e = 10 * np.log10(p.sum(1) + 1e-12)
    m = np.log(p @ fb.T + 1e-10) @ dct
    return m, e
ref = np.fromfile("ref-iso.f32", np.float32)
# leave out 4:10-4:55 (the clips and the passer-by) from the model
t0, t1 = (250 - 150) * sr, (295 - 150) * sr
R, Re = frames(np.concatenate([ref[:t0], ref[t1:]]))
keep = Re > Re.max() - 30
R = R[keep]
mu, sd = R.mean(0), R.std(0) + 1e-6
def ll(M): return (-0.5 * ((M - mu) / sd) ** 2 - np.log(sd)).sum(1)
clips = {}
for name in ("gamst-sangdong-directions", "gamst-thanks-riding"):
    x = np.fromfile(name + "-iso.f32", np.float32); clips[name] = frames(x)
B = np.concatenate([m[e > e.max() - 30] for m, e in clips.values()])
bmu, bsd = B.mean(0), B.std(0) + 1e-6
def llb(M): return (-0.5 * ((M - bmu) / bsd) ** 2 - np.log(bsd)).sum(1)
# Gamst's own range: score held-in reference windows of ~1 s
win = int(1.0 * sr / h)
scores = [ (ll(R[i:i + win]) - llb(R[i:i + win])).mean() for i in range(0, len(R) - win, win)]
print(f"reference 1-s windows: LLR p10 {np.percentile(scores,10):.2f} median {np.median(scores):.2f} p90 {np.percentile(scores,90):.2f}")
segs = {"gamst-sangdong-directions": [(1.28, 2.97), (4.46, 4.80), (4.99, 5.49), (5.72, 6.64), (8.58, 8.83)],
        "gamst-thanks-riding": [(0.05, 0.54), (0.88, 1.99), (4.91, 6.32), (7.25, 8.14), (8.49, 10.09), (10.25, 11.66), (11.88, 12.99), (13.32, 14.38)]}
for name, ss in segs.items():
    m, e = clips[name]
    for a, b in ss:
        i, j = int(a * sr / h), int(b * sr / h)
        v = e[i:j] > e.max() - 30
        M = m[i:j][v]
        print(f"{name[6:]:22s} {a:5.2f}-{b:5.2f}s  LLR {(ll(M) - llb(M)).mean():6.2f}  frames {v.sum()}")
