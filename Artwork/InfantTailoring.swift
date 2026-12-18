import CoreGraphics
import Foundation
import simd
import LoopCore

/// Only the crawler wears this tailoring. All surfaces are baked once;
/// the photographed face and the existing joint palette stay in motion.
enum InfantTailoring {
    private static func white(_ mesh: Skin, light: Float = 1) -> Paint {
        // Original's cream-white ink, never a patch containing bare skin.
        Paint(4, 0.1875, 0.75, gloss: 0.018, light: light).finished(.woven)
    }

    static func finishHead(_ mesh: inout Skin, head: UV, size: Float, look: Look, frontHeight: Float, span: Float) {
        let rows = 74, sides = 48
        guard mesh.vertices.count == (rows + 1) * sides else { return }
        let original = mesh.vertices
        let mat = mesh[0]
        let sideTop = max(0.018, broadCrown(mat, center: head.x, width: 0.60) - 0.006)
        let trim = max(0, sideTop - 0.023)
        // The first photograph scanline is a clipped hair silhouette, not
        // a skull cross-section. Close it as a rounded dome with one pole.
        let last = 24
        var centers = [Float](), radii = [Float](), depths = [Float]()
        for row in 0...last {
            let ring = original[(row * sides)..<((row + 1) * sides)]
            let lo = ring.map { $0.point.x }.min()!, hi = ring.map { $0.point.x }.max()!
            centers.append((lo + hi) * 0.5); radii.append((hi - lo) * 0.5)
            depths.append(ring.map { abs($0.point.z) }.max()!)
        }
        // Below the occiput the profile photograph runs on into the
        // shoulder, which a turning head would smear into level bands.
        // Where the back edge stops being a real silhouette, fold the
        // lowest hair down over the nape instead.
        func photo(_ i: Int) -> UV { (UV(original[i].uv.x, original[i].uv.y) - mat.uvOrigin) / mat.uvScale }
        let pixel = 1 / mat.size.x
        let nape = (last...rows).first { row in
            let back = photo(row * sides + sides / 2)
            return mat.alpha(back - UV(4 * pixel, 0)) > 128 && mat.alpha(back - UV(8 * pixel, 0)) > 128
        } ?? rows + 1
        let line = photo(max(0, nape - 1) * sides).y
        for row in 0...rows {
            for side in 0..<sides {
                let i = row * sides + side
                if row < last {
                    let t = Float(row) / Float(last)
                    let round = sqrt(max(0, 1 - (1 - t) * (1 - t)))
                    let measured = ease((t - 0.25) / 0.75)
                    let mid = mixf(centers[last], centers[row], measured)
                    let theta = Float(side) * 2 * .pi / Float(sides)
                    let radius = mixf(radii[last] * round, radii[row], measured)
                    let depth = mixf(depths[last] * round, depths[row], measured)
                    mesh.vertices[i].point.x = mid + cos(theta) * radius
                    mesh.vertices[i].point.z = sin(theta) * depth
                    mesh.vertices[i].point.y -= trim * size * (1 - ease(t))
                }
                var uv = (UV(original[i].uv.x, original[i].uv.y) - mat.uvOrigin) / mat.uvScale
                // The uppermost alpha silhouette is a stray curl; sample
                // just inside the coherent hair instead of its crop edge.
                if row < 3 { uv.y = max(sideTop, uv.y) }
                let middle = head.x + (row < 3 ? centers[last] :
                    (original[row * sides].point.x + original[row * sides + sides / 2].point.x) * 0.5) / (mat.ratio * size)
                if row >= nape {
                    // Fully folded at the back edge, untouched from midway
                    // to the ear forward.
                    let back = photo(row * sides + sides / 2).x, face = photo(row * sides).x
                    let w = 1 - ease((uv.x - back) / max(0.001, (face - back) * 0.5))
                    let folded = UV(uv.x, mixf(uv.y, line - (uv.y - line) * 0.6, w))
                    if opaque(mat, folded) { uv = folded }
                }
                // Only the rebuilt dome is walked inward to coherent hair.
                // Below it, large inward steps would move the nose and lips
                // off the profile edge and double them in a far three-quarter
                // view; the nearest opaque texel is enough there.
                if row < last {
                    for _ in 0..<18 {
                        if opaque(mat, uv) { break }
                        uv.x = mixf(uv.x, middle, 0.18)
                        uv.y += 0.0015
                    }
                } else {
                    uv = inside(mat, uv)
                }
                uv = mat.fabric(uv)
                let safe = mat.tex(uv)
                mesh.vertices[i].uv.x = safe.x; mesh.vertices[i].uv.y = safe.y
                // The independent frontal photo and its optical axis
                // remain exactly calibrated through the hair and eyes.

            }
        }
        // Use derivatives of the finished dome, without changing the
        // calibrated cheeks or the optical axes of the face photographs.
        for row in 0..<last {
            for side in 0..<sides {
                let i = row * sides + side
                let a = xyz(mesh.vertices[row * sides + (side + 1) % sides].point)
                    - xyz(mesh.vertices[row * sides + (side + sides - 1) % sides].point)
                let b = xyz(mesh.vertices[min(rows, row + 1) * sides + side].point)
                    - xyz(mesh.vertices[max(0, row - 1) * sides + side].point)
                var n = simd_cross(a, b)
                if row == 0 { n = V(0, 1, 0) }
                if simd_length_squared(n) > 1e-18 {
                    if simd_dot(n, V(0, 0, mesh.vertices[i].point.z)) < 0 { n = -n }
                    mesh.vertices[i].normal = V4(simd_normalize(n), 1)
                }
            }
        }
        releaseFrontEdge(&mesh, from: last, rows: rows, sides: sides,
                         scale: frontHeight / (span * size * mesh[1].ratio))
        scalp(&mesh, look: look)
        var bounds = Region()
        for vertex in mesh.vertices { bounds.add(xyz(vertex.point)) }
        mesh.regions[Bone.head.rawValue] = bounds
    }

    /// The frontal photograph is held inside the face measured on each
    /// scanline. Where the head is deeper than that face, the clamp repeats
    /// one cheek-edge texel across the temple and behind the ear, which a
    /// three-quarter turn shows as level streaks. Let those vertices run on
    /// past the edge into its transparent margin, so the existing alpha
    /// weighting hands the side of the head back to the profile photograph.
    private static func releaseFrontEdge(_ mesh: inout Skin, from first: Int, rows: Int, sides: Int, scale: Float) {
        let front = mesh[1], pixel = 1 / front.size.x
        // The loft keeps one straight optical axis down the face; its
        // mid-plane vertices sit on that axis wherever the face is measured.
        let axes = (rows * 3 / 10...rows * 7 / 10).map {
            (mesh.vertices[$0 * sides].uv.z - 2 - front.uvOrigin.x) / front.uvScale.x
        }.sorted()
        let axis = axes[axes.count / 2]
        for row in first...rows {
            for side in 0..<sides {
                let i = row * sides + side
                let v = mesh.vertices[i]
                guard v.uv.z >= 2 else { continue }
                var p = (UV(v.uv.z - 2, v.uv.w) - front.uvOrigin) / front.uvScale
                let wanted = axis - v.point.z * scale
                guard abs(wanted - p.x) > 1.5 * pixel else { continue }
                let step = (wanted < p.x ? -1 : 1) * pixel
                // A wide translucent fringe or an ear keeps the measured edge.
                var q = p, moved: Float = 0
                while front.alpha(q) >= 30, moved < 14, moved < abs(wanted - p.x) / pixel {
                    q.x += step; moved += 1
                }
                guard front.alpha(q) < 30 else { continue }
                p.x = q.x + step
                let t = front.tex(p)
                mesh.vertices[i].uv.z = t.x + 2; mesh.vertices[i].uv.w = t.y
            }
        }
    }

    /// Ignore a few isolated flyaway hairs when measuring the calvarium.
    private static func broadCrown(_ mat: Swatch, center: Float, width: Float) -> Float {
        let spans = (0..<80).map { i -> (Float, Float) in
            let y = Float(i) * 0.002
            return (y, mat.across(y, around: center, width: width).map { $0.y - $0.x } ?? 0)
        }
        let broad = (spans.map { $0.1 }.max() ?? 0) * 0.50
        return spans.first { $0.1 > broad }?.0 ?? 0.04
    }

    private static func xyz(_ p: V4) -> V { V(p.x, p.y, p.z) }
    /// The nearest texel solidly inside the photograph, found in one-texel
    /// rings so a silhouette vertex moves as little as possible.
    private static func inside(_ swatch: Swatch, _ p: UV) -> UV {
        if swatch.alpha(p) >= 200 { return p }
        let step = UV(repeating: 1) / swatch.size
        for i in 1...12 {
            for d in [UV(1, 0), UV(-1, 0), UV(0, -1), UV(0, 1), UV(-1, 1), UV(1, 1), UV(1, -1), UV(-1, -1)] {
                let q = p + d * step * Float(i)
                if swatch.alpha(q) >= 200 { return q }
            }
        }
        return p
    }
    private static func opaque(_ swatch: Swatch, _ p: UV) -> Bool {
        let delta = UV(repeating: 1.3) / swatch.size
        return [p, p + delta, p - delta, p + delta * UV(1, -1), p + delta * UV(-1, 1)]
            .allSatisfy { swatch.alpha($0) > 238 }
    }

    /// The supplied overhead photograph contains the actual crown and
    /// whorl. Bake it into a tiny scalp chart, fading into the calibrated
    /// profile at the temples. No new resource or per-frame sampling work.
    private static func scalp(_ mesh: inout Skin, look: Look) {
        guard let photo = Art.photo(PortraitPose(.baby, .floor, .travel, tick: 6), look: look)?.image,
            let study = Textiles([photo]) else { return }
        let side = mesh[0], overhead = study.swatches[0]
        let cut = 26, sides = 48, width = 256, height = 128
        // The youngest photographs place the head between both palms.
        // The small offsets retain each infant's real parting and whorl.
        let centers: [UV] = [
            UV(0.54, 0.535), UV(0.535, 0.60), UV(0.52, 0.57), UV(0.54, 0.56),
            UV(0.53, 0.56), UV(0.53, 0.56), UV(0.53, 0.56), UV(0.53, 0.56),
            UV(0.53, 0.56), UV(0.53, 0.56), UV(0.54, 0.54), UV(0.53, 0.56), UV(0.54, 0.535),
        ]
        let center = centers[look.id]
        func sample(_ swatch: Swatch, _ p: UV) -> V4 {
            let x = max(0, min(swatch.size.x - 1.001, p.x * swatch.size.x - 0.5))
            let y = max(0, min(swatch.size.y - 1.001, p.y * swatch.size.y - 0.5))
            let ix = Int(x), iy = Int(y), fx = x - Float(ix), fy = y - Float(iy)
            func pixel(_ x: Int, _ y: Int) -> V4 {
                let n = swatch.offset + y * swatch.rowBytes + x * 4
                return V4(Float(swatch.data[n]), Float(swatch.data[n + 1]),
                          Float(swatch.data[n + 2]), Float(swatch.data[n + 3])) / 255
            }
            let a = pixel(ix, iy) * (1 - fx) + pixel(ix + 1, iy) * fx
            let b = pixel(ix, iy + 1) * (1 - fx) + pixel(ix + 1, iy + 1) * fx
            return a * (1 - fy) + b * fy
        }
        var rgba = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            let t = Float(y) / Float(height - 1), row = t * Float(cut)
            let j = min(cut - 1, Int(row)), f = row - Float(j)
            for x in 0..<width {
                let theta = Float(x) / Float(width - 1) * Float(sides)
                let a = Int(theta) % sides, b = (a + 1) % sides, q = theta - floor(theta)
                func interpolate(_ ring: Int) -> MeshPoint {
                    let v = mesh.vertices[ring * sides + a], w = mesh.vertices[ring * sides + b]
                    return MeshPoint(point: v.point * (1 - q) + w.point * q,
                                     normal: v.normal, uv: v.uv * (1 - q) + w.uv * q)
                }
                let v = interpolate(j), w = interpolate(j + 1)
                let p = v.point * (1 - f) + w.point * f
                let uv = v.uv * (1 - f) + w.uv * f
                let raw = (UV(uv.x, uv.y) - side.uvOrigin) / side.uvScale
                let profile = sample(side, raw)
                let top = sample(overhead, center + UV(-p.z * 1.45, p.x * 1.45))
                let blend = (1 - ease((t - 0.43) / 0.57)) * ease((top.w - 0.86) / 0.13)
                let color = profile / max(0.001, profile.w) * (1 - blend)
                    + top / max(0.001, top.w) * blend
                let n = (y * width + x) * 4
                for channel in 0..<3 { rgba[n + channel] = UInt8(max(0, min(255, color[channel] * 255))) }
            }
        }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let bitmap = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        guard let provider = CGDataProvider(data: Data(rgba) as CFData),
            let chart = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                                bytesPerRow: width * 4, space: space, bitmapInfo: bitmap, provider: provider,
                                decode: nil, shouldInterpolate: true, intent: .defaultIntent),
            let atlasProvider = CGDataProvider(data: mesh.textile.pixels as CFData),
            let atlas = CGImage(width: mesh.textile.width, height: mesh.textile.height,
                                bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: mesh.textile.width * 4,
                                space: space, bitmapInfo: bitmap, provider: atlasProvider,
                                decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return }
        // Whole texels: a fractional origin such as 3.9999 would widen the
        // crop outward and shift every photograph by one pixel.
        let pages = mesh.textile.swatches.compactMap { swatch in
            atlas.cropping(to: CGRect(x: Int((swatch.uvOrigin.x * Float(mesh.textile.width)).rounded()),
                                     y: Int((swatch.uvOrigin.y * Float(mesh.textile.height)).rounded()),
                                     width: Int(swatch.size.x), height: Int(swatch.size.y)))
        }
        guard pages.count == mesh.textile.swatches.count,
            zip(pages, mesh.textile.swatches).allSatisfy({ $0.width == Int($1.size.x) && $0.height == Int($1.size.y) }),
            let textile = Textiles(pages + [chart]) else { return }
        let previous = mesh, front = previous[1]
        mesh = Skin(textile)
        mesh.vertices = previous.vertices; mesh.indices = previous.indices
        mesh.regions = previous.regions
        for i in mesh.vertices.indices {
            let uv = previous.vertices[i].uv
            let a = mesh[0].tex((UV(uv.x, uv.y) - side.uvOrigin) / side.uvScale)
            let b = mesh[1].tex((UV(uv.z - 2, uv.w) - front.uvOrigin) / front.uvScale)
            mesh.vertices[i].uv = V4(a.x, a.y, b.x + 2, b.y)
        }
        // A duplicated meridian and boundary ring keep atlas coordinates
        // from interpolating across different photographic pages.
        let start = UInt32(mesh.vertices.count), scalp = mesh[pages.count]
        for row in 0...cut { for side in 0...sides {
            var point = mesh.vertices[row * sides + side % sides]
            // Texel centres: the chart's first and last columns and rows
            // are its meridian and boundary, never the atlas gutter.
            let uv = scalp.tex(UV((Float(side) / Float(sides) * Float(width - 1) + 0.5) / Float(width),
                                  (Float(row) / Float(cut) * Float(height - 1) + 0.5) / Float(height)))
            point.uv.x = uv.x; point.uv.y = uv.y
            mesh.vertices.append(point)
        }}
        mesh.indices.removeFirst(cut * sides * 6)
        let stride = UInt32(sides + 1)
        for row in 0..<cut { for side in 0..<sides {
            let a = start + UInt32(row * (sides + 1) + side), b = a + 1
            mesh.indices.append(contentsOf: [a, b, a + stride, b, b + stride, a + stride])
        }}
    }

    private static func complexion(_ mesh: Skin, height: Float) -> Paint {
        let mat = mesh[1]
        var candidates = [(UV, V)]()
        for j in 0..<15 { for i in 0..<19 {
            let p = UV(0.31 + Float(i) * 0.021, height * (0.66 + Float(j) * 0.012))
            let x = Int(p.x * mat.size.x), y = Int(p.y * mat.size.y)
            guard x >= 0, y >= 0, x < Int(mat.size.x), y < Int(mat.size.y), mat.alpha(p) > 245 else { continue }
            let n = mat.offset + y * mat.rowBytes + x * 4
            let rgb = V(Float(mat.data[n]), Float(mat.data[n + 1]), Float(mat.data[n + 2])) / 255
            if rgb.x > rgb.z + 0.045, rgb.x > rgb.y * 0.97, rgb.y > rgb.z * 0.99,
                rgb.x > 0.21, rgb.x < 0.95 { candidates.append((p, rgb)) }
        }}
        let means = (0..<3).map { k -> Float in
            let sorted = candidates.map { $0.1[k] }.sorted()
            return sorted.isEmpty ? 0.6 : sorted[sorted.count / 2]
        }
        let median = V(means[0], means[1], means[2])
        let at = candidates.min { simd_length_squared($0.1 - median) < simd_length_squared($1.1 - median) }?.0
            ?? UV(0.55, height * 0.74)
        return Paint(1, at.x, at.y, gloss: 0.035, light: 1.025).finished(.skin)
    }

    static func build(
        _ mesh: inout Skin, shoulder: UV, hip: UV, head: UV,
        units: UV, pivot: UV, frontHeight: Float
    ) {
        let cloth = white(mesh), skin = complexion(mesh, height: frontHeight)
        let ink = mesh[cloth.page].tex(cloth.at)
        let begin = mesh.vertices.count
        // One closed torso under the shoulders, pelvis and sleeves. The
        // subtle folds have a continuous derivative and no painted seams.
        mesh.fittedSurface(.trunk, rows: 64, sides: 48) { t, phi in
            let x = mixf(hip.x - 0.136, shoulder.x + 0.121, t)
            let back = ease((x - hip.x) / max(0.1, shoulder.x - hip.x))
            let centre = mixf(hip.y - 0.052, shoulder.y + 0.017, back)
            let end = sat(min(t / 0.29, (1 - t) / 0.29))
            let cap = sqrt(max(0, 1 - (1 - end) * (1 - end)))
            let fold = (0.0012 * sin(phi * 6 + t * 7) + 0.0007 * sin(phi * 11 - t * 13)) * sin(.pi * t)
            let r = (mixf(0.131, 0.122, back) + fold) * cap
            let p = (xy(x, centre) - pivot) * units
            return (V(p.x, p.y + cos(phi) * r, sin(phi) * 1.08 * r), ink)
        }
        finish(&mesh, from: begin, with: cloth)
        mesh.ball(.pelvis, cloth, radii: V(0.148, 0.125, 0.154), rings: 28, sides: 40)
        let neckLength = simd_length((head - shoulder) * units)
        segment(&mesh, .neck, cloth, length: neckLength * 0.68, top: 0.064, middle: 0.059, bottom: 0.048, cap: 0.72)
        // A short, soft neck disappears under the jaw and into the collar.
        let neckline = V(0, -neckLength * 0.57, 0)
        mesh.rod(.neck, skin, from: neckline, to: V(0, -neckLength, 0), radius: 0.047, end: 0.043, sides: 24)
        for near in [false, true] {
            let upper: Bone = near ? .armL : .armR, fore: Bone = near ? .elbowL : .elbowR
            segment(&mesh, upper, cloth, length: 0.17, top: 0.064, middle: 0.060, bottom: 0.047, cap: 0.80)
            segment(&mesh, fore, cloth, length: 0.161, top: 0.049, middle: 0.043, bottom: 0.032, cap: 0.56)
            // The sleeve ends around the wrist, and the rounded palm
            // remains inside its cuff through all existing hand rotations.
            hand(&mesh, near ? .handL : .handR, skin: skin, sign: near ? 1 : -1)
            segment(&mesh, near ? .thighL : .thighR, cloth,
                    length: 0.189, top: 0.091, middle: 0.082, bottom: 0.066, cap: 0.91)
            segment(&mesh, near ? .calfL : .calfR, cloth,
                    length: 0.212, top: 0.062, middle: 0.058, bottom: 0.041, cap: 0.88)
            foot(&mesh, near ? .footL : .footR, cloth: cloth)
        }
    }

    private static func finish(_ mesh: inout Skin, from start: Int, with paint: Paint) {
        for i in start..<mesh.vertices.count {
            mesh.vertices[i].uv.z = paint.material.rawValue
            mesh.vertices[i].uv.w = paint.finish
            mesh.vertices[i].normal.w = paint.light
        }
    }

    private static func segment(
        _ mesh: inout Skin, _ bone: Bone, _ paint: Paint, length: Float,
        top: Float, middle: Float, bottom: Float, cap: Float
    ) {
        let start = mesh.vertices.count
        let uv = mesh[paint.page].tex(paint.at)
        mesh.fittedSurface(bone, rows: 40, sides: 28) { v, phi in
            let t = sat((v - 0.15) / 0.70)
            let end = (v - min(0.85, max(0.15, v))) / 0.15
            let angle = end * .pi / 2
            let bulge = middle - (top + bottom) * 0.5
            let r = mixf(top, bottom, ease(t)) + sin(.pi * t) * bulge
            let crease = 0.00065 * sin(t * 27 + 0.75 * sin(phi * 3)) * sin(.pi * t)
            let radial = max(0, r + crease) * cos(angle)
            return (V(cos(phi) * radial, -length * t - r * sin(angle) * cap, sin(phi) * radial * 0.94), uv)
        }
        finish(&mesh, from: start, with: paint)
    }

    private static func hand(_ mesh: inout Skin, _ bone: Bone, skin: Paint, sign: Float) {
        mesh.ball(bone, skin, at: V(0.022, 0.0005, 0), radii: V(0.046, 0.0255, 0.035), rings: 22, sides: 32)
        // Short infant fingers have broad roots and a soft, rounded nail
        // end. Their pads retain the existing palm's ground plane.
        for i in 0..<4 {
            let z = (Float(i) - 1.5) * 0.0165 * sign
            let tip: Float = [0.091, 0.100, 0.096, 0.085][i]
            digit(&mesh, bone, skin, from: V(0.048, -0.006, z), to: V(tip, -0.018, z * 1.10),
                  root: 0.0114, tip: 0.0082, flatten: 0.92)
        }
        digit(&mesh, bone, skin, from: V(0.013, -0.002, -0.025 * sign),
              to: V(0.057, -0.016, -0.048 * sign), root: 0.015, tip: 0.010, flatten: 0.85)
    }

    private static func digit(
        _ mesh: inout Skin, _ bone: Bone, _ paint: Paint, from a: V, to b: V,
        root: Float, tip: Float, flatten: Float
    ) {
        let axis = simd_normalize(b - a)
        let z = simd_normalize(simd_cross(axis, up3)), y = simd_cross(z, axis)
        let uv = mesh[paint.page].tex(paint.at), first = mesh.vertices.count
        mesh.fittedSurface(bone, rows: 22, sides: 16) { v, phi in
            let t = sat((v - 0.12) / 0.76)
            let end = (v - min(0.88, max(0.12, v))) / 0.12 * .pi / 2
            let r = mixf(root, tip, ease(t))
            let center = mix3(a, b, t) + axis * (r * sin(end)) + V(0, 0.0018 * sin(.pi * t), 0)
            return (center + (y * (cos(phi) * flatten) + z * sin(phi)) * (r * cos(end)), uv)
        }
        finish(&mesh, from: first, with: paint)
    }

    private static func foot(_ mesh: inout Skin, _ bone: Bone, cloth: Paint) {
        // A footed sleeper has a rounded instep and a broad soft sole;
        // the ankle remains inside the calf instead of a disconnected bead.
        let first = mesh.vertices.count, uv = mesh[cloth.page].tex(cloth.at)
        let turn = rz(0.56)
        mesh.fittedSurface(bone, rows: 32, sides: 28) { t, phi in
            let arc = max(0, sin(.pi * t))
            let toe = ease((0.72 - t) / 0.48)
            let ankle = exp(-pow((t - 0.82) / 0.24, 2))
            let width = (0.030 + 0.011 * toe) * pow(arc, 0.52)
            let height = (0.031 + 0.008 * ankle) * sqrt(arc)
            let x = mixf(-0.082, 0.034, t)
            let y = 0.002 + cos(phi) * height
            return (turn * V(x, y, sin(phi) * width), uv)
        }
        finish(&mesh, from: first, with: cloth)
    }
}
