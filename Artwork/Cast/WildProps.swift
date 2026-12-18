import CoreGraphics
import Foundation
import LoopCore
import simd

/// Original botanical and wash-kit geometry. The small material page is
/// painted in memory; no image resource or animal anatomy is replaced.
enum WildProps {
    enum Ink: Int, CaseIterable {
        case root, scar, cut, leaf, leafBack, culm, node, inner
        case fiber, acorn, cap, soil, metal, water, shine, leather
    }
    private static let colors = [
        0xD67B32, 0xA85928, 0xF1B866, 0x426A36, 0x748C4E, 0x5F7D45, 0x9BA66A, 0xD5CE9C,
        0xE8D6A2, 0x9B683C, 0x63513A, 0x514333, 0x7C8C8B, 0x54888E, 0xD8E7DD, 0x6C5945,
    ]
    static func page() -> CGImage? {
        paintPage(width: 256, height: 256) { c in
            for ink in Ink.allCases {
                let n = ink.rawValue, x = n % 4 * 64, y = n / 4 * 64, rgb = colors[n]
                let color = tint(rgb)
                let shades = [color * 0.90, color * 1.06, color * 0.97].map {
                    CGColor(srgbRed: CGFloat(min(1, $0.x)), green: CGFloat(min(1, $0.y)), blue: CGFloat(min(1, $0.z)), alpha: 1)
                } as CFArray
                c.saveGState(); c.clip(to: CGRect(x: x, y: y, width: 64, height: 64))
                if let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: shades, locations: [0, 0.45, 1]) {
                    c.drawLinearGradient(gradient, start: CGPoint(x: x, y: y), end: CGPoint(x: x + 64, y: y + 64), options: [])
                }
                for i in 0..<90 {
                    let px = CGFloat((i * 37 + n * 11) % 64 + x), py = CGFloat((i * 53 + n * 7) % 64 + y)
                    c.setStrokeColor(CGColor(gray: i % 3 == 0 ? 0.9 : 0.15, alpha: ink == .metal ? 0.08 : 0.045))
                    c.setLineWidth(0.4)
                    c.move(to: CGPoint(x: px, y: py))
                    let fibrous = [.leaf, .leafBack, .culm, .inner, .fiber].contains(ink)
                    c.addLine(to: CGPoint(x: px + (fibrous ? 1 : 4), y: py + (fibrous ? 9 : 0.3)))
                    c.strokePath()
                }
                c.restoreGState()
            }
        }
    }
    static func paint(_ ink: Ink, _ page: Int, gloss: Float = 0.08) -> Paint {
        let p = uv(ink, 0.5, 0.5)
        return Paint(page, p.x, p.y, gloss: gloss).finished(ink == .metal ? .metal : ink == .water || ink == .shine ? .glass : .plain)
    }
    private static func uv(_ ink: Ink, _ u: Float, _ v: Float) -> UV {
        let n = ink.rawValue
        return UV((Float(n % 4 * 64) + 3 + 58 * u) / 256, (Float(n / 4 * 64) + 3 + 58 * v) / 256)
    }

    private static func surface(_ mesh: inout Skin, _ bone: Bone, _ ink: Ink, _ page: Int,
                                rows: Int, sides: Int, closed: Bool = true, gloss: Float = 0.08,
                                inside: ((Float, Float) -> V)? = nil, _ point: (Float, Float) -> V) {
        let columns = sides + 1
        var grid = [V](), vertices = [(p: V, n: V, uv: UV?)](), indices = [UInt32]()
        for j in 0...rows { for i in 0...sides {
            grid.append(point(Float(j) / Float(rows), Float(closed && i == sides ? 0 : i) / Float(sides)))
        } }
        for j in 0...rows { for i in 0...sides {
            let v = Float(j) / Float(rows), u = Float(i) / Float(sides)
            let l = closed ? (i == 0 ? sides - 1 : i - 1) : max(0, i - 1)
            let r = closed ? (i == sides ? 1 : i + 1) : min(sides, i + 1)
            let across = grid[j * columns + r] - grid[j * columns + l]
            let along = grid[min(rows, j + 1) * columns + i] - grid[max(0, j - 1) * columns + i]
            let p = grid[j * columns + i]
            var n = simd_cross(along, across)
            if let inside, simd_dot(n, p - inside(v, u)) < 0 { n = -n }
            n = simd_length_squared(n) > 1e-18 ? simd_normalize(n) : up3
            vertices.append((p, n, uv(ink, u, v)))
            if j < rows && i < sides {
                let a = UInt32(j * columns + i), b = a + UInt32(columns)
                indices += [a, a + 1, b, a + 1, b + 1, b]
            }
        } }
        mesh.add(bone, paint(ink, page, gloss: gloss), points: vertices, triangles: indices)
    }
    private static func line(_ mesh: inout Skin, _ bone: Bone, _ ink: Ink, _ page: Int, _ points: [V], radius: Float) {
        for i in 1..<points.count {
            mesh.rod(bone, paint(ink, page), from: points[i - 1], to: points[i], radius: radius, end: radius * 0.85, rounded: false, sides: 5)
        }
    }

    /// A thin folded blade has two real sides, a midrib and a pointed tip.
    /// Divided carrot leaflets and lanceolate bamboo leaves share this form.
    private static func leaf(_ mesh: inout Skin, _ bone: Bone, _ page: Int, from start: V, to end: V,
                             width: Float, normal: V, serration: Float = 0, bend: Float = 0.006) {
        let axis = simd_normalize(end - start), across = simd_normalize(simd_cross(axis, normal))
        let face = simd_normalize(simd_cross(across, axis))
        for back in [false, true] {
            let side: Float = back ? -1 : 1
            surface(&mesh, bone, back ? .leafBack : .leaf, page, rows: 16, sides: 6, closed: false,
                    inside: { v, _ in mix3(start, end, v) - face * side }) { v, u in
                let a = u * 2 - 1
                let span = width * pow(max(0, sin(v * .pi)), 0.8) * (1 + serration * sin(v * 17 * .pi))
                let cup = (0.002 * (1 - a * a) + bend) * sin(v * .pi)
                return mix3(start, end, v) + across * (a * span) + face * (cup + side * 0.00022)
            }
        }
        line(&mesh, bone, .leafBack, page, (0...8).map { v in
            let t = Float(v) / 8
            return mix3(start, end, t) + face * ((bend + 0.002) * sin(t * .pi) + 0.0004)
        }, radius: 0.00045)
    }

    static func carrot(_ mesh: inout Skin, bone: Bone, page: Int, section: Int, part: Float, length: Float) {
        let begin = Float(section) * part
        func radius(_ y: Float) -> Float {
            let t = sat(y / length)
            var r = 0.043 * (1 - 0.78 * pow(t, 1.2))
            if y < 0.003 { r *= mixf(0.12, 1, ease((y + 0.008) / 0.011)) }
            if section == 4 { r *= sqrt(sat((length - y) / 0.025)) }
            return max(0.00015, r)
        }
        func at(_ y: Float, _ a: Float, _ out: Float = 0) -> V {
            let global = begin + y, t = global / length
            let r = radius(global) * (1 + 0.025 * cos(5 * a + t * 2)) + out
            return V(0.0026 * sin(t * .pi) + r * cos(a), y, 0.0018 * sin(t * 3 * .pi) + r * 0.96 * sin(a))
        }
        let lower: Float = section == 0 ? -0.008 : 0
        surface(&mesh, bone, .root, page, rows: 18, sides: 32,
                inside: { v, _ in V(0, mixf(lower, part, v), 0) }) { v, u in at(mixf(lower, part, v), u * 2 * .pi) }
        if section < 4 {
            surface(&mesh, bone, .cut, page, rows: 5, sides: 32, inside: { _, _ in V(0, part - 1, 0) }) { v, u in
                let edge = at(part, u * 2 * .pi)
                return mix3(V(edge.x * 0.08, part + 0.00025, edge.z * 0.08), edge + V(0, 0.00015, 0), v)
            }
        }
        for k in 0..<3 {
            let y = part * (0.20 + Float(k) * 0.27), a = Float(section * 3 + k) * 1.7
            let path = (0...8).map { at(y + 0.0008 * sin(Float($0)), a + Float($0) * 0.055, 0.0001) }
            line(&mesh, bone, .scar, page, path, radius: 0.00045)
        }
        if section == 0 {
            for i in 0..<9 {
                let a = Float(i) * 2.39, point = at(0.006 + Float(i % 3) * 0.009, a, -0.001)
                mesh.ball(bone, paint(.soil, page), at: point, radii: V(0.0025, 0.0018, 0.002), rings: 4, sides: 6)
            }
        }
        if section == 4 {
            for i in 0..<3 {
                let a = Float(i) * 2.2, start = at(part * 0.82, a)
                line(&mesh, bone, .scar, page, [start, start + V(0.002 * cos(a), 0.009, 0.002 * sin(a)),
                    V(0, part + 0.010 + Float(i) * 0.002, 0)], radius: 0.00045)
            }
        }
    }
    static func carrotLeaves(_ mesh: inout Skin, bone: Bone, page: Int) {
        for stem in 0..<5 {
            let a = Float(stem) * 2.4, spread: Float = stem % 2 == 0 ? 0.048 : 0.066
            let tip = V(spread * cos(a), -0.115 - Float(stem % 3) * 0.009, spread * sin(a))
            let normal = simd_normalize(V(0.5 * cos(a), 0.2, 0.75 + 0.3 * sin(a)))
            line(&mesh, bone, .culm, page, [.zero, tip * 0.55 + V(0, 0, 0.006), tip], radius: 0.0016)
            let across = simd_normalize(simd_cross(simd_normalize(tip), normal))
            for pair in 0..<6 {
                let v = 0.20 + Float(pair) * 0.125, root = tip * v
                for side: Float in [-1, 1] {
                    let span = 0.024 * sin(v * .pi) + 0.005
                    let end = root + across * (side * span) + tip * 0.12 + normal * 0.004
                    leaf(&mesh, bone, page, from: root, to: end, width: 0.0055 * sin(v * .pi), normal: normal,
                         serration: 0.18, bend: 0.002)
                }
            }
        }
    }

    static func bamboo(_ mesh: inout Skin, bone: Bone, page: Int) {
        surface(&mesh, bone, .culm, page, rows: 42, sides: 32, gloss: 0.14,
                inside: { v, _ in V(0, mixf(-0.18, 0.20, v), 0) }) { v, u in
            let y = mixf(-0.18, 0.20, v), a = u * 2 * Float.pi
            let r = mixf(0.024, 0.021, v) + 0.0004 * cos(a * 17)
            return V(0.002 * sin(v * .pi) + r * cos(a), y, r * sin(a))
        }
        for y: Float in [-0.15, -0.05, 0.05, 0.15] {
            let r = mixf(0.024, 0.021, (y + 0.18) / 0.38)
            mesh.lathe(bone, paint(.node, page), at: V(0, y, 0),
                profile: [(-0.004, r), (-0.001, r + 0.0017), (0.001, r + 0.0018), (0.004, r)], sides: 32)
            for k in 0..<4 {
                let a = Float(k) * 1.57 + y * 3
                line(&mesh, bone, .inner, page, [V(r * cos(a), y + 0.003, r * sin(a)),
                    V((r + 0.002) * cos(a), y + 0.005, (r + 0.002) * sin(a))], radius: 0.00055)
            }
        }
        for y: Float in [-0.18, 0.20] {
            let r: Float = y < 0 ? 0.024 : 0.021
            let outward: Float = y < 0 ? -1 : 1
            mesh.lathe(bone, paint(.inner, page), at: V(0, y, 0),
                profile: [(-outward * 0.001, r), (outward * 0.001, r), (outward * 0.001, r * 0.66), (-outward * 0.014, r * 0.66)], sides: 32)
            mesh.ball(bone, paint(.cap, page), at: V(0, y - outward * 0.014, 0), radii: V(r * 0.65, 0.0008, r * 0.65), rings: 6, sides: 24)
        }
        // A peeled sheath and several split fibres catch on the bitten end.
        surface(&mesh, bone, .fiber, page, rows: 16, sides: 4, closed: false,
                inside: { _, _ in .zero }) { v, u in
            let a = 1.1 + (u - 0.5) * 0.22 * sin(v * .pi)
            return V(0.022 * cos(a), mixf(0.080, 0.202, v), 0.022 * sin(a) + 0.005 * sin(v * .pi))
        }
        for i in 0..<5 {
            let a = Float(i) * 1.3
            line(&mesh, bone, .fiber, page, [V(0.016 * cos(a), 0.193, 0.016 * sin(a)),
                V(0.014 * cos(a), 0.211 + Float(i % 2) * 0.006, 0.014 * sin(a))], radius: 0.00065)
        }
    }
    static func bambooLeaves(_ mesh: inout Skin, bone: Bone, page: Int) {
        for branch in 0..<3 {
            let a = Float(branch) * 2.3
            let tip = V(0.105 * cos(a), 0.075 + Float(branch) * 0.009, 0.065 * sin(a))
            line(&mesh, bone, .culm, page, [.zero, tip * 0.65 + V(0, 0.01, 0), tip], radius: 0.0017)
            for i in 0..<3 {
                let root = tip * (0.35 + Float(i) * 0.27)
                let turn = a + (i % 2 == 0 ? 0.6 : -0.7)
                let end = root + V(0.075 * cos(turn), -0.022 + Float(i) * 0.009, 0.055 * sin(turn))
                leaf(&mesh, bone, page, from: root, to: end, width: 0.0075, normal: V(cos(turn) * 0.2, 0.6, 0.8), bend: 0.008)
            }
        }
    }
    static func bambooFiber(_ mesh: inout Skin, bone: Bone, page: Int) {
        surface(&mesh, bone, .fiber, page, rows: 16, sides: 4, closed: false,
                inside: { _, _ in V(0, 0, -1) }) { v, u in
            V(v * 0.052, -0.020 * v - 0.009 * sin(v * .pi), (u - 0.5) * 0.008 * (1 - v * 0.8))
        }
        for i in 0..<4 {
            let z = (Float(i) - 1.5) * 0.0018
            line(&mesh, bone, .inner, page, [V(0.036, -0.022, z), V(0.060 + Float(i % 2) * 0.005, -0.035, z * 1.8)], radius: 0.00055)
        }
    }

    static func basin(_ mesh: inout Skin, bone: Bone, page: Int) {
        let profile: [(Float, Float)] = [(0.001, 0.01), (0.002, 0.145), (0.010, 0.165), (0.030, 0.188),
            (0.063, 0.205), (0.071, 0.205), (0.073, 0.199), (0.067, 0.193), (0.029, 0.177), (0.015, 0.145), (0.015, 0.001)]
        surface(&mesh, bone, .metal, page, rows: profile.count - 1, sides: 64, gloss: 0.30,
                inside: { _, _ in V(0, 0.030, 0) }) { v, u in
            let ring = profile[min(profile.count - 1, Int((v * Float(profile.count - 1)).rounded()))]
            let a = u * 2 * Float.pi
            let rib = 0.0007 * cos(a * 18) * sin(.pi * sat(ring.0 / 0.073))
            return V((ring.1 + rib) * cos(a), ring.0, (ring.1 + rib) * 0.80 * sin(a))
        }
        for y: Float in [0.015, 0.068] {
            line(&mesh, bone, .shine, page, (0...64).map { i in
                let a = Float(i) / 64 * 2 * Float.pi, r: Float = y > 0.03 ? 0.202 : 0.169
                return V(r * cos(a), y, r * 0.80 * sin(a))
            }, radius: y > 0.03 ? 0.0014 : 0.0008)
        }
        for side: Float in [-1, 1] {
            line(&mesh, bone, .metal, page, (0...24).map { i in
                let a = Float(i) / 24 * .pi
                return V(0.050 * cos(a), 0.060 + 0.025 * sin(a), side * (0.163 + 0.012 * sin(a)))
            }, radius: 0.0025)
            for x: Float in [-0.05, 0.05] {
                mesh.ball(bone, paint(.metal, page, gloss: 0.35), at: V(x, 0.058, side * 0.163), radii: V(0.005, 0.005, 0.002), rings: 6, sides: 10)
            }
        }
    }
    static func water(_ mesh: inout Skin, bone: Bone, page: Int) {
        surface(&mesh, bone, .water, page, rows: 24, sides: 64, gloss: 0.72,
                inside: { _, _ in V(0, -1, 0) }) { v, u in
            let a = u * 2 * Float.pi, r = v
            let wave = 0.0015 * sin(r * 29 + 0.4 * cos(a * 3)) * (1 - pow(r, 6))
            return V(0.184 * r * cos(a), wave + 0.0015 * pow(r, 10), 0.144 * r * sin(a))
        }
        for r: Float in [0.050, 0.100, 0.145] {
            for start: Float in [0.3, 3.5] {
                line(&mesh, bone, .shine, page, (0...18).map { i in
                    let a = start + Float(i) / 18 * 1.0
                    return V(r * cos(a), 0.0022, r * 0.78 * sin(a))
                }, radius: 0.00065)
            }
        }
    }
    static func acorn(_ mesh: inout Skin, bone: Bone, page: Int) {
        let shell: [(Float, Float)] = [(-0.036, 0.001), (-0.030, 0.012), (-0.015, 0.025), (0.005, 0.028), (0.022, 0.024), (0.026, 0.008)]
        mesh.lathe(bone, paint(.acorn, page, gloss: 0.28), profile: shell, sides: 32)
        mesh.lathe(bone, paint(.cap, page), profile: [(0.010, 0.027), (0.017, 0.032), (0.025, 0.028), (0.036, 0.014), (0.038, 0.002)], sides: 32)
        for row in 0..<4 {
            let y = 0.014 + Float(row) * 0.006, r = 0.031 - Float(row * row) * 0.0015
            for column in 0..<14 {
                let a = (Float(column) + Float(row % 2) * 0.5) / 14 * 2 * Float.pi
                let normal = V(cos(a), 0.4, sin(a)), at = V(r * cos(a), y, r * sin(a))
                mesh.ball(bone, paint(row % 2 == 0 ? .cap : .leather, page), at: at,
                          radii: V(0.0045, 0.0034, 0.0014), rot: Skeleton.swing(from: front3, to: simd_normalize(normal)), rings: 4, sides: 6)
            }
        }
        line(&mesh, bone, .cap, page, [V(0, 0.036, 0), V(0.004, 0.048, 0), V(0.010, 0.051, 0.002)], radius: 0.0025)
        for a: Float in [0.3, 2.4, 4.5] {
            line(&mesh, bone, .inner, page, [V(0.008 * cos(a), -0.031, 0.008 * sin(a)),
                V(0.023 * cos(a), -0.017, 0.023 * sin(a))], radius: 0.0003)
        }
    }
    static func drop(_ mesh: inout Skin, bone: Bone, page: Int) {
        mesh.lathe(bone, paint(.water, page, gloss: 0.82),
            profile: [(-0.012, 0.001), (-0.009, 0.006), (-0.001, 0.008), (0.008, 0.005), (0.019, 0.0003)], sides: 16)
        mesh.ball(bone, paint(.shine, page, gloss: 0.85), at: V(0.002, 0.002, 0.005), radii: V(0.0012, 0.0045, 0.0012), rings: 6, sides: 8)
    }
}
