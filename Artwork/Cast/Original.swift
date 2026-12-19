import CoreGraphics
import Foundation
import LoopCore
import simd

/// The player's own character, from a crawling baby to old age and in each
/// of its looks: what it has besides the rig, and how each of its turns
/// (LoopCore/Antics/Original.swift) looks. See Cast.swift.
struct OriginalCast: CastMember {
    let stage: Stage
    let look: Look
    func direct(_ m: inout LiveMotion) {
        defer { directTouchAndRest(&m) }
        if let a = Take(m) {
            let focus = CGFloat(a.w * a.during(0.04, 0.96, soft: 0.13))
            if a.name == "toyCar" && stage == .toddler {
                m.touch = max(m.touch, focus)
                m.touchAt = CGPoint(x: cos(m.heading) * 0.32, y: 0.09)
            } else if a.name == "sleepyEyes" {
                m.tired = max(m.tired, focus)
                m.gaze -= 0.31 * focus
                m.load += 0.11 * focus
            }
        }
        guard stage == .toddler, let a = Take(m), a.name == "blocks" else { return }
        // Bend the knees and bring the shoulders over the blocks before reaching.
        let low = a.during(0.07, 0.90, soft: 0.08) * a.w
        m.touch = max(m.touch, CGFloat(low))
        m.touchAt = CGPoint(x: cos(m.heading) * 0.28, y: 0.05)
    }
    func build(_ mesh: inout Skin, paint: Int) {
        buildIndividuality(&mesh, page: paint)
        buildToys(&mesh, page: paint)
        // As a baby, Tripo's whole model crawls on the rig (CastFigure),
        // for every look; the toys stay ours.
        if let whole = babyModel, let rig = CastFigure.crawler(look: look) {
            CastFigure.dressCrawler(&mesh, whole, rest: rig.pose(LiveMotion(), view: .wall))
        }
    }
    /// The whole model this member wears, only as a baby.
    private var babyModel: CastFigure.Whole? { stage == .baby ? CastFigure.whole(.original) : nil }
    func finish(_ sk: inout Skeleton, _ m: LiveMotion) {
        finishIndividuality(&sk, m)
        if let take = Take(m), take.w > 0.0005 { play(&sk, take) }
    }
}

// MARK: - Personal prop work
extension OriginalCast {
    private static let individualityColors = Swatches([
        0xE6C992, 0x426B73, 0x70AEB3, 0x628A41, 0xAC753E, 0xF3EFE0, 0x4D392C, 0xCF7861,
        0x9CE4FB, 0xFFFDF5, 0xF8C345, 0xEC5342, 0x277998, 0x363647, 0xAA8DDC, 0x87E6C7,
    ])
    func pages() -> [CGImage] { [Self.individualityColors.page(), babyModel?.page].compactMap { $0 } }

    /// Keep all facial details together as the head turns.
    private func individualityLook(_ sk: inout Skeleton, pitch: Float, yaw: Float = 0, w: Float) {
        sk.move([.head, .earL, .earR, .nose], turn: ry(yaw * w) * rz(pitch * w), about: sk.origin(.head))
    }

    /// Solve the reach with the rig's actual segment lengths.
    @discardableResult private func individualityHand(
        _ sk: inout Skeleton, near: Bool, to target: V, w: Float, angle: Float = 0
    ) -> V {
        let upper: Bone = near ? .armL : .armR, lower: Bone = near ? .elbowL : .elbowR
        let hand: Bone = near ? .handL : .handR
        let old = sk.origin(hand), oldTurn = sk.turn(hand)
        let goal = mix3(old, target, sat(w))
        let shoulder = sk.origin(upper)
        let bend = sk.origin(lower) - (shoulder + old) * 0.5
        let pole = simd_length_squared(bend) > 1e-8 ? simd_normalize(bend) : V(-1, 0, near ? 0.2 : -0.2)
        let reach = sk.limb(upper, lower, from: shoulder, to: goal, pole: pole)
        let end = reach.end
        sk.put(hand, at: end, rot: rz(angle * w) * oldTurn)
        return end
    }

    /// Tripo's baby's hand to its face: the wrist at `at` in the head's
    /// axes, the fingers up the face and the palm on it.
    private func faceHand(_ sk: inout Skeleton, near: Bool, at: V, w: Float) {
        guard w > 0.0005 else { return }
        let hand: Bone = near ? .handL : .handR
        let was = sk.turn(hand)
        let end = individualityHand(&sk, near: near, to: sk.point(.head, at), w: w)
        // Planted, the hand's fingers point ahead and its palm down: turn
        // ahead to the head's up and down to its face.
        let head = sk.turn(.head)
        let up = head.columns.1, ahead = head.columns.0
        let onto = Rotation(columns: (up, ahead, simd_cross(up, ahead)))
        sk.put(hand, at: end, rot: Rotation(simd_slerp(simd_quatf(was), simd_quatf(onto * was), sat(w))))
    }

    private func buildIndividuality(_ mesh: inout Skin, page: Int) {
        func ink(_ n: Int, gloss: Float = 0) -> Paint { Self.individualityColors.paint(n, on: page, gloss: gloss) }

        // A rolling rattle for a crawling baby, blocks for a toddler, and a notebook thereafter.
        mesh.rod(.prop0, ink(4), from: V(-0.06, 0, 0), to: V(0.06, 0, 0), radius: 0.009)
        for x: Float in [-0.06, 0.06] {
            mesh.ball(.prop0, ink(x < 0 ? 2 : 7), at: V(x, 0, 0), radii: V(repeating: 0.033))
            // An off-centre spot on each bead makes the roll readable.
            let outer = x + (x < 0 ? -0.029 : 0.029)
            mesh.ball(.prop0, ink(10), at: V(outer, 0.013, 0), radii: V(0.005, 0.011, 0.011))
        }
        for (i, bone) in [Bone.prop1, .prop2, .prop3].enumerated() {
            mesh.box(bone, ink(i == 0 ? 2 : i == 1 ? 0 : 7), size: V(repeating: 0.075))
            mesh.box(bone, ink(5), at: V(0, 0, 0.038), size: V(0.032, 0.032, 0.001))
        }
        mesh.box(.prop4, ink(1), size: V(0.19, 0.015, 0.15))
        mesh.box(.prop4, ink(5), at: V(0, 0.010, 0), size: V(0.18, 0.006, 0.14))
        for k in 0..<5 {
            mesh.rod(
                .prop4, ink(2), from: V(-0.07, 0.014, -0.05 + Float(k) * 0.022),
                to: V(0.07, 0.014, -0.05 + Float(k) * 0.022), radius: 0.001, sides: 5)
        }
        mesh.rod(.prop5, ink(0), from: V(0, -0.07, 0), to: V(0, 0.05, 0), radius: 0.005)
        mesh.rod(.prop5, ink(6), from: V(0, -0.07, 0), to: V(0, -0.085, 0), radius: 0.004, end: 0.001)
        for (i, bone) in [Bone.prop6, .prop7, .prop8].enumerated() {
            mesh.rod(bone, ink(6), from: V(-0.025, 0, 0), to: V(0.025, 0, Float(i % 2) * 0.018), radius: 0.0015)
        }

        // A separate cover closes around the pages; the ribbon remains visible at the fore edge.
        mesh.box(.prop9, ink(1), at: V(0, 0, 0.075), size: V(0.19, 0.010, 0.15))
        mesh.box(.prop10, ink(7), at: V(0, 0, -0.03), size: V(0.018, 0.003, 0.12))
        mesh.rod(.prop10, ink(0), from: V(-0.005, 0.002, -0.085), to: V(0.005, 0.002, -0.085), radius: 0.002)

    }

    private func finishIndividuality(_ sk: inout Skeleton, _ m: LiveMotion) {
        defer { finishTouchAndRest(&sk, m) }
        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        guard a.name == "rattle" || a.name == "blocks" || a.name == "sketch" else { return }
        // The baby keeps all three other supports on the ground; no standing or seated adult poses.
        let work = a.during(0.05, 0.94, soft: 0.10)
        if a.name == "rattle", stage == .baby {
            let phase = 6 * Float.pi * a.ramp(0.14, 0.87)
            let tap = 0.5 - 0.5 * cos(phase)
            let start = sk.origin(near ? .handL : .handR)
            // The beads roll as two wheels about the handle. Keep their
            // centres one radius off the floor, even as the toy appears.
            let axle = ry(-side * 0.92)
            let travel: Float = 0.108 * tap
            let toy = V(start.x + 0.083, 0.033 * work * w, start.z + side * 0.04)
                + axle * V(0, 0, -side * travel)
            sk.put(.prop0, at: toy, rot: axle * rx(-side * travel / 0.033), scale: work * w)
            let grasp = toy - axle * V(0.038, 0, 0) + V(-0.01, 0.032, side * 0.018)
            individualityHand(&sk, near: near, to: grasp, w: work * w * (1 - 0.42 * tap))
            individualityLook(&sk, pitch: -0.10 * work, yaw: 0.10 * sin(a.t * 3), w: w)
        } else if a.name == "blocks", stage == .toddler {
            let floor = V(0.24, 0.04, side * 0.04)
            individualityLook(&sk, pitch: -0.35 * work, w: w)
            let restingHand = sk.origin(near ? .handL : .handR)
            var hand = restingHand
            for (i, bone) in [Bone.prop1, .prop2, .prop3].enumerated() {
                let f = Float(i), pick = a.ramp(0.12 + f * 0.22, 0.18 + f * 0.22),
                    place = a.ramp(0.22 + f * 0.22, 0.30 + f * 0.22)
                let start = floor + V(0.03 + f * 0.09, 0, side * 0.07), end = floor + V(0, f * 0.075, 0)
                let bridge = mix3(start, end, pick) + V(0, 0.12 * sin(.pi * pick), 0)
                let at = mix3(bridge, end, place)
                sk.put(bone, at: at, rot: ry(0.15 * (1 - place)), scale: work * w)
                // Release this block before reaching for the next one.
                // The old selection cut straight between two distant targets
                // at u = 0.32 and 0.54, then cut back after the last placement.
                let reach = a.ramp(i == 0 ? 0.06 : 0.08 + f * 0.22, 0.12 + f * 0.22)
                hand = mix3(hand, at + V(0, 0.045, 0), reach)
            }
            hand = mix3(hand, restingHand, a.ramp(0.74, 0.82))
            individualityHand(&sk, near: near, to: hand, w: work * w)
        } else if a.name == "sketch", stage != .baby && stage != .toddler {
            let notebook = sk.origin(.trunk) + V(0.18, 0.10, side * 0.04)
            let paper = rz(-0.10) * rx(side * 0.65)
            individualityLook(&sk, pitch: -0.35 * work, w: w)
            sk.put(.prop4, at: notebook, rot: paper, scale: work * w)
            individualityHand(&sk, near: !near, to: notebook + paper * V(-0.05, 0, -side * 0.065), w: work * w)
            let phase = a.t * 7
            let tip = notebook + paper * V(0.025 * sin(phase), 0.018, 0.03 * cos(phase * 0.6))
            let hand = individualityHand(&sk, near: near, to: tip + V(0.015, 0.065, side * 0.015), w: work * w)
            sk.put(.prop5, at: hand, rot: rz(-0.22), scale: work * w)
            for (i, bone) in [Bone.prop6, .prop7, .prop8].enumerated() {
                sk.put(
                    bone, at: notebook + paper * V(-0.025 + Float(i) * 0.025, 0.015, Float(i - 1) * 0.023),
                    rot: paper * ry(Float(i) * 0.8),
                    scale: work * w * a.ramp(0.25 + Float(i) * 0.16, 0.38 + Float(i) * 0.16))
            }
            individualityLook(&sk, pitch: 0.12 * a.during(0.81, 0.91), w: w)
        }

    }
}

// MARK: - Touch responses and quiet moments
extension OriginalCast {
    private func finishTouchAndRest(_ sk: inout Skeleton, _ m: LiveMotion) {
        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        let work = a.during(0.05, 0.93, soft: 0.10)
        switch a.name {
        case "peekaboo" where stage == .baby:
            // One palm stays planted, as do both knees, while the nearer hand hides one eye.
            let hide = a.ramp(0.10, 0.29) * (1 - a.ramp(0.63, 0.80))
            let peep = a.during(0.34, 0.70) * (0.5 + 0.5 * sin(a.t * 5))
            individualityLook(&sk, pitch: -0.09 * hide, yaw: side * (0.12 * peep - 0.08 * hide), w: w)
            if babyModel != nil {
                // Tripo's baby: the palm over the near eye, fingers up, and
                // a little way off it to peep round.
                faceHand(&sk, near: near, at: V(0.152, 0.03, side * (0.045 + 0.03 * peep)), w: hide * w)
            } else {
                let cheek = sk.point(.head, V(0.17, 0.055, side * (0.12 + 0.025 * peep)))
                individualityHand(&sk, near: near, to: cheek, w: hide * w, angle: 0.9 * hide)
            }
            sk.swivel(.head, rx(side * 0.07 * sin(a.t * 4) * peep * w))
        case "blockHug" where stage == .toddler:
            let lift = a.ramp(0.22, 0.39) * (1 - a.ramp(0.70, 0.86))
            let floor = V(0.26, 0.04, side * 0.055)
            let chest = sk.point(.trunk, V(0.18, 0.14, side * 0.025))
            let block = mix3(floor, chest, lift)
            let cuddle = a.during(0.41, 0.68)
            var palms = [V]()
            for front in [true, false] {
                let z: Float = front ? 1 : -1
                palms.append(
                    individualityHand(
                        &sk, near: front, to: block + V(0, 0.01, z * 0.048),
                        w: a.during(0.12, 0.89) * w, angle: -z * 0.18 * cuddle))
            }
            let grip = a.ramp(0.14, 0.22) * (1 - a.ramp(0.86, 0.93))
            let carried = (palms[0] + palms[1]) * 0.5 - V(0, 0.01, 0)
            sk.put(.prop2, at: mix3(block, carried, grip), rot: ry(0.18 * cuddle), scale: work * w)
            individualityLook(&sk, pitch: -0.20 * work, yaw: -side * 0.22 * cuddle, w: w)
        case "pageMark" where stage != .baby && stage != .toddler:
            let opened = a.during(0.12, 0.64)
            let insert = a.ramp(0.25, 0.50)
            let close = a.ramp(0.58, 0.75)
            let paper = rz(-0.12) * rx(side * 0.65)
            let target = sk.point(.trunk, V(0.19, 0.13, -side * 0.025))
            let off = individualityHand(&sk, near: !near, to: target, w: work * w)
            let book = off + paper * V(0.035, 0.008, side * 0.05)
            sk.put(.prop4, at: book, rot: paper, scale: work * w)
            sk.put(
                .prop9, at: book + paper * V(0, 0.017, -0.075),
                rot: paper * rx(-1.20 * opened * (1 - close)), scale: work * w)
            let ribbon = book + paper * V(0.035, 0.018, 0.09 - 0.08 * insert)
            sk.put(.prop10, at: ribbon, rot: paper, scale: work * w)
            let palm = mix3(ribbon + V(0, 0.035, side * 0.01), book + paper * V(0, 0.04, 0.035), close)
            individualityHand(&sk, near: near, to: palm, w: work * w)
            individualityLook(&sk, pitch: -0.26 * (1 - close), yaw: side * 0.15 * close, w: w)
        default: break
        }

    }
    private func directTouchAndRest(_ m: inout LiveMotion) {

        guard let a = Take(m) else { return }
        if a.name == "blockHug", stage == .toddler {
            let pick = a.during(0.07, 0.28) + a.during(0.76, 0.92)
            m.touch = max(m.touch, CGFloat(sat(pick) * a.w))
            m.touchAt = CGPoint(x: cos(m.heading) * 0.26, y: 0.05)
        } else if a.name == "pageMark", stage != .baby && stage != .toddler {
            m.gaze -= CGFloat(0.25 * a.during(0.10, 0.68) * a.w)
        }

    }
}

// MARK: - Play across the life stages

extension OriginalCast {
    private func buildToys(_ mesh: inout Skin, page: Int) {
        func ink(_ i: Int, gloss: Float = 0) -> Paint {
            Self.individualityColors.paint(i, on: page, gloss: gloss)
        }
        func fold(_ bone: Bone, _ color: Int, _ p: V, _ q: V, _ r: V) {
            let n = simd_normalize(simd_cross(q - p, r - p))
            for s: Float in [-1, 1] {
                mesh.add(
                    bone, ink(color), points: [(p, n * s, nil), (q, n * s, nil), (r, n * s, nil)],
                    triangles: s > 0 ? [0, 1, 2] : [0, 2, 1])
            }
        }
        for (i, bone) in [Bone.prop11, .prop12, .prop13].enumerated() {
            // The empty centres let the actual desktop show through the rims.
            let colors = [12, 14, 2]
            for j in 0..<20 {
                func edge(_ k: Int) -> V {
                    let angle = Float(k) * .pi / 10
                    return V(cos(angle) * 0.042, sin(angle) * 0.042, 0)
                }
                mesh.rod(
                    bone, ink(j < 6 ? 9 : colors[i], gloss: 0.6), from: edge(j), to: edge(j + 1),
                    radius: 0.006, rounded: false, sides: 6)
            }
            mesh.ball(bone, ink(9), at: V(-0.02, 0.02, 0), radii: V(0.006, 0.009, 0.004), rings: 5, sides: 7)
        }
        mesh.rod(.prop14, ink(4), from: V(0, -0.048, 0), to: V(0, 0.164, 0), radius: 0.007)
        for i in 0..<4 {
            let turn = rz(Float(i) * .pi / 2)
            let tip = turn * V(0.096, 0.085, 0)
            let corner = turn * V(0, 0.085, -0.015)
            let lip = turn * V(-0.024, 0.028, 0.023)
            fold(.prop15, [11, 10, 12, 15][i], .zero, tip, corner)
            fold(.prop15, [7, 0, 8, 3][i], .zero, corner, lip)
        }
        mesh.ball(.prop15, ink(10, gloss: 0.45), radii: V(0.018, 0.018, 0.027))
        if stage == .baby || stage == .toddler {
            // A palm-sized tin roadster. The glass sits underneath the
            // roof and pillars. The body clears both pairs of turning wheels.
            let red = ink(11, gloss: 0.76).finished(.enamel)
            let cream = ink(9, gloss: 0.45).finished(.enamel)
            let glass = ink(1, gloss: 0.62).finished(.glass)
            let tyre = ink(13).finished(.rubber)
            let chrome = ink(9, gloss: 0.85).finished(.metal)
            let amber = ink(10, gloss: 0.73).finished(.glass)
            mesh.block(.prop16, red, radii: V(0.101, 0.025, 0.044), square: 4, sides: 24)
            mesh.block(.prop16, glass, at: V(-0.014, 0.033, 0), radii: V(0.057, 0.032, 0.040),
                       square: 2.35, sides: 24)
            mesh.block(.prop16, cream, at: V(-0.015, 0.060, 0), radii: V(0.048, 0.009, 0.034), square: 2.5)
            mesh.block(.prop16, red, at: V(0.062, 0.019, 0), radii: V(0.031, 0.011, 0.032))
            mesh.block(.prop16, tyre, at: V(0.1, 0.004, 0), radii: V(0.003, 0.011, 0.021))
            for k in -2...2 {
                let z = 0.007 * Float(k)
                mesh.rod(.prop16, chrome, from: V(0.103, -0.004, z), to: V(0.103, 0.012, z), radius: 0.001, sides: 5)
            }
            for s: Float in [-1, 1] {
                mesh.block(.prop16, chrome, at: V(0.101 * s, -0.013, 0), radii: V(0.006, 0.006, 0.045))
                mesh.ball(.prop16, amber, at: V(0.098, 0.009, 0.03 * s), radii: V(0.006, 0.009, 0.009))
                mesh.rod(.prop16, red, from: V(-0.028, 0.016, 0.040 * s), to: V(-0.028, 0.061, 0.031 * s), radius: 0.004)
                mesh.rod(.prop16, red, from: V(0.036, 0.016, 0.033 * s), to: V(0.020, 0.058, 0.025 * s), radius: 0.004)
                mesh.block(.prop16, cream, at: V(0, 0.010, 0.044 * s), radii: V(0.09, 0.002, 0.002))
                mesh.rod(.prop16, chrome, from: V(-0.016, 0.002, s * 0.045), to: V(-0.004, 0.002, s * 0.045),
                         radius: 0.002)
            }
            for bone in [Bone.prop17, .prop18] {
                mesh.rod(bone, tyre, from: V(0, 0, -0.052), to: V(0, 0, 0.052), radius: 0.007)
                for s: Float in [-1, 1] {
                    let pos = V(0, 0, s * 0.052)
                    let axis = rx(s * .pi / 2)
                    mesh.lathe(bone, tyre, at: pos, rot: axis, profile: [
                        (-0.009, 0), (-0.009, 0.027), (-0.006, 0.032), (0.006, 0.032), (0.010, 0.027),
                        (0.010, 0.019), (0.008, 0.016), (0.008, 0)], sides: 24)
                    mesh.lathe(bone, chrome, at: pos, rot: axis, profile: [
                        (0.009, 0.015), (0.010, 0.021), (0.011, 0.019), (0.010, 0.015)], sides: 20)
                    for i in 0..<5 {
                        let d = rz(Float(i) * 2 * .pi / 5)
                        let hub = V(0, 0, 0.062 * s)
                        mesh.rod(bone, chrome, from: hub, to: hub + d * V(0.018, 0, 0), radius: 0.0027, sides: 6)
                    }
                    mesh.ball(bone, red, at: V(0, 0, 0.063 * s), radii: V(0.0075, 0.0075, 0.004), rings: 6, sides: 10)
                }
            }
        } else {
            let nose = V(0.147, 0.013, 0)
            for side: Float in [-1, 1] {
                let seam = V(-0.07, 0.012, 0.009 * side)
                fold(.prop19, 9, nose, seam, V(-0.12, 0.052, 0.106 * side))
                fold(.prop19, 12, nose, seam, V(-0.077, -0.034, 0))
                mesh.rod(.prop19, ink(11), from: V(-0.12, 0.052, 0.106 * side), to: nose, radius: 0.003, sides: 5)
            }
        }
    }

    private func play(_ sk: inout Skeleton, _ a: Take) {
        // A greeting rotates through a frontal view. Pick a waving hand
        // once per greeting so crossing the camera axis cannot swap arms.
        let near = a.name == "greeting" ? a.seed < 0.5 : sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1
        let baby = stage == .baby
        let weight = a.w * a.during(0.03, 0.97, soft: 0.13)
        let shoulder = sk.origin(near ? .armL : .armR)
        let palm = sk.origin(near ? .handL : .handR)
        let length =
            simd_distance(shoulder, sk.origin(near ? .elbowL : .elbowR))
            + simd_distance(palm, sk.origin(near ? .elbowL : .elbowR))
        switch a.name {
        case "greeting":
            let wave = sin(a.t * 8.1)
            let target = shoulder + V(baby ? 0.21 : 0.065, baby ? 0.018 : 0.145, side * (0.14 + 0.08 * wave))
            individualityHand(&sk, near: near, to: target, w: weight, angle: 1.46 + wave * 0.42)
            individualityLook(&sk, pitch: 0.08 + 0.08 * sin(a.t * 4), yaw: side * 0.16, w: weight)
        case "sleepyEyes":
            let nod = 0.5 + 0.5 * cos(a.t * 3.8)
            individualityLook(&sk, pitch: -0.08 - 0.2 * nod, w: weight)
            let rub = a.during(0.16, 0.65, soft: 0.12)
            if babyModel != nil {
                // Tripo's baby rubs its near eye with the heel of its hand.
                let round = a.t * 15
                faceHand(&sk, near: near, at: V(0.148, 0.022 + 0.01 * sin(round), side * (0.05 + 0.008 * cos(round))),
                         w: weight * rub)
            } else {
                let eye = sk.point(
                    .head, V(baby ? 0.16 : 0.095, 0.06 + 0.014 * sin(a.t * 15), side * (baby ? 0.105 : 0.048)))
                individualityHand(&sk, near: near, to: eye, w: weight * rub, angle: 1.11)
            }
        case "bubbles":
            let beat = a.beat(a.length * 0.25)
            let f = beat.part
            let i = beat.index % 3
            // Stagger the three rising rings. When the front one bursts
            // its replacement starts at the bottom, initially invisible.
            func bubble(_ j: Int, progress: Float) -> V {
                let drift = 0.045 * sin(a.t * 3 + Float(j) * 2)
                let x = shoulder.x + 0.28 + drift - 0.06 * progress
                let y = max(0.07, shoulder.y - 0.064 + 0.163 * progress)
                return V(x, y, side * 0.052)
            }
            let pop: Float = 0.79
            let tip = bubble(i, progress: f)
            let reach = ease((f - 0.32) / 0.4) * (1 - ease((f - pop) / 0.18))
            let hand = individualityHand(&sk, near: near, to: tip - V(0.015, 0.008, 0), w: weight * reach)
            let hit = hand + V(0.038, 0.012, 0)
            for (j, bone) in [Bone.prop11, .prop12, .prop13].enumerated() {
                let lead = Float((3 + j - i) % 3)
                let progress = f - lead
                var point = bubble(j, progress: progress)
                var size = ease((progress + 2) / 1.25) * (1 + 0.21 * progress)
                if j == i {
                    point = mix3(tip, hit, reach)
                    size *= 1 - ease((f - pop) / 0.06)
                }
                sk.put(bone, at: point, rot: ry(0.28 * side), scale: size * weight)
            }
            individualityLook(&sk, pitch: -0.16 + 0.31 * sin(.pi * f), w: weight)
        case "pinwheel":
            let puff = a.during(0.20, 0.41) + a.during(0.55, 0.72)
            let target = shoulder + V(length * 0.83, -0.075, side * 0.072)
            let hand = individualityHand(&sk, near: near, to: target, w: weight, angle: 0.28)
            let turn = rz(-0.11 + 0.16 * puff) * ry(0.35 * side)
            let spin = 13 * a.ramp(0.19, 0.53) + 16 * a.ramp(0.54, 0.93)
            sk.put(.prop14, at: hand, rot: turn, scale: weight)
            let hub = hand + turn * V(0, 0.164, side * 0.019) * weight
            sk.put(.prop15, at: hub, rot: turn * rz(side * spin), scale: weight)
            individualityLook(&sk, pitch: -0.21 + puff * 0.12, w: weight)
        case "toyCar":
            let roll = 0.5 - 0.5 * cos(4 * .pi * a.ramp(0.10, 0.9))
            let x = (baby ? palm.x : 0.24) + 0.034 + 0.22 * roll
            let hub = V(x, 0.058 * weight, palm.z)
            let touch = 1 - ease((roll - 0.54) / 0.45)
            individualityHand(&sk, near: near, to: hub + V(-0.035, 0.085, 0), w: touch * weight)
            sk.put(.prop16, at: hub, scale: weight)
            for (i, bone) in [Bone.prop17, .prop18].enumerated() {
                let axle = hub + V(i == 0 ? -0.058 : 0.058, -0.026, 0) * weight
                sk.put(bone, at: axle, rot: rz(-x / 0.032), scale: weight)
            }
            individualityLook(&sk, pitch: -0.47 + 0.13 * roll, w: weight)
        case "glider":
            let flight = a.ramp(0.25, 0.81)
            let arc = sin(.pi * flight)
            let reach = a.during(0.19, 0.47) + a.during(0.69, 0.86)
            let target = shoulder + V(0.14 + 0.14 * reach, 0.09 * reach, side * 0.025)
            let hand = individualityHand(&sk, near: near, to: target, w: weight, angle: 0.5)
            let path = V(0.53 * arc, 0.29 * arc, side * 0.19 * sin(2 * .pi * flight))
            let plane = hand + V(0.055, 0.034, 0) + path
            let turn = ry(2 * .pi * flight) * rz(0.18 * cos(.pi * flight)) * rx(0.38 * arc)
            sk.put(.prop19, at: plane, rot: turn, scale: weight)
            individualityLook(&sk, pitch: 0.5 * arc - 0.17, yaw: 0.24 * path.z, w: weight)
        default: break
        }
    }
}
