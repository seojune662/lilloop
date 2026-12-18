import Foundation
import simd

/// The jacket, wraps and ties are sewn over the existing biped. The
/// photographed hood and the two split-toe shoes stay independent.
struct NinjaJacket {
    let page: Int
    let swatches: Swatches

    private func thread(_ key: Int, _ light: Float = 1) -> Paint {
        swatches.paint(key, on: page, gloss: 0.07, light: light).finished(.woven)
    }

    private func twill(_ light: Float) -> Paint {
        Paint(page + 2, 0.5, 0.5, gloss: 0.07, light: light).finished(.woven)
    }

    private func leather(_ light: Float) -> Paint {
        Paint(page + 3, 0.5, 0.5, gloss: 0.16, light: light).finished(.rubber)
    }

    func build(_ mesh: inout Skin) {
        let binding = thread(8)
        let stitching = thread(9, 0.85)
        let depths: [(Float, Float)] = [
            (0, 0.046), (0.062, 0.059), (0.166, 0.072), (0.34, 0.084),
            (0.46, 0.082), (0.7, 0.068), (0.925, 0.071), (1, 0.065),
        ]
        let breadths: [(Float, Float)] = [
            (0, 0.052), (0.055, 0.070), (0.154, 0.122), (0.215, 0.130),
            (0.314, 0.117), (0.51, 0.109), (0.82, 0.094), (1, 0.096),
        ]
        func jacket(_ t: Float, _ phi: Float, lift: Float = 0) -> V {
            let c = cos(phi), s = sin(phi)
            let y = mixf(0.325, -0.014, t) - 0.017 * max(0, c) * (1 - ease(t / 0.25))
            let bunch = 1 - ease(abs(t - 0.745) / 0.22)
            let drape = sin(7.3 * phi + 8.6 * t) * 0.0013
            let crease = sin(47 * t + 3.6 * sin(3 * phi) - 3.5 * phi)
            let fold = drape + (0.00085 + 0.0029 * bunch) * crease
            let shoulder = 0.0026 * cos(10 * phi + 4 * t) * ease(t / 0.11) * (1 - ease(t / 0.6))
            let depth = AerialRig.profile(depths, t) + fold + shoulder + lift
            let width = AerialRig.profile(breadths, t) + fold + lift
            return V(0.006 + depth * c, y, width * s)
        }
        AerialRig.surface(&mesh, .trunk, twill(1.56), rows: 72, sides: 72) { t, u in
            jacket(t, (u - 0.5) * 2 * .pi)
        }
        // The dark under-collar turns into an overlapping inset at the throat.
        AerialRig.surface(&mesh, .trunk, twill(0.94), rows: 26, sides: 24, closed: false) { u, v in
            let t = u * 0.405
            return jacket(t, mixf(-1.13, 1.07, v) * (1 - u) + 0.09 * u, lift: 0.0018)
        }
        let rim = (0...60).map { jacket(0.008, Float($0) / 30 * .pi, lift: 0.0005) }
        mesh.aerialTube(.trunk, binding, rim, radius: 0.0038)
        for side: Float in [1, -1] {
            let outer = side < 0
            func lapel(_ u: Float, _ v: Float) -> V {
                let t = mixf(0.003, outer ? 0.85 : 0.394, u)
                let course = side * mixf(1.05, outer ? -0.67 : 0.065, pow(u, 0.85))
                let span = mixf(0.46, 0.29, ease(t / 0.2))
                let angle = course + (v - 0.5) * span
                let roll = (outer ? 0.0045 : 0.0028) + 0.0015 * sin(.pi * v)
                return jacket(t, angle, lift: roll)
            }
            AerialRig.surface(&mesh, .trunk, twill(outer ? 1.25 : 1.13), rows: 50, sides: 12,
                              closed: false, at: lapel)
            for v: Float in [0, 1] {
                let path = (0...50).map { lapel(Float($0) / 50, v) }
                mesh.aerialTube(.trunk, binding, path, radius: 0.0026)
                let top = path.map { $0 + V(0.0023, 0, 0.0004 * side) }
                mesh.aerialTube(.trunk, stitching, top, radius: 0.00056, sides: 5)
            }
            let seam = (0...30).map { i in
                jacket(mixf(0.04, 0.815, Float(i) / 30), 2.31 * side, lift: 0.00052)
            }
            mesh.aerialTube(.trunk, binding, seam, radius: 0.0012)
        }
        mesh.block(.pelvis, binding, radii: V(0.072, 0.063, 0.096), square: 1.32)
        for side: Float in [1, -1] {
            panel(&mesh, side)
            limbs(&mesh, side)
            headband(&mesh, side)
            shoe(&mesh, side)
        }
        sash(&mesh)
    }

    /// Two split panels, each with seven rows of independent drape.
    /// Turning from the waist progressively towards the raised thigh
    /// lets the slit open on a stride and fall shut on the next plant.
    private static func hem(_ side: Float, _ row: Int) -> Bone {
        Bone.cloth[(side > 0 ? 2 : 9) + row]
    }

    private func panel(_ mesh: inout Skin, _ side: Float) {
        func cut(_ t: Float, _ u: Float) -> V {
            let spread = ease(t) * 0.16
            let a = side * mixf(-0.15 + spread, .pi + 0.078 - spread, u)
            let folds = 0.0034 * sin(8 * a - 0.8 * t) + 0.0012 * cos(14 * a + 0.9 * t)
            let r = 0.078 + 0.015 * t + folds + 0.0024 * side * cos(a)
            let v = mixf(0.048, -0.073, t) + 0.012 * t * cos(2 * a + 1) * side
            return V(0.002 + r * cos(a), v, sin(a) * (r + 0.020))
        }
        let first = mesh.vertices.count
        AerialRig.surface(&mesh, .gear, twill(1.44), rows: 18, sides: 40, closed: false, at: cut)
        let edge = thread(8, 1.25)
        for u: Float in [0, 1] {
            mesh.aerialTube(.gear, edge, (0...18).map { cut(Float($0) / 18, u) }, radius: 0.0015)
        }
        mesh.aerialTube(.gear, edge, (0...40).map { cut(1, Float($0) / 40) }, radius: 0.0016)
        for i in first..<mesh.vertices.count {
            let p = mesh.vertices[i].point
            let t = sat((0.012 - p.y) / 0.076)
            let joint = Self.hem(side, Int((t * 6).rounded())).rawValue
            mesh.vertices[i].point.w = Float(joint)
            mesh.regions[joint].add(V(p.x, p.y, p.z))
        }
    }

    static func fit(_ sk: inout Skeleton) {
        let root = sk.origin(.gear)
        let basis = sk.turn(.gear)
        for side: Float in [1, -1] {
            let joint: Bone = side > 0 ? .thighL : .thighR
            let leg = basis.transpose * sk.turn(joint) * V(0, -1, 0)
            let angle = atan2(leg.x, max(0.02, -leg.y))
            let bias = min(1, abs(angle))
            for j in 0...6 {
                let t = Float(j) / 6
                let turn = basis * rz(angle * (0.45 * t))
                let drift = V(leg.x * 0.035, bias * 0.006, side * bias * 0.012)
                sk.set(hem(side, j), root + basis * drift * t, rot: turn)
            }
        }
    }

    private func sash(_ mesh: inout Skin) {
        let braid = thread(10)
        let cloth = thread(11)
        func belt(_ v: Float, _ phi: Float) -> V {
            let y = mixf(0.061, 0.013, v) + 0.003 * sin(phi * 3 + v)
            let fold = 0.002 * sin(16 * v + cos(4 * phi + v))
            let r = 0.083 + 0.008 * v + fold
            return V(0.002 + cos(phi) * r, y, sin(phi) * (r + 0.017))
        }
        AerialRig.surface(&mesh, .gear, cloth, rows: 20, sides: 60, textured: false) { v, u in
            belt(v, u * 2 * .pi)
        }
        for v: Float in [0.04, 0.96] {
            let border = (0...60).map { belt(v, Float($0) / 30 * .pi) }
            mesh.aerialTube(.gear, braid, border, radius: 0.0017)
        }
        let middle = (0...66).map { i -> V in
            let a = Float(i) / 33 * .pi
            return belt(0.55 + sin(a + 1) * 0.20, a) + V(cos(a), 0, sin(a)) * 0.0023
        }
        mesh.aerialTube(.gear, thread(12), middle, radius: 0.0033)
        let knot = V(0.075, 0.036, 0.063)
        for side: Float in [-1, 1] {
            mesh.block(.gear, thread(12), at: knot + V(0, 0.005 * side, side * 0.008),
                       radii: V(0.019, 0.011, 0.024), rot: rx(-0.48 * side) * ry(0.49), square: 1.68)
            func strand(_ t: Float, _ a: Float) -> V {
                let spread = t * (side > 0 ? 0.127 : 0.087)
                let radius = 0.0127 - 0.003 * t
                let x = 0.079 + 0.021 * t + 0.005 * sin(t * 4 + side) + 0.003 * cos(a)
                let y = 0.035 - spread + 0.0045 * sin(a) * t
                let z = 0.061 + 0.021 * side * t + radius * sin(a)
                return V(x, y, z)
            }
            AerialRig.surface(&mesh, .gear, cloth, rows: 22, sides: 16, textured: false) { v, u in
                strand(v, u * 2 * .pi)
            }
            for sign: Float in [-1, 1] {
                let path = (0...22).map { strand(Float($0) / 22, sign * 1.38) }
                mesh.aerialTube(.gear, braid, path, radius: 0.00096)
            }
            let wrap = (0...28).map { i -> V in
                let u = Float(i) / 28 * .pi
                return knot + V(0.022 * sin(u), 0.017 * cos(u), side * 0.004 + 0.007 * cos(u))
            }
            mesh.aerialTube(.gear, braid, wrap, radius: 0.0038)
        }
    }

    private func limbs(_ mesh: inout Skin, _ side: Float) {
        let b = AerialRig.limbs(side)
        let stitch = thread(14)
        let sleeve = SuitLimb(b.arm, 0.166, 0.051, 0.034, side: side,
                              fullness: 0.004, squash: 0.94, pleat: 0.0025)
        let arm = SuitLimb(b.fore, 0.161, 0.034, 0.022, side: side, fullness: 0.004, pleat: 0.0011)
        let leg = SuitLimb(b.thigh, 0.223, 0.059, 0.044, side: side,
                           fullness: 0.010, squash: 0.94, pleat: 0.0039, offset: 0.004)
        let shin = SuitLimb(b.calf, 0.221, 0.045, 0.029, side: side,
                            fullness: 0.003, squash: 0.90, pleat: 0.0015, offset: -0.006)
        sleeve.build(&mesh, fabric: twill(1.33), thread: stitch)
        arm.build(&mesh, fabric: leather(0.82), thread: stitch)
        leg.build(&mesh, fabric: twill(1.32), thread: stitch)
        shin.build(&mesh, fabric: leather(0.72), thread: stitch)
        // The padded yoke slopes inward into the back and rests a little
        // above the cap of the undersleeve, including at full extension.
        func yoke(_ t: Float, _ a: Float) -> V {
            let s = sin(a), c = cos(a)
            let u = min(1, t / 0.922)
            let radius = 0.058 + 0.002 * sin(a * 5 + t * 3) - 0.003 * u
            let cap = sqrt(max(0.00001, 1 - pow(max(0, (0.48 - u) / 0.48), 2)))
            let lip = ease((t - 0.922) / 0.078)
            let r = (radius - 0.014 * lip) * cap
            let x = r * c + 0.001
            let y = 0.052 - 0.119 * u - 0.009 * side * s * cap + 0.002 * lip
            let z = 0.99 * r * s - 0.010 * side * (1 - ease(u * 1.9))
            return V(x, y, z)
        }
        AerialRig.surface(&mesh, b.arm, twill(1.63), rows: 36, sides: 42) { t, u in
            yoke(t, (u - 0.5) * 2 * .pi)
        }
        for t: Float in [0.855, 0.908] {
            let path = (0...52).map { yoke(t, Float($0) / 26 * .pi) }
            mesh.aerialTube(b.arm, t > 0.9 ? thread(8) : thread(9, 0.76),
                            path, radius: t > 0.9 ? 0.0029 : 0.00075)
        }
        // Overlapping leather strips taper with the shin and the forearm.
        for (base, n) in [(arm, 5), (shin, 6)] {
            let interval = 0.74 / Float(n)
            for i in 0..<n {
                let t = 0.19 + Float(i) * interval
                let leatherBand = leather(i.isMultiple(of: 2) ? 0.84 : 0.76)
                base.band(&mesh, from: t, to: t + interval + 0.019, fabric: leatherBand,
                          roll: 0.00135, bias: 0.044, bulge: 0.0013, textured: true)
            }
            base.band(&mesh, from: 0.911, to: 0.997, fabric: thread(13), roll: 0.0019)
        }
        sleeve.band(&mesh, from: 0.89, to: 1, fabric: twill(1.14), roll: 0.0016, textured: true)
        leg.band(&mesh, from: 0.88, to: 1.02, fabric: twill(1.26), bias: 0.031, textured: true)
        glove(&mesh, b.hand, side)
    }

    private func glove(_ mesh: inout Skin, _ hand: Bone, _ side: Float) {
        let palm = thread(13)
        let gusset = thread(15)
        mesh.block(hand, palm, at: V(0.003, -0.019, 0), radii: V(0.024, 0.029, 0.014),
                   rot: rz(-0.05), square: 1.5)
        mesh.block(hand, gusset, at: V(0, -0.016, side * 0.012), radii: V(0.019, 0.017, 0.004), square: 1.8)
        for i in 0..<4 {
            let x = Float(i) * 0.0112 - 0.016
            let y = -0.036 + 0.004 * abs(x / 0.016)
            let length: Float = [0.027, 0.033, 0.036, 0.033][i]
            let bend = Float(4 - i) * 0.003
            let a = V(x, y, 0), b = V(x + 0.001, y - length * 0.58, -side * bend * 0.34)
            let c = V(x + 0.002, y - length, -side * (0.004 + bend))
            mesh.rod(PoleGlove.proximal(side), palm, from: a, to: b, radius: 0.0064, end: 0.00565, sides: 10)
            mesh.rod(PoleGlove.distal(side), palm, from: b, to: c, radius: 0.0058, end: 0.0051, sides: 10)
            mesh.ball(hand, gusset, at: a + V(0, 0.003, side * 0.007),
                      radii: V(0.0048, 0.007, 0.0036), rings: 6, sides: 9)
        }
        let thumb = V(0.026, -0.024, -side * 0.011)
        mesh.rod(hand, palm, from: V(0.012, -0.012, -side * 0.004), to: thumb,
                 radius: 0.011, end: 0.008, sides: 12)
        mesh.rod(hand, palm, from: thumb, to: V(0.030, -0.039, -side * 0.017),
                 radius: 0.008, end: 0.0066, sides: 12)
    }

    /// The split at the toe runs through the upper. A common low,
    /// flexible sole gives both toe boxes the same point of contact.
    private func shoe(_ mesh: inout Skin, _ side: Float) {
        let b: Bone = side > 0 ? .footL : .footR
        let sole = thread(13, 0.68).finished(.rubber)
        let top = twill(1.18)
        let seam = thread(14)
        let ball = thread(15)
        let width: [(Float, Float)] = [
            (0, 0.001), (0.035, 0.022), (0.112, 0.033), (0.24, 0.034),
            (0.47, 0.032), (0.72, 0.037), (0.86, 0.035), (0.96, 0.022), (1, 0.001),
        ]
        let height: [(Float, Float)] = [
            (0, -0.047), (0.085, -0.020), (0.254, 0.008), (0.45, -0.004),
            (0.72, -0.031), (0.90, -0.038), (1, -0.051),
        ]
        func section(_ t: Float, _ a: Float, _ outsole: Bool) -> V {
            let x = mixf(-0.048, 0.138, t)
            let w = AerialRig.profile(width, t) * (outsole ? 1 : 0.957)
            let roll = 0.012 * ease((t - 0.802) / 0.205) + 0.004 * (1 - ease(t / 0.118))
            let low: Float = (outsole ? -0.078 : -0.072) + roll
            let high = outsole ? low + 0.011 : AerialRig.profile(height, t)
            let s = sin(a), c = cos(a)
            let z = copysign(pow(abs(s), 0.71), s) * w
            let v = 0.5 + 0.5 * copysign(pow(abs(c), 0.71), c)
            let cleft = 1 - ease(abs(z + 0.008 * side) / 0.005)
            let dip = outsole ? 0 : cleft * 0.015 * v * ease((t - 0.68) / 0.17)
            return V(x, mixf(low, high, v) - dip, z)
        }
        for isSole in [true, false] {
            AerialRig.surface(&mesh, b, isSole ? sole : top, rows: 44, sides: 54, textured: !isSole) { t, u in
                section(t, (u - 0.5) * 2 * .pi, isSole)
            }
        }
        for sign: Float in [-1, 1] {
            let welt = (0...44).map { section(Float($0) / 44, sign * 1.21, true) }
            mesh.aerialTube(b, seam, welt, radius: 0.0014, sides: 6)
            let stitch = (0...27).map { section(0.27 + Float($0) * 0.022, sign * 0.88, false) }
            mesh.aerialTube(b, ball, stitch, radius: 0.0013, sides: 6)
        }
        let collar = SuitLimb(b, 0.045, 0.034, 0.033, side: side, fullness: 0.0015,
                              squash: 0.95, pleat: 0.001)
        collar.build(&mesh, fabric: twill(1.16), thread: seam)
        collar.band(&mesh, from: -0.21, to: 0.065, fabric: ball)
        collar.band(&mesh, from: 0.11, to: 0.34, fabric: thread(8, 0.89), bias: -0.12)
        for t: Float in [0.46, 0.526, 0.592] {
            let path = (0...18).map { i in section(t, mixf(-0.94, 0.94, Float(i) / 18), false) }
            mesh.aerialTube(b, ball, path, radius: 0.0022, sides: 7)
        }
    }

    private func headband(_ mesh: inout Skin, _ side: Float) {
        let joint: Bone = side > 0 ? .cloth0 : .cloth1
        func ribbon(_ t: Float, _ a: Float) -> V {
            let x = -t * (side > 0 ? 0.114 : 0.15) + 0.006 * cos(a) * t * t
            let y = sin(4 * t + 0.7 * side) * 0.009 + cos(a) * (0.014 - 0.006 * t)
            let z = sin(a) * 0.0025 + side * (t * t * 0.01 + 0.004 * cos(a) * sin(7 * t))
            return V(x, y, z)
        }
        AerialRig.surface(&mesh, joint, twill(0.86), rows: 30, sides: 18) { t, u in
            ribbon(t, 2 * .pi * u)
        }
        for a: Float in [0, .pi] {
            let line = (0...30).map { ribbon(Float($0) / 30, a) }
            mesh.aerialTube(joint, thread(15), line, radius: 0.00076, sides: 5)
        }
    }
}
