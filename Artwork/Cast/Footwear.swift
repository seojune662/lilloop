import Foundation
import simd

/// One last per activity. The sole, welt, toe protection and laces are
/// sampled on the same sections, so seams stay attached as the boot rolls.
struct Footwear {
    enum Style { case cleat, slipper, work }
    let style: Style
    let heel, toe, floor, thickness, width, height: Float

    init(_ style: Style) {
        self.style = style
        switch style {
        case .cleat:
            (heel, toe, floor, thickness, width, height) = (-0.037, 0.112, -0.055, 0.009, 0.034, 0.063)
        case .slipper:
            (heel, toe, floor, thickness, width, height) = (-0.03, 0.099, -0.068, 0.008, 0.026, 0.066)
        case .work:
            (heel, toe, floor, thickness, width, height) = (-0.043, 0.111, -0.083, 0.016, 0.041, 0.087)
        }
    }

    private func station(_ v: Float) -> V {
        let x = mixf(heel, toe, v)
        let w = AerialRig.profile(
            [
                (0, 0.0001), (0.05, 0.68), (0.18, 0.90), (0.43, 0.84), (0.69, 1), (0.85, 0.92),
                (0.96, 0.60), (1, 0.0001),
            ], v)
        let h = AerialRig.profile(
            [
                (0, 0.02), (0.09, 0.83), (0.23, 1), (0.35, 0.92), (0.55, 0.56),
                (0.73, 0.42), (0.91, 0.33), (1, 0.035),
            ], v)
        return V(x, height * h, width * w)
    }
    private func base(_ v: Float) -> Float {
        floor + 0.004 * ease((v - 0.73) / 0.27) + 0.0018 * ease((0.08 - v) / 0.08)
    }

    /// Upper half of a flared cross-section, with a flat welt below it.
    func point(_ v: Float, _ a: Float, out: Float = 0) -> V {
        let section = station(v)
        let cosine = cos(a)
        let y = base(v) + thickness * 0.63 + section.y * pow(max(0, cosine), 0.86)
        let n = V(0, cosine, sin(a))
        return V(section.x, y, section.z * sin(a)) + n * out
    }

    func build(_ mesh: inout Skin, _ bone: Bone, upper: Paint, sole: Paint, thread: Paint, trim: Paint) {
        if style != .cleat {
            AerialRig.surface(&mesh, bone, upper, rows: 38, sides: 32, closed: false) { v, u in
                point(v, (u - 0.5) * .pi)
            }
        }
        // A flexible toe and a flattened contact patch. The two narrow
        // rounded sides are the only part projecting beyond the upper.
        AerialRig.surface(&mesh, bone, sole, rows: 44, sides: 22, textured: false) { v, u in
            let a = 2 * Float.pi * u
            let s = station(v)
            let y = base(v) + thickness * (0.5 + 0.5 * copysign(pow(abs(cos(a)), 0.48), cos(a)))
            let z = s.z * 1.055 * copysign(pow(abs(sin(a)), 0.42), sin(a))
            return V(s.x, y, z)
        }
        for side: Float in [-1, 1] {
            mesh.aerialTube(
                bone, trim,
                (0...30).map { i in
                    let v = mixf(0.055, 0.946, Float(i) / 30)
                    return point(v, side * 1.47, out: 0.0007)
                }, radius: style == .work ? 0.00145 : 0.00090)
            let sideSeam = (0...20).map { i -> V in
                let t = Float(i) / 20
                let arc = 0.97 + 0.16 * sin(t * .pi) - 0.09 * t
                return point(mixf(0.12, 0.81, t), side * arc, out: 0.0004)
            }
            mesh.aerialTube(bone, style == .cleat ? trim : sole, sideSeam, radius: 0.00105)
        }
        if style == .work {
            AerialRig.surface(&mesh, bone, thread, rows: 13, sides: 24, closed: false, textured: false) { v, u in
                point(mixf(0.695, 1, v), (u - 0.5) * 2.86, out: 0.0014)
            }
            for i in 0..<6 {
                let v = 0.102 + 0.157 * Float(i)
                let s = station(v)
                mesh.box(bone, sole, at: V(s.x, floor - 0.00155, 0), size: V(0.012, 0.0068, s.z * 1.68))
            }
        } else if style == .cleat {
            for v: Float in [0.125, 0.425, 0.675, 0.848] {
                let s = station(v)
                for side: Float in [-1, 1] {
                    mesh.lathe(
                        bone, sole, at: V(s.x, floor - 0.008, s.z * side * 0.64),
                        profile: [(0, 0.0034), (0.002, 0.004), (0.012, 0.0067)], sides: 9)
                }
            }
        }
        // Cross-lacing follows the instep down from the ankle. Raise the
        // top thread slightly at each crossing and terminate at an eyelet.
        let rows = style == .slipper ? 3 : 5
        let radius: Float = style == .work ? 0.00175 : 0.00125
        for side: Float in [-1, 1] {
            for i in 0..<rows {
                let v = 0.355 + 0.265 * Float(i) / Float(rows)
                let step = 0.265 / Float(rows)
                let path = (0...12).map { j -> V in
                    let q = Float(j) / 12
                    let lift: Float = side > 0 ? 0.0014 * sin(q * .pi) : 0
                    return point(v + q * step, side * 0.58 * (1 - 2 * q), out: 0.0009 + lift)
                }
                mesh.aerialTube(bone, thread, path, radius: radius)
                mesh.ball(bone, trim, at: path[0], radii: V(repeating: radius * 1.52), rings: 5, sides: 8)
            }
        }
    }
}
