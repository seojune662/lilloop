# Small helpers shared by the prop tools: read a GLB's first mesh and image,
# write PNG previews, rasterize triangles (orthographic, z-buffer).
import json, struct, zlib, subprocess, os, numpy as np

def read_glb(path):
    data = open(path, 'rb').read()
    jl, _ = struct.unpack_from('<II', data, 12); doc = json.loads(data[20:20 + jl])
    bl, _ = struct.unpack_from('<II', data, 20 + jl); binary = data[28 + jl:28 + jl + bl]
    acc, views = doc['accessors'], doc['bufferViews']
    def read(i):
        a = acc[i]; v = views[a['bufferView']]
        width = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}[a['type']]
        dt = {5126: np.float32, 5121: np.uint8, 5123: np.uint16, 5125: np.uint32}[a['componentType']]
        item = width * np.dtype(dt).itemsize; stride = v.get('byteStride', item)
        start = v.get('byteOffset', 0) + a.get('byteOffset', 0)
        if stride == item:
            out = np.frombuffer(binary, dt, a['count'] * width, start).copy()
        else:
            buf = np.frombuffer(binary, np.uint8, stride * (a['count'] - 1) + item, start)
            idx = np.arange(a['count'])[:, None] * stride + np.arange(item)[None, :]
            out = np.frombuffer(buf[idx].tobytes(), dt)
        out = out.astype(np.float64) if dt == np.float32 else out
        if a.get('normalized') and dt == np.uint16: out = out.astype(np.float64) / 65535
        if a.get('normalized') and dt == np.uint8 and a['type'] != 'VEC4': out = out.astype(np.float64) / 255
        return out.reshape(a['count'], width) if width > 1 else out
    prims = [p for m in doc['meshes'] for p in m['primitives']]
    assert len(prims) == 1, f"{len(prims)} primitives"
    prim = prims[0]; at = prim['attributes']
    mesh = {'P': read(at['POSITION']), 'N': read(at['NORMAL']), 'UV': read(at['TEXCOORD_0']),
            'I': read(prim['indices']).astype(np.int64).reshape(-1, 3)}
    if 'JOINTS_0' in at: mesh['J'] = read(at['JOINTS_0']); mesh['W'] = read(at['WEIGHTS_0'])
    mat = doc['materials'][prim.get('material', 0)]['pbrMetallicRoughness']['baseColorTexture']['index']
    img = doc['images'][doc['textures'][mat]['source']]; iv = views[img['bufferView']]
    mesh['image'] = binary[iv.get('byteOffset', 0):iv.get('byteOffset', 0) + iv['byteLength']]
    mesh['mime'] = img.get('mimeType', 'image/png'); mesh['doc'] = doc; mesh['read'] = read
    return mesh

def image_rgb(raw, mime, tmp, name, size):
    """Decode an embedded image with sips into an RGB float array (rows top first)."""
    ext = '.jpg' if mime == 'image/jpeg' else '.png'
    src = os.path.join(tmp, name + '-in' + ext); open(src, 'wb').write(raw)
    bmpp = os.path.join(tmp, name + f'-{size}.bmp')
    subprocess.run(['/usr/bin/sips', '-Z', str(size), '-s', 'format', 'bmp', src, '--out', bmpp], check=True, stdout=subprocess.DEVNULL)
    bmp = open(bmpp, 'rb').read()
    off = struct.unpack_from('<I', bmp, 10)[0]; bw, bh = struct.unpack_from('<ii', bmp, 18); bpp = struct.unpack_from('<H', bmp, 28)[0] // 8
    row = (bw * bpp + 3) & ~3
    pix = np.frombuffer(bmp, np.uint8, row * abs(bh), off).reshape(abs(bh), row)[:, :bw * bpp].reshape(abs(bh), bw, bpp)
    if bh > 0: pix = pix[::-1]
    return pix[:, :, [2, 1, 0]].astype(np.float64) / 255, src

def sample(rgb, uv):
    H, W = rgb.shape[:2]
    return rgb[np.clip((uv[:, 1] * H).astype(int), 0, H - 1), np.clip((uv[:, 0] * W).astype(int), 0, W - 1)]

def write_png(path, img):
    img = np.clip(img * 255 + 0.5, 0, 255).astype(np.uint8); h, w = img.shape[:2]
    raw = b''.join(b'\x00' + img[y].tobytes() for y in range(h))
    chunk = lambda t, d: struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)
    open(path, 'wb').write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0))
                           + chunk(b'IDAT', zlib.compress(raw, 6)) + chunk(b'IEND', b''))

def raster(P, I, colour, right, up, size=420, pad=0.06, box=None, light=(0.3, 0.8, 0.5)):
    """Orthographic view along -(right x up); colour per triangle (n,3); flat shaded, both sides lit."""
    right = np.asarray(right, float); up = np.asarray(up, float); fwd = np.cross(right, up)
    X, Y, Z = P @ right, P @ up, P @ fwd
    if box is None: box = (X.min(), X.max(), Y.min(), Y.max())
    x0, x1, y0, y1 = box; span = max(x1 - x0, y1 - y0) * (1 + 2 * pad)
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    px = (X - cx) / span * size + size / 2; py = size / 2 - (Y - cy) / span * size
    img = np.full((size, size, 3), 0.16); zb = np.full((size, size), -np.inf)
    n = np.cross(P[I[:, 1]] - P[I[:, 0]], P[I[:, 2]] - P[I[:, 0]]); n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    L = np.asarray(light, float); L /= np.linalg.norm(L)
    shade = 0.45 + 0.55 * np.abs(n @ L)
    for t in np.argsort(Z[I].mean(1)):
        a, b, c = I[t]
        xs = np.array([px[a], px[b], px[c]]); ys = np.array([py[a], py[b], py[c]]); zs = np.array([Z[a], Z[b], Z[c]])
        xa, xb = max(int(np.floor(xs.min())), 0), min(int(np.ceil(xs.max())), size - 1)
        ya, yb = max(int(np.floor(ys.min())), 0), min(int(np.ceil(ys.max())), size - 1)
        if xa > xb or ya > yb: continue
        gx, gy = np.meshgrid(np.arange(xa, xb + 1) + 0.5, np.arange(ya, yb + 1) + 0.5)
        d = (xs[1] - xs[0]) * (ys[2] - ys[0]) - (xs[2] - xs[0]) * (ys[1] - ys[0])
        if abs(d) < 1e-12: continue
        w1 = ((gx - xs[0]) * (ys[2] - ys[0]) - (xs[2] - xs[0]) * (gy - ys[0])) / d
        w2 = ((xs[1] - xs[0]) * (gy - ys[0]) - (gx - xs[0]) * (ys[1] - ys[0])) / d
        w0 = 1 - w1 - w2; inside = (w0 >= -1e-6) & (w1 >= -1e-6) & (w2 >= -1e-6)
        if not inside.any(): continue
        z = w0 * zs[0] + w1 * zs[1] + w2 * zs[2]
        sub = zb[ya:yb + 1, xa:xb + 1]; upd = inside & (z > sub)
        sub[upd] = z[upd]; img[ya:yb + 1, xa:xb + 1][upd] = colour[t] * shade[t]
    return img
