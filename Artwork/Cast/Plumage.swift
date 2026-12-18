import CoreGraphics
import Foundation
import LoopCore
import simd

/// Small, curved vanes over the measured volumes. The photographs remain
/// the albedo; geometry supplies overlapping edges and a rounded rachis.
/// No feather is a camera-facing card or an independently floating panel.
enum Plumage {
    static let colors = Swatches([
        0x191D20, 0x30383B, 0xF2F0E6, 0xB8B9B2, 0xD59B2F, 0xEB6B35, 0x8C352C, 0x17130F,
        0x53504A, 0x79746A, 0xCE672E, 0xF39A45, 0xABAE9E, 0xE1D9C3, 0x403B35, 0xFFF9E8,
        0x8F9795, 0xD85A31, 0xCFA33F, 0xAD7041,
    ])

    static func chance(_ n: Int, _ salt: Int = 0) -> Float {
        var h = UInt32(truncatingIfNeeded: n) &* 0x9E37_79B1 ^ UInt32(truncatingIfNeeded: salt) &* 0x85EB_CA77
        h ^= h >> 16; h = h &* 0x7FEB_352D; h ^= h >> 15; h = h &* 0x846C_A68B; h ^= h >> 16
        return Float(h & 0xFF_FFFF) / 16_777_216
    }

    /// The study's matte occasionally keys a pale breast feather out with
    /// the background. A closed anatomical volume needs opaque albedo at
    /// those interior texels. Extend the nearest measured feather colour;
    /// the rig's fitted geometry still defines the outer silhouette.
    static func solidPhoto(_ actor: DesktopActor, _ index: Int) -> CGImage? {
        guard let image = ActionPhotos.shared.shot(actor.rawValue, index)?.image else { return nil }
        let w = image.width, h = image.height
        guard let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let data = context.data else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let source = data.assumingMemoryBound(to: UInt8.self)
        var nearest = [Int](repeating: -1, count: w * h), queue = [Int]()
        queue.reserveCapacity(w * h)
        for i in 0..<(w * h) where source[i * 4 + 3] > 224 {
            nearest[i] = i; queue.append(i)
        }
        guard !queue.isEmpty else { return image }
        var read = 0
        while read < queue.count {
            let i = queue[read], x = i % w, y = i / w
            read += 1
            for j in [x > 0 ? i - 1 : -1, x + 1 < w ? i + 1 : -1,
                      y > 0 ? i - w : -1, y + 1 < h ? i + w : -1] where j >= 0 && nearest[j] < 0 {
                nearest[j] = nearest[i]; queue.append(j)
            }
        }
        var pixels = [UInt8](repeating: 255, count: w * h * 4)
        for i in 0..<(w * h) {
            let from = nearest[i] * 4, alpha = max(1, Int(source[from + 3]))
            for c in 0..<3 { pixels[i * 4 + c] = UInt8(min(255, Int(source[from + c]) * 255 / alpha)) }
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    static func seal(_ mesh: inout Skin, bones: Set<Bone>, source: Int, filled: Int) {
        let from = mesh[source], to = mesh[filled]
        let ids = Set(bones.map { Float($0.rawValue) })
        func mapped(_ uv: UV) -> UV? {
            let p = (uv - from.uvOrigin) / from.uvScale
            guard p.x >= -0.001 && p.x <= 1.001 && p.y >= -0.001 && p.y <= 1.001 else { return nil }
            return to.tex(p)
        }
        for i in mesh.vertices.indices where ids.contains(mesh.vertices[i].point.w) {
            var v = mesh.vertices[i]
            if let uv = mapped(UV(v.uv.x, v.uv.y)) { v.uv.x = uv.x; v.uv.y = uv.y }
            if v.uv.z >= 0, let uv = mapped(UV(v.uv.z, v.uv.w)) { v.uv.z = uv.x; v.uv.w = uv.y }
            mesh.vertices[i] = v
        }
    }

    /// A continuous breast and mantle, with the photograph projected onto
    /// its side. The vertical anatomy of divers should not be capped along
    /// the profile's horizontal scan direction in the middle of the breast.
    static func body(_ mesh: inout Skin, center: V, radii: V, hip: UV, height: Float, aspect: Float,
                     sourceV: ClosedRange<Float>, lean: Float = 0.025) {
        let rows = 38, sides = 52
        let photo = mesh[0]
        var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
        for j in 0...rows {
            let lat = -Float.pi / 2 + Float(j) / Float(rows) * Float.pi
            for k in 0...sides {
                let lon = Float(k) / Float(sides) * 2 * .pi
                let d = V(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
                let taper = 1 - 0.10 * d.y
                let p = center + d * radii * V(taper, 1, taper) + V(lean * d.y, 0, 0)
                let radial = d / (radii * V(taper, 1, taper))
                let n = simd_normalize(V(radial.x, radial.y - radial.x * lean / radii.y, radial.z))
                var uv = hip + UV(p.x / (height * aspect), -p.y / height)
                uv.y = min(sourceV.upperBound, max(sourceV.lowerBound, uv.y))
                if let span = photo.across(uv.y, around: 0.5, width: 0.98) {
                    let margin = min(0.025, (span.y - span.x) * 0.14)
                    uv.x = min(span.y - margin, max(span.x + margin, uv.x))
                }
                points.append((p, n, uv))
            }
        }
        for j in 0..<rows {
            for k in 0..<sides {
                let a = UInt32(j * (sides + 1) + k), n = UInt32(sides + 1)
                triangles += [a, a + 1, a + n, a + 1, a + n + 1, a + n]
            }
        }
        mesh.add(.trunk, Paint(0, 0, 0), points: points, triangles: triangles)
    }

    /// A vertical chest projection avoids repeating each horizontal scan
    /// of the side photograph all the way around the breast. A three-quarter
    /// photograph shows only one side properly; `mirrored` (+1 or -1) maps
    /// both sides from that side's half, so the other one does not pick up
    /// a feather edge or wing border as a stripe down the flank.
    static func chest(_ mesh: inout Skin, page: Int = 1, center: UV, scale: UV,
                      sourceV: ClosedRange<Float> = 0...1, mirrored: Float = 0) {
        let front = mesh[page]
        for i in mesh.vertices.indices {
            var v = mesh.vertices[i]
            // Populate the whole connected surface. Leaving -1 on a
            // neighbouring vertex interpolates through unrelated atlas
            // pages and creates a false seam on the forward chest.
            guard Int(v.point.w) == Bone.trunk.rawValue else { continue }
            let z = mirrored == 0 ? v.point.z : mirrored * abs(v.point.z)
            var page = center + UV(-z, -v.point.y) * scale
            page.y = min(sourceV.upperBound, max(sourceV.lowerBound, page.y))
            let safe = front.fabric(page)
            let uv = front.tex(safe)
            v.uv.z = uv.x; v.uv.w = uv.y
            mesh.vertices[i] = v
        }
    }

    /// Sample the existing triangulated surface by area. Each root, vane
    /// and tip shares its parent's atlas coordinates and joint, including
    /// the independent breast projection when one is present.
    static func contour(
        _ mesh: inout Skin, bones: Set<Bone>, density: Float = 2100,
        length: Float = 0.028, width: Float = 0.011, lift: Float = 0.0022,
        flow: V = V(-0.65, -0.8, 0), salt: Int = 0,
        select: (V, V) -> Bool = { _, n in n.y > -0.72 }
    ) {
        let source = mesh.vertices, triangles = mesh.indices
        let ids = Set(bones.map { Float($0.rawValue) })
        for t in stride(from: 0, to: triangles.count - 2, by: 3) {
            let a = source[Int(triangles[t])], b = source[Int(triangles[t + 1])], c = source[Int(triangles[t + 2])]
            guard ids.contains(a.point.w), a.point.w == b.point.w, a.point.w == c.point.w else { continue }
            let p0 = V(a.point.x, a.point.y, a.point.z), p1 = V(b.point.x, b.point.y, b.point.z)
            let p2 = V(c.point.x, c.point.y, c.point.z)
            let expected = simd_length(simd_cross(p1 - p0, p2 - p0)) * 0.5 * density
            let count = min(9, Int(expected) + (chance(t, salt) < expected - floor(expected) ? 1 : 0))
            guard count > 0 else { continue }
            for k in 0..<count {
                let seed = t * 11 + k
                let u = sqrt(chance(seed, salt + 1)), v = chance(seed, salt + 2)
                let weights = V(1 - u, u * (1 - v), u * v)
                let p = p0 * weights.x + p1 * weights.y + p2 * weights.z
                let raw = a.normal * weights.x + b.normal * weights.y + c.normal * weights.z
                var n = V(raw.x, raw.y, raw.z)
                guard simd_length_squared(n) > 1e-10 else { continue }
                n = simd_normalize(n)
                guard select(p, n) else { continue }
                // Back feathers lie towards the tail; breast feathers lie
                // downwards. A little azimuthal variation avoids a grid.
                let localFlow = mix3(flow, V(-1, -0.18, 0), ease((n.y - 0.25) * 1.8))
                var along = localFlow - n * simd_dot(localFlow, n)
                if simd_length_squared(along) < 1e-7 { along = simd_cross(n, front3) }
                if simd_length_squared(along) < 1e-7 { along = right3 }
                along = simd_normalize(along)
                let across = simd_normalize(simd_cross(n, along))
                along = simd_normalize(along + across * ((chance(seed, salt + 3) - 0.5) * 0.24))
                let long = length * (0.55 + 0.29 * chance(seed, salt + 4))
                let wide = width * (0.58 + 0.28 * chance(seed, salt + 5))
                let atlas = a.uv * weights.x + b.uv * weights.y + c.uv * weights.z
                let first = UInt32(mesh.vertices.count)
                var bounds = mesh.regions[Int(a.point.w)]
                // Five cross sections, each with a left edge, raised shaft
                // and right edge. The bent tip is tucked into the next row.
                for j in 0...4 {
                    let f = Float(j) / 4
                    let taper = pow(max(0.001, sin(.pi * (0.11 + f * 0.89))), 0.72)
                    for side in -1...1 {
                        let s = Float(side), ridge: Float = side == 0 ? 1 : 0.18
                        let crown = lift * 0.52 * sin(.pi * f) * ridge
                        let point = p + along * ((f - 0.20) * long)
                            + across * (s * wide * taper * 0.5)
                            + n * (0.0002 + crown + lift * 0.07 * f)
                        let normal = simd_normalize(n - across * (s * 0.075) - along * (0.045 * cos(.pi * f)))
                        bounds.add(point)
                        // A short footprint in the source image retains
                        // its fine mottling without stretching a whole bird.
                        let uv = atlas + (b.uv - a.uv) * ((f - 0.5) * 0.13)
                        mesh.vertices.append(MeshPoint(point: V4(point, a.point.w), normal: V4(normal, raw.w), uv: uv))
                    }
                }
                for j in 0..<4 {
                    for i in 0..<2 {
                        let q = first + UInt32(j * 3 + i)
                        mesh.indices += [q, q + 1, q + 3, q + 1, q + 4, q + 3]
                    }
                }
                mesh.regions[Int(a.point.w)] = bounds
            }
        }
    }

    /// A narrow, solid vane for flight-feather fringes and fine down.
    static func vane(
        _ mesh: inout Skin, _ bone: Bone, _ paint: Paint, from root: V, to tip: V,
        width: Float, normal: V = front3, arch: Float = 0.003
    ) {
        let along = simd_normalize(tip - root)
        let n = simd_normalize(normal - along * simd_dot(normal, along))
        let across = simd_normalize(simd_cross(along, n))
        var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
        for back in [false, true] {
            for j in 0...6 {
                let t = Float(j) / 6
                let w = width * pow(max(0.0001, sin(.pi * (0.08 + t * 0.92))), 0.65)
                for k in -1...1 {
                    let s = Float(k), crown: Float = k == 0 ? 1 : 0.2
                    let p = mix3(root, tip, t) + across * (s * w * 0.5)
                        + n * (arch * sin(.pi * t) * crown + (back ? -0.0007 : 0.0007))
                    let shade = simd_normalize(n - across * (s * 0.17)) * (back ? -1 : 1)
                    points.append((p, shade, nil))
                }
            }
        }
        for j in 0..<6 {
            for k in 0..<2 {
                let q = UInt32(j * 3 + k), b = q + 21
                triangles += [q, q + 1, q + 3, q + 1, q + 4, q + 3,
                              b, b + 3, b + 1, b + 1, b + 3, b + 4]
            }
            let l = UInt32(j * 3), r = l + 2
            triangles += [l, l + 3, l + 21, l + 3, l + 24, l + 21,
                          r, r + 21, r + 3, r + 3, r + 21, r + 24]
        }
        mesh.add(bone, paint, points: points, triangles: triangles)
    }

    /// Three articulated-looking toes joined by a shallow, fleshy web.
    /// Its entire sole fits above the rig's established ankle clearance.
    static func webbedFeet(_ mesh: inout Skin, page: Int, orange: Bool) {
        let skin = colors.paint(orange ? 10 : 8, on: page, gloss: 0.18)
        let scale = colors.paint(orange ? 11 : 9, on: page, gloss: 0.15)
        let claw = colors.paint(orange ? 14 : 7, on: page, gloss: 0.3)
        for bone in [Bone.footL, .footR] {
            mesh.ball(bone, skin, at: V(0.014, -0.004, 0), radii: V(0.029, 0.012, 0.029), rings: 8, sides: 12)
            let toes = [V(0.079, -0.011, -0.041), V(0.100, -0.011, 0), V(0.079, -0.011, 0.041)]
            for i in 0..<2 {
                let a = toes[i], b = toes[i + 1]
                var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
                for under in [false, true] {
                    for j in 0...4 {
                        let t = Float(j) / 4
                        for k in 0...6 {
                            let u = Float(k) / 6
                            let edge = mix3(a, b, u) + V(-0.013 * sin(.pi * u), 0, 0)
                            var p = mix3(V(0.006, -0.006, 0), edge, t)
                            p.y += (under ? -0.003 : 0) + 0.002 * sin(.pi * t)
                            points.append((p, under ? -up3 : up3, nil))
                        }
                    }
                }
                for j in 0..<4 {
                    for k in 0..<6 {
                        let q = UInt32(j * 7 + k), back = q + 35
                        triangles += [q, q + 1, q + 7, q + 1, q + 8, q + 7,
                                      back, back + 7, back + 1, back + 1, back + 7, back + 8]
                    }
                }
                mesh.add(bone, skin, points: points, triangles: triangles)
            }
            for end in toes {
                let way = simd_normalize(V(end.x, 0, end.z))
                mesh.rod(bone, skin, from: V(0.003, -0.005, 0), to: end, radius: 0.0075, end: 0.005, sides: 8)
                mesh.rod(bone, claw, from: end, to: end + way * 0.010 + V(0, -0.001, 0), radius: 0.0045, end: 0.0007, sides: 7)
                for k in 1...6 {
                    let t = Float(k) / 7, at = mix3(V(0.003, -0.005, 0), end, t)
                    let cross = simd_normalize(simd_cross(up3, way)) * (0.0055 * (1 - 0.25 * t))
                    mesh.rod(bone, scale, from: at - cross + V(0, 0.0055, 0),
                             to: at + cross + V(0, 0.0055, 0), radius: 0.00085, sides: 5)
                }
            }
            mesh.rod(bone, skin, from: V(-0.003, -0.003, 0), to: V(-0.025, -0.010, 0), radius: 0.006, end: 0.003, sides: 7)
            mesh.rod(bone, claw, from: V(-0.025, -0.010, 0), to: V(-0.032, -0.013, 0), radius: 0.003, end: 0.0007, sides: 6)
        }
    }

    static func blink(_ seconds: Float, tired: Float) -> Float {
        let cycle = floor(seconds / 4.1), start = cycle * 4.1 + 0.8 + chance(Int(cycle), 47) * 2.7
        let t = (seconds - start) / 0.18
        let blink: Float = t > 0 && t < 1 ? pow(sin(.pi * t), 0.65) : 0
        return max(blink, 0.20 * tired)
    }

    /// A feathered collar with caps buried inside the breast and skull.
    /// A shaft sampled across a profile's edge could bring a transparent,
    /// scalloped cut into the middle of a white breast when it turned.
    static func collarPage(penguin: Bool) -> CGImage? {
        let width = 256, height = 128
        var pixels = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            let t = Float(y) / Float(height - 1)
            for x in 0..<width {
                let a = Float(x) / Float(width - 1) * 2 * .pi
                let front = ease((-cos(a) + 0.25) / 0.75)
                var color: V
                if penguin {
                    let throat = mix3(V(0.93, 0.925, 0.88), V(0.88, 0.72, 0.30), ease((t - 0.23) / 0.65))
                    let back = mix3(V(0.34, 0.37, 0.38), V(0.095, 0.11, 0.12), ease(t * 1.1))
                    color = mix3(back, throat, front)
                } else {
                    color = mix3(V(0.10, 0.12, 0.13), V(0.88, 0.885, 0.85), front)
                }
                let grain = (chance(y * width + x, 163) - 0.5) * 0.023
                    + 0.006 * sin(a * 131 + t * 47)
                color += V(repeating: grain)
                let i = (y * width + x) * 4
                pixels[i] = UInt8(sat(color.x) * 255)
                pixels[i + 1] = UInt8(sat(color.y) * 255)
                pixels[i + 2] = UInt8(sat(color.z) * 255)
            }
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    static func collar(_ mesh: inout Skin, page: Int, length: Float,
                       rootRadius: Float = 0.086, tipRadius: Float = 0.064,
                       uv: ((Float, Float) -> UV)? = nil) {
        let rows = 32, sides = 48
        var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
        func point(_ t: Float, _ a: Float) -> V {
            let cap = sqrt(sat(min(t, 1 - t) * 19 + 0.0001))
            let feather = 0.0007 * sin(5 * a + t * 7) * sin(.pi * t)
            let r = (mixf(rootRadius, tipRadius, t) - 0.0035 * sin(.pi * t) + feather) * cap
            return V(cos(a) * r - 0.013 * sin(.pi * t),
                     0.035 - t * (length + 0.070), sin(a) * r * 0.94)
        }
        for j in 0...rows {
            let t = Float(j) / Float(rows)
            for k in 0...sides {
                let a = Float(k) * 2 * .pi / Float(sides), c = cos(a), s = sin(a)
                let p = point(t, a), e: Float = 0.0005
                let across = point(t, a + e) - point(t, a - e)
                let along = point(min(1, t + e), a) - point(max(0, t - e), a)
                var n = simd_cross(across, along)
                if simd_dot(n, V(c, 0, s)) < 0 { n = -n }
                n = simd_length_squared(n) > 1e-15 ? simd_normalize(n) : V(c, 0, s)
                points.append((p, n, uv?(a,t) ?? UV(Float(k) / Float(sides), t)))
            }
        }
        for j in 0..<rows {
            for k in 0..<sides {
                let a = UInt32(j * (sides + 1) + k), b = a + 1, n = UInt32(sides + 1)
                triangles += [a, b, a + n, b, b + n, a + n]
            }
        }
        mesh.add(.neck, Paint(page, 0, 0), points: points, triangles: triangles)
    }
}
