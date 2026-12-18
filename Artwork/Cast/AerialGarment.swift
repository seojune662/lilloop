import Foundation
import simd

/// Sewn surfaces for the two original aerial costumes. All points are in
/// existing joint axes: tailoring never changes a contact or a pose solver.
enum AerialGarment {
    enum Cut { case silk, jet }
    struct Torso {
        let cut: Cut
        private var front: [(Float, Float)] {
            cut == .silk
            ? [(-0.042, 0.055), (-0.024, 0.055), (0.025, 0.052), (0.070, 0.047),
               (0.115, 0.051), (0.164, 0.061), (0.205, 0.067), (0.231, 0.061),
               (0.252, 0.047), (0.270, 0.035), (0.283, 0.031), (0.292, 0.026)]
            : [(-0.042, 0.068), (-0.024, 0.069), (0.026, 0.068), (0.078, 0.070),
               (0.130, 0.075), (0.186, 0.081), (0.222, 0.077), (0.244, 0.067),
               (0.263, 0.051), (0.277, 0.040), (0.292, 0.030)]
        }
        private var back: [(Float, Float)] {
            cut == .silk
            ? [(-0.042, 0.057), (-0.024, 0.055), (0.025, 0.050), (0.072, 0.047),
               (0.134, 0.055), (0.200, 0.060), (0.238, 0.054), (0.262, 0.040), (0.292, 0.027)]
            : [(-0.042, 0.069), (-0.024, 0.069), (0.025, 0.064), (0.084, 0.067),
               (0.170, 0.075), (0.220, 0.070), (0.249, 0.059), (0.271, 0.040), (0.292, 0.029)]
        }
        private var span: [(Float, Float)] {
            cut == .silk
            ? [(-0.042, 0.075), (-0.024, 0.073), (0.022, 0.067), (0.071, 0.061),
               (0.125, 0.069), (0.187, 0.078), (0.224, 0.083), (0.246, 0.077),
               (0.263, 0.063), (0.278, 0.041), (0.292, 0.030)]
            : [(-0.042, 0.091), (-0.024, 0.091), (0.030, 0.086), (0.095, 0.091),
               (0.174, 0.102), (0.221, 0.109), (0.245, 0.102), (0.264, 0.082),
               (0.280, 0.048), (0.292, 0.034)]
        }
        func point(_ y: Float, _ angle: Float, lift: Float = 0) -> V {
            let c = cos(angle), s = sin(angle), w = AerialRig.profile(span, y)
            let f = AerialRig.profile(front, y), b = AerialRig.profile(back, y)
            // A sternum, rib cage and separate shoulder blades under cloth,
            // with broad, low relief rather than embossed muscle outlines.
            let chest = AerialMaterials.bump(y - 0.198, 0.041) * AerialMaterials.bump(abs(angle) - 0.48, 0.35)
            let scapula = AerialMaterials.bump(y - 0.211, 0.041) * AerialMaterials.bump(abs(angle) - 2.48, 0.32)
            let hem = AerialMaterials.bump(y - 0.037, 0.035)
            let underarm = AerialMaterials.bump(y - 0.223, 0.034) * pow(abs(s), 7)
            let diagonal = angle * 3.1 + y * 78
            let tension = AerialMaterials.bump(y - 0.096 + 0.026 * cos(angle * 2), 0.048)
            let wrinkle = (cut == .silk ? Float(0.0007) : 0.0015)
                * (hem * (0.7 * sin(y * 164 + angle * 4) + 0.3 * sin(y * 257 - angle * 3))
                   + underarm * sin(y * 149 + abs(angle) * 5)
                   + 0.5 * tension * sin(diagonal) * pow(abs(s), 3))
            let x = (c >= 0 ? f : b) * c + (c >= 0 ? 0.0022 * chest : -0.0017 * scapula)
            return V(x + (lift + wrinkle) * c, y, (w + lift + wrinkle) * s)
        }
        func face(_ y: Float, _ z: Float, sign: Float = 1, lift: Float = 0) -> V {
            let w = max(0.001, AerialRig.profile(span, y))
            let a = asin(max(-0.995, min(0.995, z / w)))
            return point(y, sign > 0 ? a : .pi - a, lift: lift)
        }
    }

    /// A shaped seat and abdomen under the continuous costume. Unlike a
    /// capped hip ball, its lower edge recedes between the separate legs.
    static func pelvis(_ mesh: inout Skin, cut: Cut, cloth: Paint) {
        let jet = cut == .jet
        let x: [(Float, Float)] = [(-0.082, 0.004), (-0.064, jet ? 0.049 : 0.038),
            (-0.038, jet ? 0.069 : 0.056), (0.002, jet ? 0.071 : 0.058),
            (0.040, jet ? 0.065 : 0.051), (0.055, jet ? 0.060 : 0.048)]
        let z: [(Float, Float)] = [(-0.082, 0.020), (-0.064, jet ? 0.071 : 0.060),
            (-0.038, jet ? 0.095 : 0.079), (0.002, jet ? 0.091 : 0.074),
            (0.040, jet ? 0.084 : 0.065), (0.055, jet ? 0.077 : 0.060)]
        AerialRig.surface(&mesh, .pelvis, cloth, rows: 38, sides: 64) { v, u in
            let a = u * 2 * Float.pi, y = mixf(-0.082, 0.055, v), c = cos(a), s = sin(a)
            let seat = 0.004 * AerialMaterials.bump(y + 0.032, 0.038) * pow(max(0, -c), 2)
            let fold = (jet ? Float(0.0012) : 0.00055) * sin(y * 150 + 4 * a)
                * AerialMaterials.bump(y + 0.045, 0.025) * pow(abs(s), 3)
            return V((AerialRig.profile(x, y) + fold) * c - seat,
                     y + 0.010 * pow(abs(s), 4) * (1 - v),
                     (AerialRig.profile(z, y) + fold) * s)
        }
    }

    static func body(_ mesh: inout Skin, _ fit: Torso, cloth: Paint, seam: Paint, thread: Paint) {
        AerialRig.surface(&mesh, .trunk, cloth, rows: 84, sides: 72) { v, u in
            fit.point(mixf(-0.042, 0.292, v), (u - 0.5) * 2 * .pi)
        }
        for side: Float in [-1, 1] {
            // Side panels disappear into the armholes; the front darts end
            // gently on the ribs rather than outlining individual muscles.
            let panel = (0...40).map { i -> V in
                let y = mixf(-0.012, 0.243, Float(i) / 40)
                return fit.point(y, side * (1.28 + 0.06 * sin(y * 9)), lift: 0.0008)
            }
            sewn(&mesh, .trunk, panel, seam: seam, thread: thread, width: 0.0018)
            if fit.cut == .silk {
                let dart = (0...32).map { i -> V in
                    let t = Float(i) / 32, y = mixf(0.035, 0.213, t)
                    return fit.point(y, side * (0.56 - 0.17 * sin(.pi * t)), lift: 0.00065)
                }
                mesh.aerialTube(.trunk, seam, dart, radius: 0.00035, sides: 5)
            }
        }
        if fit.cut == .jet {
            let zip = (0...44).map { fit.face(mixf(0.043, 0.267, Float($0) / 44), 0, lift: 0.0013) }
            mesh.aerialTube(.trunk, seam, zip, radius: 0.0012, sides: 7)
            for i in 0..<43 {
                let y = 0.049 + Float(i) * 0.0047
                let p = fit.face(y, 0, lift: 0.0024)
                mesh.rod(.trunk, thread, from: p + V(0, 0, -0.0015), to: p + V(0, 0, 0.0015), radius: 0.00045, sides: 5)
            }
        }
    }

    static func sewn(_ mesh: inout Skin, _ bone: Bone, _ path: [V], seam: Paint, thread: Paint, width: Float = 0.002) {
        guard path.count > 2 else { return }
        mesh.aerialTube(bone, seam, path, radius: 0.00048, sides: 5)
        for i in stride(from: 1, to: path.count - 1, by: 2) {
            let tangent = simd_normalize(path[i + 1] - path[i - 1])
            let radial = V(path[i].x, 0, path[i].z)
            let normal = simd_length_squared(radial) > 1e-8 ? simd_normalize(radial) : front3
            let across = simd_cross(tangent, normal) * width
            mesh.rod(bone, thread, from: path[i] + across - tangent * 0.00065,
                     to: path[i] + across + tangent * 0.00065, radius: 0.00022, sides: 4)
        }
    }

    static func collar(_ mesh: inout Skin, cut: Cut, cloth: Paint, facing: Paint, thread: Paint) {
        let r: Float = cut == .silk ? 0.0315 : 0.037
        func at(_ v: Float, _ u: Float) -> V {
            let a = u * 2 * Float.pi, c = cos(a)
            let dip = cut == .silk ? 0.006 * max(0, c) : 0.009 * pow(max(0, c), 5)
            let y = mixf(0.266, cut == .silk ? 0.281 : 0.285, v) - dip
            let flare = (1 - v) * (cut == .silk ? Float(0.009) : 0.012)
            return V((r + flare) * c, y, (r * 1.10 + flare * 1.10) * sin(a))
        }
        AerialRig.surface(&mesh, .trunk, cloth, rows: 12, sides: 56, at: at)
        let rim = (0...56).map { at(1, Float($0) / 56) }
        mesh.aerialTube(.trunk, facing, rim, radius: cut == .silk ? 0.0011 : 0.0016, sides: 7)
        sewn(&mesh, .trunk, (0...56).map { at(0.19, Float($0) / 56) }, seam: facing, thread: thread)
        if cut == .jet {
            for side: Float in [-1, 1] {
                AerialRig.surface(&mesh, .trunk, cloth, rows: 12, sides: 12, closed: false) { v, u in
                    let z = side * mixf(0.004, 0.036, u)
                    let y = mixf(0.276 - 0.010 * u, 0.242 + 0.021 * u, v)
                    return V(0.035 + v * 0.020 + 0.0025 * sin(.pi * u) * sin(.pi * v), y, z)
                }
            }
        }
    }

    /// An actual flexible armhole, with triangles sharing the trunk seam
    /// and the sleeve cap. No shoulder sphere or extra rig joint is needed.
    static func shoulder(_ mesh: inout Skin, cut: Cut, side: Float, cloth: Paint) {
        let arm = AerialRig.limbs(side).arm, n = 48, first = UInt32(mesh.vertices.count)
        let r: Float = cut == .silk ? 0.030 : 0.0415
        var points = [(p: V, n: V, uv: UV?)]()
        for row in 0..<2 {
            points.removeAll(keepingCapacity: true)
            for i in 0..<n {
                let u = Float(i) / Float(n), a = u * 2 * Float.pi
                let p: V
                if row == 0 {
                    // Bury the sewn-in ring in the bodice. Projecting this
                    // ring onto the outer flank exposes a rigid ledge when
                    // the upper arm turns away from the trunk.
                    p = V(r * cos(a), (cut == .silk ? 0.240 : 0.244) + r * 0.8 * sin(a),
                          side * (cut == .silk ? 0.055 : 0.077))
                } else {
                    p = V(0.002 + r * cos(a), -0.031, side * r * 0.95 * sin(a))
                }
                let normal = row == 0 ? V(cos(a) * 0.65, 0.4 * sin(a), side * 0.8)
                    : V(cos(a), 0.05, side * 0.95 * sin(a))
                points.append((p, normal, UV(u, row == 0 ? 0.13 : 0.23)))
            }
            mesh.add(row == 0 ? .trunk : arm, cloth, points: points, triangles: [])
        }
        for i in 0..<n {
            let a = first + UInt32(i), b = first + UInt32((i + 1) % n), c = a + UInt32(n), d = b + UInt32(n)
            mesh.indices += [a, b, c, b, d, c]
        }
    }

    static func sleeve(_ length: Float, upper: Float, lower: Float) -> [AerialRig.Section] {
        [.init(0.010, upper * 0.22, upper * 0.25), .init(-0.004, upper * 0.74, upper * 0.78),
         .init(-0.031, upper, upper * 0.95, x: 0.002), .init(-0.064, upper * 0.94, upper * 0.93, x: 0.003),
         .init(-length * 0.66, lower * 1.13, lower * 1.02, x: 0.0015),
         .init(-length * 0.87, lower, lower * 0.97), .init(-length, lower, lower * 0.90),
         .init(-length - 0.004, 0.001, 0.001)]
    }

    /// The five rings use exactly the existing bend joints. The changing
    /// radii and restrained compression folds sit flush with the sleeves.
    static func joints(_ mesh: inout Skin, cut: Cut, cloth: Paint, skin: Paint? = nil) {
        let jet = cut == .jet, sides = 48
        let joints: [(Bone, Bone, [Bone])] = [
            (.armL, .elbowL, [.cloth0, .cloth1, .cloth2]),
            (.armR, .elbowR, [.cloth3, .cloth4, .cloth5]),
            (.thighL, .calfL, [.cloth6, .cloth7, .cloth8]),
            (.thighR, .calfR, [.cloth9, .cloth10, .cloth11]),
        ]
        for (index, joint) in joints.enumerated() {
            let (upper, lower, rings) = joint, knee = index >= 2
            let length: Float = knee ? (jet ? 0.210 : 0.216) : 0.166
            let span: Float = knee ? 0.032 : 0.025
            let r0: Float = knee ? (jet ? 0.043 : 0.032) : (jet ? 0.033 : 0.0235)
            let r1: Float = knee ? (jet ? 0.043 : 0.0325) : (jet ? 0.035 : 0.0255)
            let first = UInt32(mesh.vertices.count)
            var cuffStart: UInt32?
            for row in 0..<5 {
                let t = Float(row) / 4, bone = row == 0 ? upper : row == 4 ? lower : rings[row - 1]
                let y: Float = row == 0 ? -length + span : row == 4 ? -span : 0
                var points = [(p: V, n: V, uv: UV?)]()
                for i in 0..<sides {
                    let u = Float(i) / Float(sides), a = u * 2 * Float.pi
                    let fold = (jet ? Float(0.0009) : 0.00035) * sin(t * .pi) * cos(3 * a + 4 * t)
                    let r = mixf(r0, r1, t) + fold
                    points.append((V(r * cos(a), y, r * sin(a) * 0.94),
                                   V(cos(a), 0, sin(a)), UV(u, 0.35 + 0.3 * t)))
                }
                let material = !jet && index == 0 && row < 3 ? (skin ?? cloth) : cloth
                mesh.add(bone, material, points: points, triangles: [])
            }
            if !jet && index == 0 {
                cuffStart = UInt32(mesh.vertices.count)
                let points = (0..<sides).map { i -> (p: V, n: V, uv: UV?) in
                    let u = Float(i) / Float(sides), a = u * 2 * Float.pi
                    let r = mixf(r0, r1, 0.5) + 0.00035 * cos(3 * a + 2)
                    return (V(r * cos(a), 0, r * sin(a) * 0.94), V(cos(a), 0, sin(a)), UV(u, 0.50))
                }
                // Duplicate the sewing edge so the shader never interpolates
                // atlas coordinates from skin into a different fabric page.
                mesh.add(rings[1], cloth, points: points, triangles: [])
            }
            for row in 0..<4 { for i in 0..<sides {
                let start = row == 2 ? (cuffStart ?? first + UInt32(row * sides)) : first + UInt32(row * sides)
                let a = start + UInt32(i), b = start + UInt32((i + 1) % sides)
                let c = first + UInt32((row + 1) * sides + i), d = first + UInt32((row + 1) * sides + (i + 1) % sides)
                mesh.indices += [a, b, c, b, d, c]
            } }
        }
    }

    static func sash(_ mesh: inout Skin, fit: Torso, satin: Paint, edge: Paint, thread: Paint) {
        func band(_ v: Float, _ u: Float, _ sign: Float) -> V {
            let width = 0.019 + 0.004 * pow(sin(.pi * v), 2) - 0.002 * AerialMaterials.bump(v - 0.92, 0.10)
            let across = (u - 0.5) * width
            let y = 0.272 - 0.249 * v + across * 0.39
            let z = -0.050 + 0.108 * v + across * 0.88
            let pleat = 0.00055 * sin(u * 4 * .pi + 1.7 * v) * pow(sin(.pi * v), 2)
                + 0.0007 * sin(.pi * u) * AerialMaterials.bump(v - 0.84, 0.12)
            return fit.face(y, z, sign: sign, lift: 0.0011 + pleat)
        }
        for sign: Float in [-1, 1] {
            AerialRig.surface(&mesh, .trunk, satin, rows: 64, sides: 14, closed: false) { band($0, $1, sign) }
            for u: Float in [0.03, 0.97] {
                let p = (0...64).map { band(Float($0) / 64, u, sign) }
                sewn(&mesh, .trunk, p, seam: edge, thread: thread, width: 0.0010)
            }
        }
        // The shoulder section wraps over the crest, closing both faces.
        AerialRig.surface(&mesh, .trunk, satin, rows: 24, sides: 14, closed: false) { v, u in
            let front = band(0, u, 1), back = band(0, u, -1)
            return mix3(front, back, v) + V(0, 0.004 * sin(.pi * v), 0)
        }
    }

    static func belt(_ mesh: inout Skin, cut: Cut, band: Paint, seam: Paint, thread: Paint) {
        let x: Float = cut == .silk ? 0.056 : 0.073, z: Float = cut == .silk ? 0.072 : 0.094
        let h: Float = cut == .silk ? 0.014 : 0.023
        func at(_ v: Float, _ u: Float) -> V {
            let a = u * 2 * Float.pi, gather = 0.0009 * sin(a * 11) * sin(.pi * v)
            return V((x + 0.0015 * sin(.pi * v) + gather) * cos(a),
                     0.025 + (v - 0.5) * h + 0.0018 * sin(a + 0.4),
                     (z + gather) * sin(a))
        }
        AerialRig.surface(&mesh, .pelvis, band, rows: 12, sides: 72, at: at)
        for v: Float in [0.08, 0.92] {
            sewn(&mesh, .pelvis, (0...72).map { at(v, Float($0) / 72) }, seam: seam, thread: thread, width: 0.0009)
        }
        // Narrow folded belt loops visibly enclose the webbing.
        for a: Float in (cut == .silk ? [] : [0.62, -0.62, 2.30, -2.30]) {
            let c = cos(a), s = sin(a), normal = V(c, 0, s)
            let p = [V((x - 0.001) * c, 0.047, (z - 0.001) * s),
                     V((x + 0.004) * c, 0.039, (z + 0.004) * s),
                     V((x + 0.004) * c, 0.010, (z + 0.004) * s),
                     V((x - 0.001) * c, 0.002, (z - 0.001) * s)]
            mesh.aerialStrap(.pelvis, seam, p, width: 0.008, normal: normal, edge: thread)
        }
    }

    static func harness(_ mesh: inout Skin, fit: Torso, webbing: Paint, edge: Paint, thread: Paint) {
        for side: Float in [-1, 1] {
            func at(_ v: Float, _ u: Float) -> V {
                let across = (u - 0.5) * (0.024 + 0.002 * sin(.pi * v))
                if v < 0.44 {
                    let t = v / 0.44, y = mixf(0.040, 0.267, t), z = side * mixf(0.048, 0.070, t) + across
                    return fit.face(y, z, lift: 0.0042 + 0.0006 * sin(u * .pi))
                } else if v > 0.58 {
                    let t = (v - 0.58) / 0.42, y = mixf(0.267, 0.035, t), z = side * mixf(0.070, 0.073, t) + across
                    return fit.face(y, z, sign: -1, lift: 0.004)
                }
                let t = (v - 0.44) / 0.14, z = side * 0.070 + across
                let a = fit.face(0.267, z, lift: 0.0042), b = fit.face(0.267, z, sign: -1, lift: 0.004)
                return mix3(a, b, t) + V(0, 0.012 * sin(.pi * t), 0)
            }
            AerialRig.surface(&mesh, .trunk, webbing, rows: 86, sides: 10, closed: false, at: at)
            for u: Float in [0.05, 0.95] {
                sewn(&mesh, .trunk, (0...86).map { at(Float($0) / 86, u) }, seam: edge, thread: thread, width: 0.0008)
            }
        }
    }

    /// A bellows pocket, with rounded sewn corners, a hollow top lip and
    /// a flexible flap. The pouch is sewn down rather than a floating box.
    static func pocket(_ mesh: inout Skin, _ bone: Bone, at centre: V, width: Float, height: Float,
                       depth: Float, normal: V = right3, cloth: Paint, seam: Paint, thread: Paint, snap: Paint,
                       drape: ((V) -> V)? = nil) {
        let across = simd_normalize(simd_cross(up3, normal)), up = up3
        func base(_ x: Float, _ y: Float) -> V {
            let p = centre + across * x + up * y
            return drape?(p) ?? p
        }
        func at(_ v: Float, _ u: Float) -> V {
            let rounded = 0.88 + 0.12 * pow(sin(.pi * v), 0.35)
            let x = (u - 0.5) * width * rounded, y = (v - 0.5) * height
            let bulge = depth * pow(max(0, sin(.pi * u)), 0.6) * pow(max(0, sin(.pi * v)), 0.50)
            let pleat = depth * 0.12 * sin(u * 4 * .pi) * sin(.pi * v)
            return base(x, y) + normal * (0.0015 + bulge + pleat)
        }
        AerialRig.surface(&mesh, bone, cloth, rows: 26, sides: 28, closed: false, at: at)
        // Separate sides avoid a diagonal stitch across the pocket mouth.
        for u: Float in [0.03, 0.97] { sewn(&mesh, bone, (0...26).map { at(Float($0) / 26, u) }, seam: seam, thread: thread) }
        sewn(&mesh, bone, (0...28).map { at(0.03, Float($0) / 28) }, seam: seam, thread: thread)
        mesh.aerialTube(bone, seam, (0...28).map { at(0.94, Float($0) / 28) + normal * 0.001 }, radius: 0.0011, sides: 6)
        func flap(_ v: Float, _ u: Float) -> V {
            let x = (u - 0.5) * width * (0.97 - 0.06 * v)
            let y = height * 0.50 - height * 0.32 * v - height * 0.05 * sin(.pi * u) * v
            return base(x, y) + normal * (0.003 + depth * 0.53 * sin(.pi * v * 0.7) + 0.001 * sin(.pi * u))
        }
        AerialRig.surface(&mesh, bone, cloth, rows: 10, sides: 24, closed: false, at: flap)
        sewn(&mesh, bone, (0...24).map { flap(0.94, Float($0) / 24) }, seam: seam, thread: thread)
        let button = flap(0.68, 0.5) + normal * 0.0009
        mesh.ball(bone, snap, at: button, radii: V(0.0012, 0.0022, 0.0022),
                  rot: Skeleton.swing(from: right3, to: normal), rings: 8, sides: 12)
    }
}
