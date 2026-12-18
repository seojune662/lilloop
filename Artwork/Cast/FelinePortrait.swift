import CoreGraphics
import Foundation
import LoopCore
import simd

/// Projected fur and shallow eyes from the supplied front/profile studies.
/// The two fur pages have their photographed eyes removed; the clean iris
/// page is used once on a recessed almond, with the existing animated pupil
/// and lids layered over it. No photographic eye remains behind that eye.
enum FelinePortrait {
    private final class Sockets: @unchecked Sendable {
        private let lock = NSLock()
        private var positions: [String: V] = [:]
        func get(_ key: String) -> V? { lock.lock(); defer { lock.unlock() }; return positions[key] }
        func put(_ key: String, _ p: V) { lock.lock(); positions[key] = p; lock.unlock() }
    }
    private static let sockets = Sockets()
    static func anchor(_ actor: DesktopActor, _ side: Float, fallback: V) -> V {
        sockets.get(actor.rawValue + (side > 0 ? "/L" : "/R")) ?? fallback
    }
    struct Study {
        let index: Int
        let left, right, profile: UV
        let eyeX, eyeY, eyeZ, noseX, noseY: Float
        let frontNose, profileNose: UV
    }
    static func study(_ actor: DesktopActor) -> Study {
        switch actor {
        case .tabby: Study(index: 0, left: UV(0.376, 0.492), right: UV(0.660, 0.489), profile: UV(0.650, 0.480),
                           eyeX: 0.1575, eyeY: 0.055, eyeZ: 0.0475, noseX: 0.1905, noseY: 0.0115,
                           frontNose: UV(0.525, 0.670), profileNose: UV(0.814, 0.641))
        case .tuxedo: Study(index: 1, left: UV(0.359, 0.481), right: UV(0.666, 0.475), profile: UV(0.680, 0.476),
                            eyeX: 0.168, eyeY: 0.057, eyeZ: 0.058, noseX: 0.2165, noseY: 0.018,
                            frontNose: UV(0.523, 0.657), profileNose: UV(0.838, 0.647))
        case .siamese: Study(index: 2, left: UV(0.370, 0.506), right: UV(0.655, 0.506), profile: UV(0.621, 0.503),
                             eyeX: 0.1342, eyeY: 0.044, eyeZ: 0.055, noseX: 0.213, noseY: -0.0066,
                             frontNose: UV(0.518, 0.691), profileNose: UV(0.844, 0.677))
        default: Study(index: 3, left: UV(0.381, 0.508), right: UV(0.646, 0.508), profile: UV(0.652, 0.511),
                       eyeX: 0.154, eyeY: 0.061, eyeZ: 0.067, noseX: 0.258, noseY: -0.004,
                       frontNose: UV(0.521, 0.746), profileNose: UV(0.937, 0.741))
        }
    }

    static func pages(_ actor: DesktopActor) -> [CGImage] {
        guard let sheet = Art.fieldPortraits() else { return [] }
        let s = study(actor), width = sheet.width / 4, height = sheet.height / 3
        let x = (s.index % 2) * 2 * width, y = (s.index / 2) * height
        guard let front = sheet.cropping(to: CGRect(x: x, y: y, width: width, height: height)),
              let profile = sheet.cropping(to: CGRect(x: x + width, y: y, width: width, height: height)) else { return [] }
        return [retouch(front, eyes: [s.left, s.right]), retouch(profile, eyes: [s.profile]),
                retouch(front, eyes: [s.left, s.right], pupilOnly: true)].compactMap { $0 }
    }

    private static func retouch(_ image: CGImage, eyes: [UV], pupilOnly: Bool = false) -> CGImage? {
        let w = image.width, h = image.height
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let data = c.data else { return nil }
        c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let original = Array(UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: w * h * 4))
        let bytes = data.assumingMemoryBound(to: UInt8.self)
        func sample(_ u: Float, _ v: Float, _ channel: Int) -> Float {
            let x = max(0, min(w - 1, Int(u * Float(w)))), y = max(0, min(h - 1, Int(v * Float(h))))
            return Float(original[(y * w + x) * 4 + channel])
        }
        for y in 0..<h { for x in 0..<w {
            let uv = UV((Float(x) + 0.5) / Float(w), (Float(y) + 0.5) / Float(h))
            for eye in eyes {
                let radius = pupilOnly ? UV(0.017, 0.036) : UV(0.100, 0.072)
                let delta = (uv - eye) / radius, distance = simd_length(delta)
                guard distance < 1 else { continue }
                let weight = ease((1 - distance) / (pupilOnly ? 0.22 : 0.28))
                for channel in 0..<3 {
                    let value: Float
                    if pupilOnly {
                        // Replace the dark pupil with neighbouring real iris
                        // fibres; the existing pupil joint supplies the slit.
                        let side: Float = delta.x >= 0 ? 1 : -1
                        value = sample(eye.x + side * 0.026, eye.y + (uv.y - eye.y) * 0.65, channel)
                    } else {
                        let above = sample(uv.x, eye.y - 0.092 + (uv.y - eye.y) * 0.18, channel)
                        let below = sample(uv.x, eye.y + 0.084 + (uv.y - eye.y) * 0.18, channel)
                        value = mixf(above, below, sat(0.5 + delta.y * 0.5))
                    }
                    let q = (y * w + x) * 4 + channel
                    bytes[q] = UInt8(max(0, min(255, mixf(Float(original[q]), value, weight))))
                }
            }
        } }
        return c.makeImage()
    }

    /// Horizontal sections from chin to crown. The bridge blends into two
    /// whisker pads below the nose. Both ears still use the moving pivots
    /// on the quadruped, and the eyes follow the new surface at each lid.
    static func tabbySkull(_ mesh: inout Skin, page: Int) {
        guard page + 2 < mesh.textile.swatches.count else { return }
        mesh.remove([.head])
        let sections: [(Float, Float, Float, Float)] = [
            // Height, nape, bridge, half width.
            (-0.064, 0.085, 0.086, 0.0003),
            (-0.060, 0.041, 0.122, 0.037),
            (-0.050, 0.000, 0.149, 0.067),
            (-0.035, -0.034, 0.164, 0.090),
            (-0.016, -0.051, 0.177, 0.104),
            (0.002, -0.059, 0.186, 0.111),
            (0.015, -0.063, 0.188, 0.114),
            (0.038, -0.065, 0.179, 0.113),
            (0.055, -0.062, 0.177, 0.107),
            (0.072, -0.055, 0.174, 0.102),
            (0.089, -0.042, 0.161, 0.095),
            (0.109, -0.018, 0.141, 0.079),
            (0.125, 0.009, 0.115, 0.055),
            (0.134, 0.033, 0.088, 0.029),
            (0.137, 0.058, 0.059, 0.0003),
        ]
        let rear = sections.map { ($0.0, $0.1) }
        let front = sections.map { ($0.0, $0.2) }
        let widths = sections.map { ($0.0, $0.3) }
        let start = mesh.vertices.count, first = mesh.indices.count
        let coat = Paint(page, 0.5, 0.36).finished(.photograph)
        AerialRig.surface(&mesh, .head, coat, rows: 62, sides: 72) { t, u in
            let y = 0.0365 - 0.1005 * cos(t * .pi)
            let a = AerialRig.profile(rear, y), b = AerialRig.profile(front, y)
            let c = cos(2 * .pi * u)
            let z = sin(2 * .pi * u) * AerialRig.profile(widths, y)
            let cheeks = UV((abs(z) - 0.030) / 0.023, (y + 0.004) / 0.020)
            let sockets = UV((abs(z) - 0.050) / 0.025, (y - 0.055) / 0.016)
            let pads = 0.007 * exp(-simd_length_squared(cheeks))
            let recess = 0.004 * exp(-simd_length_squared(sockets))
            let x = mixf(a, b, 0.5 * (c + 1)) + (pads - recess) * max(0, c)
            return V(x, y, z)
        }
        AnimalCoat.grow(&mesh, actor: .tabby, bones: [.head], from: first, photographicOnly: false,
                        density: 14700, lengthScale: 0.82)
        fur(&mesh, actor: .tabby, page: page, from: start)
    }

    /// Replaces both old head projections, including any original eye
    /// pigment. Profile is mirrored around the head; the frontal study is
    /// selected by the renderer only over forward-facing facial surfaces.
    static func fur(_ mesh: inout Skin, actor: DesktopActor, page: Int, from first: Int = 0, bone: Bone = .head) {
        guard page + 2 < mesh.textile.swatches.count else { return }
        let s = study(actor), front = mesh[page], profile = mesh[page + 1]
        let eyeV = (s.left.y + s.right.y) * 0.5
        let yScale = (s.frontNose.y - eyeV) / max(0.02, s.eyeY - s.noseY)
        let zScale = (s.right.x - s.left.x) / (2 * s.eyeZ)
        for i in first..<mesh.vertices.count where Int(mesh.vertices[i].point.w) == bone.rawValue {
            let p = mesh.vertices[i].point
            let frontUV = UV(s.frontNose.x - p.z * zScale, eyeV + (s.eyeY - p.y) * yScale)
            let u: Float
            if p.x >= s.eyeX {
                u = s.profile.x + (p.x - s.eyeX) * (s.profileNose.x - s.profile.x) / max(0.02, s.noseX - s.eyeX)
            } else {
                u = s.profile.x + (p.x - s.eyeX) * 2.1
            }
            let profileY = s.profile.y + (s.eyeY - p.y) * (s.profileNose.y - s.profile.y) / max(0.02, s.eyeY - s.noseY)
            // Wrap a clean patch of neck fur around the back of the head.
            // Projecting only x onto a side view produces a single column
            // smeared across the entire nape in the rear view.
            let behind = 1 - ease((p.x + 0.043) / 0.13)
            // Keep the nape inside two-dimensional fur, clear of the
            // exposure background and its row-wise silhouette extension.
            let base: Float = actor == .siamese ? 0.32 : 0.30
            let backUV = UV(base + abs(p.z) * 1.72, 0.638 - 1.98 * p.y)
            let flank = UV(min(0.98, max(0.17, u)), max(0.18, min(0.96, profileY)))
            let sideUV = mix2(flank, backUV, behind)
            let a = profile.tex(sideUV), b = front.tex(simd_clamp(frontUV, UV(0.10, 0.12), UV(0.93, 0.96)))
            // The eye-free study can extend over the brow as well as the
            // muzzle; the broad photographic blend keeps its frontal fur
            // direction rather than stretching the profile across the face.
            mesh.vertices[i].uv = V4(a.x, a.y, b.x, b.y)
            mesh.vertices[i].normal.w = 1
        }
    }

    /// A low corneal almond. It is only 0.0015 body lengths proud of its
    /// socket, rather than an exposed spherical eyeball with an iris decal.
    static func eye(_ mesh: inout Skin, actor: DesktopActor, page: Int, side: Float,
                    bone: Bone = .head, at: V = .zero, axes: Rotation = eye3, radii: UV = UV(0.020, 0.012)) {
        guard page + 2 < mesh.textile.swatches.count else { return }
        let s = study(actor), centre = side > 0 ? s.left : s.right
        let rows = 10, columns = 24, first = UInt32(mesh.vertices.count)
        var triangles = [(V, V, V)]()
        if bone == .head {
            for i in stride(from: 0, to: mesh.indices.count, by: 3) {
                let a = mesh.vertices[Int(mesh.indices[i])].point, b = mesh.vertices[Int(mesh.indices[i + 1])].point
                let c = mesh.vertices[Int(mesh.indices[i + 2])].point
                if Int(a.w) == Bone.head.rawValue, Int(b.w) == Bone.head.rawValue, Int(c.w) == Bone.head.rawValue {
                    let la = axes.transpose * (V(a.x, a.y, a.z) - at), lb = axes.transpose * (V(b.x, b.y, b.z) - at)
                    let lc = axes.transpose * (V(c.x, c.y, c.z) - at)
                    let lo = simd_min(la, simd_min(lb, lc)), hi = simd_max(la, simd_max(lb, lc))
                    if hi.x < -radii.x * 1.3 || lo.x > radii.x * 1.3 || hi.y < -radii.y * 1.3 || lo.y > radii.y * 1.3 { continue }
                    triangles.append((V(a.x, a.y, a.z), V(b.x, b.y, b.z), V(c.x, c.y, c.z)))
                }
            }
        }
        let out = axes.columns.2
        var fallback = at
        func seated(_ target: V) -> V {
            guard !triangles.isEmpty else { return target }
            let start = target - out * 0.12
            var distance: Float = -1
            for (a, b, c) in triangles {
                let e = b - a, f = c - a, cross = simd_cross(out, f), determinant = simd_dot(e, cross)
                if abs(determinant) < 0.0000001 { continue }
                let inverse = 1 / determinant, offset = start - a
                let u = simd_dot(offset, cross) * inverse
                if u < 0 || u > 1 { continue }
                let q = simd_cross(offset, e), v = simd_dot(out, q) * inverse
                if v < 0 || u + v > 1 { continue }
                let t = simd_dot(f, q) * inverse
                if t > 0, t < 0.24 { distance = max(distance, t) }
            }
            return distance > 0 ? start + out * (distance + 0.001) : fallback
        }
        if bone == .head {
            fallback = seated(at)
            sockets.put(actor.rawValue + (side > 0 ? "/L" : "/R"), fallback)
        }
        var points = [(p: V, n: V, uv: UV?)]()
        for j in 0...rows { for i in 0...columns {
            let u = Float(i) / Float(columns), v = Float(j) / Float(rows)
            let x = 2 * u - 1, arc = pow(max(0, sin(u * .pi)), 0.72), y = (2 * v - 1) * arc
            let p = V(x * radii.x, y * radii.y, 0.0015 * (1 - x * x) * (1 - y * y))
            let position = bone == .head ? seated(at + axes * V(p.x, p.y, 0)) + out * p.z : at + axes * p
            points.append((position, axes * simd_normalize(V(x * 0.34, y * 0.42, 1)),
                           centre + UV(-side * x * 0.065, -y * 0.040)))
        } }
        mesh.add(bone, Paint(page + 2, centre.x, centre.y, gloss: 0.38), points: points, triangles: [])
        // The limbus and the upper lid give a small shadow even when
        // the entire eye occupies only a few display pixels.
        for j in 0...rows { for i in 0...columns {
            let y = Float(j) / Float(rows)
            let edge = min(Float(min(i, columns - i)) / 3, min(y, 1 - y) * 6)
            let shade = mixf(0.33, 1, ease(edge)) * (1 - 0.20 * y * y)
            mesh.vertices[Int(first) + j * (columns + 1) + i].normal.w = shade
        } }
        for j in 0..<rows { for i in 0..<columns {
            let a = first + UInt32(j * (columns + 1) + i), b = a + 1, c = a + UInt32(columns + 1)
            mesh.indices += [a, b, c, b, c + 1, c]
        } }
    }

    static func pupil(_ mesh: inout Skin, _ bone: Bone, paint: Paint, at: V = .zero, axes: Rotation = eye3,
                      radii: UV = UV(0.0043, 0.0095)) {
        var glass = paint.finished(.plain)
        glass.gloss = 0.34
        mesh.ball(bone, glass, at: at + axes * V(0, 0, 0.0024), radii: V(radii.x, radii.y, 0.00056), rot: axes,
                  rings: 12, sides: 18)
    }

    static func lid(_ mesh: inout Skin, actor: DesktopActor, page: Int, bone: Bone, side: Float,
                    radii: UV = UV(0.020, 0.012)) {
        guard page < mesh.textile.swatches.count else { return }
        let s = study(actor), eye = side > 0 ? s.left : s.right
        let rows = 8, columns = 18
        var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
        for j in 0...rows { for i in 0...columns {
            let u = Float(i) / Float(columns), v = Float(j) / Float(rows), x = 2 * u - 1
            points.append((V(x * radii.x * 1.08, -2 * radii.y * v, 0.0042 - x * x * 0.012),
                           front3, eye + UV(-side * x * 0.066, -0.065 + 0.035 * v)))
            if j < rows, i < columns {
                let a = UInt32(j * (columns + 1) + i), b = a + 1, c = a + UInt32(columns + 1)
                triangles += [a, b, c, b, c + 1, c]
            }
        } }
        mesh.add(bone, Paint(page, eye.x, eye.y - 0.07), points: points, triangles: triangles)
    }

    static func poseLid(_ sk: inout Skeleton, _ bone: Bone, at: V, axes: Rotation, amount: Float, height: Float = 0.012,
                        lower: Bool = false, scale: Float = 1) {
        let sign: Float = lower ? -1 : 1
        sk.attach(bone, to: .head, at: at + axes * V(0, sign * height, 0), rot: axes * (lower ? rz(.pi) : eye3),
                  scale: V(1, max(0.001, sat(amount)), 1) * scale)
    }

    /// The cats share a continuous instep and toe fan, with their original
    /// sole plane and articulated attachment. The page supplies real fur.
    static func paws(_ mesh: inout Skin, actor: DesktopActor, page: Int) {
        AnimalPaws.build(&mesh, actor: actor, paint: QuadrupedFinish.paw(page))
    }
}
