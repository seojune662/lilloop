import CoreGraphics
import Foundation
import LoopCore
import simd

/// The tuxedo cat: what it has besides the rig it shares, and how each of its
/// turns (LoopCore/Antics/Tuxedo.swift) looks. See Cast.swift.
///
/// Its rig is `Quadruped`. The head and the ears the rig lofts from two small
/// photographs are taken away and made again here: a skull with cheeks and a
/// muzzle, eyes that shine, lids that close over them, pupils that open, a
/// jaw, a tongue, whiskers, cupped ears, and the white shirt front.
struct TuxedoCast: CastMember {
    private func individualityBasePages() -> [CGImage] { [Coat.page(), Kit.page(), Shirt.page()].compactMap { $0 } }

    var grade: Grade {
        Grade(rim: V4(0.36, 0.41, 0.50, 1), light: V4(2.4, 1.5, 1.7, 1.2), tone: V4(1.05, 1, 0, 1.1))
    }

    func tune(_ study: inout Quadruped.Study) {
        QuadrupedFigure.tune(.tuxedo, &study)
    }

    func build(_ mesh: inout Skin, paint: Int) {
        if let figure = QuadrupedFigure.loaded(.tuxedo) {
            // Tripo's cat, whole, on the rig: the box of its turn is ours.
            buildIndividuality(&mesh, page: paint + 3)
            QuadrupedFigure.bind(&mesh, figure, page: paint + 4)
            // Its own whiskers were folded into the face: thin drawn ones
            // from the pads instead, which twitch as the cat's do.
            Self.whiskers(&mesh, ink: Kit(page: paint + 1))
            AnimalContact.record(
                mesh, actor: .tuxedo, bones: [.head, Part.whiskL, Part.whiskR, .armL, .armR, .elbowL, .elbowR])
            return
        }
        let ink = Kit(page: paint + 1)
        mesh.remove([.head, .earL, .earR])
        // The skull is one skin over everything, painted on its own page.
        blob(
            &mesh, .head, Paint(paint, 0.5, 0.5, gloss: 0.1), centre: Skull.centre, rows: 26, sides: 38,
            margin: Coat.margin, reach: Skull.reach)
        AnimalCoat.grow(&mesh, actor: .tuxedo, bones: [.head], photographicOnly: false)
        FelinePortrait.fur(&mesh, actor: .tuxedo, page: paint + 4)
        FelinePortrait.paws(&mesh, actor: .tuxedo, page: paint + 7)
        mesh.ball(.head, ink.nose, at: V(0.2165, 0.018, 0), radii: V(0.0075, 0.0072, 0.0115), rings: 6, sides: 10)
        for side: Float in [1, -1] {
            let near = side > 0
            let eye = Skull.eye(side)
            FelinePortrait.eye(&mesh, actor: .tuxedo, page: paint + 4, side: side, at: eye.at, axes: eye.axes)
            FelinePortrait.lid(&mesh, actor: .tuxedo, page: paint + 4, bone: near ? Part.lidL : Part.lidR, side: side)
            FelinePortrait.lid(&mesh, actor: .tuxedo, page: paint + 4, bone: near ? Part.underL : Part.underR, side: side)
            FelinePortrait.pupil(&mesh, near ? Part.pupilL : Part.pupilR, paint: ink.pupil, radii: UV(0.006, 0.010))
            if !FelinePortrait.pinna(&mesh, actor: .tuxedo, page: paint + 4, side: side) {
                ear(&mesh, near ? .earL : .earR, side: side, outer: ink.fur, inner: ink.earInside, tuft: ink.tuft)
            }
            // Whiskers: four to a side, each bent once, and two over the eye.
            Self.whiskers(&mesh, ink: ink, side: side)
            for k in 0..<2 {
                let root = eye.at + V(0.004, 0.019, side * 0.004) + V(-0.008 * Float(k), 0.003, 0)
                let tip = root + V(0.006 - 0.012 * Float(k), 0.030, side * 0.020)
                mesh.rod(.head, ink.whisker, from: root, to: tip, radius: 0.00065, end: 0.0002, rounded: false, sides: 5)
            }
        }
        // The jaw hangs from a hinge under the cheeks. The bed of the mouth is inside it.
        mesh.ball(Part.jaw, ink.white, at: Skull.chin.c, radii: Skull.chin.r, rings: 8, sides: 14)
        mesh.ball(
            Part.jaw, ink.mouth, at: Skull.chin.c + V(-0.004, 0.006, 0), radii: Skull.chin.r * V(0.84, 0.8, 0.8), rings: 6,
            sides: 12)
        mesh.ball(Part.tongue, ink.tongue, at: V(0.014, 0, 0), radii: V(0.019, 0.0042, 0.0105), rings: 6, sides: 12)
        // The shirt front: down the throat and over the chest, as far as between the forelegs.
        let shirtStart = mesh.indices.count
        Shirt.build(&mesh, page: paint + 2)
        AnimalCoat.grow(&mesh, actor: .tuxedo, bones: [.neck], from: shirtStart, photographicOnly: false)
    
        buildIndividuality(&mesh, page: paint + 3)
        QuadrupedFinish.limbs(&mesh, actor: .tuxedo, page: paint + 7)
        QuadrupedFinish.compact(&mesh)
        AnimalContact.record(mesh, actor: .tuxedo,
            bones: [.head, Part.jaw, Part.whiskL, Part.whiskR, .armL, .armR, .elbowL, .elbowR])
    }

    /// Four whiskers to a side from the pad, each bent once.
    private static func whiskers(_ mesh: inout Skin, ink: Kit, side: Float? = nil) {
        for side in side.map { [$0] } ?? [1, -1] {
            let whisker = side > 0 ? Part.whiskL : Part.whiskR
            for (k, lift) in ([0.34, 0.12, -0.10, -0.30] as [Float]).enumerated() {
                let root = V(0, 0.006 - 0.004 * Float(k), 0)
                let out = simd_normalize(V(-0.25, lift, side))
                let length: Float = 0.105 + 0.02 * sin(Float(k) * 1.9 + 1)
                let middle = root + out * (0.55 * length)
                let tip = root + out * length + V(-0.012, -0.012, 0)
                mesh.rod(whisker, ink.whisker, from: root, to: middle, radius: 0.00050, end: 0.00028, rounded: false, sides: 5)
                mesh.rod(whisker, ink.whisker, from: middle, to: tip, radius: 0.00028, end: 0.00010, rounded: false, sides: 5)
            }
        }
    }

    func direct(_ m: inout LiveMotion) {
        guard let take = Take(m) else { return }
        let w = CGFloat(take.w), right = m.facesRight
        /// Down on its haunches, and round toward the viewer (+) or away from them.
        func sit(_ amount: Float) { m.sit += w * CGFloat(amount) * (1 - m.sit) }
        func swing(_ angle: Float) { m.heading += w * CGFloat(right ? angle : -angle) }
        switch take.name {
        case "startle":
            let jump = Leap.startle
            m.load += w * CGFloat(0.45 * take.span(0, jump.start + 0.02, soft: 0.05) + 0.8 * jump.give(take.t))
        case "huff":
            let now = Huff(take)
            sit(now.down)
            swing(-1.15 * now.away)
        case "groom":
            sit(Groom(take).up)
        case "nod":
            let now = Nod(take)
            sit(now.down)
            m.load -= w * CGFloat(0.1 * now.jolt)
        case "zoomies":
            let now = Zoom(take)
            m.pace += w * CGFloat(now.run) * (1 - m.pace)
            m.speed += w * CGFloat(now.run) * (2.45 - m.speed)
            m.stride += w * CGFloat(now.phase)
            m.lean += w * CGFloat(now.lean)
            m.load += w * CGFloat(now.crouch)
            m.wobble += w * CGFloat(now.wiggle)
        case "chatter":
            let now = Chatter(take)
            m.load += w * CGFloat(0.22 * now.stalk)
            m.wobble += w * CGFloat(0.22 * sin(2 * .pi * 4.5 * take.t) * now.wiggle)
        case "bow":
            swing(0.6 * Bow(take).turn)
        case "softshoe":
            let now = Shuffle(take)
            swing(0.6 * now.on)
            m.load += w * CGFloat(0.35 * now.give)
        case "crab":
            let now = Crab(take)
            swing(0.95 * now.frame)
            m.load += w * CGFloat(0.3 * now.give)
        default: break
        }
    }

    func finish(_ sk: inout Skeleton, _ m: LiveMotion) {
        defer { finishIndividuality(&sk, m) }
        var face = Mien.idle(m)
        if let take = Take(m) {
            switch take.name {
            case "startle": startle(&sk, take, &face)
            case "huff": huff(&sk, take, &face)
            case "groom": groom(&sk, take, &face)
            case "nod": nod(&sk, take, &face)
            case "zoomies": zoomies(&sk, take, &face)
            case "chatter": chatter(&sk, take, &face)
            case "bow": bow(&sk, take, &face)
            case "softshoe": softshoe(&sk, take, &face)
            case "crab": crab(&sk, take, &face)
            default: break
            }
        }
        dress(&sk, face)
        if Take(m)?.name == "bow" {
            for leg in Leg.all where leg.front {
                AnimalContact.clearJoint(&sk, actor: .tuxedo, upper: leg.upper, lower: leg.lower, end: leg.end)
            }
            let faceBones: [Bone] = [Part.jaw, Part.tongue, Part.whiskL, Part.whiskR,
                Part.lidL, Part.lidR, Part.underL, Part.underR, Part.pupilL, Part.pupilR]
            let low = AnimalContact.minimum(sk, actor: .tuxedo, bones: [.head, Part.jaw, Part.whiskL, Part.whiskR])
            if low < 0.002 {
                sk.move(Anatomy.skull + faceBones, by: V(0, 0.002 - low, 0))
                sk.lay(.neck, from: sk.origin(.neck), to: sk.origin(.head), stretched: true)
            }
        }
    }
}

// MARK: - Turns

/// A jump straight up: when it leaves the ground and how high the soles go.
private struct Leap {
    static let gravity: Float = 13.4
    static let startle = Leap(start: 0.11, height: 0.5)
    let start: Float, height: Float
    var speed: Float { (2 * Leap.gravity * height).squareRoot() }
    var flight: Float { 2 * speed / Leap.gravity }
    var lands: Float { start + flight }
    func y(_ t: Float) -> Float {
        let a = t - start
        return a > 0 && a < flight ? speed * a - 0.5 * Leap.gravity * a * a : 0
    }
    /// From 0 on the ground to 1 at the top and back.
    func top(_ t: Float) -> Float {
        let a = (t - start) / flight
        return a > 0 && a < 1 ? pow(sin(.pi * a), 2) : 0
    }
    /// What the legs take up at the landing: quickly down, slowly back.
    func give(_ t: Float) -> Float {
        let a = (t - lands) / 0.07
        return a > 0 ? a * exp(1 - a) : 0
    }
}

private struct Huff {
    let down, away, sulk, peek, toss: Float
    init(_ take: Take) {
        let end = take.length
        let out = 1 - take.rise(end - 0.7, end - 0.25)
        away = take.rise(0, 0.55) * out
        down = take.rise(0.1, 0.6) * out
        sulk = take.rise(0.2, 0.65) * (1 - take.rise(end - 0.85, end - 0.5))
        peek = take.span(2.0, 2.8, soft: 0.17)
        toss = take.span(2.78, 3.3, soft: 0.12)
    }
}

private struct Groom {
    let up, lick, wash: Float
    init(_ take: Take) {
        let end = take.length
        up = take.rise(0.1, 0.7) * (1 - take.rise(end - 0.6, end - 0.2))
        lick = take.span(0.75, 2.5, soft: 0.25)
        wash = take.span(2.55, end - 1.25, soft: 0.3)
    }
}

private struct Nod {
    let down, droop, wake, since, jolt: Float
    init(_ take: Take) {
        let end = take.length, u = take.u
        down = take.rise(0, 0.6) * (1 - take.rise(end - 0.6, end - 0.15))
        // Three times the head goes, each time further, and twice it is caught.
        let sinking =
            0.30 * ease((u - 0.13) / 0.12) - 0.19 * ease((u - 0.27) / 0.03) + 0.40 * ease((u - 0.32) / 0.12)
            - 0.23 * ease((u - 0.46) / 0.03) + 0.72 * ease((u - 0.51) / 0.15)
        since = take.t - 0.70 * end
        wake = ease(since / 0.09)
        droop = sinking * (1 - wake)
        let a = since / 0.05
        jolt = a > 0 ? a * exp(1 - a) : 0
    }
}

private struct Zoom {
    let run, phase, lean, crouch, wiggle, stop: Float
    init(_ take: Take) {
        let t = take.t
        stop = take.length - 1.15
        run = take.rise(0.45, 0.65) * (1 - take.rise(stop, stop + 0.25))
        // The legs' own clock: the time run so far, begun and ended without a jerk.
        func ran(_ from: Float, _ over: Float) -> Float {
            let u = sat((t - from) / over)
            return over * (u * u * u - 0.5 * u * u * u * u) + max(0, t - from - over)
        }
        phase = 3.3 * (ran(0.45, 0.2) - ran(stop, 0.25))
        lean = 0.3 * run - 0.5 * take.span(stop, stop + 0.42, soft: 0.14)
        crouch = 0.5 * take.span(0.05, 0.52, soft: 0.12) + 0.4 * take.span(stop + 0.05, stop + 0.45, soft: 0.13)
        wiggle = 0.3 * sin(2 * .pi * 5 * t) * take.span(0.1, 0.5, soft: 0.1)
    }
}

private struct Chatter {
    /// How far up the bird is, in radians from level, and what the cat does about it.
    let up, away, chat, point, stalk, wiggle, lick: Float
    init(_ take: Take) {
        let t = take.t, end = take.length
        // It hops from branch to branch, and the eyes go after it at once.
        let stops: [(at: Float, up: Float)] = [(0.3, 0.55), (1.25, 0.92), (2.05, 0.42), (2.8, 0.8)]
        var height: Float = 0, last: Float = 0, moving: Float = 0
        for stop in stops {
            let k = ease((t - stop.at) / 0.13)
            height += (stop.up - last) * k
            last = stop.up
            moving = max(moving, 4 * k * (1 - k))
        }
        // Then it flies off over its head, and is gone.
        let gone = take.rise(end - 1.45, end - 0.95), over = take.rise(end - 0.8, end - 0.45)
        up = (height + 0.4 * gone) * (1 - over)
        away = gone * (1 - over)
        chat = take.rise(0.45, 0.6) * (1 - moving) * (1 - gone)
        point = take.rise(0.5, 0.85) * (1 - take.rise(end - 0.95, end - 0.55))
        stalk = take.rise(0.15, 0.5) * (1 - take.rise(end - 0.75, end - 0.4))
        wiggle = take.span(2.9, end - 1.45, soft: 0.15)
        lick = take.span(end - 0.7, end - 0.28, soft: 0.13)
    }
}

private struct Bow {
    let turn, step, back, dip, flourish: Float
    init(_ take: Take) {
        let end = take.length
        turn = take.rise(0, 0.5) * (1 - take.rise(end - 0.5, end - 0.15))
        step = take.rise(0.3, 0.62)
        back = take.rise(end - 0.95, end - 0.6)
        dip = take.rise(0.6, 1.25) * (1 - take.rise(end - 1.6, end - 0.95))
        flourish = take.rise(0.45, 1.2) * (1 - take.rise(end - 1.45, end - 0.7))
    }
}

private struct Shuffle {
    static let beat: Float = 0.26, from: Float = 0.55, beats = 10
    /// Turned to the house; each forepaw off the floor and brushed forward
    /// (the viewer's side first); the bounce and the swing of the beat; up
    /// on the hind legs at the end, and the landing taken up.
    let on, bounce, swing, rear, give: Float
    var lift: (Float, Float) = (0, 0), brush: (Float, Float) = (0, 0)
    init(_ take: Take) {
        let t = take.t, end = take.length
        on = take.rise(0, 0.45) * (1 - take.rise(end - 0.5, end - 0.15))
        let x = (t - Shuffle.from) / Shuffle.beat
        let stepping = take.span(Shuffle.from, Shuffle.from + Float(Shuffle.beats) * Shuffle.beat, soft: 0.2)
        if x >= 0, Int(x) < Shuffle.beats {
            let k = Int(x)
            let hop = pow(sin(.pi * sat((x - floor(x)) / 0.8)), 2)
            switch k % 4 {
            case 0: lift.0 = hop
            case 1: lift.1 = hop
            case 2: brush.0 = hop
            default: brush.1 = hop
            }
        }
        bounce = (0.5 - 0.5 * cos(2 * .pi * x)) * stepping
        swing = sin(.pi * x) * stepping
        let up = Shuffle.from + Float(Shuffle.beats) * Shuffle.beat + 0.05
        rear = take.rise(up, up + 0.32) * (1 - take.rise(end - 0.8, end - 0.5))
        let a = (t - (end - 0.52)) / 0.07
        give = a > 0 ? a * exp(1 - a) : 0
    }
}

private struct Crab {
    static let hops = 5, every: Float = 0.42, first: Float = 0.18, height: Float = 0.11
    /// Off the ground, along sideways, how far into the arched stance, the
    /// landings taken up, and the hiss when it has made its point.
    let y, drift, frame, give, hiss: Float
    init(_ take: Take) {
        let t = take.t
        var jumps = (0..<Crab.hops).map { Leap(start: Crab.first + Crab.every * Float($0), height: Crab.height) }
        let last = Leap(start: take.length - 0.72, height: Crab.height)
        let stand = jumps[Crab.hops - 1].lands
        jumps.append(last)
        var up: Float = 0, along: Float = 0, taken: Float = 0
        for (jump, step) in zip(jumps, [0, 1, 1, -1, -1, 0] as [Float]) {
            up += jump.y(t)
            taken += jump.give(t)
            along += step * sat((t - jump.start) / jump.flight)
        }
        y = up; drift = 0.13 * along; give = taken
        frame = ease((t - jumps[0].start) / jumps[0].flight) * (1 - ease((t - last.start) / last.flight))
        hiss = take.span(stand + 0.04, last.start - 0.04, soft: 0.12)
    }
}

extension TuxedoCast {
    /// A bird only it can see: the eyes after it, the jaw going, a paw forgotten in the air.
    fileprivate func chatter(_ sk: inout Skeleton, _ take: Take, _ face: inout Mien) {
        let w = take.w, t = take.t
        let now = Chatter(take), side = sk.viewerSide
        let stance = Stance(sk)
        let chat = now.chat * w, stalk = now.stalk * w
        let quiver = sin(2 * .pi * 11 * t)
        sk.head(
            nod: -0.85 * now.up * w + 0.035 * quiver * chat,
            yaw: side * (0.3 * now.up - 0.55 * now.away) * w, roll: 0.1 * chat * sin(3.1 * t))
        for (i, leg) in Leg.all.enumerated() {
            var toe = stance.toe[i], heel = stance.heel[i], paw = stance.paw[i]
            if leg.front, leg.side == side {
                let lift = now.point * w
                toe += V(0.035, 0.13 + 0.01 * quiver * now.chat, 0) * lift
                heel = mix3(heel, sk.rests[leg.end.rawValue] * V(-sin(1.0), cos(1.0), 0), lift)
                paw = rz(-0.9 * lift) * paw
            }
            sk.plant(leg, toe: toe, heel: heel, paw: paw)
        }
        sk.ears(back: -0.16 * stalk)
        // The tail is held low and still, all but the end of it.
        let twitch = pow(max(0, sin(2 * .pi * 2.6 * t)), 2)
        sk.tail(stalk) { s in
            let end = ease((s - 0.55) / 0.45)
            return (-0.5 * .pi + 0.12 - 0.75 * twitch * end, 0.5 * sin(2 * .pi * 2.6 * t - 1) * end)
        }
        face.lids = mixf(face.lids, 0, stalk)
        face.pupils = mixf(face.pupils, 0.95, stalk)
        face.whiskers += 0.5 * stalk
        face.jaw = 0.32 * (0.5 + 0.5 * quiver) * chat + 0.2 * now.lick * w
        face.tongue = now.lick * w
    }

    /// One foreleg out in front, the chest down over it, the eyes lowered: a bow.
    fileprivate func bow(_ sk: inout Skeleton, _ take: Take, _ face: inout Mien) {
        let w = take.w
        let now = Bow(take), side = sk.viewerSide
        let stance = Stance(sk)
        let dip = now.dip * w
        let hips = 0.5 * (sk.origin(.thighL) + sk.origin(.thighR))
        sk.moveAll(by: V(-0.045, -0.015, 0) * dip, turn: rz(-0.42 * dip), about: hips)
        for (i, leg) in Leg.all.enumerated() {
            var toe = stance.toe[i]
            if leg.front, leg.side == side {
                toe += V(0.27 * (now.step - now.back), 0.07 * (sin(.pi * now.step) + sin(.pi * now.back)), 0) * w
            }
            // Give each planted foreleg a consistent outward bend. At the
            // deepest bow the floor-clearance pole is nearly opposite up;
            // this bias keeps its rotation on the same side of that axis.
            let pole = V(leg.front ? -1 : 1, 0, 0)
                + (leg.front ? sk.turn(.trunk).columns.2 * leg.side * 0.012 : .zero)
            sk.plant(leg, toe: toe, heel: stance.heel[i], paw: stance.paw[i], pole: pole)
        }
        // To the viewer first, and again when it is up.
        let regard = now.turn * (1 - now.dip) * w
        sk.head(nod: 0.55 * dip - 0.08 * regard, yaw: side * 0.6 * regard)
        sk.tail(now.flourish * w) { s in (-.pi * (0.8 + 0.32 * s) - 0.7 * ease((s - 0.65) / 0.35), 0) }
        let courtesy = take.span(take.length - 0.62, take.length - 0.3, soft: 0.14)
        face.lids = max(mixf(face.lids, 1, ease(now.dip * 1.6) * w), courtesy * w)
        face.glance = V(0, 0, side * 0.4 * regard)
    }

    /// A soft-shoe: taps and brushes with the forepaws in time, the tail keeping it, and a finish.
    fileprivate func softshoe(_ sk: inout Skeleton, _ take: Take, _ face: inout Mien) {
        let w = take.w
        let now = Shuffle(take), side = sk.viewerSide
        let stance = Stance(sk)
        let rear = now.rear * w, on = now.on * w
        let hips = 0.5 * (sk.origin(.thighL) + sk.origin(.thighR))
        // The weight goes off the paw that steps, and the shoulders ride the beat.
        let off = side * 0.022 * (now.lift.1 + now.brush.1 - now.lift.0 - now.brush.0) * w
        sk.moveAll(by: V(-0.05, -0.035, 0) * rear, turn: rz(0.8 * rear), about: hips)
        sk.move(Anatomy.torso, by: V(0, -0.016 * now.bounce * w, off), turn: rz(0.03 * now.swing * w), about: hips)
        for (i, leg) in Leg.all.enumerated() {
            var toe = stance.toe[i], heel = stance.heel[i], paw = stance.paw[i]
            if leg.front {
                let mine = leg.side == side
                let lift = (mine ? now.lift.0 : now.lift.1) * w, brush = (mine ? now.brush.0 : now.brush.1) * w
                toe += V(0.02 * lift + 0.11 * brush, 0.085 * lift + 0.03 * brush, leg.side * 0.02 * brush)
                paw = rz(-0.5 * lift + 0.35 * brush) * paw
                // Up on its hind legs, forepaws flung out.
                let out = sk.origin(leg.upper) + V(0.17, 0.09, leg.side * 0.17)
                toe = mix3(toe, out, rear)
                heel = mix3(heel, sk.rests[leg.end.rawValue] * V(-sin(0.5), cos(0.5), 0), rear)
                paw = rz(0.7 * rear) * paw
            }
            sk.plant(leg, toe: toe, heel: heel, paw: paw)
        }
        sk.head(nod: 0.07 * now.swing * w + 0.5 * rear - 0.06 * on, yaw: side * 0.5 * on, roll: 0.09 * now.swing * w)
        sk.ears(back: -0.1 * on)
        // The tail stands up and ticks like a metronome.
        sk.tail(on) { s in (-.pi * (0.86 + 0.14 * s) + 0.42 * now.swing * (0.3 + 0.7 * s) - 0.5 * now.rear * s, 0) }
        face.squint = 0.55 * on
        face.lids = mixf(face.lids, 0.3, on)
        face.jaw = 0.3 * rear
        face.whiskers += 0.3 * on
        face.glance = V(0, 0, side * 0.35 * on)
    }

    /// Back up, fur up, sideways on stiff legs at whoever it was.
    fileprivate func crab(_ sk: inout Skeleton, _ take: Take, _ face: inout Mien) {
        let w = take.w, t = take.t
        let now = Crab(take), side = sk.viewerSide
        let stance = Stance(sk)
        let frame = now.frame * w
        let shift = V(0, now.y, side * now.drift) * w
        sk.arch(0.62 * frame)
        sk.moveAll(by: shift + V(0, 0.022 * frame, 0))
        for (i, leg) in Leg.all.enumerated() {
            sk.plant(
                leg, toe: stance.toe[i] + shift + V((leg.front ? -0.055 : 0.055) * frame, 0, 0), heel: stance.heel[i],
                paw: stance.paw[i])
        }
        sk.head(nod: 0.22 * frame, yaw: side * 0.4 * frame)
        sk.ears(back: 0.85 * frame, out: 0.5 * frame)
        sk.tail(frame, puff: 1 + 0.95 * frame) { s in (-.pi * (0.84 + 0.2 * s), 0.12 * sin(26 * t - 4 * s) * s) }
        face.lids = mixf(face.lids, 0, frame)
        face.pupils = mixf(face.pupils, 1, frame)
        face.whiskers -= 0.5 * frame
        face.jaw = 0.7 * now.hiss * w
    }

    /// The cucumber: straight up off all four feet, stiff and splayed, and down again.
    fileprivate func startle(_ sk: inout Skeleton, _ take: Take, _ face: inout Mien) {
        let w = take.w, t = take.t
        let jump = Leap.startle
        let stance = Stance(sk), side = sk.viewerSide
        let top = jump.top(t) * w
        let fright = ease(t / 0.07) * (1 - ease((t - 1.45) / 0.8)) * w
        let y = jump.y(t) * w
        sk.arch(0.22 * fright + 0.42 * top)
        sk.moveAll(by: V(0, y, 0))
        for (i, leg) in Leg.all.enumerated() {
            let out: Float = leg.front ? 1 : -1
            sk.plant(
                leg, toe: stance.toe[i] + V(0, y, 0) + V(out * 0.15, -0.012, leg.side * 0.06) * top,
                heel: stance.heel[i], paw: rz(-out * 0.5 * top) * stance.paw[i])
        }
        // It stares at whoever did that.
        let stare = take.span(jump.lands + 0.05, 1.9, soft: 0.2) * w
        sk.head(nod: -0.3 * top + 0.1 * stare, yaw: side * 0.75 * stare)
        sk.ears(back: 0.75 * fright, out: 0.35 * fright)
        sk.tail(fright, puff: 1 + 0.9 * fright) { s in (-.pi * (0.78 + 0.24 * s), 0.15 * sin(31 * t - 4 * s) * s) }
        face.lids = mixf(face.lids, 0, fright)
        face.pupils = mixf(face.pupils, 1, fright)
        face.whiskers -= 0.45 * fright
        face.jaw = 0.55 * top
    }

    /// Its back to the viewer, nose in the air, the tail saying the rest.
    fileprivate func huff(_ sk: inout Skeleton, _ take: Take, _ face: inout Mien) {
        let w = take.w, t = take.t
        let now = Huff(take), side = sk.viewerSide
        let sulk = now.sulk * w, peek = now.peek * w
        sk.head(
            nod: -0.3 * sulk * (1 - 0.6 * now.peek) - 0.2 * now.toss * w,
            yaw: side * (-0.55 * sulk * (1 - now.peek) + 1.25 * peek))
        sk.ears(back: 0.3 * sulk, out: 0.5 * sulk * (1 - now.peek))
        // The tail lies out behind and lashes, harder after it has looked.
        let temper = 0.8 + 0.2 * sin(1.7 * t) + 0.35 * now.toss
        let beat = 2 * Float.pi * 1.7 * t
        sk.tail(now.down * w) { s in
            let lie = -0.5 * Float.pi + 0.55 * (1 - ease(s / 0.35))
            // Out to the side the viewer can see it on, clear of its own back.
            let sweep = -side * 0.95 * ease(s / 0.4) + (0.3 + 0.75 * s) * sin(beat - 2.4 * s) * temper
            return (lie - 0.3 * s * max(0, sin(2 * beat - 2.2 * s)) * temper, sweep)
        }
        face.lids = mixf(face.lids, 1, sulk * (1 - now.peek))
        face.squint = 0.6 * peek
        face.glance = V(0, 0, side * 0.5 * peek)
        face.whiskers -= 0.3 * sulk
    }

    /// Sat up like a person: the shirt front licked down, then a paw licked and drawn over the face.
    fileprivate func groom(_ sk: inout Skeleton, _ take: Take, _ face: inout Mien) {
        let w = take.w, t = take.t
        let now = Groom(take)
        let up = now.up * w, lick = now.lick * w, wash = now.wash * w
        let stance = Stance(sk)
        let hips = 0.5 * (sk.origin(.thighL) + sk.origin(.thighR))
        sk.moveAll(by: V(0, 0.035 * up, 0), turn: rz(0.5 * up), about: V(hips.x - 0.03, 0.06, 0))
        // One stroke of the tongue: slowly down the chest, quickly back.
        let stroke = take.beat(0.42, from: 0.8)
        let down = stroke.part < 0.7 ? ease(stroke.part / 0.7) : 1 - ease((stroke.part - 0.7) / 0.3)
        // The paw goes to the mouth and then over the brow, twice.
        let round = take.beat(0.95, from: 2.75)
        let wipe = ease((round.part - 0.42) / 0.2) * (1 - ease((round.part - 0.8) / 0.2))
        let taste = sin(.pi * sat(round.part / 0.42))
        sk.head(
            nod: 0.42 * up + lick * (0.62 + 0.3 * down) + wash * (0.2 + 0.1 * taste - 0.12 * wipe),
            yaw: 0.25 * wash, roll: -0.3 * wash * wipe)
        // The forepaws hang in front of the chest.
        for (i, leg) in Leg.all.enumerated() where leg.front {
            let shoulder = sk.origin(leg.upper)
            var toe = shoulder + V(0.115, -0.2, leg.side * 0.035)
            var limp: Float = 0.95
            if leg.side > 0 {
                let mouth = sk.point(.head, V(0.2, -0.035, 0.02))
                let brow = sk.point(.head, V(0.175, 0.045, 0.062))
                toe = mix3(toe, mix3(mouth, brow, wipe), now.wash)
                limp = mixf(limp, 0.3, now.wash)
            }
            let heel = sk.rests[leg.end.rawValue] * V(-sin(limp), cos(limp), 0)
            let target = mix3(stance.toe[i], toe, up), hock = mix3(stance.heel[i], heel, up)
            // A raised paw passes the horizontal reach. Keep the elbow
            // folding below it instead of flipping a fixed rearward pole.
            let bend = simd_cross(target + hock - shoulder, sk.turn(.trunk).columns.2)
            let pole = simd_length_squared(bend) > 1e-8
                ? simd_normalize(bend) + sk.turn(.trunk).columns.2 * leg.side * 0.012 : V(-1, 0.1, 0)
            sk.plant(
                leg, toe: target, heel: hock,
                paw: rz(-1.1 * up * (leg.side > 0 ? 1 - now.wash : 1)) * stance.paw[i], pole: pole)
        }
        for (i, leg) in Leg.all.enumerated() where !leg.front {
            sk.plant(leg, toe: stance.toe[i], heel: stance.heel[i], paw: stance.paw[i])
        }
        sk.tail(up) { s in (-0.5 * .pi + 0.6 * (1 - ease(s / 0.3)), -2.5 * s + 0.12 * sin(1.9 * t) * s) }
        face.lids = mixf(face.lids, 0.8, max(lick, wash * wipe))
        face.tongue = max(lick * down, wash * taste)
        face.jaw = 0.3 * face.tongue
        face.squint = 0.5 * max(lick, wash)
    }

    /// Asleep sitting up: the head goes, is caught, goes further, and then it starts awake.
    fileprivate func nod(_ sk: inout Skeleton, _ take: Take, _ face: inout Mien) {
        let w = take.w, t = take.t
        let now = Nod(take), side = sk.viewerSide
        let stance = Stance(sk)
        let droop = now.droop * w
        let awake = now.wake * w
        let after = max(0, now.since)
        let hips = 0.5 * (sk.origin(.thighL) + sk.origin(.thighR))
        // It tips forward as it goes, and sits up straighter than before when it wakes.
        sk.move(Anatomy.torso, turn: rz(-0.13 * droop * droop + 0.05 * awake * exp(-after / 0.5)), about: hips)
        for (i, leg) in Leg.all.enumerated() { sk.plant(leg, toe: stance.toe[i], heel: stance.heel[i], paw: stance.paw[i]) }
        // Awake, it looks to see who saw.
        let look = take.span(0.7 * take.length + 0.3, 0.7 * take.length + 0.85, soft: 0.14)
        let other = take.span(0.7 * take.length + 0.95, 0.7 * take.length + 1.45, soft: 0.14)
        sk.head(
            nod: 0.95 * droop - 0.3 * awake * exp(-after / 0.3) + 0.03 * droop * sin(2.1 * t),
            yaw: side * (0.8 * look - 0.6 * other) * w, roll: 0.12 * droop)
        sk.ears(back: -0.12 * awake * exp(-after / 0.8), out: 0.4 * droop)
        let puff = awake * exp(-after / 0.7)
        sk.tail(now.down * w, puff: 1 + 0.7 * puff) { s in
            (-0.5 * .pi + 0.6 * (1 - ease(s / 0.3)) - 0.9 * puff * s, 2.3 * s * (1 - 0.5 * puff))
        }
        let shut = sat(0.45 + 1.1 * now.droop) * (1 - now.wake)
        let dozing = take.rise(0.5, 1.4) * (1 - now.wake) * w
        face.lids = mixf(mixf(face.lids, shut, dozing), 0, awake * exp(-after / 1.1))
        face.pupils = mixf(face.pupils, 1, awake * exp(-after / 0.9))
        face.glance = V(0, 0, side * 0.5 * (look - other) * w)
    }

    /// A fit of running that goes nowhere, and then nothing happened.
    fileprivate func zoomies(_ sk: inout Skeleton, _ take: Take, _ face: inout Mien) {
        let w = take.w, t = take.t
        let now = Zoom(take), side = sk.viewerSide
        let run = now.run * w
        let mad = take.rise(0.05, 0.3) * (1 - take.rise(now.stop + 0.2, now.stop + 0.6)) * w
        let after = take.rise(now.stop + 0.45, now.stop + 0.75) * w
        sk.head(nod: 0.22 * run - 0.1 * after, yaw: side * 0.8 * after)
        sk.ears(back: 0.8 * mad, out: 0.2 * mad)
        let whip = take.span(now.stop, now.stop + 0.5, soft: 0.2) * w
        sk.tail(max(mad, whip), puff: 1 + 0.5 * mad) { s in
            (-.pi * (0.56 + 0.1 * s) - 1.2 * whip * s + 0.25 * sin(24 * t - 5 * s) * s * now.run, 0.3 * sin(17 * t - 3 * s) * s)
        }
        face.lids = mixf(face.lids, 0, mad)
        face.pupils = mixf(face.pupils, 1, mad)
        face.whiskers += 0.3 * mad
        face.glance = V(0, 0, side * 0.4 * after)
        // Afterwards: one slow blink, as if it had been standing here all along.
        let blink = take.span(now.stop + 0.8, now.stop + 1.05, soft: 0.12)
        face.lids = max(face.lids, blink * w)
    }
}

// MARK: - Posing

private struct Leg {
    let upper, lower, end, paw: Bone
    let front: Bool
    /// +1 at the side the viewer sees when it faces right.
    let side: Float
    static let all = [
        Leg(upper: .armL, lower: .elbowL, end: .wristL, paw: .handL, front: true, side: 1),
        Leg(upper: .armR, lower: .elbowR, end: .wristR, paw: .handR, front: true, side: -1),
        Leg(upper: .thighL, lower: .calfL, end: .shinL, paw: .footL, front: false, side: 1),
        Leg(upper: .thighR, lower: .calfR, end: .shinR, paw: .footR, front: false, side: -1),
    ]
    var bones: [Bone] { [upper, lower, end, paw] }
}

/// The rig's own measures of this cat (Quadruped.swift), which it keeps to itself.
private enum Anatomy {
    /// Along the back from its middle: where the legs and the tail are hung.
    static let hip: Float = -0.207, shoulder: Float = 0.207, rump: Float = -0.29
    static let skull: [Bone] = [.head, .earL, .earR]
    static let fore: [Bone] = [.neck] + skull + Leg.all.filter(\.front).flatMap(\.bones)
    static let hind: [Bone] = Leg.all.filter { !$0.front }.flatMap(\.bones)
    /// Everything forward of the haunches.
    static let torso: [Bone] = [.trunk] + Bone.cloth + fore
    static func band(_ x: Float) -> Bone {
        let ring = Int((x / 1.2944 + 0.296) / 0.578 * 73)
        return Bone.cloth[max(0, min(Bone.cloth.count - 1, ring * Bone.cloth.count / 74))]
    }
    static let vertebrae: [Float] = {
        var sum = [Float](repeating: 0, count: Bone.cloth.count), n = sum
        for ring in 0...73 {
            let k = min(Bone.cloth.count - 1, ring * Bone.cloth.count / 74)
            sum[k] += (mixf(0.236, 0.814, Float(ring) / 73) - 0.532) * 1.2944
            n[k] += 1
        }
        return zip(sum, n).map { $0 / max(1, $1) }
    }()
}

/// Where the rig put the paws, before a turn moves anything.
private struct Stance {
    var toe = [V](), heel = [V](), paw = [Rotation]()
    init(_ sk: Skeleton) {
        for leg in Leg.all {
            let at = sk.origin(leg.paw)
            toe.append(at)
            heel.append(sk.origin(leg.end) - at)
            paw.append(sk.turn(leg.paw))
        }
    }
}

extension Skeleton {
    /// +1 when the viewer is at the body's +z side, −1 when at the other.
    fileprivate var viewerSide: Float { toViewer.z >= 0 ? 1 : -1 }

    /// Bend the body along its back. For a place along it (0 in the middle,
    /// more toward the head) `at` says how that part turns about its own
    /// vertebra and how far it shifts. Legs, neck and tail go with the
    /// part they hang from.
    fileprivate mutating func reshape(_ at: (Float) -> (turn: Rotation, shift: V)) {
        func spine(_ x: Float) -> V { point(Anatomy.band(x), V(x, 0, 0)) }
        var parts: [(bones: [Bone], x: Float, pivot: V)] = zip(Bone.cloth, Anatomy.vertebrae).map {
            ([$0], $1, point($0, V($1, 0, 0)))
        }
        parts.append(([.trunk], 0, spine(0)))
        parts.append((Anatomy.fore, Anatomy.shoulder, spine(Anatomy.shoulder)))
        parts.append((Anatomy.hind, Anatomy.hip, spine(Anatomy.hip)))
        parts.append((Bone.tail, Anatomy.rump, spine(Anatomy.rump)))
        for part in parts {
            let change = at(part.x)
            move(part.bones, by: change.shift, turn: change.turn, about: part.pivot)
        }
    }

    /// A hump in the back, hips and shoulders staying at their height:
    /// `amount` is how far each end turns down, in radians.
    fileprivate mutating func arch(_ amount: Float) {
        guard abs(amount) > 0.0005 else { return }
        let half: Float = 0.3, joint = Anatomy.shoulder
        reshape { x in
            let inside = max(-half, min(half, x))
            let rise = amount * (joint * joint - inside * inside) / (2 * half) - amount * (abs(x) - abs(inside))
            return (rz(-amount * inside / half), V(0, rise, 0))
        }
    }

    /// Set a leg so that its paw is at `toe`, the knee or the elbow bending
    /// the way the rig bends it. `heel` is from the paw to the joint above it.
    fileprivate mutating func plant(_ leg: Leg, toe: V, heel: V, paw: Rotation, pole: V? = nil) {
        let ankle = toe + heel
        let reach = limb(leg.upper, leg.lower, from: origin(leg.upper), to: ankle,
            pole: pole ?? V(leg.front ? -1 : 1, 0, 0))
        lay(leg.lower, from: reach.joint, to: ankle, stretched: true)
        lay(leg.end, from: ankle, to: toe, stretched: true)
        put(leg.paw, at: toe, rot: paw)
    }

    /// Turn the head, ears and all, about the nape: down, to the +z side, and over to it.
    fileprivate mutating func head(nod: Float = 0, yaw: Float = 0, roll: Float = 0) {
        let r = turn(.head)
        move(
            Anatomy.skull, turn: rot(r.columns.1, -yaw) * rot(r.columns.2, -nod) * rot(r.columns.0, roll),
            about: origin(.head))
    }

    /// Lay the ears back along the head, and out to the sides.
    fileprivate mutating func ears(back: Float, out: Float = 0) {
        let r = turn(.head)
        swivel(.earL, rot(r.columns.2, back) * rot(r.columns.0, out))
        swivel(.earR, rot(r.columns.2, back) * rot(r.columns.0, -out))
    }

    /// Shape the tail, as far as `weight` says. For each link, from 0 at
    /// the root to 1 at the tip, `shape` gives its angle from straight down
    /// (−π/2 is straight back, −π straight up) and how far it turns out of
    /// that plane toward the +z side. `puff` fattens it.
    fileprivate mutating func tail(_ weight: Float, puff: Float = 1, _ shape: (Float) -> (Float, Float)) {
        guard weight > 0.0005 || puff > 1.0005 else { return }
        var at = origin(.tail0)
        let link = simd_length(origin(.tail1) - at)
        for (i, bone) in Bone.tail.enumerated() {
            let d = -turn(bone).columns.1
            var theta = atan2(d.x, -d.y)
            if theta > 0.5 * .pi { theta -= 2 * .pi }
            let aside = -asin(max(-1, min(1, d.z)))
            let want = shape(Float(i) / Float(Bone.tail.count - 1))
            let basis = rz(mixf(theta, want.0, weight)) * rx(mixf(aside, -want.1, weight))
            put(bone, at: at, rot: basis, scale: V(puff, 1, puff))
            at += basis * V(0, -link, 0)
        }
    }
}

// MARK: - Spare bones

private enum Part {
    static let lidL = Bone.prop0, lidR = Bone.prop1
    static let underL = Bone.prop2, underR = Bone.prop3
    static let pupilL = Bone.prop4, pupilR = Bone.prop5
    static let whiskL = Bone.prop6, whiskR = Bone.prop7
    static let jaw = Bone.prop8, tongue = Bone.prop9
}

// MARK: - The face from moment to moment

/// What the face is doing. The body's turns change it; left alone it blinks.
private struct Mien {
    /// Upper lids, from wide open (0) to shut (1), and lower lids drawn up.
    var lids: Float = 0.12
    var squint: Float = 0
    /// Pupils from slits (0) to round (1).
    var pupils: Float = 0.2
    /// Where the pupils sit, in the head's axes, as a nudge off straight ahead.
    var glance = V.zero
    /// The jaw let down, in radians, and the tongue put out (0…1).
    var jaw: Float = 0
    var tongue: Float = 0
    /// Whiskers swept forward (+) or laid back (−), in radians.
    var whiskers: Float = 0

    static func idle(_ m: LiveMotion) -> Mien {
        var face = Mien()
        let t = Float(m.seconds)
        // A blink every few seconds, never on a beat.
        let every: Float = 3.3
        let cell = floor(t / every)
        let begins = (cell + 0.15 + 0.6 * jitter(cell)) * every
        let x = (t - begins) / 0.24
        let blink = x > 0 && x < 1 ? pow(sin(.pi * x), 2) : 0
        face.lids = max(0.12 + 0.3 * Float(m.tired), blink)
        face.pupils = 0.18 + 0.25 * Float(m.alert)
        face.whiskers = 0.05 * sin(t * 1.3) + 0.12 * Float(m.alert)
        return face
    }
}

/// From 0 up to 1, the same for the same number.
private func jitter(_ n: Float) -> Float {
    let x = sin(n * 127.1 + 311.7) * 43758.5453
    return x - floor(x)
}

private func dress(_ sk: inout Skeleton, _ face: Mien) {
    for side: Float in [1, -1] {
        let near = side > 0
        var eye = Skull.eye(side)
        eye.at = FelinePortrait.anchor(.tuxedo, side, fallback: eye.at)
        FelinePortrait.poseLid(&sk, near ? Part.lidL : Part.lidR, at: eye.at, axes: eye.axes, amount: face.lids)
        FelinePortrait.poseLid(&sk, near ? Part.underL : Part.underR, at: eye.at, axes: eye.axes, amount: face.squint * 0.5, lower: true)
        let axis = eye.axes.columns.2
        let aim = simd_normalize(axis + face.glance - simd_dot(face.glance, axis) * axis)
        let open = mixf(0.26, 1, sat(face.pupils))
        sk.attach(
            near ? Part.pupilL : Part.pupilR, to: .head, at: eye.at, rot: Skeleton.swing(from: axis, to: aim) * eye.axes,
            scale: V(open, 1, 1))
        // A whole model's pads are just behind and under its own nose.
        let pad = QuadrupedFigure.nose(.tuxedo).map { V($0.x - 0.022, $0.y - 0.014, side * 0.038) }
        sk.attach(
            near ? Part.whiskL : Part.whiskR, to: .head, at: pad ?? V(0.186, 0.004, side * 0.034),
            rot: ry(-side * face.whiskers))
    }
    let chin = ease(max(face.jaw, face.tongue) / 0.14)
    sk.attach(Part.jaw, to: .head, at: Skull.jawHinge + V(-0.009, 0.012, 0) * (1 - chin), rot: rz(-face.jaw))
    let out = sat(face.tongue)
    if out > 0.001 {
        // The tongue comes out over the chin and curls down a little.
        let jaw = rz(-face.jaw)
        sk.attach(
            Part.tongue, to: .head, at: Skull.jawHinge + jaw * V(0.036 + 0.026 * out, 0.004, 0),
            rot: jaw * rz(-0.5 * out), scale: V(repeating: 0.35 + 0.65 * out))
    }
}

// MARK: - The skull

/// In the head's own axes: x to the nose, y up, z to the near side, from the
/// nape of the neck, where the rig turns the head.
private enum Skull {
    static let centre = V(0.105, 0.034, 0)
    /// Rounded masses that run into one another: cranium, cheeks, muzzle, whisker pads.
    static let lumps: [(c: V, r: V)] = [
        (V(0.093, 0.044, 0), V(0.082, 0.068, 0.079)),
        (V(0.150, 0.036, 0), V(0.050, 0.030, 0.034)),
        (V(0.126, 0.012, 0.040), V(0.052, 0.040, 0.047)),
        (V(0.126, 0.012, -0.040), V(0.052, 0.040, 0.047)),
        (V(0.170, 0.015, 0), V(0.048, 0.027, 0.039)),
        (V(0.192, 0.005, 0.019), V(0.027, 0.020, 0.023)),
        (V(0.192, 0.005, -0.019), V(0.027, 0.020, 0.023)),
    ]
    static let jawHinge = V(0.122, -0.010, 0)
    /// The chin, from the hinge.
    static let chin = (c: V(0.040, -0.0095, 0), r: V(0.032, 0.013, 0.025))
    static let eyeRadius: Float = 0.0188

    /// How far the skin is from the centre in a direction.
    static func reach(_ d: V) -> Float {
        var sum: Float = 0
        for lump in lumps {
            let ox = (centre.x - lump.c.x) / lump.r.x, oy = (centre.y - lump.c.y) / lump.r.y
            let oz = (centre.z - lump.c.z) / lump.r.z
            let vx = d.x / lump.r.x, vy = d.y / lump.r.y, vz = d.z / lump.r.z
            let a = vx * vx + vy * vy + vz * vz, b = ox * vx + oy * vy + oz * vz
            let c = ox * ox + oy * oy + oz * oz - 1
            let disc = b * b - a * c
            if disc <= 0 { continue }
            let t = (-b + disc.squareRoot()) / a
            if t > 0 {
                let t2 = t * t, t4 = t2 * t2
                sum += t4 * t4 * t2
            }
        }
        return pow(sum, 0.1)
    }
    static func skin(_ d: V) -> V { centre + d * reach(d) }

    /// Where an eye is and how it is turned: its own z looks out of it.
    static func eye(_ side: Float) -> (at: V, axes: Rotation) {
        let z = simd_normalize(V(0.80, 0.08, side * 0.60))
        let x = simd_normalize(simd_cross(up3, z))
        let on = skin(simd_normalize(V(0.152, 0.052, side * 0.040) - centre))
        return (on + z * 0.0088, Rotation(columns: (x, simd_cross(z, x), z)))
    }
}

// MARK: - Paint

/// One page for everything small: the iris on its left half, flat colours
/// in cells on its right.
private struct Kit {
    static let colors = [
        0x232221, 0xD3D0C9, 0xC98488, 0x80636A, 0x5E2630, 0xD9788A, 0xEDEAE3, 0x050505,
        0xA9A49E, 0x17171B, 0x4A4A55, 0xB8433A, 0xE9E4DA, 0x3B2A22, 0x808080, 0x808080,
    ]
    static let irisPatch = UV(0.25 - 0.012, 0.5 - 0.024)

    static func page() -> CGImage? {
        raster(256, 128) { u, v in
            if u >= 0.5 {
                let i = min(3, Int((u - 0.5) * 8)) + 4 * min(3, Int(v * 4))
                return V4(tint(colors[i]), 1)
            }
            // One iris, seen square on, with the light caught in it.
            let x = (u - 0.25) / irisPatch.x, y = (0.5 - v) / irisPatch.y
            let r = sqrt(x * x + y * y)
            let rays = grain((atan2(y, x) / (2 * .pi) + 0.5) * 64, r * 3, wrap: 64)
            var c = mix3(V(0.80, 0.74, 0.25), V(0.60, 0.62, 0.20), sat(r / 0.8)) * (0.86 + 0.2 * rays)
            c = mix3(c, V(0.34, 0.33, 0.10), ease((r - 0.60) / 0.2))
            c = mix3(c, V(0.03, 0.03, 0.02), ease((r - 0.78) / 0.08))
            let glint = simd_length(UV(x + 0.34, y - 0.40))
            c = mix3(V(1, 1, 0.97), c, ease((glint - 0.07) / 0.07))
            return V4(c, 1)
        }
    }

    let page: Int
    private func cell(_ i: Int, gloss: Float = 0, glow: Float = 0) -> Paint {
        Paint(page, 0.5 + (Float(i % 4) + 0.5) / 8, (Float(i / 4) + 0.5) / 4, gloss: gloss, glow: glow)
    }
    var iris: Paint { Paint(page, 0.25, 0.5, gloss: 0.9) }
    var fur: Paint { cell(0, gloss: 0.1) }
    var white: Paint { cell(1) }
    var nose: Paint { cell(2, gloss: 0.55) }
    var earInside: Paint { cell(3) }
    var mouth: Paint { cell(4) }
    var tongue: Paint { cell(5, gloss: 0.3) }
    var whisker: Paint { cell(6, glow: 0.5) }
    var pupil: Paint { cell(7, gloss: 0.9) }
    var tuft: Paint { cell(8) }
    var silk: Paint { cell(9, gloss: 0.45) }
    var band: Paint { cell(10, gloss: 0.6) }
    var glaze: Paint { cell(11, gloss: 0.6) }
    var cream: Paint { cell(12, gloss: 0.5) }
    var coffee: Paint { cell(13, gloss: 0.3) }
}

/// A page painted a pixel at a time: `colour` is asked for each place on it,
/// from 0 to 1 from the top left corner. Its fourth part is how solid it is.
private func raster(_ width: Int, _ height: Int, _ colour: (Float, Float) -> V4) -> CGImage? {
    guard
        let c = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
        let data = c.data
    else { return nil }
    let bytes = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
    for y in 0..<height {
        for x in 0..<width {
            let rgba = colour((Float(x) + 0.5) / Float(width), (Float(y) + 0.5) / Float(height))
            let i = (y * width + x) * 4, a = sat(rgba.w)
            bytes[i] = UInt8(sat(rgba.x) * a * 255 + 0.5)
            bytes[i + 1] = UInt8(sat(rgba.y) * a * 255 + 0.5)
            bytes[i + 2] = UInt8(sat(rgba.z) * a * 255 + 0.5)
            bytes[i + 3] = UInt8(a * 255 + 0.5)
        }
    }
    return c.makeImage()
}

private func lattice(_ x: Int, _ y: Int) -> Float {
    var h = UInt32(truncatingIfNeeded: x &* 374_761_393 &+ y &* 668_265_263)
    h = (h ^ (h >> 13)) &* 1_274_126_177
    h ^= h >> 16
    return Float(h & 0xffff) / 65535
}

/// Smooth noise from 0 to 1. `wrap` makes it come round again in x.
private func grain(_ x: Float, _ y: Float, wrap: Int = 1 << 20) -> Float {
    let fx = floor(x), fy = floor(y)
    let ix = Int(fx), iy = Int(fy)
    let tx = x - fx, ty = y - fy
    let sx = tx * tx * (3 - 2 * tx), sy = ty * ty * (3 - 2 * ty)
    func at(_ i: Int, _ j: Int) -> Float { lattice(((i % wrap) + wrap) % wrap, j) }
    let a = at(ix, iy), b = at(ix + 1, iy), c = at(ix, iy + 1), d = at(ix + 1, iy + 1)
    return mixf(mixf(a, b, sx), mixf(c, d, sx), sy)
}

/// The fur of the head, unrolled: across the page once round the head from
/// the back, by way of the near side, the nose in the middle; down the page
/// from the crown to under the chin.
private enum Coat {
    static let width = 384, height = 192
    /// Kept clear of the page's edges, which are soft where pages meet.
    static let margin: Float = 0.02

    static func page() -> CGImage? {
        raster(width, height) { u, v in
            let lon = ((u - margin) / (1 - 2 * margin) - 0.5) * 2 * .pi
            let lat = (0.5 - (v - margin) / (1 - 2 * margin)) * .pi
            return V4(colour(lon, lat), 1)
        }
    }

    private static func way(_ lon: Float, _ lat: Float) -> V { V(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon)) }

    static func colour(_ lon: Float, _ lat: Float) -> V {
        let d = way(lon, lat)
        let p = Skull.skin(d)
        // Which way the skin faces, for the light the studio would have put on it.
        let e: Float = 0.03
        var n = simd_cross(
            Skull.skin(way(lon, lat + e)) - Skull.skin(way(lon, lat - e)),
            Skull.skin(way(lon + e, lat)) - Skull.skin(way(lon - e, lat)))
        if simd_dot(n, d) < 0 { n = -n }
        n = simd_length_squared(n) > 1e-16 ? simd_normalize(n) : d
        let lit = sat(0.12 + 0.82 * n.y + 0.22 * n.x)
        // Hairs lie away from the nose: streaks along the way back from it.
        let round = atan2(d.z, d.y) / (2 * .pi) + 0.5, back = acos(max(-1, min(1, d.x)))
        let streak = grain(round * 150, back * 5, wrap: 150)
        let fine = grain(round * 420, back * 16, wrap: 420)
        let tuft = grain(round * 30, back * 3.2, wrap: 30)
        let hair = 0.5 * streak + 0.3 * fine + 0.2 * tuft
        let ragged = (grain(round * 90, back * 30, wrap: 90) - 0.5) * 0.007
        let z = abs(p.z) + ragged, y = p.y
        // The blaze comes to a point on the forehead and opens over the muzzle
        // into the cheeks, the chin and the throat.
        var half: Float = -1
        if y < 0.086 {
            if y > 0.040 {
                half = mixf(0.012, 0.0005, (y - 0.040) / 0.046)
            } else if y > 0.016 {
                half = mixf(0.038, 0.012, (y - 0.016) / 0.024)
            } else if y > -0.010 {
                half = mixf(0.064, 0.038, (y + 0.010) / 0.026)
            } else {
                half = mixf(0.090, 0.064, sat((y + 0.030) / 0.020))
            }
        }
        let front = p.x > 0.118 - 3 * max(0, -y)
        var c: V
        if front && z < half {
            c = V(0.83, 0.815, 0.79) * (0.88 + 0.12 * hair) * (0.86 + 0.14 * lit)
            // The line of the mouth, down from the nose and round under each pad.
            let lip = -0.003 - 0.0065 * sin(.pi * min(abs(p.z), 0.036) / 0.036)
            if p.x > 0.17, abs(p.z) < 0.036, abs(y - lip) < 0.0017 { c = V(0.46, 0.36, 0.37) }
            if abs(p.z) < 0.0014, y < 0.011, y > -0.003, p.x > 0.19 { c = V(0.46, 0.36, 0.37) }
        } else {
            c = V(0.118, 0.113, 0.108) * (0.6 + 1.05 * hair * hair) * (0.72 + 0.85 * pow(lit, 1.5))
        }
        // Inside the mouth, where the jaw shuts over it.
        let q = (p - Skull.jawHinge - Skull.chin.c) / Skull.chin.r
        if simd_length_squared(q) < 0.62 { c = V(0.37, 0.15, 0.19) }
        // A dark rim to each eye.
        for side: Float in [1, -1] {
            let off = simd_length(p - Skull.eye(side).at) / Skull.eyeRadius
            if off < 1.32 { c = mix3(V(0.03, 0.03, 0.03), c, ease((off - 1.08) / 0.24)) }
        }
        return c
    }
}

/// The white shirt front: a patch of skin just clear of the rig's neck,
/// from the throat down over the chest to between the forelegs, cut out of
/// its page with a ragged edge as fur has. In the neck's own axes the head
/// is along −y and the throat is at −x.
private enum Shirt {
    /// The rig's neck: its length, and its girth from the chest to the head.
    static let length: Float = 0.2133
    static func girth(_ s: Float) -> Float { mixf(0.129, 0.077, sat(s / length)) }
    static let low: Float = -0.13, high: Float = 0.27, round: Float = 1.1

    private static func exit(from o: V, _ d: V) -> Float {
        var far: Float = 0
        for k in 0...8 {
            let s = length * Float(k) / 8, r = girth(s)
            let q = (o - V(0, -s, 0)) / V(r, r * 0.93, r * 0.91), v = d / V(r, r * 0.93, r * 0.91)
            let a = simd_dot(v, v), b = simd_dot(q, v), c = simd_dot(q, q) - 1
            let disc = b * b - a * c
            if disc > 0 { far = max(far, (-b + disc.squareRoot()) / a) }
        }
        return far
    }

    /// A place on it: `s` along the neck from the chest, `phi` round it from the throat.
    static func skin(_ s: Float, _ phi: Float) -> V {
        let out = V(-cos(phi), 0, sin(phi))
        let from = V(0, -max(0, min(length, s)), 0)
        var d = out
        if s < 0 {
            let b = -s / 0.125
            d = out * cos(b) + V(0, sin(b), 0)
        } else if s > length {
            let b = (s - length) / 0.075
            d = out * cos(b) - V(0, sin(b), 0)
        }
        return from + d * (exit(from: from, d) + 0.006)
    }

    /// How far it reaches to either side at each height.
    private static func half(_ s: Float) -> Float {
        if s > 0.10 { return mixf(0.068, 0.050, sat((s - 0.10) / 0.12)) }
        if s > 0 { return mixf(0.078, 0.068, s / 0.10) }
        return mixf(0.078, 0.02, sat(-s / 0.12))
    }

    static func page() -> CGImage? {
        raster(160, 256) { u, v in
            let s = mixf(high, low, v), phi = (u - 0.5) * 2 * round
            let p = skin(s, phi)
            let ragged = (grain(u * 76, v * 29) - 0.5) * 0.006 + (grain(u * 170, v * 54) - 0.5) * 0.003
            guard abs(p.z) + ragged < half(s), abs(phi) < round - 0.08, v > 0.02, v < 0.98 else { return V4(0, 0, 0, 0) }
            let hair = 0.6 * grain(u * 60, v * 9) + 0.4 * grain(u * 140, v * 24)
            let shade = 0.84 + 0.16 * sat((s + 0.14) / 0.2)
            return V4(V(0.83, 0.815, 0.79) * (0.89 + 0.12 * hair) * shade, 1)
        }
    }

    static func build(_ mesh: inout Skin, page: Int) {
        var points = [(p: V, n: V, uv: UV?)]()
        var triangles = [UInt32]()
        let rows = 18, cols = 16
        let e: Float = 0.01
        for j in 0...rows {
            let v = Float(j) / Float(rows), s = mixf(high, low, v)
            for i in 0...cols {
                let u = Float(i) / Float(cols), phi = (u - 0.5) * 2 * round
                let p = skin(s, phi)
                var n = simd_cross(skin(s + e, phi) - skin(s - e, phi), skin(s, phi + 4 * e) - skin(s, phi - 4 * e))
                if simd_dot(n, p - V(0, -max(0, min(length, s)), 0)) < 0 { n = -n }
                points.append((p, n, UV(u, v)))
                if j < rows, i < cols {
                    let w = UInt32(cols + 1), k = UInt32(j) * w + UInt32(i)
                    triangles += [k, k + 1, k + w, k + 1, k + w + 1, k + w]
                }
            }
        }
        mesh.add(.neck, Paint(page, 0.5, 0.5), points: points, triangles: triangles)
    }
}

// MARK: - Shapes

/// A closed skin about a centre: `reach` says how far out it lies in each
/// direction. With a `margin` it carries a page unrolled round it, as `Coat`
/// paints one.
private func blob(
    _ mesh: inout Skin, _ bone: Bone, _ paint: Paint, centre: V, rows: Int, sides: Int, margin: Float? = nil,
    reach: (V) -> Float
) {
    func at(_ lat: Float, _ lon: Float) -> V {
        let d = V(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
        return centre + d * reach(d)
    }
    var points = [(p: V, n: V, uv: UV?)]()
    var triangles = [UInt32]()
    let e: Float = 0.03
    for j in 0...rows {
        let lat = (Float(j) / Float(rows) - 0.5) * .pi * 0.996
        for i in 0...sides {
            let lon = (Float(i) / Float(sides) - 0.5) * 2 * .pi
            let p = at(lat, lon)
            var n = simd_cross(at(lat + e, lon) - at(lat - e, lon), at(lat, lon + e) - at(lat, lon - e))
            if simd_dot(n, p - centre) < 0 { n = -n }
            if simd_length_squared(n) < 1e-16 { n = p - centre }
            let uv = margin.map {
                UV($0 + (1 - 2 * $0) * Float(i) / Float(sides), $0 + (1 - 2 * $0) * (1 - Float(j) / Float(rows)))
            }
            points.append((p, n, uv))
            if j < rows, i < sides {
                let w = UInt32(sides + 1), k = UInt32(j) * w + UInt32(i)
                triangles += [k, k + 1, k + w, k + 1, k + w + 1, k + w]
            }
        }
    }
    mesh.add(bone, paint, points: points, triangles: triangles)
}

/// Part of a ball about the bone's own z axis, out to `spread` radians from it.
private func cap(_ mesh: inout Skin, _ bone: Bone, _ paint: Paint, radius: Float, spread: Float, rings: Int = 5, sides: Int = 14) {
    var points = [(p: V, n: V, uv: UV?)]()
    var triangles = [UInt32]()
    for j in 0...rings {
        let a = spread * Float(j) / Float(rings)
        for i in 0..<sides {
            let b = Float(i) / Float(sides) * 2 * .pi
            let n = V(sin(a) * cos(b), sin(a) * sin(b), cos(a))
            points.append((n * radius, n, nil))
            if j < rings {
                let k = UInt32(j * sides + i), l = UInt32(j * sides + (i + 1) % sides), w = UInt32(sides)
                triangles += [k, l, k + w, l, l + w, k + w]
            }
        }
    }
    mesh.add(bone, paint, points: points, triangles: triangles)
}

/// A cupped ear on the rig's ear bone, so that it flicks and lies back as
/// the rig has it. Designed in the head's axes and taken into the ear's own.
private func ear(_ mesh: inout Skin, _ bone: Bone, side: Float, outer: Paint, inner: Paint, tuft: Paint) {
    // Where the rig holds the ear when nothing moves it.
    let rest = rz(0.068 * side) * rx(side * 0.25) * ry(-0.23 * side)
    let pivot = V(0.0763, 0.0718, side * 0.058)
    func own(_ p: V) -> V { rest.transpose * (p - pivot) }
    let base = V(0.082, 0.086, side * 0.047)
    let axis = simd_normalize(V(0.04, 1, side * 0.42))
    var open = V(0.80, -0.05, side * 0.60)
    open = simd_normalize(open - simd_dot(open, axis) * axis)
    let across = simd_cross(axis, open)
    let height: Float = 0.112, half: Float = 0.046, spread: Float = 1.95
    let rows = 9, cols = 12
    for layer in 0..<2 {
        var points = [(p: V, n: V, uv: UV?)]()
        var triangles = [UInt32]()
        let inside = layer == 1
        for j in 0...rows {
            let s = -0.14 + 1.14 * Float(j) / Float(rows)
            let w = half * pow(max(0, 1 - max(0, s)), 0.72) * (inside ? 0.88 : 1)
            for i in 0...cols {
                let phi = (Float(i) / Float(cols) * 2 - 1) * spread
                let ring = -open * (cos(phi) * 0.62) + across * sin(phi)
                let lean = open * (0.012 * max(0, s) * max(0, s))
                let p = base + axis * (s * height * (inside ? 0.93 : 1)) + ring * w + lean + (inside ? open * 0.004 : .zero)
                var n = simd_normalize(-open * cos(phi) + across * (sin(phi) * 0.62) + axis * 0.25)
                if inside { n = -n }
                points.append((own(p), rest.transpose * n, nil))
                if j < rows, i < cols {
                    let width = UInt32(cols + 1), k = UInt32(j) * width + UInt32(i)
                    triangles += [k, k + 1, k + width, k + 1, k + width + 1, k + width]
                }
            }
        }
        mesh.add(bone, inside ? inner : outer, points: points, triangles: triangles)
    }
    // Pale hairs in the mouth of the ear.
    for k in 0..<3 {
        let f = Float(k) - 1
        let root = base + open * 0.012 + across * (f * 0.018) + axis * 0.012
        let tip = root + axis * (0.034 - 0.008 * abs(f)) + across * (f * 0.008) - open * 0.006
        mesh.rod(bone, tuft, from: own(root), to: own(tip), radius: 0.0022, end: 0.0006, rounded: false, sides: 5)
    }
}

// MARK: - Personal prop work
extension TuxedoCast {
    private static let individualityColors = Swatches([
        0xE6C992, 0x426B73, 0x70AEB3, 0x628A41, 0xAC753E, 0xF3EFE0, 0x4D392C, 0xCF7861,
    ])
    func pages() -> [CGImage] {
        if let figure = QuadrupedFigure.loaded(.tuxedo) {
            return individualityBasePages() + [Self.individualityColors.page()].compactMap { $0 } + [figure.page]
        }
        return individualityBasePages() + [Self.individualityColors.page()].compactMap { $0 } + FelinePortrait.pages(.tuxedo) + QuadrupedFinish.pages(.tuxedo)
    }
    /// Keep the face details together, including the lids and whiskers already fitted.
    private func individualityLook(_ sk: inout Skeleton, pitch: Float, yaw: Float = 0, w: Float) {
        sk.move(
            [.head, .earL, .earR] + Array(Bone.prop.prefix(10)), turn: ry(yaw * w) * rz(pitch * w),
            about: sk.origin(.head))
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

        let board = ink(0).finished(.woven), edge = ink(4).finished(.woven)
        let tape = ink(4, gloss: 0.35), label = ink(5)
        mesh.box(.prop10, edge, at: V(0, 0.012, 0), size: V(0.30, 0.024, 0.23))
        for sign: Float in [-1, 1] {
            mesh.box(.prop10, board, at: V(sign * 0.145, 0.07, 0), size: V(0.012, 0.12, 0.23))
            mesh.box(.prop10, board, at: V(0, 0.07, sign * 0.11), size: V(0.30, 0.12, 0.012))
            mesh.box(.prop10, edge, at: V(0, 0.129, sign * 0.11), size: V(0.30, 0.004, 0.013))
            mesh.box(.prop10, edge, at: V(sign * 0.145, 0.129, 0), size: V(0.013, 0.004, 0.232))
            mesh.box(.prop10, tape, at: V(-0.080, 0.068, sign * 0.116), size: V(0.027, 0.119, 0.002))
            mesh.box(.prop10, label, at: V(0.062, 0.072, sign * 0.117), size: V(0.113, 0.063, 0.002))
            for j in 0..<14 {
                let width: Float = j.isMultiple(of: 3) ? 0.0045 : 0.0023
                mesh.box(.prop10, ink(6), at: V(0.022 + Float(j) * 0.006, 0.062, sign * 0.1185),
                    size: V(width, 0.025, 0.001))
            }
            mesh.box(.prop10, ink(4), at: V(0.049, 0.089, sign * 0.1185), size: V(0.057, 0.005, 0.001))
        }
        mesh.box(.prop11, board, at: V(0, 0, 0.115), size: V(0.303, 0.010, 0.231))
        mesh.box(.prop11, edge, at: V(0, 0, 0.229), size: V(0.304, 0.011, 0.004))
        mesh.box(.prop11, tape, at: V(0, 0.005, 0.116), size: V(0.30, 0.003, 0.032))
        mesh.box(.prop11, label, at: V(0.054, 0.0065, 0.164), size: V(0.121, 0.002, 0.077))

    }
    private func finishIndividuality(_ sk: inout Skeleton, _ m: LiveMotion) {
        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        guard a.name == "box" else { return }
        let work = a.during(0.04, 0.95, soft: 0.10)
        let open = a.ramp(0.12, 0.25) * (1 - a.ramp(0.83, 0.94))
        let inspect = a.during(0.28, 0.76, soft: 0.12)
        let box = V(0.45, 0, side * 0.025)
        let size = work * w
        sk.put(.prop10, at: box, scale: size)
        let hinge = box + V(0, 0.134, -side * 0.115) * size
        let lid = (near ? eye3 : ry(.pi)) * rx(-2.08 * open)
        sk.put(.prop11, at: hinge, rot: lid, scale: size)
        individualityLook(&sk, pitch: -0.55 * inspect, yaw: 0.10 * sin(a.t * 3) * inspect, w: w)
        sk.move(
            [.head, .earL, .earR] + Array(Bone.prop.prefix(10)),
            by: V(0.025 * inspect, -0.035 * inspect, 0) * w)
        sk.lay(.neck, from: sk.origin(.neck), to: sk.origin(.head), stretched: true)
        for (front, delay) in [(near, Float(0.34)), (!near, Float(0.46))] {
            let enter = a.ramp(delay, delay + 0.10) * (1 - a.ramp(0.77, 0.88))
            let foot: Bone = front ? .handL : .handR
            let goal = V(0.40, 0.058, front ? 0.069 : -0.069)
            let lift = 0.153 * sin(.pi * enter)
            individualityHand(&sk, near: front, to: mix3(sk.origin(foot), goal, enter) + V(0, lift, 0), w: work * w)
        }

    }
}
