import Foundation
import simd

/// Original helmet tooling, independent of any manufacturer's shell or decal.
/// Every inset, painted band and fastener uses this same moulded surface.
struct FootballHelmetShape: Sendable {
    static let centre = V(0.006, 0.055, 0)
    static let radii = V(0.094, 0.088, 0.0775)

    struct Vent: Sendable {
        let at, size: UV
        let lean: Float
        func distance(_ theta: Float, _ phi: Float) -> Float {
            let q = UV(theta - at.x, phi - at.y)
            let c = cos(lean), s = sin(lean)
            return simd_length(UV(c * q.x + s * q.y, -s * q.x + c * q.y) / size)
        }
        func coordinate(_ u: Float, _ radius: Float) -> UV {
            let a = u * 2 * Float.pi, p = size * UV(cos(a), sin(a)) * radius
            let c = cos(lean), s = sin(lean)
            return at + UV(c * p.x - s * p.y, s * p.x + c * p.y)
        }
    }

    static let vents: [Vent] = [-Float(1), 1].flatMap { side in
        [Vent(at: UV(side * 0.48, 0.83), size: UV(0.045, 0.18), lean: side * 0.13),
         Vent(at: UV(side * 1.03, 0.53), size: UV(0.052, 0.145), lean: side * -0.36),
         Vent(at: UV(side * 2.47, 0.47), size: UV(0.052, 0.16), lean: side * 0.22)]
    }

    func lower(_ theta: Float) -> Float {
        let a = abs(theta)
        let cheek = mixf(0.28, -0.94, ease((a - 0.34) / 0.72))
        return mixf(cheek, -0.46, ease((a - 1.85) / 1.12))
    }

    func earDistance(_ theta: Float, _ phi: Float) -> Float {
        simd_length(UV((abs(theta) - 1.60) / 0.105, (phi + 0.16) / 0.135))
    }

    func inside(_ theta: Float, _ phi: Float) -> Bool {
        phi >= lower(theta) - 0.0001 && earDistance(theta, phi) > 1
    }

    private func bump(_ x: Float, _ width: Float) -> Float {
        let t = x / width
        return exp(-t * t)
    }

    private func mould(_ theta: Float, _ phi: Float) -> V {
        let d = V(cos(phi) * cos(theta), sin(phi), cos(phi) * sin(theta))
        let rx: Float = d.x >= 0 ? Self.radii.x : 0.088
        let x = (d.x >= 0 ? pow(d.x, 0.94) : -pow(-d.x, 0.88)) * rx
        let side = d.z >= 0 ? pow(d.z, 0.90) : -pow(-d.z, 0.90)
        var p = Self.centre + V(x, Self.radii.y * d.y, Self.radii.z * side * (1 - 0.035 * max(0, d.y)))
        let normal = simd_normalize(d / Self.radii)
        let upper = max(0, d.y)
        let rail = 0.0012 * bump(abs(d.z) - 0.27, 0.07) * pow(upper, 0.8)
        let forehead = 0.0021 * bump(phi - 0.52, 0.065) * bump(theta, 0.63)
        let temple = 0.0011 * bump(abs(theta) - 1.10, 0.28) * bump(phi - 0.15, 0.30)
        var inset: Float = 0
        for vent in Self.vents {
            inset = max(inset, 0.0028 * ease((1 - vent.distance(theta, phi)) / 0.28))
        }
        p += normal * (rail + forehead + temple - inset)
        return p
    }

    func normal(_ theta: Float, _ phi: Float) -> V {
        let step: Float = 0.0008
        let along = mould(theta + step, phi) - mould(theta - step, phi)
        let up = mould(theta, min(.pi / 2, phi + step)) - mould(theta, phi - step)
        let cross = simd_cross(up, along)
        return simd_length_squared(cross) > 1e-18 ? simd_normalize(cross) : up3
    }

    func point(_ theta: Float, _ phi: Float, offset: Float = 0) -> V {
        mould(theta, phi) + normal(theta, phi) * offset
    }

    /// The original team layouts use a profile angle and a side latitude.
    /// Convert those coordinates so every colour follows the new tooling.
    func profileCoordinate(_ a: Float, _ b: Float) -> UV {
        let d = V(cos(b) * cos(a), cos(b) * sin(a), sin(b))
        return UV(atan2(d.z, d.x), asin(min(1, max(-1, d.y))))
    }

    func patch(_ mesh: inout Skin, _ paint: Paint, rows: Int, columns: Int,
               offset: Float = 0, inward: Bool = false, clipped: Bool = false,
               coordinate: (Float, Float) -> UV) {
        var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32](), coords = [UV]()
        let stride = columns + 1
        for j in 0...rows { for i in 0...columns {
            let q = coordinate(Float(j) / Float(rows), Float(i) / Float(columns))
            coords.append(q)
            let n = normal(q.x, q.y)
            points.append((mould(q.x, q.y) + n * offset, inward ? -n : n, nil))
        } }
        for j in 0..<rows { for i in 0..<columns {
            let a = j * stride + i, b = a + stride
            for face in [[a, a + 1, b], [a + 1, b + 1, b]] {
                let sine = face.reduce(Float(0)) { $0 + sin(coords[$1].x) }
                let cosine = face.reduce(Float(0)) { $0 + cos(coords[$1].x) }
                let phi = face.reduce(Float(0)) { $0 + coords[$1].y } / 3
                if clipped && !inside(atan2(sine, cosine), phi) { continue }
                triangles += face.map(UInt32.init)
            }
        } }
        mesh.add(.head, paint, points: points, triangles: triangles)
    }

    func shell(_ mesh: inout Skin, _ paint: Paint, inner: Bool = false) {
        patch(&mesh, paint, rows: inner ? 36 : 64, columns: inner ? 112 : 160,
              offset: inner ? -0.0035 : 0, inward: inner, clipped: true) { v, u in
            let theta = (u - 0.5) * 2 * Float.pi
            return UV(theta, mixf(lower(theta), .pi / 2, v))
        }
    }

    /// A flat, slightly crowned webbing strip. This is not a round cable.
    static func strap(_ mesh: inout Skin, _ paint: Paint, through path: [V], width: Float) {
        guard path.count >= 2 else { return }
        var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
        for (i, p) in path.enumerated() {
            let tangent = simd_normalize(path[min(path.count - 1, i + 1)] - path[max(0, i - 1)])
            let outward = simd_normalize(V(0.45, -0.1, p.z < 0 ? -1 : 1))
            let across = simd_normalize(simd_cross(tangent, outward))
            let normal = simd_normalize(simd_cross(across, tangent))
            for j in 0...2 {
                let t = Float(j) - 1
                points.append((p + across * t * width / 2 + normal * (0.00035 * (1 - t * t)), normal, nil))
            }
            if i + 1 < path.count {for j in 0..<2 {
                let a = UInt32(i * 3 + j), b = a + 3
                triangles += [a, a + 1, b, a + 1, b + 1, b]
            }}
        }
        mesh.add(.head, paint, points: points, triangles: triangles)
    }
}
