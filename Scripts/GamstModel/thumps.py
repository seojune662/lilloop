import sys, numpy as np, struct
raw = open(sys.argv[1], "rb").read(); i = raw.find(b"data"); n = struct.unpack("<I", raw[i+4:i+8])[0]
x = np.frombuffer(raw[i+8:i+8+n], np.float32).astype(np.float64); sr = 48000
N, H = 960, 240; k = 1 + (len(x) - N) // H
fr = x[np.arange(N)[None, :] + H * np.arange(k)[:, None]] * np.hanning(N)
P = np.abs(np.fft.rfft(fr)) ** 2; f = np.fft.rfftfreq(N, 1 / sr)
lo = 10 * np.log10(P[:, (f > 40) & (f < 160)].sum(1) + 1e-12); t = np.arange(k) * H / sr + N / 2 / sr
on = [t[j] for j in range(4, k) if lo[j] - lo[j-4] > 20 and lo[j] == lo[max(0,j-4):j+5].max()]
print("thump-like onsets:", " ".join(f"{v:.3f}" for v in on))
full = 10 * np.log10(P.sum(1) + 1e-12); top = full.max()
print("tail (s, dB re max):", " ".join(f"{t[j]:.3f}:{full[j]-top:.0f}" for j in range(k) if t[j] > t[-1] - 0.12 and j % 2 == 0))
print("length", len(x) / sr)
