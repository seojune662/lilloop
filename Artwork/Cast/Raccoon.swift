import CoreGraphics
import Foundation
import LoopCore
import simd

/// The raccoon: what it has besides the rig it shares, and how each of its
/// turns (LoopCore/Antics/Raccoon.swift) looks. See Cast.swift.
struct RaccoonCast: CastMember {
    func direct(_ m: inout LiveMotion) {
        directTouchAndRest(&m)
        directUpright(&m)
    }
    func tune(_ study: inout Quadruped.Study) { QuadrupedFigure.tune(.raccoon, &study) }
    func build(_ mesh: inout Skin, paint: Int) {
        if let figure = QuadrupedFigure.loaded(.raccoon) {
            // The model is the whole raccoon; only the things of its turns
            // are made here (the basin and acorn on paint + 2, as without it).
            buildIndividuality(&mesh, page: paint)
            buildUpright(&mesh, page: paint)
            QuadrupedFigure.bind(&mesh, figure, page: paint + 1)
            return
        }
        AnimalPaws.build(&mesh, actor: .raccoon, paint: QuadrupedFinish.paw(paint + 3))
        NaturalAnimalHead.build(&mesh, actor: .raccoon, page: paint + 1)
        buildIndividuality(&mesh, page: paint)
        buildUpright(&mesh, page: paint)
        QuadrupedFinish.limbs(&mesh, actor: .raccoon, page: paint + 3)
        QuadrupedFinish.compact(&mesh)
    }
    func finish(_ sk: inout Skeleton, _ m: LiveMotion) {
        finishIndividuality(&sk, m)
        if let name = m.act?.name, name == "treasurePolish" || name == "tailComb" {
            settleGroomingTail(&sk)
        }
        let face = finishUpright(&sk, m)
        NaturalAnimalHead.finish(&sk, m, actor: .raccoon)
        expressUpright(&sk, m, face)
    }
}

// MARK: - Personal prop work
extension RaccoonCast {
    private static let individualityColors = Swatches([
        0xE6C992, 0x426B73, 0x70AEB3, 0x628A41, 0xAC753E, 0xF3EFE0, 0x4D392C, 0xCF7861,
    ])
    func pages() -> [CGImage] {
        if let figure = QuadrupedFigure.loaded(.raccoon) {
            return [Self.individualityColors.page(), figure.page, WildProps.page()].compactMap { $0 }
        }
        return [Self.individualityColors.page(), NaturalAnimalHead.page(.raccoon), WildProps.page()].compactMap { $0 } + QuadrupedFinish.pages(.raccoon)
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

        WildProps.basin(&mesh, bone: .prop0, page: page + 2)
        WildProps.water(&mesh, bone: .prop1, page: page + 2)
        WildProps.acorn(&mesh, bone: .prop2, page: page + 2)
        for bone in [Bone.prop3, .prop4] { WildProps.drop(&mesh, bone: bone, page: page + 2) }
        for (at, size) in [
            (V(0, -0.06, 0), V(0.22, 0.018, 0.18)), (V(0, 0, -0.085), V(0.22, 0.13, 0.012)),
            (V(-0.105, 0, 0), V(0.012, 0.13, 0.18)), (V(0.105, 0, 0), V(0.012, 0.13, 0.18)),
        ] {
            mesh.box(.prop5, ink(4), at: at, size: size)
        }
        mesh.box(.prop6, ink(0), at: V(0, 0, 0.085), size: V(0.23, 0.018, 0.18))
        mesh.box(.prop7, ink(1, gloss: 0.8), size: V(0.026, 0.038, 0.012))
        mesh.ball(.prop8, ink(2, gloss: 0.9), radii: V(0.035, 0.021, 0.026))

    

        mesh.lathe(.prop9, ink(4),
            profile: [(0, 0.01), (0.008, 0.053), (0.045, 0.074), (0.085, 0.065), (0.10, 0.050)], sides: 18)
        mesh.lathe(.prop10, ink(0),
            profile: [(0, 0.050), (0.025, 0.042), (0.030, 0.042), (0.027, 0.036), (0.004, 0.044)], sides: 18)
        for bone in [Bone.prop11, .prop12] {
            mesh.rod(bone, ink(5), from: .zero, to: V(0, -0.09, 0), radius: 0.003, sides: 6)
            mesh.ball(bone, ink(0), at: V(0, -0.09, 0), radii: V(repeating: 0.007), rings: 5, sides: 8)
        }
        mesh.box(.prop13, ink(7), size: V(0.07, 0.004, 0.06))
        for x: Float in [-0.025, -0.012, 0, 0.012, 0.025] {
            mesh.rod(.prop13, ink(0), from: V(x, 0.003, -0.03), to: V(x, 0.003, 0.03), radius: 0.001)
        }
        for direction in [V(1, 0, 0), V(0, 1, 0), V(0, 0, 1)] {
            mesh.rod(.prop14, Self.individualityColors.paint(5, on: page, glow: 0.65),
                from: -direction * 0.018, to: direction * 0.018, radius: 0.002, end: 0.0005, sides: 5)
        }

    
        buildHabitKit(&mesh, page: page)
    }

    private func finishIndividuality(_ sk: inout Skeleton, _ m: LiveMotion) {
        defer { finishHabits(&sk, m) }
        defer { finishTouchAndRest(&sk, m) }
        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        guard a.name == "rinse" || a.name == "lockbox" else { return }
        let work = a.during(0.05, 0.94, soft: 0.10)
        individualityLook(&sk, pitch: -0.38 * work, w: w)
        if a.name == "rinse" {
            let tray = V(0.43, 0.006, side * 0.02), water: Float = 0.052
            sk.put(.prop0, at: tray, scale: work * w)
            sk.put(.prop1, at: tray + V(0, water + 0.0015 * sin(a.t * 12), 0),
                   rot: ry(0.05 * sin(a.t * 5)),
                   scale: V(1 + 0.025 * sin(a.t * 9), 1, 1 - 0.025 * sin(a.t * 9)) * (work * w))
            let rub = a.during(0.22, 0.65)
            let lift = a.ramp(0.66, 0.77) * (1 - a.ramp(0.83, 0.92))
            let wanted = tray + V(0.02 * sin(a.t * 11) * rub, 0.063 + 0.19 * lift, side * 0.025)
            var palms = [V]()
            for front in [true, false] {
                let z: Float = front ? 1 : -1
                let bone: Bone = front ? .handL : .handR
                let finger = sk.turn(bone) * V(0.071, -0.031, 0)
                let end = individualityHand(&sk, near: front,
                    to: wanted + V(0.010 * sin(a.t * 12 + z), -0.010, z * 0.024) - finger, w: work * w)
                palms.append(end + finger)
            }
            // Keep the wet acorn in the two solved paws even near reach limits.
            let measured = (palms[0] + palms[1]) * 0.5 - V(0.010 * sin(a.t * 12) * cos(1), -0.010, 0)
            let nut = mix3(wanted, measured, a.during(0.18, 0.90) * w)
            sk.put(.prop2, at: nut, rot: ry(a.t * 2 * rub) * rz(0.08 * sin(a.t * 8) * lift), scale: work * w)
            for (i, bone) in [Bone.prop3, .prop4].enumerated() {
                let f = (a.t * 2.8 + Float(i) * 0.5).truncatingRemainder(dividingBy: 1)
                let sign: Float = i == 0 ? -1 : 1
                let falling = lift > 0.05
                let floor = tray.y + water + 0.003
                let source = max(floor + 0.025, nut.y - 0.032)
                let splash = tray + V(sign * 0.080 * f, water + 0.085 * sin(.pi * f), side * 0.070)
                let drip = V(nut.x + sign * 0.025 * f, source - (source - floor) * f * f, nut.z + side * 0.025 * f)
                let visible = falling ? a.during(0.66, 0.92) : rub
                let fade = ease(f / 0.10) * (1 - ease((f - 0.86) / 0.14))
                sk.put(bone, at: falling ? drip : splash,
                       scale: V(0.8, falling ? 1.15 : 0.9, 0.8) * (visible * fade * work * w))
            }
        } else {
            let box = V(0.44, 0.065, 0)
            let open = a.ramp(0.27, 0.40) * (1 - a.ramp(0.78, 0.9))
            let retrieve = a.ramp(0.44, 0.57) * (1 - a.ramp(0.66, 0.76))
            sk.put(.prop5, at: box, scale: work * w)
            sk.put(.prop6, at: box + V(0, 0.065, -0.085), rot: rx(-1.65 * open), scale: work * w)
            sk.put(.prop7, at: box + V(0, 0.045, 0.10), rot: rx(0.85 * a.during(0.18, 0.33)), scale: work * w)
            let shiny = mix3(box + V(0, 0.015, 0), sk.point(.head, V(0.12, -0.055, side * 0.025)), retrieve)
            sk.put(.prop8, at: shiny, rot: ry(a.t * 2), scale: work * w * open)
            individualityHand(
                &sk, near: near,
                to: mix3(box + V(0, 0.045, side * 0.09), shiny + V(0, -0.02, side * 0.025), a.ramp(0.35, 0.45)),
                w: work * w)
            individualityHand(&sk, near: !near, to: box + V(-0.06, 0.06, -side * 0.06), w: work * w * open)
            individualityLook(&sk, pitch: 0.25 * retrieve, yaw: 0.16 * sin(a.t * 4) * retrieve, w: w)
        }

    }
}

// MARK: - Touch responses and quiet moments
extension RaccoonCast {
    private func finishTouchAndRest(_ sk: inout Skeleton, _ m: LiveMotion) {
        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        let work = a.during(0.05, 0.94, soft: 0.10)
        switch a.name {
        case "stash":
            let take = a.ramp(0.12, 0.28), put = a.ramp(0.35, 0.50), close = a.ramp(0.52, 0.68)
            let bag = V(0.38, 0.04, side * 0.065)
            let mouth = bag + V(0, 0.13, 0)
            let stone = mix3(V(0.31, 0.035, side * 0.10), mouth + V(-0.04, 0.06 * sin(.pi * put), 0), take)
            sk.put(.prop9, at: bag, scale: V(1 + 0.06 * put, 1, 1 + 0.06 * put) * (work * w))
            sk.put(
                .prop10, at: bag + V(0, 0.10, 0),
                scale: V(1 - 0.65 * close, 1, 1 - 0.65 * close) * (work * w))
            if put < 0.999 { sk.put(.prop8, at: stone, rot: ry(put * 2), scale: (1 - put) * work * w) }
            for (front, bone, z) in [(true, Bone.prop11, Float(1)), (false, Bone.prop12, Float(-1))] {
                let target = mouth + V((front ? 1 : -1) * 0.11 * close, 0.01, z * 0.045)
                let hand = individualityHand(
                    &sk, near: front,
                    to: mix3(stone + V(0, 0.01, z * 0.025), target, close), w: work * w)
                let from = mouth + V(0, 0, z * 0.02 * (1 - close))
                let delta = hand - from
                sk.put(
                    bone, at: from, rot: Skeleton.swing(from: V(0, -1, 0), to: delta),
                    scale: V(1, max(0.02, simd_length(delta) / 0.09), 1) * (work * w * put))
            }
            individualityLook(&sk, pitch: -0.28 * (1 - close), yaw: -side * 0.35 * a.during(0.68, 0.87), w: w)
        case "treasurePolish":
            let polish = a.during(0.23, 0.72)
            let shoulder = sk.origin(near ? .armR : .armL)
            let support = individualityHand(
                &sk, near: !near,
                to: V(shoulder.x + 0.14, shoulder.y - 0.13, side * 0.14), w: work * w)
            let stone = support + V(0.025, 0.024, side * 0.015)
            sk.put(.prop8, at: stone, rot: ry(0.45 * sin(a.t * 4) * polish), scale: work * w)
            let rub = V(0.025 * sin(a.t * 10), 0.010 * cos(a.t * 10), side * 0.035) * polish
            let hand = individualityHand(&sk, near: near, to: stone + rub + V(0, 0.015, side * 0.02), w: work * w)
            sk.put(
                .prop13, at: hand + V(0.01, 0.012, side * 0.035),
                rot: rx(side * 0.85) * rz(0.16 * sin(a.t * 10) * polish), scale: work * w)
            let shine = a.during(0.74, 0.86)
            if shine > 0.0001 {
                sk.put(.prop14, at: stone + V(0, 0.025, side * 0.025), rot: rz(a.t * 2), scale: shine * work * w)
            }
            individualityLook(&sk, pitch: -0.26 * work + 0.10 * shine, yaw: side * 0.08 * shine, w: w)
        default: break
        }

    }
    private func directTouchAndRest(_ m: inout LiveMotion) {
        defer { directHabits(&m) }

        guard let a = Take(m) else { return }
        if a.name == "stash" { m.load += CGFloat(0.18 * a.during(0.10, 0.40) * a.w) }
        if a.name == "treasurePolish" {
            m.sit = max(m.sit, CGFloat(0.62 * a.during(0.10, 0.90, soft: 0.12) * a.w))
        }

    }
}

// MARK: - Personal habits and equipment
extension RaccoonCast {
    private func buildHabitKit(_ mesh: inout Skin, page: Int) {
        func ink(_ n: Int, gloss: Float = 0) -> Paint { Self.individualityColors.paint(n, on: page, gloss: gloss) }

        for k in 0..<40 {
            let a = Float(k) * 2 * .pi / 40, b = Float(k + 1) * 2 * .pi / 40
            mesh.rod(
                .prop15, ink(1, gloss: 0.8), from: V(0.062 * cos(a), 0.062 * sin(a), 0),
                to: V(0.062 * cos(b), 0.062 * sin(b), 0), radius: 0.005, sides: 8)
        }
        mesh.rod(.prop23, ink(4), from: .zero, to: V(0, -0.12, 0), radius: 0.010)
        mesh.rod(.prop15, ink(5), from: V(-0.035, 0.035, 0.003), to: V(-0.012, 0.049, 0.003), radius: 0.002)
        mesh.lathe(.prop16, ink(1), profile: [(0, 0.01), (0.01, 0.08), (0.026, 0.065), (0.03, 0.015)], sides: 18)
        mesh.rod(.prop16, ink(4), from: V(0, 0.02, 0), to: V(0, 0.28, 0), radius: 0.009)
        for k in -2...2 {
            let a = Float(k) * 0.18
            mesh.rod(
                .prop16, ink(0), from: V(0.045 * sin(a), 0.23 + 0.045 * cos(a), 0.012),
                to: V(0.053 * sin(a), 0.23 + 0.053 * cos(a), 0.012), radius: 0.0018)
        }
        mesh.rod(.prop17, ink(0, gloss: 0.45), from: V(-0.16, 0, 0), to: V(0.16, 0, 0), radius: 0.006)
        mesh.ball(.prop17, ink(1), radii: V(repeating: 0.013))
        for bone in [Bone.prop18, .prop19] {
            mesh.lathe(
                bone, ink(1, gloss: 0.5),
                profile: [(-0.006, 0.01), (0, 0.06), (0.010, 0.065), (0.013, 0.060), (0.005, 0.01)], sides: 18)
            for x: Float in [-1, 1] {
                mesh.rod(bone, ink(0), from: V(x * 0.045, 0.009, 0), to: V(0, 0.12, 0), radius: 0.002)
            }
        }
        // The weight always rides on the right pan, so it is built on that pan's bone;
        // prop20 carries the tongue of the turns from the cast sandbox.
        mesh.lathe(
            .prop19, ink(0, gloss: 0.65), at: V(0, 0.015, 0),
            profile: [(0, 0.01), (0, 0.03), (0.035, 0.028), (0.04, 0.01)], sides: 12)
        mesh.box(.prop21, ink(4), at: V(0, 0.015, 0), size: V(0.085, 0.018, 0.018))
        mesh.rod(.prop21, ink(0), from: V(-0.06, 0.015, 0), to: V(-0.04, 0.015, 0), radius: 0.008)
        for k in 0..<8 {
            let x = Float(k) * 0.010 - 0.034
            mesh.rod(.prop21, ink(0), from: V(x, 0.008, 0), to: V(x, -0.025, 0), radius: 0.0025, end: 0.001)
        }
        for k in 0..<5 {
            let f = Float(k)
            mesh.ball(
                .prop22, ink(k % 2 == 0 ? 5 : 1), at: V(0.014 * cos(f * 2), 0.008 * sin(f * 3), 0.006 * sin(f)),
                radii: V(0.012, 0.006, 0.004), rot: rz(f), rings: 5, sides: 8)
        }

    }
    private func finishHabits(_ sk: inout Skeleton, _ m: LiveMotion) {

        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        let work = a.during(0.05, 0.94, soft: 0.10)
        switch a.name {
        case "inspectPoke":
            let peer = a.ramp(0.12, 0.31) * (1 - a.ramp(0.73, 0.90))
            individualityLook(&sk, pitch: -0.07 * peer, yaw: side * 0.10 * sin(a.t * 4) * peer, w: w)
            let eye = sk.point(.head, V(0.15, 0.040, side * 0.065)) + sk.toViewer * 0.075
            let rest = sk.point(.trunk, V(0.20, 0.04, side * 0.10))
            let glass = mix3(rest, eye, peer)
            let hand = individualityHand(&sk, near: near, to: glass - V(0, 0.14, 0), w: work * w, steady: true)
            sk.put(.prop15, at: glass, rot: sk.facingViewer, scale: work * w)
            let handleTop = glass - V(0, 0.062, 0), delta = hand - handleTop
            sk.put(.prop23, at: handleTop, rot: Skeleton.swing(from: V(0, -1, 0), to: delta),
                scale: V(1, simd_length(delta) / 0.12, 1) * (work * w))
            individualityHand(&sk, near: !near, to: sk.point(.trunk, V(0.14, 0.04, -side * 0.09)), w: peer * w, steady: true)
        case "balance":
            let set = a.ramp(0.32, 0.48)
            let since = max(0, a.t - a.length * 0.48)
            let tilt = -0.16 * (1 - set) + 0.10 * sin(since * 11) * exp(-since * 2.6) * set
            let base = V(0.45, 0.005, side * 0.07), beam = base + V(0, 0.28, 0)
            let turn = rz(tilt)
            let left = beam + turn * V(-0.14, 0, 0) - V(0, 0.12, 0)
            let right = beam + turn * V(0.14, 0, 0) - V(0, 0.12, 0)
            sk.put(.prop16, at: base, scale: work * w)
            sk.put(.prop17, at: beam, rot: turn, scale: work * w)
            sk.put(.prop18, at: left, scale: work * w); sk.put(.prop19, at: right, scale: work * w)
            let lift = a.ramp(0.13, 0.34)
            let nut =
                mix3(V(0.25, 0.05, side * 0.09), left + V(0, 0.042, 0), lift)
                + V(0, 0.08 * sin(.pi * lift) * (1 - set), 0)
            sk.put(.prop2, at: nut, rot: rz(-0.15 * set), scale: work * w)
            individualityHand(&sk, near: near, to: nut + V(0, 0.015, side * 0.025), w: a.during(0.10, 0.55) * w)
            individualityLook(&sk, pitch: -0.30 * work, yaw: 0.08 * sin(a.t * 3) * a.during(0.55, 0.82), w: w)
        case "tailComb":
            let curl = a.ramp(0.12, 0.32) * (1 - a.ramp(0.78, 0.92))
            let points = curledTail(&sk, amount: curl * w, side: side)
            let pass = a.during(0.31, 0.77)
            let stroke = 0.5 + 0.5 * sin(a.t * 6)
            let target = mix3(points[7], points[11], stroke) + V(0, 0.105, side * 0.045)
            let hand = individualityHand(&sk, near: near, to: target, w: pass * w)
            sk.put(
                .prop21, at: hand + V(0, -0.020, side * 0.015), rot: sk.facingViewer * rz(0.16 * sin(a.t * 6)),
                scale: work * w * pass)
            let shed = (a.t * 0.8).truncatingRemainder(dividingBy: 1)
            let tuft = sin(.pi * shed) * pass * work * w
            if tuft > 0.0001 {
                sk.put(
                    .prop22, at: V(hand.x - 0.04 * shed, max(0.02, hand.y - 0.18 * shed), hand.z), rot: rz(shed * 2),
                    scale: tuft)
            }
            individualityLook(&sk, pitch: -0.38 * pass, w: w)
        default: break
        }

    }
    private func directHabits(_ m: inout LiveMotion) {
        guard let a = Take(m) else { return }

        if a.name == "balance" { m.load += CGFloat(0.13 * a.during(0.10, 0.55) * a.w) }
        if a.name == "tailComb" { m.load += CGFloat(0.10 * a.during(0.18, 0.85) * a.w) }

    }

    /// Let the tail settle onto its fur, including during the entry to a seated pose.
    /// Keep the root, paws, each segment length and each segment's axial twist.
    private func settleGroomingTail(_ sk: inout Skeleton) {
        let link = max(0.001, simd_length(sk.origin(.tail1) - sk.origin(.tail0)))
        let floor: Float = 0.074
        var at = sk.origin(.tail0)
        for bone in Bone.tail {
            let old = sk.turn(bone), direction = old * V(0, -1, 0)
            let dy = min(link, max(-link, max(direction.y * link, floor - at.y)))
            var across = V(direction.x, 0, direction.z)
            if simd_length_squared(across) < 1e-8 { across = V(1, 0, 0) }
            let delta = simd_normalize(across) * sqrt(max(0, link * link - dy * dy)) + V(0, dy, 0)
            let turn = Skeleton.swing(from: direction, to: simd_normalize(delta)) * old
            sk.put(bone, at: at, rot: turn)
            at += delta
        }
    }

    /// The original tail links keep their lengths while the tip curls within paw reach.
    private func curledTail(_ sk: inout Skeleton, amount: Float, side: Float) -> [V] {
        let link = max(0.001, simd_length(sk.origin(.tail1) - sk.origin(.tail0)))
        var at = sk.origin(.tail0), points = [V]()
        for (i, bone) in Bone.tail.enumerated() {
            let t = (Float(i) + 0.5) / 12
            let wanted = Skeleton.swing(
                from: V(0, -1, 0), to: V(0.20 + 1.0 * t, -0.80 + 0.90 * t, side * 0.85 * (1 - 0.45 * t)))
            let turn = Rotation(simd_slerp(simd_quatf(sk.turn(bone)), simd_quatf(wanted), sat(amount)))
            points.append(at); sk.put(bone, at: at, rot: turn); at += turn * V(0, -link, 0)
        }
        return points
    }

}

// MARK: - Sitting up, standing, napping and being caught
// Six turns from the cast sandbox, posed on this rig and this head: the back
// curled upright or the body reared on its hind legs, arms placed by hand,
// the tail laid out along the ground, and the lids, jaw and a tongue on the
// head as it is.
extension RaccoonCast {
    /// The turns this section poses. Nothing here touches any other.
    private static let uprightTurns: Set<String> = ["scheme", "scout", "nibble", "nap", "raspberry", "caught"]
    /// Shown only in `raspberry`, `nibble` and `nap`, on the bone the scale's weight no longer needs.
    private static let tongue = Bone.prop20
    /// The rig's measures for this body (`Quadruped.Study` for the raccoon).
    private static let unitsX: Float = 1.866 * 0.681
    private static let neckLength: Float = 0.2244
    /// How high a tail link's middle stays above the ground, fur and all, as the rig keeps it.
    private static let tailFloor: Float = 0.074
    private static let forehand: [Bone] = [
        .neck, .head, .earL, .earR, .nose, .armL, .armR, .elbowL, .elbowR, .wristL, .wristR, .handL, .handR,
    ]

    /// What the face is doing: how far the lids are down, how far the jaw
    /// is open (radians) and how far the tongue is out, each from 0.
    private struct UprightFace {
        var lids: Float = 0, jaw: Float = 0, tongue: Float = 0, flap: Float = 0
    }

    /// How the body is held, on top of what the rig does. A function of the
    /// take alone, so that `direct` and `finish` agree about it.
    private struct Upright {
        /// On its haunches, as the rig sits (0…1).
        var sit: Float = 0
        /// The back bent upright between hips and shoulders, in radians.
        var curl: Float = 0
        /// The whole body turned up about the hips, in radians.
        var rear: Float = 0
        /// Gathered, as before a jump (0…1).
        var load: Float = 0
    }

    private func buildUpright(_ mesh: inout Skin, page: Int) {
        // A tongue, its root at the bone, lying along its own x.
        mesh.ball(
            Self.tongue, Self.individualityColors.paint(7, on: page, gloss: 0.35), at: V(0.024, 0, 0),
            radii: V(0.033, 0.006, 0.016), rings: 8, sides: 12)
    }

    private func upright(_ take: Take) -> Upright {
        var p = Upright()
        // Up within the first half second, down again in the last.
        let up = take.span(0, take.length - 0.08, soft: 0.5)
        switch take.name {
        case "scheme":
            p.sit = up
            p.curl = 0.78 * settle(take.t / 0.7) * ease((take.length - 0.08 - take.t) / 0.5)
        case "scout":
            let out = ease((take.length - 0.1 - take.t) / 0.45)
            let rise = settle((take.t - 0.24) / 1.15) * out
            let spots = take.during(0.62, 0.84, soft: 0.035)
            p.rear = (1.02 + 0.035 * sin(1.9 * take.t) - 0.2 * spots) * rise
            p.curl = (0.3 + 0.1 * spots) * rise
            // Gathered before it rises, and the knees give as it comes down.
            p.load = 0.5 * bump(take.t, 0.17, 0.2) + 0.3 * bump(take.t, take.length - 0.02, 0.22)
        case "nibble":
            let now = eating(take)
            p.sit = up
            p.curl = (0.7 + 0.03 * now.gnaw * sin(22 * take.t) + 0.05 * now.lick) * settle(take.t / 0.7)
                * ease((take.length - 0.08 - take.t) / 0.5)
        case "nap":
            p.load = (0.93 + 0.03 * sin(2.4 * take.t)) * napping(take).down
        case "raspberry":
            p.sit = take.span(0, take.length - 0.05, soft: 0.35)
            p.curl = (0.74 + 0.04 * sin(12 * take.t)) * settle(take.t / 0.4) * ease((take.length - 0.05 - take.t) / 0.4)
        case "caught":
            p.sit = take.span(0, take.length - 0.05, soft: 0.3)
            p.curl = 0.8 * settle(take.t / 0.32) * ease((take.length - 0.05 - take.t) / 0.4)
        default: break
        }
        return p
    }

    /// From 0 to 1 with one overshoot, as a body that arrives and settles.
    private func settle(_ x: Float) -> Float {
        guard x > 0 else { return 0 }
        return 1 - exp(-5.5 * x) * cos(7.5 * x)
    }
    /// 1 at `centre`, falling smoothly to 0 at `half` either side of it.
    private func bump(_ x: Float, _ centre: Float, _ half: Float) -> Float { ease(1 - abs(x - centre) / half) }
    /// The z of the side turned away from whoever is watching.
    private func away(_ sk: Skeleton) -> Float { sk.toViewer.z >= 0 ? -1 : 1 }
    private func fract(_ x: Float) -> Float { x - floor(x) }

    private func directUpright(_ m: inout LiveMotion) {
        guard let take = Take(m), Self.uprightTurns.contains(take.name) else { return }
        let p = upright(take), w = CGFloat(take.w)
        m.sit = max(m.sit, w * CGFloat(p.sit))
        m.load += w * CGFloat(p.load)
    }

    private func finishUpright(_ sk: inout Skeleton, _ m: LiveMotion) -> UprightFace {
        var face = UprightFace()
        guard let take = Take(m), take.w > 0, Self.uprightTurns.contains(take.name) else { return face }
        let t = Float(m.seconds), grip = Float(m.grip)
        let p = upright(take)
        // Sitting, the rump is rounded under it and the tail lies along the ground.
        let seated = p.sit * take.w * (1 - Float(m.air) * (1 - grip)) * (1 - grip)
        tuck(&sk, seated)
        trail(&sk, wrap: 0, wave: 0.12, t: t, w: seated)
        rear(&sk, p.rear * take.w)
        curl(&sk, p.curl * take.w)
        switch take.name {
        case "scheme": scheme(&sk, take, &face)
        case "scout": scout(&sk, take, &face)
        case "caught": caught(&sk, take, &face)
        case "nibble": nibble(&sk, take, &face)
        case "nap": nap(&sk, take, &face)
        case "raspberry": raspberry(&sk, take, &face)
        default: break
        }
        restTail(&sk, take.w * (1 - Float(m.air)) * (1 - grip))
        return face
    }

    /// Lids, jaw and tongue on the head as `NaturalAnimalHead` has just hung
    /// its eyes and jaw: only ever further shut or further open than that.
    private func expressUpright(_ sk: inout Skeleton, _ m: LiveMotion, _ face: UprightFace) {
        if face.lids > 0.001 {
            let t = Float(m.seconds)
            for side: Float in [-1, 1] {
                let iris: Bone = side > 0 ? .tipL : .tipR, lid: Bone = side > 0 ? .wingL : .wingR
                // The iris hangs at the eye's own axes turned by this look; take the look off.
                let look = ry(0.035 * sin(t * 0.8) * side) * rx(0.025 * Float(m.gaze))
                let eye = sk.turn(iris) * look.transpose
                let had = eye.transpose * sk.turn(lid)
                let open = atan2(had.columns.1.z, had.columns.1.y)
                let want = max(open, -1.56 * (1 - sat(face.lids)))
                sk.put(lid, at: sk.origin(lid), rot: eye * rx(want))
            }
        }
        if face.jaw > 0.0005 {
            sk.attach(.gear, to: .head, at: V(0.11, -0.031, 0), rot: rz(-face.jaw))
        }
        if face.tongue > 0.001 {
            // Along the floor of the jaw, and out over the lower lip.
            sk.attach(
                Self.tongue, to: .gear, at: V(0.064 + 0.058 * sat(face.tongue), 0.004, 0),
                rot: rz(-0.38 + face.flap), scale: V(repeating: sat(face.tongue)))
        }
    }

    // MARK: Posing

    /// Where a vertebra begins along the back, in its band's own axes.
    private func vertebra(_ k: Int) -> Float {
        (0.143 + 0.71 * Float((k * 74 + 16) / 17) / 73 - 0.4745) * Self.unitsX
    }

    /// Bends the back upright between the hips and the shoulders, by
    /// `angle` in all. The pelvis stays where it sits. Each vertebra turns
    /// about the top of the back, so that the back stays whole.
    private func curl(_ sk: inout Skeleton, _ angle: Float) {
        guard abs(angle) > 0.0001 else { return }
        let first = 5, last = 11
        let each = angle / Float(last - first + 1)
        for k in first...last {
            let pivot = sk.point(Bone.cloth[k], V(vertebra(k), 0.19, 0))
            sk.move(Array(Bone.cloth[k...]) + Self.forehand, turn: rz(each), about: pivot)
        }
    }

    /// Turns the whole body up about the hips, which stay over the hind
    /// feet: on its hind legs.
    private func rear(_ sk: inout Skeleton, _ angle: Float) {
        guard abs(angle) > 0.0001 else { return }
        let hips = (sk.origin(.thighL) + sk.origin(.thighR)) * 0.5
        sk.move(Bone.cloth + [.trunk] + Bone.tail + Self.forehand, turn: rz(angle), about: hips)
    }

    /// Rounds the rump under it as it sits, so that it rests on the ground
    /// and not in it. The tail goes with it.
    private func tuck(_ sk: inout Skeleton, _ amount: Float) {
        guard amount > 0.0001 else { return }
        for k in stride(from: 4, through: 1, by: -1) {
            let pivot = sk.point(Bone.cloth[k], V(vertebra(k), -0.1, 0))
            sk.move(Array(Bone.cloth[..<k]) + Bone.tail, turn: rz(-0.1 * amount), about: pivot)
        }
    }

    /// Lays the tail out from where its root now is: down to the ground and
    /// along it, swept round to the side `wrap` says (in radians, toward
    /// +z), with a wave that runs down it. Blended from how the rig has it.
    /// With `hook`, the turn is made within that much of its length and the
    /// rest lies straight, alongside the body.
    private func trail(_ sk: inout Skeleton, wrap: Float, wave: Float = 0.2, hook: Float? = nil, t: Float, w: Float) {
        guard w > 0.0001 else { return }
        let link = max(0.001, simd_length(sk.origin(.tail1) - sk.origin(.tail0)))
        var last = sk.origin(.tail0)
        // However far the turn has got, the tail is not let into the ground.
        let firm = sat(w * 20)
        for (i, bone) in Bone.tail.enumerated() {
            let part = (Float(i) + 0.5) / Float(Bone.tail.count)
            let had = sk.turn(bone)
            let was = had * V(0, -1, 0)
            let floor = Self.tailFloor
            let fall = max(-0.85, min(0.45, (floor - last.y) / link * 0.55))
            let round = hook.map { ease(part / $0 * 0.5) * 2 } ?? pow(part, 1.15)
            let heading = Float.pi - wrap * min(1, round) + wave * part * sin(2.4 * t - 3.4 * part)
            let flat = sqrt(1 - fall * fall)
            let want = V(cos(heading) * flat, fall, sin(heading) * flat)
            var way = simd_normalize(mix3(was, want, w))
            let least = min(0.9, (floor * firm - last.y) / link)
            if way.y < least {
                let level = V(way.x, 0, way.z), span = simd_length(level)
                let across = span > 0.0001 ? level / span : V(-1, 0, 0)
                way = across * sqrt(1 - least * least) + V(0, least, 0)
            }
            sk.put(bone, at: last, rot: Skeleton.swing(from: was, to: way) * had)
            last += way * link
        }
    }

    /// However the tail has been thrown, on the ground it rests on the
    /// ground: where a link would go under, it is turned up just enough to
    /// lie on it.
    private func restTail(_ sk: inout Skeleton, _ w: Float) {
        guard w > 0.0001 else { return }
        let link = max(0.001, simd_length(sk.origin(.tail1) - sk.origin(.tail0)))
        var last = sk.origin(.tail0)
        for bone in Bone.tail {
            let had = sk.turn(bone)
            let was = had * V(0, -1, 0)
            var way = was
            let least = min(0.9, (Self.tailFloor - last.y) / link)
            if was.y < least {
                let level = V(was.x, 0, was.z), span = simd_length(level)
                let across = span > 0.0001 ? level / span : V(-1, 0, 0)
                way = simd_normalize(mix3(was, across * sqrt(1 - least * least) + V(0, least, 0), w))
            }
            sk.put(bone, at: last, rot: Skeleton.swing(from: was, to: way) * had)
            last += way * link
        }
    }

    /// Carries the head on a neck that leaves the shoulders at `neck` from
    /// the horizontal, turned `yaw` to its near side, `nod` upward and
    /// tilted, as far as `w` says.
    private func carry(_ sk: inout Skeleton, neck: Float, yaw: Float = 0, nod: Float = 0, tilt: Float = 0, w: Float) {
        let base = sk.origin(.neck), now = sk.origin(.head)
        let at = mix3(now, base + V(cos(neck), sin(neck), 0) * Self.neckLength, w)
        let from = sk.turn(.head)
        let to = Rotation(simd_slerp(simd_quatf(from), simd_quatf(ry(-yaw) * rz(nod) * rx(tilt)), w))
        sk.move([.head, .earL, .earR, .nose], by: at - now, turn: to * from.transpose, about: now)
        sk.lay(.neck, from: base, to: at, stretched: true)
        // The trunk ends in the root of the neck. Bend that after the head.
        let stub = sk.turn(Bone.cloth[14]) * simd_normalize(V(0.29, 0.11, 0))
        let off = (atan2(at.y - base.y, at.x - base.x) - atan2(stub.y, stub.x) - 0.42) * w
        for k in 12...16 {
            let pivot = sk.point(Bone.cloth[k], V(vertebra(k), 0.03, 0))
            sk.move(Array(Bone.cloth[k...]), turn: rz(off / 5), about: pivot)
        }
    }

    /// One arm to a place: the paw there with its toes along `fingers` and
    /// its sole facing `palm`, the elbow pushed toward `elbow`. `stretch`
    /// draws the arm out, as the rig itself does for a far reach.
    private func reach(
        _ sk: inout Skeleton, near: Bool, to hand: V, fingers: V, palm: V, elbow: V, stretch: Float = 1, w: Float
    ) {
        let upper: Bone = near ? .armL : .armR, lower: Bone = near ? .elbowL : .elbowR
        let wrist: Bone = near ? .wristL : .wristR, paw: Bone = near ? .handL : .handR
        let shoulder = sk.origin(upper)
        let y = -simd_normalize(palm)
        let x = simd_normalize(fingers - simd_dot(fingers, y) * y)
        let want = Rotation(columns: (x, y, simd_cross(x, y)))
        let turn = Rotation(simd_slerp(simd_quatf(sk.turn(paw)), simd_quatf(want), w))
        let at = mix3(sk.origin(paw), hand, w)
        // A paw held out goes on along the forearm; a paw that stands is under it.
        let joint = mix3(sk.origin(wrist), hand - x * 0.036 + y * 0.008, w)
        // The elbow begins where the rig has it.
        let pole = mix3(simd_normalize(sk.origin(lower) - shoulder), simd_normalize(elbow), ease(w * 3))
        let long = 1 + (stretch - 1) * w
        let got = sk.limb(
            upper, lower, from: shoulder, to: joint, pole: pole,
            lengths: (sk.rests[upper.rawValue] * long, sk.rests[lower.rawValue] * long))
        if long != 1 {
            sk.put(upper, at: shoulder, rot: sk.turn(upper), scale: V(1, long, 1))
            sk.put(lower, at: got.joint, rot: sk.turn(lower), scale: V(1, long, 1))
        }
        sk.lay(wrist, from: got.end, to: at, stretched: true)
        sk.put(paw, at: at, rot: turn)
    }

    // MARK: Rubbing its hands together

    private func scheme(_ sk: inout Skeleton, _ take: Take, _ face: inout UprightFace) {
        let w = take.w, t = take.t
        let up = take.span(0.1, take.length - 0.2, soft: 0.45)
        // A look over each shoulder in the middle of it.
        let first: Float = take.seed < 0.5 ? 1 : -1
        let look = take.during(0.40, 0.62, soft: 0.05)
        let sweep = first * sin((take.u - 0.40) / 0.22 * 2 * .pi) * look
        let rubbing = up * (1 - 0.85 * look)
        let rate = 2 * Float.pi * (3.1 + 1.2 * take.ramp(0.62, 0.8))
        let rub = 0.042 * sin(rate * t) * rubbing
        let snicker = take.during(0.66, 0.92, soft: 0.05)
        carry(
            &sk, neck: 1.5, yaw: 0.75 * sweep + 0.08 * sin(1.3 * t), nod: -0.2 * up + 0.12 * look + 0.035 * snicker * sin(27 * t),
            tilt: 0.1 * sin(0.9 * t) * up, w: w * up)
        let chest = sk.origin(.neck) + V(0.2, -0.075 + 0.012 * snicker * sin(27 * t), 0)
        for near in [true, false] {
            let side: Float = near ? 1 : -1
            reach(
                &sk, near: near, to: chest + V(0.008 * side * rubbing, side * rub, 0.03 * side), fingers: V(0.45, 1, -0.25 * side),
                palm: V(0.1, 0, -side), elbow: V(-0.3, -0.5, side), w: w * up)
        }
        // The tail comes round beside it, where it can be seen.
        trail(&sk, wrap: 2.5 * (take.seed < 0.5 ? 1 : -1), t: t, w: w * up)
        face.lids = 0.5 * up * (1 - look) * w
        face.jaw = 0.10 * snicker * (0.6 + 0.4 * sin(27 * t)) * w
    }

    // MARK: Standing up to look into the distance

    private func scout(_ sk: inout Skeleton, _ take: Take, _ face: inout UprightFace) {
        let w = take.w, t = take.t, u = take.u
        let up = take.span(0.3, take.length - 0.15, soft: 0.4)
        let toward = -away(sk)
        // A slow look round to whoever is watching and back, then something far off.
        let round = 0.5 - 0.5 * cos(2 * .pi * sat((u - 0.14) / 0.44))
        let spots = take.during(0.62, 0.84, soft: 0.035)
        let second: Float = take.seed < 0.5 ? 1 : -0.45
        let yaw = toward * (1.0 * round + 0.25 * second * take.during(0.86, 0.95, soft: 0.04))
        carry(
            &sk, neck: 1.42 - 0.45 * spots, yaw: yaw * (1 - spots), nod: 0.12 - 0.1 * spots + 0.03 * sin(2.3 * t),
            tilt: -0.12 * toward * round, w: w * up)
        // The paw on the viewer's side shades the eyes; the other hangs at the chest.
        for near in [true, false] {
            let side: Float = near ? 1 : -1
            if side == toward {
                let brow = sk.turn(.head)
                reach(
                    &sk, near: near, to: sk.point(.head, V(0.112, 0.082, 0.058 * side)),
                    fingers: brow * V(1, -0.12, -0.38 * side), palm: brow * V(0.12, -1, 0), elbow: V(0.15, 0.1, side),
                    stretch: 1.18, w: w * up)
            } else {
                let chest = sk.origin(.neck) + sk.turn(Bone.cloth[11]) * V(0.02, -0.23, 0.07 * side)
                reach(
                    &sk, near: near, to: chest + V(0.03 * spots, 0.012 * sin(2.3 * t), 0), fingers: V(0.6, -0.8, 0),
                    palm: V(-0.6, -0.6, 0), elbow: V(-0.6, -0.4, 0.6 * side), w: w * up)
            }
        }
        trail(&sk, wrap: 0.35 * toward, wave: 0.3, t: t, w: w * take.span(0.18, take.length - 0.1, soft: 0.25))
        face.jaw = 0.06 * spots * w
    }

    // MARK: Caught in the act

    /// A thing let fall from `height`: where it is `t` seconds later, as it
    /// bounces, each bounce keeping `keep` of its speed, and when it has
    /// come to rest.
    private func dropped(_ t: Float, from height: Float, keep: Float) -> (y: Float, rest: Float?) {
        let g: Float = 13.4
        guard t > 0 else { return (height, nil) }
        let fall = sqrt(2 * max(0, height) / g)
        if t < fall { return (height - 0.5 * g * t * t, nil) }
        var left = t - fall, speed = g * fall * keep, landed = fall
        while speed > 0.3 {
            let flight = 2 * speed / g
            if left < flight { return (speed * left - 0.5 * g * left * left, nil) }
            left -= flight
            landed += flight
            speed *= keep
        }
        return (0, landed)
    }

    private func caught(_ sk: inout Skeleton, _ take: Take, _ face: inout UprightFace) {
        let w = take.w, t = take.t
        let up = take.span(0, take.length - 0.1, soft: 0.3)
        let hands = settle(t / 0.3) * ease((take.length - 0.75 - t) / 0.55)
        let frozen = take.span(0.35, take.length - 1.0, soft: 0.15)
        // The eyes go one way and the other, without the rest of it daring to move.
        let first: Float = take.seed < 0.5 ? 1 : -1
        let dart = first * (bump(take.u, 0.42, 0.07) - bump(take.u, 0.56, 0.07))
        let sorry = take.during(0.72, 0.97, soft: 0.07)
        let shake = 0.004 * frozen * sin(41 * t)
        carry(
            &sk, neck: 1.52, yaw: 0.32 * dart, nod: 0.1 * hands - 0.22 * sorry, tilt: 0.16 * sorry * first + 2 * shake,
            w: w * up)
        let chest = sk.origin(.neck)
        var letGo = V.zero
        for near in [true, false] {
            let side: Float = near ? 1 : -1
            let raised = chest + V(0.1, 0.2 + shake, 0.25 * side)
            let lowered = chest + V(0.17, -0.12, 0.07 * side)
            let at = mix3(lowered, raised, hands)
            if side == first { letGo = raised }
            reach(
                &sk, near: near, to: at, fingers: mix3(V(0.5, 0.6, -0.3 * side), V(0.12, 1, 0.12 * side), hands),
                palm: mix3(V(0.2, -0.3, -side), V(1, 0, 0), hands), elbow: V(-0.2, -0.75, 0.75 * side), w: w * up)
        }
        // The gem it had in its paw comes down, bounces, rocks and lies still.
        let gem = V(0.035, 0.021, 0.026)
        let since = t - 0.26
        let fall = dropped(since, from: letGo.y - gem.x, keep: 0.45)
        let drift = first * 0.16 * (1 - exp(-2.2 * max(0, since)))
        var spin = rz(7 * max(0, since)) * rx(4.3 * max(0, since))
        if let rest = fall.rest {
            // It goes on turning where it lies, slower and flatter, and is still.
            let k = sat((since - rest) / 0.8)
            let turned = 7 * rest + 4 * (since - rest) * (1 - 0.5 * k)
            spin = ry(turned) * rx(0.45 * (1 - k) * (1 - k) * sin(16 * (since - rest)))
        }
        // How far its lowest point is below its middle, turned as it is.
        let below = spin.transpose * V(0, 1, 0)
        let lowest = simd_length(below * gem)
        let at = V(letGo.x + 0.07 * sat(since * 2), fall.y + lowest, letGo.z + drift)
        let shown = ease(since / 0.05 + 1) * sat(t / 0.2) * ease((take.length - 0.12 - t) / 0.3)
        sk.put(.prop8, at: mix3(sk.origin(.trunk), at, w), rot: spin, scale: w * shown)
        trail(&sk, wrap: -2.4 * first, wave: 0.05, t: t, w: w * up)
        face.jaw = (0.10 * hands * (1 - sorry) + 0.05 * sorry) * w
    }

    // MARK: Nibbling an acorn

    /// How the eating goes: the acorn out of hiding, how much is left of it,
    /// the teeth at work, the last of it gone and the fingers licked.
    private func eating(_ take: Take) -> (have: Float, left: Float, gnaw: Float, burst: Int, part: Float, lick: Float) {
        let u = take.u
        let have = take.ramp(0.06, 0.17)
        let x = sat((u - 0.2) / 0.58) * 4
        let burst = min(3, Int(x)), part = x - Float(burst)
        let busy = u > 0.2 && u < 0.78
        let gnaw = busy ? ease(part / 0.1) * ease((0.66 - part) / 0.1) : 0
        let eaten = (Float(burst) + ease(part / 0.66)) / 4
        let left = (1 - 0.72 * (u < 0.2 ? 0 : eaten)) * (1 - take.ramp(0.78, 0.83))
        return (have, left, gnaw, burst, part, take.during(0.84, 0.96, soft: 0.035))
    }

    private func nibble(_ sk: inout Skeleton, _ take: Take, _ face: inout UprightFace) {
        let w = take.w, t = take.t
        let up = take.span(0.1, take.length - 0.2, soft: 0.45)
        let now = eating(take)
        let far = away(sk)
        let chew = (1 - now.gnaw) * take.during(0.2, 0.84, soft: 0.03)
        carry(
            &sk, neck: 1.25, yaw: -0.25 * far * chew, nod: -0.42 + 0.16 * chew + 0.025 * now.gnaw * sin(44 * t) + 0.1 * now.lick,
            tilt: -0.12 * far * chew, w: w * up)
        let chest = sk.origin(.neck)
        let mouth = sk.point(.head, QuadrupedFigure.lips(.raccoon) ?? V(0.212, -0.045, 0))
        // The acorn, a little larger than the one it weighs and washes, gets smaller from the tip.
        let grow = 1.25 * now.left
        let size = 0.032 * grow
        // Its near end stays at the teeth as it gets smaller.
        let eatenAt = mouth + sk.turn(.head) * V(0.012 + 0.55 * size, -0.010 - 0.6 * size, 0)
        let stash = chest + V(-0.02, -0.34, 0.2 * far)
        let centre = mix3(stash, eatenAt, now.have)
        for near in [true, false] {
            let side: Float = near ? 1 : -1
            let carries = side == far
            let from = carries ? centre : mix3(chest + V(0.2, -0.12, 0), centre, now.have)
            var at = from + V(carries ? -0.022 : 0.03, -0.72 * size - 0.024, 0.032 * side)
            var fingers = V(0.35, 1, -0.1 * side), palm = V(-0.1, 0.45, -side)
            if !carries {
                // The paw on the viewer's side is licked clean afterwards.
                let licked = sk.point(.head, (QuadrupedFigure.lips(.raccoon).map { $0 + V(-0.007, -0.045, 0) } ?? V(0.205, -0.09, 0)) + V(0, 0, 0.01 * side))
                at = mix3(at, licked, now.lick)
                fingers = mix3(fingers, V(-0.3, 1, 0), now.lick)
                palm = mix3(palm, V(-1, 0.2, 0), now.lick)
            }
            reach(&sk, near: near, to: at, fingers: fingers, palm: palm, elbow: V(-0.4, -0.7, 0.6 * side), w: w * up)
        }
        let turned = 0.55 * (Float(now.burst) + ease(now.part / 0.66))
        sk.put(
            .prop2, at: mix3(sk.origin(.trunk), centre, w), rot: rz(-0.9 + 0.35 * sin(turned)) * ry(turned),
            scale: w * up * sat(now.have * 1.7) * grow)
        trail(&sk, wrap: 0.5 * -far, t: t, w: w * up)
        face.jaw = (0.14 * now.gnaw * (0.55 + 0.45 * sin(44 * t)) + 0.06 * chew * (0.5 + 0.5 * sin(17 * t)) + 0.16 * now.lick) * w
        face.lids = 0.6 * chew * w
        face.tongue = now.lick * w
        face.flap = 0.3 * sin(19 * t)
    }

    // MARK: A yawn and a nap

    private func napping(_ take: Take) -> (yawn: Float, down: Float, asleep: Float) {
        let yawn = bump(take.u, 0.115, 0.105)
        let down = take.ramp(0.2, 0.34) * ease((take.length - 0.15 - take.t) / 0.7)
        let asleep = take.ramp(0.3, 0.4) * ease((take.length - 0.6 - take.t) / 0.5)
        return (yawn, down, asleep)
    }

    private func nap(_ sk: inout Skeleton, _ take: Take, _ face: inout UprightFace) {
        let w = take.w, t = take.t
        let now = napping(take)
        let toward = -away(sk)
        let hold = max(now.yawn, now.down)
        // The head goes back for the yawn and down onto the paws afterwards.
        carry(
            &sk, neck: mixf(0.95, -0.42, now.down), nod: 0.5 * now.yawn * (1 - now.down) + 0.05 * now.down,
            tilt: 0.3 * toward * now.down, w: w * hold)
        let head = sk.origin(.head)
        for near in [true, false] {
            let side: Float = near ? 1 : -1
            // One paw and then the other goes out in front, and the chin on them.
            let step = take.ramp(near ? 0.2 : 0.25, near ? 0.29 : 0.34) * ease((take.length - 0.15 - t) / 0.7)
            let paw: Bone = near ? .handL : .handR
            let stood = sk.origin(paw)
            var at = mix3(stood, V(head.x + 0.07, 0.04, 0.075 * side), step)
            at.y += 0.05 * sin(.pi * step)
            reach(
                &sk, near: near, to: mix3(stood, at, sat(step * 50)), fingers: V(1, -0.05, 0.1 * side), palm: V(0, -1, 0),
                elbow: V(-0.2, -1, 0.3 * side), w: w * sat(step * 50))
        }
        trail(&sk, wrap: 2.95 * toward, wave: 0.05, hook: 0.6, t: t, w: w * now.down)
        // Slow breathing while it sleeps.
        let breath = 0.5 + 0.5 * sin(2.4 * t)
        face.jaw = (0.34 * now.yawn + 0.012 * breath * now.asleep) * w
        face.tongue = 0.75 * now.yawn * w
        face.flap = -0.2
        face.lids = max(ease(now.yawn * 1.6), now.asleep) * w
    }

    // MARK: Thumb to the nose

    private func raspberry(_ sk: inout Skeleton, _ take: Take, _ face: inout UprightFace) {
        let w = take.w, t = take.t
        let up = take.span(0, take.length - 0.1, soft: 0.35)
        let on = take.span(0.3, take.length - 0.45, soft: 0.2)
        let toward = -away(sk)
        carry(
            &sk, neck: 1.35, yaw: 0.55 * toward * up, nod: 0.05 + 0.04 * sin(12 * t) * on, tilt: 0.2 * sin(6 * t) * on, w: w * up)
        let head = sk.turn(.head)
        let chest = sk.origin(.neck)
        for near in [true, false] {
            let side: Float = near ? 1 : -1
            if side == toward {
                // The thumb on the nose and the fingers going.
                let waggle = rot(head * V(0, 0, 1), 0.3 * sin(21 * t) * on)
                reach(
                    &sk, near: near, to: mix3(chest + V(0.17, -0.1, 0.06 * side), sk.point(.head, V(0.272, 0.004, 0)), on),
                    fingers: waggle * (head * V(0.25, 1, 0)), palm: head * V(0, 0, -side), elbow: V(0.1, -0.9, 0.5 * side),
                    stretch: 1.12, w: w * up)
            } else {
                reach(
                    &sk, near: near, to: chest + V(0.1, -0.3, 0.2 * side), fingers: V(0.3, -0.9, -0.3 * side), palm: V(-0.3, 0, -side),
                    elbow: V(-0.5, -0.2, side), w: w * up)
            }
        }
        trail(&sk, wrap: 0.9 * toward, wave: 0.45, t: 2.5 * t, w: w * up)
        face.jaw = 0.24 * on * w
        face.tongue = on * w
        face.flap = 0.22 * sin(33 * t)
    }
}
