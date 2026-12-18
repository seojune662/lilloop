import CoreGraphics
import Foundation
import LoopCore
import simd

/// Small geometry and posing tools shared by the two handmade aerial rigs.
/// Materials and anatomical sculpture are original; contact coordinates are
/// shared with the existing hand and foot solvers.
enum AerialRig {
    /// Cubic Hermite interpolation keeps cheek, muscle and fabric profiles
    /// smooth without removing their measured landmarks.
    static func profile(_ keys: [(Float, Float)], _ x: Float) -> Float {
        guard let first = keys.first, let last = keys.last else { return 0 }
        if x <= first.0 { return first.1 }; if x >= last.0 { return last.1 }
        var i = 0
        while i < keys.count - 2, keys[i + 1].0 < x { i += 1 }
        let a = keys[i], b = keys[i + 1], before = keys[max(0, i - 1)], after = keys[min(keys.count - 1, i + 2)]
        let width = b.0 - a.0, t = (x - a.0) / width, t2 = t * t, t3 = t2 * t
        let m0 = (b.1 - before.1) / max(0.00001, b.0 - before.0) * width
        let m1 = (after.1 - a.1) / max(0.00001, after.0 - a.0) * width
        return (2 * t3 - 3 * t2 + 1) * a.1 + (t3 - 2 * t2 + t) * m0
            + (-2 * t3 + 3 * t2) * b.1 + (t3 - t2) * m1
    }

    static func surface(_ mesh: inout Skin, _ bone: Bone, _ paint: Paint,
                        rows: Int = 24, sides: Int = 40, closed: Bool = true, textured: Bool = true, at point: (Float, Float) -> V) {
        let columns = sides + 1
        var grid = [V](), points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
        for j in 0...rows { for i in 0...sides {
            grid.append(point(Float(j) / Float(rows), Float(closed && i == sides ? 0 : i) / Float(sides)))
        } }
        let centre = grid.reduce(V.zero, +) / Float(grid.count)
        var normals = [V](), facing: Float = 0
        for j in 0...rows { for i in 0...sides {
            let left = closed ? (i == 0 ? sides - 1 : i - 1) : max(0, i - 1)
            let right = closed ? (i == sides ? 1 : i + 1) : min(sides, i + 1)
            let du = grid[j * columns + right] - grid[j * columns + left]
            let dv = grid[min(rows, j + 1) * columns + i] - grid[max(0, j - 1) * columns + i]
            let n = simd_cross(dv, du)
            let unit = simd_length_squared(n) > 1e-21 ? simd_normalize(n) : (j == 0 ? up3 : -up3)
            normals.append(unit); facing += simd_dot(unit, grid[j * columns + i] - centre)
        } }
        for j in 0...rows { for i in 0...sides {
            let q = j * columns + i
            points.append((grid[q], normals[q] * (facing < 0 ? -1 : 1), textured ? UV(Float(i) / Float(sides), Float(j) / Float(rows)) : nil))
            if j < rows, i < sides {
                let a = UInt32(q), b = a + UInt32(columns)
                triangles += [a, a + 1, b, a + 1, b + 1, b]
            }
        } }
        mesh.add(bone, paint, points: points, triangles: triangles)
    }
    struct Section {
        var centre: V
        var width: Float
        var depth: Float
        init(_ y: Float, _ width: Float, _ depth: Float, x: Float = 0) {
            centre = V(x, y, 0); self.width = width; self.depth = depth
        }
    }

    static func sleeve(_ length: Float, _ upper: Float, _ lower: Float) -> [Section] {
        [Section(0.012, 0.001, 0.001), Section(0, upper, upper * 0.88),
         Section(-length * 0.18, upper * 1.025, upper * 0.95, x: 0.003),
         Section(-length * 0.38, upper * 1.02, upper * 0.98, x: 0.004),
         Section(-length * 0.67, lower * 1.14, lower * 1.05, x: 0.001),
         Section(-length * 0.85, lower * 1.01, lower * 0.95),
         Section(-length, lower, lower * 0.88), Section(-length - 0.004, 0.001, 0.001)]
    }

    typealias Limbs = (arm: Bone, fore: Bone, hand: Bone, thigh: Bone, calf: Bone, foot: Bone)
    static func limbs(_ side: Float) -> Limbs {
        side > 0 ? (.armL, .elbowL, .handL, .thighL, .calfL, .footL)
                 : (.armR, .elbowR, .handR, .thighR, .calfR, .footR)
    }

    /// Exact inverse of the heading rotation used by Skeleton. Inputs such
    /// as a tether remain in world axes even when the character turns.
    static func local(_ point: CGPoint, _ motion: LiveMotion) -> V {
        ry(Float(motion.heading)) * V(Float(point.x), Float(point.y), 0)
    }

    @discardableResult static func hand(
        _ sk: inout Skeleton, _ side: Float, _ target: V, _ amount: Float,
        pole: V = V(0.2, -0.3, 1), wrist: Rotation = eye3
    ) -> V {
        let b = limbs(side), w = sat(amount)
        guard w > 0.00001 else { return sk.origin(b.hand) }
        let start = sk.origin(b.arm)
        let oldPole = sk.origin(b.fore) - start
        let aim = mix3(oldPole, pole, w)
        let hit = sk.limb(b.arm, b.fore, from: start, to: mix3(sk.origin(b.hand), target, w), pole: aim)
        let old = sk.turn(b.hand), desired = sk.turn(b.fore) * wrist
        let q = simd_slerp(simd_quatf(old), simd_quatf(desired), w)
        sk.put(b.hand, at: hit.end, rot: Rotation(q))
        return hit.end
    }

    static func foot(
        _ sk: inout Skeleton, _ side: Float, _ target: V, _ amount: Float,
        pitch: Float = 0, pole: V = V(1, 0, 0)
    ) {
        let b = limbs(side), w = sat(amount)
        guard w > 0.00001 else { return }
        let from = sk.origin(b.thigh)
        let hit = sk.limb(b.thigh, b.calf, from: from, to: mix3(sk.origin(b.foot), target, w), pole: pole)
        sk.put(b.foot, at: hit.end, rot: sk.turn(b.foot) * rz(pitch * w))
    }

    /// Geometry made along +y, stretched only along its length. Unlike
    /// Skeleton.lay this is allowed to span a distant overhead anchor.
    static func link(_ sk: inout Skeleton, _ bone: Bone, _ a: V, _ b: V, width: Float = 1) {
        let d = b - a, length = simd_length(b - a)
        guard length > 0.00001, width > 0.00001 else { sk.hide(bone); return }
        sk.put(bone, at: a, rot: Skeleton.swing(from: up3, to: d), scale: V(width, length, width))
    }

    static func blink(_ t: Float, salt: Float = 0) -> Float {
        let phase = (t + salt).truncatingRemainder(dividingBy: 4.7)
        return ease((phase - 4.28) / 0.075) * (1 - ease((phase - 4.40) / 0.105))
    }

    static func fingeredHand(_ mesh: inout Skin, _ bone: Bone, _ paint: Paint, glove: Bool = false) {
        mesh.rod(bone, paint, from: V(0, 0.014, 0), to: V(0.002, -0.025, 0),
                 radius: 0.016, end: 0.019, sides: 10)
        mesh.ball(bone, paint, at: V(0.003, -0.025, 0), radii: V(0.022, 0.03, 0.013), rings: 7, sides: 12)
        for i in 0..<4 {
            let x = -0.014 + Float(i) * 0.01, length = i == 0 || i == 3 ? Float(0.026) : 0.032
            mesh.rod(bone, paint, from: V(x, -0.039, 0), to: V(x + 0.002, -0.039 - length, 0.005),
                     radius: glove ? 0.006 : 0.0048, end: glove ? 0.0053 : 0.0039, sides: 6)
        }
        mesh.rod(bone, paint, from: V(0.021, -0.017, 0), to: V(0.035, -0.038, 0.005),
                 radius: glove ? 0.008 : 0.006, end: 0.0048, sides: 7)
    }

    static func handDetail(_ mesh: inout Skin, _ bone: Bone, _ skin: Paint, seam: Paint, glove: Bool) {
        // Metacarpal tendons and palm creases stay on the hand, independent
        // of the knuckle curl used for the rope channel or tool grip.
        for i in 0..<4 {
            let x = -0.013 + Float(i) * 0.009
            mesh.aerialTube(bone, skin, [V(x * 0.45, -0.005, -0.011), V(x, -0.025, -0.014), V(x, -0.039, -0.011)],
                             radius: glove ? 0.0015 : 0.0007, sides: 6)
            if glove {
                mesh.ball(bone, skin, at: V(x, -0.036, -0.012), radii: V(0.0043, 0.005, 0.0025), rings: 8, sides: 12)
            }
        }
        let crease = [V(-0.015, -0.029, 0.012), V(-0.004, -0.033, 0.014), V(0.009, -0.029, 0.013)]
        mesh.aerialTube(bone, seam, crease, radius: glove ? 0.0007 : 0.0004, sides: 5)
    }

    private static let joints: [(Bone, Bone, [Bone], Float)] = [
        (.armL, .elbowL, [.cloth0, .cloth1, .cloth2], 0.166),
        (.armR, .elbowR, [.cloth3, .cloth4, .cloth5], 0.166),
        (.thighL, .calfL, [.cloth6, .cloth7, .cloth8], 0),
        (.thighR, .calfR, [.cloth9, .cloth10, .cloth11], 0),
    ]

    /// A connected five-ring fabric patch spans each bending elbow/knee.
    /// Three spare cloth joints carry its intermediate cross sections; it
    /// remains a continuous triangle surface rather than two capped tubes.
    static func jointCloth(_ mesh: inout Skin, _ cloth: Paint, jet: Bool) {
        let sides = 40
        for (index, joint) in joints.enumerated() {
            let (upper, lower, rings, armLength) = joint, knee = index >= 2
            let length = knee ? (jet ? Float(0.210) : 0.216) : armLength
            let span: Float = knee ? 0.032 : 0.025
            let radii: (Float, Float) = knee ? (jet ? (0.046, 0.047) : (0.033, 0.034))
                                                  : (jet ? (0.036, 0.037) : (0.024, 0.027))
            let first = UInt32(mesh.vertices.count)
            for row in 0..<5 {
                let t = Float(row) / 4, bone = row == 0 ? upper : row == 4 ? lower : rings[row - 1]
                let y: Float = row == 0 ? -length + span : row == 4 ? -span : 0
                var points = [(p: V, n: V, uv: UV?)]()
                for i in 0..<sides {
                    let u = Float(i) / Float(sides), a = u * 2 * Float.pi
                    let fold: Float = (jet ? 0.0018 : 0.0008) * sin(t * .pi) * cos(3 * a + 4 * t)
                    let r = mixf(radii.0, radii.1, t) + fold
                    points.append((V(r * cos(a), y, r * sin(a) * 0.94), V(cos(a), 0, sin(a)), UV(u, 0.35 + 0.3 * t)))
                }
                mesh.add(bone, cloth, points: points, triangles: [])
            }
            for row in 0..<4 { for i in 0..<sides {
                let a = first + UInt32(row * sides + i), b = first + UInt32(row * sides + (i + 1) % sides)
                let c = a + UInt32(sides), d = b + UInt32(sides)
                mesh.indices += [a, b, c, b, d, c]
            } }
        }
    }

    static func jointCloth(_ sk: inout Skeleton, jet: Bool) {
        for (index, joint) in joints.enumerated() {
            let (upper, lower, rings, armLength) = joint, knee = index >= 2
            let length = knee ? (jet ? Float(0.210) : 0.216) : armLength
            let span: Float = knee ? 0.032 : 0.025
            let a = sk.origin(upper) + sk.basis(upper) * V(0, -length + span, 0), b = sk.origin(lower)
            let c = sk.origin(lower) + sk.basis(lower) * V(0, -span, 0)
            let r0 = simd_quatf(sk.turn(upper)), r1 = simd_quatf(sk.turn(lower))
            for (i, bone) in rings.enumerated() {
                let t = Float(i + 1) / 4, s = 1 - t
                sk.set(bone, s * s * a + 2 * s * t * b + t * t * c, rot: Rotation(simd_slerp(r0, r1, t)),
                       gain: mixf(sk.brightness(upper), sk.brightness(lower), t))
            }
        }
    }
}

extension Skin {
    /// Closed, smoothly shaded cross sections. Section widths and depths
    /// are radii; square > 2 gives the soft corners of sewn equipment.
    mutating func aerialHull(
        _ bone: Bone, _ paint: Paint, _ keys: [AerialRig.Section],
        square: Float = 2, sides: Int = 18, area: (min: UV, max: UV)? = nil, folds: Float = 0
    ) {
        var sections = [AerialRig.Section]()
        guard keys.count > 1 else { return }
        // Dense interpolated rings round the deltoid, biceps, calf and hip;
        // the old sparse rings made each straight limb look like a cone.
        for j in 0..<(keys.count - 1) {
            let a = keys[j], b = keys[j + 1]
            let previous = keys[max(0, j - 1)], next = keys[min(keys.count - 1, j + 2)]
            for k in 0..<4 {
                let t = Float(k) / 4, t2 = t * t, t3 = t2 * t
                func curve(_ p: Float, _ x: Float, _ y: Float, _ n: Float) -> Float {
                    (2 * t3 - 3 * t2 + 1) * x + (t3 - 2 * t2 + t) * (y - p) * 0.5
                    + (-2 * t3 + 3 * t2) * y + (t3 - t2) * (n - x) * 0.5
                }
                var s = a
                s.centre = mix3(a.centre, b.centre, t)
                s.width = max(0.0002, curve(previous.width, a.width, b.width, next.width))
                s.depth = max(0.0002, curve(previous.depth, a.depth, b.depth, next.depth))
                sections.append(s)
            }
        }
        sections.append(keys.last!)
        guard sections.count > 1 else { return }
        let power = 2 / max(1, square)
        func signed(_ x: Float) -> Float { (x < 0 ? -1 : 1) * pow(abs(x), power) }
        func position(_ j: Int, _ theta: Float) -> V {
            let r = sections[j]
            let v = Float(j) / Float(sections.count - 1)
            let gather = pow(sin(.pi * v), 2) * (0.35 + 0.65 * AerialMaterials.bump(v - 0.74, 0.30))
            let crease = folds * gather * (0.60 * sin(r.centre.y * 170 + 3 * theta)
                                           + 0.4 * sin(r.centre.y * 290 - 4 * theta))
            return r.centre + V((r.width + crease) * signed(cos(theta)), 0, (r.depth + crease) * signed(sin(theta)))
        }
        var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
        for j in sections.indices {
            for i in 0..<sides {
                let theta = Float(i) * 2 * .pi / Float(sides), p = position(j, theta)
                let tangent = position(j, theta + 0.025) - position(j, theta - 0.025)
                let along = position(min(sections.count - 1, j + 1), theta) - position(max(0, j - 1), theta)
                var normal = simd_cross(tangent, along)
                if simd_dot(normal, p - sections[j].centre) < 0 { normal = -normal }
                if simd_length_squared(normal) < 1e-12 { normal = p - sections[j].centre }
                let uv = area.map { UV(mixf($0.min.x, $0.max.x, Float(i) / Float(sides)),
                                      mixf($0.min.y, $0.max.y, Float(j) / Float(sections.count - 1))) }
                points.append((p, normal, uv))
                if j + 1 < sections.count {
                    let a = UInt32(j * sides + i), b = UInt32(j * sides + (i + 1) % sides), row = UInt32(sides)
                    triangles += [a, b, a + row, b, b + row, a + row]
                }
            }
        }
        add(bone, paint, points: points, triangles: triangles)
    }

    /// Flat sewn webbing, with its thickness and side edges modeled. The
    /// original diagonal bands are cloth rather than round plastic tubes.
    mutating func aerialStrap(_ bone: Bone, _ paint: Paint, _ path: [V], width: Float, normal: V, edge: Paint) {
        guard path.count > 1 else { return }
        var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
        var edges = [[V](), [V]()]
        for j in path.indices {
            let along = path[min(path.count - 1, j + 1)] - path[max(0, j - 1)]
            let across = simd_normalize(simd_cross(normal, along))
            for i in 0..<4 {
                let side: Float = i == 0 || i == 3 ? -1 : 1
                let face: Float = i < 2 ? 1 : -1
                let p = path[j] + across * (side * width * 0.5) + normal * (face * 0.0013)
                points.append((p, face * normal, nil))
                if i < 2 { edges[i].append(p + normal * 0.0006) }
                if j + 1 < path.count {
                    let a = UInt32(j * 4 + i), b = UInt32(j * 4 + (i + 1) % 4)
                    triangles += [a, b, a + 4, b, b + 4, a + 4]
                }
            }
        }
        add(bone, paint, points: points, triangles: triangles)
        for e in edges { aerialTube(bone, edge, e, radius: 0.00065, sides: 6) }
    }

    mutating func aerialRing(
        _ bone: Bone, _ paint: Paint, at: V = .zero, radius: Float, tube: Float,
        rot: Rotation = eye3, squash: Float = 1, sides: Int = 22
    ) {
        let profile = (0...8).map { i -> (y: Float, r: Float) in
            let t = Float(i) * .pi / 4
            return (tube * sin(t), radius + tube * cos(t))
        }
        lathe(bone, paint, at: at, rot: rot, profile: profile, squash: squash, sides: sides)
    }

    /// A continuous parallel-transport tube: curved seams, hoses and the
    /// helical strands of the climbing rope have no disconnected beads.
    mutating func aerialTube(_ bone: Bone, _ paint: Paint, _ path: [V], radius: Float, sides: Int = 7) {
        guard path.count > 1 else { return }
        var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
        var across = front3
        for j in path.indices {
            var along = path[min(path.count - 1, j + 1)] - path[max(0, j - 1)]
            if simd_length_squared(along) < 1e-12 { along = up3 }
            along = simd_normalize(along)
            across -= along * simd_dot(along, across)
            if simd_length_squared(across) < 1e-8 { across = simd_cross(along, abs(along.y) < 0.9 ? up3 : right3) }
            across = simd_normalize(across)
            let other = simd_cross(along, across)
            for i in 0..<sides {
                let a = Float(i) * 2 * .pi / Float(sides)
                let normal = across * cos(a) + other * sin(a)
                points.append((path[j] + normal * radius, normal, nil))
                if j + 1 < path.count {
                    let a = UInt32(j * sides + i), b = UInt32(j * sides + (i + 1) % sides), row = UInt32(sides)
                    triangles += [a, b, a + row, b, b + row, a + row]
                }
            }
        }
        add(bone, paint, points: points, triangles: triangles)
        ball(bone, paint, at: path[0], radii: V(repeating: radius), rings: 4, sides: sides)
        ball(bone, paint, at: path[path.count - 1], radii: V(repeating: radius), rings: 4, sides: sides)
    }

    /// A two-sided, tapered strip with thickness, sewn along its edges.
    mutating func aerialRibbon(_ bone: Bone, _ cloth: Paint, edge: Paint, length: Float, width: Float) {
        aerialHull(bone, cloth, [
            .init(0.006, 0.001, 0.001), .init(0, 0.0025, width),
            .init(-length * 0.55, 0.002, width * 0.83),
            .init(-length * 0.94, 0.0018, width * 0.59), .init(-length, 0.001, 0.001),
        ], sides: 10)
        for sign: Float in [-1, 1] {
            aerialTube(bone, edge, [V(0, 0, sign * width), V(0, -length * 0.55, sign * width * 0.83),
                                    V(0, -length * 0.94, sign * width * 0.59)], radius: 0.0015, sides: 5)
        }
    }
}
