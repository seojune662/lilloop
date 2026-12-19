import CoreGraphics
import Foundation
import LoopCore
import simd

/// The Welsh corgi: what it has besides the rig it shares, and how each of its
/// turns (LoopCore/Antics/Corgi.swift) looks. See Cast.swift.
struct CorgiCast: CastMember {
    func direct(_ m: inout LiveMotion) {
        directFetch(&m)
        directTouchAndRest(&m)
        directRomps(&m)
    }
    func tune(_ study: inout Quadruped.Study) { QuadrupedFigure.tune(.corgi, &study) }
    func build(_ mesh: inout Skin, paint: Int) {
        if let figure = QuadrupedFigure.loaded(.corgi) {
            // The model is the whole dog; only the things of its turns are made here.
            buildIndividuality(&mesh, page: paint)
            buildRomps(&mesh, page: paint)
            QuadrupedFigure.bind(&mesh, figure, page: paint + 1)
            AnimalKeepsakes.recordPaws(mesh, actor: .corgi)
            return
        }
        AnimalPaws.build(&mesh, actor: .corgi, paint: QuadrupedFinish.paw(paint + 2))
        NaturalAnimalHead.build(&mesh, actor: .corgi, page: paint + 1)
        buildIndividuality(&mesh, page: paint)
        QuadrupedFinish.limbs(&mesh, actor: .corgi, page: paint + 2)
        buildRomps(&mesh, page: paint)
        QuadrupedFinish.compact(&mesh)
        AnimalKeepsakes.recordPaws(mesh, actor: .corgi)
    }
    func finish(_ sk: inout Skeleton, _ m: LiveMotion) {
        finishIndividuality(&sk, m)
        let face = finishRomps(&sk, m)
        finishFetch(&sk, m)
        NaturalAnimalHead.finish(&sk, m, actor: .corgi)
        wearRompFace(&sk, m, face)
    }
}

// MARK: - Personal prop work
extension CorgiCast {
    private static let individualityColors = Swatches([
        0xE6C992, 0x426B73, 0x70AEB3, 0x628A41, 0xAC753E, 0xF3EFE0, 0x4D392C, 0xCF7861,
        0xCBDC48, 0xFFFBEA,
        0x44616C, 0x708A91, 0xB59C78, 0x3E3530, 0xE5D7B9, 0xD6C3A8,
    ])
    func pages() -> [CGImage] {
        if let figure = QuadrupedFigure.loaded(.corgi) { return [Self.individualityColors.page()].compactMap { $0 } + [figure.page] }
        return [Self.individualityColors.page(), NaturalAnimalHead.page(.corgi)].compactMap { $0 } + QuadrupedFinish.pages(.corgi)
    }

    /// Keep the face details together, including the lids and whiskers already fitted.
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
        let wrist: Bone = near ? .wristL : .wristR
        let offset = old - sk.origin(wrist)
        let goal = mix3(old, target, sat(w)) - offset
        let shoulder = sk.origin(upper)
        let bend = sk.origin(lower) - (shoulder + old) * 0.5
        let pole = simd_length_squared(bend) > 1e-8 ? simd_normalize(bend) : V(-1, 0, near ? 0.2 : -0.2)
        let reach = sk.limb(upper, lower, from: shoulder, to: goal, pole: pole)
        let end = reach.end + offset
        sk.lay(wrist, from: reach.end, to: end, stretched: true)
        sk.put(hand, at: end, rot: rz(angle * w) * oldTurn)
        return end
    }

    private func buildIndividuality(_ mesh: inout Skin, page: Int) {
        func ink(_ n: Int, gloss: Float = 0) -> Paint { Self.individualityColors.paint(n, on: page, gloss: gloss) }

        // Four independently flexing braided lengths, so the rope pulls taut in the mouth.
        for bone in [Bone.prop0, .prop1, .prop2, .prop3] {
            for strand in 0..<3 {
                for k in 0..<8 {
                    let f = Float(k) / 8, g = Float(k + 1) / 8, phase = Float(strand) * 2.094
                    mesh.rod(
                        bone, ink(strand == 0 ? 0 : 7),
                        from: V(0.008 * cos(f * 12 + phase), -f * 0.12, 0.008 * sin(f * 12 + phase)),
                        to: V(0.008 * cos(g * 12 + phase), -g * 0.12, 0.008 * sin(g * 12 + phase)),
                        radius: 0.006, sides: 6)
                }
            }
        }
        mesh.ball(.prop4, ink(7), radii: V(0.028, 0.021, 0.027))
        for bone in [Bone.prop5, .prop6, .prop7] {
            mesh.ball(bone, ink(bone == .prop5 ? 2 : bone == .prop6 ? 7 : 0), radii: V(repeating: 0.065))
        }
        mesh.rod(.prop8, ink(4), from: .zero, to: V(0, 0.10, 0), radius: 0.018)

    

        mesh.box(.prop9, ink(1), at: V(0, -0.015, 0), size: V(0.30, 0.06, 0.22))
        mesh.ball(.prop9, ink(2), at: V(0, 0.015, 0), radii: V(0.15, 0.04, 0.11))
        for x: Float in [-0.10, -0.05, 0, 0.05, 0.10] {
            mesh.rod(.prop9, ink(0), from: V(x, 0.050, -0.09), to: V(x, 0.050, 0.09), radius: 0.002)
        }
        // True spherical felt and a raised, continuous S seam, independent of every turn prop.
        mesh.ball(.prop11, ink(8), radii: V(repeating: 0.054), rings: 16, sides: 24)
        func seam(_ t: Float) -> V {
            let latitude = 0.58 * sin(2 * t)
            return V(cos(latitude) * cos(t), sin(latitude), cos(latitude) * sin(t)) * 0.0546
        }
        for k in 0..<64 {
            let t = Float(k) * 2 * .pi / 64, u = Float(k + 1) * 2 * .pi / 64
            mesh.rod(.prop11, ink(9), from: seam(t), to: seam(u), radius: 0.0016, sides: 6)
        }

    
        buildHabitKit(&mesh, page: page)
    }

    private func finishIndividuality(_ sk: inout Skeleton, _ m: LiveMotion) {
        defer { finishHabits(&sk, m) }
        defer { finishTouchAndRest(&sk, m) }
        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let u = a.u

        guard a.name == "tug" || a.name == "herd" else { return }
        let work = a.during(0.06, 0.90, soft: 0.10)
        if a.name == "tug" {
            let pull = a.during(0.25, 0.73) * (0.5 + 0.5 * sin(a.t * 8))
            let lean = -0.055 * pull * w
            // Lean against the braid without driving the planted soles down.
            sk.moveAll(by: V(lean, 0, 0))
            individualityLook(&sk, pitch: -0.25 * work + 0.11 * pull, w: w)
            let mouth = sk.point(.head, QuadrupedFigure.lips(.corgi) ?? V(0.17, -0.045, 0))
            let peg = V(0.67, 0.025, 0)
            sk.put(.prop8, at: peg, scale: work * w)
            let end = mix3(V(0.42, 0.025, 0), mouth, a.ramp(0.09, 0.22) * (1 - a.ramp(0.77, 0.87)))
            let rope: [Bone] = [.prop0, .prop1, .prop2, .prop3]
            for i in 0..<4 {
                let f = Float(i) / 4, g = Float(i + 1) / 4
                func at(_ t: Float) -> V {
                    var point = mix3(end, peg, t)
                    let sag = (0.055 - 0.045 * pull) * sin(.pi * t)
                    // Loose braid rests on the shelf; its mouth and peg
                    // endpoints stay fixed as the middle lifts under tension.
                    point.y -= min(sag, max(0, point.y - 0.016))
                    return point
                }
                let p = at(f), q = at(g)
                sk.put(
                    rope[i], at: p, rot: Skeleton.swing(from: V(0, -1, 0), to: q - p),
                    scale: V(work * w, simd_length(q - p) / 0.12 * work * w, work * w))
            }
            sk.put(.prop4, at: end, scale: work * w)
            for front in [true, false] {
                let h: Bone = front ? .handL : .handR
                individualityHand(&sk, near: front, to: sk.origin(h) + V(0.05 * pull, 0, 0), w: w * work)
            }
            sk.move(Bone.tail, turn: ry(0.35 * sin(a.t * 15) * w * work), about: sk.origin(.tail0))
        } else {
            // Three loose balls are nosed into a tidy little flock, one at a time.
            let phase = min(2, Int(max(0, u - 0.16) / 0.21))
            let t = sat((u - 0.16 - Float(phase) * 0.21) / 0.21)
            let push = sin(.pi * t)
            individualityLook(&sk, pitch: -0.35 * work - 0.24 * push, yaw: 0.16 * sin(a.t * 3), w: w)
            // The nose does the nudge; the planted paws stay above their soles.
            sk.moveAll(by: V(0.035 * push * w, 0, 0))
            for (i, bone) in [Bone.prop5, .prop6, .prop7].enumerated() {
                let f = Float(i), start = V(0.44 + f * 0.065, 0.065, (f - 1) * 0.14)
                let end = V(0.66, 0.065, (f - 1) * 0.12)
                let roll = a.ramp(0.16 + f * 0.21, 0.32 + f * 0.21)
                sk.put(bone, at: mix3(start, end, roll), rot: rz(-roll * 3.8), scale: work * w)
            }
        }

    }
}

// MARK: - Touch responses and quiet moments
extension CorgiCast {
    private func finishTouchAndRest(_ sk: inout Skeleton, _ m: LiveMotion) {
        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        let work = a.during(0.05, 0.94, soft: 0.10)
        switch a.name {
        case "shakePaw":
            let offer = a.ramp(0.13, 0.31) * (1 - a.ramp(0.73, 0.89))
            let shake = a.during(0.35, 0.70) * sin(a.t * 11)
            let hand: Bone = near ? .handL : .handR
            let home = sk.origin(hand)
            individualityHand(
                &sk, near: near, to: home + V(0.11, 0.18 + 0.018 * shake, side * 0.025),
                w: offer * w, angle: -0.45 * offer)
            individualityLook(&sk, pitch: 0.10 * offer, yaw: side * 0.16 * offer, w: w)
            sk.swivel(.earL, rz(0.08 * sin(a.t * 5) * offer * w))
            sk.swivel(.earR, rz(-0.08 * sin(a.t * 5 + 0.8) * offer * w))
            sk.move([.pelvis] + Array(Bone.cloth.prefix(4)), by: V(0, 0, 0.012 * sin(a.t * 12) * offer * w))
        case "chinRest":
            let rest = a.during(0.18, 0.84, soft: 0.13)
            let pillow = V(0.38, 0.045, side * 0.025)
            sk.put(.prop9, at: pillow, scale: work * w)
            individualityLook(&sk, pitch: -0.30 * rest, w: w)
            let head = sk.origin(.head)
            let target = V(head.x + 0.035, 0.17, head.z)
            sk.move([.head, .earL, .earR, .nose], by: (target - head) * rest * w)
            sk.lay(.neck, from: sk.origin(.neck), to: sk.origin(.head), stretched: true)
            for front in [true, false] {
                let z: Float = front ? 1 : -1
                individualityHand(&sk, near: front, to: pillow + V(-0.07, 0.02, z * 0.07), w: rest * w)
            }
            sk.swivel(.earL, rz(0.16 * rest * w)); sk.swivel(.earR, rz(0.12 * rest * w))
        default: break
        }

    }
    private func directTouchAndRest(_ m: inout LiveMotion) {
        defer { directHabits(&m) }

        guard let a = Take(m), a.name == "chinRest" else { return }
        m.load += CGFloat(0.58 * a.during(0.14, 0.87, soft: 0.12) * a.w)

    }
}

// The carried tennis ball follows the fully posed mouth, even without an antic.
extension CorgiCast {
    /// A whole model holds it at its own lips.
    private static var fetchedMouth: V { QuadrupedFigure.lips(.corgi) ?? V(0.213, -0.024, 0) }
    private func directFetch(_ m: inout LiveMotion) {
        let low = CGFloat(sat(-Float(m.ballGesture)))
        m.load += 0.55 * low
        m.gaze -= 0.35 * low
    }
    private func finishFetch(_ sk: inout Skeleton, _ m: LiveMotion) {
        let low = sat(-Float(m.ballGesture))
        if low > 0.0001 {
            individualityLook(&sk, pitch: -0.30 * low, w: 1)
            let mouth = sk.point(.head, Self.fetchedMouth)
            let shift = V(0.015, 0.054 - mouth.y, 0) * low
            sk.move([.head, .earL, .earR, .nose], by: shift)
            sk.lay(.neck, from: sk.origin(.neck), to: sk.origin(.head), stretched: true)
        }
        let held = sat(Float(m.fetched))
        if held > 0.0001 {
            sk.put(.prop11, at: sk.point(.head, Self.fetchedMouth), rot: sk.turn(.head), scale: held)
        }
    }
}

// MARK: - Personal habits and equipment
extension CorgiCast {
    private func buildHabitKit(_ mesh: inout Skin, page: Int) {
        func ink(_ n: Int, gloss: Float = 0) -> Paint { Self.individualityColors.paint(n, on: page, gloss: gloss) }

        AnimalKeepsakes.slipper(&mesh, bone: .prop12, paints: (10...15).map { ink($0) })
        // A low grooming brush fixed to a small post, rather than floating beside the face.
        mesh.ball(.prop13, ink(4), at: V(0, 0.012, 0), radii: V(0.095, 0.012, 0.085))
        mesh.rod(.prop13, ink(4), from: V(0, 0.012, 0), to: V(0, 0.33, 0), radius: 0.018)
        mesh.box(.prop13, ink(0), at: V(0, 0.315, 0), size: V(0.046, 0.14, 0.18))
        for row in 0..<5 {
            for col in 0..<7 {
                let p = V(-0.025, 0.260 + Float(row) * 0.026, -0.072 + Float(col) * 0.024)
                mesh.rod(.prop13, ink(1), from: p, to: p + V(-0.045, 0, 0), radius: 0.003, sides: 5)
            }
        }
        for (i, bone) in [Bone.prop14, .prop15, .prop16].enumerated() {
            mesh.ball(
                bone, ink(i == 1 ? 7 : 0), radii: V(0.045, 0.004, 0.025), rot: ry(Float(i) * 0.8),
                rings: 6, sides: 10)
            mesh.rod(bone, ink(4), from: V(-0.047, 0.005, 0), to: V(0.052, 0.005, 0), radius: 0.0015)
        }

    }
    private func finishHabits(_ sk: inout Skeleton, _ m: LiveMotion) {

        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        let work = a.during(0.05, 0.94, soft: 0.10)
        switch a.name {
        case "slipperGuard":
            let guardUp = a.during(0.19, 0.82, soft: 0.12)
            let slipper = V(0.31, 0.002, side * 0.07), turn = ry(side * 1.95)
            let size = V(work * w, work * w * (1 - 0.06 * guardUp), work * w)
            sk.put(.prop12, at: slipper, rot: turn, scale: size)
            let cuff = slipper + turn * (AnimalKeepsakes.slipperCuff * size) - V(0, 0.002 * guardUp, 0)
            AnimalKeepsakes.paw(&sk, actor: .corgi, near: near, contact: cuff,
                amount: guardUp * w, yaw: side * 0.20)
            individualityLook(
                &sk, pitch: -0.12 * guardUp + 0.07 * sin(a.t * 8) * a.during(0.35, 0.58),
                yaw: side * 0.12 * guardUp, w: w)
            sk.swivel(.earL, rz(0.26 * a.during(0.12, 0.42) * w))
            sk.swivel(.earR, rz(0.22 * a.during(0.12, 0.42) * w))
        case "cheekBrush":
            let rub = a.during(0.23, 0.82, soft: 0.11)
            let post = V(0.64, 0, side * 0.035)
            sk.put(.prop13, at: post, scale: work * w)
            individualityLook(&sk, pitch: -0.10 * rub, yaw: side * 0.12 * sin(a.t * 5) * rub, w: w)
            sk.move(
                [.head, .earL, .earR, .nose],
                by: V(0.025, -0.035 + 0.012 * sin(a.t * 7), 0) * rub * w)
            sk.lay(.neck, from: sk.origin(.neck), to: sk.origin(.head), stretched: true)
            for front in [true, false] {
                let hand: Bone = front ? .handL : .handR
                individualityHand(&sk, near: front, to: sk.origin(hand) + V(0.025 * rub, 0, 0), w: rub * w)
            }
        case "scentTrail":
            let search = a.during(0.14, 0.73, soft: 0.11)
            let beat = min(2, Int(max(0, a.u - 0.20) / 0.17))
            let seek = V(0.56 + Float(beat) * 0.06, 0.055 + 0.004 * sin(a.t * 17), side * 0.055)
            for (i, bone) in [Bone.prop14, .prop15, .prop16].enumerated() {
                sk.put(
                    bone, at: V(0.56 + Float(i) * 0.06, 0.008, side * 0.055),
                    rot: ry(Float(i) * 0.6), scale: work * w)
            }
            let axis = sk.turn(.head).columns.0
            let pitch = atan2(axis.y, axis.x)
            individualityLook(&sk, pitch: (-0.42 - pitch) * search, w: w)
            let muzzle = sk.point(.head, Self.fetchedMouth)
            sk.move([.head, .earL, .earR, .nose], by: (seek - muzzle) * search * w)
            sk.lay(.neck, from: sk.origin(.neck), to: sk.origin(.head), stretched: true)
            let point = a.during(0.72, 0.88)
            let hand: Bone = near ? .handL : .handR
            individualityHand(&sk, near: near, to: sk.origin(hand) + V(0.065, 0.065, 0), w: point * w)
            sk.swivel(.earL, rz(-0.10 * point * w)); sk.swivel(.earR, rz(-0.10 * point * w))
        default: break
        }

    }
    private func directHabits(_ m: inout LiveMotion) {
        guard let a = Take(m) else { return }

        switch a.name {
        case "slipperGuard":
            m.sit = max(m.sit, CGFloat(0.28 * a.during(0.14, 0.88) * a.w))
        case "cheekBrush":
            m.load += CGFloat(0.22 * a.during(0.18, 0.87) * a.w)
        case "scentTrail":
            m.load += CGFloat(0.42 * a.during(0.10, 0.77, soft: 0.12) * a.w)
        default: break
        }

    }

}

// MARK: - Romps from the cast sandbox
//
// Nine turns made for the corgi in the cast sandbox (.build/cast/corgi), on the
// tree's body: beg, sploot, chase, dig, catch, shake, bark, rollover, tilt.
// Only the choreography and its props came across. The face is the tree's
// NaturalAnimalHead: its jaw (`.gear`) and lids (`.wingL/.wingR`) are opened or
// shut after it has placed them, and the ears are the tree's own, turned whole.
// Bones: the felt ball of the fetch game (prop11) is the one caught out of the
// air; prop17–prop21 are clods of earth, prop22, prop23 and prop10 drops of water.
extension CorgiCast {
    fileprivate static let romps: Set<String> = [
        "beg", "sploot", "chase", "dig", "catch", "shake", "bark", "rollover", "tilt",
    ]
    fileprivate static let dirt: [Bone] = [.prop17, .prop18, .prop19, .prop20, .prop21]
    fileprivate static let drops: [Bone] = [.prop22, .prop23, .prop10]
    fileprivate static let caughtBall = Bone.prop11

    private func buildRomps(_ mesh: inout Skin, page: Int) {
        func ink(_ n: Int, gloss: Float = 0) -> Paint { Self.individualityColors.paint(n, on: page, gloss: gloss) }
        for (k, bone) in Self.dirt.enumerated() {
            mesh.ball(bone, ink(k % 2 == 0 ? 6 : 13), radii: V(0.036, 0.027, 0.031), rot: rz(Float(k)), rings: 5, sides: 8)
        }
        for bone in Self.drops {
            mesh.ball(bone, ink(2, gloss: 0.7), radii: V(0.021, 0.027, 0.021), rings: 5, sides: 8)
        }
    }

    private func directRomps(_ m: inout LiveMotion) {
        guard let take = Take(m), Self.romps.contains(take.name) else { return }
        let w = CGFloat(take.w)
        m.gaze -= m.gaze * w
        switch take.name {
        case "tilt":
            let sitting = take.rise(0.05, 0.5) * (1 - take.rise(take.length - 0.55, take.length - 0.15))
            m.sit += (1 - m.sit) * w * CGFloat(sitting)
        case "chase":
            // Its legs go round with it.
            let c = CorgiChase(take)
            m.headLead -= m.headLead * w
            m.pace += (1 - m.pace) * w * CGFloat(sat(c.rate * 4))
            m.speed += w * CGFloat(1.5 * c.rate)
            m.stride += w * CGFloat(c.angle * 0.5)
        case "catch":
            // A crouch, a leap and a landing, as the rig knows them.
            let f = CorgiCatch(take.t)
            m.air = max(m.air, w * CGFloat(f.air))
            m.vertical += w * (CGFloat(f.climb) - m.vertical)
            m.load += w * CGFloat(f.load)
        default: break
        }
    }

    fileprivate func finishRomps(_ sk: inout Skeleton, _ m: LiveMotion) -> CorgiFace {
        var face = CorgiFace()
        guard let take = Take(m), take.w > 0.0005, Self.romps.contains(take.name) else { return face }
        var pose = CorgiPose(sk, w: take.w)
        switch take.name {
        case "tilt": tilt(&pose, &face, take)
        case "beg": beg(&pose, &face, take)
        case "sploot": sploot(&pose, &face, take, Float(m.seconds))
        case "chase": chase(&pose, &face, take)
        case "dig": dig(&pose, &face, take)
        case "catch": fetch(&pose, &face, take)
        case "shake": shake(&pose, &face, take)
        case "bark": bark(&pose, &face, take)
        case "rollover": rollover(&pose, &face, take)
        default: break
        }
        sk = pose.sk
        face.wearEars(&sk)
        return face
    }

    /// After NaturalAnimalHead has hung the jaw and the lids on the head:
    /// open the one and shut the others as far as the turn asks, never less
    /// than the head itself had them.
    fileprivate func wearRompFace(_ sk: inout Skeleton, _ m: LiveMotion, _ face: CorgiFace) {
        if face.lids > 0.0005 {
            let t = Float(m.seconds)
            for side: Float in [-1, 1] {
                let iris: Bone = side > 0 ? .tipL : .tipR, lid: Bone = side > 0 ? .wingL : .wingR
                let look = ry(0.035 * sin(t * 0.8) * side) * rx(0.025 * Float(m.gaze))
                let eye = sk.turn(iris) * look.transpose
                let had = eye.transpose * sk.turn(lid)
                let shut = max(sat(1 + atan2(had.columns.1.z, had.columns.1.y) / 1.56), sat(face.lids))
                sk.put(lid, at: sk.origin(lid), rot: eye * rx(-1.56 * (1 - shut)))
            }
        }
        if face.jaw > 0.0005 {
            let jaw = max(0.55 * sat(Float(m.fetched)), min(0.62, face.jaw))
            sk.attach(.gear, to: .head, at: V(0.11, -0.031, 0), rot: rz(-jaw))
        }
    }

    // MARK: A head on one side, and an ear that flops

    private func tilt(_ pose: inout CorgiPose, _ face: inout CorgiFace, _ take: Take) {
        let side: Float = take.seed < 0.5 ? 1 : -1
        let turnAt = 0.42 * take.length + 0.15
        let first = corgiSpring(take.t - 0.3), second = corgiSpring(take.t - turnAt)
        let leave = take.rise(take.length - 0.6, take.length - 0.2)
        let lean = side * (0.5 * first - 0.95 * second) * (1 - leave)
        pose.head(nod: -0.1 * abs(lean) + 0.06 * first * (1 - leave), tilt: lean, shift: V(0.012, 0.01, 0) * first * (1 - leave))
        for i in 0..<4 { pose.paw(i) }
        // The ear on the low side flops, a moment after the head has gone over.
        let late = side * (0.5 * corgiSpring(take.t - 0.42) - 0.95 * corgiSpring(take.t - turnAt - 0.12)) * (1 - leave)
        face.fold.0 = mixf(face.fold.0, 2.0 * sat(late / 0.45), take.w)
        face.fold.1 = mixf(face.fold.1, 2.0 * sat(-late / 0.45), take.w)
        face.lids = max(face.lids * (1 - take.w), take.w * corgiWink(take.t - turnAt - 0.55))
    }

    // MARK: Sitting up to beg

    private func beg(_ pose: inout CorgiPose, _ face: inout CorgiFace, _ take: Take) {
        let w = take.w
        let leave = take.rise(take.length - 0.75, take.length - 0.2)
        let up = corgiSpring(take.t - 0.25, damping: 5.5, ringing: 8) * (1 - leave)
        let sway = sin(take.t * 2.3 + 6 * take.seed) * up
        let pitch = 1.34 * up + 0.05 * sway
        // Down onto the haunches, and up about them.
        pose.shift(V(0.05, -0.105, 0) * ease(up * 1.6))
        pose.turn(front3, pitch, about: pose.hips)
        pose.turn(right3, 0.04 * sin(take.t * 1.7 + 2) * up, about: pose.hips)
        // The hind paws stay, a little apart; the knees fold out to the sides.
        for i in 0..<2 {
            let side = CorgiLeg.all[i].side
            let out = sat(up * 1.5)
            pose.paw(i, at: pose.stood[i].toe + V(0.03, 0, 0.035 * side) * out, pole: V(1, 0.1, 0.9 * side))
        }
        // The forepaws hang in front of the chest, and ask.
        let ask = take.span(1.1, take.length - 1.2, soft: 0.25) * sin(take.t * 7.5)
        let off = sat(up * 2.2)
        for i in 2..<4 {
            let side = CorgiLeg.all[i].side
            let hang = pose.sk.origin(CorgiLeg.all[i].upper) + V(0.125, -0.105 + 0.028 * ask, 0.012 * side)
            pose.paw(
                i, at: mix3(pose.stood[i].toe, hang, off), shank: mix3(pose.stood[i].shank, V(-0.35, 0.9, 0), off),
                pole: V(0.2, -1, 0.5 * side), foot: rz(-0.9 * off))
        }
        // The head stays level on top of it all, and looks at whoever is there.
        pose.head(nod: -pitch * 0.93 + 0.1 * up, tilt: 0.07 * sway, shift: V(0.02, -0.012, 0) * up)
        // The tree's mouth has no tongue or lining behind its lip: it pants
        // with the jaw a little open, not wide.
        face.jaw = mixf(face.jaw, 0.17 + 0.04 * sin(take.t * 26), w * up)
    }

    // MARK: Flat on the belly, asleep

    private func sploot(_ pose: inout CorgiPose, _ face: inout CorgiFace, _ take: Take, _ now: Float) {
        let w = take.w, t = take.t
        let rising = take.rise(take.length - 1.0, take.length - 0.3)
        let down = take.rise(0.15, 1.0) * (1 - rising)
        let front = take.rise(0.1, 0.65) * (1 - take.rise(take.length - 0.75, take.length - 0.25))
        let asleep = take.rise(1.6, 3.2) * (1 - take.rise(take.length - 1.5, take.length - 1.05))
        let hipHeight = pose.hips.y
        // The chest goes down first, then the rest; getting up, the rump is first.
        pose.turn(front3, -0.3 * (front - down), about: pose.hips)
        pose.shift(V(0.03, -(hipHeight - 0.158), 0) * down)
        pose.bend(arch: -0.1 * down)
        let hips = pose.hips, shoulders = pose.shoulders
        // The hind legs go straight out behind, one after the other, soles up.
        for i in 0..<2 {
            let side = CorgiLeg.all[i].side
            let begin: Float = i == 0 ? 0.3 : 0.5
            let back =
                take.rise(begin, begin + 0.4)
                * (1 - take.rise(take.length - 0.95 + 0.15 * Float(i), take.length - 0.5 + 0.15 * Float(i)))
            // In its sleep one leg runs.
            let dream = i == 0 ? corgiTwitch(t - 3.4, every: 2.3, seed: take.seed) * asleep : 0
            let lying = V(hips.x - 0.262 + 0.03 * dream, 0.05 + 0.035 * dream, 0.1 * side)
            var toe = mix3(pose.stood[i].toe, lying, back)
            toe.y += 0.05 * sin(Float.pi * back)
            pose.paw(
                i, at: toe, shank: mix3(pose.stood[i].shank, V(1, 0.12, 0), back), pole: V(0.2, 0.35, side),
                foot: rz(2.7 * back))
        }
        // The forelegs lie ahead, elbows out.
        for i in 2..<4 {
            let side = CorgiLeg.all[i].side
            let begin: Float = i == 2 ? 0.12 : 0.3
            let out = take.rise(begin, begin + 0.35) * (1 - take.rise(take.length - 0.6, take.length - 0.25))
            var toe = mix3(pose.stood[i].toe, V(shoulders.x + 0.185, 0.043, 0.085 * side), out)
            toe.y += 0.04 * sin(Float.pi * out)
            pose.paw(
                i, at: toe, shank: mix3(pose.stood[i].shank, V(-1, 0.14, 0), out), pole: V(-0.4, 0.1, side),
                foot: rz(0.1 * out))
        }
        // The chin comes to rest between the paws.
        let r = pose.sk.turn(.head)
        let level = atan2((r * right3).y, simd_length(V((r * right3).x, 0, (r * right3).z)))
        let breath = sin(now * 1.9)
        // On the forepaws, a little higher and further on than the sandbox's
        // head lay: the tree's neck and ruff are fuller.
        let rest = V(shoulders.x + 0.19, 0.095 + 0.006 * breath * asleep, 0)
        pose.head(nod: (-0.05 - level) * down, tilt: 0.1 * asleep, shift: (rest - pose.sk.origin(.head)) * down)
        face.lids = mixf(face.lids, max(asleep, 0.45 * down), w)
        let flick = corgiTwitch(t - 4.3, every: 3.1, seed: take.seed + 0.3)
        face.fold.0 = mixf(face.fold.0, 0.5 * asleep + 0.9 * flick * asleep, w)
        face.fold.1 = mixf(face.fold.1, 0.5 * asleep, w)
        face.back = (mixf(face.back.0, 0.35 * asleep, w), mixf(face.back.1, 0.35 * asleep, w))
    }

    // MARK: Round and round after its own tail

    private func chase(_ pose: inout CorgiPose, _ face: inout CorgiFace, _ take: Take) {
        let c = CorgiChase(take), w = take.w, t = take.t
        // It looks back over the shoulder that is toward whoever is watching.
        let side: Float = pose.sk.toViewer.z >= 0 ? 1 : -1
        let after = max(0, c.dizzy)
        let leave = take.rise(take.length - 0.45, take.length - 0.15)
        let reel = ease(after / 0.18) * exp(-2.2 * after) * (1 - leave)
        // It looks round at its own tail, and the back follows the head.
        // A neck turns so far and no further; the back does the rest.
        pose.head(nod: -0.06 * c.curl, turn: side * 0.42 * c.curl)
        pose.bend(curl: side * 0.85 * c.curl)
        let middle = pose.sk.point(Bone.cloth[8], V(CorgiSpine.at[8], 0, 0))
        let ground = V(middle.x, 0, middle.z)
        // Leaning into the circle.
        pose.turn(pose.way(right3), side * 0.2 * c.rate, about: ground)
        var round = -side * c.angle
        round -= 2 * Float.pi * (round / (2 * Float.pi)).rounded()
        pose.sk.moveAll(turn: ry(round * w), about: ground)
        // It stops, and the room goes on turning.
        if reel > 0.001 {
            pose.turn(right3, 0.15 * reel * sin(7.5 * after), about: ground)
            pose.head(nod: 0.1 * reel * sin(9 * after + 1), tilt: 0.32 * reel * sin(9 * after))
            let wide = sat(reel * 3)
            for i in 0..<4 { pose.paw(i, at: pose.stood[i].toe + V(0, 0, 0.03 * CorgiLeg.all[i].side) * wide) }
        }
        let fast = sat(c.rate * 2), giddy = sat(reel * 2)
        // Leaning into the circle must not put a paw through the floor.
        pose.keepPawsOnFloor()
        face.jaw = mixf(face.jaw, 0.16 + 0.08 * sin(t * 19), w * fast)
        face.jaw = mixf(face.jaw, 0.2, w * giddy)
        face.back = (mixf(face.back.0, 0.7, w * fast), mixf(face.back.1, 0.7, w * fast))
        face.lids = max(face.lids, 0.4 * w * giddy)
    }

    // MARK: Digging

    private func dig(_ pose: inout CorgiPose, _ face: inout CorgiFace, _ take: Take) {
        let w = take.w, t = take.t
        let leave = take.rise(take.length - 0.6, take.length - 0.15)
        let down = take.rise(0.08, 0.5) * (1 - leave)
        // It stops once to put its nose in the hole.
        let pause = 0.46 * take.length
        func working(_ at: Float) -> Float {
            ease((at - 0.45) / 0.15) * (1 - ease((at - take.length + 0.95) / 0.15))
                * (1 - ease((at - pause) / 0.12) * (1 - ease((at - pause - 0.75) / 0.12)))
        }
        let work = working(t)
        let sniff = ease((t - pause) / 0.15) * (1 - ease((t - pause - 0.7) / 0.15))
        let beat: Float = 4.3
        let phase = 2 * Float.pi * beat * t
        // The chest goes down and the rump stays up; every stroke shakes it.
        pose.shift(V(-0.03, 0, 0) * down + V(0.007 * sin(2 * phase), 0.004 * sin(2 * phase + 1), 0) * work)
        pose.turn(front3, -0.24 * down - 0.04 * sniff, about: pose.hips)
        pose.bend(arch: -0.1 * down, twist: 0.1 * sin(phase) * work)
        pose.paw(0)
        pose.paw(1)
        let shoulders = pose.shoulders
        for i in 2..<4 {
            let side = CorgiLeg.all[i].side
            let a = phase + (i == 2 ? 0 : Float.pi)
            let rest = V(shoulders.x + 0.13, 0.041, 0.07 * side)
            let stroke = V(shoulders.x + 0.14 - 0.075 * sin(a), 0.088 - 0.045 * cos(a), 0.06 * side)
            pose.paw(
                i, at: mix3(pose.stood[i].toe, mix3(rest, stroke, work), down),
                shank: mix3(pose.stood[i].shank, V(-0.75, 0.66, 0), down), pole: V(-0.6, -0.4, 0.5 * side))
        }
        // The nose is in the hole.
        pose.head(
            nod: -0.5 * down - 0.2 * sniff + 0.05 * sin(2 * phase) * work,
            shift: V(-0.03, -0.05 - 0.015 * sniff, 0) * down)
        // Earth flies out behind, a clod to a stroke. Each of the five clods
        // is down and gone before its next stroke comes round.
        let strokes = 2 * beat * t
        let count = Float(Self.dirt.count)
        for (k, bone) in Self.dirt.enumerated() {
            let n = floor((strokes - Float(k)) / count) * count + Float(k)
            let age = t - n / (2 * beat)
            guard n >= 0, age >= 0 else { continue }
            let h = Int(n) &* 37 &+ Int(take.seed * 500)
            // Out past the flanks of the tree's fuller body, or the earth
            // would fly unseen inside it.
            let out: Float = Int(n) % 2 == 0 ? 1 : -1
            let v = V(-(1.0 + 0.9 * corgiHash(h)), 2.6 + 0.8 * corgiHash(h &+ 1), out * (0.35 + 0.4 * corgiHash(h &+ 2)))
            let from = V(shoulders.x + 0.08, 0.05, out * 0.09)
            let g = CorgiCatch.gravity
            let flight = (v.y + sqrt(v.y * v.y + 2 * g * (from.y - 0.04))) / g
            let x = min(age, flight)
            let size = ease(age / 0.05) * (1 - ease((age - flight) / 0.06)) * working(t - age) * w
            pose.sk.put(
                bone, at: from + v * x - V(0, 0.5 * g * x * x, 0), rot: rz(-9 * x + Float(k)),
                scale: size * (0.7 + 0.5 * corgiHash(h &+ 3)))
        }
        let flop = 0.3 * work
        face.fold = (mixf(face.fold.0, flop * (1.2 + sin(2 * phase)), w), mixf(face.fold.1, flop * (1.2 - sin(2 * phase)), w))
    }

    // MARK: A ball out of the air

    private func fetch(_ pose: inout CorgiPose, _ face: inout CorgiFace, _ take: Take) {
        let w = take.w, t = take.t
        let f = CorgiCatch(t)
        let leave = take.rise(take.length - 0.4, take.length - 0.1)
        let release = take.length - 1.3
        pose.shift(V(0, f.height, 0))
        // Where the ball is on its way in.
        let s = t - CorgiCatch.thrown, u = sat(s / CorgiCatch.flight)
        let from = V(1.25, 0.42, 0), to = V(0.57, 0.93, 0)
        let path = from + (to - from) * u + V(0, 0.5 * CorgiCatch.gravity * CorgiCatch.flight * CorgiCatch.flight * u * (1 - u), 0)
        // The head follows it in, and is carried high once it has it.
        let head = pose.sk.origin(.head), nose = pose.sk.turn(.head) * right3
        let seen = max(-0.3, min(1.05, atan2(path.y - head.y, path.x - head.x) - atan2(nose.y, nose.x)))
        let watch =
            take.rise(CorgiCatch.thrown + 0.05, CorgiCatch.thrown + 0.3)
            * (1 - take.rise(CorgiCatch.caught, CorgiCatch.caught + 0.25))
        let proud = take.rise(CorgiCatch.caught, CorgiCatch.caught + 0.3) * (1 - leave)
        pose.head(nod: 0.9 * seen * watch + 0.3 * proud)
        // Held where the fetch game holds it, in the tree's own mouth.
        let held = pose.sk.point(.head, Self.fetchedMouth)
        var at = held, spin: Float = 0, size: Float = 1, chew: Float = 0
        if t < CorgiCatch.caught {
            at = mix3(path, held, ease((s - CorgiCatch.flight + 0.09) / 0.09))
            spin = -14 * s
            size = ease(s / 0.12)
        } else if t < release {
            chew =
                max(0, sin((t - CorgiCatch.caught - 0.45) * 10))
                * take.span(CorgiCatch.caught + 0.45, release - 0.1, soft: 0.1)
        } else {
            // It lets the ball go, and watches it bounce away.
            let fall = CorgiCatch.drop(from: held, after: t - release)
            at = mix3(held, fall.at, ease((t - release) / 0.07))
            spin = fall.roll
            size = 1 - take.rise(take.length - 0.38, take.length - 0.1)
            let now = pose.sk.origin(.head), ahead = pose.sk.turn(.head) * right3
            let toBall = max(-0.9, min(0.3, atan2(at.y - now.y, at.x - now.x) - atan2(ahead.y, ahead.x)))
            pose.head(nod: 0.8 * toBall * take.rise(release + 0.05, release + 0.3) * (1 - leave))
        }
        let turned = t < CorgiCatch.caught || t >= release ? rz(spin) : pose.sk.turn(.head)
        pose.sk.put(Self.caughtBall, at: at, rot: turned, scale: V(1, 1 - 0.14 * chew, 1) * (size * w))
        let gape =
            ease((s - CorgiCatch.flight + 0.2) / 0.12) * (t < release ? 1 : 1 - ease((t - release) / 0.1))
        // Wide for it as it comes, then held as the fetch game holds it, at 0.55.
        let grip = mixf(0.62, 0.55 - 0.06 * chew, ease((t - CorgiCatch.caught) / 0.06))
        face.jaw = mixf(face.jaw, grip, w * gape)
    }

    // MARK: Shaking itself from nose to tail

    private func shake(_ pose: inout CorgiPose, _ face: inout CorgiFace, _ take: Take) {
        let w = take.w, t = take.t
        let start: Float = 0.42, stop = take.length - 0.9
        let rate = 2 * Float.pi * 4.4
        // The head begins and the rump is last: `x` from -1 at the rump to 1 at the chest.
        func wave(_ x: Float) -> Float {
            let late = 0.11 * (1.6 - x)
            let on = ease((t - start - late) / 0.16) * (1 - ease((t - stop - late) / 0.22))
            return on * sin(rate * (t - start - late))
        }
        let going = ease((t - start) / 0.16) * (1 - ease((t - stop) / 0.3))
        let brace = take.rise(0.08, 0.4) * (1 - take.rise(take.length - 0.5, take.length - 0.15))
        pose.shift(V(0, -0.022, 0) * brace)
        pose.roll { x in 0.34 * wave(x) * (0.8 + 0.2 * x) }
        pose.head(nod: -0.2 * brace, tilt: 0.62 * wave(1.6))
        for i in 0..<4 {
            let leg = CorgiLeg.all[i]
            pose.paw(i, at: pose.stood[i].toe + V(leg.fore ? 0.012 : -0.012, 0, 0.02 * leg.side) * brace)
        }
        // Water flies off it.
        for (k, bone) in Self.drops.enumerated() {
            let every: Float = 0.33
            let x = (t - start - 0.1 - 0.11 * Float(k)) / every
            guard x >= 0 else { continue }
            let n = floor(x), age = (x - n) * every
            let born = t - age
            let live = ease((born - start) / 0.1) * (1 - ease((born - stop + 0.1) / 0.1))
            let h = Int(n) &* 53 &+ k &* 17 &+ Int(take.seed * 300)
            let from = V(-0.3 + 0.75 * corgiHash(h), 0.44, 0)
            let v = V((corgiHash(h &+ 1) - 0.5) * 2.6, 1.7 + 1.3 * corgiHash(h &+ 2), 0)
            let size = ease(age / 0.04) * (1 - ease((age - 0.2) / 0.12)) * live * w
            pose.sk.put(
                bone, at: from + v * age - V(0, 0.5 * CorgiCatch.gravity * age * age, 0),
                rot: rz(atan2(-v.x, v.y - CorgiCatch.gravity * age)), scale: size)
        }
        // The ears are thrown about after the head.
        let ears = wave(1.9)
        face.fold = (mixf(face.fold.0, 1.3 * max(0, -ears), w), mixf(face.fold.1, 1.3 * max(0, ears), w))
        face.back = (mixf(face.back.0, 0.35 * abs(ears), w), mixf(face.back.1, 0.35 * abs(ears), w))
        face.lids = max(face.lids, 0.9 * going * w)
        face.jaw = mixf(face.jaw, 0.05, w * going)
    }

    // MARK: A bow, a wriggle and a bark

    private func bark(_ pose: inout CorgiPose, _ face: inout CorgiFace, _ take: Take) {
        let w = take.w, t = take.t
        let leave = take.rise(take.length - 0.55, take.length - 0.2)
        let bow = corgiSpring(t - 0.1, damping: 8, ringing: 10) * (1 - leave)
        var yap: Float = 0, last: Float = -1
        for b in [0.8, 1.22, take.length - 1.55, take.length - 1.13] as [Float] {
            yap += corgiKnock(t - b, peak: 0.045)
            if t >= b { last = b }
        }
        yap = min(1.2, yap)
        let wriggle = sin(t * 15) * bow * (1 - 0.5 * sat(yap))
        // Elbows down, rump up and going from side to side.
        pose.shift(V(-0.02 * bow - 0.018 * yap, 0, 0))
        pose.turn(front3, -0.34 * bow + 0.05 * yap, about: pose.hips)
        pose.bend(arch: -0.2 * bow)
        pose.roll { x in 0.24 * wriggle * ease((0.3 - x) / 1.1) }
        pose.paw(0)
        pose.paw(1)
        let shoulders = pose.shoulders
        let hop = last >= 0 ? 0.035 * corgiKnock(t - last - 0.02, peak: 0.05) : 0
        for i in 2..<4 {
            let side = CorgiLeg.all[i].side
            let flat = V(shoulders.x + 0.19, 0.043 + hop, 0.075 * side)
            pose.paw(
                i, at: mix3(pose.stood[i].toe, flat, sat(bow)),
                shank: mix3(pose.stood[i].shank, V(-1, 0.22, 0), sat(bow)), pole: V(-0.5, -1, 0.4 * side))
        }
        pose.head(nod: 0.36 * bow + 0.3 * yap, shift: V(0.01, 0.02, 0) * bow)
        face.jaw = mixf(face.jaw, 0.12, w * sat(bow))
        face.jaw = max(face.jaw, 0.32 * sat(yap) * w)
        face.back = (mixf(face.back.0, 0.4 * sat(yap), w), mixf(face.back.1, 0.4 * sat(yap), w))
    }

    // MARK: Over onto its back for its belly to be rubbed

    private func rollover(_ pose: inout CorgiPose, _ face: inout CorgiFace, _ take: Take) {
        let w = take.w, t = take.t, length = take.length
        let down = take.rise(0.08, 0.5) * (1 - take.rise(length - 0.7, length - 0.2))
        let over = take.rise(0.42, 1.0), on = take.rise(length - 1.5, length - 0.9)
        let rocking = take.span(1.05, length - 1.55, soft: 0.2)
        var phi = Float.pi * (over + on) + 0.3 * sin((t - 1.0) * 5.4) * rocking
        // From 0 on its feet to 1 on its back.
        let turned = 0.5 * (1 - cos(phi))
        if phi > 1.5 * Float.pi { phi -= 2 * Float.pi }
        // Its belly comes round to whoever is watching.
        let way: Float = pose.sk.toViewer.z >= 0 ? 1 : -1
        // Lying on its back it is on its withers, which stand higher than its belly hangs.
        // The tree's corgi is fuller in the coat than the sandbox's: higher on
        // its back, and higher still passing over its side, its widest way.
        let flank = sin(phi) * sin(phi)
        pose.shift(V(0, -(pose.hips.y - 0.16 - 0.12 * turned - 0.09 * flank) * down, 0))
        let middle = pose.sk.point(Bone.cloth[8], V(CorgiSpine.at[8], 0, 0))
        pose.turn(pose.way(right3), -phi * way, about: middle)
        // Paws in the air, the forepaws paddling, and one hind leg that runs.
        let aloft = ease(2 * over) * ease(2 * (1 - on))
        let paddle = sin(t * 6.5) * rocking
        let scratch = rocking * ease((sin(t * 2.6 - 1) - 0.1) / 0.3)
        for i in 0..<4 {
            let leg = CorgiLeg.all[i]
            let root = pose.sk.origin(leg.upper)
            let r = pose.sk.turn(Bone.cloth[leg.fore ? 13 : 2])
            let kick: Float = !leg.fore && leg.side * way > 0 ? 0.05 * sin(t * 40) * scratch : 0
            let flat: V = leg.fore ? V(0.17, -0.11, 0.075 * leg.side) : V(-0.2, -0.11, 0.09 * leg.side)
            let high: V =
                leg.fore
                ? V(0.075 + 0.025 * paddle * leg.side, -0.19, 0.06 * leg.side)
                : V(-0.01 + kick - 0.02 * paddle * leg.side, -0.215 + abs(kick) * 0.3, 0.07 * leg.side)
            var lying = root + r * mix3(flat, high, aloft)
            lying.y = max(lying.y, 0.046)
            let limp: V =
                leg.fore ? mix3(V(-1, 0.18, 0), V(-0.3, 0.95, 0), aloft) : mix3(V(1, 0.14, 0), V(0.5, 0.87, 0), aloft)
            // Lying flat the knees and elbows go out to the sides, not into the ground.
            let plain = V(leg.fore ? -1 : 1, 0, 0)
            let out: V = leg.fore ? V(-0.4, 0.15, leg.side) : V(0.2, 0.35, leg.side)
            let joint = mix3(plain, mix3(out, V(plain.x, 0, 0.2 * leg.side), aloft), down)
            pose.paw(
                i, at: mix3(pose.stood[i].toe, lying, down), shank: mix3(pose.stood[i].shank, r * limp, down),
                pole: r * joint, foot: r)
        }
        // The head lolls back with the crown on the ground and the ears flat.
        let lolling = turned * down
        pose.head(lift: 0.4 * lolling, shift: V(0, 0.135, 0) * lolling)
        face.back = (mixf(face.back.0, 2.0, w * lolling), mixf(face.back.1, 2.0, w * lolling))
        face.jaw = mixf(face.jaw, 0.25, w * lolling)
        face.lids = max(face.lids, 0.75 * lolling * w)
    }
}

/// What a romp asks of the face, each from nothing: the jaw open (radians),
/// the lids shut (0…1), and each ear flopped out
/// (`fold`) or laid back (`back`), the near one first.
fileprivate struct CorgiFace {
    var jaw: Float = 0
    var lids: Float = 0
    var fold: (Float, Float) = (0, 0)
    var back: (Float, Float) = (0, 0)

    /// The tree's ears are one piece each: laid back about the head's own
    /// side axis and flopped out about its length.
    func wearEars(_ sk: inout Skeleton) {
        let head = sk.turn(.head)
        for (ear, side, laid, folded) in [(Bone.earL, Float(1), back.0, fold.0), (.earR, Float(-1), back.1, fold.1)] {
            let lay = 0.42 * laid + 0.06 * folded, flop = 0.16 * folded
            guard abs(lay) + abs(flop) > 0.0001 else { continue }
            let r = rot(head * V(1, 0, 0), side * flop) * rot(head * V(0, 0, 1), lay)
            sk.move([ear], turn: r, about: sk.origin(ear))
        }
    }
}

/// Up to 1 and a little past it before it settles, starting from rest.
private func corgiSpring(_ x: Float, damping a: Float = 7, ringing b: Float = 11) -> Float {
    guard x > 0 else { return 0 }
    return 1 - exp(-a * x) * (cos(b * x) + a / b * sin(b * x))
}

/// A knock that dies away: nothing at 0, all of it after `peak` seconds.
private func corgiKnock(_ x: Float, peak: Float = 0.05) -> Float {
    x > 0 ? (x / peak) * exp(1 - x / peak) : 0
}

/// One blink, beginning at 0.
private func corgiWink(_ t: Float) -> Float {
    let x = t / 0.085
    return x > 0 && x < 2 ? ease(1 - abs(x - 1)) : 0
}

/// A burst of three quick jerks, from 0 to 1 and back, every so often.
private func corgiTwitch(_ t: Float, every: Float, seed: Float) -> Float {
    guard t > 0 else { return 0 }
    let n = floor(t / every)
    let x = t - n * every - 0.3 * every * corgiHash(Int(n) &* 13 &+ Int(seed * 977))
    guard x > 0, x < 0.48 else { return 0 }
    let beat = x / 0.16
    return sin(Float.pi * (beat - floor(beat))) * (1 - 0.25 * floor(beat))
}

private func corgiHash(_ n: Int) -> Float {
    var x = UInt32(truncatingIfNeeded: n) &* 0x9E37_79B1
    x ^= x >> 15
    x = x &* 0x85EB_CA77
    x ^= x >> 13
    x = x &* 0xC2B2_AE3D
    x ^= x >> 16
    return Float(x & 0xFF_FFFF) / 16_777_216
}

private func corgiSlerp(_ a: Rotation, _ b: Rotation, _ t: Float) -> Rotation {
    if t <= 0 { return a }
    if t >= 1 { return b }
    return Rotation(simd_slerp(simd_quatf(a), simd_quatf(b), t))
}

/// The circle it makes after its tail: a few whole turns, then a stop.
private struct CorgiChase {
    /// How far round it has gone, in radians, and how fast (0 to 1).
    let angle, rate: Float
    /// How far the back is bent round, and seconds since it stopped.
    let curl, dizzy: Float
    init(_ take: Take) {
        let begin: Float = 0.5, end = take.length - 1.45
        let turns: Float = end - begin > 2.9 ? 4 : 3
        let u = sat((take.t - begin) / (end - begin))
        angle = 2 * Float.pi * turns * (u - sin(2 * Float.pi * u) / (2 * Float.pi))
        rate = 0.5 * (1 - cos(2 * Float.pi * u))
        curl = take.rise(0.12, 0.6) * (1 - take.rise(end - 0.1, end + 0.3))
        dizzy = take.t - end
    }
}

/// A ball thrown in, a leap that meets it at the top, and the ball let go.
private struct CorgiCatch {
    static let gravity: Float = 13.4, radius: Float = 0.054
    /// When the ball comes in, how long it flies, and how fast the leap leaves the ground.
    static let thrown: Float = 0.3, flight: Float = 0.78, spring: Float = 3.0
    static let caught = thrown + flight
    static let off = caught - spring / gravity
    static let landed = caught + spring / gravity

    /// The soles above the ground and how fast they rise; in the air or not;
    /// how far the legs are folded, before the leap and after it.
    let height, climb, air, load: Float
    init(_ t: Float) {
        let x = t - Self.off, whole = Self.landed - Self.off
        let up = x > 0 && x < whole
        height = up ? Self.spring * x - 0.5 * Self.gravity * x * x : 0
        climb = up ? Self.spring - Self.gravity * x : 0
        air = ease((x + 0.02) / 0.07) * (1 - ease((x - whole + 0.07) / 0.07))
        let wound = ease((x + 0.34) / 0.26) * (1 - ease((x + 0.05) / 0.07))
        load = 0.8 * wound + 0.75 * corgiKnock(t - Self.landed, peak: 0.07)
    }

    /// The ball dropped from `start`: it falls, bounces lower each time and rolls on.
    static func drop(from start: V, after time: Float) -> (at: V, roll: Float) {
        var p = V(start.x, max(start.y, radius), 0), v = V(0.32, 0.8, 0), left = time
        var rolling = false
        for _ in 0..<6 {
            let hit = (v.y + sqrt(max(0, v.y * v.y + 2 * gravity * (p.y - radius)))) / gravity
            if left < hit {
                p += V(v.x * left, v.y * left - 0.5 * gravity * left * left, 0)
                left = 0
                break
            }
            p = V(p.x + v.x * hit, radius, 0)
            left -= hit
            v = V(v.x * 0.85, (gravity * hit - v.y) * 0.58, 0)
            if v.y < 0.3 { rolling = true; break }
        }
        if rolling {
            p.x += v.x * (1 - exp(-2.2 * left)) / 2.2
            p.y = radius
        }
        return (p, -(p.x - start.x) / radius)
    }
}

/// A leg of the rig: which bones, and which end of the body it is on.
private struct CorgiLeg {
    let upper, lower, end, foot: Bone
    let fore: Bool
    let side: Float
    var bones: [Bone] { [upper, lower, end, foot] }
    static let all = [
        CorgiLeg(upper: .thighL, lower: .calfL, end: .shinL, foot: .footL, fore: false, side: 1),
        CorgiLeg(upper: .thighR, lower: .calfR, end: .shinR, foot: .footR, fore: false, side: -1),
        CorgiLeg(upper: .armL, lower: .elbowL, end: .wristL, foot: .handL, fore: true, side: 1),
        CorgiLeg(upper: .armR, lower: .elbowR, end: .wristR, foot: .handR, fore: true, side: -1),
    ]
}

/// The rig's back at rest: the same numbers Quadruped has for the corgi
/// (hip 0.139, shoulder 0.623, back from 0.01 to 0.804, size 0.714, aspect 1.519).
private enum CorgiSpine {
    /// From the middle of the back to the hips or to the shoulders.
    static let half: Float = 0.2625
    /// Where each vertebra is along the body, from the middle of the back.
    static let at: [Float] = {
        let rings = 73, count = Bone.cloth.count
        var sum = [Float](repeating: 0, count: count), n = sum
        for ring in 0...rings {
            let band = min(count - 1, ring * count / (rings + 1))
            sum[band] += (mixf(0.01, 0.804, Float(ring) / Float(rings)) - 0.381) * 1.08457
            n[band] += 1
        }
        return zip(sum, n).map { $0 / max(1, $1) }
    }()
    static let joints = 2...12
    /// What is ahead of each joint of the back, and goes with it when it bends.
    static let front: [Bone] =
        [.neck, .head, .earL, .earR, .nose] + CorgiLeg.all[2].bones + CorgiLeg.all[3].bones
    static let ahead: [[Bone]] = (0..<Bone.cloth.count).map { j in
        Array(Bone.cloth[min(Bone.cloth.count, j + 1)...]) + front
    }
    static let rear: [Bone] = Array(Bone.cloth[0...2]) + CorgiLeg.all[0].bones + CorgiLeg.all[1].bones
}

/// A turn's hold on the body. Everything asked of it is given at full
/// strength and applied by the weight of the turn, so that at no weight the
/// body is exactly what the rig made.
private struct CorgiPose {
    var sk: Skeleton
    let w: Float
    /// How the rig stood each leg, before anything here moved it.
    let stood: [(toe: V, shank: V, foot: Rotation)]

    init(_ sk: Skeleton, w: Float) {
        self.sk = sk
        self.w = w
        stood = CorgiLeg.all.map { leg in
            let toe = sk.origin(leg.foot)
            return (toe, simd_normalize(sk.origin(leg.end) - toe), sk.turn(leg.foot))
        }
    }

    /// The joints of the hind legs and of the forelegs with the back.
    var hips: V { sk.point(Bone.cloth[2], V(-CorgiSpine.half, 0, 0)) }
    var shoulders: V { sk.point(Bone.cloth[13], V(CorgiSpine.half, 0, 0)) }
    /// One of the body's own directions (x to its head, y out of its back,
    /// z to its near side) as it lies now, at the hips or at the shoulders.
    func way(_ local: V, fore: Bool = false) -> V { sk.turn(Bone.cloth[fore ? 13 : 2]) * local }

    mutating func shift(_ by: V) { sk.moveAll(by: by * w) }
    /// Lift the whole body as far as its lowest paw has gone below the
    /// lowest paw the rig stood. Nothing happens at no weight.
    mutating func keepPawsOnFloor() {
        let floor = stood.map(\.toe.y).min() ?? 0
        let low = CorgiLeg.all.map { sk.origin($0.foot).y }.min() ?? floor
        if low < floor { sk.moveAll(by: V(0, floor - low, 0)) }
    }
    mutating func turn(_ axis: V, _ angle: Float, about pivot: V) {
        sk.moveAll(turn: rot(simd_normalize(axis), angle * w), about: pivot)
    }

    /// Bend the back between the hips and the shoulders, the hips staying
    /// where they are. `arch` humps it, `curl` brings the head round to the
    /// near side, `twist` rolls the chest over to the near side: radians,
    /// in all, from one end to the other.
    mutating func bend(arch: Float = 0, curl: Float = 0, twist: Float = 0) {
        let n = Float(CorgiSpine.joints.count)
        for j in CorgiSpine.joints {
            let band = Bone.cloth[j]
            let pivot = sk.point(band, V(0.5 * (CorgiSpine.at[j] + CorgiSpine.at[j + 1]), 0, 0))
            let r = sk.turn(band)
            let q = rot(r * front3, -arch * w / n) * rot(r * up3, -curl * w / n) * rot(r * right3, twist * w / n)
            sk.move(CorgiSpine.ahead[j], turn: q, about: pivot)
        }
    }

    /// Roll each part of the back about its own length: `angle` is given
    /// where along the body, from -1 at the rump to 1 at the chest.
    mutating func roll(_ angle: (Float) -> Float) {
        for (i, band) in Bone.cloth.enumerated() {
            let x = CorgiSpine.at[i]
            let r = sk.turn(band)
            let q = rot(r * right3, angle(max(-1, min(1, x / CorgiSpine.half))) * w)
            let pivot = sk.point(band, V(x, 0, 0))
            if i == 2 {
                sk.move(CorgiSpine.rear, turn: q, about: pivot)
            } else if i == 13 {
                sk.move(Array(Bone.cloth[13...]) + CorgiSpine.front, turn: q, about: pivot)
            } else if i > 2 && i < 13 {
                sk.move([band], turn: q, about: pivot)
            }
        }
    }

    /// Where the knee or the elbow goes: the rig's own rule, in space.
    private static func knee(_ a: V, _ b: V, _ l1: Float, _ l2: Float, toward pole: V) -> V {
        let delta = b - a
        let length = max(0.0001, simd_length(delta))
        let axis = delta / length
        let full = l1 + l2, soft = 0.035 * full, firm = full - soft
        let reach = length > firm ? firm + soft * (1 - exp((firm - length) / soft)) : length
        let d = min(full - 0.00001, max(abs(l1 - l2) + 0.00001, reach))
        let x = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
        let y = sqrt(max(0, l1 * l1 - x * x))
        var across = pole - simd_dot(pole, axis) * axis
        if simd_length_squared(across) < 1e-10 {
            across = abs(axis.y) < 0.9 ? up3 : right3
            across -= simd_dot(across, axis) * axis
        }
        return a + axis * (x * length / d) + simd_normalize(across) * y
    }

    /// Put a paw down, or hold it up. `toe` is where the paw is, `shank` the
    /// way from the paw up to the hock or the wrist, `pole` the way the knee
    /// or the elbow points, `foot` how the paw is turned. Whatever is left
    /// out stays as the rig stood that leg, however the body has moved since.
    mutating func paw(_ i: Int, at toe: V? = nil, shank: V? = nil, pole: V? = nil, foot: Rotation? = nil) {
        let leg = CorgiLeg.all[i], was = stood[i]
        let root = sk.origin(leg.upper)
        let knee0 = sk.origin(leg.lower), ankle0 = sk.origin(leg.end), toe0 = sk.origin(leg.foot)
        let l1 = sk.rests[leg.upper.rawValue], l2 = sk.rests[leg.lower.rawValue], l3 = sk.rests[leg.end.rawValue]
        var goal = mix3(was.toe, toe ?? was.toe, w)
        let carried = simd_normalize(ankle0 - toe0)
        let up = simd_normalize(mix3(carried, simd_normalize(shank ?? was.shank), w))
        var ankle = goal + up * l3
        // Out of reach: as far as the leg goes.
        let most = (l1 + l2) * 1.1
        let span = simd_length(ankle - root)
        if span > most {
            ankle = root + (ankle - root) * (most / span)
            goal = ankle - up * l3
        }
        let axis = simd_normalize(ankle0 - root)
        var bent = (knee0 - root) - simd_dot(knee0 - root, axis) * axis
        let plain = way(right3, fore: leg.fore) * (leg.fore ? -1 : 1)
        bent = simd_length_squared(bent) > 1e-8 ? simd_normalize(bent) : plain
        let wanted = pole.map { simd_normalize($0) } ?? plain
        let knee = Self.knee(root, ankle, l1, l2, toward: mix3(bent, wanted, w))
        sk.corgiAim(leg.upper, from: root, to: knee)
        sk.corgiAim(leg.lower, from: knee, to: ankle)
        sk.corgiAim(leg.end, from: ankle, to: goal)
        sk.put(leg.foot, at: goal, rot: corgiSlerp(sk.turn(leg.foot), foot ?? was.foot, w))
    }

    /// Move and turn the head, with its ears, from how the body carries it:
    /// `nod` raises the nose, `turn` brings it round to the near side,
    /// `tilt` rolls the crown over to the near side. The neck follows.
    /// `lift` raises the nose as the viewer sees it, however the head lies.
    mutating func head(nod: Float = 0, turn: Float = 0, tilt: Float = 0, lift: Float = 0, shift: V = .zero) {
        let skull: [Bone] = [.head, .earL, .earR, .nose]
        sk.move(skull, by: shift * w)
        let r = sk.turn(.head)
        let local = ry(-turn * w) * rz(nod * w) * rx(tilt * w)
        sk.move(skull, turn: rz(lift * w) * r * local * r.transpose, about: sk.origin(.head))
        sk.corgiAim(.neck, from: sk.origin(.neck), to: sk.origin(.head))
    }
}

extension Skeleton {
    /// Point a segment that hangs from `a` at `b`, by the least turn from
    /// the way it points now, drawn out or in to end there as far as the
    /// rig lets a segment go.
    fileprivate mutating func corgiAim(_ bone: Bone, from a: V, to b: V) {
        let d = b - a
        let length = simd_length(d)
        guard length > 1e-5 else { return }
        let r = turn(bone)
        let rest = rests[bone.rawValue]
        let span: Float = rest > 0.0001 ? max(0.52, min(1.2, length / rest)) : 1
        put(bone, at: a, rot: Skeleton.swing(from: r * V(0, -1, 0), to: d) * r, scale: V(1, span, 1))
    }
}
