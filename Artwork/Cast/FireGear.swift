import Foundation
import LoopCore
import simd

/// Tailoring and equipment for the original rescue cast. These surfaces
/// use its existing bones, texture pages and contact coordinates only.
enum FireGear {
    struct Paints {
        var canvas: Paint
        let dark, thread, webbing, steel, rubber, silver, lime: Paint
    }
    private static func bump(_ x: Float, _ r: Float) -> Float { exp(-pow(x / r, 2)) }
    private static let middle: [(Float, Float)] = [
        (-0.042, 0.014), (0.03, 0.014), (0.10, 0.016), (0.20, 0.019), (0.26, 0.017), (0.316, 0.014),
    ]
    private static let depth: [(Float, Float)] = [
        (-0.042, 0.094), (-0.015, 0.098), (0.045, 0.090), (0.095, 0.084), (0.145, 0.090),
        (0.205, 0.096), (0.244, 0.090), (0.267, 0.076), (0.289, 0.060), (0.307, 0.047), (0.316, 0.041),
    ]
    private static let width: [(Float, Float)] = [
        (-0.042, 0.125), (-0.012, 0.127), (0.045, 0.116), (0.10, 0.109), (0.17, 0.115),
        (0.225, 0.115), (0.249, 0.108), (0.270, 0.096), (0.291, 0.077), (0.307, 0.054), (0.316, 0.041),
    ]
    static func coat(_ y: Float, _ angle: Float, out: Float = 0) -> V {
        let c = cos(angle), s = sin(angle)
        let waist = bump(y - 0.101, 0.043)
        let skirt = bump(y + 0.018, 0.044)
        let axilla = bump(y - 0.237, 0.030) * pow(abs(s), 6)
        let crease = (0.0012 * waist + 0.0014 * skirt) * sin(138 * y + 3 * angle + 0.8 * sin(2 * angle))
            + 0.0015 * axilla * sin(y * 195 - 4 * abs(angle))
        let d = AerialRig.profile(depth, y) + out + crease
        let w = AerialRig.profile(width, y) + out + crease
        func round(_ p: Float) -> Float { copysign(pow(abs(p), 0.89), p) }
        let hem = 0.006 * pow(max(0, c), 3) * bump(y + 0.042, 0.012)
        // A broad chest and back under loose protective cloth, narrowed
        // by the harness at the waist, with an easier front skirt to kneel.
        return V(AerialRig.profile(middle, y) + d * round(c), y + hem, w * round(s))
    }
    static func front(_ y: Float, _ z: Float, out: Float = 0) -> V {
        let w = max(0.001, AerialRig.profile(width, y))
        let a = asin(copysign(pow(min(0.995, abs(z / w)), 1 / 0.89), z))
        return coat(y, a, out: out)
    }
    static func seam(_ mesh: inout Skin, _ bone: Bone, _ path: [V], ink: Paint, thread: Paint, double: Bool = true) {
        guard path.count > 2 else { return }
        mesh.aerialTube(bone, ink, path, radius: 0.00048, sides: 5)
        for i in stride(from: 1, to: path.count - 1, by: 2) {
            let d = path[i + 1] - path[i - 1]
            guard simd_length_squared(d) > 1e-10 else { continue }
            let along = simd_normalize(d)
            let r = V(path[i].x, 0, path[i].z)
            let normal = simd_length_squared(r) > 1e-8 ? simd_normalize(r) : right3
            let across = simd_cross(along, normal) * 0.0016
            for sign: Float in double ? [-1, 1] : [1] {
                mesh.rod(bone, thread, from: path[i] + sign * across - along * 0.00075,
                         to: path[i] + sign * across + along * 0.00075, radius: 0.00023, rounded: false, sides: 4)
            }
        }
    }
    static func tape(_ mesh: inout Skin, _ bone: Bone, _ p: Paints, top: Float, bottom: Float,
                     at ring: (Float, Float) -> V) {
        // The silver microbead centre is carried by the fluorescent woven
        // backing, with a sewn selvedge at both sides, rather than metal rings.
        for (a, b, paint): (Float, Float, Paint) in [(0, 0.29, p.lime), (0.29, 0.71, p.silver), (0.71, 1, p.lime)] {
            AerialRig.surface(&mesh, bone, paint, rows: 5, sides: 56, textured: false) { v, u in
                ring(mixf(top, bottom, mixf(a, b, v)), (u - 0.5) * 2 * .pi)
            }
        }
        for y in [mixf(top, bottom, 0.05), mixf(top, bottom, 0.95)] {
            seam(&mesh, bone, (0...56).map { ring(y, (Float($0) / 56 - 0.5) * 2 * .pi) },
                 ink: p.lime, thread: p.thread, double: false)
        }
    }
    /// Bind a continuous series of rows below the harness, including
    /// pockets, tape and the storm flap. The breathing frame is inherited
    /// at the belt, and the hem yields to either thigh below it.
    static let hem = Array(Bone.cloth[6...16])

    static func bindHem(_ mesh: inout Skin, from start: Int) {
        for i in start..<mesh.vertices.count {
            let p = mesh.vertices[i].point
            guard p.w == Float(Bone.trunk.rawValue), p.y < 0.084 else { continue }
            let t = sat((0.084 - p.y) / 0.126)
            let j = hem[Int((t * Float(hem.count - 1)).rounded())].rawValue
            mesh.vertices[i].point.w = Float(j)
            mesh.regions[j].add(V(p.x, p.y, p.z))
        }
    }

    static func drape(_ sk: inout Skeleton) {
        let pivot = sk.origin(.trunk), rotation = sk.turn(.trunk)
        let chest = sk.basis(.trunk)
        func pull(_ thigh: Bone) -> Float {
            let local = rotation.transpose * (sk.turn(thigh) * V(0, -1, 0))
            return atan2(local.x, max(0.001, -local.y))
        }
        let left = pull(.thighL), right = pull(.thighR)
        let front = ease((max(left, right) - 0.14) / 1.18)
        let back = ease((-min(left, right) - 0.11) / 1.1)
        let space = front + back, offset = front - back
        let x = simd_length(chest.columns.0), y = simd_length(chest.columns.1)
        let z = simd_length(chest.columns.2)
        for (i, bone) in hem.enumerated() {
            let t = ease(Float(i) / Float(hem.count - 1))
            let scale = V(x + 0.18 * space * t, y, z + 0.038 * t * space)
            let lift = V(t * (0.012 * offset - 0.002 * space), t * 0.024 * space, 0)
            let roll = rotation * rz(t * 0.21 * offset)
            sk.set(bone, pivot + rotation * lift, rot: roll, scale: scale, gain: sk.brightness(.trunk))
        }
    }

    static func jacket(_ mesh: inout Skin, _ p: Paints) {
        for side: Float in [-1, 1] {
            let panel = (0...44).map { i -> V in
                let t = Float(i) / 44, y = mixf(-0.034, 0.269, t)
                return coat(y, side * (1.28 - 0.10 * sin(.pi * t)), out: 0.0008)
            }
            seam(&mesh, .trunk, panel, ink: p.dark, thread: p.thread)
            let yoke = (0...34).map { i -> V in
                let t = Float(i) / 34, a = side * mixf(0.48, 2.6, t)
                return coat(0.259 - 0.014 * sin(.pi * t), a, out: 0.0010)
            }
            seam(&mesh, .trunk, yoke, ink: p.dark, thread: p.thread)
        }
        // The storm flap has a turn-under edge and soft volume over the zip.
        func flap(_ v: Float, _ u: Float) -> V {
            let y = mixf(-0.037, 0.307, v), z = mixf(-0.012, 0.021, u)
            return front(y, z, out: 0.0020 + 0.0012 * sin(.pi * u) + 0.0007 * sin(v * 19) * sin(.pi * u))
        }
        AerialRig.surface(&mesh, .trunk, p.canvas, rows: 62, sides: 10, closed: false, textured: false, at: flap)
        for u: Float in [0.05, 0.94] {
            seam(&mesh, .trunk, (0...62).map { flap(Float($0) / 62, u) }, ink: p.dark, thread: p.thread, double: false)
        }
        for y: Float in [0.274, 0.242, 0.144, 0.055] {
            let a = front(y, 0.007, out: 0.004)
            mesh.rod(.trunk, p.steel, from: a + V(0, -0.0034, -0.004), to: a + V(0, 0.0034, -0.004), radius: 0.0012, sides: 7)
            mesh.aerialTube(.trunk, p.steel, [a + V(0, -0.0034, -0.004), a + V(0.0012, -0.0034, 0.004),
                                            a + V(0.0012, 0.0034, 0.004), a + V(0, 0.0034, -0.004)], radius: 0.0009, sides: 6)
        }
        seam(&mesh, .trunk, (0...72).map { coat(-0.039, (Float($0) / 72 - 0.5) * 2 * .pi, out: 0.0010) },
             ink: p.dark, thread: p.thread)
        // A shaped stand collar with an inner facing and rolled top seam.
        func collar(_ v: Float, _ u: Float) -> V {
            let a = (u - 0.5) * 2 * Float.pi, dip = 0.008 * pow(max(0, cos(a)), 3)
            let y = mixf(0.301, 0.338, v) - v * dip
            let r = mixf(0.051, 0.0545, v) + 0.001 * sin(2 * a) * sin(.pi * v)
            return V(0.016 + 0.006 * v + r * cos(a) * 0.96, y, r * sin(a))
        }
        AerialRig.surface(&mesh, .trunk, p.canvas, rows: 14, sides: 52, textured: false, at: collar)
        mesh.aerialTube(.trunk, p.dark, (0...52).map { collar(1, Float($0) / 52) }, radius: 0.00125, sides: 7)
        seam(&mesh, .trunk, (0...52).map { collar(0.25, Float($0) / 52) }, ink: p.dark, thread: p.thread)
        // Loaded bellows pockets sit on the curved skirt, below the waist belt.
        for side: Float in [-1, 1] {
            pocket(&mesh, .trunk, p, width: 0.070, height: 0.055, depth: 0.008) { v, u in
                front(mixf(0.011, 0.066, v), side * 0.071 + (u - 0.5) * 0.070, out: 0.0018)
            }
        }
        waist(&mesh, p)
        harness(&mesh, p)
    }
    private static func waist(_ mesh: inout Skin, _ p: Paints) {
        func at(_ v: Float, _ u: Float) -> V {
            let a = (u - 0.5) * 2 * Float.pi
            return coat(mixf(0.087, 0.111, v) + 0.0014 * sin(a * 2), a, out: 0.0031 + 0.0006 * sin(.pi * v))
        }
        AerialRig.surface(&mesh, .trunk, p.webbing, rows: 8, sides: 72, textured: false, at: at)
        for v: Float in [0.1, 0.9] {
            seam(&mesh, .trunk, (0...72).map { at(v, Float($0) / 72) }, ink: p.dark, thread: p.thread, double: false)
        }
        let centre = front(0.099, 0, out: 0.008)
        let frame = [V(0, -0.011, -0.017), V(0, -0.011, 0.017), V(0, 0.011, 0.017),
                     V(0, 0.011, -0.017), V(0, -0.011, -0.017)].map { centre + $0 }
        mesh.aerialTube(.trunk, p.steel, frame, radius: 0.0020, sides: 8)
        mesh.rod(.trunk, p.steel, from: centre + V(0.001, 0, -0.015), to: centre + V(0.001, 0, 0.004), radius: 0.0012, sides: 7)
        // Webbing is folded through two actual keepers, with a short end.
        for z: Float in [-0.031, 0.038] {
            let root = front(0.099, z, out: 0.007)
            mesh.aerialTube(.trunk, p.webbing, [root + V(0, -0.013, -0.003), root + V(0.001, 0.013, -0.003),
                                             root + V(0.001, 0.013, 0.003), root + V(0, -0.013, 0.003)], radius: 0.0016, sides: 6)
        }
    }
    private static func harness(_ mesh: inout Skin, _ p: Paints) {
        for side: Float in [-1, 1] {
            func at(_ v: Float, _ u: Float) -> V {
                let across = (u - 0.5) * 0.022
                if v < 0.44 {
                    let t = v / 0.44, y = mixf(0.105, 0.291, t)
                    return front(y, side * mixf(0.060, 0.055, t) + across, out: 0.0048)
                }
                if v > 0.58 {
                    let t = (v - 0.58) / 0.42, y = mixf(0.291, 0.103, t)
                    let a = side * mixf(2.28, 2.62, t)
                    let q = coat(y, a, out: 0.005)
                    return q + V(0, 0, across)
                }
                let t = (v - 0.44) / 0.14
                let a = front(0.291, side * 0.055 + across, out: 0.0048)
                let b = coat(0.291, side * 2.28, out: 0.005) + V(0, 0, across)
                return mix3(a, b, t) + V(0, 0.010 * sin(.pi * t), 0)
            }
            AerialRig.surface(&mesh, .trunk, p.webbing, rows: 70, sides: 8, closed: false, textured: false, at: at)
            for u: Float in [0.07, 0.93] {
                seam(&mesh, .trunk, (0...70).map { at(Float($0) / 70, u) }, ink: p.dark, thread: p.dark, double: false)
            }
            let adjuster = front(0.148, side * 0.061, out: 0.007)
            mesh.aerialTube(.trunk, p.steel, [adjuster + V(0, -0.007, -0.013), adjuster + V(0, -0.007, 0.013),
                                            adjuster + V(0, 0.007, 0.013), adjuster + V(0, 0.007, -0.013),
                                            adjuster + V(0, -0.007, -0.013)], radius: 0.0011, sides: 7)
            mesh.rod(.trunk, p.steel, from: adjuster + V(0.001, 0, -0.011), to: adjuster + V(0.001, 0, 0.011), radius: 0.0010, sides: 6)
        }
    }
    static func pocket(_ mesh: inout Skin, _ bone: Bone, _ p: Paints, width: Float, height: Float, depth: Float,
                       at base: (Float, Float) -> V) {
        // Displace the existing supporting surface, so every sewn edge
        // belongs to the coat or trouser leg rather than a freestanding box.
        func normal(_ v: Float, _ u: Float) -> V {
            let d = base(min(1, v + 0.005), u) - base(max(0, v - 0.005), u)
            let a = base(v, min(1, u + 0.005)) - base(v, max(0, u - 0.005))
            var n = simd_normalize(simd_cross(d, a))
            if simd_dot(n, V(base(v, u).x, 0, base(v, u).z)) < 0 { n = -n }
            return n
        }
        func at(_ v: Float, _ u: Float) -> V {
            let round = 0.83 + 0.17 * pow(max(0, sin(.pi * v)), 0.35)
            let across = 0.5 + (u - 0.5) * round
            let volume = depth * pow(max(0, sin(.pi * u)), 0.65) * pow(max(0, sin(.pi * v)), 0.55)
            let fold = depth * 0.10 * sin(4 * .pi * u) * sin(.pi * v)
            return base(v, across) + normal(v, across) * (0.0012 + volume + fold)
        }
        AerialRig.surface(&mesh, bone, p.canvas, rows: 22, sides: 24, closed: false, textured: false, at: at)
        for u: Float in [0.03, 0.97] { seam(&mesh, bone, (0...22).map { at(Float($0) / 22, u) }, ink: p.dark, thread: p.thread) }
        seam(&mesh, bone, (0...24).map { at(0.035, Float($0) / 24) }, ink: p.dark, thread: p.thread)
        mesh.aerialTube(bone, p.dark, (0...24).map { at(0.96, Float($0) / 24) }, radius: 0.0010, sides: 6)
        func flap(_ v: Float, _ u: Float) -> V {
            let row = 1 - v * (0.32 + 0.05 * sin(.pi * u))
            return base(row, 0.03 + 0.94 * u) + normal(row, u) * (0.0025 + depth * 0.55 * sin(.pi * v * 0.8))
        }
        AerialRig.surface(&mesh, bone, p.canvas, rows: 12, sides: 24, closed: false, textured: false, at: flap)
        seam(&mesh, bone, (0...24).map { flap(0.95, Float($0) / 24) }, ink: p.dark, thread: p.thread, double: false)
        for u: Float in [0.2, 0.8] {
            let button = flap(0.68, u), n = normal(0.8, u)
            mesh.ball(bone, p.steel, at: button + n * 0.0007, radii: V(0.0010, 0.0021, 0.0021),
                      rot: Skeleton.swing(from: right3, to: n), rings: 7, sides: 10)
        }
    }
    static func armhole(_ mesh: inout Skin, _ bone: Bone, side: Float, paint: Paint) {
        let n = 48, first = UInt32(mesh.vertices.count)
        for row in 0..<2 {
            var points = [(p: V, n: V, uv: UV?)]()
            for i in 0..<n {
                let a = Float(i) / Float(n) * 2 * .pi
                let v = row == 0 ? V(0.014 + 0.045 * cos(a), 0.242 + 0.030 * sin(a), side * 0.085)
                    : V(0.053 * cos(a), -0.025, side * 0.051 * sin(a))
                points.append((v, V(cos(a), 0.4 * sin(a), side * 0.8), nil))
            }
            mesh.add(row == 0 ? .trunk : bone, paint, points: points, triangles: [])
        }
        for i in 0..<n {
            let a = first + UInt32(i), b = first + UInt32((i + 1) % n), c = a + UInt32(n), d = b + UInt32(n)
            mesh.indices += [a, b, c, b, d, c]
        }
    }
    static func joint(_ mesh: inout Skin, upper: Bone, lower: Bone, length: Float, span: Float, radii: (Float, Float), paint: Paint) {
        let n = 48, first = UInt32(mesh.vertices.count)
        for row in 0..<2 {
            let r = row == 0 ? radii.0 : radii.1, y = row == 0 ? -length + span : -span
            var points = [(p: V, n: V, uv: UV?)]()
            for i in 0..<n {
                let a = Float(i) / Float(n) * 2 * .pi
                points.append((V(r * cos(a), y, r * sin(a) * 0.96), V(cos(a), 0, sin(a)), nil))
            }
            mesh.add(row == 0 ? upper : lower, paint, points: points, triangles: [])
        }
        for i in 0..<n {
            let a = first + UInt32(i), b = first + UInt32((i + 1) % n), c = a + UInt32(n), d = b + UInt32(n)
            mesh.indices += [a, b, c, b, d, c]
        }
    }
    static func tank(_ mesh: inout Skin, _ p: Paints, label: Paint, red: Paint, gauge: Paint) {
        let base = V(-0.146, 0.091, 0), top = V(-0.136, 0.285, 0)
        let axis = Skeleton.swing(from: up3, to: top - base)
        let profile: [(Float, Float)] = [(-0.036, 0.0003), (-0.034, 0.009), (-0.030, 0.024), (-0.020, 0.036), (-0.007, 0.043),
                                       (0.165, 0.043), (0.183, 0.038), (0.197, 0.025), (0.203, 0.012), (0.210, 0.011), (0.212, 0.0003)]
        let first = mesh.vertices.count
        mesh.aerialHull(.trunk, p.steel, profile.map { .init($0.0, $0.1, $0.1) }, sides: 48)
        // The hull is made in cylinder axes; place only that new surface.
        for i in first..<mesh.vertices.count {
            let v = mesh.vertices[i], point = base + axis * V(v.point.x, v.point.y, v.point.z)
            let n = axis * V(v.normal.x, v.normal.y, v.normal.z)
            mesh.vertices[i].point = V4(point, v.point.w); mesh.vertices[i].normal = V4(n, v.normal.w)
            mesh.regions[Bone.trunk.rawValue].add(point)
        }
        // A curved composite backplate has two raised rails and a lower
        // cup. Padding bears on the jacket; the bottle clears that padding.
        AerialRig.surface(&mesh, .trunk, p.rubber, rows: 30, sides: 20, closed: false, textured: false) { v, u in
            let z = (u - 0.5) * (0.086 + 0.016 * sin(.pi * v))
            return V(-0.091 - 0.008 * pow(2 * u - 1, 2), mixf(0.062, 0.289, v), z)
        }
        // Compression pads fill the space between the bottle cradle and
        // curved back. Two cinches return over the shoulder to the coat.
        for y: Float in [0.092, 0.214] {
            mesh.ball(.trunk, p.rubber, at: V(-0.080, y, 0), radii: V(0.025, 0.041, 0.062), rings: 18, sides: 28)
        }
        for side: Float in [-1, 1] {
            let harness: [V] = [
                V(-0.101,0.237,side * 0.034), V(-0.091,0.267,side * 0.035),
                V(-0.067,0.287,side * 0.046), V(-0.037,0.299,side * 0.053),
                V(0.006,0.307,side * 0.053), V(0.047,0.298,side * 0.055),
                V(0.071,0.267,side * 0.056),
            ]
            for j in -3...3 {
                let path = harness.map { $0 + V(0,0,Float(j) * 0.003) }
                mesh.aerialTube(.trunk, abs(j) == 3 ? p.rubber : p.webbing, path, radius: 0.0032, sides: 9)
            }
            mesh.aerialTube(.trunk, p.webbing, [V(-0.101, 0.065, side * 0.044), V(-0.104, 0.14, side * 0.046),
                                              V(-0.093, 0.281, side * 0.035)], radius: 0.005, sides: 10)
            mesh.aerialTube(.trunk, p.rubber, [base + axis * V(-0.015, -0.030, side * 0.032),
                                             V(-0.105, 0.058, side * 0.039), V(-0.091, 0.070, side * 0.043)], radius: 0.004, sides: 9)
        }
        for y: Float in [0.027, 0.145] {
            mesh.lathe(.trunk, p.webbing, at: base + axis * V(0, y, 0), rot: axis,
                       profile: [(-0.008, 0.0436), (-0.007, 0.0452), (0.007, 0.0452), (0.008, 0.0436)], sides: 48)
            let latch = base + axis * V(-0.0445, y, 0)
            mesh.aerialTube(.trunk, p.steel, [latch + V(0, -0.006, -0.011), latch + V(0, -0.006, 0.011),
                                            latch + V(0, 0.006, 0.011), latch + V(0, 0.006, -0.011),
                                            latch + V(0, -0.006, -0.011)], radius: 0.0012, sides: 7)
        }
        // The inspection patch and minute engraved bars wrap the barrel.
        AerialRig.surface(&mesh, .trunk, label, rows: 12, sides: 16, closed: false, textured: false) { v, u in
            let a = .pi + (u - 0.5) * 0.68
            return base + axis * V(0.0437 * cos(a), mixf(0.066, 0.118, v), 0.0437 * sin(a))
        }
        for k in 0..<7 {
            let y = 0.071 + Float(k) * 0.0062
            let path = (0...10).map { i -> V in
                let a = .pi + (Float(i) / 10 - 0.5) * (k == 6 ? 0.48 : 0.40)
                return base + axis * V(0.0440 * cos(a), y, 0.0440 * sin(a))
            }
            mesh.aerialTube(.trunk, k == 6 ? red : p.dark, path, radius: k == 6 ? 0.0012 : 0.00045, sides: 5)
        }
        let valve = base + axis * V(0, -0.047, 0)
        mesh.lathe(.trunk, p.steel, at: valve, rot: axis, profile: [(-0.011, 0.009), (0.011, 0.009), (0.014, 0.006)], sides: 24)
        let wheel = valve + V(-0.002, -0.008, 0.014)
        mesh.aerialRing(.trunk, p.rubber, at: wheel, radius: 0.012, tube: 0.0025, rot: rx(.pi / 2), sides: 28)
        for i in 0..<5 {
            let a = Float(i) * 2 * .pi / 5
            mesh.rod(.trunk, p.rubber, from: wheel, to: wheel + V(0.010 * cos(a), 0.010 * sin(a), 0), radius: 0.0017, sides: 6)
        }
        for side: Float in [-1, 1] {
            let run = [valve + V(0, 0, side * 0.012), V(-0.094, 0.070, side * 0.086), V(-0.079, 0.203, side * 0.096),
                       V(-0.040, 0.290, side * 0.067), V(0.046, 0.283, side * 0.062), V(0.098, 0.228, side * 0.055)]
            mesh.aerialTube(.trunk, p.rubber, run, radius: 0.0040, sides: 10)
            mesh.lathe(.trunk, p.steel, at: run.last!, rot: rz(-.pi / 2 - 0.2), profile: [(0, 0.006), (0.011, 0.006)], sides: 16)
        }
        let dial = V(0.110, 0.229, 0.055), dialTurn = rz(-.pi / 2 - 0.2)
        mesh.lathe(.trunk, p.rubber, at: dial, rot: dialTurn, profile: [(0, 0.018), (0.008, 0.018), (0.010, 0.015)], sides: 32)
        mesh.ball(.trunk, gauge, at: dial + V(0.010, 0.002, 0), radii: V(0.001, 0.0135, 0.0135), rings: 12, sides: 24)
        for i in 0..<9 {
            let a = Float(i) * .pi / 6 - .pi / 6
            let d = V(0, cos(a), sin(a))
            mesh.rod(.trunk, p.dark, from: dial + V(0.0113, 0.002, 0) + d * 0.009,
                     to: dial + V(0.0113, 0.002, 0) + d * 0.011, radius: 0.00045, sides: 5)
        }
        mesh.rod(.trunk, red, from: dial + V(0.0116, 0.002, 0), to: dial + V(0.0116, 0.011, 0.004), radius: 0.00065, sides: 6)
    }
    static func glove(_ mesh: inout Skin, hand: Bone, fingers: Bone, palmward: Float, _ p: Paints) {
        // Dorsal flex creases and finger stitching sit on the existing
        // glove, leaving the grip face and the original hinges untouched.
        for i in 0..<4 {
            let x = Float(i) * 0.0115 - 0.017
            mesh.aerialTube(hand, p.dark, [V(x * 0.65, -0.017, -palmward * 0.013), V(x, -0.034, -palmward * 0.017),
                                         V(x, -0.054, -palmward * 0.013)], radius: 0.00065, sides: 6)
            mesh.rod(fingers, p.dark, from: V(x - 0.0045, -0.012, -palmward * 0.006),
                     to: V(x + 0.0045, -0.012, -palmward * 0.006), radius: 0.00065, sides: 5)
        }
        for y: Float in [0.006, 0.018] {
            let path = (0...32).map { i -> V in
                let a = Float(i) / 32 * 2 * .pi
                return V(0.040 * cos(a), y + 0.0012 * sin(3 * a), 0.036 * sin(a))
            }
            seam(&mesh, hand, path, ink: p.dark, thread: p.webbing, double: false)
        }
    }

    static func carrier(_ mesh: inout Skin, shell: Paint, lid: Paint, dark: Paint, metal: Paint, bed: Paint) {
        let bone = Bone.prop17
        // A rounded moulded tray, a padded insert and four floor contacts.
        mesh.aerialHull(bone, shell, [.init(0.003, 0.107, 0.094), .init(0.008, 0.115, 0.103),
                                     .init(0.030, 0.120, 0.110), .init(0.050, 0.118, 0.108)], square: 5, sides: 56)
        mesh.box(bone, shell, at: V(0, 0.015, 0), size: V(0.215, 0.020, 0.188))
        mesh.ball(bone, bed, at: V(0, 0.028, 0), radii: V(0.109, 0.004, 0.095), rings: 10, sides: 40)
        for x: Float in [-0.088, 0.088] { for z: Float in [-0.078, 0.078] {
            mesh.ball(bone, dark, at: V(x, 0.004, z), radii: V(0.016, 0.004, 0.014), rings: 8, sides: 16)
        } }
        // Solid lower walls and three narrow ventilation slots, with a
        // central rib. The roof clears the kitten's existing upright pose.
        for sign: Float in [-1, 1] {
            func wall(_ y: Float, _ x: Float) -> V {
                V(x, y, sign * (0.109 - 0.008 * pow(abs(x) / 0.12, 4)))
            }
            for range: (Float, Float) in [(0.047, 0.164), (0.176, 0.192), (0.204, 0.220), (0.232, 0.271)] {
                AerialRig.surface(&mesh, bone, range.0 < 0.05 ? shell : lid, rows: 8, sides: 32, closed: false, textured: false) { v, u in
                    wall(mixf(range.0, range.1, v), mixf(-0.115, 0.115, u))
                }
            }
            for range: (Float, Float) in [(-0.115, -0.098), (-0.006, 0.006), (0.098, 0.115)] {
                AerialRig.surface(&mesh, bone, lid, rows: 14, sides: 5, closed: false, textured: false) { v, u in
                    wall(mixf(0.160, 0.273, v), mixf(range.0, range.1, u))
                }
            }
            for x: Float in [-0.085, 0.085] {
                let latch = wall(0.128, x)
                mesh.aerialStrap(bone, dark, [latch + V(0, -0.018, sign * 0.002), latch + V(0, -0.009, sign * 0.004),
                                             latch + V(0, 0.018, sign * 0.003)], width: 0.018,
                                 normal: V(0, 0, sign), edge: dark)
                mesh.ball(bone, metal, at: latch + V(0, 0.008, sign * 0.005), radii: V(0.0022, 0.0022, 0.001), rings: 7, sides: 10)
            }
            mesh.aerialTube(bone, dark, (0...32).map { wall(0.132, mixf(-0.115, 0.115, Float($0) / 32)) }, radius: 0.0014, sides: 6)
        }
        let lidBone = Bone.prop22, hinge = V(0, 0.270, -0.109)
        AerialRig.surface(&mesh, lidBone, lid, rows: 32, sides: 36, closed: false, textured: false) { v, u in
            let a = (u - 0.5) * Float.pi
            return V(mixf(-0.117, 0.117, v), 0.270 + 0.044 * cos(a) - 0.003 * pow(2 * v - 1, 4), 0.109 * sin(a)) - hinge
        }
        AerialRig.surface(&mesh, bone, lid, rows: 28, sides: 32, closed: false, textured: false) { v, u in
            let z = (u - 0.5) * 0.215, high = 0.270 + 0.040 * sqrt(max(0, 1 - pow(z / 0.109, 2)))
            return V(0.116 + 0.002 * sin(.pi * u) * sin(.pi * v), mixf(0.044, high, v), z)
        }
        for x: Float in [-0.117, 0.117] {
            mesh.aerialTube(bone, shell, (0...36).map { i -> V in
                let a = (Float(i) / 36 - 0.5) * .pi
                return V(x, 0.270 + 0.041 * cos(a), 0.109 * sin(a))
            }, radius: 0.0024, sides: 8)
        }
        // Recessed handle sockets and a rounded carry handle, clear of
        // the roof. No moving hand or gate hinge coordinate is changed.
        for x: Float in [-0.043, 0.043] {
            mesh.ball(lidBone, dark, at: V(x, 0.314, 0) - hinge, radii: V(0.015, 0.002, 0.013), rings: 8, sides: 16)
        }
        mesh.aerialTube(lidBone, dark, [V(-0.043, 0.316, 0), V(-0.043, 0.338, 0), V(-0.033, 0.350, 0),
                                    V(0.033, 0.350, 0), V(0.043, 0.338, 0), V(0.043, 0.316, 0)].map { $0 - hinge }, radius: 0.0052, sides: 12)
        mesh.rod(lidBone, shell, from: V(-0.025, 0.350, 0) - hinge, to: V(0.025, 0.350, 0) - hinge, radius: 0.0062, sides: 12)
        for y: Float in [0.075, 0.252] {
            mesh.lathe(bone, dark, at: V(-0.120, y, -0.100), profile: [(-0.014, 0.006), (0.014, 0.006)], sides: 16)
            mesh.lathe(.prop18, metal, at: V(0, y - 0.03, 0), profile: [(-0.009, 0.004), (0.009, 0.004)], sides: 16)
        }
        // The original animated front gate remains on prop18. Its wire
        // grid is framed, hinged and latched against the moulded shell.
        let gate = Bone.prop18
        mesh.aerialTube(gate, metal, [V(0, 0.003, 0.009), V(0, 0.003, 0.191), V(0, 0.012, 0.201),
                                      V(0, 0.249, 0.201), V(0, 0.265, 0.188), V(0, 0.265, 0.012),
                                      V(0, 0.249, -0.001), V(0, 0.012, -0.001), V(0, 0.003, 0.009)], radius: 0.0032, sides: 10)
        for i in 0..<7 {
            let z = Float(i) * 0.029 + 0.013
            mesh.rod(gate, metal, from: V(0, 0.010, z), to: V(0, 0.258, z), radius: 0.0014, sides: 7)
        }
        for y: Float in [0.053, 0.102, 0.151, 0.200, 0.247] {
            mesh.rod(gate, metal, from: V(0, y, 0.004), to: V(0, y, 0.196), radius: 0.0014, sides: 7)
        }
        mesh.aerialTube(gate, dark, [V(-0.004, 0.121, 0.178), V(-0.008, 0.121, 0.195),
                                    V(-0.008, 0.149, 0.195), V(-0.004, 0.149, 0.178)], radius: 0.0032, sides: 9)
        mesh.rod(bone, dark, from: V(-0.124, 0.156, 0.098), to: V(-0.124, 0.174, 0.098), radius: 0.0042, sides: 9)
    }

    static func kittenCoat(_ mesh: inout Skin, page: Int, first: Int, triangles: Int, body: Bone, head: Bone, tail: Bone) {
        guard page + 2 < mesh.textile.swatches.count else { return }
        let fur = mesh[page + 1], pale = mesh[page]
        for i in first..<mesh.vertices.count {
            let vertex = mesh.vertices[i], b = Int(vertex.point.w)
            guard b == body.rawValue || b == tail.rawValue else { continue }
            let p = vertex.point, a = atan2(p.z, p.x)
            let bib = b == body.rawValue && p.x > 0.026 && abs(p.z) < 0.023
            let uv = bib ? pale.tex(UV(0.525 + p.z * 0.6, 0.80 + sat(-p.y / 0.18) * 0.12))
                : fur.tex(UV(0.19 + 0.21 * (0.5 + 0.5 * sin(a)), 0.66 + 0.22 * sat(-p.y / 0.17)))
            mesh.vertices[i].uv = V4(uv.x, uv.y, -1, 0.015)
        }
        // Calibrate the kitten's smaller head to the eye-free front and
        // profile study, then restore every original joint-space position.
        var originals = [(Int, V4)]()
        for i in first..<mesh.vertices.count where Int(mesh.vertices[i].point.w) == head.rawValue {
            let p = mesh.vertices[i].point; originals.append((i, p))
            mesh.vertices[i].point = V4((p.x + 0.025) / 0.424, (p.y - 0.0334) / 0.32, p.z / 0.42, p.w)
        }
        FelinePortrait.fur(&mesh, actor: .tabby, page: page, from: first, bone: head)
        for (i, p) in originals { mesh.vertices[i].point = p }
        AnimalCoat.grow(&mesh, actor: .tabby, bones: [body, head, tail], from: triangles, photographicOnly: false,
                        density: 44000, lengthScale: 0.25)
    }
    static func kittenEye(_ mesh: inout Skin, _ bone: Bone, page: Int, side: Float, at centre: V, ink: Paint, fur: Paint) {
        guard page + 2 < mesh.textile.swatches.count else {
            mesh.ball(bone, ink, at: centre, radii: V(0.001, 0.0032, 0.004), rings: 10, sides: 16)
            return
        }
        let eye = side > 0 ? FelinePortrait.study(.tabby).left : FelinePortrait.study(.tabby).right
        let axes = Skeleton.swing(from: front3, to: simd_normalize(V(1, 0.05, side * 0.46)))
        let cols = 22, rows = 8
        var points = [(p: V, n: V, uv: UV?)](), indices = [UInt32]()
        for j in 0...rows { for i in 0...cols {
            let u = Float(i) / Float(cols), v = Float(j) / Float(rows), x = 2 * u - 1
            let y = (2 * v - 1) * pow(max(0, sin(.pi * u)), 0.70)
            points.append((centre + axes * V(x * 0.0055, y * 0.0034, 0.00035 * (1 - x * x) * (1 - y * y)),
                           axes * V(0, 0, 1), eye + UV(-side * x * 0.065, -y * 0.04)))
            if j < rows, i < cols {
                let a = UInt32(j * (cols + 1) + i), b = a + 1, c = a + UInt32(cols + 1)
                indices += [a, b, c, b, c + 1, c]
            }
        } }
        mesh.add(bone, Paint(page + 2, eye.x, eye.y, gloss: 0.20), points: points, triangles: indices)
        mesh.ball(bone, ink, at: centre + axes * V(0, 0, 0.0007), radii: V(0.00065, 0.0028, 0.00018), rot: axes, rings: 10, sides: 16)
        let lid = (0...22).map { i -> V in
            let u = Float(i) / 22
            return centre + axes * V((2 * u - 1) * 0.0056, 0.0036 * pow(sin(.pi * u), 0.7), 0.0001)
        }
        mesh.aerialTube(bone, fur, lid, radius: 0.00045, sides: 6)
    }
}
