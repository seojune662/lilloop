import CoreGraphics
import Foundation
import LoopCore
import simd

/// The penguin: what it has besides the rig it shares, and how each of its
/// turns (LoopCore/Antics/Penguin.swift) looks. See Cast.swift.
struct PenguinCast: CastMember {
    func direct(_ m: inout LiveMotion) { directTouchAndRest(&m) }
    func build(_ mesh: inout Skin, paint: Int) {
        // Tripo's penguin brings its own body (BirdFigure); the props are ours.
        if !BirdFigure.active(.penguin) { buildAnatomy(&mesh, page: paint + 1) }
        buildIndividuality(&mesh, page: paint)
        buildIcePlay(&mesh, page: paint)
    }
    func finish(_ sk: inout Skeleton, _ m: LiveMotion) {
        defer { BirdFigure.finish(&sk, m, actor: .penguin) }
        finishIndividuality(&sk, m)
        finishIcePlay(&sk, m)
        finishAnatomy(&sk, m)
    }
}

// MARK: - Waterproof plumage and swimming anatomy
extension PenguinCast {
    private static let bite = V(0.221, 0.021, 0)
    private static let skull = V(-0.006, 0.031, 0), radii = V(0.095, 0.075, 0.068)
    private static func eye(_ side: Float) -> V { skull + simd_normalize(V(0.42, 0.27, side * 0.88)) * radii }
    private static func eyeOut(_ side: Float) -> V { simd_normalize((eye(side) - skull) / (radii * radii)) }

    private func buildAnatomy(_ mesh: inout Skin, page: Int) {
        func ink(_ i: Int, gloss: Float = 0) -> Paint { Plumage.colors.paint(i, on: page, gloss: gloss) }
        mesh.remove([.trunk, .head, .neck, .footL, .footR, .wingL, .wingR])
        Plumage.body(&mesh, center: V(0.025, 0.20, 0), radii: V(0.185, 0.33, 0.145),
                     hip: UV(0.271, 0.773), height: 0.866, aspect: 0.602, sourceV: 0.02...0.865)
        BirdSilhouette.shape(&mesh, actor: .penguin)
        Plumage.collar(&mesh, page: page + 1, length: 0.1535, rootRadius: 0.092, tipRadius: 0.067)
        // A round cranium and a separate, forward-only bill. Keeping the
        // bill out of the skull's circular loft fixes the double silhouette
        // of the profile photograph when viewed straight on.
        BirdFaceStudy.head(&mesh, page: page + 4, center: Self.skull, radii: Self.radii,
                           eyes: [Self.eye(1), Self.eye(-1)])
        for side: Float in [-1, 1] {
            let eye = Self.eye(side), out = Self.eyeOut(side), face = BirdFaceStudy.frame(out)
            mesh.ball(.head, Paint(page + 5, 0.5, 0.5, gloss: 0.30), at: eye - out * 0.002,
                      radii: V(0.0096, 0.0088, 0.0048), rot: face, patch: UV(0.49, 0.49), rings: 14, sides: 24)
            BirdFaceStudy.rim(&mesh, paint: ink(0), at: eye, out: out, radius: 0.0092, width: 0.0012)
            let direction = simd_normalize((eye - Self.skull) / Self.radii)
            let u = 0.5 + atan2(direction.z, direction.x) / (2 * Float.pi)
            let v = 0.5 - asin(direction.y) / Float.pi
            mesh.ball(side > 0 ? .earL : .earR, Paint(page + 4, u, v, gloss: 0.02), at: V(0, -0.0102, 0),
                      radii: V(0.0104, 0.0099, 0.0023), rot: face, patch: UV(0.015, 0.020), rings: 12, sides: 24)
        }
        mesh.lathe(.head, ink(1, gloss: 0.18), at: V(0.060, 0.030, 0), rot: rz(-.pi / 2),
                   profile: [(0, 0.025), (0.026, 0.024), (0.077, 0.017), (0.138, 0.009), (0.179, 0.0006)],
                   squash: 1.1, sides: 20)
        for side: Float in [-1, 1] {
            mesh.rod(.head, ink(4, gloss: 0.2), from: V(0.079, 0.012, side * 0.021),
                     to: V(0.198, 0.026, side * 0.009), radius: 0.0034, end: 0.001, sides: 7)
            mesh.rod(.head, ink(7), from: V(0.083, 0.028, side * 0.025),
                     to: V(0.228, 0.030, side * 0.0035), radius: 0.0014, end: 0.0005, sides: 6)
            mesh.ball(.head, ink(7), at: V(0.113, 0.043, side * 0.016),
                      radii: V(0.0033, 0.0015, 0.0007), rot: BirdFaceStudy.frame(simd_normalize(V(0.04, 0.4, side))),
                      rings: 6, sides: 12)
        }
        // Short, thick flippers attach continuously under the shoulder.
        // Their profile is a closed volume rather than a cut-out wing photo.
        for bone in [Bone.wingL, .wingR] {
            BirdMantle.flipper(&mesh,bone:bone,page:mesh.textile.swatches.count-2)
            mesh.ball(bone,Paint(mesh.textile.swatches.count-2,0.035,0.34,gloss:0.055),
                      at:V(0.007,-0.004,0),radii:V(0.040,0.031,0.029),rings:14,sides:24)
        }
        Plumage.webbedFeet(&mesh, page: page, orange: false)
        Plumage.chest(&mesh, center: UV(0.64, 0.80), scale: UV(1.35, 1.11))
        BirdMantle.dress(&mesh,actor:.penguin,center:V(0.025,0.20,0),radii:V(0.185,0.33,0.145))
        Plumage.contour(&mesh, bones: [.trunk], density: 3200, length: 0.012,
                        width: 0.0048, lift: 0.00065, flow: V(-0.28, -1, 0), salt: 71)
        Plumage.contour(&mesh, bones: [.neck], density: 4100, length: 0.013,
                        width: 0.0045, lift: 0.0009, flow: V(0, 1, 0), salt: 72) { _, _ in true }
        Plumage.contour(&mesh, bones: [.head], density: 3800, length: 0.0045,
                        width: 0.0025, lift: 0.0004, salt: 73) { p, n in
            guard p.x < 0.055 && n.y > -0.3 && p.y > 0.004 else { return false }
            return [-Float(1), 1].allSatisfy { simd_distance(p, Self.eye($0)) > 0.017 }
        }
        let skin: Set<Bone> = [.trunk, .head, .wingL, .wingR, .thighL, .thighR, .calfL, .calfR]
        Plumage.seal(&mesh, bones: skin, source: 0, filled: page + 2)
        Plumage.seal(&mesh, bones: skin, source: 1, filled: page + 3)
    }

    private func finishAnatomy(_ sk: inout Skeleton, _ m: LiveMotion) {
        // The humerus lies under the mantle; the swimming foil emerges
        // outside the rib cage instead of disappearing inside its volume.
        let performance = Take(m)?.w ?? 0
        let tucked = (1 - sat(Float(m.lift) + Float(m.grip))) * (1-performance)
        for side:Float in [-1,1] {
            let wing:Bone = side > 0 ? .wingL:.wingR
            sk.put(wing,at:sk.origin(wing)+V(0,0,side*0.042*tucked),rot:sk.turn(wing),scale:simd_length(sk.basis(wing).columns.0))
        }
        let blink = Plumage.blink(Float(m.seconds), tired: Float(m.tired))
        for side: Float in [-1, 1] {
            let bone: Bone = side > 0 ? .earL : .earR
            if blink < 0.012 { sk.hide(bone); continue }
            sk.attach(bone, to: .head, at: Self.eye(side) + Self.eyeOut(side) * 0.0007 + V(0, 0.0102, 0),
                      scale: V(1, blink, 1))
        }
    }
}

// MARK: - Personal prop work
extension PenguinCast {
    private static let individualityColors = Swatches([
        0xE6C992, 0x426B73, 0x70AEB3, 0x628A41, 0xAC753E, 0xF3EFE0, 0x4D392C, 0xCF7861,
    ])
    func pages() -> [CGImage] {
        [Self.individualityColors.page(), Plumage.colors.page(), BirdFaceStudy.penguinCollar(),
         Plumage.solidPhoto(.penguin, 11), Plumage.solidPhoto(.penguin, 12)].compactMap { $0 } + BirdFaceStudy.pages(.penguin) + BirdProps.pages() + BirdMantle.pages(.penguin)
    }

    /// Keep the face details together, including the lids and whiskers already fitted.
    private func individualityLook(_ sk: inout Skeleton, pitch: Float, yaw: Float = 0, w: Float) {
        sk.move([.head, .earL, .earR, .nose], turn: ry(yaw * w) * rz(pitch * w), about: sk.origin(.head))
    }
    private func buildIndividuality(_ mesh: inout Skin, page: Int) {
        func ink(_ n: Int, gloss: Float = 0) -> Paint { Self.individualityColors.paint(n, on: page, gloss: gloss) }

        mesh.ball(.prop0, ink(1, gloss: 0.3), radii: V(0.042, 0.027, 0.032))
        for k in 0..<10 {
            let f = Float(k) * 2 * .pi / 10
            mesh.ball(
                .prop1, ink(k % 2 == 0 ? 1 : 4), at: V(0.13 * cos(f), 0.015, 0.10 * sin(f)),
                radii: V(0.045, 0.025, 0.035), rot: ry(f), rings: 6, sides: 9)
        }
        mesh.ball(.prop2, ink(2, gloss: 0.7), radii: V(0.46, 0.012, 0.21))
        for k in 0..<7 {
            let x = Float(k) * 0.10 - 0.30
            mesh.rod(.prop2, ink(5), from: V(x, 0.013, -0.12), to: V(x + 0.08, 0.013, 0.10), radius: 0.002, sides: 5)
        }

    

        BirdProps.emperorEgg(&mesh, .prop3)

    }

    private func finishIndividuality(_ sk: inout Skeleton, _ m: LiveMotion) {
        defer { finishTouchAndRest(&sk, m) }
        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        guard a.name == "pebble" || a.name == "iceSlide" else { return }
        let work = a.during(0.04, 0.94, soft: 0.10)
        if a.name == "pebble" {
            let dip = a.during(0.13, 0.36), place = a.during(0.56, 0.78)
            individualityLook(&sk, pitch: -0.72 * dip - 0.50 * place, w: w)
            let mouth = sk.point(.head, Self.bite)
            let held = a.ramp(0.27, 0.34) * (1 - a.ramp(0.68, 0.73))
            let nest = V(0.46, 0.015, side * 0.04)
            let rock = mix3(V(0.28, 0.028, side * 0.07), mouth, held)
            let down = a.ramp(0.69, 0.74)
            sk.put(.prop0, at: mix3(rock, nest + V(0, 0.025, 0), down), rot: rz(held * 0.8), scale: work * w)
            sk.put(.prop1, at: nest, scale: work * w)
            sk.swivel(near ? .wingL : .wingR, rx(-side * 0.16 * work * w))
            // Lean after the pebble and right itself with an answering flipper.
            sk.move(
                [.trunk, .neck, .head, .wingL, .wingR, .earL, .earR],
                by: V(0.035 * (dip + place), -0.025 * (dip + place), 0) * w)
        } else {
            let slide = a.during(0.19, 0.74, soft: 0.10)
            let drift = 0.22 * sin(.pi * a.ramp(0.20, 0.82))
            sk.swivel(.wingL, rx(0.55 * slide * w))
            sk.swivel(.wingR, rx(-0.55 * slide * w))
            let centre = sk.origin(.trunk), lowered = V(drift, 0.190, 0)
            sk.moveAll(by: (lowered - centre) * slide * w, turn: rz(-1.25 * slide * w), about: centre)
            for (bone, phase) in [(Bone.footL, Float(0)), (.footR, Float.pi)] {
                let thigh: Bone = bone == .footL ? .thighL : .thighR
                let calf: Bone = bone == .footL ? .calfL : .calfR
                let footTurn = sk.turn(bone) * rz(0.30 * sin(a.t * 11 + phase) * slide * w)
                let floor = 0.018 * abs(footTurn.columns.1.y) + 0.048 * abs(footTurn.columns.2.y)
                    + 0.032 * max(0, footTurn.columns.0.y) + 0.111 * max(0, -footTurn.columns.0.y)
                var goal = sk.origin(bone) + V(0, 0.055 * slide * w, 0)
                goal.y = max(goal.y, floor + 0.002)
                let got = sk.limb(thigh, calf, from: sk.origin(thigh), to: goal, pole: V(-1, 0, 0))
                sk.put(bone, at: got.end, rot: footTurn)
            }
            individualityLook(&sk, pitch: 0.80 * slide, w: w)
            sk.put(.prop2, at: V(0.05, 0.012, 0), scale: work * w)
        }

    }
}

// MARK: - Touch responses and quiet moments
extension PenguinCast {
    private func finishTouchAndRest(_ sk: inout Skeleton, _ m: LiveMotion) {
        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        let work = a.during(0.05, 0.94, soft: 0.10)
        switch a.name {
        case "guardEgg":
            let guardUp = a.ramp(0.10, 0.29) * (1 - a.ramp(0.72, 0.90))
            let feet = [sk.origin(.footL), sk.origin(.footR)]
            // Shift weight over the shuffling feet before solving them.
            // Reaching forward from an upright hip made both short legs
            // run out of reach, leaving the bird and egg above the floor.
            sk.moveAll(by: V(0.075, -0.008, 0) * guardUp * w)
            let egg = V(0.17, 0.073 + 0.011 * guardUp * w, side * 0.065)
            sk.put(.prop3, at: egg, rot: rz(0.05 * sin(a.t * 4) * guardUp), scale: work * w)
            individualityLook(&sk, pitch: -0.36 * guardUp, yaw: side * 0.15 * a.during(0.43, 0.69), w: w)
            for (front, z) in [(true, Float(1)), (false, Float(-1))] {
                let wing: Bone = front ? .wingL : .wingR
                let folded = simd_length(sk.basis(wing).columns.0)
                let out = guardUp * w
                let scale = mixf(folded, 0.95, out)
                let turn = rz(0.52 * out) * sk.turn(wing) * rx(-z * 0.26 * out)
                sk.put(wing, at: sk.origin(wing) + V(0.025, 0, z * 0.05) * out, rot: turn, scale: scale)
                let thigh: Bone = front ? .thighL : .thighR, calf: Bone = front ? .calfL : .calfR
                let foot: Bone = front ? .footL : .footR
                let goal = mix3(feet[front ? 0 : 1], V(0.085, 0.020, z * 0.05), guardUp * w)
                let got = sk.limb(thigh, calf, from: sk.origin(thigh), to: goal, pole: V(-1, 0, 0))
                sk.put(foot, at: got.end, rot: sk.turn(foot))
            }
        case "warmFeet":
            let tuck = a.during(0.19, 0.84, soft: 0.14)
            let thigh: Bone = near ? .thighL : .thighR, calf: Bone = near ? .calfL : .calfR
            let foot: Bone = near ? .footL : .footR
            let hip = sk.origin(thigh)
            let goal = mix3(sk.origin(foot), hip + V(0.025, -0.045, side * 0.01), tuck * w)
            let got = sk.limb(thigh, calf, from: hip, to: goal, pole: V(-1, 0.1, 0))
            sk.put(foot, at: got.end, rot: rz(-0.7 * tuck * w) * sk.turn(foot))
            individualityLook(&sk, pitch: -0.57 * tuck, yaw: -side * 0.92 * tuck, w: w)
            sk.move([.head, .earL, .earR, .nose], by: V(-0.015, -0.045, side * 0.025) * tuck * w)
            sk.lay(.neck, from: sk.origin(.neck), to: sk.origin(.head), stretched: true)
            sk.swivel(near ? .wingL : .wingR, rx(-side * 0.12 * tuck * w))
        default: break
        }

    }
    private func directTouchAndRest(_ m: inout LiveMotion) {

        guard let a = Take(m) else { return }
        if a.name == "guardEgg" { m.load += CGFloat(0.14 * a.during(0.10, 0.88) * a.w) }
        if a.name == "warmFeet" { m.gaze -= CGFloat(0.12 * a.during(0.16, 0.87) * a.w) }

    }
}

// MARK: - Ice construction and flipper greetings
extension PenguinCast {
    private func buildIcePlay(_ mesh: inout Skin, page: Int) {
        let ice = Self.individualityColors.paint(2, on: page, gloss: 0.65)
        let snow = Self.individualityColors.paint(5, on: page)
        for (i, bone) in [Bone.prop4, .prop5, .prop6].enumerated() {
            let size = Float(1) - Float(i) * 0.13
            mesh.box(bone, ice, at: V(0, 0.035, 0), size: V(0.105, 0.07, 0.09) * size, rot: ry(Float(i) * 0.12))
            mesh.ball(bone, snow, at: V(0, 0.068 * size, 0), radii: V(0.05, 0.009, 0.043) * size, rings: 6, sides: 12)
            mesh.rod(bone, snow, from: V(-0.036, 0.018, 0.048) * size,
                     to: V(0.028, 0.052, 0.048) * size, radius: 0.002, sides: 5)
        }
        mesh.ball(.prop7, ice, radii: V(0.052, 0.014, 0.038), rings: 7, sides: 14)
        mesh.rod(.prop7, snow, from: V(-0.035, 0.009, -0.018), to: V(0.031, 0.009, 0.018), radius: 0.002, sides: 5)
        for bone in [Bone.prop8, .prop9, .prop10] {
            mesh.ball(bone, snow, radii: V(0.012, 0.018, 0.009), rings: 5, sides: 8)
        }
    }

    private func finishIcePlay(_ sk: inout Skeleton, _ m: LiveMotion) {
        guard let a = Take(m) else { return }
        let w = a.w, work = a.during(0.06, 0.94, soft: 0.12)
        switch a.name {
        case "flipperClap":
            let greeting = a.during(0.13, 0.83, soft: 0.13)
            let beat = a.beat(0.56, from: 0.65), touch = pow(max(0, sin(beat.part * .pi)), 4) * greeting
            for (wing, side) in [(Bone.wingL, Float(1)), (.wingR, Float(-1))] {
                let size = simd_length(sk.basis(wing).columns.0)
                let open = simd_normalize(V(0.12, -0.26, side * 0.94))
                let together = simd_normalize(V(0.92, -0.10, -side * 0.36))
                let direction = simd_normalize(mix3(open, together, touch))
                let wanted = Skeleton.swing(from: V(-1, 0, 0), to: direction)
                let turn = Rotation(simd_slerp(simd_quatf(sk.turn(wing)), simd_quatf(wanted), greeting * w))
                sk.put(wing, at: sk.origin(wing) + V(0.025, 0.02, side * 0.06) * greeting * w,
                       rot: turn, scale: mixf(size, 0.90, greeting * w))
            }
            individualityLook(&sk, pitch: -0.12 * touch, yaw: 0.10 * sin(a.t * 3) * greeting, w: w)
            let breast = sk.point(.trunk, V(0.16, 0.25, 0))
            for (i, bone) in [Bone.prop8, .prop9, .prop10].enumerated() {
                let age = (a.t * 1.8 + Float(i) / 3).truncatingRemainder(dividingBy: 1)
                sk.put(bone, at: breast + V(age * 0.06, age * 0.07, (Float(i) - 1) * 0.06 * age),
                       scale: sin(.pi * age) * greeting * w)
            }
        case "snowStack":
            let near = sk.toViewer.z >= 0, side: Float = near ? 1 : -1
            let nest = V(0.39, 0.012, side * 0.05)
            let beat = a.beat(1.55, from: 0.6)
            let bow = pow(sin(.pi * sat(beat.part)), 2) * a.during(0.10, 0.85)
            individualityLook(&sk, pitch: -0.62 * bow, yaw: -side * 0.08 * bow, w: w)
            let mouth = sk.point(.head, Self.bite)
            for (i, bone) in [Bone.prop4, .prop5, .prop6].enumerated() {
                let f = Float(i), take = a.rise(0.75 + f * 1.55, 1.05 + f * 1.55)
                let put = a.rise(1.5 + f * 1.55, 1.85 + f * 1.55)
                let ground = V(0.28 + f * 0.10, 0.012, side * 0.16)
                let held = mix3(ground, mouth + V(0.015, -0.035, 0), take)
                sk.put(bone, at: mix3(held, nest + V(0, f * 0.065, 0), put),
                       rot: ry(0.12 * f) * rz(0.05 * sin(a.t * 4) * (take - put)), scale: work * w)
            }
        case "iceBalance":
            let balance = a.during(0.18, 0.79, soft: 0.14), wobble = sin(a.t * 5.4)
            individualityLook(&sk, pitch: 0.19 * balance + 0.045 * wobble * balance, yaw: 0.07 * balance * sin(a.t * 3), w: w)
            let mouth = sk.point(.head, Self.bite)
            let slip = a.ramp(0.72, 0.88)
            let at = mouth + V(0.02 + 0.16 * slip, 0.02 + 0.06 * sin(.pi * slip) - 0.20 * slip, 0)
            sk.put(.prop7, at: at, rot: rz(0.18 * wobble * balance + slip * 2.4), scale: work * w)
            sk.swivel(.wingL, rx(0.24 * balance * w)); sk.swivel(.wingR, rx(-0.24 * balance * w))
        default: break
        }
    }
}
