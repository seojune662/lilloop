import CoreGraphics
import Foundation
import LoopCore
import simd

/// The Siamese cat: what it has besides the rig it shares, and how each of its
/// turns (LoopCore/Antics/Siamese.swift) looks. See Cast.swift.
///
/// Its rig is `Quadruped`. The head and the ears the rig lofts from the
/// photographs are taken away and made again here in code, so that the dark
/// points stay crisp from every side: a wedge of a skull with a painted
/// mask, a jaw that opens (`Part.jaw`), blue eyes under lids that blink
/// (`Part.lidL`, `Part.lidR`), large ears that turn, a nose and whiskers.
struct SiameseCast: CastMember {
    // MARK: Landmarks

    func tune(_ study: inout Quadruped.Study) {
        // In the photograph the tail hangs down behind the rump, and a
        // trunk measured that far back wears a piece of it as a dark flap.
        study.back = [
            (0.312, 0.36, 0.50), (0.34, 0.20, 0.585), (0.37, 0.13, 0.59), (0.55, 0.13, 0.67), (0.71, 0.13, 0.60),
            (0.78, 0.15, 0.55), (0.84, 0.22, 0.42),
        ]
        // A whip of a tail, as thin as the one photographed.
        study.tailRadius = 0.026
        QuadrupedFigure.tune(.siamese, &study)
    }

    // MARK: Paint

    private func individualityBasePages() -> [CGImage] { [Atlas.page()].compactMap { $0 } }

    var grade: Grade {
        var g = Grade()
        g.rim = V4(0.07, 0.085, 0.11, 1)
        g.light = V4(1.25, 1.15, 1.2, 1)
        g.tone = V4(1.03, 1.02, 0.05, 1.01)
        return g
    }

    // MARK: Parts

    func build(_ mesh: inout Skin, paint: Int) {
        if let figure = QuadrupedFigure.loaded(.siamese) {
            // The model is the whole cat; only the things of its turns are made here.
            buildToys(&mesh, paint: paint)
            buildIndividuality(&mesh, page: paint + 1)
            QuadrupedFigure.bind(&mesh, figure, page: paint + 2)
            AnimalKeepsakes.recordPaws(mesh, actor: .siamese)
            AnimalContact.record(mesh, actor: .siamese, bones: [.armL, .armR, .elbowL, .elbowR])
            return
        }
        mesh.remove([.head, .earL, .earR, .thighL, .thighR])
        // The hind thighs again, as the rig makes them but painted from
        // further forward on the photograph: its own reach back into the
        // tail, which hangs behind that leg there.
        let reach: Float = 0.69 * (1 - 0.434) - 0.034
        for thigh in [Bone.thighR, .thighL] {
            mesh.shaft(
                thigh, 0, xy(0.403, 0.434), xy(0.321, 0.677), 0.487 * reach, 0.097, 0.054, mid: 0.082, radius: 0.108,
                depth: 0.84)
        }
        AnimalCoat.grow(&mesh, actor: .siamese, bones: [.thighL, .thighR])
        buildToys(&mesh, paint: paint)
        Shape.head.add(to: &mesh, .head, page: paint, cell: Atlas.head, rows: 48, sides: 56)
        FelinePortrait.fur(&mesh, actor: .siamese, page: paint + 2)
        FelinePortrait.paws(&mesh, actor: .siamese, page: paint + 5)
        AnimalCoat.grow(&mesh, actor: .siamese, bones: [.head], photographicOnly: false)
        Shape.jaw.add(to: &mesh, Part.jaw, page: paint, cell: Atlas.jaw, rows: 12, sides: 16)
        let tongue = Atlas.swatch(.tongue, on: paint)
        let k = Shape.scale
        mesh.ball(Part.jaw, tongue, at: V(0.034, 0.013, 0) * k, radii: V(0.036, 0.018, 0.024) * k, rings: 8, sides: 12)
        // The nose leather, wet.
        mesh.ball(
            .head, Atlas.swatch(.leather, on: paint, gloss: 0.55), at: V(0.1935, -0.006, 0) * k,
            radii: V(0.009, 0.009, 0.014) * k, rings: 8, sides: 12)
        for side: Float in [1, -1] {
            let eye = Shape.eye(side)
            FelinePortrait.eye(&mesh, actor: .siamese, page: paint + 2, side: side, at: eye.at, axes: eye.axes)
            FelinePortrait.pupil(&mesh, .head, paint: Atlas.swatch(.leather, on: paint), at: FelinePortrait.anchor(.siamese, side, fallback: eye.at), axes: eye.axes)
            FelinePortrait.lid(&mesh, actor: .siamese, page: paint + 2, bone: side > 0 ? Part.lidL : Part.lidR, side: side)
            if !FelinePortrait.pinna(&mesh, actor: .siamese, page: paint + 2, side: side) {
                Shape.ear(to: &mesh, side, page: paint)
            }
            // Whiskers from the pads, and two over each eye.
            let white = Atlas.swatch(.whisker, on: paint)
            let pad = V(0.164, -0.014, side * 0.033) * k
            let tips = [V(-0.045, 0.030, 0.100), V(-0.030, 0.004, 0.115), V(-0.040, -0.028, 0.102), V(-0.012, -0.046, 0.072)]
            for (i, tip) in tips.enumerated() {
                let from = pad + V(-0.004 * Float(i), 0.004 - 0.004 * Float(i), 0) * k
                mesh.rod(
                    .head, white, from: from, to: from + V(tip.x, tip.y, side * tip.z) * k, radius: 0.00042,
                    end: 0.00010, sides: 5)
            }
            for tip in [V(-0.030, 0.040, 0.040), V(-0.012, 0.048, 0.020)] {
                let from = V(0.112, 0.070, side * 0.034) * k
                mesh.rod(
                    .head, white, from: from, to: from + V(tip.x, tip.y, side * tip.z) * k, radius: 0.00065,
                    end: 0.00020, sides: 5)
            }
        }
    
        buildIndividuality(&mesh, page: paint + 1)
        QuadrupedFinish.limbs(&mesh, actor: .siamese, page: paint + 5)
        QuadrupedFinish.compact(&mesh)
        AnimalKeepsakes.recordPaws(mesh, actor: .siamese)
        AnimalContact.record(mesh, actor: .siamese, bones: [.armL, .armR, .elbowL, .elbowR])
    }

    /// The scratch marks, the feather and the felt mouse on its cord.
    private func buildToys(_ mesh: inout Skin, paint: Int) {
        for bone in Part.marks {
            mesh.card(
                bone, page: paint, from: Atlas.mark.uv(0, 0), to: Atlas.mark.uv(1, 1), size: UV(0.1, 0.2),
                light: 1.1)
        }
        mesh.card(
            Part.feather, page: paint, from: Atlas.feather.uv(0, 0), to: Atlas.feather.uv(1, 1), size: UV(0.105, 0.28),
            light: 1.05)
        // A toy mouse of grey felt, with a cord for a tail. Its nose is at +x.
        let felt = Atlas.swatch(.felt, on: paint), pink = Atlas.swatch(.pink, on: paint)
        mesh.ball(Part.mouse, felt, radii: V(0.08, 0.046, 0.05), rings: 8, sides: 12)
        mesh.ball(Part.mouse, felt, at: V(0.062, -0.008, 0), radii: V(0.042, 0.03, 0.032), rings: 8, sides: 12)
        mesh.ball(Part.mouse, pink, at: V(0.103, -0.01, 0), radii: V(0.011, 0.011, 0.012), rings: 6, sides: 8)
        for z: Float in [1, -1] {
            mesh.ball(Part.mouse, pink, at: V(0.036, 0.044, z * 0.03), radii: V(0.008, 0.027, 0.024), rings: 6, sides: 10)
            mesh.ball(
                Part.mouse, Atlas.swatch(.leather, on: paint, gloss: 0.6), at: V(0.074, 0.008, z * 0.025),
                radii: V(repeating: 0.007), rings: 5, sides: 8)
        }
        for (i, bone) in Part.cord.enumerated() {
            mesh.rod(bone, pink, from: .zero, to: V(0, -MouseCord.length(i), 0), radius: MouseCord.radius, sides: 6)
        }
    }

    // MARK: Motion

    func direct(_ m: inout LiveMotion) {
        guard let take = Take(m) else { return }
        switch take.name {
        case "yowl": yowl(take, &m)
        case "stare": stare(take, &m)
        case "shakepaw": shakepaw(take, &m)
        case "backtalk": backtalk(take, &m)
        case "wash": wash(take, &m)
        case "pounce": pounce(take, &m)
        case "feather": feather(take, &m)
        default: break
        }
    }

    func finish(_ sk: inout Skeleton, _ m: LiveMotion) {
        defer { finishIndividuality(&sk, m) }
        var face = Face.alive(at: Float(m.seconds), tired: Float(m.tired))
        if let take = Take(m), take.w > 0 {
            // The turn is posed in full and then mixed with what the rig
            // made, so that nothing of it is ever cut to.
            let rest = sk
            var wanted = face
            switch take.name {
            case "yowl": yowl(take, &sk, &wanted)
            case "stare": stare(take, &sk, &wanted)
            case "shakepaw": shakepaw(take, &sk, &wanted)
            case "backtalk": backtalk(take, &sk, &wanted)
            case "wash": wash(take, &sk, &wanted)
            case "stretch": stretch(take, &sk, &wanted)
            case "pounce": pounce(take, &sk, &wanted)
            case "feather": feather(take, &sk, &wanted)
            default: break
            }
            sk = Skeleton.mixed(rest, sk, by: take.w)
            face = face.mixed(with: wanted, by: take.w)
        }
        if Take(m)?.name == "stretch" {
            for side: Float in [1, -1] {
                let leg = sk.fore(side)
                AnimalContact.clearJoint(&sk, actor: .siamese, upper: leg.arm, lower: leg.elbow, end: leg.wrist)
            }
        }
        face.apply(to: &sk)
        if Take(m)?.name == "pounce" { drapeMouseCord(&sk) }
    }

    // MARK: A long loud meow

    /// How loud it is just now, from 0 to 1: one long cry, and on some
    /// days a short one after it.
    private func voice(_ take: Take) -> Float {
        let end = take.length - 1.45
        var loud = take.rise(1.0, 1.22) * (1 - take.rise(end, end + 0.3))
        if take.seed > 0.4 {
            let again = end + 0.52
            loud = max(loud, 0.8 * take.rise(again, again + 0.12) * (1 - take.rise(again + 0.3, again + 0.5)))
        }
        return loud
    }

    private func yowl(_ take: Take, _ m: inout LiveMotion) {
        let down = take.span(0, take.length - 0.15, soft: 0.5)
        m.sit += CGFloat(take.w * down) * (1 - m.sit)
        m.gaze += CGFloat(take.w) * (CGFloat(0.9 * voice(take)) - m.gaze)
    }

    private func yowl(_ take: Take, _ sk: inout Skeleton, _ face: inout Face) {
        let loud = voice(take)
        // A breath in first, chin down, and then the head goes up and back.
        let breath = take.span(0.55, 1.08, soft: 0.2)
        let tremble = sin(take.t * 37) * loud
        sk.liftHead(by: V(-0.035, 0.03, 0) * loud + V(0.01, -0.012, 0) * breath)
        sk.turnHead(rz(0.8 * loud - 0.2 * breath + 0.018 * tremble))
        face.jaw = 0.62 * loud * (0.93 + 0.07 * tremble)
        face.lids = max(face.lids, 0.86 * loud)
        face.flat = 0.6 * loud
        // The tail thumps from side to side behind it meanwhile.
        let lash = take.span(0.5, take.length - 0.5, soft: 0.4)
        sk.swishTail { t in rot(up3, lash * 0.9 * t * sin(take.t * 5.2 - 2.4 * t)) }
        // The sound leaves the mouth as marks that grow and fade.
        let mouth = sk.point(.head, V(0.2, -0.045, 0) * Shape.scale)
        let way = sk.turn(.head) * simd_normalize(V(1, -0.12, 0))
        let life: Float = 0.84
        for (k, bone) in Part.marks.enumerated() {
            let since = take.t - 1.08 - Float(k) * life / Float(Part.marks.count)
            let age = since - floor(since / life) * life
            let born = take.t - age
            guard since > 0, voice(take.at(born)) > 0.5 else { continue }
            let u = age / life
            let size = (0.55 + 0.75 * u) * ease(u / 0.14) * ease((1 - u) / 0.3)
            let at = mouth + way * (0.05 + 0.4 * (1 - (1 - u) * (1 - u))) + up3 * (0.05 * u)
            let lean = atan2(way.y, simd_dot(way, sk.toScreenRight))
            sk.put(bone, at: at, rot: sk.facingViewer * rz(lean), scale: size)
        }
    }

    // MARK: Staring at whoever is watching

    private func stare(_ take: Take, _ m: inout LiveMotion) {
        let down = take.span(0, take.length - 0.15, soft: 0.5)
        m.sit += CGFloat(take.w * down) * (1 - m.sit)
        m.gaze += CGFloat(take.w) * (0.15 - m.gaze)
        m.headLead -= CGFloat(take.w) * m.headLead
    }

    private func stare(_ take: Take, _ sk: inout Skeleton, _ face: inout Face) {
        // The head goes slowly over to one side, comes back, and goes
        // over to the other, never taking its eyes off you.
        let first: Float = take.seed < 0.5 ? 1 : -1
        let one = take.span(0.9, 0.46 * take.length, soft: 0.7)
        let other = take.span(0.5 * take.length, take.length - 0.5, soft: 0.7)
        let tilt = first * 0.42 * (one - other)
        let nose = sk.turn(.head) * right3
        sk.turnHead(rot(nose, tilt) * rz(-0.1 * (one + other)))
        sk.liftHead(by: V(0.02, 0.008, 0) * (one + other))
        // One slow blink at the middle of it, as cats give those they like.
        let blink = take.span(0.44 * take.length, 0.44 * take.length + 0.75, soft: 0.3)
        face.lids = max(blink * 0.96, 0.02)
        face.turn = UV(0, 0)
        // An ear flicks, the one on the high side.
        let flick = pulse((take.t - 0.3 * take.length) / 0.22) + pulse((take.t - 0.78 * take.length) / 0.22)
        face.tip = first * (one - other) > 0 ? UV(0.5 * flick, 0) : UV(0, 0.5 * flick)
        // The tail comes round its feet, and the end of it beats time.
        let wrap = take.span(0.2, take.length - 0.3, soft: 0.6)
        let beat = sin(take.t * 3.1)
        sk.tail(mixedBy: wrap) { t in
            (down: -0.5 * Float.pi + 0.3 * max(0, 1 - 4 * t), side: first * (0.6 + 3.0 * t + 0.4 * beat * t * t))
        }
    }
}

extension SiameseCast {
    // MARK: Shaking a paw that has been touched

    private func shakepaw(_ take: Take, _ m: inout LiveMotion) {
        let up = take.span(0.3, take.length - 0.45, soft: 0.28)
        m.lean -= CGFloat(take.w * up) * 0.9
        m.gaze += CGFloat(take.w) * (CGFloat(0.5 - 0.9 * up) - m.gaze)
    }

    private func shakepaw(_ take: Take, _ sk: inout Skeleton, _ face: inout Face) {
        let side = sk.shown
        let leg = sk.fore(side)
        let rest = sk.origin(leg.paw), shoulder = sk.origin(leg.arm)
        // Up it comes, and is shaken in two fits as if it were wet.
        let up = take.span(0.3, take.length - 0.45, soft: 0.28)
        let second = min(2.15, take.length - 0.8)
        let fit = take.span(0.62, 1.2, soft: 0.09) + take.span(1.5, second, soft: 0.09)
        let shake = sin(take.t * 2 * .pi * 8.5) * fit
        let held = shoulder + V(0.21, -0.16, side * 0.05)
        let toe =
            mix3(rest, held, up) + V(0.04 * shake, 0.02 * abs(shake) + 0.06 * sin(up * .pi), side * 0.035 * shake)
        let hang = simd_normalize(mix3(V(0.07, -1, 0), V(0.8, -0.6 + 0.45 * shake, side * 0.5 * shake), up))
        sk.foreleg(
            side, toe: toe, hang: hang, pole: V(-1, -0.2 * up, 0),
            paw: Skeleton.swing(from: V(0.07, -1, 0), to: hang) * rz(-0.5 * up + 0.9 * shake))
        // It looks down its nose at the paw, and then away with its eyes shut.
        let away = take.span(second + 0.05, take.length - 0.2, soft: 0.25)
        sk.turnHead(rz(-0.25 * up * (1 - away) + 0.4 * away) * rot(up3, side * 0.25 * up * (1 - away)))
        face.lids = max(face.lids, 0.5 * up + 0.4 * away)
        face.flat = 0.55 * up * (1 - 0.5 * away)
        sk.swishTail { t in rot(up3, up * 0.8 * t * sin(take.t * 9 - 3 * t)) }
    }

    // MARK: Talking back

    /// When each cry of an answer begins, and how long it is. The last is the longest.
    private func cries(_ take: Take) -> [(from: Float, to: Float)] {
        let n = max(2, min(4, Int((take.length - 1.0) / 0.62)))
        return (0..<n).map { k in
            let from = 0.5 + 0.62 * Float(k)
            return (from, from + (k == n - 1 ? 0.52 : 0.27))
        }
    }

    private func said(_ take: Take) -> Float {
        cries(take).reduce(0) { max($0, take.span($1.from, $1.to, soft: 0.07)) }
    }

    private func backtalk(_ take: Take, _ m: inout LiveMotion) {
        // Each cry is pushed out from the legs.
        let push = cries(take).reduce(Float(0)) { max($0, pulse((take.t - $1.from + 0.12) / 0.3)) }
        m.load += CGFloat(take.w * 0.3 * push)
        m.gaze += CGFloat(take.w) * (0.25 - m.gaze)
        m.headLead -= CGFloat(take.w) * m.headLead
    }

    private func backtalk(_ take: Take, _ sk: inout Skeleton, _ face: inout Face) {
        let loud = said(take)
        let on = take.span(0.15, take.length - 0.2, soft: 0.25)
        sk.liftHead(by: sk.toViewer * (0.05 * loud) + up3 * (0.02 * loud))
        sk.turnHead(rz(0.3 * loud))
        face.jaw = 0.58 * loud
        face.flat = 0.45 * on + 0.35 * loud
        face.lids = 0.42 * on * (1 - loud) + 0.12
        // The tail stands straight up and quivers.
        sk.tail(mixedBy: on) { t in
            (down: -Float.pi + 0.25 - 0.3 * t + 0.05 * sin(take.t * 31) * t, side: 0.5 * t + 0.12 * sin(take.t * 27 + 3 * t))
        }
        // Each cry bursts out of the mouth to both sides.
        let mouth = sk.point(.head, V(0.21, -0.03, 0) * Shape.scale)
        for cry in cries(take) {
            let u = (take.t - cry.from - 0.05) / 0.5
            guard u > 0, u < 1 else { continue }
            for (bone, degrees) in zip(Part.marks, [28, 72, 108, 152] as [Float]) {
                let a = degrees * .pi / 180
                let way = sk.toScreenRight * cos(a) + up3 * sin(a)
                let size = (0.5 + 0.6 * u) * ease(u / 0.15) * ease((1 - u) / 0.35)
                let at = mouth + way * (0.13 + 0.27 * (1 - (1 - u) * (1 - u))) + sk.toViewer * 0.1
                sk.put(bone, at: at, rot: sk.facingViewer * rz(a), scale: size)
            }
        }
    }

    // MARK: Washing its face

    private func wash(_ take: Take, _ m: inout LiveMotion) {
        let down = take.span(0, take.length - 0.15, soft: 0.5)
        m.sit += CGFloat(take.w * down) * (1 - m.sit)
        m.gaze -= CGFloat(take.w) * m.gaze
        m.headLead -= CGFloat(take.w) * m.headLead
    }

    private func wash(_ take: Take, _ sk: inout Skeleton, _ face: inout Face) {
        let side = sk.shown
        let leg = sk.fore(side)
        let rest = sk.origin(leg.paw)
        let up = take.span(0.6, take.length - 0.55, soft: 0.38)
        // Over and over: the paw is licked, goes up behind the ear, and
        // is drawn forward over the eye to the nose.
        let round = take.beat(1.9, from: 0.95)
        let p = round.part
        let wipe = ease((p - 0.42) / 0.16) * ease((0.96 - p) / 0.1) * up
        let lick = (1 - ease((p - 0.36) / 0.1)) * up
        let lap = sin(p / 0.42 * 3 * 2 * .pi) * lick
        // The head comes down to the paw, and leans into it as it passes.
        sk.liftHead(by: V(0.0, -0.05, 0) * up + V(0.012, 0, 0) * lap)
        let nose = sk.turn(.head) * right3
        sk.turnHead(rot(nose, side * 0.3 * wipe) * rz(-0.5 * up + 0.12 * wipe + 0.06 * lap))
        let k = Shape.scale
        let atMouth = V(0.215, -0.085, side * 0.012) * k
        let behind = V(0.02, 0.115, side * 0.105) * k
        let overEye = V(0.15, 0.085, side * 0.095) * k
        var spot = atMouth
        if p > 0.42 {
            let rise = ease((p - 0.42) / 0.18)
            let draw = ease((p - 0.62) / 0.3)
            let there = mix3(atMouth, behind, rise) + V(0, 0, side * 0.05) * sin(rise * .pi)
            let back = mix3(mix3(behind, overEye, draw), mix3(overEye, atMouth, draw), draw)
            spot = p < 0.62 ? there : back
        }
        // A whole model's face is its own: the paw goes as far from its lips.
        let own = QuadrupedFigure.lips(.siamese).map { $0 - V(0.2, -0.06, 0) * k } ?? .zero
        let goal = sk.point(.head, spot + own)
        let toe = mix3(rest, goal, up) + V(0.06, 0.02, 0) * sin(up * .pi)
        let shoulder = sk.origin(leg.arm)
        let reach = simd_normalize(toe - shoulder + V(0, 0.12, -side * 0.08))
        let hang = simd_normalize(mix3(V(0.07, -1, 0), reach, up))
        sk.foreleg(
            side, toe: toe, hang: hang, pole: V(-0.5, -1, side * 0.4),
            paw: Skeleton.swing(from: V(0.07, -1, 0), to: hang) * rz(-0.7 * up))
        face.jaw = 0.2 * lick * (0.6 + 0.4 * lap)
        face.lids = max(face.lids, max(0.92 * wipe, 0.45 * up))
        face.tip = side > 0 ? UV(0.6 * wipe, 0) : UV(0, 0.6 * wipe)
    }

    // MARK: Stretching along the whole spine

    /// The foreleg's sagittal bend follows the body as a raised wrist
    /// passes the shoulder. Its pole is perpendicular to the reach, so
    /// the elbow cannot jump across an undefined, parallel pole.
    private func continuedElbow(_ sk: Skeleton, side: Float, wrist: V) -> V {
        let axis = wrist - sk.origin(sk.fore(side).arm)
        let sideAxis = sk.turn(.trunk).columns.2
        let pole = simd_cross(axis, sideAxis)
        return simd_length_squared(pole) > 1e-8
            ? simd_normalize(pole) + sideAxis * side * 0.012 : V(-1, 0.1, 0)
    }

    private func stretch(_ take: Take, _ sk: inout Skeleton, _ face: inout Face) {
        // Down on the forelegs with the rump in the air, and held there.
        let bow = take.span(0.3, take.length - 0.75, soft: 0.8)
        let deep = bow * (1 + 0.05 * sin(take.t * 2.3))
        let paws = [Float(1), -1].map { sk.origin(sk.fore($0).paw) }
        sk.tip(by: -0.56 * deep, shift: V(-0.12, 0.03, 0) * deep)
        // The forepaws walk out ahead, one and then the other, and back again.
        for (i, side) in [sk.shown, -sk.shown].enumerated() {
            let out = 0.32 + 0.24 * Float(i), back = take.length - 1.5 + 0.24 * Float(i)
            let gone = take.rise(out, out + 0.3), home = take.rise(back, back + 0.3)
            let toe =
                paws[side > 0 ? 0 : 1] + V(0.11 * (gone - home), 0.045 * (sin(gone * .pi) + sin(home * .pi)), 0)
            let along = simd_normalize(toe - sk.origin(sk.fore(side).arm)) + V(0.25, -0.2, 0)
            let hang = simd_normalize(mix3(V(0.07, -1, 0), along, deep))
            sk.foreleg(
                side, toe: toe, hang: hang,
                pole: continuedElbow(sk, side: side,
                    wrist: toe - hang * sk.rests[sk.fore(side).wrist.rawValue]))
        }
        // The head stays level, and at the bottom of it comes the yawn.
        let yawn = take.span(1.25, take.length - 1.45, soft: 0.4)
        sk.liftHead(by: V(-0.03, 0.035, 0) * deep)
        sk.turnHead(rz(0.52 * deep + 0.4 * yawn))
        face.jaw = 0.85 * yawn
        face.lids = max(face.lids, max(0.5 * bow, 0.97 * yawn))
        face.flat = 0.75 * yawn
        // The tail goes up and over, and the end of it curls.
        sk.tail(mixedBy: bow) { t in (down: -2.5 - 1.3 * t * t + 0.1 * sin(take.t * 2 - 2 * t), side: 0.15 * t) }
    }

    // MARK: Pouncing on a toy mouse

    private enum MouseCord {
        static let radius: Float = 0.0065
        static let path = [V(-0.072, -0.012, 0), V(-0.125, -0.02, 0.012), V(-0.17, 0, 0), V(-0.205, 0.03, -0.01)]
        static func length(_ i: Int) -> Float { simd_distance(path[i], path[i + 1]) }
    }

    /// A loose cord hangs from the felt mouse, then bends and drags along
    /// the ground. It cannot rotate through the floor as a rigid toy tail.
    /// Pose after the turn blend so its root stays on the visible mouse.
    private func drapeMouseCord(_ sk: inout Skeleton) {
        let axes = sk.basis(Part.mouse), turn = sk.turn(Part.mouse)
        let size = simd_length(axes.columns.0)
        guard size > 0.0001 else { return }
        // The felt also lands on its curved body or ears, rather than
        // keeping the same centre height while tumbling onto its side.
        let body: [(V, V)] = [
            (.zero, V(0.08, 0.046, 0.05)), (V(0.062, -0.008, 0), V(0.042, 0.03, 0.032)),
            (V(0.103, -0.01, 0), V(0.011, 0.011, 0.012)),
            (V(0.036, 0.044, 0.03), V(0.008, 0.027, 0.024)),
            (V(0.036, 0.044, -0.03), V(0.008, 0.027, 0.024)),
        ]
        let atMouse = sk.origin(Part.mouse)
        let lowest = body.map { centre, radii in
            (atMouse + axes * centre).y - simd_length(V(axes.columns.0.y, axes.columns.1.y, axes.columns.2.y) * radii)
        }.min() ?? 0
        let lift = max(0, 0.001 - lowest)
        if lift > 0 { sk.move([Part.mouse], by: V(0, lift, 0)) }
        let floor = MouseCord.radius * size
        var at = sk.origin(Part.mouse) + axes * MouseCord.path[0]
        at.y = max(floor, at.y)
        var along = turn * V(-1, 0, 0)
        along.y = 0
        if simd_length_squared(along) < 0.0001 { along = V(-1, 0, 0) }
        along = simd_normalize(along)
        for (i, bone) in Part.cord.enumerated() {
            let length = MouseCord.length(i) * size
            let relaxed = turn * (MouseCord.path[i + 1] - MouseCord.path[i]) - V(0, 0.018, 0)
            var to = at + simd_normalize(relaxed) * length
            if to.y < floor {
                // Keep the cord's length as the unsupported part comes down
                // and the remainder lies flat, including while being carried.
                let down = max(0, at.y - floor)
                var flat = V(relaxed.x, 0, relaxed.z)
                if simd_length_squared(flat) < 0.0001 { flat = along }
                to = at + simd_normalize(flat) * sqrt(max(0, length * length - down * down))
                to.y = floor
            }
            let delta = to - at
            sk.put(bone, at: at, rot: Skeleton.swing(from: V(0, -1, 0), to: delta),
                   scale: V(size, simd_length(delta) / MouseCord.length(i), size))
            at = to
        }
    }

    private enum Pounce {
        static let crouch: Float = 0.7, launch: Float = 1.85, height: Float = 0.4
        static var speed: Float { sqrt(2 * gravity * height) }
        static var flight: Float { 2 * speed / gravity }
        static var land: Float { launch + flight }
        static var bite: Float { land + 0.42 }
        static var pick: Float { bite + 0.3 }
        static var stand: Float { pick + 0.15 }
        /// Where the mouse comes to rest, ahead of the forepaws.
        static let spot = V(0.54, 0.042, 0)
    }

    private func pounce(_ take: Take, _ m: inout LiveMotion) {
        let t = take.t, w = CGFloat(take.w)
        let gathered = take.rise(Pounce.crouch, Pounce.crouch + 0.45) * (1 - take.rise(Pounce.launch - 0.05, Pounce.launch + 0.03))
        let landed = take.rise(Pounce.land - 0.03, Pounce.land + 0.1) * (1 - take.rise(Pounce.stand, Pounce.stand + 0.45))
        m.load += w * CGFloat(0.9 * gathered + 0.8 * landed)
        let air = take.rise(Pounce.launch - 0.02, Pounce.launch + 0.07) * (1 - take.rise(Pounce.land - 0.08, Pounce.land + 0.01))
        m.air += w * (CGFloat(air) - m.air)
        m.vertical += w * CGFloat(air * (Pounce.speed - gravity * (t - Pounce.launch)))
        // The rump goes from side to side, faster and faster, before it springs.
        let wiggle = take.span(Pounce.crouch + 0.4, Pounce.launch - 0.02, soft: 0.12)
        let swing = sin(2 * .pi * (4.5 * t + 1.6 * (t - Pounce.crouch) * (t - Pounce.crouch)))
        m.wobble += w * CGFloat(0.9 * wiggle * swing)
        m.lean += w * CGFloat(0.45 * wiggle * swing)
        m.gaze += w * (-0.6 - m.gaze)
        m.alert += w * (1 - m.alert)
    }

    private func pounce(_ take: Take, _ sk: inout Skeleton, _ face: inout Face) {
        let t = take.t
        let drop = take.length - 1.05
        let tau = t - Pounce.launch
        if tau > 0, tau < Pounce.flight { sk.moveAll(by: V(0, Pounce.speed * tau - 0.5 * gravity * tau * tau, 0)) }
        // It comes down with both forepaws on the mouse, puts its head
        // down to it, and stands up with the mouse in its mouth.
        let bite = take.span(Pounce.bite, Pounce.pick + 0.18, soft: 0.2)
        sk.tip(by: -0.16 * bite, shift: V(0.02, 0, 0) * bite)
        for (i, side) in [sk.shown, -sk.shown].enumerated() {
            let leg = sk.fore(side)
            let late = Pounce.stand + 0.16 * Float(i)
            let on = take.rise(Pounce.land - 0.1, Pounce.land + 0.02) * (1 - take.rise(late, late + 0.24))
            let hop = 0.05 * sin(.pi * take.rise(late, late + 0.24))
            let goal = Pounce.spot + V(-0.03 * Float(i), 0.042, side * 0.032)
            var posed = sk
            posed.foreleg(side, toe: mix3(sk.origin(leg.paw), goal, on) + V(0, hop, 0), pole: V(-1, 0.3, 0))
            sk.take([leg.arm, leg.elbow, leg.wrist, leg.paw], from: posed, by: ease(max(on, bite) / 0.3))
        }
        let watch = take.span(0.3, Pounce.launch, soft: 0.2)
        let carry = take.span(Pounce.pick + 0.1, drop + 0.5, soft: 0.3)
        let k = Shape.scale
        let lips = QuadrupedFigure.lips(.siamese) ?? V(0.2, -0.06, 0) * k
        sk.liftHead(by: V(0.03, -0.02, 0) * watch + V(-0.02, 0.03, 0) * carry)
        sk.turnHead(rz(-0.22 * watch - 0.55 * bite + 0.38 * carry))
        // The mouth goes down to the mouse as far as the neck allows.
        var down = Pounce.spot + V(-0.02, 0.075, 0) - sk.point(.head, lips)
        if simd_length(down) > 0.17 { down = simd_normalize(down) * 0.17 }
        sk.liftHead(by: down * bite)
        let let_go = take.span(drop - 0.06, drop + 0.3, soft: 0.1)
        face.jaw = 0.32 * take.span(Pounce.pick - 0.25, Pounce.pick + 0.05, soft: 0.1) + 0.13 * carry + 0.3 * let_go
        face.lids = mixf(face.lids, 0, max(watch, bite)) + 0.45 * carry * (1 - let_go)
        face.turn = UV(0, 0)
        // Tail high for the walk of honour that it would take if it could.
        sk.tail(mixedBy: carry) { u in (down: -2.75 - 0.9 * u + 0.12 * sin(t * 4 - 3 * u), side: 0.1 * u) }

        // The mouse: thrown in tumbling, pinned, carried, and let fall.
        let come = take.rise(0, 0.62)
        let left = (1 - come) * (1 - come)
        var at = Pounce.spot + V(0.8 * left, 0.16 * abs(sin(come * 2.6 * .pi)) * (1 - come), 0)
        var turn = ry(.pi) * rz(7 * left)
        // It hangs from the teeth by its neck, the cord lowest.
        let mouth = sk.point(.head, lips + V(0.012, -0.065, 0))
        let hung = sk.turn(.head) * rz(1.9)
        let held = take.rise(Pounce.pick - 0.07, Pounce.pick + 0.07)
        at = mix3(at, mouth, held)
        turn = Rotation(simd_slerp(simd_quatf(turn), simd_quatf(hung), held))
        let fall = t - drop
        if fall > 0 {
            // From the mouth to the ground, one bounce, and it lies still.
            let floor = Pounce.spot.y
            let first = sqrt(2 * max(0.001, mouth.y - floor) / gravity)
            var y = mouth.y - 0.5 * gravity * fall * fall
            if fall > first {
                let up = 0.36 * gravity * first, since = fall - first
                y = since < 2 * up / gravity ? floor + up * since - 0.5 * gravity * since * since : floor
            }
            let lying = ease(fall / (first + 0.12))
            at = V(mouth.x + 0.07 * lying, max(floor, y), mouth.z)
            turn = Rotation(simd_slerp(simd_quatf(hung), simd_quatf(rz(3.0)), lying))
        }
        let size = ease(t / 0.3) * ease((take.length - 0.1 - t) / 0.3)
        sk.put(Part.mouse, at: at, rot: turn, scale: size)
    }

    // MARK: Leaping at a feather

    private enum Leap {
        static let launch: Float = 1.85, height: Float = 0.5
        static var speed: Float { sqrt(2 * gravity * height) }
        static var flight: Float { 2 * speed / gravity }
        static var land: Float { launch + flight }
        static var hit: Float { launch + 0.5 * flight }
    }

    /// Where the feather is, how it leans and how large it is: floating
    /// down, struck, and whirled away to float down again.
    private func plume(_ take: Take) -> (at: V, lean: Float, size: Float) {
        func floating(_ t: Float) -> V { V(0.44 + 0.12 * sin(2.6 * t), 1.72 - 0.2 * t + 0.02 * cos(5.2 * t), 0) }
        let t = take.t
        if t < Leap.hit { return (floating(t), 0.55 * cos(2.6 * t), ease(t / 0.4)) }
        let since = t - Leap.hit
        let thrown = V(1.1, 1.25, 0) * ((1 - exp(-3.5 * since)) / 3.5)
        let drift = V(0.08 * sin(2.2 * since), -0.22 * since * since / (since + 0.4), 0)
        let lean = 0.55 * cos(2.6 * Leap.hit) - 9 * (1 - exp(-2.2 * since)) + 0.4 * sin(2.2 * since)
        return (floating(Leap.hit) + thrown + drift, lean, ease((take.length - 0.15 - t) / 0.5))
    }

    private func feather(_ take: Take, _ m: inout LiveMotion) {
        let t = take.t, w = CGFloat(take.w)
        let gathered = take.rise(1.0, 1.6) * (1 - take.rise(Leap.launch - 0.05, Leap.launch + 0.03))
        m.load += w * CGFloat(0.9 * gathered + 0.7 * pulse((t - Leap.land + 0.05) / 0.55))
        let air = take.rise(Leap.launch - 0.02, Leap.launch + 0.07) * (1 - take.rise(Leap.land - 0.08, Leap.land + 0.01))
        m.air += w * (CGFloat(air) - m.air)
        m.vertical += w * CGFloat(air * (Leap.speed - gravity * (t - Leap.launch)))
        m.gaze -= w * m.gaze
        m.alert += w * (1 - m.alert)
    }

    private func feather(_ take: Take, _ sk: inout Skeleton, _ face: inout Face) {
        let t = take.t
        let now = plume(take)
        let tau = t - Leap.launch
        if tau > 0, tau < Leap.flight {
            // Straight up, the body standing in the air at the top of it.
            let part = tau / Leap.flight
            sk.moveAll(
                by: V(0, Leap.speed * tau - 0.5 * gravity * tau * tau, 0), turn: rz(0.7 * sin(part * .pi)),
                about: sk.origin(.trunk))
        }
        // The paw on the viewer's side goes up through the feather.
        let side = sk.shown
        let leg = sk.fore(side)
        let swat = take.span(Leap.hit - 0.2, Leap.hit + 0.16, soft: 0.1)
        if swat > 0 {
            let through = take.rise(Leap.hit - 0.12, Leap.hit + 0.1)
            let goal = plume(take.at(min(t, Leap.hit))).at + V(-0.05 + 0.1 * through, -0.07 + 0.14 * through, side * 0.03)
            let toe = mix3(sk.origin(leg.paw), goal, swat)
            let along = simd_normalize(toe - sk.origin(leg.arm))
            var posed = sk
            posed.foreleg(
                side, toe: toe, hang: along,
                pole: continuedElbow(sk, side: side, wrist: toe - along * sk.rests[leg.wrist.rawValue]),
                paw: Skeleton.swing(from: V(0.07, -1, 0), to: along) * rz(-0.9 + 1.5 * through))
            sk.take([leg.arm, leg.elbow, leg.wrist, leg.paw], from: posed, by: ease(swat / 0.3))
        }
        // The head follows the feather all the way down and all the way off.
        let track = take.span(0.15, take.length - 0.35, soft: 0.3)
        let ahead = sk.turn(.head) * right3
        let to = now.at - sk.origin(.head)
        let wanted = atan2(to.y, max(0.05, to.x)) - atan2(ahead.y, ahead.x)
        sk.turnHead(rz(max(-0.5, min(1.0, wanted * 0.85)) * track))
        face.lids = mixf(face.lids, 0, track)
        face.turn = UV(0, 0)
        face.jaw = 0.25 * take.span(Leap.hit - 0.15, Leap.hit + 0.25, soft: 0.1)
        let twitch = take.span(0.6, Leap.launch, soft: 0.2)
        sk.swishTail { u in rot(up3, twitch * 0.5 * u * u * sin(t * 11 - 2 * u)) }
        sk.put(Part.feather, at: now.at, rot: sk.facingViewer * rz(now.lean * sk.shown), scale: now.size)
    }
}

/// What the simulation pulls things down with, in body heights a second each second.
private let gravity: Float = 13.4

extension Take {
    /// The same turn at another moment of it.
    fileprivate func at(_ seconds: Float) -> Take { Take(self, t: seconds) }
    private init(_ take: Take, t seconds: Float) {
        name = take.name; t = seconds; length = take.length; u = sat(seconds / max(0.0001, take.length))
        w = take.w; seed = take.seed
    }
}

// MARK: - Moving the body

extension Skeleton {
    /// Two poses mixed, bone by bone. The spare bones are not flown in
    /// from where they were hidden: they grow where they are wanted.
    fileprivate static func mixed(_ a: Skeleton, _ b: Skeleton, by w: Float) -> Skeleton {
        if w >= 0.9995 { return b }
        var out = b
        for i in out.joints.indices {
            let to = b.joints[i]
            if i >= Bone.prop0.rawValue, i <= Bone.prop23.rawValue {
                out.joints[i].x = to.x * w; out.joints[i].y = to.y * w; out.joints[i].z = to.z * w
            } else {
                out.joints[i] = between(a.joints[i], to, w)
            }
        }
        return out
    }

    /// One joint part of the way to another: its place along a line, its turn the short way round.
    fileprivate static func between(_ from: JointTransform, _ to: JointTransform, _ w: Float) -> JointTransform {
        func parts(_ j: JointTransform) -> (turn: simd_quatf, scale: V)? {
            let r = j.rotation
            let s = V(simd_length(r.columns.0), simd_length(r.columns.1), simd_length(r.columns.2))
            guard s.x > 1e-6, s.y > 1e-6, s.z > 1e-6 else { return nil }
            return (simd_quatf(Rotation(columns: (r.columns.0 / s.x, r.columns.1 / s.y, r.columns.2 / s.z))), s)
        }
        guard let p = parts(from), let q = parts(to) else { return w < 0.5 ? from : to }
        let r = Rotation(simd_slerp(p.turn, q.turn, w))
        let s = p.scale + (q.scale - p.scale) * w
        return JointTransform(
            x: V4(r.columns.0 * s.x, 0), y: V4(r.columns.1 * s.y, 0), z: V4(r.columns.2 * s.z, 0),
            origin: from.origin + (to.origin - from.origin) * w)
    }

    /// The side of the body the viewer sees: 1 for the near limbs, -1 for the far ones.
    fileprivate var shown: Float { toViewer.z < -0.01 ? -1 : 1 }

    /// Turn the head, with its ears, about the top of the neck.
    fileprivate mutating func turnHead(_ r: Rotation) {
        move([.head, .earL, .earR], turn: r, about: origin(.head))
    }
    /// Carry the head somewhere else. The neck goes with it.
    fileprivate mutating func liftHead(by shift: V) {
        move([.head, .earL, .earR], by: shift)
        lay(.neck, from: origin(.neck), to: origin(.head), stretched: true)
    }

    /// Tip the whole body about its hips: down onto the forehand, or up
    /// off it. The hind paws stay where they stand. The forelegs go with
    /// the body and want solving again.
    fileprivate mutating func tip(by angle: Float, shift: V = .zero) {
        guard angle != 0 || shift != .zero else { return }
        let before = self
        let hip = (origin(.thighL) + origin(.thighR)) * 0.5
        moveAll(by: shift, turn: rz(angle), about: hip)
        for bone in [Bone.shinL, .shinR, .footL, .footR] { joints[bone.rawValue] = before.joints[bone.rawValue] }
        for side: Float in [1, -1] { hindleg(side, hock: before.origin(hind(side).shin)) }
    }

    /// These bones from another pose of the same body, as far as `w`.
    fileprivate mutating func take(_ bones: [Bone], from other: Skeleton, by w: Float) {
        guard w > 0 else { return }
        for bone in bones {
            joints[bone.rawValue] = Skeleton.between(joints[bone.rawValue], other.joints[bone.rawValue], sat(w))
        }
    }

    fileprivate func fore(_ side: Float) -> (arm: Bone, elbow: Bone, wrist: Bone, paw: Bone) {
        side > 0 ? (.armL, .elbowL, .wristL, .handL) : (.armR, .elbowR, .wristR, .handR)
    }
    fileprivate func hind(_ side: Float) -> (thigh: Bone, calf: Bone, shin: Bone, paw: Bone) {
        side > 0 ? (.thighL, .calfL, .shinL, .footL) : (.thighR, .calfR, .shinR, .footR)
    }
    /// A front leg from its shoulder, wherever that now is, to a paw at
    /// `toe`. The last bone of it lies along `hang`.
    fileprivate mutating func foreleg(
        _ side: Float, toe: V, hang: V = V(0.07, -1, 0), pole: V = V(-1, 0.1, 0), paw: Rotation = eye3
    ) {
        let leg = fore(side)
        let last = rests[leg.wrist.rawValue]
        let along = simd_normalize(hang)
        let reach = limb(leg.arm, leg.elbow, from: origin(leg.arm), to: toe - along * last, pole: pole)
        lay(leg.wrist, from: reach.end, to: reach.end + along * last)
        put(leg.paw, at: reach.end + along * last, rot: paw)
    }
    /// A hind leg from its hip, wherever that now is, to a hock that has stayed.
    fileprivate mutating func hindleg(_ side: Float, hock: V) {
        let leg = hind(side)
        limb(leg.thigh, leg.calf, from: origin(leg.thigh), to: hock, pole: V(1, 0.2, 0))
    }

    /// The tail as the rig left it, each link turned further.
    fileprivate mutating func swishTail(_ extra: (Float) -> Rotation) {
        let link = simd_length(origin(.tail1) - origin(.tail0))
        var at = origin(.tail0)
        for (i, bone) in Bone.tail.enumerated() {
            let r = extra(Float(i) / Float(Bone.tail.count - 1)) * turn(bone)
            put(bone, at: at, rot: r)
            at += r * V(0, -link, 0)
        }
    }
    /// The tail laid out anew from where it leaves the body. Each link
    /// points `down` (0 is straight down, -π/2 straight back, -π straight
    /// up) and `side` (positive to the far side).
    fileprivate mutating func tail(mixedBy w: Float = 1, _ way: (Float) -> (down: Float, side: Float)) {
        let link = simd_length(origin(.tail1) - origin(.tail0))
        var at = origin(.tail0)
        for (i, bone) in Bone.tail.enumerated() {
            let a = way(Float(i) / Float(Bone.tail.count - 1))
            let wanted = simd_quatf(rz(a.down) * rx(a.side))
            let r = Rotation(simd_slerp(simd_quatf(turn(bone)), wanted, sat(w)))
            put(bone, at: at, rot: r)
            at += r * V(0, -link, 0)
        }
    }
}

// MARK: - Bones

/// The spare bones this cat uses, by what hangs on them.
private enum Part {
    static let jaw = Bone.prop0
    static let lidL = Bone.prop1, lidR = Bone.prop2
    /// The marks a cry makes in the air.
    static let marks: [Bone] = [.prop3, .prop4, .prop5, .prop6]
    static let mouse = Bone.prop7, feather = Bone.prop8
    static let cord: [Bone] = [.prop12, .prop13, .prop14]
}

// MARK: - The face

/// What the face is doing, apart from where the head is: how far the jaw
/// hangs open, how far the lids have come down, where the ears point.
private struct Face {
    /// The angle of the jaw, in radians.
    var jaw: Float = 0
    /// From 0, wide open, to 1, shut. At rest the lids are a little lowered.
    var lids: Float = 0.12
    /// Laid back and out along the skull, from 0 to 1.
    var flat: Float = 0
    /// Each ear turned about its own length, near and far: positive is outward.
    var turn = UV(0, 0)
    /// Each ear tipped, as a flick does: positive is back.
    var tip = UV(0, 0)

    /// The small life that is always there.
    static func alive(at t: Float, tired: Float) -> Face {
        var face = Face()
        // A blink now and then, never on a beat, and sometimes two together.
        let window: Float = 3.1
        let n = floor(t / window)
        let local = t - n * window
        let start = 0.25 + 2.2 * unitHash(Int(n), 3)
        var shut = pulse((local - start) / 0.19)
        if unitHash(Int(n), 5) > 0.7 { shut = max(shut, pulse((local - start - 0.3) / 0.17)) }
        face.lids = max(0.12 + 0.3 * tired, shut)
        // One ear at a time turns to listen to something behind it.
        let every: Float = 4.3
        let k = floor(t / every)
        let part = t - k * every
        let from = 0.4 + 2.4 * unitHash(Int(k), 9)
        let listen = ease((part - from) / 0.16) * ease((from + 0.9 - part) / 0.3)
        if unitHash(Int(k), 13) > 0.5 { face.turn.x = 0.9 * listen } else { face.turn.y = 0.9 * listen }
        return face
    }

    func mixed(with other: Face, by w: Float) -> Face {
        var out = self
        out.jaw = mixf(jaw, other.jaw, w)
        out.lids = mixf(lids, other.lids, w)
        out.flat = mixf(flat, other.flat, w)
        out.turn = mix2(turn, other.turn, w)
        out.tip = mix2(tip, other.tip, w)
        return out
    }

    /// Hang the jaw and the lids on the head, wherever it has got to, and
    /// turn the ears on it.
    func apply(to sk: inout Skeleton) {
        // Tuck the chin under the pads until they separate. Keep the
        // original hinge for a meow, yawn or the felt mouse.
        let closed = 1 - ease(jaw / 0.22)
        sk.attach(Part.jaw, to: .head, at: Shape.hinge + V(-0.014, 0.021, 0) * closed, rot: rz(-max(0, jaw)))
        for side: Float in [1, -1] {
            let eye = Shape.eye(side)
            FelinePortrait.poseLid(&sk, side > 0 ? Part.lidL : Part.lidR, at: FelinePortrait.anchor(.siamese, side, fallback: eye.at), axes: eye.axes, amount: lids)
            let ear: Bone = side > 0 ? .earL : .earR
            let head = sk.turn(.head)
            let twist = side > 0 ? turn.x : turn.y
            let tipped = (side > 0 ? tip.x : tip.y) + 1.0 * flat
            let length = sk.turn(ear) * Shape.earAxis(side)
            // Back along the skull, out to the side, and about its own length.
            let back = rot(head * front3, tipped) * rot(head * right3, side * 0.55 * flat)
            sk.swivel(ear, back * rot(length, -side * (twist + 0.6 * flat)))
        }
    }
}

/// One smooth bump from 0 to 1 and back, for `x` from 0 to 1.
private func pulse(_ x: Float) -> Float {
    guard x > 0, x < 1 else { return 0 }
    let s = sin(x * .pi)
    return s * s * (3 - 2 * s)
}

private func unitHash(_ a: Int, _ b: Int) -> Float {
    var h = UInt32(truncatingIfNeeded: a &* 374_761_393 &+ b &* 668_265_263)
    h = (h ^ (h >> 13)) &* 1_274_126_177
    return Float((h ^ (h >> 16)) & 0xffff) / 65535
}

/// Smooth noise from 0 to 1.
private func noise(_ x: Float, _ y: Float) -> Float {
    let x0 = floor(x), y0 = floor(y)
    let fx = x - x0, fy = y - y0
    let i = Int(x0), j = Int(y0)
    let u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy)
    let a = mixf(unitHash(i, j), unitHash(i + 1, j), u)
    let b = mixf(unitHash(i, j + 1), unitHash(i + 1, j + 1), u)
    return mixf(a, b, v)
}

/// From 0 at `a` to 1 at `b`, smoothly; `a` may be the larger.
private func ramp(_ a: Float, _ b: Float, _ x: Float) -> Float { ease((x - a) / (b - a)) }

// MARK: - Shapes

/// A closed shape made of rings along x: each has a top, a bottom and a
/// half width, and they are joined smoothly. A skull, a jaw, a toy mouse.
private struct Loft {
    typealias Ring = (x: Float, top: Float, bottom: Float, half: Float)
    let rings: [Ring]
    /// How square the rings are: 2 is an ellipse.
    var power: Float = 2.3

    func scaled(by k: Float) -> Loft {
        Loft(rings: rings.map { ($0.x * k, $0.top * k, $0.bottom * k, $0.half * k) }, power: power)
    }

    func ring(_ s: Float) -> Ring {
        let f = sat(s) * Float(rings.count - 1)
        let i = min(rings.count - 2, Int(f))
        let t = f - Float(i)
        let a = rings[max(0, i - 1)], b = rings[i], c = rings[i + 1], d = rings[min(rings.count - 1, i + 2)]
        func through(_ p0: Float, _ p1: Float, _ p2: Float, _ p3: Float) -> Float {
            let linear = (p2 - p0) * t
            let square = (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
            let cube = (3 * p1 - p0 - 3 * p2 + p3) * t * t * t
            return 0.5 * (2 * p1 + linear + square + cube)
        }
        return (
            through(a.x, b.x, c.x, d.x), through(a.top, b.top, c.top, d.top),
            through(a.bottom, b.bottom, c.bottom, d.bottom), max(0, through(a.half, b.half, c.half, d.half))
        )
    }

    /// A point of the surface: `s` from 0 to 1 along it, `theta` around it
    /// from the top (0) to the bottom (±π), the near side being positive.
    func point(_ s: Float, _ theta: Float) -> V {
        let r = ring(s)
        let c = cos(theta), z = sin(theta)
        let e = 2 / power
        let y = (c < 0 ? -1 : 1) * pow(abs(c), e), w = (z < 0 ? -1 : 1) * pow(abs(z), e)
        return V(r.x, 0.5 * (r.top + r.bottom) + 0.5 * max(0, r.top - r.bottom) * y, r.half * w)
    }

    func add(to mesh: inout Skin, _ bone: Bone, page: Int, cell: Cell, rows: Int, sides: Int, gloss: Float = 0) {
        var points = [(p: V, n: V, uv: UV?)]()
        var triangles = [UInt32]()
        let ds = 0.5 / Float(rows), dt = 0.5 * Float.pi / Float(sides)
        for j in 0...rows {
            let s = Float(j) / Float(rows)
            let middle = ring(s)
            let axis = V(middle.x, 0.5 * (middle.top + middle.bottom), 0)
            for i in 0...sides {
                let f = Float(i) / Float(sides)
                let theta = (f * 2 - 1) * Float.pi
                let p = point(s, theta)
                let along = point(min(1, s + ds), theta) - point(max(0, s - ds), theta)
                let around = point(s, theta + dt) - point(s, theta - dt)
                var n = simd_cross(around, along)
                if simd_length_squared(n) < 1e-14 { n = V(s < 0.5 ? -1 : 1, 0, 0) }
                if simd_dot(n, p - axis) < 0 { n = -n }
                points.append((p, n, cell.uv(f, s)))
                if j < rows, i < sides {
                    let a = UInt32(j * (sides + 1) + i), b = a + 1, c = a + UInt32(sides + 1), d = c + 1
                    triangles += [a, b, c, b, d, c]
                }
            }
        }
        mesh.add(bone, Paint(page, 0, 0, gloss: gloss), points: points, triangles: triangles)
    }
}

extension Skin {
    /// Part of a sphere: everything within `angle` of the +z axis of `rot`.
    /// An eyelid.
    fileprivate mutating func dome(
        _ bone: Bone, _ paint: Paint, at centre: V, radius: Float, angle: Float, rot: Rotation, rings: Int = 7,
        sides: Int = 16
    ) {
        var points = [(p: V, n: V, uv: UV?)]()
        var triangles = [UInt32]()
        for j in 0...rings {
            let polar = angle * Float(j) / Float(rings)
            for i in 0..<sides {
                let around = Float(i) / Float(sides) * 2 * Float.pi
                let unit = rot * V(sin(polar) * cos(around), sin(polar) * sin(around), cos(polar))
                points.append((centre + unit * radius, unit, nil))
                if j < rings {
                    let a = UInt32(j * sides + i), b = UInt32(j * sides + (i + 1) % sides), n = UInt32(sides)
                    triangles += [a, b, a + n, b, b + n, a + n]
                }
            }
        }
        add(bone, paint, points: points, triangles: triangles)
    }
}

private enum Shape {
    /// The skull and the upper jaw, in the axes of the head bone: x to the
    /// nose, y up, from the point behind the ear where the neck ends.
    /// The head is drawn a little larger than it was photographed: it is
    /// what a glance at so small a cat goes to.
    static let scale: Float = 1.1
    static let head = Loft(rings: [
        (-0.052, 0.026, 0.026, 0), (-0.042, 0.064, -0.014, 0.048), (-0.016, 0.090, -0.048, 0.076),
        (0.020, 0.102, -0.066, 0.090), (0.055, 0.100, -0.070, 0.092), (0.088, 0.088, -0.064, 0.084),
        (0.116, 0.070, -0.052, 0.070), (0.142, 0.050, -0.037, 0.052), (0.166, 0.032, -0.034, 0.040),
        (0.184, 0.018, -0.031, 0.030), (0.194, 0.004, -0.025, 0.017), (0.198, -0.012, -0.012, 0),
    ]).scaled(by: scale)
    /// The lower jaw, from its hinge.
    static let jaw = Loft(rings: [
        (-0.026, -0.008, -0.008, 0), (-0.016, 0.004, -0.020, 0.030), (0.014, 0.008, -0.024, 0.040),
        (0.044, 0.008, -0.022, 0.036), (0.066, 0.007, -0.018, 0.029), (0.078, 0.004, -0.012, 0.020),
        (0.084, -0.004, -0.004, 0),
    ]).scaled(by: scale)
    static let hinge = V(0.090, -0.036, 0) * scale

    static let eyeRadius: Float = 0.022 * scale
    /// How far the lids lean, the outer corner of the eye being the higher.
    static let slant: Float = 0.3
    /// Where an eye is and the way it looks: its z axis out through the pupil.
    static func eye(_ side: Float) -> (at: V, axes: Rotation) {
        let gaze = simd_normalize(V(0.80, 0.10, side * 0.60))
        let across = simd_normalize(simd_cross(up3, gaze))
        return (V(0.153, 0.046, side * 0.0695), Rotation(columns: (across, simd_cross(gaze, across), gaze)))
    }

    // MARK: Ears

    /// The rig holds an ear bone like this on the skull when nothing moves it.
    private static func earRest(_ side: Float) -> Rotation {
        rz(0.068 * side) * rx(side * 0.331) * ry(-0.23 * side)
    }
    /// Where the rig puts the ear bone, in the axes of the head.
    private static func earRoot(_ side: Float) -> V { V(0.060, 0.050, side * 0.057) }
    /// The length of the ear, from the skull to its tip, in the axes of the head.
    private static func earUp(_ side: Float) -> V { simd_normalize(V(-0.10, 1, side * 0.46)) }
    /// The same in the axes of the ear bone, to turn the ear about.
    static func earAxis(_ side: Float) -> V { earRest(side).transpose * earUp(side) }

    /// A tall scoop of an ear, open to the front and a little outward:
    /// dark fur behind, bare skin inside.
    static func ear(to mesh: inout Skin, _ side: Float, page: Int) {
        let bone: Bone = side > 0 ? .earL : .earR
        let toBone = earRest(side).transpose
        let up = earUp(side)
        var open = simd_normalize(V(0.80, 0, side * 0.60))
        open = simd_normalize(open - simd_dot(open, up) * up)
        // From the edge on the crown to the edge down the side of the head.
        let across = simd_cross(open, up) * side
        let base = V(0.024, 0.078, side * 0.060) * scale - earRoot(side)
        let height = 0.150 * scale, half = 0.068 * scale
        let columns = 8, rows = 11
        for inner in [true, false] {
            var points = [(p: V, n: V, uv: UV?)]()
            var triangles = [UInt32]()
            let cell = inner ? Atlas.earInside : Atlas.earBehind
            for j in 0...rows {
                let v = -0.22 + 1.22 * Float(j) / Float(rows)
                let width = half * (1 - pow(sat(v), 1.5)) * (v < 0 ? 1 + 0.2 * v : 1)
                for i in 0...columns {
                    let u = Float(i) / Float(columns) * 2 - 1
                    let hollow = (1 - u * u)
                    // The middle lies back and the tip curls a little forward.
                    var p = base + up * (v * height) + across * (u * width)
                    p -= open * (0.42 * width * hollow - 0.012 * v * v)
                    var n = open + across * (0.8 * u)
                    if !inner {
                        p -= open * (0.011 * hollow * sqrt(max(0, 1 - sat(v))) + 0.0015)
                        n = -open + across * (0.9 * u)
                    }
                    points.append((toBone * p, toBone * simd_normalize(n), cell.uv(0.5 + 0.5 * u, 1 - sat(v))))
                    if j < rows, i < columns {
                        let a = UInt32(j * (columns + 1) + i), b = a + 1, c = a + UInt32(columns + 1), d = c + 1
                        triangles += [a, b, c, b, d, c]
                    }
                }
            }
            mesh.add(bone, Paint(page, 0, 0), points: points, triangles: triangles)
        }
    }
}

// MARK: - The painted page

/// A place on the page, in pixels from its top left corner.
private struct Cell {
    let x, y, w, h: Int
    func uv(_ fx: Float, _ fy: Float) -> UV {
        UV(Float(x) + fx * Float(w), Float(y) + fy * Float(h)) / Float(Atlas.size)
    }
    var middle: UV { uv(0.5, 0.5) }
    var half: UV { UV(Float(w), Float(h)) / Float(2 * Atlas.size) }
}

private enum Tint: Int {
    case leather, liner, whisker, tongue, felt, pink
    var color: V {
        switch self {
        case .felt: V(0.60, 0.63, 0.70)
        case .pink: V(0.98, 0.56, 0.64)
        case .leather: V(0.13, 0.085, 0.075)
        case .liner: V(0.15, 0.095, 0.08)
        case .whisker: V(0.99, 0.98, 0.95)
        case .tongue: V(0.86, 0.47, 0.50)
        }
    }
}

/// One page holds everything painted for this cat: the unwrapped skull and
/// jaw, the ears, an iris, flat colours, and below them the cut-out
/// pictures.
private enum Atlas {
    static let size = 512
    static let head = Cell(x: 8, y: 8, w: 256, h: 176)
    static let jaw = Cell(x: 280, y: 8, w: 96, h: 48)
    static let iris = Cell(x: 392, y: 8, w: 64, h: 64)
    static let earInside = Cell(x: 280, y: 80, w: 64, h: 96)
    static let earBehind = Cell(x: 360, y: 80, w: 64, h: 96)
    static let mark = Cell(x: 8, y: 240, w: 48, h: 96)
    static let feather = Cell(x: 80, y: 240, w: 60, h: 160)
    /// Flat colours, in a row.
    static func swatch(_ tint: Tint, on page: Int, gloss: Float = 0, glow: Float = 0) -> Paint {
        let at = Cell(x: 8 + 24 * tint.rawValue, y: 204, w: 16, h: 16).middle
        return Paint(page, at.x, at.y, gloss: gloss, glow: glow)
    }

    static let cream = V(0.875, 0.79, 0.705)
    static let fawn = V(0.66, 0.52, 0.42)
    static let seal = V(0.33, 0.215, 0.165)
    static let deep = V(0.17, 0.105, 0.085)

    /// From the pale coat through fawn to the dark of the points.
    static func coat(_ dark: Float) -> V {
        let d = sat(dark)
        return d < 0.5 ? mix3(cream, fawn, d / 0.5) : mix3(fawn, seal, (d - 0.5) / 0.5)
    }

    static func skull(_ place: V, _ theta: Float) -> V {
        let p = place / Shape.scale
        let side = abs(p.z)
        let grain = noise(theta * 34, p.x * 70) - 0.5
        let fine = noise(theta * 90, p.x * 160) - 0.5
        let eye = Shape.eye(1).at / Shape.scale
        let toEye = simd_length(V(p.x, p.y, side) - eye)
        let aroundEye = 1 - ramp(0.03, 0.085, toEye)
        let muzzle = ramp(0.088, 0.142, p.x)
        // Up the forehead between the eyes, and thinner to the ears.
        let blaze = (1 - ramp(0.022, 0.075, side)) * ramp(-0.02, 0.07, p.x) * ramp(-0.01, 0.05, p.y) * 0.82
        let crown = ramp(0.03, 0.09, p.y) * ramp(-0.04, 0.02, p.x) * 0.5
        let cheek = ramp(0.04, 0.12, p.x) * 0.42
        var dark = max(max(muzzle, aroundEye), max(blaze, max(crown, cheek)))
        dark = sat(dark + 0.22 * grain * (0.3 + dark))
        var c = coat(dark)
        c = mix3(c, deep, 0.75 * ramp(0.150, 0.194, p.x))
        c = mix3(c, deep, 0.6 * (1 - ramp(0.022, 0.034, toEye)))
        // Under the lip is the inside of the mouth.
        let under = ramp(2.72, 2.95, abs(theta)) * ramp(0.104, 0.120, p.x) * ramp(0.178, 0.160, p.x)
        c = mix3(c, V(0.36, 0.13, 0.14), under)
        return c * (1 + 0.10 * fine + 0.06 * grain)
    }

    static func chin(_ place: V, _ theta: Float) -> V {
        let p = place / Shape.scale
        let grain = noise(theta * 20, p.x * 90) - 0.5
        var c = mix3(seal, deep, 0.35 + 0.3 * ramp(0.03, 0.085, p.x))
        c = c * (1 + 0.16 * grain)
        // The tongue lies along the top.
        let top = 1 - ramp(0.5, 0.95, abs(theta))
        return mix3(c, Tint.tongue.color, top * ramp(-0.012, 0.0, p.x) * ramp(0.074, 0.062, p.x))
    }

    static func page() -> CGImage? {
        paintPage(width: size, height: size) { c in
            guard let memory = c.data else { return }
            let bytes = memory.bindMemory(to: UInt8.self, capacity: size * size * 4)
            let row = c.bytesPerRow
            func set(_ x: Int, _ y: Int, _ color: V) {
                guard x >= 0, y >= 0, x < size, y < size else { return }
                let at = y * row + x * 4
                bytes[at] = UInt8(sat(color.x) * 255)
                bytes[at + 1] = UInt8(sat(color.y) * 255)
                bytes[at + 2] = UInt8(sat(color.z) * 255)
                bytes[at + 3] = 255
            }
            /// Fill a cell, and a margin about it with the colours of its edge.
            func fill(_ cell: Cell, margin: Int = 6, _ color: (Float, Float) -> V) {
                for y in (cell.y - margin)..<(cell.y + cell.h + margin) {
                    let fy = sat((Float(y - cell.y) + 0.5) / Float(cell.h))
                    for x in (cell.x - margin)..<(cell.x + cell.w + margin) {
                        let fx = sat((Float(x - cell.x) + 0.5) / Float(cell.w))
                        set(x, y, color(fx, fy))
                    }
                }
            }
            fill(head) { fx, fy in
                let theta = (fx * 2 - 1) * Float.pi
                return skull(Shape.head.point(fy, theta), theta)
            }
            fill(jaw) { fx, fy in
                let theta = (fx * 2 - 1) * Float.pi
                return chin(Shape.jaw.point(fy, theta), theta)
            }
            fill(iris) { fx, fy in
                let p = UV(fx * 2 - 1, 1 - fy * 2)
                let r = simd_length(p)
                // Deep blue at the rim, paler round the pupil, with rays.
                let rays = noise(atan2(p.y, p.x) * 9, r * 3) - 0.5
                var c = mix3(V(0.40, 0.59, 0.70), V(0.12, 0.29, 0.43), ramp(0.18, 0.8, r + 0.12 * rays))
                c = mix3(c, V(0.03, 0.07, 0.16), ramp(0.78, 0.98, r))
                // The pupil, upright, and the light it catches.
                let pupil = simd_length(p * UV(1 / 0.17, 1 / 0.30))
                c = mix3(V(0.01, 0.01, 0.02), c, ramp(0.85, 1.1, pupil))
                let glint = simd_length(p - UV(-0.13, 0.2))
                return mix3(V(1, 1, 1), c, ramp(0.07, 0.13, glint))
            }
            fill(earInside) { fx, fy in
                // From the tip (top of the cell) down to the skull.
                let u = abs(fx * 2 - 1), v = 1 - fy
                let rim = ramp(0.45, 1.0, u) * 0.8 + 0.35 * ramp(0.55, 1, v)
                let skin = mix3(V(0.66, 0.47, 0.44), V(0.43, 0.29, 0.26), sat(rim))
                var c = mix3(skin, seal, ramp(0.72, 1, u))
                // Pale hair grows up from the base of it.
                let hair = noise(fx * 26, fy * 5)
                let tuft = ramp(0.62, 0.3, v + 0.25 * u) * ramp(0.38, 0.75, hair) * 0.75
                c = mix3(c, V(0.90, 0.83, 0.74), tuft * (1 - ramp(0.6, 0.95, u)))
                return c
            }
            fill(earBehind) { fx, fy in
                let grain = noise(fx * 30, fy * 12) - 0.5
                return mix3(seal, deep, 0.45 + 0.3 * (1 - fy)) * (1 + 0.22 * grain)
            }
            for tint in [Tint.leather, .liner, .whisker, .tongue, .felt, .pink] {
                fill(Cell(x: 8 + 24 * tint.rawValue, y: 204, w: 16, h: 16), margin: 3) { _, _ in tint.color }
            }
            // A feather off a toy, too bright to lose sight of.
            func ink(_ color: V) -> CGColor {
                CGColor(srgbRed: CGFloat(color.x), green: CGFloat(color.y), blue: CGFloat(color.z), alpha: 1)
            }
            let middle = CGFloat(feather.x) + CGFloat(feather.w) / 2
            let top = CGFloat(feather.y), tall = CGFloat(feather.h)
            let vane = CGMutablePath()
            vane.move(to: CGPoint(x: middle, y: top + 4))
            vane.addCurve(
                to: CGPoint(x: middle + 4, y: top + tall * 0.8), control1: CGPoint(x: middle + 34, y: top + tall * 0.2),
                control2: CGPoint(x: middle + 26, y: top + tall * 0.7))
            vane.addLine(to: CGPoint(x: middle - 4, y: top + tall * 0.8))
            vane.addCurve(
                to: CGPoint(x: middle, y: top + 4), control1: CGPoint(x: middle - 26, y: top + tall * 0.7),
                control2: CGPoint(x: middle - 34, y: top + tall * 0.2))
            c.addPath(vane)
            c.setFillColor(ink(V(1.0, 0.36, 0.14)))
            c.fillPath()
            c.saveGState()
            c.addPath(vane)
            c.clip()
            c.setFillColor(ink(V(1.0, 0.72, 0.2)))
            c.fill(CGRect(x: middle - 30, y: top, width: 60, height: tall * 0.26))
            c.setStrokeColor(ink(V(0.62, 0.13, 0.08)))
            c.setLineWidth(1.6)
            for i in 0..<11 {
                let y = top + 10 + CGFloat(i) * tall * 0.07
                for sign: CGFloat in [1, -1] {
                    c.move(to: CGPoint(x: middle, y: y + 14))
                    c.addLine(to: CGPoint(x: middle + sign * 30, y: y - 4))
                }
            }
            c.strokePath()
            c.restoreGState()
            c.addPath(vane)
            c.setStrokeColor(ink(V(0.45, 0.08, 0.05)))
            c.setLineWidth(2.5)
            c.strokePath()
            c.setLineCap(.round)
            c.setStrokeColor(ink(V(0.99, 0.95, 0.86)))
            c.setLineWidth(3.5)
            c.move(to: CGPoint(x: middle, y: top + 10))
            c.addLine(to: CGPoint(x: middle, y: top + tall - 5))
            c.strokePath()
            // A mark of sound: one bow, pale with a dark edge so that it
            // shows on any desktop.
            let bow = CGMutablePath()
            bow.addArc(
                center: CGPoint(x: mark.x - 34, y: mark.y + mark.h / 2), radius: 68, startAngle: -0.6, endAngle: 0.6,
                clockwise: false)
            c.setLineCap(.round)
            for (width, color) in [(13.0, deep), (6.5, V(1, 0.97, 0.9))] {
                c.setStrokeColor(ink(color))
                c.setLineWidth(width)
                c.addPath(bow)
                c.strokePath()
            }
        }
    }
}

// MARK: - Personal prop work
extension SiameseCast {
    private static let individualityColors = Swatches([
        0xE6C992, 0x426B73, 0x70AEB3, 0x628A41, 0xAC753E, 0xF3EFE0, 0x4D392C, 0xCF7861,
        0xC59A48, 0xF0D68D, 0x805B27, 0x24272A, 0xC9C9BD, 0x6D7173, 0xEEE0B9, 0x3A3327,
    ])
    func pages() -> [CGImage] {
        let own = individualityBasePages() + [Self.individualityColors.page()].compactMap { $0 }
        if let figure = QuadrupedFigure.loaded(.siamese) { return own + [figure.page] }
        return own + FelinePortrait.pages(.siamese) + QuadrupedFinish.pages(.siamese)
    }
    /// Keep the face details together, including the lids and whiskers already fitted.
    private func individualityLook(_ sk: inout Skeleton, pitch: Float, yaw: Float = 0, w: Float) {
        sk.move(
            [.head, .earL, .earR, .prop0, .prop1, .prop2], turn: ry(yaw * w) * rz(pitch * w), about: sk.origin(.head))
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

        AnimalKeepsakes.bell(&mesh, base: .prop9, button: .prop10, spring: .prop15,
            paints: (8...13).map { ink($0, gloss: $0 == 8 ? 0.72 : 0.82) })
        mesh.lathe(
            .prop11, ink(2), rot: rx(.pi / 2),
            profile: [(-0.002, 0.06), (-0.002, 0.065), (0.002, 0.065), (0.002, 0.06)], sides: 24)

    }
    private func finishIndividuality(_ sk: inout Skeleton, _ m: LiveMotion) {
        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let u = a.u
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        guard a.name == "serviceBell" else { return }
        let work = a.during(0.05, 0.94, soft: 0.10)
        let base = V(0.47, 0, side * 0.09)
        var hit: Float = 0, ringAge: Float = 2
        for at: Float in [0.26, 0.49, 0.69] {
            let tau = u - at
            hit += max(0, 1 - abs(tau) / 0.055)
            if tau >= 0 { ringAge = min(ringAge, tau) }
        }
        let press = ease(sat(hit))
        sk.put(.prop9, at: base, scale: work * w)
        sk.put(.prop10, at: base + V(0, (0.081 - 0.018 * press) * work * w, 0), scale: work * w)
        sk.put(.prop15, at: base + V(0, 0.079 * work * w, 0), scale: V(1, 1 - 0.75 * press, 1) * work * w)
        let button = base + V(0, (0.116 - 0.018 * press) * work * w - 0.002 * press, 0)
        AnimalKeepsakes.paw(&sk, actor: .siamese, near: near, contact: button,
            lift: 0.075 * (1 - press), amount: work * w, pitch: -0.30 * press)
        individualityLook(&sk, pitch: -0.24 * work + 0.14 * press, yaw: 0.20 * sin(a.t * 3) * (1 - press), w: w)
        let sound = ease((0.16 - ringAge) / 0.16) * ease(ringAge / 0.015)
        if sound > 0.0001 {
            sk.put(
                .prop11, at: base + V(0, 0.16 + ringAge * 0.6, 0),
                scale: (0.8 + ringAge * 4) * sound * work * w)
        }

    }
}
