import Foundation
import LoopCore
import simd

extension FelinePortrait {
    /// The soft outer ridge turns all the way into the hollow. The two
    /// skins share the exact same edge, even at the tip and on a flick.
    /// `hollow`, when given, is a page laid out as the front study, graded,
    /// to read the inside of the ear from.
    static func pinna(_ mesh: inout Skin, actor: DesktopActor, page: Int, side: Float, hollow: Int? = nil) -> Bool {
        guard page + 2 < mesh.textile.swatches.count else { return false }
        let bone: Bone = side > 0 ? .earL : .earR
        let height, breadth, spread, tilt, depth, bottom, incline: Float
        switch actor {
        case .siamese:
            (height, breadth, spread, tilt, depth, bottom, incline) = (0.146, 0.053, 0.331, 0.34, 0.025, -0.007, 0.49)
        case .tabby:
            (height, breadth, spread, tilt, depth, bottom, incline) = (0.19, 0.082, 0.2, 0.1, 0.032, -0.012, 0.47)
        case .tuxedo:
            (height, breadth, spread, tilt, depth, bottom, incline) = (0.127, 0.050, 0.25, 0.33, 0.022, -0.017, 0.48)
        case .fox:
            (height, breadth, spread, tilt, depth, bottom, incline) = (0.154, 0.055, 0.26, 0.29, 0.033, -0.007, 0.63)
        default: return false
        }
        let rest = rz(0.068 * side) * rx(side * spread) * ry(-0.23 * side)
        let up = simd_normalize(V(-0.084, 1, side * tilt))
        let across = simd_normalize(simd_cross(V(1, 0, side * incline), up)) * side
        let ahead = simd_normalize(simd_cross(up, across)) * side
        let rows = 30, columns = 24
        let fox = actor == .fox
        let pivot = V(fox ? -0.002 : 0.008, bottom, -side * 0.004)
        let outline: [(Float, Float)] = [
            (0, 0.69), (0.17, 0.98), (0.32, 0.999), (0.55, 0.82), (0.76, 0.55),
            (0.91, 0.29), (0.973, 0.155), (1, 0.003),
        ]
        func shape(_ t: Float, _ angle: Float) -> V {
            let radius = AerialRig.profile(outline, t)
            let s = sin(angle)
            let cup = depth * (1 - 0.34 * t) * radius * (s * s - 0.60)
            let lip = (0.009 + 0.004 * (1 - t)) * cos(angle) * radius
            let apex = 0.014 * t * t - 0.005 * sin(.pi * t)
            let shell = pivot + up * (height * t) + across * (s * breadth * radius) + ahead * (cup + lip + apex)
            return rest.transpose * shell
        }
        for inside in [true, false] {
            // The inner hairs come from the front study, the outward
            // fur and dark tips from the ear seen in profile.
            let light: Float = actor == .tabby ? 1 : (inside ? 0.99 : 0.94)
            let textile = Paint(inside ? hollow ?? page : page + 1, 0.5, 0.3, light: light).finished(.photograph)
            var points = [(p: V, n: V, uv: UV?)]()
            var indices = [UInt32]()
            for j in 0...rows {
                let t = Float(j) / Float(rows)
                let width = AerialRig.profile(outline, t)
                for i in 0...columns {
                    let a = (Float(i) / Float(columns) - 0.5) * Float.pi
                    let angle = inside ? a : .pi - a
                    let p = shape(t, angle)
                    let du = shape(t, angle + 0.008) - shape(t, angle - 0.008)
                    let dv = shape(min(1, t + 0.005), angle) - shape(max(0, t - 0.005), angle)
                    let n = simd_cross(dv, du) * side
                    let uv: UV
                    if inside {
                        let h = 0.40 - 0.342 * t
                        let center: Float = (fox ? 0.263 : 0.276) - 0.080 * t
                        let half: Float = (fox ? 0.102 : 0.092) * width
                        let x = center - half * sin(a)
                        uv = UV(side > 0 ? x : 1 - x, h)
                    } else {
                        let low: UV, high: UV, span: Float
                        switch actor {
                        // The profile has the inside of the tabby's ear, pale;
                        // the back of it is the coat, read off the nape.
                        case .tabby: (low, high, span) = (UV(0.26, 0.40), UV(0.35, 0.19), 0.045)
                        case .siamese: (low, high, span) = (UV(0.320, 0.420), UV(0.472, 0.059), 0.081)
                        case .tuxedo: (low, high, span) = (UV(0.336, 0.380), UV(0.493, 0.052), 0.079)
                        default: (low, high, span) = (UV(0.325, 0.405), UV(0.503, 0.051), 0.104)
                        }
                        let along = mix2(low, high, t)
                        uv = along + UV(-span, 0.018) * (sin(a) * width)
                    }
                    points.append((p, simd_normalize(n), uv))
                    if i < columns && j < rows {
                        let k = UInt32(j * (columns + 1) + i), m = k + UInt32(columns + 1)
                        indices += [k, m, k + 1, k + 1, m, m + 1]
                    }
                }
            }
            mesh.add(bone, textile, points: points, triangles: indices)
        }
        return true
    }
}
