import CoreGraphics
import Foundation
import LoopCore
import simd

/// Original miniature still lifes for the loose desktop props. The colour
/// maps, relief, perforations and lighting are generated in object space;
/// there are no imported pictures, fonts or external resources.
@MainActor enum PlayToyArt {
    private typealias V = SIMD3<Float>
    private typealias P = SIMD2<Float>
    private static let store = PlayToyArtStore()
    nonisolated private static let size = 256

    static func image(_ toy: PlayToy) -> CGImage? {
        guard supports(toy) else { return nil }
        return store.image(toy)
    }

    /// At most one worker drains a bounded set of stills. Asking for the
    /// same prop repeatedly never starts another render or adds queue work.
    static func prepare(_ toy: PlayToy) {
        guard supports(toy) else { return }
        store.prepare(toy)
    }

    nonisolated fileprivate static func supports(_ toy: PlayToy) -> Bool {
        switch toy { case .football, .soccer, .tennis: false; default: true }
    }

    private struct Surface {
        var z: Float
        var edge: Float
        var part: Int = 0
    }

    private struct Material {
        var color: V
        var rough: Float = 0.7
        var metal: Float = 0
        var sparkle: Float = 0
        var clear: Float = 0
    }

    nonisolated private static func rgb(_ hex: Int) -> V {
        V(Float(hex >> 16 & 255), Float(hex >> 8 & 255), Float(hex & 255)) / 255
    }
    nonisolated private static func clamp(_ x: Float) -> Float { max(0, min(1, x)) }
    nonisolated private static func mix(_ a: V, _ b: V, _ t: Float) -> V { a + (b - a) * clamp(t) }
    nonisolated private static func bump(_ x: Float, _ width: Float) -> Float { exp(-pow(x / width, 2)) }
    nonisolated private static func noise(_ x: Float, _ y: Float, _ salt: Int = 0) -> Float {
        let ix = Int(floor(x)), iy = Int(floor(y))
        var h = UInt32(truncatingIfNeeded: ix &* 73_856_093 ^ iy &* 19_349_663 ^ salt &* 83_492_791)
        h ^= h >> 13; h = h &* 1_274_126_177; h ^= h >> 16
        return Float(h & 65_535) / 65_535
    }
    nonisolated private static func rotated(_ p: P, _ a: Float) -> P {
        P(cos(a) * p.x - sin(a) * p.y, sin(a) * p.x + cos(a) * p.y)
    }
    nonisolated private static func nearer(_ a: Surface?, _ b: Surface?) -> Surface? {
        guard let a else { return b }; guard let b else { return a }
        return a.z >= b.z ? a : b
    }

    nonisolated private static func ellipsoid(_ p: P, at centre: P = .zero, radii: V, z: Float = 0, part: Int = 0) -> Surface? {
        let q = (p - centre) / P(radii.x, radii.y), square = simd_length_squared(q)
        let edge = (1 - sqrt(square)) * min(radii.x, radii.y)
        guard edge > -0.008 else { return nil }
        return Surface(z: z + radii.z * sqrt(max(0.000001, 1 - square)), edge: edge, part: part)
    }

    nonisolated private static func tube(_ p: P, from a: P, to b: P, radius: Float, z: Float, part: Int) -> Surface? {
        let d = b - a, t = clamp(simd_dot(p - a, d) / max(0.00001, simd_length_squared(d)))
        let distance = simd_length(p - a - t * d), edge = radius - distance
        guard edge > -0.008 else { return nil }
        return Surface(z: z + sqrt(max(0, radius * radius - distance * distance)), edge: edge, part: part)
    }

    nonisolated private static let gear: [P] = (0..<6).map { step in
        let offsets: [Float] = [-0.50, -0.31, -0.24, 0.24, 0.31, 0.50]
        let radii: [Float] = [0.67, 0.68, 0.88, 0.88, 0.68, 0.67]
        let a = offsets[step] * 2 * .pi / 8
        return P(cos(a), sin(a)) * radii[step]
    }
    nonisolated private static let star: [P] = (0..<3).map { i in
        let a = Float(i - 1) * .pi / 5, r: Float = i == 1 ? 0.90 : 0.43
        return P(cos(a), sin(a)) * r
    }

    /// Fold the point into one repeated tooth/point. Only the real outer
    /// edges are measured, so the sector boundaries never create spurious
    /// radial bevels. This avoids scanning 48 gear edges per lighting probe.
    nonisolated private static func polygonDistance(_ p: P, _ vertices: [P], count: Float, axis: Float = 0) -> Float {
        let period = 2 * Float.pi / count, angle = atan2(p.y, p.x)
        let sector = (round((angle - axis) / period) * period) + axis
        let q = rotated(p, -sector), phi = angle - sector, radius = simd_length(p)
        let ray = radius > 0.00001 ? q / radius : P(1, 0)
        var inside = false, nearest: Float = 10
        var a = vertices[0]
        for i in 1..<vertices.count {
            let b = vertices[i]
            let d = b - a, t = clamp(simd_dot(q - a, d) / max(0.00001, simd_length_squared(d)))
            nearest = min(nearest, simd_length(q - a - d * t))
            if phi >= atan2(a.y, a.x) - 0.00001, phi <= atan2(b.y, b.x) + 0.00001 {
                let denominator = ray.x * d.y - ray.y * d.x
                if abs(denominator) > 0.00001 {
                    let boundary = (a.x * d.y - a.y * d.x) / denominator
                    inside = radius <= boundary
                }
            }
            a = b
        }
        return inside ? nearest : -nearest
    }

    nonisolated private static func relief(_ toy: PlayToy, _ p: P) -> Surface? {
        let x = p.x, y = p.y
        switch toy {
        case .yarn:
            var ball = ellipsoid(p, at: P(-0.035, 0.035), radii: V(0.80, 0.80, 0.76))
            if var s = ball {
                let phase = thread(p, s.z)
                s.z += 0.009 * pow(0.5 + 0.5 * cos(phase), 3)
                ball = s
            }
            if x > 0.35, y < -0.32 {
                // The last end of wool curls away from the winding.
                var tail: Surface?
                func at(_ t: Float) -> P {
                    let s = 1 - t
                    return s * s * P(0.50, -0.48) + 2 * s * t * P(1.02, -0.72) + t * t * P(0.60, -0.86)
                }
                for i in 0..<14 {
                    tail = nearer(tail, tube(p, from: at(Float(i) / 14), to: at(Float(i + 1) / 14), radius: 0.023, z: 0.10, part: 1))
                }
                ball = nearer(ball, tail)
            }
            return ball
        case .acorn:
            var body = ellipsoid(p, at: P(0, -0.075), radii: V(0.55, 0.78, 0.47))
            if var cap = ellipsoid(p, at: P(-0.005, 0.46), radii: V(0.65, 0.27, 0.49), z: 0.035, part: 1) {
                let row = floor((y - 0.22) / 0.095)
                let u = x / 0.11 + row * 0.5, v = (y - 0.22) / 0.095
                cap.z += 0.006 * sin((u - floor(u)) * .pi) * sin((v - floor(v)) * .pi)
                body = nearer(body, cap)
            }
            return nearer(body, tube(p, from: P(0.00, 0.66), to: P(0.105, 0.865), radius: 0.034, z: 0.10, part: 2))
        case .bell:
            var body = ellipsoid(p, at: P(0, -0.065), radii: V(0.78, 0.77, 0.74))
            let d = simd_length(p - P(-0.015, 0.735)) - 0.126
            if abs(d) < 0.04 {
                let ring = Surface(z: 0.07 + sqrt(max(0, 0.034 * 0.034 - d * d)), edge: 0.034 - abs(d), part: 1)
                body = nearer(body, ring)
            }
            if var s = body, s.part == 0 {
                // Recessed equatorial rolled seam, cut slot and dark holes.
                s.z += 0.006 * bump(y + 0.06, 0.016)
                let slit = abs(y + 0.31 + 0.055 * x * x)
                if slit < 0.020, abs(x) < 0.67 { s.z -= 0.025 }
                body = s
            }
            return body
        case .feather:
            let q = rotated(p, 0.49), u = q.x, v = q.y
            var vane: Surface?
            if v > -0.73, v < 0.86 {
                let t = (v + 0.73) / 1.59
                let centre = 0.055 * sin(t * .pi), r = 0.40 * pow(max(0, sin(t * .pi)), 0.78)
                let span = u < centre ? r : r * 0.72
                let fray = 0.005 * sin(v * 197) + 0.003 * sin(v * 371 + 2)
                let edge = span - abs(u - centre) + fray
                if edge > -0.008 {
                    let convex = 0.055 * max(0, 1 - pow((u - centre) / max(0.01, span), 2))
                    vane = Surface(z: convex + 0.045 * v * v + 0.0012 * cos((v - 0.36 * abs(u)) * 190),
                                   edge: min(edge, min(v + 0.73, 0.86 - v)), part: 0)
                }
            }
            let shaft = tube(q, from: P(-0.006, -0.90), to: P(0.012, 0.77), radius: 0.011 + 0.007 * clamp((0.8 - v) / 1.7), z: 0.065, part: 1)
            return nearer(vane, shaft)
        case .snow:
            let a = atan2(y, x), outer = pow(clamp(simd_length(p) / 0.84), 4)
            let r = 0.84 + (0.009 * sin(11 * a) + 0.005 * cos(23 * a)) * outer
            guard var s = ellipsoid(p, radii: V(r, r * 0.98, r * 0.94)) else { return nil }
            s.z += 0.005 * (noise(x * 110, y * 110, 3) - 0.5)
            return s
        case .gear, .star:
            let outside = toy == .gear ? polygonDistance(p, gear, count: 8)
                                       : polygonDistance(p, star, count: 5, axis: .pi / 2)
            let hole: Float = toy == .gear ? 0.245 : 0.105
            let inside = simd_length(p) - hole
            let edge = min(outside, inside)
            guard edge > -0.008 else { return nil }
            let bevel: Float = toy == .gear ? 0.055 : 0.065
            let rise = sin(clamp(edge / bevel) * .pi / 2)
            let z: Float = 0.085 + 0.14 * rise + (toy == .star ? 0.025 * (1 - clamp(simd_length(p))) : 0)
            return Surface(z: z, edge: edge, part: inside < bevel ? 1 : 0)
        case .seed:
            let q = rotated(p, 0.24), v = q.y / 0.87
            guard abs(v) < 1.01 else { return nil }
            let half = 0.49 * pow(max(0, 1 - v * v), 0.72)
            let edge = min(half - abs(q.x), (1 - abs(v)) * 0.87)
            guard edge > -0.008 else { return nil }
            let z = 0.27 * sqrt(max(0, 1 - pow(q.x / max(0.001, half), 2))) * pow(max(0, 1 - v * v), 0.7)
            return Surface(z: z + 0.004 * cos(q.x * 150 + q.y * 5) * pow(max(0, 1 - v * v), 2), edge: edge)
        case .berry:
            let centred = p - P(0, -0.035), a = atan2(centred.y, centred.x)
            let r = 0.81 + 0.008 * sin(a * 5 + 1) * pow(clamp(simd_length(centred) / 0.81), 4)
            var berry = ellipsoid(p, at: P(0, -0.035), radii: V(r, r * 1.01, r * 0.96))
            if var b = berry {
                b.z -= 0.07 * bump(x, 0.19) * bump(y - 0.68, 0.13)
                berry = b
            }
            if y > 0.55 {
                for i in 0..<5 {
                    let a = Float(i) * 2 * .pi / 5 + 0.1
                    let centre = P(cos(a) * 0.135, 0.69 + sin(a) * 0.065)
                    let q = rotated(p - centre, -a)
                    berry = nearer(berry, ellipsoid(q, radii: V(0.155, 0.055, 0.035), z: 0.35, part: 1))
                }
                berry = nearer(berry, tube(p, from: P(0.0, 0.70), to: P(0.035, 0.875), radius: 0.023, z: 0.38, part: 2))
            }
            return berry
        case .bead:
            guard var s = ellipsoid(p, radii: V(0.825, 0.825, 0.79)) else { return nil }
            let q = (p - P(-0.105, 0.14)) / P(0.14, 0.18)
            let bore = (simd_length(q) - 1) * 0.14
            guard bore > -0.008 else { return nil }
            s.edge = min(s.edge, bore)
            let rim = clamp(bore / 0.048)
            s.z -= 0.22 * (1 - sin(rim * .pi / 2))
            s.part = bore < 0.05 ? 1 : 0
            return s
        case .football, .soccer, .tennis: return nil
        }
    }

    nonisolated private static func thread(_ p: P, _ z: Float) -> Float {
        if p.y > 0.15, p.x < 0.35 { return (p.x * 0.94 + p.y * 0.34 + z * 0.21) * 112 }
        if p.x > -0.20, p.y < 0.40 { return (p.x * 0.36 - p.y * 0.93 + z * 0.32) * 112 }
        return (-p.x * 0.52 + p.y * 0.86 + z * 0.23) * 112
    }

    nonisolated private static func material(_ toy: PlayToy, _ p: P, _ s: Surface) -> Material {
        let x = p.x, y = p.y, n = noise(x * 310, y * 310, 19)
        var m = Material(color: rgb(0xFFFFFF))
        switch toy {
        case .yarn:
            let phase = thread(p, s.z), crest = 0.5 + 0.5 * cos(phase)
            m.color = mix(rgb(0xA82F53), rgb(0xE6A3A2), 0.26 + 0.74 * pow(crest, 0.45))
            m.color *= 0.94 + 0.07 * n + 0.025 * sin(phase * 5 + x * 500)
            m.rough = 0.94
        case .acorn:
            if s.part == 0 {
                let streak = sin(x * 170 + 1.3 * sin(y * 4))
                m.color = mix(rgb(0xA25A20), rgb(0xD5A05A), 0.57 + 0.045 * streak + 0.08 * n)
                m.color *= 1 - 0.07 * bump(x - 0.18 * sin(y * 1.7), 0.008)
                m.rough = 0.54
            } else {
                let row = floor((y - 0.22) / 0.095)
                let column = x / 0.11 + row * 0.5, level = (y - 0.22) / 0.095
                let u = column - floor(column), v = level - floor(level)
                let border = bump(v - 0.12 - 0.24 * pow(u - 0.5, 2), 0.075)
                m.color = mix(rgb(0x614126), rgb(0xA7895D), 0.53 + 0.20 * n)
                m.color *= 1 - min(0.28, border * 0.19)
                m.rough = 0.88
                if s.part == 2 { m.color *= 0.78 }
            }
        case .bell:
            m.color = rgb(0xD2A34B) * (0.98 + 0.025 * n)
            m.metal = 0.88; m.rough = 0.25
            if s.part == 0 {
                let slot = abs(y + 0.31 + 0.055 * x * x)
                let left = simd_length(p - P(-0.40, -0.32)), right = simd_length(p - P(0.40, -0.32))
                let hole = min(left, right)
                if (slot < 0.018 && abs(x) < 0.67) || hole < 0.073 {
                    m.color = rgb(0x37291C); m.metal = 0.18; m.rough = 0.9
                } else if slot < 0.033 || (hole < 0.092 && hole > 0.073) {
                    m.color = rgb(0xE4BD72); m.rough = 0.2
                }
                if n < 0.022 { m.color *= 0.81 }
            }
        case .feather:
            let q = rotated(p, 0.49)
            if s.part == 1 {
                m.color = mix(rgb(0xD4D1AB), rgb(0xFFF1D4), 0.75); m.rough = 0.43
            } else {
                let barbs = 0.5 + 0.5 * cos((q.y - 0.36 * abs(q.x)) * 190)
                let edge = clamp(abs(q.x) / 0.34)
                m.color = mix(rgb(0x4BB8C5), rgb(0x206C96), 0.35 * edge + 0.18 * (1 - q.y))
                m.color *= 0.90 + 0.17 * barbs + 0.025 * n
                m.rough = 0.68
            }
        case .snow:
            m.color = mix(rgb(0xD7E8F2), rgb(0xFFFFFF), 0.74 + (n - 0.5) * 0.26)
            m.rough = 0.98; m.sparkle = n > 0.984 ? 0.23 : 0
        case .gear:
            let r = simd_length(p), ring = sin(r * 320 + 0.7 * sin(atan2(y, x) * 2))
            m.color = rgb(0x91AFB8) * (0.96 + 0.025 * ring + 0.025 * n)
            m.metal = 0.96; m.rough = 0.35
            if r > 0.36, r < 0.375 { m.color *= 0.78 }
            if s.part == 1 { m.color *= 0.86 }
        case .star:
            m.color = rgb(0xE1AD42) * (0.985 + (n - 0.5) * 0.025)
            m.metal = 0.86; m.rough = 0.29
            let scratches = noise(x * 70, y * 950, 9)
            if scratches > 0.996 { m.color *= 0.87 }
        case .seed:
            let q = rotated(p, 0.24)
            let seam = bump(q.x + 0.013 * sin(q.y * 5), 0.010)
            let veins = 0.5 + 0.5 * cos(q.x * 150 + 1.5 * sin(q.y * 3))
            m.color = mix(rgb(0xC1903F), rgb(0xE9D79B), 0.74 + 0.09 * veins + 0.05 * n)
            m.color *= 1 - 0.20 * seam - 0.12 * bump(s.edge, 0.024)
            m.rough = 0.76
        case .berry:
            if s.part == 0 {
                m.color = mix(rgb(0x9C1330), rgb(0xCC3950), 0.60 + 0.16 * n)
                if n < 0.025 { m.color *= 0.85 }
                m.rough = 0.31
                m.clear = 0.35
            } else {
                m.color = mix(rgb(0x1F482C), rgb(0x548342), 0.45 + 0.25 * n)
                m.rough = 0.82
            }
        case .bead:
            let longitude = atan2(x, max(0.02, s.z)), latitude = asin(max(-0.99, min(0.99, y / 0.825)))
            let swirl = bump(sin(longitude * 3.1 + latitude * 1.7 + 0.9), 0.15)
            m.color = mix(rgb(0xCF562B), rgb(0xF2E0AD), swirl * 0.91)
            m.rough = 0.13
            m.clear = 1
            if s.part == 1 { m.color *= 0.62 }
        case .football, .soccer, .tennis: break
        }
        return m
    }

    nonisolated private static func lit(_ material: Material, _ normal: V) -> V {
        let key = simd_normalize(V(-0.43, 0.64, 0.72)), fill = simd_normalize(V(0.8, 0.18, 0.5))
        let diffuse = 0.29 + 0.67 * max(0, simd_dot(normal, key)) + 0.11 * max(0, simd_dot(normal, fill))
        let base = material.color * material.color
        let half = simd_normalize(key + V(0, 0, 1)), rough = material.rough
        let specular = pow(max(0, simd_dot(normal, half)), 18 + 125 * (1 - rough)) * (0.025 + 0.18 * (1 - rough))
        let edge = pow(1 - max(0, normal.z), 4)
        let reflection = 2 * normal.z * normal - V(0, 0, 1)
        let window = bump(reflection.y - 0.33, 0.14) * (0.46 + 0.54 * clamp(0.5 - reflection.x))
        let band = 0.17 + 0.77 * clamp((reflection.y + 0.75) * 0.65) + 0.38 * window
        let metal = base * band * (0.80 + 0.30 * max(0, simd_dot(normal, key)))
        var radiance = base * diffuse * (1 - material.metal) + metal * material.metal
        radiance += V(1, 0.965, 0.91) * (specular + window * material.metal * 0.18)
        radiance += V(0.74, 0.86, 1) * edge * (0.012 + material.metal * 0.09)
        let glass = window * 0.12 + 0.10 * bump(reflection.x + 0.48, 0.13) * bump(reflection.y - 0.61, 0.22)
        radiance += V(0.90, 0.96, 1) * material.clear * (glass + edge * 0.025)
        radiance += V(repeating: material.sparkle * max(0, normal.y + normal.z - 0.9))
        let light = simd_max(radiance, .zero)
        let result = V(sqrt(light.x), sqrt(light.y), sqrt(light.z))
        return simd_min(result, V(repeating: 1))
    }

    nonisolated fileprivate static func render(_ toy: PlayToy) -> CGImage? {
        let n = size, pixel = Float(2) / Float(n), epsilon: Float = 0.0028
        var bytes = [UInt8](repeating: 0, count: n * n * 4)
        for row in 0..<n { for column in 0..<n {
            let p = P((Float(column) + 0.5) * pixel - 1, 1 - (Float(row) + 0.5) * pixel)
            guard let s = relief(toy, p), s.edge > -pixel * 0.5 else { continue }
            let alpha = clamp(s.edge / pixel + 0.5)
            guard alpha > 0 else { continue }
            let dx = relief(toy, p + P(epsilon, 0))?.z ?? s.z
            let dy = relief(toy, p + P(0, epsilon))?.z ?? s.z
            let normal = simd_normalize(V((s.z - dx) / epsilon, (s.z - dy) / epsilon, 1))
            let color = lit(material(toy, p, s), normal)
            let i = (row * n + column) * 4
            bytes[i] = UInt8(clamp(color.x * alpha) * 255)
            bytes[i + 1] = UInt8(clamp(color.y * alpha) * 255)
            bytes[i + 2] = UInt8(clamp(color.z * alpha) * 255)
            bytes[i + 3] = UInt8(alpha * 255)
        } }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

/// Every mutable field is protected by `condition`. The worker publishes
/// directly into this store, so a synchronous inspector waiting for an
/// in-flight image does not depend on a callback to the main actor.
private final class PlayToyArtStore: @unchecked Sendable {
    private let condition = NSCondition()
    private let queue = DispatchQueue(label: "lil-loop.play-toy-art", qos: .utility)
    private var cache: [String: CGImage] = [:]
    private var recent: [String] = []
    private var drawing = Set<String>()
    private var pending: [PlayToy] = []
    private var draining = false
    private let capacity = 10

    func image(_ toy: PlayToy) -> CGImage? {
        let key = toy.rawValue
        condition.lock()
        while drawing.contains(key) { condition.wait() }
        if let image = cache[key] {
            recent.removeAll { $0 == key }; recent.append(key)
            condition.unlock()
            return image
        }
        pending.removeAll { $0 == toy }
        drawing.insert(key)
        condition.unlock()

        let image = PlayToyArt.render(toy)

        condition.lock()
        if let image {
            cache[key] = image
            recent.removeAll { $0 == key }; recent.append(key)
            while recent.count > capacity { cache.removeValue(forKey: recent.removeFirst()) }
        }
        drawing.remove(key)
        condition.broadcast()
        condition.unlock()
        return image
    }

    func prepare(_ toy: PlayToy) {
        let key = toy.rawValue
        condition.lock()
        guard cache[key] == nil, !drawing.contains(key), !pending.contains(toy), pending.count < capacity else {
            condition.unlock(); return
        }
        pending.append(toy)
        let start = !draining
        draining = true
        condition.unlock()
        if start { queue.async { [self] in drain() } }
    }

    private func drain() {
        while true {
            condition.lock()
            guard !pending.isEmpty else {
                draining = false
                condition.unlock()
                return
            }
            let toy = pending.removeFirst()
            condition.unlock()
            _ = image(toy)
        }
    }
}
