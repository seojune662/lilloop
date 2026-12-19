import CoreGraphics
import Foundation
import LoopCore
import simd

/// The ninja: what it has besides the rig it shares, and how each of its
/// turns (LoopCore/Antics/Ninja.swift) looks. See Cast.swift.
struct NinjaCast: CastMember {
    func direct(_ m: inout LiveMotion) {
        directTouchAndRest(&m)
        directFeats(&m)
    }
    func tune(_ study: inout Biped.Study) {
        study.front = Skin.Face(1, 0.535, 0.084, 0.438, 0.164, fitted: true)
        study.shoulderSpan = 0.119
        // With Tripo's ninja the rig takes the model's shoulders and head.
        CastFigure.tune(&study, .ninja)
    }

    func build(_ mesh: inout Skin, paint: Int) {
        if let whole = CastFigure.whole(.ninja) {
            // The whole model wears the hood, jacket, sash, gloves and
            // shoes; the turns' props stay ours.
            buildIndividuality(&mesh, page: paint)
            buildFeats(&mesh, page: paint)
            CastFigure.dress(&mesh, whole, rest: Biped(.ninja).pose(LiveMotion(), view: .wall),
                             removing: CastFigure.body.union([.earL, .earR, .wingL, .wingR, .shinL, .shinR])
                                .union(Bone.cloth))
            return
        }
        costume(&mesh, page: paint)
        NinjaHood.build(&mesh, paint + 1)
        buildIndividuality(&mesh, page: paint)
        buildFeats(&mesh, page: paint)
    }

    func finish(_ sk: inout Skeleton, _ m: LiveMotion) {
        finishIndividuality(&sk, m)
        let feat = finishFeats(&sk, m)
        NinjaHood.fit(&sk, m)
        NinjaJacket.fit(&sk)
        PoleGlove.fit(&sk, m, suited: false)
        // Follow the final bow or turn of the head. The ties stream
        // farther back on a run and have different lengths and phases.
        let run = sat(Float(m.pace + 0.3 * m.air))
        for side: Float in [-1, 1] {
            let flutter = sin(Float(m.seconds) * (3 + run * 9) + side) * (0.038 + run * 0.14)
            sk.attach(side > 0 ? .cloth0 : .cloth1, to: .head, at: NinjaHood.knot + V(0, 0, side * 0.010),
                rot: ry(side * 0.29) * rz(0.69 - run * 0.64 + side * 0.085 + flutter))
        }
        finishFeats(&sk, m, after: feat)
    }

    private func costume(_ mesh: inout Skin, page: Int) {
        mesh.remove([.trunk, .gear, .pelvis, .armL, .armR, .elbowL, .elbowR, .handL, .handR,
                     .thighL, .thighR, .calfL, .calfR])
        mesh.remove([.footL, .footR])
        NinjaJacket(page: page, swatches: Self.individualityColors).build(&mesh)
    }
}

// MARK: - Personal prop work
extension NinjaCast {
    private static let individualityColors = Swatches([
        0xE6C992, 0x426B73, 0x70AEB3, 0x628A41, 0xAC753E, 0xF3EFE0, 0x4D392C, 0xCF7861,
        0x292731, 0x736E6C, 0x765047, 0x492321, 0x673933, 0x21202A, 0x3A3A41, 0x323034,
    ])
    func pages() -> [CGImage] {
        let plain = Self.individualityColors.page()
        // Tripo's ninja's texture comes last (CastFigure.dress).
        return [plain, NinjaHood.page ?? plain, FieldCloth.indigo.page ?? plain,
                FieldCloth.leather.page ?? plain, CastFigure.whole(.ninja)?.page].compactMap { $0 }
    }

    /// Keep the hood and face together when the performer turns.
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

    private func buildIndividuality(_ mesh: inout Skin, page: Int) {
        func ink(_ n: Int, gloss: Float = 0) -> Paint { Self.individualityColors.paint(n, on: page, gloss: gloss) }

        mesh.box(.prop0, ink(0), size: V(0.24, 0.007, 0.27))
        for bone in [Bone.prop1, .prop2] {
            mesh.rod(bone, ink(4), from: V(0, 0, -0.16), to: V(0, 0, 0.16), radius: 0.022)
            mesh.rod(bone, ink(6), from: V(0, 0, -0.18), to: V(0, 0, 0.18), radius: 0.008)
        }
        mesh.rod(.prop3, ink(4), from: V(0, -0.08, 0), to: V(0, 0.09, 0), radius: 0.007, end: 0.004)
        mesh.rod(.prop3, ink(6), from: V(0, -0.08, 0), to: V(0, -0.12, 0), radius: 0.008, end: 0.001)
        for (i, bone) in [Bone.prop4, .prop5, .prop6, .prop7].enumerated() {
            mesh.rod(
                bone, ink(6), from: V(-0.025, 0, 0), to: V(0.025, 0, 0.022 * Float(i % 2)), radius: 0.004, sides: 6)
        }
        for bone in [Bone.prop8, .prop9, .prop10, .prop11, .prop12, .prop13] {
            mesh.rod(bone, ink(0), from: .zero, to: V(0, -0.12, 0), radius: 0.0065, sides: 8)
        }
        mesh.ball(.prop14, ink(4), radii: V(0.026, 0.020, 0.025))

    

        // Six hinged fan leaves open separately from the common hand pivot.
        for (i, bone) in [Bone.prop15, .prop16, .prop17, .prop18, .prop19, .prop20].enumerated() {
            let paint = ink(i % 2 == 0 ? 0 : 5)
            let points = [V(-0.018, 0.08, 0), V(-0.035, 0.18, 0), V(0.035, 0.18, 0), V(0.018, 0.08, 0)]
            mesh.add(bone, paint, points: points.map { ($0, front3, nil) }, triangles: [0, 1, 2, 0, 2, 3])
            mesh.rod(bone, ink(4), from: .zero, to: V(0, 0.182, 0.002), radius: 0.0025, sides: 6)
        }
        mesh.lathe(.prop21, ink(1, gloss: 0.55),
            profile: [(-0.04, 0.015), (-0.035, 0.026), (0.025, 0.040), (0.030, 0.039),
                (0.026, 0.034), (-0.024, 0.022), (-0.025, 0.010)], sides: 18)
        mesh.ball(.prop21, ink(4), at: V(0, 0.016, 0), radii: V(0.032, 0.003, 0.032))
        for k in 0..<12 {
            let a = Float(k) * 0.6, b = Float(k + 1) * 0.6
            mesh.rod(.prop22, ink(5), from: V(0.008 * sin(a), Float(k) * 0.006, 0),
                to: V(0.008 * sin(b), Float(k + 1) * 0.006, 0), radius: 0.0015, sides: 5)
        }
        mesh.lathe(.prop23, ink(1, gloss: 0.5),
            profile: [(0, 0.016), (0.004, 0.062), (0.009, 0.065), (0.011, 0.060), (0.006, 0.020)], sides: 18)

    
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

        guard a.name == "scroll" || a.name == "ropeKnot" else { return }
        let work = a.during(0.05, 0.94, soft: 0.10)
        individualityLook(&sk, pitch: -0.45 * work, w: w)
        let chest = sk.origin(.trunk) + V(0.19, 0.11, side * 0.06)
        if a.name == "scroll" {
            let spread = a.ramp(0.12, 0.26) * (1 - a.ramp(0.80, 0.92))
            let paper = rz(-0.22) * rx(side * 0.85)
            sk.put(.prop0, at: chest, rot: paper, scale: V(max(0.02, spread), 1, 1) * (work * w))
            for (i, bone) in [Bone.prop1, .prop2].enumerated() {
                let sign: Float = i == 0 ? -1 : 1
                let edge = chest + paper * V(sign * 0.12 * spread, 0, 0)
                sk.put(bone, at: edge, rot: paper, scale: work * w)
            }
            let writing = a.during(0.31, 0.76)
            let stroke = min(3, Int(max(0, u - 0.32) / 0.105)), part = sat((u - 0.32 - Float(stroke) * 0.105) / 0.105)
            let tip =
                chest + paper * V(-0.055 + Float(stroke) * 0.035 + 0.04 * part, 0.015, side * (0.045 + 0.035 * sin(part * .pi)))
            let hand = individualityHand(
                &sk, near: near, to: mix3(chest + V(0.12, 0.09, side * 0.08), tip + V(0, 0.10, 0), writing), w: work * w
            )
            individualityHand(&sk, near: !near, to: chest + paper * V(-0.10 * spread, 0, -side * 0.08), w: work * w)
            sk.put(.prop3, at: hand, rot: rz(0.15 + 0.15 * sin(a.t * 9) * writing), scale: work * w * spread)
            for (i, bone) in [Bone.prop4, .prop5, .prop6, .prop7].enumerated() {
                sk.put(
                    bone, at: chest + paper * V(-0.045 + Float(i) * 0.034, 0.008, side * 0.05),
                    rot: paper * ry(Float(i) * 0.72),
                    scale: work * w * spread * a.ramp(0.37 + Float(i) * 0.105, 0.39 + Float(i) * 0.105))
            }
        } else {
            let tie = a.during(0.23, 0.73), tight = a.ramp(0.67, 0.78)
            let circle = V(0.028 * cos(a.t * 9), 0.020 * sin(a.t * 9), 0) * tie
            let left = chest + V(0.06 + 0.06 * tight, 0.045, side * 0.055) + circle
            let right = chest + V(-0.06 - 0.06 * tight, 0.005, -side * 0.045) - circle
            let h1 = individualityHand(&sk, near: near, to: left, w: work * w)
            let h2 = individualityHand(&sk, near: !near, to: right, w: work * w)
            let bones: [Bone] = [.prop8, .prop9, .prop10, .prop11, .prop12, .prop13]
            for i in 0..<6 {
                func point(_ f: Float) -> V {
                    mix3(h1, h2, f) + V(0, -0.07 * sin(.pi * f) * (1 - 0.8 * tight), 0.035 * sin(f * 4 * .pi) * tie)
                }
                let p = point(Float(i) / 6), q = point(Float(i + 1) / 6)
                sk.put(
                    bones[i], at: p, rot: Skeleton.swing(from: V(0, -1, 0), to: q - p),
                    scale: V(1, simd_length(q - p) / 0.12, 1) * (work * w))
            }
            sk.put(.prop14, at: (h1 + h2) * 0.5, scale: work * w * a.ramp(0.50, 0.70))
            individualityLook(&sk, pitch: 0.15 * tight, w: w)
        }

    }
}

// MARK: - Touch responses and quiet moments
extension NinjaCast {
    private func finishTouchAndRest(_ sk: inout Skeleton, _ m: LiveMotion) {
        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        let work = a.during(0.05, 0.94, soft: 0.10)
        switch a.name {
        case "fanGuard":
            let guardUp = a.ramp(0.06, 0.20) * (1 - a.ramp(0.75, 0.91))
            let open = a.ramp(0.20, 0.26) * (1 - a.ramp(0.69, 0.79))
            let check = a.during(0.34, 0.65)
            individualityLook(&sk, pitch: -0.08 * guardUp, yaw: side * 0.30 * sin(a.t * 4) * check, w: w)
            let target = sk.point(.trunk, V(0.20, 0.26, side * 0.09))
            let hand = individualityHand(&sk, near: near, to: target, w: guardUp * w, angle: -0.3 * open)
            individualityHand(&sk, near: !near, to: sk.point(.trunk, V(0.15, 0.16, -side * 0.07)), w: guardUp * w)
            for (i, bone) in [Bone.prop15, .prop16, .prop17, .prop18, .prop19, .prop20].enumerated() {
                let angle = (Float(i) - 2.5) * 0.40 * open
                sk.put(
                    bone, at: hand, rot: ry(side * 0.12) * rz(angle - 0.15),
                    scale: work * w)
            }
        case "tea":
            let sip = a.ramp(0.24, 0.40) * (1 - a.ramp(0.64, 0.80))
            individualityLook(&sk, pitch: -0.14 * sip, w: w)
            let rest = sk.point(.trunk, V(0.19, 0.15, side * 0.055))
            let lips = sk.point(.head, V(0.09, -0.035, side * 0.025))
            let hand = individualityHand(&sk, near: near, to: mix3(rest, lips - V(0, 0.027, 0), sip), w: work * w)
            let cup = hand + V(0.012, 0.012, 0)
            sk.put(.prop21, at: cup, rot: rz(-0.20 * sip), scale: work * w)
            let off = individualityHand(&sk, near: !near, to: cup - V(0, 0.052, side * 0.025), w: work * w)
            sk.put(.prop23, at: off + V(0, 0.004, 0), scale: work * w)
            sk.put(
                .prop22, at: cup + V(0, 0.04, 0), rot: ry(side * 0.25),
                scale: V(1, 0.7 + 0.2 * sin(a.t * 2), 1) * (work * w * (1 - 0.65 * sip)))
        default: break
        }

    }
    private func directTouchAndRest(_ m: inout LiveMotion) {
        defer { directHabits(&m) }

        guard let a = Take(m) else { return }
        if a.name == "fanGuard" {
            m.load += CGFloat(0.22 * a.during(0.06, 0.28) * a.w)
        } else if a.name == "tea" {
            m.gaze -= CGFloat(0.25 * a.during(0.14, 0.83) * a.w)
            m.load += CGFloat(0.08 * a.during(0.14, 0.83) * a.w)
        }

    }
}

// MARK: - Personal habits and equipment
extension NinjaCast {
    private func buildHabitKit(_ mesh: inout Skin, page: Int) {
        func ink(_ n: Int, gloss: Float = 0) -> Paint { Self.individualityColors.paint(n, on: page, gloss: gloss) }

        // Unused biped joints carry these props; the waist garment keeps its own gear joint.
        mesh.ball(.ball, ink(6), radii: V(repeating: 0.026), rings: 10, sides: 14)
        mesh.lathe(.ball, ink(0), profile: [(-0.003, 0.0265), (0.003, 0.0265)], sides: 14)
        for bone in Array(Bone.tail.prefix(6)) {
            mesh.ball(bone, ink(5), radii: V(0.082, 0.070, 0.070), rings: 9, sides: 14)
            mesh.ball(bone, ink(5), at: V(0.045, 0.012, 0.01), radii: V(0.053, 0.052, 0.05), rings: 8, sides: 12)
            mesh.ball(bone, ink(5), at: V(-0.040, 0.018, -0.015), radii: V(0.050, 0.055, 0.048), rings: 8, sides: 12)
        }
        mesh.box(.pad, ink(5), size: V(0.21, 0.004, 0.21))
        mesh.rod(.pad, ink(0), from: V(-0.10, 0.003, -0.10), to: V(0.10, 0.003, 0.10), radius: 0.001)
        let body = [V(-0.035, 0, 0), V(0.035, 0, 0), V(0, 0.038, 0), V(0, -0.012, 0.018)]
        mesh.add(
            .tail6, ink(0), points: body.map { ($0, front3, nil) }, triangles: [0, 1, 2, 0, 3, 1, 0, 2, 3, 1, 3, 2])
        mesh.rod(.tail7, ink(5), from: .zero, to: V(0.028, 0.050, 0), radius: 0.005, end: 0.004, sides: 5)
        mesh.rod(.tail7, ink(0), from: V(0.028, 0.050, 0), to: V(0.059, 0.052, 0), radius: 0.004, end: 0.001, sides: 5)
        for bone in [Bone.tipL, .tipR] {
            let points = [V(-0.035, 0, 0), V(0.025, 0.085, 0), V(0.060, 0.005, 0)]
            mesh.add(bone, ink(5), points: points.map { ($0, front3, nil) }, triangles: [0, 1, 2])
            mesh.rod(bone, ink(0), from: points[0], to: points[1], radius: 0.001)
        }
        mesh.lathe(
            .tail8, ink(4),
            profile: [(-0.055, 0.001), (-0.05, 0.010), (0.025, 0.010), (0.035, 0.018), (0.23, 0.012), (0.27, 0.001)],
            squash: 0.50, sides: 12)
        mesh.rod(.tail8, ink(6), from: V(-0.04, 0.032, 0), to: V(0.04, 0.032, 0), radius: 0.007)
        for y: Float in [-0.04, -0.02, 0] {
            mesh.lathe(.tail8, ink(0), at: V(0, y, 0), profile: [(-0.002, 0.011), (0.002, 0.011)], sides: 10)
        }
        mesh.rod(.tail8, ink(0), from: V(0.004, 0.055, 0.008), to: V(0.003, 0.22, 0.006), radius: 0.001)
        mesh.box(.tail9, ink(2), size: V(0.065, 0.004, 0.07))
        for x: Float in [-0.02, 0, 0.02] {
            mesh.rod(.tail9, ink(5), from: V(x, 0.003, -0.03), to: V(x, 0.003, 0.03), radius: 0.001)
        }

    }
    private func finishHabits(_ sk: inout Skeleton, _ m: LiveMotion) {

        for bone in Self.habitBones { sk.hide(bone) }

        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        let work = a.during(0.05, 0.94, soft: 0.10)
        switch a.name {
        case "smokeDecoy":
            let drop = a.ramp(0.20, 0.33)
            let hand = individualityHand(
                &sk, near: near, to: sk.point(.trunk, V(0.18, 0.13, side * 0.07)), w: a.during(0.08, 0.29) * w)
            let at = mix3(hand, V(0.10, 0.035, 0), drop) + V(0, 0.07 * sin(.pi * drop), 0)
            let seen = work * w * (1 - a.ramp(0.32, 0.36))
            if seen > 0.0001 { sk.put(.ball, at: at, rot: rz(a.t * 5), scale: seen) }
            for (i, bone) in Array(Bone.tail.prefix(6)).enumerated() {
                let age = a.t - a.length * 0.33 - Float(i) * 0.05
                if age > 0 && age < 1.8 {
                    let f = Float(i), fog = ease(age / 0.16) * (1 - ease((age - 0.80) / 0.65)) * w
                    let origin =
                        V(0.02 + 0.11 * cos(f * 2.4), 0.15 + 0.12 * age, 0.10 * sin(f * 2.4)) + sk.toViewer * 0.13
                    sk.put(bone, at: origin, rot: ry(age + f), scale: (1.10 + 0.60 * age) * fog)
                }
            }
            individualityLook(&sk, pitch: -0.08, yaw: side * 0.26 * sin(a.t * 4) * a.during(0.48, 0.78), w: w)
            individualityHand(
                &sk, near: !near, to: sk.point(.trunk, V(0.13, 0.16, -side * 0.06)), w: a.during(0.35, 0.84) * w)
        case "origami":
            let fold = a.ramp(0.35, 0.64), show = a.ramp(0.64, 0.78)
            let nearHand = individualityHand(
                &sk, near: near, to: sk.point(.trunk, V(0.18, 0.15 + 0.05 * show, side * 0.07)), w: work * w)
            let off = individualityHand(
                &sk, near: !near, to: sk.point(.trunk, V(0.17, 0.14, -side * 0.05)), w: work * w)
            let paper = (nearHand + off) * 0.5 + V(0, 0.015, 0)
            let turn = rz(-0.12) * rx(side * 0.72)
            sk.put(.pad, at: paper, rot: turn, scale: work * w * (1 - fold))
            let bird = mix3(paper, nearHand + V(0.010, 0.025, side * 0.020), show)
            let crane = work * w * fold
            sk.put(.tail6, at: bird, rot: ry(side * 0.18), scale: crane)
            sk.put(.tail7, at: bird + V(0.025, 0.015, 0), rot: ry(side * 0.18), scale: crane)
            for (bone, z) in [(Bone.tipL, Float(1)), (.tipR, Float(-1))] {
                sk.put(
                    bone, at: bird + V(0, 0.012, z * 0.008),
                    rot: ry(z * (0.25 + 0.30 * fold)) * rz(-0.10 + 0.08 * sin(a.t * 3) * show),
                    scale: crane)
            }
            let crease = a.during(0.18, 0.60)
            sk.swivel(near ? .handL : .handR, rz(0.12 * sin(a.t * 12) * crease * w))
            individualityLook(&sk, pitch: -0.27 * (1 - show) + 0.06 * show, w: w)
        case "bokkenCare":
            let clean = a.during(0.25, 0.78)
            let hilt = individualityHand(
                &sk, near: near, to: sk.point(.trunk, V(0.15, 0.14, side * 0.075)), w: work * w)
            let turn = rz(-.pi / 2)
            sk.put(.tail8, at: hilt, rot: turn, scale: work * w)
            let stroke = 0.5 + 0.5 * sin(a.t * 5)
            let cloth = individualityHand(
                &sk, near: !near, to: hilt + V(0.08 + 0.07 * stroke, 0.025, -side * 0.012), w: work * w)
            sk.put(
                .tail9, at: cloth + V(0.012, 0.006, side * 0.04), rot: rx(side * 0.9) * rz(0.10 * sin(a.t * 5)),
                scale: work * w)
            individualityLook(&sk, pitch: -0.28 * clean, w: w)
        default: break
        }

    }
    private func directHabits(_ m: inout LiveMotion) {
        guard let a = Take(m) else { return }

        switch a.name {
        case "smokeDecoy": m.load += CGFloat(0.62 * a.during(0.31, 0.74, soft: 0.11) * a.w)
        case "origami": m.gaze -= CGFloat(0.24 * a.during(0.13, 0.84) * a.w)
        case "bokkenCare":
            m.lean += CGFloat(0.15 * a.during(0.14, 0.86) * a.w)
            m.gaze -= CGFloat(0.23 * a.during(0.14, 0.86) * a.w)
        default: break
        }

    }

    private static let habitBones: [Bone] = [.ball, .pad, .tipL, .tipR] + Array(Bone.tail.prefix(10))

}

// MARK: - Feats from the cast sandbox
//
// Eight turns first made in the cast sandbox (.build/cast/ninja), moved onto
// this body and its costume: star, backflip, sword, seals, tiptoe, nap, log
// and guard. They pose the rig's own bones. Where the object is the same
// they use the props above: the bokken for the sword, the smoke for the
// substitution and the seals. The throwing star and the log ride on the last
// two unused tail joints, as the habit kit's props ride on the others, and
// are hidden on every frame they are not in use. The hood's lids and the
// glove's fingers are closed after the costume has been fitted, and the
// figure is drawn into the smoke last of all.
extension NinjaCast {
    fileprivate enum Feat {
        static let star = Bone.tail10, log = Bone.tail11
        static let bokken = Bone.tail8
        static let smoke = Array(Bone.tail.prefix(6))
        /// What a substitution draws in toward its middle: the body and all it
        /// wears, but not the props, which are on the spare and tail joints.
        static let figure = Bone.allCases.filter { !Bone.prop.contains($0) && !Bone.tail.contains($0) }
        static let legs: Set<Bone> = [.thighL, .thighR, .calfL, .calfR, .footL, .footR]
        static let above = Bone.allCases.filter { !legs.contains($0) }
        /// How far above the ground the middle of a knee has to stay for none of it to be under.
        static let kneeFloor: Float = 0.05
        /// NinjaHood's lids hang this far above the middle of the head (its `lidY`).
        static let lidY: Float = (1123 - 886) * 0.000302

        enum Star {
            static let tosses: [(dip: Float, flick: Float, release: Float, air: Float, turns: Float)] = [
                (0.9, 1.05, 1.16, 0.6, 3), (2.15, 2.3, 2.41, 0.67, 4),
            ]
            static let away: Float = 3.45, gravity: Float = 13.4
            /// Above where the hand waits: where it lets go, where it catches,
            /// and the middle of the star above the wrist while it is held.
            static let top: Float = 0.1, caught: Float = 0.05, held: Float = 0.11
            /// From its middle to a point.
            static let reach: Float = 0.085
        }
        enum Flip {
            static let launch: Float = 0.44, air: Float = 0.64, gravity: Float = 13.4
            static var land: Float { launch + air }
            static var speed: Float { gravity * air / 2 }
            static let up: Float = 1.8
            /// What it turns about, above the soles.
            static let middle = V(0, 0.4, 0)
        }
        enum Seal {
            /// When each is struck.
            static let times: [Float] = [0, 0.95, 1.45, 1.95]
            static let poof: Float = 2.6
        }
        enum Stance {
            static let off: Float = 0.1, air: Float = 0.24, gravity: Float = 13.4
            /// How long before the end he hops back out of it, and how long that hop is.
            static let back: Float = 0.95, out: Float = 0.32
            /// How far down the hips are in it.
            static let depth: Float = 0.13
        }
        enum Nap {
            static let gravity: Float = 13.4
            /// When the feet leave the ground, how fast the hips go up at
            /// first, how far they come down, and how long that takes.
            static let hop: Float = 0.32, spring: Float = 1.0, drop: Float = 0.385
            static var fall: Float { (spring + sqrt(spring * spring + 2 * gravity * drop)) / gravity }
            static var seated: Float { hop + fall }
            static let shut: Float = 1.25, asleep: Float = 1.9, wake: Float = 5.4
            /// Getting up again: when, and how long until he stands.
            static func up(_ length: Float) -> Float { length - 0.95 }
            static let rise: Float = 0.52
            /// The ankles when the legs are crossed, the near one first, from the ground under him.
            static let ankles = [V(0.17, 0.097, -0.03), V(0.125, 0.097, 0.05)]
        }
        enum Cut {
            static let draw: Float = 0.55, high: Float = 0.67, low: Float = 0.79, shake: Float = 1.72, lifted: Float = 2.05
            static let over: Float = 2.75, found: Float = 3.75, home: Float = 4.85
        }
        /// The bokken worn across the back while it is out, in the trunk's
        /// axes, for a draw over the near shoulder (+z); the other shoulder
        /// mirrors it. The bokken's guard is `guardAt` up its own y, the
        /// middle of the grip `hold` below the guard and the point `length`
        /// above it.
        enum Blade {
            static let mouth = V(-0.116, 0.3, 0.07)
            static let up = simd_normalize(V(-0.3, 0.86, 0.41))
            static let guardAt: Float = 0.032, hold: Float = 0.044, length: Float = 0.238
        }
        enum Trunk {
            static let radius: Float = 0.088, height: Float = 0.5
        }
    }

    /// What a turn asks of what is fitted after it: the hood's lids, the
    /// glove's fingers and the whole figure.
    fileprivate struct FeatKit {
        /// From open (0) to shut (1), and narrowed.
        var blink: Float = 0, narrow: Float = 0
        /// How far the fingers of each glove close, from straight (0) to a fist (1).
        var curlL: Float = 0, curlR: Float = 0
        /// The whole figure drawn in toward a point: 1 is all there, 0 is gone.
        var gone: (at: V, scale: Float)?
    }

    private func buildFeats(_ mesh: inout Skin, page: Int) {
        func ink(_ n: Int, gloss: Float = 0) -> Paint { Self.individualityColors.paint(n, on: page, gloss: gloss) }

        // The throwing star: four points, ground to an edge all round.
        let steel = ink(9, gloss: 0.9)
        var points = [(p: V, n: V, uv: UV?)]()
        var triangles = [UInt32]()
        let rim: [V] = (0..<8).map { k in
            let a = Float(k) * .pi / 4, r: Float = k % 2 == 0 ? Feat.Star.reach : 0.03
            return V(r * cos(a), r * sin(a), 0)
        }
        for face: Float in [1, -1] {
            let hub = V(0, 0, 0.011 * face)
            for k in 0..<8 {
                let a = rim[k], b = rim[(k + 1) % 8]
                let n = simd_normalize(simd_cross(a - hub, b - hub)) * face
                let first = UInt32(points.count)
                points += [(hub, n, nil), (a, n, nil), (b, n, nil)]
                triangles += [first, first + 1, first + 2]
            }
        }
        mesh.add(Feat.star, steel, points: points, triangles: triangles)
        mesh.ball(Feat.star, ink(13, gloss: 0.3), radii: V(0.019, 0.019, 0.0125), rings: 4, sides: 10)

        // The log of the substitution: bark all round, sawn ends with rings, one stub.
        let r = Feat.Trunk.radius, h = Feat.Trunk.height
        mesh.lathe(
            Feat.log, ink(10),
            profile: [(0, 0.0005), (0, r * 0.97), (0.012, r), (h * 0.5, r * 0.985), (h - 0.012, r), (h, r * 0.97), (h, 0.0005)],
            sides: 16)
        for k in 0..<7 {
            let a = Float(k) * 2 * .pi / 7 + 0.3
            let at = V(cos(a), 0, sin(a)) * (r + 0.001)
            mesh.rod(
                Feat.log, ink(11), from: at + V(0, 0.03 + 0.02 * Float(k % 3), 0), to: at + V(0, h - 0.04 - 0.03 * Float(k % 2), 0),
                radius: 0.0045, sides: 4)
        }
        for y in [h + 0.0008, -0.0008] {
            mesh.lathe(Feat.log, ink(0), at: V(0, y, 0), profile: [(0, 0.0005), (0, r * 0.94)], sides: 16)
            for ring: Float in [0.3, 0.55, 0.78] {
                mesh.lathe(
                    Feat.log, ink(4), at: V(0, y + (y > 0 ? 0.0006 : -0.0006), 0),
                    profile: [(0, r * ring - 0.002), (0, r * ring + 0.002)], sides: 16)
            }
        }
        mesh.rod(
            Feat.log, ink(10), from: V(r - 0.01, h * 0.62, 0.02), to: V(r + 0.05, h * 0.72, 0.03), radius: 0.02, end: 0.017,
            rounded: false, sides: 7)
        mesh.ball(Feat.log, ink(0), at: V(r + 0.051, h * 0.722, 0.0302), radii: V(0.004, 0.016, 0.016), rot: rz(-0.75), rings: 4, sides: 10)
    }

    private func directFeats(_ m: inout LiveMotion) {
        guard let take = Take(m), take.w > 0.001 else { return }
        let w = CGFloat(take.w)
        switch take.name {
        case "star":
            // The eyes go up with the star, and the knees give at the catch.
            let now = featStarNow(take)
            m.gaze += w * (CGFloat(1.5 * now.look) - 0.5 * m.gaze)
            m.load += w * CGFloat(now.give)
        case "backflip":
            let now = featFlipNow(take)
            m.load += w * (CGFloat(min(1, 0.85 * now.wind + 0.7 * now.tuck + now.deep)) - m.load)
            m.gaze += w * (CGFloat(0.5 * now.deep) - m.gaze)
        case "log":
            // A start, before he is gone.
            m.load += w * CGFloat(0.4 * sin(.pi * sat(take.t / 0.22)))
        case "seals":
            // A dip of the knees as each seal is struck.
            var dip: Float = 0
            for at in Feat.Seal.times.dropFirst() { dip += sin(.pi * sat((take.t - at) / 0.22)) }
            m.load += w * CGFloat(0.13 * dip)
        case "guard":
            // Down before the hop into the stance, and down again out of the hop back.
            let back = take.length - Feat.Stance.back
            let dip = sin(.pi * sat(take.t / 0.15)) + 0.8 * sin(.pi * sat((take.t - back - Feat.Stance.out) / 0.3))
            m.load += w * CGFloat(0.33 * dip)
        case "sword":
            m.load += w * CGFloat(0.3 * featSpan(take.t, 0.2, Feat.Cut.draw + 0.05, into: 0.2, out: 0.08))
        case "nap":
            // Down before the hop, and up into it faster and faster.
            let push = sat((take.t - (Feat.Nap.hop - 0.1)) / 0.1)
            m.load += w * CGFloat(0.5 * featRise(take.t, 0.02, 0.2) * (1 - push * push))
        default: break
        }
    }

    /// Before the costume is fitted: the pose and the props of the turn.
    private func finishFeats(_ sk: inout Skeleton, _ m: LiveMotion) -> FeatKit {
        // The tail joints have no place of their own on a biped.
        sk.hide(Feat.star)
        sk.hide(Feat.log)
        var kit = FeatKit()
        guard let take = Take(m), take.w > 0.001 else { return kit }
        switch take.name {
        case "star": featStar(&sk, take, &kit)
        case "backflip": featBackflip(&sk, take, &kit)
        case "log": featLog(&sk, take, &kit)
        case "seals": featSeals(&sk, take, &kit)
        case "guard": featStance(&sk, take, &kit)
        case "nap": featNap(&sk, take, &kit)
        case "tiptoe": featTiptoe(&sk, take, &kit)
        case "sword": featSword(&sk, take, &kit)
        default: break
        }
        return kit
    }

    /// After the costume is fitted: lids, fingers, and the figure drawn in.
    private func finishFeats(_ sk: inout Skeleton, _ m: LiveMotion, after kit: FeatKit) {
        let lids = max(kit.blink, 0.5 * kit.narrow)
        if lids > 0.001, NinjaHood.page != nil {
            let t = Float(m.seconds)
            let closed = max(lids, max(AerialRig.blink(t, salt: 1.6), Float(m.tired) * 0.4))
            for bone in [Bone.earL, .earR] {
                sk.attach(bone, to: .head, at: V(0, Feat.lidY, 0), scale: V(1, closed, 1))
            }
        }
        if m.poleGrip < 0.001 {
            for (s, close) in [(Float(1), kit.curlL), (-1, kit.curlR)] where close > 0.001 {
                // As PoleGlove closes them on a pole, unsuited.
                let hand: Bone = s > 0 ? .handL : .handR
                let first = PoleGlove.proximal(s), last = PoleGlove.distal(s)
                let knuckle = V(0, -0.034, -s * 0.001), middle = V(0, -0.053, -s * 0.004)
                let p = rx(s * close * 1.03), q = p * rx(s * close * 1.02)
                let fixed = knuckle - p * knuckle
                sk.attach(first, to: hand, at: fixed, rot: p)
                sk.attach(last, to: hand, at: fixed + p * middle - q * middle, rot: q)
            }
        }
        if let gone = kit.gone { featVanish(&sk, in: gone.scale, toward: gone.at) }
    }

    // MARK: Posing

    /// From 0 to 1 between two moments, eased.
    private func featRise(_ t: Float, _ a: Float, _ b: Float) -> Float { ease((t - a) / max(0.0001, b - a)) }
    /// 1 between two moments, rising over `into` and falling over `out`.
    private func featSpan(_ t: Float, _ a: Float, _ b: Float, into: Float = 0.15, out: Float = 0.15) -> Float {
        ease((t - a) / into) * (1 - ease((t - b) / out))
    }
    /// From 0 to 1 the way a thing that is thrown into place arrives: past it, and back.
    private func featSnap(_ x: Float, stiff: Float = 13, damp: Float = 8) -> Float {
        x <= 0 ? 0 : 1 - exp(-damp * x) * (cos(stiff * x) + damp / stiff * sin(stiff * x))
    }
    private func featPart(_ x: Float) -> Float { x - floor(x) }

    /// The head and what hangs on it, turned about the head.
    private func featHead(_ sk: inout Skeleton, _ r: Rotation) {
        sk.move([.head, .earL, .earR, .nose], turn: r, about: sk.origin(.head))
    }

    /// Two segments from `a` toward `b`, the joint between them toward
    /// `pole`, starting from the limb exactly as the rig has it, stretch and
    /// all. With a `floor` the joint is kept that far above the ground,
    /// turned out to its own `side` (1 near, -1 far) as far as it takes.
    private func featBend(
        _ sk: inout Skeleton, _ upper: Bone, _ lower: Bone, end: Bone, from a: V, to b: V, pole: V, floor: Float? = nil,
        side: Float = 1
    ) -> V {
        let joint = sk.origin(lower)
        var l1 = simd_length(joint - sk.origin(upper)), l2 = simd_length(sk.origin(end) - joint)
        guard l1 > 0.0001, l2 > 0.0001 else { return b }
        var delta = b - a
        var d = simd_length(delta)
        if d < 0.0001 { delta = V(0, -0.0001, 0); d = 0.0001 }
        let axis = delta / d
        // Out of reach it is drawn out a little, as the rig draws it, and then no further.
        if d > l1 + l2 {
            let more = min(1.12, d / (l1 + l2))
            l1 *= more; l2 *= more
        }
        let span = min(l1 + l2, max(abs(l1 - l2) + 0.00001, d))
        let along = (l1 * l1 - l2 * l2 + span * span) / (2 * span)
        let out = sqrt(max(0, l1 * l1 - along * along))
        var across = pole - simd_dot(pole, axis) * axis
        if simd_length_squared(across) < 1e-8 {
            across = abs(axis.y) < 0.9 ? up3 : right3
            across -= simd_dot(across, axis) * axis
        }
        var toward = simd_normalize(across)
        let centre = a + axis * along
        if let floor, out > 0.0001, centre.y + out * toward.y < floor {
            var aside = simd_cross(axis, toward)
            if aside.z * side < 0 { aside = -aside }
            // Round the limb's own line by the least angle that lifts the joint to the floor.
            let lift = out * toward.y, more = out * aside.y
            let most = sqrt(lift * lift + more * more)
            if most > 0.000001 {
                let best = atan2(more, lift)
                let slack = acos(min(1, max(-1, (floor - centre.y) / most)))
                func wrapped(_ x: Float) -> Float { x - 2 * .pi * (x / (2 * .pi)).rounded(.down) }
                let turn = (floor - centre.y) >= most ? wrapped(best) : min(wrapped(best - slack), wrapped(best + slack))
                toward = cos(turn) * toward + sin(turn) * aside
            }
        }
        let middle = centre + toward * out
        let last = a + axis * span
        sk.lay(upper, from: a, to: middle, stretched: true)
        sk.lay(lower, from: middle, to: last, stretched: true)
        return last
    }

    /// Which way a limb is bent now: from the middle of it to its joint.
    private func featBent(_ sk: Skeleton, _ upper: Bone, _ lower: Bone, _ end: Bone, else fallback: V) -> V {
        let d = sk.origin(lower) - (sk.origin(upper) + sk.origin(end)) * 0.5
        return simd_length_squared(d) > 1e-7 ? simd_normalize(d) : fallback
    }

    /// One arm to a place: the hand at `target`, the elbow toward `pole`,
    /// as much as `w`. `hand` is how the hand is turned there; left out,
    /// it goes on from the forearm.
    private func featReach(_ sk: inout Skeleton, near: Bool, to target: V, pole: V, w: Float, hand: Rotation? = nil) {
        guard w > 0.0005 else { return }
        let upper: Bone = near ? .armL : .armR, lower: Bone = near ? .elbowL : .elbowR, end: Bone = near ? .handL : .handR
        let was = sk.origin(end), turned = simd_quatf(sk.turn(end))
        let elbow = mix3(featBent(sk, upper, lower, end, else: V(-1, 0, 0)), simd_normalize(pole), w)
        let at = featBend(&sk, upper, lower, end: end, from: sk.origin(upper), to: mix3(was, target, w), pole: elbow)
        let goal = simd_quatf(hand ?? sk.turn(lower))
        sk.put(end, at: at, rot: Rotation(simd_slerp(turned, goal, w)))
    }

    /// One foot to a place (its ankle), the knee toward `pole`, the foot
    /// turned by `turn` there.
    private func featStep(_ sk: inout Skeleton, near: Bool, to target: V, pole: V = V(1, 0, 0), turn: Rotation = eye3, w: Float) {
        guard w > 0.0005 else { return }
        let thigh: Bone = near ? .thighL : .thighR, calf: Bone = near ? .calfL : .calfR, foot: Bone = near ? .footL : .footR
        let was = sk.origin(foot), turned = simd_quatf(sk.turn(foot))
        let knee = mix3(featBent(sk, thigh, calf, foot, else: V(1, 0, 0)), simd_normalize(pole), w)
        let at = featBend(
            &sk, thigh, calf, end: foot, from: sk.origin(thigh), to: mix3(was, target, w), pole: knee,
            floor: Feat.kneeFloor, side: near ? 1 : -1)
        sk.put(foot, at: at, rot: Rotation(simd_slerp(turned, simd_quatf(Rotation(turned) * turn), w)))
    }

    /// Everything above the legs moved as one piece, and the legs after it
    /// to feet that stay where they are: a squat, a lean, a bow. The knees
    /// go on pointing where the rig had them, except as far as `amount`
    /// turns them toward `knees`, `apart` to either side.
    private func featSettle(
        _ sk: inout Skeleton, by shift: V, turn r: Rotation = eye3, about pivot: V = .zero, knees: V = V(1, 0, 0),
        apart: Float = 0, amount: Float = 0
    ) {
        var poles = [V]()
        for near in [true, false] {
            let s: Float = near ? 1 : -1
            let now = featBent(sk, near ? .thighL : .thighR, near ? .calfL : .calfR, near ? .footL : .footR, else: V(1, 0, 0))
            poles.append(mix3(now, simd_normalize(knees + V(0, 0, s * apart)), sat(amount)))
        }
        let hips = [sk.origin(.thighL), sk.origin(.thighR)]
        for (i, near) in [true, false].enumerated() {
            let foot: Bone = near ? .footL : .footR
            let hip = pivot + r * (hips[i] - pivot) + shift
            _ = featBend(
                &sk, near ? .thighL : .thighR, near ? .calfL : .calfR, end: foot, from: hip, to: sk.origin(foot), pole: poles[i],
                floor: Feat.kneeFloor, side: near ? 1 : -1)
        }
        sk.move(Feat.above, by: shift, turn: r, about: pivot)
    }

    /// The whole figure, all that is worn with it, drawn in toward a point.
    private func featVanish(_ sk: inout Skeleton, in scale: Float, toward point: V) {
        let k = max(0.0001, scale)
        guard k < 0.9999 else { return }
        let centre = sk.view * (point + sk.frame)
        for bone in Feat.figure {
            var j = sk.joints[bone.rawValue]
            j.x *= k; j.y *= k; j.z *= k
            j.origin = V4(centre + (j.position - centre) * k, j.origin.w)
            sk.joints[bone.rawValue] = j
        }
    }

    /// Which side of the body the viewer is on: 1 for the near side, and
    /// through nothing as the body turns from one to the other.
    private func featViewerSide(_ sk: Skeleton) -> Float { min(1, max(-1, sk.toViewer.z * 5)) }

    /// Arms folded on the chest.
    private func featFold(_ sk: inout Skeleton, _ w: Float, _ kit: inout FeatKit) {
        let chest = (sk.origin(.armL) + sk.origin(.armR)) * 0.5
        featReach(&sk, near: true, to: chest + V(0.125, -0.1, -0.045), pole: V(0.1, -1, 0.9), w: w, hand: rz(-1.2) * rx(-1.3))
        featReach(&sk, near: false, to: chest + V(0.135, -0.125, 0.05), pole: V(0.1, -1, -0.9), w: w, hand: rz(-1.2) * rx(1.3))
        kit.curlL = mixf(kit.curlL, 0.5, w)
        kit.curlR = mixf(kit.curlR, 0.5, w)
    }

    /// A burst of the smoke decoy's smoke, `age` seconds after it went off
    /// at `centre`: it spreads fast, rises, and each puff of it dwindles
    /// away in its own time.
    private func featSmoke(_ sk: inout Skeleton, at centre: V, age: Float, size: Float = 1, w: Float, salt: Float = 0) {
        guard age > 0, age < 1.5, w > 0.001 else { return }
        let right = sk.toScreenRight, out = sk.toViewer
        let spread = 1 - exp(-age * 11)
        for (k, bone) in Feat.smoke.enumerated() {
            let f = Float(k)
            let angle = f * 2.399 + salt * 6.3
            let far: Float = k == 0 ? 0 : (0.17 + 0.07 * featPart(f * 0.618 + salt)) * size
            let life = 0.7 + 0.45 * featPart(f * 0.382 + salt * 3)
            let grown = ease(age / 0.09) * (1 - ease((age - 0.3 * life) / (0.7 * life)))
            let p =
                centre + right * (cos(angle) * far * spread)
                + up3 * (sin(angle) * far * 1.2 * spread + (0.1 + 0.07 * featPart(f * 0.71)) * age) + out * (0.24 + 0.012 * f)
            // The decoy's puffs are smaller than the puffs of a burst like this.
            let big = 1.6 * size * (k == 0 ? 1.15 : 0.7 + 0.3 * featPart(f * 0.53 + salt))
            sk.put(bone, at: p, rot: sk.facingViewer * rz(angle + age * (k % 2 == 0 ? 0.8 : -0.8)), scale: max(0.0001, big * grown * w))
        }
    }

    // MARK: The throwing star

    private func featStarNow(_ take: Take) -> (
        hand: Float, star: Float, spin: Float, aloft: Bool, since: Float, look: Float, give: Float, cool: Float
    ) {
        typealias Star = Feat.Star
        let t = take.t
        var hand: Float = 0, star: Float = Star.held, spin: Float = 0, aloft = false
        var since: Float = -1
        for toss in Star.tosses where t >= toss.dip {
            let land = toss.release + toss.air
            if t < toss.flick {
                hand = -0.08 * ease((t - toss.dip) / (toss.flick - toss.dip))
                star = hand + Star.held
            } else if t < toss.release {
                // Faster and faster, so that it leaves the fingers at the speed they have.
                let speed = (Star.caught - Star.top + 0.5 * Star.gravity * toss.air * toss.air) / toss.air
                let power = speed * (toss.release - toss.flick) / (Star.top + 0.08)
                hand = -0.08 + (Star.top + 0.08) * pow((t - toss.flick) / (toss.release - toss.flick), power)
                star = hand + Star.held
            } else if t < land {
                let air = t - toss.release
                let speed = (Star.caught - Star.top + 0.5 * Star.gravity * toss.air * toss.air) / toss.air
                // The hand goes on up after it a little way before it comes down to wait.
                hand = Star.top + speed * air * exp(-air / 0.022) + (Star.caught - Star.top) * ease(air / 0.3)
                star = Star.top + Star.held + speed * air - 0.5 * Star.gravity * air * air
                spin = air / toss.air * toss.turns * 2 * .pi
                aloft = true
            } else {
                // The hand gives under it and comes back up to where it began.
                let k = sat((t - land) / 0.4)
                hand = Star.caught * (1 - ease(k)) - 0.06 * sin(.pi * k)
                star = hand + Star.held
                since = t - land
            }
        }
        // The knees go with the hand: down with it, and up a little as it throws.
        let give = 3.4 * max(0, -hand) - 1.1 * max(0, min(hand, 0.1)) * (aloft ? 0.4 : 1)
        // The second one he does not watch.
        let second = Star.tosses[1]
        let cool = featSpan(t, second.release + 0.08, second.release + second.air + 0.5, into: 0.2, out: 0.3)
        let look = sat((star - Star.held - 0.05) / 0.8) * (1 - cool)
        return (hand, star, spin, aloft, since, look, give, cool)
    }

    /// Thrown up twice from the raised fingertips and caught on them again:
    /// the second time without looking.
    private func featStar(_ sk: inout Skeleton, _ take: Take, _ kit: inout FeatKit) {
        typealias Star = Feat.Star
        let now = featStarNow(take), t = take.t, w = take.w
        let raised = featRise(t, 0, 0.5) * (1 - featRise(t, Star.away, Star.away + 0.45)) * w
        let rest = sk.origin(.armL) + V(0.2, -0.13, 0.0)
        // Fingers up, the palm outward.
        featReach(&sk, near: true, to: rest + V(0, now.hand, 0), pole: V(-0.2, -1, 0.35), w: raised, hand: rx(.pi) * rz(0.12))
        kit.curlL = mixf(kit.curlL, now.aloft ? 0 : 0.12, raised)
        // It comes out of the hand as the hand comes up, and goes back into it.
        let size = featRise(t, 0.12, 0.45) * (1 - featRise(t, Star.away + 0.08, Star.away + 0.4)) * w
        let wrist = sk.origin(.handL)
        let held = wrist + V(0.004, Star.held, 0.018)
        let flying = rest + V(0.004, now.star, 0.018)
        let place = now.aloft ? mix3(held, flying, w) : held
        sk.put(Feat.star, at: place, rot: sk.facingViewer * rx(0.3) * rz(.pi / 4 + now.spin), scale: max(0.0001, size))
        // The head tips back further than the eyes alone would take it.
        featHead(&sk, rz(0.3 * w * now.look))
        featHead(&sk, ry(-0.75 * featViewerSide(sk) * now.cool * w))
        kit.narrow = 0.9 * now.cool * w
    }

    // MARK: The backflip

    /// Wound up, in the air, and down in a low crouch with a hand on the ground.
    private func featFlipNow(_ take: Take) -> (
        wind: Float, tuck: Float, deep: Float, height: Float, angle: Float, part: Float
    ) {
        typealias Flip = Feat.Flip
        let t = take.t
        // Down, and up out of it faster and faster until the feet leave the ground.
        let push = sat((t - 0.33) / (Flip.launch - 0.33))
        let wind = featRise(t, 0, 0.3) * (1 - push * push)
        let air = t - Flip.launch
        let s = sat(air / Flip.air)
        let flying = air > 0 && air < Flip.air
        let height = flying ? Flip.speed * air - 0.5 * Flip.gravity * air * air : 0
        // Slow off the ground, fast when he is small, slow coming in.
        let angle = flying ? 2 * Float.pi * (s - 0.6 * sin(2 * .pi * s) / (2 * .pi)) : 0
        let tuck = featRise(s, 0.06, 0.34) * (1 - featRise(s, 0.62, 0.96))
        // The knees take the landing: down, a little too far, and up to where he stays.
        let down = t - Flip.land
        let deep = featSnap(down, stiff: 12, damp: 9) * (1 - featRise(t, Flip.up, Flip.up + 0.55))
        return (wind, tuck, deep, height, angle, s)
    }

    private func featBackflip(_ sk: inout Skeleton, _ take: Take, _ kit: inout FeatKit) {
        typealias Flip = Feat.Flip
        let now = featFlipNow(take), t = take.t, w = take.w
        let hips = sk.origin(.pelvis)
        featSettle(
            &sk, by: V(0.03 * now.deep, -0.19 * now.tuck - 0.15 * now.deep, 0) * w,
            turn: rz((-0.55 * now.tuck - 0.3 * now.deep) * w), about: hips)
        // The arms: thrown up to start it, round the knees in the air, one hand to the ground.
        let flung = featRise(t, 0.34, Flip.launch + 0.04) * (1 - featRise(now.part, 0.1, 0.36)) * w
        let hugging = now.tuck * w, down = min(1, now.deep) * w
        for near in [true, false] {
            let s: Float = near ? 1 : -1
            let shoulder = sk.origin(near ? .armL : .armR)
            featReach(&sk, near: near, to: shoulder + V(-0.06, 0.3, 0), pole: V(0.3, 0, s), w: flung)
            let knee = sk.origin(near ? .calfL : .calfR)
            featReach(&sk, near: near, to: knee + V(0.035, -0.03, s * 0.035), pole: V(-0.4, -1, s * 0.6), w: hugging)
        }
        featReach(
            &sk, near: true, to: V(hips.x + 0.27, 0.024, 0.11), pole: V(-0.5, 0.3, 1), w: down, hand: rz(.pi / 2) * ry(.pi / 2))
        featReach(&sk, near: false, to: sk.origin(.armR) + V(-0.24, 0.05, -0.08), pole: V(-0.2, 1, -0.6), w: down)
        kit.curlR = mixf(kit.curlR, 1, max(down, hugging))
        kit.curlL = mixf(kit.curlL, 1, hugging * (1 - down))
        // The head stays up out of the crouch, looking where he is going.
        featHead(&sk, rz(0.42 * down))
        // And once, held there, round at whoever is watching.
        let seen = featSpan(t, Flip.land + 0.3, Flip.up - 0.08, into: 0.16, out: 0.2) * w
        featHead(&sk, ry(-0.8 * featViewerSide(sk) * seen))
        kit.narrow = down
        // Broken off in the air, he is brought upright the shorter way
        // round: back if it happened before he was upside down, on round
        // if after. Which it was shows in how much of him the turn still
        // has, since that falls away at a known rate; so neither way is
        // ever changed for the other part way through.
        var angle = now.angle * w
        let over = t - (Flip.launch + Flip.air / 2)
        if over > 0, t < Flip.land {
            let x = 30 * over
            if w >= (1 + x) * exp(-x) { angle = 2 * .pi - (2 * .pi - now.angle) * w }
        }
        sk.moveAll(by: V(0, now.height * w, 0), turn: rz(angle), about: Flip.middle)
    }

    // MARK: The substitution

    /// Poked: smoke, and a log stands where he was. More smoke, and he is
    /// back with his arms folded.
    private func featLog(_ sk: inout Skeleton, _ take: Take, _ kit: inout FeatKit) {
        let t = take.t, w = take.w
        let out: Float = 0.14, back = max(1.5, take.length - 1.7)
        let middle = V(0, 0.48, 0)
        let gone = featRise(t, out + 0.02, out + 0.17) * (1 - featRise(t, back + 0.07, back + 0.24))
        // He comes back already folded up, and looks round at whoever it was.
        let smug = featRise(t, back - 0.1, back) * w
        featFold(&sk, smug, &kit)
        featHead(&sk, ry(-0.8 * featViewerSide(sk) * featRise(t, back + 0.25, back + 0.5) * w))
        kit.narrow = smug
        kit.gone = (middle, 1 - gone * w)

        // The log drops the last of the way, rocks, and is rocked once more.
        let there = featRise(t, out + 0.05, out + 0.2) * (1 - featRise(t, back + 0.02, back + 0.16)) * w
        if there > 0.001 {
            let fall = t - out - 0.2
            let height = fall < 0 ? 0.07 : max(0, 0.07 - 0.5 * 13.4 * fall * fall)
            let landed = fall - 0.1
            var rock = landed > 0 ? 0.13 * exp(-3.2 * landed) * sin(15 * landed) : 0
            let again = t - (out + 0.95)
            if again > 0 { rock += 0.07 * exp(-3.5 * again) * sin(13 * again) }
            // Drawn up out of the middle of the smoke, as he was drawn into it.
            let base = mix3(middle, V(0, height, 0), there)
            sk.put(Feat.log, at: base, rot: sk.facingViewer * rz(rock) * ry(-0.5), scale: max(0.0001, there))
        }
        // The decoy's smoke serves both bursts; the second takes over as the first is gone.
        if t > back - 0.05 {
            featSmoke(&sk, at: middle, age: t - back + 0.05, size: 1.05, w: w, salt: take.seed + 0.37)
        } else {
            featSmoke(&sk, at: middle, age: t - out, size: 1.2, w: w, salt: take.seed)
        }
    }

    // MARK: Hand seals

    /// Four seals made to the viewer, the last with the eyes shut. What
    /// comes of it is one small puff of smoke.
    private func featSeals(_ sk: inout Skeleton, _ take: Take, _ kit: inout FeatKit) {
        typealias Seal = Feat.Seal
        let t = take.t, w = take.w
        let end = take.length - 0.75
        let on = featRise(t, 0, 0.4) * (1 - featRise(t, end, end + 0.45)) * w
        featSettle(&sk, by: V(0, -0.035 * on, 0), apart: 0.5, amount: on)
        let chest = (sk.origin(.armL) + sk.origin(.armR)) * 0.5
        // Each seal: the near wrist from the middle of the chest and how
        // that hand is turned, then the far one. Fingers up is `up`.
        let up = rz(.pi)
        let seal: [(V, Rotation, V, Rotation)] = [
            (V(0.17, -0.11, -0.004), up, V(0.17, -0.11, 0.004), up),
            (V(0.16, -0.1, 0.04), rx(2.45), V(0.185, -0.1, -0.04), rx(-2.45)),
            (V(0.1, 0.09, 0.15), up, V(0.17, -0.13, -0.07), rx(-.pi / 2)),
            (V(0.2, -0.07, -0.004), up, V(0.2, -0.07, 0.004), up),
        ]
        var l = seal[0].0, r = seal[0].2
        var lq = simd_quatf(seal[0].1), rq = simd_quatf(seal[0].3)
        for i in 1..<seal.count {
            let k = featRise(t, Seal.times[i], Seal.times[i] + 0.13)
            l = mix3(l, seal[i].0, k); r = mix3(r, seal[i].2, k)
            lq = simd_slerp(lq, simd_quatf(seal[i].1), k); rq = simd_slerp(rq, simd_quatf(seal[i].3), k)
        }
        featReach(&sk, near: true, to: chest + l, pole: V(-0.1, -0.6, 1), w: on, hand: Rotation(lq))
        featReach(&sk, near: false, to: chest + r, pole: V(-0.1, -0.6, -1), w: on, hand: Rotation(rq))
        // The second seal interlocks the fingers; in the third the far hand is a fist under the flat near one.
        let laced = featRise(t, Seal.times[1], Seal.times[1] + 0.13) * (1 - featRise(t, Seal.times[2], Seal.times[2] + 0.13))
        let third = featRise(t, Seal.times[2], Seal.times[2] + 0.13) * (1 - featRise(t, Seal.times[3], Seal.times[3] + 0.13))
        kit.curlL = mixf(kit.curlL, 0.55 * laced, on)
        kit.curlR = mixf(kit.curlR, 0.55 * laced + 0.9 * third, on)
        kit.narrow = 0.8 * on
        kit.blink = featSpan(t, Seal.times[3] + 0.12, Seal.poof, into: 0.1, out: 0.06) * w
        featSmoke(&sk, at: chest + V(0.2, 0.14, 0), age: t - Seal.poof, size: 0.3, w: w, salt: take.seed)
        // He watches it go, his head on one side.
        let watching = featSpan(t, Seal.poof + 0.12, end + 0.1, into: 0.25, out: 0.3) * w
        featHead(&sk, rx(0.24 * watching) * rz(0.14 * watching))
    }

    // MARK: The guard

    /// Poked: a hop into a wide low stance toward the viewer, the open
    /// hand held out to one side, which beckons twice. A hop back out of it.
    private func featStance(_ sk: inout Skeleton, _ take: Take, _ kit: inout FeatKit) {
        typealias Stance = Feat.Stance
        let t = take.t, w = take.w
        let back = take.length - Stance.back
        func hop(_ from: Float, _ air: Float) -> Float {
            let a = t - from
            return a > 0 && a < air ? 0.5 * Stance.gravity * a * (air - a) : 0
        }
        // The feet part and close only while they are off the ground.
        let wide =
            featRise(t, Stance.off + 0.02, Stance.off + Stance.air - 0.02)
            * (1 - featRise(t, back + 0.02, back + Stance.out - 0.02)) * w
        // He leaves it by straightening his legs, faster and faster, and
        // his feet come off the ground at the speed he has by then.
        let push = 2 * Stance.depth / (0.5 * Stance.gravity * Stance.out)
        let spring = sat((t - (back - push)) / push)
        let low = featSnap(t - Stance.off - Stance.air, stiff: 14, damp: 9) * (1 - spring * spring) * w
        let armed = featRise(t, Stance.off, Stance.off + 0.22) * (1 - featRise(t, back - 0.32, back + 0.06)) * w
        for near in [true, false] {
            let s: Float = near ? 1 : -1
            let foot = sk.origin(near ? .footL : .footR)
            featStep(&sk, near: near, to: foot + V(s * 0.03, 0, s * 0.15), pole: V(0.5, 0, s), w: wide)
        }
        // Twice: the fingers of the open hand close toward him, and he sinks a little on his knees with each.
        let phase = (t - 1.05) / 0.42
        let beckon: Float = phase > 0 && phase < 2 ? pow(sin(.pi * phase), 2) : 0
        featSettle(
            &sk, by: V(0, (-Stance.depth - 0.018 * beckon) * low, 0.012 * sin(2.3 * t) * low), turn: ry(0.3 * low),
            about: sk.origin(.pelvis), knees: V(0.5, 0, 0), apart: 1, amount: max(low, wide))
        // The open hand out to the side, palm up, where the beckoning shows; the fist back at the ribs.
        let chest = (sk.origin(.armL) + sk.origin(.armR)) * 0.5
        featReach(
            &sk, near: true, to: chest + V(0.1, -0.03 + 0.05 * beckon, 0.3 - 0.035 * beckon), pole: V(0, -1, 0.15), w: armed,
            hand: rx(-.pi / 2) * ry(.pi) * rx(0.4 + 1.0 * beckon))
        featReach(&sk, near: false, to: chest + V(0.09, -0.19, -0.13), pole: V(-0.6, -0.3, -1), w: armed, hand: rz(1.5))
        kit.curlL = mixf(kit.curlL, 0.05 + 0.85 * beckon, armed)
        kit.curlR = mixf(kit.curlR, 1, armed)
        // The chest is turned; the eyes stay on the viewer, and the head goes over with each beckon.
        featHead(&sk, ry(-0.3 * low) * rx(0.13 * beckon * armed))
        kit.narrow = armed
        sk.moveAll(by: V(0, (hop(Stance.off, Stance.air) + hop(back, Stance.out)) * w, 0))
    }

    // MARK: Nodding off

    /// A hop, and he is sitting cross-legged with his hands on his knees.
    /// The eyes shut; the head sinks, until it falls too far and he starts
    /// awake, looks to see whether anyone saw, and gets to his feet as if
    /// nothing had happened.
    private func featNap(_ sk: inout Skeleton, _ take: Take, _ kit: inout FeatKit) {
        typealias Nap = Feat.Nap
        let t = take.t, w = take.w
        let up = Nap.up(take.length), since = t - Nap.wake
        // How far the hips are below standing: down under gravity, and up again under it.
        var down: Float = 0
        if t > up {
            down = Nap.drop * (1 - featRise(t, up, up + Nap.rise))
        } else if t > Nap.hop {
            let a = t - Nap.hop
            down = min(Nap.drop, -Nap.spring * a + 0.5 * Nap.gravity * a * a)
        }
        let sitting = featRise(t, Nap.hop + 0.05, Nap.seated) * (1 - featRise(t, up - 0.02, up + 0.3))
        let crossed = featRise(t, Nap.hop, Nap.hop + 0.24) * (1 - featRise(t, up + 0.04, up + 0.36)) * w

        var droop = 0.45 * featRise(t, Nap.asleep, 2.8) - 0.26 * featRise(t, 2.8, 3.0) + 0.81 * featRise(t, 3.1, Nap.wake)
        // Up with a start: past upright, and back to it.
        if since > 0 { droop *= 1 - featSnap(since, stiff: 14, damp: 6) }
        let ready = featSpan(t, up - 0.3, up + 0.08, into: 0.28, out: 0.2)
        let hips = sk.origin(.pelvis)
        // He lands on it and it goes through him: forward, and back.
        let thud = t - Nap.seated
        let bow = thud > 0 && t < up ? 0.2 * exp(-6 * thud) * sin(10 * thud) : 0
        featSettle(
            &sk, by: V(-0.03 * sitting, -max(0, down), 0) * w,
            turn: rz((-0.24 * droop - 0.3 * ready + 0.05 * sitting - bow) * w), about: hips, knees: V(0.45, 0.25, 0), apart: 1,
            amount: crossed)
        // The legs cross while they are off the ground, tucked up under him as he comes down.
        let seat = sk.origin(.pelvis).y
        for (i, near) in [true, false].enumerated() {
            let s: Float = near ? 1 : -1
            // Tucked up under him as he comes down; getting up, they stay
            // on the ground, only clear of it while they turn over.
            let tucked = t < up ? 0.5 * max(0, seat - 0.09) : 0
            let ankle = Nap.ankles[i] + V(0, tucked + 0.1 * (1 - crossed), 0)
            featStep(&sk, near: near, to: ankle, pole: V(0.45, 0.25, s), turn: ry(s * 1.2) * rx(s * 0.9), w: crossed)
        }
        // Hands on the knees; thrown out as he comes up.
        let resting = featRise(t, Nap.hop + 0.12, Nap.seated + 0.25) * (1 - featRise(t, up - 0.05, up + 0.12)) * w
        let flung = featSpan(t, up + 0.04, up + Nap.rise - 0.1, into: 0.16, out: 0.3) * w
        for near in [true, false] {
            let s: Float = near ? 1 : -1
            let knee = sk.origin(near ? .calfL : .calfR)
            featReach(&sk, near: near, to: knee + V(-0.02, 0.07, -s * 0.03), pole: V(-0.5, -0.3, s), w: resting)
            featReach(
                &sk, near: near, to: sk.origin(near ? .armL : .armR) + V(0.16, 0.02, s * 0.14), pole: V(-0.3, -1, s * 0.4),
                w: flung)
        }
        kit.curlL = mixf(kit.curlL, 0.4, resting)
        kit.curlR = mixf(kit.curlR, 0.4, resting)

        let asleep = featRise(t, Nap.shut, Nap.shut + 0.5) * (1 - featRise(since, 0, 0.06))
        kit.blink = asleep * w
        // The head goes further than the body, and rides the breath while he sleeps.
        let breath = 2 * Float.pi * (t - Nap.asleep) / 1.55
        featHead(&sk, rz((-0.6 * droop - 1.1 * bow + 0.035 * asleep * sin(breath)) * w))
        let toward = featSpan(t, Nap.wake + 0.55, Nap.wake + 1.05, into: 0.14, out: 0.16)
        let away = featSpan(t, Nap.wake + 1.15, Nap.wake + 1.6, into: 0.16, out: 0.2)
        featHead(&sk, ry((-0.9 * toward + 0.65 * away) * featViewerSide(sk) * w))
        kit.narrow = 0.75 * featSpan(t, Nap.wake + 1.75, up + 0.1, into: 0.3, out: 0.2) * w
        // Off the ground with the hop at either end, feet and all.
        sk.moveAll(by: V(0, max(0, -down) * w, 0))
    }

    // MARK: Tiptoeing

    /// Four huge careful steps on the spot. In the middle of the third he
    /// stops with the foot in the air and looks at whoever is watching.
    private func featTiptoe(_ sk: inout Skeleton, _ take: Take, _ kit: inout FeatKit) {
        let t = take.t, w = take.w
        let end = take.length - 0.5
        let sneak = featRise(t, 0, 0.4) * (1 - featRise(t, end, end + 0.4)) * w
        // Each step: which leg, when it lifts, and how long it is held up.
        let steps: [(near: Bool, at: Float, hold: Float)] = [
            (true, 0.4, 0.1), (false, 1.2, 0.1), (true, 2.0, 1.15), (false, 3.85, 0.1),
        ]
        var up: [Float] = [0, 0]
        for s in steps {
            up[s.near ? 0 : 1] += featRise(t, s.at, s.at + 0.32) * (1 - featRise(t, s.at + 0.32 + s.hold, s.at + 0.7 + s.hold))
        }
        let caught = featSpan(t, 2.36, 3.0, into: 0.07, out: 0.16)
        featSettle(
            &sk, by: V(0.01, -0.05 + 0.022 * (up[0] + up[1]), 0) * sneak, turn: rz(-0.24 * sneak), about: sk.origin(.pelvis))
        for (i, near) in [true, false].enumerated() {
            let foot = sk.origin(near ? .footL : .footR)
            featStep(&sk, near: near, to: foot + V(0.07, 0.23, 0), pole: V(1, 0.3, 0), turn: rz(-0.75), w: up[i] * sneak)
        }
        // Hands held up in front like paws, bobbing against the steps.
        let bob = 0.02 * (up[0] - up[1])
        featReach(
            &sk, near: true, to: sk.origin(.armL) + V(0.17, -0.03 + bob, -0.02), pole: V(-0.3, -1, 0.4), w: sneak, hand: rz(0.7))
        featReach(
            &sk, near: false, to: sk.origin(.armR) + V(0.2, -0.07 - bob, 0.02), pole: V(-0.3, -1, -0.4), w: sneak, hand: rz(0.7))
        kit.curlL = mixf(kit.curlL, 0.4, sneak)
        kit.curlR = mixf(kit.curlR, 0.4, sneak)
        // The head stays level and looks about; caught, it looks straight out of the screen.
        let about = 0.42 * sin(2.4 * t) * (1 - caught)
        featHead(&sk, rz(0.2 * sneak))
        featHead(&sk, ry(-(about + 0.95 * caught) * featViewerSide(sk) * sneak))
        kit.narrow = 0.8 * sneak * (1 - caught)
    }

    // MARK: The sword

    /// Drawn and cut in a blink, held, shaken off, and then put back very
    /// carefully: the point will not find its place on the back at first.
    /// The bokken comes from over the shoulder turned away from whoever is
    /// watching, so that it comes and goes behind the body.
    private func featSword(_ sk: inout Skeleton, _ take: Take, _ kit: inout FeatKit) {
        typealias Cut = Feat.Cut
        typealias Blade = Feat.Blade
        let t = take.t, w = take.w
        // The side it is drawn on, +z for the near arm.
        let s: Float = sk.toViewer.z >= 0 ? -1 : 1
        let near = s > 0
        func side(_ v: V) -> V { V(v.x, v.y, v.z * s) }
        let lunge = featSnap(t - Cut.high, stiff: 13, damp: 8) * (1 - featRise(t, Cut.shake + 0.1, Cut.lifted + 0.2)) * w
        featSettle(&sk, by: V(0.05, -0.08, 0) * lunge, turn: rz(-0.2 * lunge), about: sk.origin(.pelvis))
        let up = side(Blade.up)
        let home = axes(along: -up, facing: V(-1, 0, 0))
        let upward = sk.turn(.trunk) * up
        let mouth = sk.point(.trunk, side(Blade.mouth))
        let shoulder = sk.origin(near ? .armL : .armR)
        // Where the fist is and which way the blade points, moment by moment.
        // The blade turns in the plane he faces along: the angle is from
        // straight ahead, and the last number is how far it points aside.
        let sheathed = atan2(-upward.y, -upward.x), aside = -upward.z
        let fumble = featSpan(t, Cut.over, Cut.found, into: 0.1, out: 0.3)
        let miss = V(0.05 * sin(6.3 * t), -0.03 * max(0, sin(9 * t)), s * 0.045 * sin(4.1 * t + 1)) * fumble
        let grip = mouth + upward * Blade.hold
        let above = grip + upward * (Blade.length + 0.012)
        let keys: [(at: Float, fist: V, angle: Float, aside: Float)] = [
            (Cut.draw, grip, sheathed, aside),
            (Cut.high, shoulder + side(V(-0.02, 0.27, 0.02)), sheathed - 2.86, 0.05 * s),
            (Cut.low, shoulder + side(V(0.27, -0.14, -0.02)), sheathed - 5.34, 0),
            (Cut.shake, shoulder + side(V(0.27, -0.14, -0.02)), sheathed - 5.34, 0),
            (Cut.shake + 0.12, shoulder + side(V(0.24, -0.2, 0.04)), sheathed - 5.95, 0.1 * s),
            (Cut.lifted, shoulder + side(V(0.2, -0.04, 0.02)), sheathed - 3.59, 0),
            (Cut.over, above + miss, sheathed, aside),
            (Cut.found, above, sheathed, aside),
            (Cut.home, grip, sheathed, aside),
        ]
        var fist = keys[0].fist, angle = keys[0].angle, lean = keys[0].aside
        for (a, b) in zip(keys, keys.dropFirst()) where t > a.at {
            // Home slowly: slower still as the guard comes up to its place.
            let k = b.at == Cut.home ? 1 - pow(1 - sat((t - a.at) / (b.at - a.at)), 2.4) : featRise(t, a.at, b.at)
            fist = mix3(a.fist, b.fist, k); angle = mixf(a.angle, b.angle, k); lean = mixf(a.aside, b.aside, k)
        }
        let flat = sqrt(max(0, 1 - lean * lean))
        let blade = simd_normalize(V(cos(angle) * flat, sin(angle) * flat, lean))
        // The flat of it lies on the back at home, and is toward the viewer when it is out.
        let out = featRise(t, Cut.draw, Cut.high) * (1 - featRise(t, Cut.lifted, Cut.over))
        let hint = mix3(sk.turn(.trunk) * home.columns.2, front3, out)
        let face = simd_normalize(hint - simd_dot(hint, blade) * blade)
        let free = Rotation(columns: (simd_cross(blade, face), blade, face))
        // On the back until it is drawn, and back there at the end.
        let drawn = featRise(t, Cut.draw - 0.05, Cut.draw) * (1 - featRise(t, Cut.home, Cut.home + 0.05))
        let guardAt = mix3(mouth, fist + blade * Blade.hold, drawn)
        let turn = Rotation(simd_slerp(simd_quatf(sk.turn(.trunk) * home), simd_quatf(free), drawn))
        // It is there from when the hand comes for it to when it is home again.
        let shown = featRise(t, 0.12, Cut.draw - 0.08) * (1 - featRise(t, Cut.home + 0.05, Cut.home + 0.4)) * w
        if shown > 0.0001 {
            sk.put(Feat.bokken, at: guardAt - turn * V(0, Blade.guardAt, 0), rot: turn, scale: shown)
        }

        // The fist round the hilt: the blade leaves it on the thumb's side.
        let holding = featRise(t, 0.15, Cut.draw - 0.07) * (1 - featRise(t, Cut.home + 0.12, Cut.home + 0.5)) * w
        var arm = simd_normalize(fist - shoulder) + side(V(-0.3, 0, -0.3))
        arm -= simd_dot(arm, blade) * blade
        let fingers = simd_normalize(arm)
        let hand = Rotation(columns: (blade, -fingers, simd_cross(blade, -fingers)))
        let ahead = featRise(t, Cut.high, Cut.low) * (1 - featRise(t, Cut.lifted, Cut.over - 0.15))
        featReach(
            &sk, near: near, to: fist - hand * V(0, -0.035, -0.006), pole: mix3(side(V(0.2, 0.3, 1)), side(V(-0.3, -1, 0.3)), ahead),
            w: holding, hand: hand)
        // The other arm goes back as he cuts.
        featReach(
            &sk, near: !near, to: sk.origin(near ? .armR : .armL) + side(V(-0.2, -0.1, -0.08)), pole: side(V(-0.3, 0.6, -1)),
            w: lunge)
        if near {
            kit.curlL = mixf(kit.curlL, 0.85, holding); kit.curlR = mixf(kit.curlR, 1, lunge)
        } else {
            kit.curlR = mixf(kit.curlR, 0.85, holding); kit.curlL = mixf(kit.curlL, 1, lunge)
        }
        kit.narrow = featSpan(t, 0.2, Cut.lifted, into: 0.2, out: 0.3) * w
        // He looks over his shoulder for the place on his back, and nods when it is in.
        let seeking = featSpan(t, Cut.over - 0.2, Cut.found + 0.3, into: 0.25, out: 0.3) * w
        featHead(&sk, ry(-0.75 * s * seeking) * rz(0.12 * seeking))
        featHead(&sk, rz(-0.16 * sin(.pi * sat((t - Cut.home - 0.05) / 0.4)) * w))
    }
}
