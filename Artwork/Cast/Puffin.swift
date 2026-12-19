import CoreGraphics
import Foundation
import LoopCore
import simd

/// The puffin: what it has besides the rig it shares, and how each of its
/// turns (LoopCore/Antics/Puffin.swift) looks. See Cast.swift.
struct PuffinCast: CastMember {
    func direct(_ m: inout LiveMotion) { directTouchAndRest(&m); directCoastPlay(&m) }
    func build(_ mesh: inout Skin, paint: Int) {
        // Tripo's puffin brings its own body (BirdFigure); the props are ours.
        if !BirdFigure.active(.puffin) { buildAnatomy(&mesh, page: paint + 1) }
        buildIndividuality(&mesh, page: paint)
        buildCoastPlay(&mesh, page: paint)
        buildRepertoire(&mesh, page: paint + 1)
    }
    func finish(_ sk: inout Skeleton, _ m: LiveMotion) {
        defer { BirdFigure.finish(&sk, m, actor: .puffin) }
        defer { BirdMantle.settleWings(&sk,actor:.puffin) }
        finishIndividuality(&sk, m)
        finishCoastPlay(&sk, m)
        let face = finishRepertoire(&sk, m)
        finishAnatomy(&sk, m)
        if let face { dressRepertoire(&sk, m, face) }
    }
}

// MARK: - A sculpted bill, facial feathers and webbed feet
extension PuffinCast {
    private static func eye(_ side: Float) -> V { RaptorPortrait.puffinEye(side) }

    private func buildAnatomy(_ mesh: inout Skin, page: Int) {
        mesh.remove([.trunk, .head, .neck, .footL, .footR])
        Plumage.body(&mesh, center: V(0.040, 0.13, 0), radii: V(0.25, 0.225, 0.150),
                     hip: UV(0.456, 0.697), height: 0.688, aspect: 1.06, sourceV: 0.15...0.79, lean: 0.10)
        BirdSilhouette.shape(&mesh, actor: .puffin)
        for k in -2...2 {
            let z = Float(k) * 0.020
            Plumage.vane(&mesh, .trunk, Paint(0, 0.16, 0.72),
                         from: V(-0.14, 0.045, z), to: V(-0.326 + 0.010 * Float(abs(k)), -0.065, z * 1.25),
                         width: 0.045, normal: V(0, 0.8, z >= 0 ? 0.6 : -0.6), arch: 0.004)
        }
        Plumage.collar(&mesh, page: page + 1, length: 0.1455)
        buildPortraitHead(&mesh, portrait: page + 4, flat: page)
        Plumage.webbedFeet(&mesh, page: page, orange: true)
        Plumage.chest(&mesh, center: UV(0.69, 0.76), scale: UV(1.65, 1.34), sourceV: 0.18...0.79)
        BirdMantle.dress(&mesh,actor:.puffin,center:V(0.040,0.13,0),radii:V(0.25,0.225,0.150))
        BirdMantle.foldedWings(&mesh,actor:.puffin)
        Plumage.contour(&mesh, bones: [.trunk], density: 2600, length: 0.026,
                        width: 0.010, lift: 0.0019, salt: 83)
        Plumage.contour(&mesh, bones: [.head], density: 4400, length: 0.010,
                        width: 0.004, lift: 0.0008, salt: 89) { p, n in
            p.x < 0.046 && n.y > -0.4 && p.y > 0.004
        }
        let skin: Set<Bone> = [.trunk, .head, .wingL, .wingR, .thighL, .thighR, .calfL, .calfR]
        Plumage.seal(&mesh, bones: skin, source: 0, filled: page + 2)
        Plumage.seal(&mesh, bones: skin, source: 1, filled: page + 3)
    }

    private func buildPortraitHead(_ mesh: inout Skin, portrait: Int, flat: Int) {
        RaptorPortrait.sculpt(&mesh, .puffin, page: portrait)
        for side: Float in [-1, 1] {
            RaptorPortrait.eyeCap(&mesh, bone: side > 0 ? .tipL : .tipR, page: portrait + 1, radius: 0.0098)
            RaptorPortrait.puffinLid(&mesh, bone: side > 0 ? .earL : .earR, page: portrait + 2)
        }
        // Separate keratin sheaths meet at the gape, so a fish is held
        // between an articulated lower mandible and the sculpted upper bill.
        let sections: [(x: Float, gape: Float, upper: Float, lower: Float, wide: Float)] = [
            (0.058, 0.013, 0.068, 0.018, 0.037), (0.078, 0.006, 0.080, 0.023, 0.041),
            (0.100, -0.003, 0.072, 0.026, 0.037), (0.123, -0.013, 0.057, 0.022, 0.029),
            (0.152, -0.025, 0.033, 0.014, 0.018), (0.188, -0.035, 0.0008, 0.0008, 0.0008),
        ]
        for lower in [false, true] {
            let bone: Bone = lower ? .nose : .head
            let origin = lower ? RaptorPortrait.puffinJaw : .zero
            var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
            let sides = 24
            for (j, ring) in sections.enumerated() {
                let before = sections[max(0, j - 1)], after = sections[min(sections.count - 1, j + 1)]
                for k in 0...sides {
                    let a = Float(k) / Float(sides) * .pi + (lower ? Float.pi : 0)
                    let c = cos(a), s = sin(a), tall = lower ? ring.lower : ring.upper
                    let p = V(ring.x, ring.gape + s * tall, c * ring.wide)
                    let ha = lower ? before.lower : before.upper, hb = lower ? after.lower : after.upper
                    let slope = (before.gape + s * ha - after.gape - s * hb) / max(0.0001, after.x - before.x)
                    let n = simd_normalize(V(slope, s, c * tall / ring.wide))
                    let uv = UV(0.61 + (p.x - 0.058) * 2.60, 0.56 - p.y * 3.30)
                    points.append((p - origin, n, uv))
                }
            }
            for j in 0..<(sections.count - 1) {
                for k in 0..<sides {
                    let a = UInt32(j * (sides + 1) + k), n = UInt32(sides + 1)
                    triangles += [a, a + 1, a + n, a + 1, a + n + 1, a + n]
                }
            }
            let first = mesh.vertices.count
            mesh.add(bone, Paint(portrait + 3, 0.5, 0.5).finished(.photograph), points: points, triangles: triangles)
            // The narrow frontal keel has its own measured color field.
            // Repeating the side profile around it made orange contour rings.
            for i in points.indices {
                let p = points[i].p + origin
                let front = UV(0.503 - p.z * 1.15, 0.309 + (0.074 - p.y) * 3.50)
                let uv = mesh[portrait + 4].tex(front)
                mesh.vertices[first + i].uv.z = uv.x
                mesh.vertices[first + i].uv.w = uv.y
            }
        }
        let mouth = Plumage.colors.paint(7, on: flat)
        mesh.ball(.nose, mouth, at: V(0.030, -0.002, 0), radii: V(0.038, 0.002, 0.020), rings: 6, sides: 12)
        for side: Float in [-1, 1] {
            mesh.ball(.head, Paint(portrait + 3, 0.635, 0.54).finished(.photograph),
                      at: V(0.061, 0.006, side * 0.035), radii: V(0.009, 0.011, 0.0035), rings: 10, sides: 16)
        }
    }

    private func finishAnatomy(_ sk: inout Skeleton, _ m: LiveMotion) {
        let blink = Plumage.blink(Float(m.seconds) + 1.2, tired: Float(m.tired))
        for side: Float in [-1, 1] {
            let eye = Self.eye(side), out = RaptorPortrait.puffinOut(side), frame = RaptorPortrait.puffinFrame(side)
            let gaze = frame.columns.0 * (0.0012 * tanh(Float(m.headLead)))
                + frame.columns.1 * (0.0010 * tanh(Float(m.gaze)))
            sk.attach(side > 0 ? .tipL : .tipR, to: .head, at: eye + out * 0.0004 + gaze, rot: frame)
            let lid: Bone = side > 0 ? .earL : .earR
            if blink < 0.006 { sk.hide(lid) }
            else {
                sk.attach(lid, to: .head, at: eye - out * 0.010,
                          rot: frame * rx(-(1 - blink) * 1.95))
            }
        }
        var open: Float = 0
        if let a = Take(m) {
            switch a.name {
            case "fishOffer", "sandEels":
                open = (0.10 + 0.035 * sin(a.t * 7)) * a.during(0.18, 0.88) * a.w
            case "burrow", "beakDrum", "billClean":
                open = 0.055 * a.during(0.20, 0.82) * a.w
            default: break
            }
        }
        sk.attach(.nose, to: .head, at: RaptorPortrait.puffinJaw, rot: rz(-open))
    }
}

// MARK: - Personal prop work
extension PuffinCast {
    private static let individualityColors = Swatches([
        0xE6C992, 0x426B73, 0x70AEB3, 0x628A41, 0xAC753E, 0xF3EFE0, 0x4D392C, 0xCF7861,
    ])
    func pages() -> [CGImage] {
        [Self.individualityColors.page(), Plumage.colors.page(), Plumage.collarPage(penguin: false),
         Plumage.solidPhoto(.puffin, 11), Plumage.solidPhoto(.puffin, 12)].compactMap { $0 } + RaptorPortrait.pages(.puffin) + BirdProps.pages() + BirdMantle.pages(.puffin)
    }

    /// Keep the face details together, including the lids and whiskers already fitted.
    private func individualityLook(_ sk: inout Skeleton, pitch: Float, yaw: Float = 0, w: Float) {
        sk.move([.head, .earL, .earR, .nose], turn: ry(yaw * w) * rz(pitch * w), about: sk.origin(.head))
    }
    private func buildIndividuality(_ mesh: inout Skin, page: Int) {
        func ink(_ n: Int, gloss: Float = 0) -> Paint { Self.individualityColors.paint(n, on: page, gloss: gloss) }

        for (i, bone) in [Bone.prop0, .prop1, .prop2].enumerated() {
            BirdProps.sandEel(&mesh, bone, bend: Float(i - 1) * 0.005)
        }
        for bone in [Bone.prop3, .prop4, .prop5] {
            for k in 0..<4 {
                mesh.rod(
                    bone, ink(k % 2 == 0 ? 0 : 3), from: V(-0.08, 0, Float(k) * 0.008),
                    to: V(0.09, 0.018 * sin(Float(k)), Float(k) * 0.008), radius: 0.0025, end: 0.0008, sides: 5)
            }
        }
        for k in 0..<11 {
            let f = Float(k) * 2 * .pi / 11
            mesh.rod(
                .prop6, ink(4), from: V(0.12 * cos(f), 0, 0.08 * sin(f)),
                to: V(0.12 * cos(f + 0.7), 0.025, 0.08 * sin(f + 0.7)), radius: 0.009, sides: 6)
        }

    

        mesh.ball(.prop7, ink(1), radii: V(0.10, 0.055, 0.075), rings: 10, sides: 14)
        mesh.ball(.prop7, ink(2), at: V(0.02, 0.045, 0.015), radii: V(0.044, 0.011, 0.030), rings: 7, sides: 10)
        mesh.ball(.prop8, ink(5), radii: V(0.042, 0.003, 0.012), rings: 6, sides: 10)
        mesh.rod(.prop8, ink(0), from: V(-0.04, 0.003, 0), to: V(0.04, 0.003, 0), radius: 0.001)

    }

    private func finishIndividuality(_ sk: inout Skeleton, _ m: LiveMotion) {
        defer { finishTouchAndRest(&sk, m) }
        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        guard a.name == "sandEels" || a.name == "burrow" else { return }
        let work = a.during(0.04, 0.94, soft: 0.08)
        let gather = a.name == "sandEels"
        let beat = a.beat(1.30, from: 0.6)
        let pick = sin(.pi * sat(beat.part / 0.60)) * a.during(0.12, 0.77)
        individualityLook(&sk, pitch: -0.67 * pick, yaw: 0.10 * sin(a.t * 2) * work, w: w)
        let mouth = sk.point(.head, V(0.18, -0.025, 0))
        sk.swivel(near ? .wingL : .wingR, rx(-side * 0.20 * pick * w))
        if gather {
            for (i, bone) in [Bone.prop0, .prop1, .prop2].enumerated() {
                let f = Float(i), taken = a.ramp(0.23 + f * 0.19, 0.27 + f * 0.19)
                let ground = V(0.36 + 0.03 * f, 0.017, side * (0.05 + f * 0.035))
                sk.put(
                    bone, at: mix3(ground, mouth + V(0, -0.008 * f, side * 0.018 * (f - 1)), taken),
                    rot: rz(-1.1 * taken + 0.15 * sin(a.t * 8 + f) * taken), scale: work * w)
            }
            individualityLook(&sk, pitch: 0.10 * a.during(0.77, 0.9), w: w)
        } else {
            let nest = V(0.42, 0.018, -side * 0.04)
            sk.put(.prop6, at: nest, scale: work * w)
            for (i, bone) in [Bone.prop3, .prop4, .prop5].enumerated() {
                let f = Float(i), take = a.ramp(0.16 + f * 0.21, 0.20 + f * 0.21),
                    drop = a.ramp(0.27 + f * 0.21, 0.31 + f * 0.21)
                let ground = V(0.27 + 0.05 * f, 0.015, side * 0.12)
                let held = mix3(ground, mouth + V(0, 0, side * 0.02), take)
                sk.put(
                    bone, at: mix3(held, nest + V(0, 0.015 + 0.006 * f, 0), drop),
                    rot: ry(f * 0.7 + drop * 0.6), scale: work * w)
            }
        }

    }
}

// MARK: - Touch responses and quiet moments
extension PuffinCast {
    private func finishTouchAndRest(_ sk: inout Skeleton, _ m: LiveMotion) {
        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        let work = a.during(0.05, 0.94, soft: 0.10)
        switch a.name {
        case "fishOffer":
            let offer = a.ramp(0.19, 0.36) * (1 - a.ramp(0.66, 0.82))
            individualityLook(&sk, pitch: -0.18 * offer, yaw: side * 0.16 * offer, w: w)
            sk.move([.head, .earL, .earR, .nose], by: V(0.045, -0.025, 0) * offer * w)
            sk.lay(.neck, from: sk.origin(.neck), to: sk.origin(.head), stretched: true)
            let bill = sk.point(.head, V(0.18, -0.025, side * 0.015))
            sk.put(
                .prop0, at: bill + V(0.01, -0.02, 0), rot: rz(-1.08 + 0.08 * sin(a.t * 5) * offer),
                scale: work * w)
            for (wing, z) in [(Bone.wingL, Float(1)), (.wingR, Float(-1))] {
                sk.swivel(wing, rx(z * 0.20 * offer * w))
            }
        case "billClean":
            let clean = a.during(0.20, 0.78)
            let stone = V(0.31, 0.055, side * 0.035)
            sk.put(.prop7, at: stone, scale: work * w)
            individualityLook(&sk, pitch: 0.035 * sin(a.t * 8) * clean, yaw: 0.08 * sin(a.t * 5) * clean, w: w)
            sk.move([.head, .earL, .earR, .nose], by: V(0.018 * sin(a.t * 7) * clean * w, 0, 0))
            sk.lay(.neck, from: sk.origin(.neck), to: sk.origin(.head), stretched: true)
            let shed = a.ramp(0.45, 0.73)
            if shed > 0.0001 {
                sk.put(
                    .prop8, at: stone + V(-0.08 * shed, 0.06 * (1 - shed), side * 0.075),
                    rot: ry(0.8 * shed) * rz(0.4 * sin(a.t * 4) * (1 - shed)),
                    scale: work * w * shed)
            }
        default: break
        }

    }
    private func directTouchAndRest(_ m: inout LiveMotion) {

        guard let a = Take(m), a.name == "billClean" else { return }
        let clean = a.during(0.14, 0.83, soft: 0.11) * a.w
        m.touch = max(m.touch, CGFloat(clean))
        m.touchAt = CGPoint(x: cos(m.heading) * 0.31, y: 0.11)

    }
}

// MARK: - A coastal percussion kit, shell and wind streamer
extension PuffinCast {
    private func buildCoastPlay(_ mesh: inout Skin, page: Int) {
        func ink(_ i: Int, gloss: Float = 0) -> Paint { Self.individualityColors.paint(i, on: page, gloss: gloss) }
        mesh.lathe(.prop9, ink(4), rot: rz(-.pi / 2),
                   profile: [(-0.11, 0.04), (-0.09, 0.063), (-0.03, 0.056), (0.08, 0.061), (0.11, 0.039)], sides: 16)
        mesh.lathe(.prop9, ink(6), rot: rz(-.pi / 2),
                   profile: [(-0.112, 0.032), (-0.10, 0.026), (-0.08, 0.0005)], sides: 14)
        for z: Float in [-0.046, 0.046] {
            mesh.rod(.prop9, ink(0), from: V(-0.075, 0.038, z), to: V(0.078, 0.04, z), radius: 0.003, sides: 6)
        }
        mesh.ball(.prop10, ink(7, gloss: 0.35), radii: V(0.073, 0.046, 0.042), rings: 10, sides: 18)
        for i in 0..<28 {
            func spiral(_ u: Float) -> V {
                let r = 0.055 * (1 - u) + 0.006, a = u * 4 * .pi
                return V(r * cos(a), r * 0.69 * sin(a), 0.037 + u * 0.007)
            }
            mesh.rod(.prop10, ink(5), from: spiral(Float(i) / 28), to: spiral(Float(i + 1) / 28),
                     radius: 0.0028, sides: 5)
        }
        mesh.ball(.prop10, ink(6), at: V(0.065, -0.012, 0.02), radii: V(0.009, 0.019, 0.023), rings: 7, sides: 12)
        mesh.ball(.prop11, ink(1), at: V(0, 0.012, 0), radii: V(0.065, 0.018, 0.046), rings: 7, sides: 12)
        mesh.rod(.prop11, ink(4), from: V.zero, to: V(0, 0.36, 0), radius: 0.0055, end: 0.003, sides: 8)
        for (i, bone) in [Bone.prop12, .prop13, .prop14].enumerated() {
            mesh.box(bone, ink(i == 1 ? 2 : 3), at: V(-0.035, 0, 0), size: V(0.07, 0.027 - Float(i) * 0.004, 0.004))
            mesh.rod(bone, ink(0), from: .zero, to: V(-0.07, 0, 0), radius: 0.0018, sides: 5)
        }
        for bone in [Bone.prop15, .prop16, .prop17] {
            mesh.lathe(bone, ink(0), rot: rx(.pi / 2),
                       profile: (0...8).map { i in
                           let a = Float(i) * .pi / 4
                           return (y: 0.002 * sin(a), r: 0.026 + 0.002 * cos(a))
                       }, sides: 16)
        }
    }

    private func directCoastPlay(_ m: inout LiveMotion) {
        guard let a = Take(m) else { return }
        if a.name == "beakDrum" || a.name == "seaShell" {
            let active = a.during(0.12, 0.85, soft: 0.12) * a.w
            m.touch = max(m.touch, CGFloat(active))
            m.touchAt = CGPoint(x: cos(m.heading) * 0.35, y: a.name == "beakDrum" ? 0.18 : 0.09)
        }
    }

    private func finishCoastPlay(_ sk: inout Skeleton, _ m: LiveMotion) {
        guard let a = Take(m) else { return }
        let w = a.w, work = a.during(0.05, 0.95, soft: 0.10)
        let side: Float = sk.toViewer.z >= 0 ? 1 : -1
        switch a.name {
        case "beakDrum":
            let beat = a.beat(0.42, from: 0.8), active = a.during(0.18, 0.81)
            let tap = pow(sin(.pi * beat.part), 6) * active
            let stump = V(0.35, 0.073, side * 0.035)
            sk.put(.prop9, at: stump, rot: ry(0.08), scale: work * w)
            individualityLook(&sk, pitch: -0.12 * tap, yaw: side * 0.04 * active, w: w)
            sk.swivel(side > 0 ? .wingL : .wingR, rx(-side * 0.18 * tap * w))
            for (i, bone) in [Bone.prop15, .prop16, .prop17].enumerated() {
                let age = (a.t * 2.4 + Float(i) / 3).truncatingRemainder(dividingBy: 1)
                sk.put(bone, at: stump + sk.toScreenRight * (0.04 + 0.08 * age) + V(0, 0.12 + 0.07 * age, 0),
                       rot: sk.facingViewer, scale: sin(.pi * age) * active * w)
            }
        case "seaShell":
            let roll = a.during(0.22, 0.75) * sin(a.t * 5.3)
            sk.put(.prop10, at: V(0.35 + 0.035 * roll, 0.055, side * 0.05),
                   rot: rz(-0.24 * roll) * ry(0.55 * a.ramp(0.3, 0.7)), scale: work * w)
            individualityLook(&sk, pitch: -0.07 * abs(roll), yaw: 0.12 * roll, w: w)
        case "windTest":
            let gust = a.during(0.15, 0.85), wave = sin(a.t * 7.4)
            var root = sk.origin(.trunk) + sk.toScreenRight * 0.36
            root.y = 0.015
            sk.put(.prop11, at: root, scale: work * w)
            var at = root + V(0, 0.34, 0)
            for (i, bone) in [Bone.prop12, .prop13, .prop14].enumerated() {
                let angle = 0.11 * gust + 0.22 * gust * sin(a.t * 7.4 - Float(i) * 0.9)
                let frame = sk.facingViewer * rz(angle)
                sk.put(bone, at: at, rot: frame, scale: work * w)
                at += frame * V(-0.07, 0, 0) * (work * w)
            }
            individualityLook(&sk, pitch: 0.07 * gust, yaw: 0.16 * gust * wave, w: w)
            sk.swivel(.wingL, rx(0.20 * gust * w)); sk.swivel(.wingR, rx(-0.20 * gust * w))
        default: break
        }
    }
}

// MARK: - Turns of the body: flights, stamping, a gape, a nap
// From the cast sandbox's puffin, on the sculpted head above: the lower
// mandible (`.nose`) and the lids (`.earL`, `.earR`) are driven again after
// `finishAnatomy`, and only while one of these turns has the body.
extension PuffinCast {
    private enum Spare {
        /// Loose feathers: one in `preen`, both in `crash`.
        static let feathers: [Bone] = [.prop18, .prop19]
        /// Two lighter copies of each wing, shown only while they beat too fast to see.
        static let blur: [(near: Bone, far: Bone)] = [(.prop20, .prop22), (.prop21, .prop23)]
        static let turns: Set<String> = ["crash", "billing", "preen", "nap", "stamp", "gape", "whirr", "startle", "stare"]
        /// The tip of the closed bill, in the head's axes.
        static let billTip = V(0.180, -0.030, 0)
    }

    /// What the face is doing during one of these turns.
    private struct RepertoireFace {
        /// The lower mandible open, in radians at its hinge.
        var jaw: Float = 0
        /// The lids down, from 0 to 1.
        var lids: Float = 0
        /// The size the head has been given, which what hangs on it takes too.
        var size: Float = 1
    }

    /// The body as the rig made it, before a turn moved it.
    private struct Rest {
        let trunk: Rotation
        init(_ sk: Skeleton) { trunk = sk.turn(.trunk) }
    }

    private func buildRepertoire(_ mesh: inout Skin, page: Int) {
        // A loose breast feather: a white vane on a pale quill, grey at the tip.
        let white = Plumage.colors.paint(2, on: page), grey = Plumage.colors.paint(3, on: page)
        for bone in Spare.feathers {
            mesh.rod(bone, grey, from: V(-0.066, 0, 0), to: V(-0.040, 0.001, 0), radius: 0.0018, end: 0.0012, sides: 5)
            mesh.ball(bone, white, at: V(0.000, 0.001, 0), radii: V(0.052, 0.016, 0.0026), rings: 6, sides: 12)
            mesh.ball(bone, grey, at: V(0.042, 0.002, 0), radii: V(0.024, 0.011, 0.0022), rings: 5, sides: 10)
        }
        // The wings as the rig lofts them, coarser and lighter, for a fast beat.
        for (index, pair) in Spare.blur.enumerated() {
            ghost(&mesh, of: .wingL, on: pair.near, light: index == 0 ? 0.92 : 0.84)
            ghost(&mesh, of: .wingR, on: pair.far, light: index == 0 ? 0.92 : 0.84)
        }
    }

    /// A coarser copy of one of the rig's wings on a spare bone.
    private func ghost(_ mesh: inout Skin, of wing: Bone, on bone: Bone, light: Float) {
        // As the rig lofts a wing: so many rings of so many points.
        let rows = 61, sides = 18
        let id = Float(wing.rawValue), count = (rows + 1) * sides
        guard let first = mesh.vertices.firstIndex(where: { $0.point.w == id }), first + count <= mesh.vertices.count,
            mesh.vertices[first + count - 1].point.w == id
        else { return }
        let ring = Array(stride(from: 0, to: rows, by: 3)) + [rows], spoke = Array(stride(from: 0, to: sides, by: 2))
        let base = UInt32(mesh.vertices.count), n = UInt32(spoke.count)
        var region = Region()
        for j in ring {
            for i in spoke {
                var v = mesh.vertices[first + j * sides + i]
                v.point.w = Float(bone.rawValue)
                v.normal.w = light
                region.add(V(v.point.x, v.point.y, v.point.z))
                mesh.vertices.append(v)
            }
        }
        for j in 0..<(ring.count - 1) {
            for i in 0..<spoke.count {
                let a = base + UInt32(j) * n + UInt32(i), b = base + UInt32(j) * n + UInt32((i + 1) % spoke.count)
                mesh.indices += [a, b, a + n, b, b + n, a + n]
            }
        }
        mesh.regions[bone.rawValue] = region
    }

    /// Before the head parts are hung on the head: the body, head, wings and
    /// legs of the turn in progress. Returns what the face does, or nil when
    /// none of these turns is running.
    private func finishRepertoire(_ sk: inout Skeleton, _ m: LiveMotion) -> RepertoireFace? {
        guard let take = Take(m), Spare.turns.contains(take.name), take.w > 0.0005 else { return nil }
        var face = RepertoireFace()
        face.lids = Plumage.blink(Float(m.seconds) + 1.2, tired: Float(m.tired))
        let rest = Rest(sk)
        switch take.name {
        case "stamp": stamp(&sk, take, &face)
        case "gape": gape(&sk, take, rest, &face)
        case "whirr": whirr(&sk, take, rest, &face)
        case "startle": startle(&sk, take, rest, &face)
        case "stare": stare(&sk, take, &face)
        case "nap": nap(&sk, take, &face)
        case "billing": billing(&sk, take, &face)
        case "preen": preen(&sk, take, &face)
        case "crash": crash(&sk, take, rest, &face)
        default: break
        }
        tread(&sk, w: take.w)
        return face
    }

    /// After `finishAnatomy`: the mandible, the lids and, when the head has
    /// grown toward the glass, the eyes, as the turn has them.
    private func dressRepertoire(_ sk: inout Skeleton, _ m: LiveMotion, _ face: RepertoireFace) {
        let size = face.size, scale = V(repeating: size)
        let shut = sat(face.lids)
        for side: Float in [-1, 1] {
            let eye = Self.eye(side), out = RaptorPortrait.puffinOut(side), frame = RaptorPortrait.puffinFrame(side)
            if abs(size - 1) > 0.0001 {
                let gaze = frame.columns.0 * (0.0012 * tanh(Float(m.headLead)))
                    + frame.columns.1 * (0.0010 * tanh(Float(m.gaze)))
                sk.attach(side > 0 ? .tipL : .tipR, to: .head, at: (eye + out * 0.0004 + gaze) * size, rot: frame, scale: scale)
            }
            let lid: Bone = side > 0 ? .earL : .earR
            if shut < 0.006 { sk.hide(lid) }
            else { sk.attach(lid, to: .head, at: (eye - out * 0.010) * size, rot: frame * rx(-(1 - shut) * 1.95), scale: scale) }
        }
        sk.attach(.nose, to: .head, at: RaptorPortrait.puffinJaw * size, rot: rz(-face.jaw), scale: scale)
    }

    // MARK: Moving the body

    /// Everything the legs carry.
    private static let upper: [Bone] = [.trunk, .neck, .head, .wingL, .wingR, .thighL, .thighR]

    /// Up fast, down slower: 1 at `up` seconds, 0 again `down` after that.
    private static func pulse(_ t: Float, up: Float, down: Float) -> Float {
        t <= 0 ? 0 : t < up ? ease(t / up) : 1 - ease((t - up) / down)
    }
    /// What a blow does to a body: nothing at first, most a moment later, then dying away.
    private static func jolt(_ since: Float, over: Float = 0.04) -> Float {
        since <= 0 ? 0 : since / over * exp(1 - since / over)
    }
    /// The same for a body that was at rest: it comes on without a corner.
    private static func settle(_ since: Float, over: Float = 0.07) -> Float {
        let j = jolt(since, over: over)
        return j * j
    }

    /// Where the feet stand.
    private struct Feet {
        var near: V, far: V
        var nearTurn: Rotation, farTurn: Rotation
        init(_ sk: Skeleton) {
            near = sk.origin(.footL); far = sk.origin(.footR)
            nearTurn = sk.turn(.footL); farTurn = sk.turn(.footR)
        }
        /// Up onto the toes: the heel rises about the ball of the webbed foot.
        mutating func tiptoe(_ angle: Float) {
            let r = rz(-angle)
            let ball = V(0.092, -0.012, 0)
            near = near + nearTurn * ball - r * nearTurn * ball
            far = far + farTurn * ball - r * farTurn * ball
            nearTurn = r * nearTurn; farTurn = r * farTurn
        }
    }

    /// The legs again, from wherever the hips now are to where the feet stand.
    private func stand(_ sk: inout Skeleton, on feet: Feet) {
        let pole = V(-1, 0.1, 0)
        sk.limb(.thighL, .calfL, from: sk.origin(.thighL), to: feet.near, pole: pole)
        sk.put(.footL, at: feet.near, rot: feet.nearTurn)
        sk.limb(.thighR, .calfR, from: sk.origin(.thighR), to: feet.far, pole: pole)
        sk.put(.footR, at: feet.far, rot: feet.farTurn)
    }

    /// A webbed foot tipped low over the ground is turned back until its
    /// toes lie on the ground and not under it.
    private func tread(_ sk: inout Skeleton, w: Float) {
        let toes = V(0.108, -0.012, 0)
        for foot in [Bone.footL, .footR] {
            let at = sk.origin(foot), turn = sk.turn(foot)
            let now = turn.columns.0.y * toes.x + turn.columns.1.y * toes.y
            let raised = turn.columns.1.y * toes.x - turn.columns.0.y * toes.y
            let floor = -at.y - 0.0015, reach = (now * now + raised * raised).squareRoot()
            guard at.y > 0, now < floor, reach > abs(floor) else { continue }
            let back = atan2(raised, now) - acos(floor / reach)
            sk.put(foot, at: at, rot: turn * rz(back * sat(at.y / 0.012) * w))
        }
    }

    /// Under the chin, in the head's axes. A head raised about its own
    /// origin lifts the chin off the collar and shows the pale skin under
    /// it; raised about here, the throat stays on the collar.
    private static let throat = V(0.012, -0.046, 0)

    /// The head moved and turned in its own axes (x along the bill, y up),
    /// about its origin or, `fromThroat`, about the throat; the neck follows it.
    private func head(
        _ sk: inout Skeleton, shift: V = .zero, turn: Rotation = eye3, scale: Float = 1, fromThroat: Bool = false
    ) {
        let before = sk.turn(.head), rot = before * turn, origin = sk.origin(.head)
        let pivot = fromThroat ? sk.point(.head, Self.throat) : origin
        let at = pivot + rot * before.transpose * (origin - pivot) + shift
        sk.put(.head, at: at, rot: rot, scale: scale)
        sk.lay(.neck, from: sk.origin(.neck), to: at, stretched: true)
    }

    /// The wings out by `amount` and at `phase` of a beat, as the rig holds
    /// them in flight, carried by whatever the turn has done to the trunk.
    /// `blur` brings in the copies that make a fast beat a fan. `beat`
    /// below 1 stills them toward `held`: 1 raised, -1 down.
    private func wings(
        _ sk: inout Skeleton, _ rest: Rest, amount: Float, phase: Float, weight: Float, blur: Float = 0, beat: Float = 1,
        held: Float = 1
    ) {
        let carried = sk.turn(.trunk) * rest.trunk.transpose
        func place(_ bone: Bone, _ sign: Float, _ phase: Float, like rig: Bone, size: Float) {
            let a = amount, stroke = mixf(held, cos(phase), beat)
            let basis = rz(1.3 - a * (0.795 + 0.768 * stroke)) * rx(sign * (0.709 - 0.452 * stroke * a)) * ry(sign * 0.247)
            let at = sk.origin(rig) + carried * V(0, 0, sign * 0.06 * a)
            let now = simd_quatf(sk.turn(rig)), then = simd_quatf(carried * basis)
            let scale = mixf(simd_length(sk.basis(rig).columns.0), 0.06 + 0.94 * a, weight) * size
            sk.put(
                bone, at: mix3(sk.origin(rig), at, weight), rot: Rotation(simd_slerp(now, then, weight)), scale: scale)
        }
        let ghosts = sat(blur) * weight
        if ghosts > 0.001 {
            for (index, pair) in Spare.blur.enumerated() {
                let lag = Float(index + 1) * 2 * Float.pi / 3
                place(pair.near, 1, phase - lag, like: .wingL, size: ghosts)
                place(pair.far, -1, phase - lag, like: .wingR, size: ghosts)
            }
        }
        place(.wingL, 1, phase, like: .wingL, size: 1)
        place(.wingR, -1, phase, like: .wingR, size: 1)
    }

    /// Wings that whirr beat ten times a second.
    private static let whirring: Float = 2 * .pi * 10

    /// +1 when the body's near side is the viewer's, -1 when it faces left.
    private func viewerSide(_ sk: Skeleton) -> Float { max(-1, min(1, sk.toViewer.z * 4)) }

    // MARK: Stamping on the spot

    private func stamp(_ sk: inout Skeleton, _ take: Take, _ face: inout RepertoireFace) {
        let w = take.w, length = take.length
        let tall = w * take.rise(0, 0.4) * (1 - take.rise(length - 0.5, length - 0.15))
        let every: Float = 0.38 - 0.06 * take.seed, first: Float = 0.42
        let steps = max(2, Int((length - first - 0.55) / every))
        // Each step: the foot comes up high, hangs, and is brought down hard.
        let down: Float = 0.8
        var up = (near: Float(0), far: Float(0))
        var blow: Float = 0, flick: Float = 0
        let x = (take.t - first) / every
        if x >= 0 {
            let i = Int(x), p = x - floor(x)
            if i < steps {
                let h = ease(p / 0.4) * (1 - ease((p - 0.55) / (down - 0.55)))
                if i % 2 == 0 { up.near = h } else { up.far = h }
            }
        }
        for landed in 0..<steps {
            let since = take.t - first - (Float(landed) + down) * every
            guard since > -0.03 else { break }
            blow += Self.settle(since + 0.03, over: 0.1)
            if landed % 3 == 2 || landed == steps - 1 {
                flick = max(flick, Self.pulse(since - 0.05, up: 0.09, down: 0.3))
            }
        }
        var feet = Feet(sk)
        let hip = sk.origin(.trunk)
        let sway = 0.1 * (up.far - up.near)
        sk.move(
            Self.upper, by: V(0, 0.003 * tall + 0.003 * (up.near + up.far) * w - 0.012 * blow * w, 0),
            turn: rz(0.2 * tall) * rx(sway * w), about: hip)
        head(&sk, turn: rz(-0.1 * tall - 0.09 * blow * w + 0.62 * flick * w), fromThroat: true)
        feet.near += V(0.014, 0.115, 0) * (up.near * w)
        feet.nearTurn = rz(-0.6 * up.near * w) * feet.nearTurn
        feet.far += V(0.014, 0.115, 0) * (up.far * w)
        feet.farTurn = rz(-0.6 * up.far * w) * feet.farTurn
        stand(&sk, on: feet)
        face.jaw = 0.1 * flick * w
    }

    // MARK: The gape

    private func gape(_ sk: inout Skeleton, _ take: Take, _ rest: Rest, _ face: inout RepertoireFace) {
        let w = take.w, length = take.length
        let low = w * take.span(0.1, length - 0.5, soft: 0.3)
        let shut = length - 0.95
        // Open slowly, shut with a snap that carries a little past.
        let open = w * take.rise(0.3, 0.62) * (1 - take.rise(shut, shut + 0.11))
        let shaking = take.span(0.7, shut, soft: 0.25)
        let shake = w * shaking * sin((take.t - 0.7) * 2 * .pi * (3.6 + take.seed))
        let flick = w * Self.pulse(take.t - shut - 0.22, up: 0.09, down: 0.32)
        let feet = Feet(sk)
        let hip = sk.origin(.trunk)
        sk.move(Self.upper, by: V(0.03, -0.035, 0) * low, turn: rz(-0.34 * low), about: hip)
        let side = viewerSide(sk)
        head(
            &sk, shift: V(0.035, 0.005, 0) * low + V(0, 0, 0.012 * side) * shake,
            turn: rz(0.42 * low + 0.3 * open + 0.6 * flick) * ry(-0.62 * side * shake) * rx(0.34 * shake), fromThroat: true)
        stand(&sk, on: feet)
        wings(&sk, rest, amount: 0.2 * low + 0.05 * abs(shake), phase: .pi, weight: w)
        face.jaw = Self.wide * open + 0.08 * flick
        face.lids = mixf(face.lids, 0, w * shaking)
    }

    /// As far as the sculpted mandible opens.
    private static let wide: Float = 0.62

    // MARK: Whirring the wings

    private func whirr(_ sk: inout Skeleton, _ take: Take, _ rest: Rest, _ face: inout RepertoireFace) {
        let w = take.w, length = take.length
        let dip = take.span(0.02, 0.3, soft: 0.14)
        let out = take.rise(0.26, 0.56) * (1 - take.rise(length - 1.15, length - 0.68))
        let toes = w * take.rise(0.3, 0.58) * (1 - take.rise(length - 1.05, length - 0.72))
        let landed = take.t - (length - 0.74)
        let phase = Self.whirring * take.t
        // A shake from the shoulders to the tail once the wings are away.
        let shake = w * take.span(length - 0.62, length - 0.1, soft: 0.16) * sin((take.t - length + 0.62) * 2 * .pi * 6.5)
        var feet = Feet(sk)
        let hip = sk.origin(.trunk)
        feet.tiptoe(0.52 * toes)
        let lift = 0.085 * sin(0.52 * toes) + 0.003 * toes
        sk.move(
            Self.upper,
            by: V(0.01 * toes, lift - 0.03 * dip * w + 0.005 * sin(phase) * out * w - 0.012 * Self.settle(landed, over: 0.1) * w, 0),
            turn: rz(0.24 * toes - 0.08 * dip * w) * rx(0.13 * shake), about: hip)
        head(&sk, turn: rz(-0.16 * toes + 0.1 * dip * w) * rx(-0.2 * shake))
        stand(&sk, on: feet)
        wings(&sk, rest, amount: out, phase: phase, weight: w, blur: out * 1.4)
        face.lids = mixf(face.lids, 0.35, w * out)
    }

    // MARK: Startled

    private func startle(_ sk: inout Skeleton, _ take: Take, _ rest: Rest, _ face: inout RepertoireFace) {
        let w = take.w, length = take.length
        // Off the ground before it knows why.
        let off: Float = 0.07, speed: Float = 2.15, gravity: Float = 13.4
        let air = take.t - off, flight = 2 * speed / gravity
        let height = air > 0 && air < flight ? speed * air - 0.5 * gravity * air * air : 0
        let flinch = take.span(-0.1, off + 0.02, soft: 0.06)
        let landing = Self.jolt(air - flight, over: 0.06)
        let out = take.rise(0.02, 0.14) * (1 - take.rise(flight + 0.1, flight + 0.5))
        let phase = Self.whirring * take.t
        // Then it looks round to see who that was, and shakes itself out.
        let look = w * take.span(flight + 0.35, length - 0.5, soft: 0.2)
        let shake = w * take.span(length - 0.55, length - 0.08, soft: 0.14) * sin((take.t - length + 0.55) * 2 * .pi * 7)
        let feet = Feet(sk)
        let hip = sk.origin(.trunk)
        sk.move(
            Self.upper, by: V(-0.012 * out, -0.03 * flinch - 0.025 * landing, 0) * w,
            turn: rz(0.16 * out * w - 0.1 * landing * w) * rx(0.12 * shake), about: hip)
        let side = viewerSide(sk)
        head(
            &sk, shift: V(-0.02, 0.012, 0) * (out * w),
            turn: rz(0.25 * out * w - 0.1 * look) * ry(-0.95 * side * look) * rx(-0.18 * shake), fromThroat: true)
        var hang = feet
        let dangle = sat(height / 0.05) * w
        hang.nearTurn = rz(-0.5 * dangle) * hang.nearTurn
        hang.farTurn = rz(-0.35 * dangle) * hang.farTurn
        hang.near.y += 0.015 * dangle
        hang.far.y += 0.03 * dangle
        stand(&sk, on: hang)
        wings(&sk, rest, amount: out, phase: phase, weight: w, blur: out * 1.4)
        sk.moveAll(by: V(0, height * w, 0))
        face.jaw = w * (0.45 * Self.pulse(take.t - 0.03, up: 0.08, down: 0.45))
        face.lids = mixf(face.lids, 0, w * take.rise(0, 0.05) * (1 - take.rise(length - 0.6, length - 0.3)))
    }

    // MARK: A long sorrowful look

    private func stare(_ sk: inout Skeleton, _ take: Take, _ face: inout RepertoireFace) {
        let w = take.w, length = take.length
        let sunk = w * take.span(0.25, length - 0.35, soft: 0.5)
        // One sigh: the breast fills, and all of it goes out again.
        let at = 0.42 * length
        let breath = take.t - at
        let fill = ease(breath / 0.7) * (1 - ease((breath - 0.8) / 0.9))
        let out = w * ease((breath - 0.8) / 0.9) * (1 - take.rise(length - 0.45, length - 0.1))
        let tilt: Float = take.seed < 0.5 ? 1 : -1
        let feet = Feet(sk)
        let hip = sk.origin(.trunk)
        sk.move(Self.upper, by: V(0, 0.012 * fill * w - 0.022 * out - 0.008 * sunk, 0), turn: rz(-0.05 * out), about: hip)
        head(
            &sk, shift: V(0, -0.02 * sunk + 0.008 * fill * w - 0.014 * out, 0),
            turn: rz(-0.16 * sunk - 0.12 * out) * rx(tilt * (0.2 * sunk + 0.06 * out)))
        stand(&sk, on: feet)
        let blink = Self.pulse(take.t - 0.7 * length, up: 0.22, down: 0.3)
        face.lids = max(face.lids * (1 - sunk), (0.42 + 0.14 * out) * sunk + 0.5 * blink * w)
    }

    // MARK: A yawn and a nap

    private func nap(_ sk: inout Skeleton, _ take: Take, _ face: inout RepertoireFace) {
        let w = take.w, t = take.t, length = take.length
        // The yawn: the bill comes open slowly, as far as it goes.
        let yawn = take.rise(0.25, 1.0) * (1 - take.rise(1.35, 1.8))
        // Down onto its shanks, the head round onto its back, the bill under the feathers.
        let wake = length - 1.0
        let down = w * take.rise(1.6, 2.5) * (1 - take.rise(wake + 0.2, wake + 0.75))
        let tucked = take.rise(2.0, 3.0) * (1 - take.rise(wake, wake + 0.6))
        let asleep = take.rise(2.9, 3.4) * (1 - take.rise(wake - 0.1, wake + 0.3))
        let breath = sin((t - 3) * 2 * .pi / 2.3)
        // One eye is opened once, to see that nothing has changed.
        let peek = Self.pulse(t - (3.5 + max(0, wake - 4.6) * take.seed), up: 0.18, down: 0.35)
        let shake = w * take.span(wake + 0.45, length - 0.08, soft: 0.14) * sin((t - wake - 0.45) * 2 * .pi * 6)
        let feet = Feet(sk)
        let hip = sk.origin(.trunk)
        sk.move(
            Self.upper, by: V(-0.012 * down, 0.012 * yawn * w - 0.085 * down + 0.005 * breath * asleep * w, 0),
            turn: rz(0.08 * yawn * w - 0.1 * down) * rx(0.1 * shake), about: hip)
        let side = viewerSide(sk)
        let round = tucked * w
        head(
            &sk, shift: V(-0.035, -0.035 + 0.004 * breath * asleep, 0.03 * side) * round + V(-0.012, 0.006, 0) * (yawn * w),
            turn: ry(-2.55 * side * round) * rz(0.42 * yawn * w - 0.5 * round) * rx(-0.16 * shake), fromThroat: true)
        stand(&sk, on: feet)
        face.jaw = Self.wide * yawn * w
        let shut = max(yawn * 0.95, asleep * (1 - 0.75 * peek))
        face.lids = max(face.lids * (1 - w), mixf(face.lids, shut, w))
    }

    // MARK: Rubbing bills with whoever is watching

    private func billing(_ sk: inout Skeleton, _ take: Take, _ face: inout RepertoireFace) {
        let w = take.w, t = take.t, length = take.length
        let close = w * take.rise(0.3, 0.8) * (1 - take.rise(length - 0.75, length - 0.3))
        // Two bouts of it, the bill knocked from side to side.
        let middle = 0.8 + (length - 1.7) * 0.5
        let bout = take.span(0.8, middle - 0.12, soft: 0.3) + take.span(middle + 0.12, length - 0.9, soft: 0.3)
        let rub = w * bout * sin((t - 0.8) * 2 * .pi * (2.7 + 0.5 * take.seed))
        let nudge = w * Self.pulse(t - (length - 0.9), up: 0.12, down: 0.2)
        let feet = Feet(sk)
        let hip = sk.origin(.trunk)
        let near = sk.toViewer
        let size = 1 + 0.36 * close + 0.1 * nudge
        sk.move(
            Self.upper, by: near * (0.03 * close) + V(0, -0.014 * close, 0), turn: rz(-0.16 * close) * rx(0.09 * rub),
            about: hip)
        head(
            &sk, shift: near * (0.05 * close + 0.02 * nudge) + V(0, -0.05 * close, 0.04 * rub),
            turn: rz(0.12 * close) * rx(0.44 * rub) * ry(-0.2 * rub), scale: size)
        face.size = size
        stand(&sk, on: feet)
        face.jaw = 0.05 * close + 0.04 * abs(rub)
        face.lids = max(face.lids, 0.82 * close * sat(bout + 0.4))
    }

    // MARK: Preening the breast

    private func preen(_ sk: inout Skeleton, _ take: Take, _ face: inout RepertoireFace) {
        let w = take.w, t = take.t, length = take.length
        // Down into the breast feathers, a look up between two goes at it.
        let lifted = length - 2.25
        let pause = 0.2 + (lifted - 0.2) * 0.5
        let down = take.rise(0.2, 0.7) * (1 - 0.6 * take.span(pause - 0.05, pause + 0.3, soft: 0.2))
            * (1 - take.rise(lifted, lifted + 0.4))
        let lower = take.rise(pause, pause + 0.6)
        let nibble = down * down * sin(t * 2 * .pi * 5)
        // A feather comes away with it, and is watched all the way down.
        let release = lifted + 0.45
        let fall = t - release
        let watching = w * take.rise(release - 0.05, release + 0.3) * (1 - take.rise(length - 0.4, length - 0.12))
        let feet = Feet(sk)
        let hip = sk.origin(.trunk)
        // Where the tip of the bill is when the head is up: there the feather is let go.
        let letGo = sk.point(.head, Spare.billTip)
        sk.move(Self.upper, by: V(0, -0.006 * down * w, 0), turn: rz(0.07 * down * w), about: hip)
        head(
            &sk, shift: V(0.03 - 0.012 * lower, -0.012 - 0.03 * lower + 0.004 * nibble, 0) * (down * w),
            turn: rz((-1.22 - 0.12 * lower + 0.09 * nibble) * down * w - 0.8 * watching * sat(fall / 1.0)))
        stand(&sk, on: feet)
        face.jaw = w * (0.08 * down + 0.06 * down * max(0, nibble) + 0.1 * take.span(lifted, release, soft: 0.1))
        face.lids = max(face.lids, 0.5 * down * w)
        // The feather: in the tip of the bill, then let go.
        let size = w * take.rise(pause + 0.5, pause + 0.8) * (1 - take.rise(length - 0.32, length - 0.06))
        guard size > 0.002 else { return }
        if fall < 0 {
            sk.put(Spare.feathers[0], at: sk.point(.head, Spare.billTip), rot: sk.facingViewer * rz(-0.9 + 0.2 * nibble), scale: size)
        } else {
            // It falls as a feather does: slowly, side to side, tipping as it goes.
            let speed: Float = 0.5
            let y = max(0.02, letGo.y - speed * fall + 0.03 * (1 - exp(-fall * 5)))
            let resting = ease((0.06 - y) / 0.04)
            let swing = sin(fall * 5.2) * (1 - resting)
            let at = V(letGo.x + 0.07 * sat(fall * 1.5) + 0.055 * swing, y + 0.012 * abs(swing), letGo.z)
            let tip = -0.9 * exp(-fall * 7) - 0.5 * sin(fall * 5.2) * (1 - resting) * sat(fall * 4)
            sk.put(Spare.feathers[0], at: at, rot: sk.facingViewer * rz(tip), scale: size)
        }
    }

    // MARK: A short flight and a bad landing

    private func crash(_ sk: inout Skeleton, _ take: Take, _ rest: Rest, _ face: inout RepertoireFace) {
        let w = take.w, t = take.t, length = take.length
        // Up: a crouch, the wings to a blur, and off the ground as far as they will take it.
        let lifting: Float = 0.5, top: Float = 0.4, gravity: Float = 13.4
        // The wings stop. It hangs there for as long as it takes to notice, and comes down.
        let stall: Float = 1.75, falling = stall + 0.22
        let land = falling + sqrt(2 * top / gravity)
        let dip = take.span(0.05, lifting + 0.05, soft: 0.2)
        let hover = 0.018 * sin((t - lifting) * 7) * take.span(lifting + 0.5, stall, soft: 0.25)
        let fallen = max(0, t - falling)
        let height = max(0, top * take.rise(lifting, lifting + 0.75) + hover - 0.5 * gravity * fallen * fallen)
        let aloft = sat(height / 0.06)
        let beat = 1 - take.rise(stall, stall + 0.14)
        // Onto its feet, and on over them onto its face: the breast and the
        // bill meet the ground together, come up a hand's breadth and stay.
        let over: Float = 0.34, since = t - land - 0.05
        var flat: Float = 0
        if since > 0 {
            if since < over {
                flat = since / over * (since / over)
            } else {
                let speed = 0.3 * 2 / over, pull = 10 * speed
                let s = min(since - over, 2 * speed / pull)
                flat = 1 - (speed * s - 0.5 * pull * s * s)
            }
        }
        // Then, with what dignity is left, up again.
        let rising = length - 2.0
        let up = take.rise(rising, rising + 0.75)
        let lying = flat * (1 - up)
        let pitch = -Self.faceDown * lying * w
        let thud = Self.jolt(t - land, over: 0.06)
        let tall = w * take.rise(rising + 0.6, rising + 1.0) * (1 - take.rise(length - 0.45, length - 0.12))
        let shake = w * take.span(rising + 0.95, rising + 1.5, soft: 0.16) * sin((t - rising - 0.95) * 2 * .pi * 6.5)
        let flick = w * Self.pulse(t - (length - 0.62), up: 0.09, down: 0.3)
        // A long look at whoever saw that.
        let look = w * take.span(land + 0.95, rising + 0.1, soft: 0.3) * lying

        var feet = Feet(sk)
        let hip = sk.origin(.trunk)
        let ground = V((feet.near.x + feet.far.x) / 2 + Self.faceAhead, 0, 0)
        feet.tiptoe(0.55 * lying * w)
        sk.move(
            Self.upper, by: V(0, (-0.03 * dip - 0.05 * thud * (1 - flat)) * w, 0),
            turn: rz(0.14 * aloft * w + 0.2 * tall - 0.08 * dip * w) * rx(0.12 * shake), about: hip)
        sk.move(Self.upper, by: V(0, Self.faceUp * lying * w, 0), turn: rz(pitch), about: ground)
        let side = viewerSide(sk)
        head(
            &sk, shift: V(-0.015, 0.01, 0) * (aloft * (1 - beat) * w),
            turn: rz(0.3 * aloft * (1 - beat) * w + 0.5 * lying * w - 0.1 * tall + 0.6 * flick) * ry(-0.8 * side * look)
                * rx(-0.18 * shake), fromThroat: true)
        var hang = feet
        hang.nearTurn = rz(-0.5 * aloft * w) * hang.nearTurn
        hang.farTurn = rz(-0.35 * aloft * w) * hang.farTurn
        hang.near.y += 0.015 * aloft * w
        hang.far.y += 0.03 * aloft * w
        stand(&sk, on: hang)
        // The wings: a blur going up, held high all the way down, and left lying where they fell.
        let out = take.rise(0.2, 0.45) * (1 - 0.45 * take.rise(land, land + 0.3)) * (1 - take.rise(rising + 0.1, rising + 0.7))
        wings(
            &sk, rest, amount: out, phase: Self.whirring * t, weight: w, blur: out * 1.4 * beat, beat: beat,
            held: 1 - 1.5 * take.rise(land, land + 0.35))
        sk.moveAll(by: V(0, height * w, 0))
        face.jaw = w * (0.4 * take.span(stall + 0.05, land + 0.25, soft: 0.1) + 0.08 * flick)
        let shut = take.span(land + 0.3, land + 0.85, soft: 0.12)
        face.lids = max(mixf(face.lids, 0, w * take.span(stall, land + 0.2, soft: 0.08)), 0.95 * shut * w, 0.4 * look)

        // Two feathers knocked out of it, which take their time coming down.
        for (i, bone) in Spare.feathers.enumerated() {
            let since = t - land - 0.36 - 0.07 * Float(i)
            let size = w * ease(since / 0.15) * (1 - take.rise(length - 0.45, length - 0.15))
            guard size > 0.002 else { continue }
            let k = Float(i), way: Float = i == 0 ? 1 : -0.6
            // They come to lie nearly flat, clear of the ground.
            let y = max(0.028, 0.2 + 0.24 * (1 - exp(-since * 6)) - 0.2 * since)
            let resting = ease((0.07 - y) / 0.042)
            let swing = sin(since * 4.6 + 1.3 * k) * (1 - resting)
            let at = ground + V(0.22 + way * 0.2 * (1 - exp(-since * 2.5)) + 0.05 * swing, y + 0.012 * abs(swing), 0.05 * way)
            let tip = (0.5 - 0.38 * resting) * way - 0.5 * cos(since * 4.6 + 1.3 * k) * (1 - resting)
            sk.put(bone, at: at, rot: sk.facingViewer * rz(tip), scale: size)
        }
    }

    /// How far over it goes onto its face, and how far ahead of its feet
    /// the ground it tips over is.
    private static let faceDown: Float = 1.0
    private static let faceAhead: Float = 0.03
    /// How far the round breast is held up off the ground as it lies there.
    private static let faceUp: Float = 0.03
}
