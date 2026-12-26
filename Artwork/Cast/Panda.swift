import CoreGraphics
import Foundation
import LoopCore
import simd

/// The panda: what it has besides the rig it shares, and how each of its
/// turns (LoopCore/Antics/Panda.swift) looks. See Cast.swift.
struct PandaCast: CastMember {
    func direct(_ m: inout LiveMotion) {
        directTouchAndRest(&m)
        directSprawl(&m)
    }
    func tune(_ study: inout Quadruped.Study) { QuadrupedFigure.tune(.panda, &study) }
    func build(_ mesh: inout Skin, paint: Int) {
        if let figure = QuadrupedFigure.loaded(.panda) {
            // The model is the whole bear; only the things of its turns are
            // made here (the bamboo on paint + 2, as without it).
            buildIndividuality(&mesh, page: paint)
            QuadrupedFigure.bind(&mesh, figure, page: paint + 1)
            Self.sprawlHull.record(mesh)
            return
        }
        AnimalPaws.build(&mesh, actor: .panda, paint: QuadrupedFinish.paw(paint + 3))
        NaturalAnimalHead.build(&mesh, actor: .panda, page: paint + 1)
        buildIndividuality(&mesh, page: paint)
        QuadrupedFinish.limbs(&mesh, actor: .panda, page: paint + 3)
        QuadrupedFinish.compact(&mesh)
        Self.sprawlHull.record(mesh)
    }
    func finish(_ sk: inout Skeleton, _ m: LiveMotion) {
        finishIndividuality(&sk, m)
        let face = finishSprawl(&sk, m)
        NaturalAnimalHead.finish(&sk, m, actor: .panda)
        dressSprawl(&sk, m, face)
    }
}

// MARK: - Personal prop work
extension PandaCast {
    private static let individualityColors = Swatches([
        0xE6C992, 0x426B73, 0x70AEB3, 0x628A41, 0xAC753E, 0xF3EFE0, 0x4D392C, 0xCF7861,
    ])
    func pages() -> [CGImage] {
        if let figure = QuadrupedFigure.loaded(.panda) {
            return [Self.individualityColors.page(), figure.page, WildProps.page()].compactMap { $0 }
        }
        return [Self.individualityColors.page(), NaturalAnimalHead.page(.panda), WildProps.page()].compactMap { $0 } + QuadrupedFinish.pages(.panda)
    }

    /// Keep the face details together, including the lids and whiskers already fitted.
    private func individualityLook(_ sk: inout Skeleton, pitch: Float, yaw: Float = 0, w: Float) {
        sk.move([.head, .earL, .earR, .nose], turn: ry(yaw * w) * rz(pitch * w), about: sk.origin(.head))
    }

    /// Solve the reach with the rig's actual segment lengths.
    @discardableResult private func individualityHand(
        _ sk: inout Skeleton, near: Bool, to target: V, w: Float, angle: Float = 0, steady: Bool = false
    ) -> V {
        let upper: Bone = near ? .armL : .armR, lower: Bone = near ? .elbowL : .elbowR
        let hand: Bone = near ? .handL : .handR
        let old = sk.origin(hand), oldTurn = sk.turn(hand)
        let wrist: Bone = near ? .wristL : .wristR
        let offset = old - sk.origin(wrist)
        let goal = mix3(old, target, sat(w)) - offset
        let shoulder = sk.origin(upper)
        let bend = sk.origin(lower) - (shoulder + old) * 0.5
        var pole = simd_length_squared(bend) > 1e-8 ? simd_normalize(bend) : V(-1, 0, near ? 0.2 : -0.2)
        if steady {
            // Parallel-transport the existing elbow plane. Unlike a fixed
            // projected pole, it stays defined as the reach folds across it.
            let source = sk.origin(wrist) - shoulder, target = goal - shoulder
            if simd_length_squared(source) > 1e-10, simd_length_squared(target) > 1e-10 {
                let from = simd_normalize(source), to = simd_normalize(target)
                let rest = sk.origin(lower) - (shoulder + sk.origin(wrist)) * 0.5
                let across = rest - from * simd_dot(rest, from)
                if simd_length_squared(across) > 1e-10 {
                    pole = Skeleton.swing(from: from, to: to) * simd_normalize(across)
                }
            }
        }
        let reach = sk.limb(upper, lower, from: shoulder, to: goal, pole: pole)
        let end = reach.end + offset
        sk.lay(wrist, from: reach.end, to: end, stretched: true)
        sk.put(hand, at: end, rot: rz(angle * w) * oldTurn)
        return end
    }

    private func buildIndividuality(_ mesh: inout Skin, page: Int) {
        func ink(_ n: Int, gloss: Float = 0) -> Paint { Self.individualityColors.paint(n, on: page, gloss: gloss) }

        WildProps.bamboo(&mesh, bone: .prop0, page: page + 2)
        WildProps.bambooLeaves(&mesh, bone: .prop1, page: page + 2)
        WildProps.bambooFiber(&mesh, bone: .prop2, page: page + 2)
        mesh.rod(.prop3, ink(3), from: V(-0.22, 0, 0), to: V(0.22, 0, 0), radius: 0.07)
        for x: Float in [-0.18, -0.06, 0.06, 0.18] {
            mesh.lathe(
                .prop3, ink(0), at: V(x, 0, 0), rot: rz(-.pi / 2),
                profile: [(-0.006, 0.071), (0.006, 0.071)])
        }

    

        mesh.ball(.prop4, ink(3), radii: V(0.11, 0.006, 0.033), rot: rz(0.10), rings: 8, sides: 14)
        mesh.rod(.prop4, ink(0), from: V(-0.10, 0.007, 0), to: V(0.11, 0.007, 0), radius: 0.002)
        for x: Float in [-0.065, -0.025, 0.02, 0.06] {
            mesh.rod(.prop4, ink(0), from: V(x, 0.007, 0), to: V(x + 0.022, 0.007, 0.025), radius: 0.001)
        }
        mesh.rod(.prop5, ink(4), from: V(-0.025, 0, 0), to: V(0.025, 0.006, 0), radius: 0.002, end: 0.0006)

    
        buildHabitKit(&mesh, page: page)
    }

    private func finishIndividuality(_ sk: inout Skeleton, _ m: LiveMotion) {
        defer { finishHabits(&sk, m) }
        defer { finishTouchAndRest(&sk, m) }
        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let u = a.u
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        guard a.name == "bamboo" || a.name == "logroll" else { return }
        let work = a.during(0.05, 0.93, soft: 0.10)
        if a.name == "bamboo" {
            let take = a.ramp(0.09, 0.28), back = a.ramp(0.80, 0.92)
            let hold = take * (1 - back)
            let chew = a.during(0.33, 0.76) * sin(a.t * 19)
            individualityLook(&sk, pitch: -0.30 * work + 0.035 * chew, w: w)
            // The upper cut meets the real lower lip, not the old eye-height
            // reference landmark. The shaft is anchored to the reachable paw.
            let mouth = sk.point(.head, (QuadrupedFigure.lips(.panda) ?? V(0.242, -0.042, 0)) + V(0, 0, side * 0.010))
            let rest = V(0.48, 0.19, side * 0.10)
            let relaxed = rz(-0.35 + 0.40 * hold + 0.025 * chew)
            let wanted = mix3(rest, mouth - relaxed * V(0, 0.20, 0), hold)
            let hand = individualityHand(&sk, near: near, to: wanted, w: work * w)
            let stem = mix3(rest, hand, hold)
            let delta = mouth - stem
            let direction = simd_length_squared(delta) > 1e-8 ? simd_normalize(delta) : up3
            let aim = Skeleton.swing(from: up3, to: direction)
            let turn = Rotation(simd_slerp(simd_quatf(relaxed), simd_quatf(aim), hold))
            let long = mixf(1, min(1.4, max(0.55, simd_length(delta) / 0.20)), hold)
            sk.put(.prop0, at: stem, rot: turn, scale: V(1, long, 1) * (work * w))
            sk.put(.prop1, at: stem + turn * V(0, 0.14 * long, 0),
                   rot: turn * ry(0.05 * sin(a.t * 4)),
                   scale: work * w * (1 - 0.65 * a.ramp(0.35, 0.77)))
            sk.put(.prop2, at: mouth, rot: ry(side * 0.20) * rz(0.04 * chew),
                   scale: work * w * a.during(0.40, 0.72))
            individualityHand(&sk, near: !near, to: stem + turn * V(0, -0.075 * long, -side * 0.035), w: work * w * hold)
        } else {
            let roll = a.during(0.20, 0.79) * sin((u - 0.2) * .pi * 4)
            let at = V(0.34 + 0.095 * roll, 0.07, 0)
            sk.put(.prop3, at: at, rot: ry(.pi / 2) * rx(roll * 1.3), scale: work * w)
            individualityLook(&sk, pitch: -0.4 * work, w: w)
            for front in [true, false] {
                let z: Float = front ? 0.10 : -0.10
                individualityHand(&sk, near: front, to: at + V(0, 0.065, z), w: work * w)
            }
            // A heavy bear shifts its shoulders after the rolling log, while the hind feet stay planted.
            sk.move([.head, .neck, .earL, .earR], by: V(0.025 * roll, 0.01 * abs(roll), 0) * w)
        }

    }
}

// MARK: - Touch responses and quiet moments
extension PandaCast {
    private func finishTouchAndRest(_ sk: inout Skeleton, _ m: LiveMotion) {
        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        let work = a.during(0.05, 0.94, soft: 0.10)
        switch a.name {
        case "noseTickle":
            let rub = a.during(0.22, 0.67)
            let sneeze = a.during(0.61, 0.75) * sin(a.t * 21)
            individualityLook(&sk, pitch: -0.16 * rub - 0.14 * sneeze, yaw: side * 0.10 * rub, w: w)
            let nose = sk.point(.head, (QuadrupedFigure.nose(.panda) ?? V(0.17, -0.032, 0)) + V(0, 0, side * 0.028))
            let hand = individualityHand(
                &sk, near: near,
                to: nose + V(-0.02, -0.025, side * (0.025 + 0.025 * sin(a.t * 9) * rub)),
                w: work * w, angle: 0.25 * rub)
            let leaf = hand + V(0.035, 0.01, side * 0.07)
            sk.put(
                .prop4, at: leaf, rot: rx(side * 0.95) * rz(0.25 * sin(a.t * 9) * rub),
                scale: work * w)
            individualityHand(
                &sk, near: !near, to: sk.point(.head, V(0.04, -0.07, -side * 0.04)),
                w: a.during(0.51, 0.80) * w)
        case "leafSort":
            let sort = a.during(0.23, 0.79)
            individualityLook(&sk, pitch: -0.28 * work, w: w)
            let shoulder = sk.origin(near ? .armL : .armR)
            let support = individualityHand(&sk, near: near, to: shoulder + V(0.10, -0.11, 0), w: work * w)
            let leaf = support + V(0.075, 0.018, side * 0.07)
            let paper = rx(side * 0.85)
            sk.put(.prop4, at: leaf, rot: paper * rz(0.06 * sin(a.t * 3)), scale: work * w)
            let pluck = a.ramp(0.36, 0.47) * (1 - a.ramp(0.59, 0.69))
            let off = individualityHand(
                &sk, near: !near,
                to: leaf + V(-0.035 - 0.055 * pluck, 0.02 + 0.025 * pluck, -side * 0.025), w: work * w)
            let fall = a.ramp(0.63, 0.78)
            if sort > 0.0001 {
                sk.put(
                    .prop5, at: mix3(off, V(off.x, 0.015, off.z), fall),
                    rot: rz(-fall * 2), scale: work * w * a.ramp(0.40, 0.46))
            }
        default: break
        }

    }
    private func directTouchAndRest(_ m: inout LiveMotion) {
        defer { directHabits(&m) }

        guard let a = Take(m), a.name == "leafSort" else { return }
        m.sit = max(m.sit, CGFloat(0.82 * a.during(0.10, 0.90, soft: 0.12) * a.w))

    }
}

// MARK: - Personal habits and equipment
extension PandaCast {
    private func buildHabitKit(_ mesh: inout Skin, page: Int) {
        func ink(_ n: Int, gloss: Float = 0) -> Paint { Self.individualityColors.paint(n, on: page, gloss: gloss) }

        // A woven bamboo lunch basket: raised strands cross the turned shell.
        mesh.lathe(
            .prop6, ink(0),
            profile: [(-0.045, 0.01), (-0.04, 0.10), (0.05, 0.13), (0.06, 0.125), (0.05, 0.115), (-0.03, 0.09)],
            sides: 24)
        for row in 0..<5 {
            for k in 0..<24 {
                let a = Float(k) * 2 * .pi / 24, b = Float(k + 1) * 2 * .pi / 24, y = Float(row) * 0.019 - 0.025,
                    r: Float = 0.108 + 0.017 * Float(row) / 4
                mesh.rod(
                    .prop6, ink(4), from: V(r * cos(a), y, r * sin(a)), to: V(r * cos(b), y, r * sin(b)),
                    radius: 0.0025, sides: 5)
            }
        }
        for k in 0..<18 {
            let a = Float(k) * 2 * .pi / 18
            mesh.rod(
                .prop6, ink(3), from: V(0.098 * cos(a), -0.035, 0.098 * sin(a)),
                to: V(0.128 * cos(a + 0.10), 0.055, 0.128 * sin(a + 0.10)), radius: 0.003, sides: 5)
        }
        mesh.lathe(
            .prop7, ink(3), profile: [(0, 0.01), (0, 0.129), (0.012, 0.13), (0.025, 0.105), (0.035, 0.01)], sides: 24)
        mesh.rod(.prop7, ink(0), from: V(-0.035, 0.035, 0), to: V(0.035, 0.035, 0), radius: 0.008)
        mesh.lathe(
            .prop8, ink(1), profile: [(0, 0), (0, 0.075), (0.025, 0.078), (0.03, 0.065), (0.01, 0.060)], sides: 18)
        mesh.ball(.prop8, ink(6, gloss: 0.6), at: V(0, 0.018, 0), radii: V(0.06, 0.003, 0.06))
        mesh.box(.prop9, ink(5), size: V(0.27, 0.007, 0.20))
        mesh.ball(.prop10, ink(6), radii: V(0.033, 0.001, 0.024), rings: 8, sides: 12)
        for x: Float in [-0.030, -0.010, 0.010, 0.030] {
            mesh.ball(.prop10, ink(6), at: V(x, 0.001, 0.038), radii: V(0.009, 0.001, 0.013), rings: 6, sides: 10)
        }
        mesh.rod(.prop11, ink(3), from: V(0, -0.18, 0), to: V(0, 0.025, 0), radius: 0.018, sides: 14)
        for y: Float in [-0.16, -0.12, -0.08, -0.04, 0] {
            mesh.lathe(.prop11, ink(0), at: V(0, y, 0), profile: [(-0.002, 0.019), (0.002, 0.019)], sides: 14)
            mesh.ball(.prop11, ink(6), at: V(0, y - 0.009, 0.017), radii: V(0.005, 0.006, 0.002), rings: 5, sides: 8)
        }
        for bone in [Bone.prop12, .prop13, .prop14] {
            mesh.rod(bone, ink(1), from: V(0, 0, 0), to: V(0, 0.055, 0), radius: 0.003)
            mesh.ball(
                bone, ink(1), at: V(-0.010, -0.002, 0), radii: V(0.015, 0.009, 0.004), rot: rz(0.25), rings: 6,
                sides: 10)
            mesh.rod(bone, ink(1), from: V(0, 0.055, 0), to: V(0.020, 0.045, 0), radius: 0.003, end: 0.001)
        }

    
        // The tilted stamp paper rests on a small drafting support.
        mesh.box(.prop15, ink(4), at: V(0, 0.017, 0), size: V(0.24, 0.034, 0.18))
        for x: Float in [-0.10, 0.10] {
            mesh.rod(.prop15, ink(0), from: V(x, 0.03, -0.085), to: V(x, 0.13, -0.085), radius: 0.008)
        }
        mesh.rod(.prop15, ink(0), from: V(-0.10, 0.13, -0.085), to: V(0.10, 0.13, -0.085), radius: 0.008)
    }
    private func finishHabits(_ sk: inout Skeleton, _ m: LiveMotion) {

        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        let work = a.during(0.05, 0.94, soft: 0.10)
        switch a.name {
        case "basketGuard":
            let hug = a.ramp(0.16, 0.35) * (1 - a.ramp(0.75, 0.91))
            let wanted = sk.point(.head, V(0.04, -0.15, 0))
            let start = V(0.42, 0.055, 0)
            let basket = mix3(start, wanted, hug)
            var palms = [V]()
            for front in [true, false] {
                let z: Float = front ? 1 : -1
                palms.append(individualityHand(&sk, near: front, to: basket + V(-0.05, 0.015, z * 0.13), w: work * w, steady: true))
            }
            let held = (palms[0] + palms[1]) * 0.5 + V(0.05, -0.015, 0)
            let at = mix3(basket, held, a.ramp(0.17, 0.30) * (1 - a.ramp(0.82, 0.92)))
            sk.put(.prop6, at: at, rot: ry(0.06 * sin(a.t * 4) * hug), scale: work * w)
            sk.put(.prop7, at: at + V(0, 0.060, 0), rot: ry(0.06 * sin(a.t * 4) * hug), scale: work * w)
            individualityLook(&sk, pitch: -0.20 * hug, yaw: side * 0.14 * sin(a.t * 3) * a.during(0.40, 0.71), w: w)
        case "pawPrint":
            let reach = a.during(0.12, 0.88)
            let move = a.ramp(0.31, 0.52)
            let ink = V(0.29, 0.01, -side * 0.07), paper = V(0.45, 0.086, side * 0.075)
            let board = rx(side * 0.55)
            sk.put(.prop8, at: ink, scale: work * w)
            sk.put(.prop9, at: paper, rot: board, scale: work * w)
            sk.put(.prop15, at: V(paper.x, 0, paper.z), rot: ry(side > 0 ? 0 : .pi), scale: work * w)
            let stamp = mix3(ink + V(0, 0.04, 0), paper + board * V(-0.02, 0.024, 0), move) + V(0, 0.10 * sin(.pi * move), 0)
            // Lift the inked paw away so the finished mark can be seen in profile.
            let withdraw = a.ramp(0.64, 0.78)
            let rest = sk.origin(near ? .handL : .handR) + V(-0.035, 0.045, 0)
            let paw = mix3(stamp, rest, withdraw)
            individualityHand(&sk, near: near, to: paw, w: reach * w)
            let print = a.ramp(0.54, 0.62)
            sk.put(.prop10, at: paper + board * V(-0.02, 0.006, 0), rot: board * ry(-0.35), scale: work * w * print)
            individualityLook(&sk, pitch: -0.33 * reach + 0.10 * a.during(0.76, 0.87), w: w)
        case "bambooFlute":
            let play = a.during(0.24, 0.81, soft: 0.12)
            individualityLook(&sk, pitch: -0.13 * play, w: w)
            let mouth = sk.point(.head, QuadrupedFigure.lips(.panda) ?? V(0.16, -0.032, 0))
            let rest = sk.point(.trunk, V(0.23, 0.03, side * 0.06))
            let at = mix3(rest, mouth, play)
            let turn = rz(0.32) * rx(side * 0.18)
            sk.put(.prop11, at: at, rot: turn, scale: work * w)
            for (front, y) in [(near, Float(-0.055)), (!near, Float(-0.12))] {
                let z: Float = front ? 1 : -1
                individualityHand(
                    &sk, near: front, to: at + turn * V(0, y, z * 0.018),
                    w: work * w, angle: 0.035 * sin(a.t * 12 + y * 30) * play)
            }
            for (i, bone) in [Bone.prop12, .prop13, .prop14].enumerated() {
                let age = (a.t * 0.7 + Float(i) * 0.33).truncatingRemainder(dividingBy: 1)
                let seen = sin(.pi * age) * play * work * w
                if seen > 0.0001 {
                    sk.put(
                        bone, at: mouth + V(0.07 + age * 0.08, 0.03 + age * 0.20, side * 0.08),
                        rot: sk.facingViewer * rz(0.12 * sin(a.t * 3 + Float(i))), scale: seen)
                }
            }
        default: break
        }

    }
    private func directHabits(_ m: inout LiveMotion) {
        guard let a = Take(m) else { return }

        switch a.name {
        case "basketGuard": m.sit = max(m.sit, CGFloat(0.56 * a.during(0.12, 0.89, soft: 0.12) * a.w))
        case "pawPrint": m.load += CGFloat(0.24 * a.during(0.12, 0.80) * a.w)
        case "bambooFlute": m.sit = max(m.sit, CGFloat(0.68 * a.during(0.12, 0.90, soft: 0.12) * a.w))
        default: break
        }

    }

}

// MARK: - Sitting back, rolling over and lying on its back

/// Turns from the cast sandbox, posed on this rig as it is: the back bends on
/// the cloth bands that carry it, and the ground is found on the skin built
/// above, recorded once when it is made. Nothing here changes a turn of the
/// sections before it.
extension PandaCast {
    /// The landmarks `Quadruped` has for the panda, as far as these turns need them.
    private enum Made {
        static let size: Float = 0.705, aspect: Float = 1.763
        static let units = UV(aspect, -1) * size
        static let hip = UV(0.17, 0.475), shoulder = UV(0.587, 0.444)
        static let pivot = (hip + shoulder) * 0.5
        static let start: Float = 0.008, end: Float = 0.821
        static let footHeight: Float = 0.057
        static let fore = V(0.47, 0.441, 0.117) * (size * (1 - shoulder.y) - footHeight)
        static let hind = V(0.487, 0.448, 0.231) * (size * (1 - hip.y) - footHeight)
        /// The lean of the last part of a leg over its paw at rest.
        static let foreLean: Float = 0.072, hindLean: Float = 0.26
        static let rings = 73
        private static func index(_ ring: Int) -> Int { min(Bone.cloth.count - 1, ring * Bone.cloth.count / (rings + 1)) }
        /// Which vertebra carries a place along the back.
        static func band(_ x: Float) -> Bone {
            let part = (x / units.x + pivot.x - start) / (end - start)
            return Bone.cloth[index(Int((sat(part) * Float(rings)).rounded()))]
        }
        /// Where each vertebra sits at rest, as the rig has them.
        static let vertebrae: [Float] = {
            var sum = [Float](repeating: 0, count: Bone.cloth.count), n = sum
            for ring in 0...rings {
                let x = mixf(start, end, Float(ring) / Float(rings))
                sum[index(ring)] += (x - pivot.x) * units.x
                n[index(ring)] += 1
            }
            return zip(sum, n).map { $0 / max(1, $1) }
        }()
        /// The line through the middle of the trunk, which a pose bends.
        static let middle: Float = 0.07
    }

    /// The made skin as the ground meets it: for each bone, the points of it
    /// that stand out furthest in each of 64 directions, and for each band of
    /// the back how low, how high and how wide it is in its own axes.
    final class SprawlHull: @unchecked Sendable {
        private let lock = NSLock()
        private var support: [Bone: [V]] = [:]
        private var bands: [Bone: (low: Float, high: Float, wide: Float)] = [:]

        func record(_ mesh: Skin) {
            var all: [Bone: [V]] = [:]
            for index in Set(mesh.indices) {
                let p = mesh.vertices[Int(index)].point
                guard let bone = Bone(rawValue: Int(p.w)), !Bone.prop.contains(bone) else { continue }
                all[bone, default: []].append(V(p.x, p.y, p.z))
            }
            // A model bound whole (QuadrupedFigure): its points by the bone each follows.
            for (bone, points) in QuadrupedFigure.points(mesh) where !Bone.prop.contains(bone) {
                all[bone, default: []] += points
            }
            let n = 64
            let directions: [V] = (0..<n).map { i in
                let y = 1 - 2 * (Float(i) + 0.5) / Float(n), r = max(0, 1 - y * y).squareRoot(), a = Float(i) * 2.399963
                return V(r * cos(a), y, r * sin(a))
            }
            var support: [Bone: [V]] = [:], bands: [Bone: (low: Float, high: Float, wide: Float)] = [:]
            for (bone, points) in all {
                var most = [Float](repeating: -.greatestFiniteMagnitude, count: n), best = [Int](repeating: 0, count: n)
                var low = Float.greatestFiniteMagnitude, high = -Float.greatestFiniteMagnitude, wide: Float = 0
                for (i, p) in points.enumerated() {
                    for (k, d) in directions.enumerated() {
                        let reach = simd_dot(p, d)
                        if reach > most[k] { most[k] = reach; best[k] = i }
                    }
                    low = min(low, p.y); high = max(high, p.y); wide = max(wide, abs(p.z))
                }
                support[bone] = Set(best).sorted().map { points[$0] }
                if Bone.cloth.contains(bone) { bands[bone] = (low, high, wide) }
            }
            lock.withLock {
                self.support = support
                self.bands = bands
            }
        }
        var points: [Bone: [V]] { lock.withLock { support } }
        func band(_ bone: Bone) -> (low: Float, high: Float, wide: Float)? { lock.withLock { bands[bone] } }
    }
    /// One for each model on this body (GuestFigure.mark).
    private final class Hulls: @unchecked Sendable {
        private let lock = NSLock()
        private var all: [String: SprawlHull] = [:]
        subscript(_ mark: String) -> SprawlHull {
            lock.withLock {
                if let known = all[mark] { return known }
                let made = SprawlHull()
                all[mark] = made
                return made
            }
        }
    }
    private static let hulls = Hulls()
    private static var sprawlHull: SprawlHull { hulls[GuestFigure.mark(.panda)] }

    /// A leg by its bones, with what is needed to place its paw.
    private struct Leg {
        let upper, lower, end, paw: Bone
        let side: Float
        let fore: Bool
        /// The joint above the paw, in the paw's own axes.
        let ankle: V
        init(_ bones: [Bone], side: Float, fore: Bool) {
            upper = bones[0]; lower = bones[1]; end = bones[2]; paw = bones[3]
            self.side = side; self.fore = fore
            let reach = fore ? Made.fore.z : Made.hind.z, lean = fore ? Made.foreLean : Made.hindLean
            ankle = V(-reach * sin(lean), reach * cos(lean), 0)
        }
        static let foreL = Leg([.armL, .elbowL, .wristL, .handL], side: 1, fore: true)
        static let foreR = Leg([.armR, .elbowR, .wristR, .handR], side: -1, fore: true)
        static let hindL = Leg([.thighL, .calfL, .shinL, .footL], side: 1, fore: false)
        static let hindR = Leg([.thighR, .calfR, .shinR, .footR], side: -1, fore: false)
        static let fore = [foreL, foreR], hind = [hindL, hindR]
    }

    /// What the face does in these turns: lids shut (0…1) and the jaw open (0…1).
    struct SprawlFace {
        var blink: Float = 0, jaw: Float = 0
    }

    private static let sprawlTurns: Set<String> = ["wave", "doze", "roll", "scratch", "topple", "glare"]
    private static let forehand: [Bone] = [
        .neck, .head, .earL, .earR, .nose, .armL, .armR, .elbowL, .elbowR, .wristL, .wristR, .handL, .handR,
    ]
    /// What turns with each vertebra when the back bends ahead of it.
    private static let ahead: [[Bone]] = Bone.cloth.indices.map { Array(Bone.cloth[$0...]) + forehand }
    private static let trunkBones: [Bone] = Bone.cloth + [.trunk, .neck, .head]
    /// The legs, down to the paws: what holds it up off its back.
    private static let paws: [Bone] = [
        .armL, .armR, .elbowL, .elbowR, .wristL, .wristR, .handL, .handR,
        .thighL, .thighR, .calfL, .calfR, .shinL, .shinR, .footL, .footR,
    ]

    /// 0 outside 0…1, rising to 1 in the middle.
    private static func hump(_ x: Float) -> Float { x <= 0 || x >= 1 ? 0 : pow(sin(.pi * x), 2) }
    /// Axes for a paw: x toward its toes, y out of its top.
    private static func pawAxes(toes: V, top: V) -> Rotation {
        let x = simd_normalize(toes)
        let y = simd_normalize(top - simd_dot(top, x) * x)
        return Rotation(columns: (x, y, simd_cross(x, y)))
    }

    private func directSprawl(_ m: inout LiveMotion) {
        guard let take = Take(m), Self.sprawlTurns.contains(take.name) else { return }
        let w = CGFloat(take.w)
        switch take.name {
        case "roll":
            // It gathers itself before it goes over, and takes the landing in its legs.
            m.load +=
                w * 0.5 * CGFloat(Self.hump((take.t - 0.02) / 0.5) + 0.8 * Self.hump((take.t - (take.length - 0.72)) / 0.5))
        case "glare":
            m.load += w * 0.28 * CGFloat(Self.hump(take.t / 0.4))
        default: break
        }
    }

    private func finishSprawl(_ sk: inout Skeleton, _ m: LiveMotion) -> SprawlFace {
        var face = SprawlFace()
        guard let take = Take(m), take.w > 0.0005, Self.sprawlTurns.contains(take.name) else { return face }
        switch take.name {
        case "wave": wave(&sk, take, &face)
        case "doze": doze(&sk, take, &face)
        case "topple": topple(&sk, take, &face)
        case "roll": roll(&sk, take, &face)
        case "scratch": scratch(&sk, take, &face)
        case "glare": glare(&sk, take, &face)
        default: break
        }
        return face
    }

    /// After the head has its eyes, lids and jaw: shut the lids further and
    /// open the jaw, as far as the turn says, never less than the head had them.
    private func dressSprawl(_ sk: inout Skeleton, _ m: LiveMotion, _ face: SprawlFace) {
        if face.blink > 0.0005 {
            let t = Float(m.seconds)
            for side: Float in [-1, 1] {
                let iris: Bone = side > 0 ? .tipL : .tipR, lid: Bone = side > 0 ? .wingL : .wingR
                let look = ry(0.035 * sin(t * 0.8) * side) * rx(0.025 * Float(m.gaze))
                let axes = sk.turn(iris) * look.transpose
                let had = axes.transpose * sk.turn(lid)
                let shut = max(1 + atan2(had.columns.1.z, had.columns.1.y) / 1.56, sat(face.blink))
                sk.put(lid, at: sk.origin(lid), rot: axes * rx(-1.56 * (1 - shut)))
            }
        }
        if face.jaw > 0.0005 {
            sk.attach(.gear, to: .head, at: V(0.11, -0.031, 0), rot: rz(-0.42 * sat(face.jaw)))
        }
    }

    // MARK: Moving the body

    /// The middle of the body, which it turns about when nothing holds it.
    private func middle(_ sk: Skeleton) -> V { sk.point(.cloth8, V(-0.03, Made.middle, 0)) }
    /// A place on the skin of the belly.
    private func belly(_ sk: Skeleton, x: Float, z: Float) -> V {
        let band = Made.band(x)
        guard let made = Self.sprawlHull.band(band) else { return sk.point(band, V(x, 0, z)) }
        let centre = (made.low + made.high) * 0.5, half = (made.high - made.low) * 0.5
        let across = min(1, z * z / max(0.0001, made.wide * made.wide))
        return sk.point(band, V(x, centre - half * (1 - across).squareRoot(), z))
    }
    /// How far above the ground the lowest of the made skin is: trunk and
    /// head, and the legs when asked.
    private func lowest(_ sk: Skeleton, paws: Bool) -> Float {
        let points = Self.sprawlHull.points
        var low = Float.greatestFiniteMagnitude
        func under(_ bone: Bone, at: V, basis r: Rotation) {
            let vertical = V(r.columns.0.y, r.columns.1.y, r.columns.2.y)
            for p in points[bone] ?? [] { low = min(low, at.y + simd_dot(vertical, p)) }
        }
        for bone in Self.trunkBones + (paws ? Self.paws : []) { under(bone, at: sk.origin(bone), basis: sk.basis(bone)) }
        // The jaw hangs from the head; it is put on it only after these turns.
        under(.gear, at: sk.point(.head, V(0.11, -0.031, 0)), basis: sk.turn(.head))
        return low == .greatestFiniteMagnitude ? 0 : low
    }
    /// How far a bone's made skin reaches below its own origin, turned so.
    private func depth(_ bone: Bone, _ r: Rotation) -> Float {
        let vertical = V(r.columns.0.y, r.columns.1.y, r.columns.2.y)
        var low: Float = 0
        for p in Self.sprawlHull.points[bone] ?? [] { low = min(low, simd_dot(vertical, p)) }
        return low
    }
    /// Let it down onto the ground, or lift it out of it: `g` of the way.
    private func settle(_ sk: inout Skeleton, _ g: Float, paws: Bool = false) {
        guard g > 0.0005 else { return }
        let low = lowest(sk, paws: paws)
        // It comes up out of the ground sooner than it is let down onto it.
        sk.moveAll(by: V(0, -low * sat(low < 0 ? g * 6 : g), 0))
    }

    /// Bend the back between hip and shoulder about one of its own axes. About 2: the chest curls
    /// toward the belly (negative) or arches away from it. About 1: it swings to one side.
    private func bend(_ sk: inout Skeleton, _ total: Float, about axis: Int = 2) {
        guard abs(total) > 0.0005 else { return }
        let first = 4, last = 11
        let step = total / Float(last - first + 1)
        for k in first...last {
            let band = Bone.cloth[k]
            let x = 0.5 * (Made.vertebrae[k] + Made.vertebrae[k - 1])
            let r = sk.turn(band)
            sk.move(
                Self.ahead[k], turn: rot(axis == 1 ? r.columns.1 : r.columns.2, step),
                about: sk.point(band, V(x, Made.middle, 0)))
        }
    }

    /// Fatten or thin the trunk around one vertebra, its middle line staying where it is.
    private func swell(_ sk: inout Skeleton, at k: Float, by amount: Float, width: Float = 3) {
        guard abs(amount) > 0.0005 else { return }
        for (i, band) in Bone.cloth.enumerated() {
            let d = (Float(i) - k) / width
            let f = amount * exp(-d * d)
            guard abs(f) > 0.001 else { continue }
            let local = V(Made.vertebrae[i], Made.middle, 0), scale = V(1, 1 + f, 1 + f)
            let r = sk.turn(band), had = sk.basis(band)
            let stretch = V(simd_length(had.columns.0), simd_length(had.columns.1), simd_length(had.columns.2))
            let held = sk.origin(band) + had * local
            sk.put(band, at: held - r * (local * stretch * scale), rot: r, scale: stretch * scale)
        }
    }

    /// A leg put where a turn wants it, `w` of the way from where it is: the joint above the paw
    /// at `ankle`, the paw's own axes `rot` (x to the toes, y out of its top), and the knee or
    /// elbow pushed toward `pole`.
    private func pose(
        _ sk: inout Skeleton, _ leg: Leg, ankle: V, rot: Rotation, pole: V, _ weight: Float, stretch: Float = 1
    ) {
        guard weight > 0.0005 else { return }
        let w = sat(weight)
        let root = sk.origin(leg.upper)
        let r = Rotation(simd_slerp(simd_quatf(sk.turn(leg.paw)), simd_quatf(rot), w))
        var to = mix3(sk.origin(leg.end), ankle, w)
        // No paw goes into the ground.
        let low = (to - r * leg.ankle).y + depth(leg.paw, r)
        if low < 0 { to.y -= low * ease(w * 12) }
        let knee = sk.origin(leg.lower) - root
        let bend = mix3(simd_length_squared(knee) > 1e-8 ? simd_normalize(knee) : pole, simd_normalize(pole), w)
        let k = 1 + (stretch - 1) * w
        let got = sk.limb(
            leg.upper, leg.lower, from: root, to: to, pole: bend,
            lengths: (sk.rests[leg.upper.rawValue] * k, sk.rests[leg.lower.rawValue] * k))
        if k != 1 {
            sk.put(leg.upper, at: root, rot: sk.turn(leg.upper), scale: V(1, k, 1))
            sk.put(leg.lower, at: got.joint, rot: sk.turn(leg.lower), scale: V(1, k, 1))
        }
        let paw = got.end - r * leg.ankle
        sk.lay(leg.end, from: got.end, to: paw)
        sk.put(leg.paw, at: paw, rot: r)
    }

    /// How far the trunk is rocked back to sit, and how far the neck then brings the head forward.
    private enum Seat {
        static let upright: Float = 1.4, neck: Float = 0.1
    }

    /// Sat back on its rump, `s` of the way: the trunk rocked upright about its middle and let
    /// down, the back slumped, the head level, the hind legs out in front with the soles showing.
    /// `back` leans it further, as far as flat on its back; `nod` tips the head; `kick` lifts
    /// each hind paw; `draw` pulls both toward the chest.
    private func seat(
        _ sk: inout Skeleton, _ s: Float, back: Float = 0, slump: Float = 0.45, nod: Float = 0.06,
        kick: (Float, Float) = (0, 0), draw: Float = 0
    ) {
        guard s > 0.0005 else { return }
        sk.moveAll(turn: rz(s * (Seat.upright + back)), about: middle(sk))
        bend(&sk, -s * slump)
        sk.move([.neck, .head, .earL, .earR, .nose], turn: rz(-s * Seat.neck), about: sk.origin(.neck))
        // The head stays level while the body sits up, and goes most of the way with a lean beyond that.
        sk.move(
            [.head, .earL, .earR, .nose], turn: rz(s * (nod + slump + Seat.neck - Seat.upright - 0.15 * back)),
            about: sk.origin(.head))
        settle(&sk, ease(s * 1.4))
        let pelvis = sk.turn(.cloth2)
        for leg in Leg.hind {
            let k = leg.side > 0 ? kick.0 : kick.1
            let rot = pelvis * rz(0.6 * k + 0.5 * draw) * ry(-leg.side * 0.45)
            let reach = V(-0.076 + 0.12 * k + 0.2 * draw, -0.267 + 0.05 * k + 0.04 * draw, leg.side * 0.16)
            let ankle = sk.origin(leg.upper) + pelvis * reach + V(0, 0.07 * sin(.pi * s), 0)
            pose(&sk, leg, ankle: ankle, rot: rot, pole: pelvis * V(0.7, -0.3, leg.side * 0.7), s, stretch: 1.15)
        }
    }

    /// The wobble of a heavy body that sat down `after` seconds ago.
    private func plop(_ sk: inout Skeleton, after: Float, _ s: Float) {
        guard after > 0, after < 1.4 else { return }
        swell(&sk, at: 5, by: 0.05 * exp(-5.5 * after) * sin(21 * after) * s)
    }

    /// A forepaw laid on the belly, or held `high` off it.
    private func pat(_ sk: inout Skeleton, _ leg: Leg, high: Float = 0, _ w: Float) {
        let band = sk.turn(.cloth8)
        let out = band * simd_normalize(V(0.1, -1, leg.side * 0.3))
        let at = belly(sk, x: 0.07, z: leg.side * 0.1) + out * (0.045 + high)
        let rot = Self.pawAxes(toes: band * V(-0.8, -0.15, -leg.side * 0.5), top: out)
        pose(&sk, leg, ankle: at + rot * leg.ankle, rot: rot, pole: band * V(-0.2, -0.4, leg.side), w, stretch: 1.15)
    }

    /// Turn the head about its own origin, with what hangs on it.
    private func nodHead(_ sk: inout Skeleton, _ r: Rotation) {
        sk.move([.head, .earL, .earR, .nose], turn: r, about: sk.origin(.head))
    }

    // MARK: A lazy wave

    private func wave(_ sk: inout Skeleton, _ take: Take, _ face: inout SprawlFace) {
        let t = take.t, w = take.w
        let s = take.rise(0.05, 0.85) * ease((take.length - 0.3 - t) / 0.85) * w
        let up = take.rise(0.85, 1.4) * ease((take.length - 1.2 - t) / 0.5)
        let swing = sin((t - 1.0) * 2 * .pi * 1.5) * up
        seat(&sk, s, back: 0.08 * up, slump: 0.4, nod: 0.12 * up)
        plop(&sk, after: t - 0.74, s)
        // It leans a little into each sweep of the paw.
        let under = middle(sk)
        sk.moveAll(turn: rx(-0.05 * swing * s), about: V(under.x, 0, under.z))
        nodHead(&sk, rx(-0.16 * swing * s))
        face.jaw = 0.3 * s * up
        // The paw on the right of the picture goes up beside the head, pads to the viewer.
        for leg in Leg.fore { pat(&sk, leg, s) }
        let leg = Leg.foreR
        let lean = 0.3 + 0.5 * swing
        let at = sk.origin(leg.upper) + V(0.13, 0.19, -(0.2 + 0.1 * swing))
        let rot = Self.pawAxes(toes: V(0.1, cos(lean), -sin(lean)), top: V(-1, 0.2, 0))
        pose(&sk, leg, ankle: at + rot * leg.ankle, rot: rot, pole: V(-0.2, -0.8, -0.6), up * s, stretch: 1.15)
    }

    // MARK: Falling asleep sitting up

    /// The head going down from `a` to `b`, and the start it gives itself at `b`.
    private func nodOff(_ t: Float, from a: Float, to b: Float) -> (sink: Float, start: Float, asleep: Float, woke: Float) {
        if t <= a { return (0, 0, 0, 0) }
        if t < b {
            let u = (t - a) / (b - a)
            return (pow(u, 1.6), 0, ease(u * 2.2), 0)
        }
        let since = t - b
        return (exp(-16 * since), exp(-4.5 * since) * sin(13 * since), 1 - ease(since / 0.07), exp(-3 * since))
    }

    private func doze(_ sk: inout Skeleton, _ take: Take, _ face: inout SprawlFace) {
        let t = take.t, w = take.w, end = take.length
        let s = take.rise(0.05, 0.95) * ease((end - 0.3 - t) / 0.9) * w
        let yawn = take.span(1.0, 2.3, soft: 0.45)
        let first = nodOff(t, from: 2.5, to: 4.4), second = nodOff(t, from: 5.0, to: end - 2.0)
        let sink = first.sink + second.sink, start = first.start + second.start
        let asleep = max(first.asleep, second.asleep)
        seat(
            &sk, s, back: 0.1 * yawn - 0.2 * second.sink + 0.12 * start, slump: 0.45 + 0.3 * sink - 0.1 * yawn,
            nod: 0.06 + 0.5 * yawn - 0.8 * sink + 0.3 * start)
        plop(&sk, after: t - 0.8, s)
        // Asleep it breathes slowly.
        let breath = sin(t * 2 * .pi * 0.55)
        swell(&sk, at: 6, by: 0.035 * breath * asleep * s)
        let look = take.span(end - 1.85, end - 1.0, soft: 0.25)
        nodHead(&sk, ry(0.5 * sin((t - (end - 1.85)) * 2 * .pi * 1.1) * look * s))
        face.jaw = yawn * s
        face.blink = max(asleep, 0.95 * yawn) * s
        for leg in Leg.fore { pat(&sk, leg, s) }
    }

    // MARK: Knocked over backward

    private func topple(_ sk: inout Skeleton, _ take: Take, _ face: inout SprawlFace) {
        let t = take.t, w = take.w, end = take.length
        // Onto its rump in a fright, on over onto its back, a rock or two, and up the way it came.
        let s = ease((t - 0.04) / 0.3) * ease((end - 0.3 - t) / 0.6) * w
        let e = sat((t - 0.25) / 0.6)
        let after = t - 0.85
        let rock = after > 0 ? -0.22 * exp(-3.2 * after) * sin(8.5 * after) : 0
        let play = take.span(1.5, end - 1.8, soft: 0.3)
        let sway = sin((t - 1.5) * 2 * .pi * 0.9)
        let lying = e * e * (3 - 2 * e) * (1 - take.rise(end - 1.55, end - 0.85))
        seat(
            &sk, s, back: 1.5 * lying + rock * lying + 0.22 * sway * play, slump: 0.4 + 0.3 * play, nod: 0.06 + 0.25 * play,
            kick: (0.5 * Self.hump((t - 0.2) / 0.7) + 0.25 * sway * play, 0.5 * Self.hump((t - 0.3) / 0.7) - 0.25 * sway * play),
            draw: play)
        // Holding its feet, it rocks from side to side on the round of its back.
        let axis = simd_normalize(sk.turn(.cloth8).columns.0)
        let under = middle(sk)
        sk.moveAll(turn: rot(axis, 0.3 * sin((t - 1.5) * 2 * .pi * 0.9 + 1.2) * play * s), about: V(under.x, 0, under.z))
        settle(&sk, s, paws: true)
        let fright = take.span(0.05, 1.0, soft: 0.12)
        let chest = sk.turn(.cloth11)
        for (leg, foot) in zip(Leg.fore, Leg.hind) {
            pat(&sk, leg, s)
            // Thrown up as it goes over.
            let flung = Self.pawAxes(toes: chest * V(0.5, -0.8, leg.side * 0.3), top: chest * V(0.8, 0.5, 0))
            pose(
                &sk, leg, ankle: sk.origin(leg.upper) + chest * V(0.16, -0.24, leg.side * 0.22), rot: flung,
                pole: chest * V(-0.4, -0.2, leg.side), fright * s, stretch: 1.15)
            // And reaching for the hind paw of its own side.
            let hold = sk.turn(foot.paw) * rz(.pi)
            let at = sk.origin(foot.paw) + sk.turn(foot.paw) * V(0.03, 0.06, leg.side * 0.03)
            pose(&sk, leg, ankle: at + hold * leg.ankle, rot: hold, pole: chest * V(-0.3, -0.3, leg.side), play * s, stretch: 1.2)
        }
        face.jaw = max(0.5 * fright, 0.3 * play) * s
    }

    // MARK: A roll forward

    private func roll(_ sk: inout Skeleton, _ take: Take, _ face: inout SprawlFace) {
        let t = take.t, w = take.w, end = take.length
        // Over forward once, to end sitting; and later over backward again, the same way, to where it began.
        let go = sat((t - 0.4) / 1.05), back = sat((t - (end - 1.85)) / 1.25)
        let r = go * go * (3 - 2 * go) * (1 - back * back * (3 - 2 * back)) * w
        let tuck = pow(sat(sin(.pi * r)), 0.8)
        let sat0 = t - 1.45
        let dizzy = sat0 > 0 ? exp(-1.9 * sat0) * sin(8 * sat0) * (1 - back) : 0
        let lean = take.span(end - 2.2, end - 1.7, soft: 0.2)
        seat(&sk, r, back: 0.25 * lean + 0.14 * dizzy, slump: 0.45, nod: 0.06 + 0.2 * dizzy)
        // Going over it is a ball: back rounded, chin on its chest.
        bend(&sk, -0.85 * tuck)
        sk.move([.neck, .head, .earL, .earR, .nose], turn: rz(-0.45 * tuck), about: sk.origin(.neck))
        nodHead(&sk, rz(-0.55 * tuck))
        let chest = sk.turn(.cloth11)
        let amazed = take.span(1.35, 2.3, soft: 0.14) * w
        for leg in Leg.fore {
            pat(&sk, leg, r)
            let tucked = chest * rz(-0.7)
            pose(
                &sk, leg, ankle: sk.origin(leg.upper) + chest * V(0.07, -0.2, leg.side * 0.07) + tucked * leg.ankle,
                rot: tucked, pole: chest * V(-0.5, -0.3, leg.side * 0.8), tuck * w)
            let out = Self.pawAxes(toes: V(0.3, 0.6, leg.side * 0.7), top: V(-0.8, 0.3, 0))
            pose(
                &sk, leg, ankle: sk.origin(leg.upper) + V(0.14, 0.03, leg.side * 0.3) + out * leg.ankle, rot: out,
                pole: V(-0.3, -0.6, leg.side * 0.7), amazed, stretch: 1.15)
        }
        sk.moveAll(turn: rz(-2 * .pi * r), about: middle(sk))
        sk.moveAll(by: V(0.6 * ease(r), 0, 0))
        settle(&sk, sat(8 * r * (1 - r)), paws: true)
        // It sits there swaying, wide-eyed.
        let under = middle(sk)
        sk.moveAll(turn: rx(0.1 * dizzy * w), about: V(under.x, 0, under.z))
        nodHead(&sk, rx(0.15 * dizzy * w))
        face.jaw = 0.45 * amazed
        face.blink = 0.8 * tuck
    }

    // MARK: Scratching its back on the ground

    private func scratch(_ sk: inout Skeleton, _ take: Take, _ face: inout SprawlFace) {
        let t = take.t, w = take.w, end = take.length
        let v: Float = sk.toViewer.z >= 0 ? 1 : -1
        let down = take.rise(0.15, 1.1) * ease((end - 0.35 - t) / 1.0) * w
        let on = take.span(1.05, end - 1.3, soft: 0.25) * w
        let rub = sin((t - 1.05) * 2 * .pi * 2.2), lag = sin((t - 1.05) * 2 * .pi * 2.2 - 1.3)
        // The legs fold up off the ground and paddle, a pair at a time.
        let chest = sk.turn(.cloth11), pelvis = sk.turn(.cloth2)
        for leg in Leg.fore {
            let rot = chest * rz(-0.9)
            let at = sk.origin(leg.upper) + chest * V(0.05 + 0.11 * rub * leg.side, -0.2, leg.side * 0.1)
            pose(&sk, leg, ankle: at + rot * leg.ankle, rot: rot, pole: chest * V(-0.6, -0.2, leg.side * 0.7), down)
        }
        for leg in Leg.hind {
            let rot = pelvis * rz(0.5)
            let at = sk.origin(leg.upper) + pelvis * V(0.07 - 0.12 * lag * leg.side, -0.23, leg.side * 0.13)
            pose(&sk, leg, ankle: at + rot * leg.ankle, rot: rot, pole: pelvis * V(0.7, -0.2, leg.side * 0.7), down)
        }
        // The back swings from side to side under it, and the whole of it rocks.
        bend(&sk, 0.45 * rub * on, about: 1)
        let axis = simd_normalize(sk.turn(.cloth8).columns.0)
        sk.moveAll(turn: rot(axis, -v * (.pi * down + 0.38 * lag * on)), about: middle(sk))
        nodHead(&sk, rot(axis, 0.3 * rub * on) * rz(-0.35 * down))
        settle(&sk, sat(down * 3), paws: true)
        face.blink = 0.9 * on
        face.jaw = 0.35 * on
    }

    // MARK: An offended look

    private func glare(_ sk: inout Skeleton, _ take: Take, _ face: inout SprawlFace) {
        let t = take.t, w = take.w, end = take.length
        let v: Float = sk.toViewer.z >= 0 ? 1 : -1
        // Slowly round to whoever did that, a long look, a huff, and pointedly away.
        let round = take.rise(0.3, 1.15) * (1 - take.rise(end - 1.5, end - 1.05))
        let away = take.span(end - 1.25, end - 0.3, soft: 0.3)
        let huff = Self.hump((t - 1.8) / 0.32) * round
        nodHead(&sk, ry(-v * (1.15 * round - 0.5 * away) * w) * rz((-0.14 * round + 0.32 * away + 0.08 * huff) * w))
        swell(&sk, at: 10, by: 0.07 * huff * w)
        face.blink = (0.5 * round + 0.95 * away) * w
        face.jaw = 0.35 * huff * huff * w
    }
}
