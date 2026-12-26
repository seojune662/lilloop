import CoreGraphics
import Foundation
import LoopCore
import simd

/// Small, original objects with a real thickness, joined surfaces and a
/// contact point shared by the mesh and the animal's choreography.
enum AnimalKeepsakes {
    private final class Paws: @unchecked Sendable {
        let lock = NSLock()
        /// By whose model it is (GuestFigure.mark).
        var points: [String: [Bone: [V]]] = [:]
    }
    private static let paws = Paws()

    static func recordPaws(_ mesh: Skin, actor: DesktopActor) {
        var points: [Bone: [V]] = [:]
        for index in Set(mesh.indices) {
            let p = mesh.vertices[Int(index)].point
            guard let bone = Bone(rawValue: Int(p.w)), bone == .handL || bone == .handR else { continue }
            points[bone, default: []].append(V(p.x, p.y, p.z))
        }
        // A model bound whole (Cast/TabbyModel.swift).
        for bone in [Bone.handL, .handR] { points[bone, default: []] += mesh.boundPoints(on: bone) }
        paws.lock.withLock { paws.points[GuestFigure.mark(actor)] = points }
    }

    static func sole(_ actor: DesktopActor, near: Bool, turn: Rotation) -> V {
        let points = paws.lock.withLock { paws.points[GuestFigure.mark(actor)]?[near ? .handL : .handR] ?? [] }
        guard !points.isEmpty else { return V(0.02, -0.04, 0) }
        var low = Float.greatestFiniteMagnitude
        for point in points { low = min(low, (turn * point).y) }
        var sum = V.zero, count: Float = 0
        for point in points {
            let p = turn * point
            if p.y < low + 0.0015 { sum += p; count += 1 }
        }
        let centre = sum / max(1, count)
        return V(centre.x, low, centre.z)
    }

    /// A pad, rather than its bone origin, reaches the button, cuff or leaf.
    /// The same reach lengths are retained; the short wrist remains connected.
    @discardableResult static func paw(
        _ sk: inout Skeleton, actor: DesktopActor, near: Bool, contact: V,
        lift: Float = 0, amount: Float, pitch: Float = 0, yaw: Float = 0
    ) -> V {
        let upper: Bone = near ? .armL : .armR, lower: Bone = near ? .elbowL : .elbowR
        let wrist: Bone = near ? .wristL : .wristR, hand: Bone = near ? .handL : .handR
        let w = sat(amount), old = sk.origin(hand), offset = old - sk.origin(wrist)
        let turn = ry(yaw * w) * rz(pitch * w) * sk.turn(hand)
        let target = contact + V(0, lift, 0) - sole(actor, near: near, turn: turn)
        let wanted = mix3(old, target, w), joint = wanted - offset
        let shoulder = sk.origin(upper), bend = sk.origin(lower) - (shoulder + sk.origin(wrist)) * 0.5
        let pole = simd_length_squared(bend) > 1e-8 ? simd_normalize(bend) : V(-1, 0.2, 0)
        let reach = sk.limb(upper, lower, from: shoulder, to: joint, pole: pole)
        sk.lay(upper, from: shoulder, to: reach.joint, stretched: true)
        sk.lay(lower, from: reach.joint, to: joint, stretched: true)
        sk.lay(wrist, from: joint, to: wanted, stretched: true)
        sk.put(hand, at: wanted, rot: turn)
        return wanted + sole(actor, near: near, turn: turn)
    }

    private static func surface(
        _ mesh: inout Skin, _ bone: Bone, _ paint: Paint, rows: Int, columns: Int,
        inside: Bool = false, at: (Float, Float) -> V
    ) {
        var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
        for j in 0...rows {
            let u = Float(j) / Float(rows)
            for i in 0...columns {
                let v = Float(i) / Float(columns), p = at(u, v)
                let du = at(min(1, u + 0.0005), v) - at(max(0, u - 0.0005), v)
                let dv = at(u, min(1, v + 0.0005)) - at(u, max(0, v - 0.0005))
                var n = simd_cross(dv, du)
                if simd_length_squared(n) < 1e-21 { n = up3 }
                points.append((p, n * (inside ? -1 : 1), nil))
                if j < rows, i < columns {
                    let a = UInt32(j * (columns + 1) + i), b = a + 1, c = a + UInt32(columns + 1)
                    triangles += inside ? [a, c, b, b, c, c + 1] : [a, b, c, b, c + 1, c]
                }
            }
        }
        mesh.add(bone, paint, points: points, triangles: triangles)
    }

    static func thread(
        _ mesh: inout Skin, _ bone: Bone, _ paint: Paint, points path: [V],
        radius: Float, radial: Bool = false, sides: Int = 5
    ) {
        guard path.count > 1 else { return }
        var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
        for (j, p) in path.enumerated() {
            let d = path[min(path.count - 1, j + 1)] - path[max(0, j - 1)]
            let tangent = simd_length_squared(d) > 1e-12 ? simd_normalize(d) : right3
            var normal = radial ? p : up3
            normal -= tangent * simd_dot(normal, tangent)
            if simd_length_squared(normal) < 1e-10 { normal = simd_cross(tangent, front3) }
            if simd_length_squared(normal) < 1e-10 { normal = right3 }
            normal = simd_normalize(normal)
            let side = simd_normalize(simd_cross(tangent, normal))
            for i in 0..<sides {
                let a = Float(i) * 2 * .pi / Float(sides), n = normal * cos(a) + side * sin(a)
                points.append((p + n * radius, n, nil))
                if j + 1 < path.count {
                    let a = UInt32(j * sides + i), b = UInt32(j * sides + (i + 1) % sides), c = a + UInt32(sides)
                    triangles += [a, b, c, b, b + UInt32(sides), c]
                }
            }
        }
        mesh.add(bone, paint, points: points, triangles: triangles)
    }

    private static func slipperWidth(_ x: Float) -> Float {
        0.0675 * sqrt(max(0, 1 - pow(x / 0.145, 2))) * (0.96 + 0.08 * x / 0.145)
    }
    static var slipperCuff: V {
        V(-0.025, 0.020 + 0.043 * slipperWidth(-0.025) / 0.0675 + 0.0035, 0)
    }
    static func slipper(_ mesh: inout Skin, bone: Bone, paints p: [Paint]) {
        let cloth = p[0].finished(.woven), lining = p[5].finished(.woven)
        let rubber = p[3].finished(.rubber), seam = p[4].finished(.woven)
        func outline(_ a: Float) -> V {
            V(0.145 * cos(a), 0, 0.0675 * sin(a) * (0.96 + 0.08 * cos(a)))
        }
        surface(&mesh, bone, rubber, rows: 5, columns: 64, inside: true) { u, v in
            outline(v * 2 * .pi) * (0.965 + 0.035 * sin(.pi * u)) + V(0, 0.001 + 0.019 * u, 0)
        }
        surface(&mesh, bone, lining, rows: 16, columns: 64) { u, v in
            outline(v * 2 * .pi) * (u * 0.96) + V(0, 0.020 + 0.003 * (1 - u * u), 0)
        }
        for inside in [false, true] {
            surface(&mesh, bone, inside ? lining : cloth, rows: 32, columns: 28, inside: inside) { u, v in
                let x = mixf(-0.025, 0.145, u), angle = (v - 0.5) * .pi
                let wide = slipperWidth(x), thick: Float = inside ? 0.003 : 0
                let height = 0.043 * wide / 0.0675
                return V(x, 0.020 + max(0, height - thick) * cos(angle), max(0, wide - thick) * sin(angle))
            }
        }
        let cuff = (0...40).map { i -> V in
            let a = (Float(i) / 40 - 0.5) * .pi, wide = slipperWidth(-0.025)
            return V(-0.025, 0.020 + 0.043 * wide / 0.0675 * cos(a), wide * sin(a))
        }
        thread(&mesh, bone, seam, points: cuff, radius: 0.0035, sides: 8)
        let welt = (0...64).map { outline(Float($0) * 2 * .pi) + V(0, 0.020, 0) }
        thread(&mesh, bone, p[2].finished(.woven), points: welt, radius: 0.0025, sides: 6)
        for i in 0..<54 {
            let a = Float(i) * 2 * .pi / 54
            thread(&mesh, bone, seam,
                points: [outline(a - 0.018) + V(0, 0.012, 0), outline(a + 0.018) + V(0, 0.016, 0)],
                radius: 0.0006, sides: 4)
        }
        // A fabric heel tab grows from the footbed, behind the soft opening.
        mesh.box(bone, cloth, at: V(-0.119, 0.024, 0), size: V(0.026, 0.0025, 0.018))
    }

    static func bell(_ mesh: inout Skin, base: Bone, button: Bone, spring: Bone, paints p: [Paint]) {
        let brass = p[0].finished(.metal), bright = p[1].finished(.metal), dark = p[2].finished(.metal)
        mesh.lathe(base, p[3].finished(.rubber),
            profile: [(0, 0.087), (0.003, 0.095), (0.009, 0.096), (0.014, 0.089)], sides: 64)
        mesh.lathe(base, dark,
            profile: [(0.012, 0.089), (0.017, 0.091), (0.023, 0.082), (0.025, 0.077)], sides: 64)
        var dome: [(Float, Float)] = []
        for i in 0...26 {
            let a = Float(i) / 26 * .pi / 2
            dome.append((0.023 + 0.055 * sin(a), 0.009 + 0.068 * cos(a)))
        }
        mesh.lathe(base, brass, profile: dome, sides: 64)
        for y: Float in [0.021, 0.026] {
            mesh.lathe(base, bright, profile: [(y, 0.080), (y + 0.001, 0.080)], sides: 64)
        }
        mesh.lathe(base, dark, profile: [(0.077, 0.015), (0.082, 0.015), (0.084, 0.010)], sides: 32)
        mesh.lathe(button, p[4].finished(.metal),
            profile: [(0, 0.006), (0.025, 0.006), (0.025, 0.018), (0.028, 0.023),
                (0.032, 0.022), (0.034, 0.014), (0.035, 0)], sides: 40)
        let coil = (0...100).map { i -> V in
            let t = Float(i) / 100, a = t * 8 * .pi
            return V(0.009 * cos(a), 0.022 * t, 0.009 * sin(a))
        }
        thread(&mesh, spring, p[5].finished(.metal), points: coil, radius: 0.0012, sides: 6)
        // Four small underside screws and fine concentric turning marks.
        for a: Float in [0, .pi / 2, .pi, .pi * 1.5] {
            mesh.ball(base, dark, at: V(0.086 * cos(a), 0.016, 0.086 * sin(a)),
                radii: V(0.003, 0.0015, 0.003), rings: 5, sides: 8)
        }
    }

    static func yarn(_ mesh: inout Skin, bone: Bone, paints p: [Paint]) {
        mesh.ball(bone, p[0].finished(.woven), radii: V(repeating: 0.070), rings: 20, sides: 32)
        for group in 0..<5 {
            let phase = Float(group), axes = ry(phase * 0.73) * rz(phase * 0.91) * rx(0.28 + phase * 0.19)
            for winding in 0..<18 {
                let latitude = (Float(winding) - 8.5) * 0.041
                let radius: Float = 0.0710 + Float(group) * 0.0003
                let path = (0...64).map { i -> V in
                    let a = Float(i) * 2 * .pi / 64
                    return axes * V(cos(a) * cos(latitude), sin(a) * cos(latitude), sin(latitude)) * radius
                }
                thread(&mesh, bone, p[(winding + group) % 9 == 0 ? 2 : group % 2].finished(.woven),
                    points: path, radius: 0.00115, radial: true)
            }
        }
    }

    static let berryGrip = V(-0.010, 0.042, 0)
    static func berries(_ mesh: inout Skin, bone: Bone, paints p: [Paint]) {
        for (i, centre) in [V(-0.014, 0, -0.008), V(0.014, 0.002, -0.005), V(-0.001, -0.004, 0.016)].enumerated() {
            let radius: Float = i == 2 ? 0.016 : 0.015
            mesh.ball(bone, p[i % 2], at: centre, radii: V(radius, radius * 0.93, radius), rings: 14, sides: 22)
            let top = centre + V(0, radius * 0.9, 0)
            thread(&mesh, bone, p[3].finished(.woven),
                points: [top, mix3(top, berryGrip, 0.6) + V(-0.003, 0.004, 0), berryGrip], radius: 0.0011)
            var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
            for j in 0..<5 {
                let a = Float(j) * 2 * .pi / 5
                let k = UInt32(points.count)
                points += [(top, up3, nil),
                    (top + V(0.003 * cos(a - 0.45), 0.001, 0.003 * sin(a - 0.45)), up3, nil),
                    (top + V(0.006 * cos(a), 0.002, 0.006 * sin(a)), up3, nil),
                    (top + V(0.003 * cos(a + 0.45), 0.001, 0.003 * sin(a + 0.45)), up3, nil)]
                triangles += [k, k + 1, k + 2, k, k + 2, k + 3]
            }
            mesh.add(bone, p[2], points: points, triangles: triangles)
        }
        thread(&mesh, bone, p[3], points: [berryGrip, berryGrip + V(0.004, 0.012, 0)], radius: 0.0015)
    }

    static func leaf(
        _ mesh: inout Skin, bone: Bone, paint: Paint, vein: Paint,
        length: Float, width: Float, origin: V = .zero, turn: Rotation = eye3, curl: Float = 0.007
    ) {
        func point(_ u: Float, _ v: Float) -> V {
            let spread = pow(max(0, sin(.pi * u)), 0.68) * (0.79 + 0.21 * cos(8 * .pi * u))
            let ridge = 0.004 * sin(.pi * u) * (1 - v * v)
            let y = 0.001 + ridge + curl * (u * u + 0.35 * v * v * sin(.pi * u))
            return origin + turn * V((u - 0.5) * length, y, 0.5 * width * spread * v)
        }
        surface(&mesh, bone, paint, rows: 24, columns: 10) { u, v in point(u, v * 2 - 1) }
        thread(&mesh, bone, vein, points: (0...24).map { point(Float($0) / 24, 0) + V(0, 0.0006, 0) }, radius: 0.0007)
        for i in 1...7 {
            let u = Float(i) / 9
            for side: Float in [-1, 1] {
                thread(&mesh, bone, vein,
                    points: [point(u - 0.045, 0), point(u, side * 0.48), point(u + 0.05, side * 0.85)],
                    radius: 0.00035, sides: 4)
            }
        }
        thread(&mesh, bone, vein,
            points: [origin + turn * V(-length * 0.5 - 0.021, 0.0015, 0), point(0.05, 0)], radius: 0.001)
    }
}
