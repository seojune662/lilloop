import CoreGraphics
import CoreText
import Foundation
import LoopCore
import simd

/// The firefighter: what it has besides the rig it shares, and how each of its
/// turns (LoopCore/Antics/Firefighter.swift) looks. See Cast.swift.
///
/// Its rig is `Biped`, of which the skeleton is kept and nothing else: the
/// rig lofts a body from one photograph of its side, and that has no front.
/// The head, the helmet, the coat, the air tank, the limbs, the gloves and
/// the boots are made here, and so is everything he handles.
struct FirefighterCast: CastMember {
    // MARK: Paint

    /// Flat colours, one cell each on the first page.
    fileprivate enum Ink: Int, CaseIterable {
        case helmet, helmetTrim, black, charcoal, steel, iron, red, silver
        case lime, skin, hair, white, water, foam, ember, flame
        case spark, coat, trousers, wood, lamp, ginger, cream, pink
        case glass, smoke, gold, belt, maroon, green, soot, rubber

        var hex: Int {
            switch self {
            case .helmet: 0xeeb01a
            case .helmetTrim: 0xb8760a
            case .black: 0x1d1c1a
            case .charcoal: 0x35332f
            case .steel: 0xa9afae
            case .iron: 0x5a5f62
            case .red: 0xd22a1c
            case .silver: 0xdfe3dc
            case .lime: 0xc9d72e
            case .skin: 0xcf9377
            case .hair: 0x2b2118
            case .white: 0xf5f4ef
            case .water: 0x5cb8ff
            case .foam: 0xd3f0ff
            case .ember: 0xff4a14
            case .flame: 0xff9418
            case .spark: 0xffe65c
            case .coat: 0xb39865
            case .trousers: 0x7a6a4c
            case .wood: 0xb98244
            case .lamp: 0xfff2b8
            case .ginger: 0xe9963f
            case .cream: 0xf8e6c8
            case .pink: 0xee8f8f
            case .glass: 0x9fdcef
            case .smoke: 0xc2c2bd
            case .gold: 0xe0b03c
            case .belt: 0x3b3b2e
            case .maroon: 0x93190f
            case .green: 0x46e070
            case .soot: 0x57514a
            case .rubber: 0x2a2927
            }
        }
    }

    private static let swatches = Swatches(Ink.allCases.map(\.hex))

    /// Where each of the pages made here ends up in the texture.
    fileprivate struct Kit {
        let flat: Int, cloth: Int, face: Int
        var kittenFur: Int { face + 2 }
        func ink(_ ink: Ink, gloss: Float = 0, glow: Float = 0, light: Float = 1) -> Paint {
            let kind: Paint.Material = switch ink {
            case .helmet, .helmetTrim: .enamel
            case .skin: .skin
            case .hair: .hair
            case .silver, .gold, .steel, .iron: .metal
            case .coat, .trousers, .belt: .woven
            case .glass: .glass
            case .rubber: .rubber
            default: .plain
            }
            return FirefighterCast.swatches.paint(ink.rawValue, on: flat, gloss: gloss, glow: glow, light: light)
                .finished(kind)
        }
    }

    private func individualityBasePages() -> [CGImage] {
        [Self.swatches.page(), Pages.cloth(), Pages.face()].compactMap { $0 }
    }

    var grade: Grade {
        var g = Grade()
        g.rim = V4(0.06, 0.07, 0.08, 1.2)
        g.light = V4(1.9, 1.1, 1.3, 1)
        g.tone = V4(1.03, 1.01, 0.08, 1.015)
        return g
    }

    // MARK: The body

    /// The spare bones, by what hangs on them.
    fileprivate enum Part {
        static let helmet = Bone.prop0
        static let fingersL = Bone.prop1, fingersR = Bone.prop2
        static let lids = Bone.prop3
        static let nozzle = Bone.prop4
        static let flame = Bone.prop5, tongues = Bone.prop6
        static let puffs: [Bone] = [.prop7, .prop8, .prop9]
        static let axe = Bone.prop11, bottle = Bone.prop12, extinguisher = Bone.prop13
        static let radio = Bone.prop19, radioPulse = Bone.prop20, bottleCap = Bone.prop21
        static let carrierLid = Bone.prop22
        static let kitten = Bone.prop14, kittenHead = Bone.prop15, kittenTail = Bone.prop16
        /// Bones this rig leaves alone, borrowed for the hose and the water.
        static let hose: [Bone] = [
            .cloth0, .cloth1, .cloth2, .cloth3, .cloth4, .cloth5, .wingL, .tipL, .wingR, .tipR, .ball, .pad, .prop23,
        ]
        static let stream = Bone.shinL, splash = Bone.shinR
        static let mist: [Bone] = [.earL, .earR]
        static let drops: [Bone] = Bone.tail
        static let borrowed = hose + drops + [stream, splash] + mist
    }

    /// With Tripo's firefighter (CastFigure) the rig takes the model's shoulders and head.
    func tune(_ study: inout Biped.Study) { CastFigure.tune(&study, .firefighter) }

    func build(_ mesh: inout Skin, paint: Int) {
        let kit = Kit(flat: paint, cloth: paint + 1, face: paint + 2)
        if let whole = CastFigure.whole(.firefighter) {
            // The whole model wears the helmet, turnout gear, gloves and
            // boots; the hose, water, fire and every other prop stay ours.
            props(&mesh, kit)
            buildIndividuality(&mesh, page: paint + 3)
            buildQuietKit(&mesh, page: paint + 3)
            CastFigure.dress(&mesh, whole, rest: Biped(.firefighter).pose(LiveMotion(), view: .wall),
                             removing: CastFigure.body.union([Part.helmet, Part.lids, Part.fingersL, Part.fingersR]))
            return
        }
        // Everything the rig made from the photographs goes: lofted from
        // one side, it has no front. The skeleton under it stays.
        mesh.remove([
            .head, .neck, .trunk, .pelvis, .armL, .armR, .elbowL, .elbowR, .handL, .handR, .thighL, .thighR, .calfL,
            .calfR, .footL, .footR,
        ])
        Body.head(&mesh, kit)
        Body.lids(&mesh, kit, on: Part.lids)
        Body.helmet(&mesh, kit, on: Part.helmet)
        let coatStart = mesh.vertices.count
        Body.trunk(&mesh, kit)
        FireGear.bindHem(&mesh, from: coatStart)
        Body.tank(&mesh, kit)
        for near in [true, false] {
            Body.limbs(&mesh, kit, near: near)
            Body.glove(&mesh, kit, near: near)
        }
        props(&mesh, kit)

        buildIndividuality(&mesh, page: paint + 3)
        buildQuietKit(&mesh, page: paint + 3)
    }

    /// What the turns hold, spray and light.
    private func props(_ mesh: inout Skin, _ kit: Kit) {
        Props.nozzle(&mesh, kit, on: Part.nozzle)
        Props.hose(&mesh, kit, on: Part.hose)
        Props.drops(&mesh, on: Part.drops)
        Props.puffs(&mesh, on: Part.puffs, medium: .vapor)
        Props.puffs(&mesh, on: Part.mist, medium: .spray)
        Props.flame(&mesh, on: Part.flame, tongues: Part.tongues)
        Props.axe(&mesh, kit, on: Part.axe)
        Props.bottle(&mesh, kit, on: Part.bottle)
        Props.extinguisher(&mesh, kit, on: Part.extinguisher)
        Props.kitten(&mesh, kit, body: Part.kitten, head: Part.kittenHead, tail: Part.kittenTail)
    }

    // MARK: Every frame

    func direct(_ m: inout LiveMotion) {
        defer { directIndividuality(&m) }
        guard let take = Take(m), take.w > 0.0005 else { return }
        switch take.name {
        case "hose": hose(&m, take)
        case "salute": salute(&m, take)
        case "flame": flame(&m, take)
        case "axe": axe(&m, take)
        case "flex": flex(&m, take)
        default: break
        }
    }

    func finish(_ sk: inout Skeleton, _ m: LiveMotion) {
        defer { FireGear.drape(&sk) }
        defer { finishQuietKit(&sk, m) }
        defer { finishIndividuality(&sk, m) }
        let home = sk.origin(.trunk)
        for bone in Part.borrowed { sk.hide(bone, at: home) }
        var worn = Worn()
        if let take = Take(m), take.w > 0.0005 {
            switch take.name {
            case "hose": hose(&sk, take, &worn)
            case "salute": salute(&sk, take, &worn)
            case "flame": flame(&sk, take, &worn)
            case "axe": axe(&sk, take, &worn)
            case "flex": flex(&sk, take, &worn)
            default: break
            }
        }
        wear(&sk, m, worn)
    }

    /// What a turn asks of the things he wears.
    fileprivate struct Worn {
        /// How far each hand is closed, and how much of a say the turn has in it.
        var plus: (curl: Float, w: Float)?, minus: (curl: Float, w: Float)?
        /// The helmet somewhere else than on the head, and how far on its way there.
        var helmet: (at: V, rot: Rotation, off: Float)?
        /// Eyes closed, 0...1.
        var lids: Float = 0
        mutating func curl(_ arm: Arm, _ curl: Float, _ w: Float) {
            if arm.z > 0 { plus = (curl, w) } else { minus = (curl, w) }
        }
    }

    /// What is worn follows what wears it: the helmet on the head, the lids
    /// on the eyes and the fingers on the hands. Called last, when the body
    /// is where it will be.
    private func wear(_ sk: inout Skeleton, _ m: LiveMotion, _ worn: Worn) {
        let t = Float(m.seconds)
        // The helmet rides the head and gives a little when he lands or sways.
        let give = 0.05 * Float(m.wobble) + 0.02 * Float(m.load)
        let head = sk.turn(.head)
        var at = sk.origin(.head) + head * Body.helmetSeat, rot = head * rz(Body.helmetTilt + give)
        if let off = worn.helmet {
            at = mix3(at, off.at, off.off)
            rot = Self.slerp(rot, off.rot, off.off)
        }
        sk.put(Part.helmet, at: at, rot: rot)
        // He blinks, and his eyes are heavy when he is tired.
        let beat = t / 3.9 + 0.35 * sin(t * 0.23)
        let part = beat - floor(beat)
        let blink = part < 0.04 ? sin(Float.pi * part / 0.04) : 0
        let lid = max(blink, 0.42 * Float(m.tired), worn.lids)
        sk.attach(Part.lids, to: .head, at: V(0, Body.lidLine, 0), scale: V(1, sat(lid), 1))
        // Hands close into fists to run, to hang from an edge and to climb.
        let busy = max(Float(m.pace) * sat(Float(m.speed) / 1.6), Float(m.grip), Float(m.air) * 0.5)
        let loose = mixf(0.5, 1.5, sat(busy)) + 0.07 * sin(t * 1.3)
        func curl(_ asked: (curl: Float, w: Float)?) -> Float { asked.map { mixf(loose, $0.curl, $0.w) } ?? loose }
        sk.attach(Part.fingersL, to: .handL, at: Body.knuckles, rot: rx(curl(worn.plus)))
        sk.attach(Part.fingersR, to: .handR, at: Body.knuckles, rot: rx(-curl(worn.minus)))
    }
}

// MARK: - Moving the body

extension FirefighterCast {
    fileprivate struct Arm {
        let upper, lower, hand: Bone
        /// +1 for the one at +z, -1 for the other.
        let z: Float
        static let plus = Arm(upper: .armL, lower: .elbowL, hand: .handL, z: 1)
        static let minus = Arm(upper: .armR, lower: .elbowR, hand: .handR, z: -1)
    }
    fileprivate struct Leg {
        let thigh, calf, foot: Bone
        static let plus = Leg(thigh: .thighL, calf: .calfL, foot: .footL)
        static let minus = Leg(thigh: .thighR, calf: .calfR, foot: .footR)
    }

    /// The arm on the viewer's side, the other one, and which way that is:
    /// what is held is held where it can be seen, whichever way he faces.
    fileprivate func sides(_ sk: Skeleton) -> (lead: Arm, off: Arm, z: Float) {
        sk.toViewer.z >= -0.05 ? (Arm.plus, Arm.minus, 1) : (Arm.minus, Arm.plus, -1)
    }

    fileprivate static func slerp(_ a: Rotation, _ b: Rotation, _ t: Float) -> Rotation {
        Rotation(simd_slerp(simd_quatf(a), simd_quatf(b), sat(t)))
    }
    /// A blow that rings and dies away: nothing before it, and it begins without a jump.
    fileprivate static func ring(_ since: Float, _ hertz: Float, _ decay: Float) -> Float {
        since <= 0 ? 0 : exp(-decay * since) * sin(2 * Float.pi * hertz * since)
    }
    /// A weight that lands and is taken up.
    fileprivate static func thump(_ since: Float, _ decay: Float = 8) -> Float {
        since <= 0 ? 0 : since < 0.04 ? ease(since / 0.04) : exp(-decay * (since - 0.04))
    }
    /// Up and down again as `k` goes from 0 to 1.
    fileprivate static func hump(_ k: Float) -> Float { 4 * k * (1 - k) }
    /// From -1 to 1, the same for the same number.
    fileprivate static func chance(_ x: Float) -> Float {
        let v = sin(x * 12.9898) * 43758.547
        return 2 * (v - floor(v)) - 1
    }

    /// Axes for a hand whose fingers point one way and whose palm faces another.
    fileprivate static func hand(_ arm: Arm, fingers: V, palm: V) -> Rotation {
        let y = -simd_normalize(fingers)
        var z = (arm.z > 0 ? -1 : 1) * palm
        z -= simd_dot(z, y) * y
        guard simd_length_squared(z) > 1e-8 else { return Skeleton.swing(from: V(0, -1, 0), to: fingers) }
        z = simd_normalize(z)
        return Rotation(columns: (simd_cross(y, z), y, z))
    }

    /// Bring a hand `w` of the way from where the rig has it to a place,
    /// the elbow toward `pole`. Returns where it got to.
    @discardableResult fileprivate func reach(
        _ sk: inout Skeleton, _ arm: Arm, to target: V, pole: V, hand: Rotation? = nil, w: Float, steadyElbow: Bool = false
    ) -> V {
        let was = sk.origin(arm.hand)
        guard w > 0.0005 else { return was }
        let shoulder = sk.origin(arm.upper)
        let natural = sk.origin(arm.lower) - mix3(shoulder, was, 0.5)
        let wanted = simd_normalize(pole)
        let goal = mix3(was, target, sat(w))
        // The axe uses a transverse, authored hinge guide; blending it
        // along a nearly straight arm could reverse the elbow in one frame.
        let bend = steadyElbow ? wanted : mix3(simd_length(natural) > 0.004 ? simd_normalize(natural) : wanted, wanted, sat(w))
        let before = sk.turn(arm.hand)
        let got = sk.limb(arm.upper, arm.lower, from: shoulder, to: goal, pole: bend)
        sk.put(arm.hand, at: got.end, rot: Self.slerp(before, hand ?? sk.turn(arm.lower), w))
        return got.end
    }

    /// Bring an ankle `w` of the way to a place, the knee ahead, the toes
    /// lifted by `pitch`.
    fileprivate func plant(_ sk: inout Skeleton, _ leg: Leg, ankle: V, pitch: Float = 0, w: Float) {
        guard w > 0.0005 else { return }
        let hip = sk.origin(leg.thigh), was = sk.origin(leg.foot)
        let natural = sk.origin(leg.calf) - mix3(hip, was, 0.5)
        let bend = mix3(simd_length(natural) > 0.004 ? simd_normalize(natural) : right3, right3, sat(w))
        let before = sk.turn(leg.foot)
        let got = sk.limb(leg.thigh, leg.calf, from: hip, to: mix3(was, ankle, sat(w)), pole: bend)
        sk.put(leg.foot, at: got.end, rot: rz(pitch * sat(w)) * before)
    }

    private static let aboveTheFeet = Bone.allCases.filter { $0 != .footL && $0 != .footR }

    /// Move everything but the feet, which stay where they stand: the legs
    /// take up the difference.
    fileprivate func carry(_ sk: inout Skeleton, by shift: V, turn: Rotation = eye3, about pivot: V = .zero) {
        guard simd_length_squared(shift) > 1e-10 || turn != eye3 else { return }
        let legs = [Leg.plus, Leg.minus]
        let ankles = legs.map { sk.origin($0.foot) }
        sk.move(Self.aboveTheFeet, by: shift, turn: turn, about: pivot)
        for (leg, ankle) in zip(legs, ankles) {
            let hip = sk.origin(leg.thigh)
            var pole = sk.origin(leg.calf) - mix3(hip, ankle, 0.5)
            pole.x += 0.04
            sk.limb(leg.thigh, leg.calf, from: hip, to: ankle, pole: pole)
        }
    }
}

// MARK: - The hose

extension FirefighterCast {
    /// Water under pressure: when it comes on and goes off, how fast it
    /// leaves and how it falls.
    fileprivate enum Hose {
        static let open: Float = 1.35, speed: Float = 2.5, gravity: Float = 13.4
        /// Each drop is used again after this long, which is longer than any of them flies.
        static let cycle: Float = 0.56
        static func close(_ take: Take) -> Float { take.length - 1.75 }
        static func pressure(_ take: Take) -> Float { take.span(open, close(take), soft: 0.1) }
        /// The push as it comes on and the lurch as it goes: both ring and die away.
        static func kick(_ t: Float, _ take: Take) -> Float {
            FirefighterCast.ring(t - open, 1.5, 4.2) - 0.7 * FirefighterCast.ring(t - close(take), 1.4, 4.2)
        }
        /// Which way the nozzle points at a moment while the water is on, up from level.
        static func aim(_ t: Float, _ take: Take) -> Float {
            0.70 + 0.22 * sin(1.45 * t + 6.283 * take.seed) + 0.04 * sin(4.1 * t + 2) + 0.28 * kick(t, take)
        }
    }

    fileprivate func hose(_ m: inout LiveMotion, _ take: Take) {
        let on = Hose.pressure(take), kick = Hose.kick(take.t, take)
        let braced = take.rise(0.3, 0.9) * (1 - take.rise(take.length - 1.0, take.length - 0.4))
        m.lean += CGFloat(take.w * (-0.85 * on - 0.8 * kick + 0.1 * braced))
        m.load += CGFloat(take.w * (0.3 * braced + 0.12 * abs(kick)))
        m.gaze += CGFloat(take.w * (0.3 * on - 0.25 * braced))
    }

    fileprivate func hose(_ sk: inout Skeleton, _ take: Take, _ worn: inout Worn) {
        let t = take.t, w = take.w, end = take.length
        let (lead, off, z) = sides(sk)
        let away = take.rise(end - 1.0, end - 0.4)
        // 0 with the nozzle behind his back, 1 with it up and ready.
        let held = take.rise(0.1, 0.8) * (1 - away)
        let on = Hose.pressure(take), kick = Hose.kick(t, take)

        // One foot back and then the other forward, to brace; and home again after.
        let back = take.rise(0.2, 0.5), fore = take.rise(0.5, 0.82)
        let home1 = take.rise(end - 0.95, end - 0.68), home2 = take.rise(end - 0.66, end - 0.38)
        plant(
            &sk, .plus,
            ankle: sk.origin(.footL) + V(0.11 * fore * (1 - home1), 0.05 * (Self.hump(fore) + Self.hump(home1)), 0),
            pitch: 0.25 * (Self.hump(fore) + Self.hump(home1)), w: w)
        plant(
            &sk, .minus,
            ankle: sk.origin(.footR) + V(-0.09 * back * (1 - home2), 0.045 * (Self.hump(back) + Self.hump(home2)), 0),
            pitch: -0.2 * (Self.hump(back) + Self.hump(home2)), w: w)
        // The water pushes him back onto his rear leg.
        carry(&sk, by: V(-0.035 * on - 0.04 * kick, -0.01 * on, 0) * w)

        let hip = sk.origin(.pelvis)
        let theta = mixf(-1.15, Hose.aim(t, take), held) + 0.012 * on * sin(57 * t)
        let dir = V(cos(theta), sin(theta), 0)
        let stowed = hip + V(-0.15, 0.03, z * 0.1)
        let ready = hip + V(0.2 - 0.05 * kick, 0.17 + 0.03 * kick, z * 0.075)
        // Round the hip, not through it.
        let grip = mix3(stowed, ready, held) + V(0, 0.05, z * 0.07) * Self.hump(held)
        let size = ease(held / 0.45) * w
        sk.put(Part.nozzle, at: grip, rot: rz(theta - Float.pi / 2), scale: size)
        let under = V(sin(theta), -cos(theta), 0)
        reach(
            &sk, lead, to: grip - dir * 0.011 - 0.036 * under + V(0, 0, z * 0.031), pole: V(-0.7, -0.45, z * 0.55),
            hand: Self.hand(lead, fingers: mix3(V(0, -1, 0), under, held), palm: V(0, 0, -z)), w: w)
        reach(
            &sk, off, to: grip + dir * 0.077 - 0.036 * under + V(0, 0, -z * 0.035), pole: V(-0.2, -0.9, -z * 0.4),
            hand: Self.hand(off, fingers: under, palm: V(0, 0, z)), w: w * ease(held))
        worn.curl(lead, 1.5, w)
        worn.curl(off, 1.5, w * held)

        // The hose: from the nozzle down to the ground behind him and away.
        let butt = grip - dir * 0.05
        let thick = size * (1 + 0.09 * on)
        let floorY = 0.017 * thick + 0.001
        let ground = V(hip.x - 0.345, floorY, z * 0.189)
        let tail = V(hip.x - 0.63, 0.021 * thick + 0.001, z * 0.203)
        let c1 = butt - dir * 0.16 + V(0, -0.018 + 0.012 * on * sin(9 * t), z * 0.083)
        let c2 = ground + V(0.165, 0, z * 0.002)
        // Continuous loft. Bend outside the coat, then turn tangent to
        // the floor. The seam runs along the outer face without twisting.
        for (k, bone) in Part.hose.enumerated() {
            let u = min(1, Float(k) / Float(Part.hose.count - 2)), v = 1 - u
            let arc = 16 * u * u * v * v
            var p = butt * (v * v * v) + c1 * (3 * v * v * u) + c2 * (3 * v * u * u) + ground * (u * u * u)
            p.z += z * 0.055 * arc
            var run = (c1 - butt) * (v * v) + (c2 - c1) * (2 * v * u) + (ground - c2) * (u * u)
            run.z += z * 0.055 * (32.0 / 3.0) * u * v * (v - u)
            if k == Part.hose.count - 1 { p = tail; run = tail - ground }
            let y = -simd_normalize(run)
            let x = simd_normalize(simd_cross(y, V(0, 0, 1)))
            let r = Rotation(columns: (x, y, simd_cross(x, y)))
            sk.put(bone, at: mix3(butt, p, sat(thick * 6)), rot: r, scale: thick)
        }

        // The water: each drop leaves the way the nozzle pointed when it
        // left, and falls. The first ones lead the jet out and the last
        // ones carry it away.
        let tip = grip + dir * 0.15, shut = Hose.close(take)
        let pressure = take.span(Hose.open, shut, soft: 0.04) * w
        sk.put(Part.stream, at: tip, rot: rz(theta - Float.pi / 2), scale: pressure)
        for (k, bone) in Part.drops.enumerated() {
            let turns = t / Hose.cycle + Float(k) / Float(Part.drops.count)
            let which = floor(turns), age = (turns - which) * Hose.cycle, born = t - age
            guard born > Hose.open, born < shut else { continue }
            let a = Self.chance(Float(k) * 7.3 + which * 3.1), b = Self.chance(Float(k) * 1.7 + which * 9.7)
            let breakup = ease((age - 0.06) / 0.32)
            let angle = Hose.aim(born, take) + (0.004 + 0.030 * breakup) * a
            let v0 = V(cos(angle), sin(angle), 0.026 * b * breakup) * (Hose.speed * (1 + 0.029 * b * breakup))
            let p = tip + v0 * age + V(0, -0.5 * Hose.gravity * age * age, 0)
            guard p.y > 0.003 else { continue }
            let v = v0 + V(0, -Hose.gravity * age, 0)
            let turn = Skeleton.swing(from: up3, to: v) * ry(Float(k) * 2.4)
            let stretch = 0.6 + 0.29 * simd_length(v)
            let wanted = w * ease((t - Hose.open) / 0.04) * (1.04 + (0.06 + breakup * 0.13) * a)
            // A smooth size limit fits the entire particle group above the
            // contact plane, then lets it disappear into the ground spray.
            let reach = Props.dropFloorReach(k, turn: turn, stretch: stretch)
            let ratio = wanted * reach / max(0.000001, p.y - 0.003)
            let s = wanted / pow(1 + pow(ratio, 6), 1.0 / 6)
            sk.put(bone, at: p, rot: turn, scale: V(s, s * stretch, s))
        }
        // Where it comes down, it bursts.
        // Solve backwards for the age of the water that is actually
        // landing. The nozzle was pointed elsewhere when it left.
        var fall: Float = 0.4, along: Float = 0
        for _ in 0..<4 {
            let a = Hose.aim(t - fall, take)
            let up = Hose.speed * sin(a)
            along = Hose.speed * cos(a)
            fall = (up + sqrt(up * up + 2 * Hose.gravity * tip.y)) / Hose.gravity
        }
        let wet = take.span(Hose.open + fall, shut + fall, soft: 0.07) * w
        let impact = V(tip.x + along * fall, 0.002, tip.z)
        sk.put(Part.splash, at: impact, rot: ry(t * 12.8),
               scale: V(1, 0.78 + 0.26 * sin(29 * t), 1) * wet)
        for k in 0..<2 {
            let f = Float(k)
            let beat = 0.5 + 0.5 * sin(21 * t + 3 * f)
            let size = wet * (0.45 + 0.20 * beat), squash = 0.55 + 0.15 * beat
            let height = 0.003 + Props.puffFloorReach * size * squash
            sk.put(
                Part.mist[k], at: V(impact.x + 0.055 * (f - 0.5) + 0.014 * sin(13 * t + f), height, tip.z),
                rot: ry(5 * t + f), scale: V(size, size * squash, size))
        }
    }
}

// MARK: - The salute

extension FirefighterCast {
    fileprivate func salute(_ m: inout LiveMotion, _ take: Take) {
        let at = take.rise(0.1, 0.3) * (1 - take.rise(take.length - 0.8, take.length - 0.56))
        // Caught out: a start, then bolt upright with the chin up.
        let start = Self.ring(take.t - 0.02, 3.4, 9)
        m.load += CGFloat(take.w * (0.3 * start - 0.1 * at))
        m.lean += CGFloat(take.w * (-0.32 * at))
        m.gaze += CGFloat(take.w * at) * (0.38 - m.gaze)
    }

    fileprivate func salute(_ sk: inout Skeleton, _ take: Take, _ worn: inout Worn) {
        let t = take.t, w = take.w, end = take.length
        let up = take.rise(0.1, 0.3), down = take.rise(end - 0.8, end - 0.58)
        let at = up * (1 - down)
        // The hand overshoots the brim and comes back to it.
        let snap = 0.035 * Self.ring(t - 0.27, 5.5, 10) * (1 - down)
        let arm = Arm.plus, other = Arm.minus
        let head = sk.turn(.head)
        let brim = sk.origin(.head) + head * V(0.088, 0.073, 0.07)
        let seam = sk.origin(arm.upper) + V(0.012, -0.318, 0.03)
        let goal = mix3(seam, brim, at) + V(0.05, 0, 0.09) * Self.hump(at) + V(0.2, 1, -0.4) * snap
        let down3 = V(0, -1, 0)
        reach(
            &sk, arm, to: goal, pole: mix3(V(-0.4, -0.3, 0.4), V(0.1, -0.25, 1), at),
            hand: Self.hand(
                arm, fingers: mix3(down3, simd_normalize(V(0.05, 0.42, -0.9)), at),
                palm: mix3(V(0, 0, -1), V(0.35, -0.85, -0.3), at)), w: w)
        reach(
            &sk, other, to: sk.origin(other.upper) + V(0.012, -0.318, -0.03), pole: V(-0.5, -0.2, -0.4),
            hand: Self.hand(other, fingers: down3, palm: V(0, 0, 1)), w: w * ease(take.t / 0.3))
        worn.curl(arm, 0.06, w)
        worn.curl(other, 0.2, w)
    }
}

// MARK: - The fire at his feet

extension FirefighterCast {
    fileprivate enum Fire {
        /// When he notices it, when each stamp lands, and what each leaves of it.
        static let seen: Float = 1.45
        static let stamps: [Float] = [2.25, 2.8, 3.35]
        static let left: [Float] = [0.62, 0.5, 0]
        static let out: Float = 3.35
        /// Where it burns: just ahead of the toes of the leading boot.
        static let spot = V(0.29, 0, 0.063)
    }

    fileprivate func flame(_ m: inout LiveMotion, _ take: Take) {
        let t = take.t, w = take.w
        // He starts back from it, then goes at it.
        let start = Self.ring(t - Fire.seen, 2.2, 4.5)
        var load = 0.3 * abs(start), lean = -1.1 * start
        for s in Fire.stamps {
            load += 0.32 * Self.thump(t - s, 9) - 0.08 * take.span(s - 0.3, s - 0.06, soft: 0.1)
            lean += 0.3 * Self.thump(t - s, 7)
        }
        m.load += CGFloat(w * load)
        m.lean += CGFloat(w * lean)
        // Looking about him, until he smells it.
        let noticed = take.rise(Fire.seen - 0.05, Fire.seen + 0.1), done = take.rise(Fire.out + 0.7, Fire.out + 1.1)
        let look = mixf(0.5 * take.rise(0.1, 0.6), -1.3, noticed) * (1 - done)
        m.gaze += CGFloat(w) * (CGFloat(look) - m.gaze)
    }

    fileprivate func flame(_ sk: inout Skeleton, _ take: Take, _ worn: inout Worn) {
        let t = take.t, w = take.w
        let (lead, off, z) = sides(sk)
        let first = Fire.stamps[0]
        let noticed = take.rise(Fire.seen - 0.05, Fire.seen + 0.1)
        let home = take.rise(Fire.out + 0.3, Fire.out + 0.65)

        // The boot: up with the knee, down hard, three times.
        let rest = sk.origin(.footL)
        let high = V(0.16, 0.35, rest.z), down = V(Fire.spot.x - 0.085, rest.y, rest.z)
        var ankle = rest, toes: Float = 0
        for s in Fire.stamps {
            let raise = take.rise(s - 0.36, s - 0.1), slam = sat((t - (s - 0.08)) / 0.08)
            ankle = mix3(mix3(ankle, high, raise), down, slam * slam)
            toes = mixf(toes, 0.45, raise) * (1 - slam * slam)
        }
        ankle = mix3(ankle, rest, home) + V(0, 0.07 * Self.hump(home), 0)
        let cover = 1 - sat(simd_length(ankle - down) / 0.14)
        carry(&sk, by: V(0.05, -0.015, 0) * (take.rise(first - 0.5, first - 0.2) * (1 - home) * w))
        plant(&sk, .plus, ankle: ankle, pitch: toes, w: w)

        // The fire: it grows while nobody is looking, and each stamp leaves less.
        var level = take.rise(0.15, 0.75) * (1 + 0.3 * take.rise(Fire.seen - 0.4, Fire.seen + 0.5))
        for (k, s) in Fire.stamps.enumerated() { level *= mixf(1, Fire.left[k], sat((t - s + 0.03) / 0.06)) }
        let tall = 1 + 0.16 * sin(19 * t) + 0.09 * sin(31 * t + 1.3), wide = 1 + 0.08 * sin(23 * t + 0.5)
        let squash = 1 - 0.72 * cover, spread = 1 + 0.5 * cover
        let at = Fire.spot + V(0, 0.003, 0)
        sk.put(
            Part.flame, at: at, rot: rz(0.073 * sin(7.3 * t) + 0.038 * sin(13.1 * t)),
            scale: V(level * wide * spread, level * tall * squash, level) * w)
        sk.put(
            Part.tongues, at: at, rot: rz(0.12 * sin(9.1 * t + 2)),
            scale: V(level * spread, level * (1 + 0.3 * sin(27 * t + 0.7)) * squash, level) * w)
        // Smoke from under the boot each time, and the most of it at the last.
        for (k, s) in Fire.stamps.enumerated() {
            let last = k == Fire.stamps.count - 1
            let age = t - s, life: Float = last ? 1.5 : 0.8
            guard age > 0, age < life else { continue }
            let size = pow(sin(Float.pi * age / life), 0.6) * (last ? 1.15 : 0.55) * w
            sk.put(
                Part.puffs[k],
                at: Fire.spot + V(0.03 + 0.05 * sin(3 * age + Float(k)), 0.07 + (last ? 0.42 : 0.34) * age - 0.1 * age * age, 0),
                rot: ry(1.4 * age) * rz(0.6 * age), scale: size)
        }

        // Hands on his hips; thrown up; fists that drive down with the boot; dusted off.
        let idle = take.rise(0.15, 0.6) * (1 - take.rise(Fire.seen + 0.35, Fire.seen + 0.5))
        let up = take.rise(Fire.seen, Fire.seen + 0.14) * (1 - take.rise(first - 0.15, first + 0.05))
        let work = take.rise(first - 0.45, first - 0.2) * (1 - take.rise(Fire.out + 0.9, Fire.out + 1.1))
        let dust = take.rise(Fire.out + 0.6, Fire.out + 0.85) * (1 - take.rise(Fire.out + 1.75, Fire.out + 2.0))
        var drive: Float = 0
        for s in Fire.stamps { drive += Self.thump(t - s, 6) - 0.5 * take.span(s - 0.3, s - 0.08, soft: 0.1) }
        let hip = sk.origin(.pelvis)
        for arm in [lead, off] {
            let s = arm.z, shoulder = sk.origin(arm.upper)
            reach(
                &sk, arm, to: V(hip.x + 0.035, hip.y + 0.035, s * 0.155), pole: V(-0.6, 0.1, s),
                hand: Self.hand(arm, fingers: V(0.5, -0.8, -0.2 * s), palm: V(0, 0, -s)), w: w * idle)
            reach(&sk, arm, to: shoulder + V(0.15, 0.1, s * 0.15), pole: V(-0.2, -0.6, s * 0.8), w: w * up)
            reach(
                &sk, arm, to: shoulder + V(0.13, -0.15 - 0.07 * drive, s * 0.03), pole: V(-0.7, -0.4, s * 0.5),
                w: w * work)
            reach(
                &sk, arm, to: V(hip.x + 0.21, hip.y + 0.17 + 0.05 * s * z * sin(15 * t), s * 0.022),
                pole: V(-0.2, -0.6, s * 0.8), hand: Self.hand(arm, fingers: V(0.8, 0.3 * s * z, -0.3 * s), palm: V(0, 0, -s)),
                w: w * dust)
            worn.curl(arm, mixf(mixf(mixf(1.4, 0.1, up), 1.6, work), 0.15, dust), w * max(idle, up, work, dust))
        }
        // His eyes: on the viewer, then on the fire, then on the viewer again.
        let away = take.rise(0.2, 0.7) * (1 - noticed) + 0.8 * dust
        sk.swivel(.head, ry(-z * 0.75 * away * w))
        sk.swivel(.head, rz(-0.3 * noticed * (1 - take.rise(Fire.out + 0.7, Fire.out + 1.1)) * w))
    }
}

// MARK: - The axe

extension FirefighterCast {
    fileprivate enum Axe {
        /// When the blade arrives, each time, and when it goes onto his shoulder.
        static let chops: [Float] = [1.5, 2.45]
        static let shouldered: Float = 3.05
        /// How far through the swing it is: 0.35 held across the body, 1
        /// overhead, -0.25 driven home. It falls faster and faster, stops,
        /// and rings.
        static func swing(_ take: Take) -> Float {
            var a: Float = 0.35
            for c in chops {
                a = mixf(a, 1, take.rise(c - 0.62, c - 0.2))
                let fall = sat((take.t - (c - 0.17)) / 0.17)
                a = mixf(a, -0.25, fall * fall) - 0.08 * FirefighterCast.ring(take.t - c, 3.2, 7)
            }
            return a
        }
        static func held(_ take: Take) -> Float {
            take.rise(0.5, 0.9) * (1 - take.rise(shouldered - 0.15, shouldered + 0.3))
        }
        static func proud(_ take: Take) -> Float {
            take.rise(shouldered + 0.2, shouldered + 0.6) * (1 - take.rise(take.length - 1.0, take.length - 0.6))
        }
    }

    fileprivate func axe(_ m: inout LiveMotion, _ take: Take) {
        let a = Axe.swing(take), on = Axe.held(take), proud = Axe.proud(take)
        let over = sat((a - 0.35) / 0.65), driven = sat((0.35 - a) / 0.6)
        m.lean += CGFloat(take.w * (on * (-0.8 * over + 1.1 * driven) - 0.3 * proud))
        m.load += CGFloat(take.w * (on * (-0.1 * over + 0.5 * driven) - 0.06 * proud))
        m.gaze += CGFloat(take.w * (on * (0.5 * over - 0.7 * driven) + 0.25 * proud))
    }

    fileprivate func axe(_ sk: inout Skeleton, _ take: Take, _ worn: inout Worn) {
        let w = take.w, end = take.length
        let (lead, off, z) = sides(sk)
        let drawn = take.rise(0.15, 0.7), rest = take.rise(Axe.shouldered - 0.1, Axe.shouldered + 0.5)
        let stow = take.rise(end - 0.95, end - 0.4)
        let a = Axe.swing(take), over = sat((a - 0.35) / 0.65)
        let mid = (sk.origin(.armL) + sk.origin(.armR)) * 0.5, shoulder = sk.origin(lead.upper), hip = sk.origin(.pelvis)
        // Where the lower hand is and which way the haft points, up from ahead:
        // behind his back, in both hands, and on his shoulder.
        let behind = mid + V(-0.13, 0.04, z * 0.1)
        let swung = mid
            + V(
                Make.through([(-0.25, 0.24), (0.35, 0.17), (1, -0.03)], a),
                Make.through([(-0.25, -0.17), (0.35, -0.12), (1, 0.17)], a), z * 0.02)
        let onShoulder = shoulder + V(0.15, -0.02, 0)
        var grip = mix3(behind, swung, drawn), angle = mixf(4.3, Make.through([(-0.25, -0.45), (0.35, 1.15), (1, 2.45)], a), drawn)
        grip = mix3(grip, onShoulder, rest)
        angle = mixf(angle, 2.62, rest)
        grip = mix3(grip, behind, stow)
        angle = mixf(angle, 4.3, stow)
        let dir = V(cos(angle), sin(angle), 0), edge = V(sin(angle), -cos(angle), 0)
        sk.put(Part.axe, at: grip, rot: rz(angle - Float.pi / 2), scale: ease(drawn / 0.5) * (1 - ease((stow - 0.5) / 0.5)) * w)

        // Keep both palms on the haft and inside their real reach. The upper
        // hand slides down toward the lower one during the blow, as on a real
        // axe; an out-of-reach upper target used to snap across the arm limit.
        let lowerSlide = -0.03 * (1 - over) * drawn * (1 - rest)
        let upperSlide = mixf(0.008, 0.16, over)
        reach(
            &sk, lead, to: grip + dir * lowerSlide + V(0, 0, z * 0.01), pole: mix3(V(0.8, -0.4, z * 0.4), V(-0.5, -0.6, z * 0.5), rest),
            hand: Self.hand(lead, fingers: edge, palm: V(0, 0, -z)), w: w, steadyElbow: rest < 1)
        let both = drawn * (1 - rest)
        reach(
            &sk, off, to: grip + dir * upperSlide + V(0, 0, -z * 0.03), pole: V(0.8, 0.4, -z),
            hand: Self.hand(off, fingers: edge, palm: V(0, 0, z)), w: w * both, steadyElbow: true)
        // The other hand goes to his hip while he stands there with it.
        let akimbo = rest * (1 - stow)
        reach(
            &sk, off, to: V(hip.x + 0.035, hip.y + 0.035, -z * 0.155), pole: V(-0.6, 0.1, -z),
            hand: Self.hand(off, fingers: V(0.5, -0.8, 0.2 * z), palm: V(0, 0, z)), w: w * akimbo)
        worn.curl(lead, 1.6, w)
        worn.curl(off, 1.5, w * max(both, akimbo))
    }
}

// MARK: - Showing off

extension FirefighterCast {
    fileprivate enum Flex {
        static let pumps: [Float] = [0.8, 1.35, 1.9]
        static let thumb: Float = 3.15
        static func up(_ take: Take) -> Float { take.rise(0.15, 0.6) * (1 - take.rise(thumb - 0.15, thumb + 0.2)) }
        static func pump(_ take: Take) -> Float {
            var sum: Float = 0
            for p in pumps { sum += FirefighterCast.thump(take.t - p, 5) }
            return min(1, sum)
        }
    }

    fileprivate func flex(_ m: inout LiveMotion, _ take: Take) {
        let up = Flex.up(take), pump = Flex.pump(take)
        let ok = take.rise(Flex.thumb, Flex.thumb + 0.3) * (1 - take.rise(take.length - 0.8, take.length - 0.45))
        // A dip to gather himself, then up on his toes with his chest out.
        m.load += CGFloat(take.w * (0.25 * Self.hump(take.rise(0, 0.4)) - 0.08 * up - 0.04 * pump * up))
        m.lean += CGFloat(take.w * (-0.3 * up - 0.1 * pump * up - 0.15 * ok))
        m.gaze += CGFloat(take.w * (0.15 * up + 0.2 * ok))
    }

    fileprivate func flex(_ sk: inout Skeleton, _ take: Take, _ worn: inout Worn) {
        let t = take.t, w = take.w, end = take.length
        let up = Flex.up(take), pump = Flex.pump(take)
        let ok = take.rise(Flex.thumb - 0.05, Flex.thumb + 0.3) * (1 - take.rise(end - 0.8, end - 0.45))
        let hip = sk.origin(.pelvis)
        for arm in [Arm.plus, Arm.minus] {
            let s = arm.z, shoulder = sk.origin(arm.upper)
            // Elbows out level with the shoulders, fists by the ears.
            reach(
                &sk, arm, to: shoulder + V(0.03, 0.155 + 0.02 * pump, s * (0.112 - 0.04 * pump)), pole: V(-0.1, -0.12, s),
                w: w * up)
        }
        // Then one thumb for whoever is watching, and the other hand on his hip.
        let lift = 0.025 * Self.ring(t - Flex.thumb - 0.25, 3, 6)
        reach(
            &sk, .plus, to: sk.origin(.armL) + V(0.15, 0.0 + lift, 0.13), pole: V(-0.3, -0.8, 0.5),
            hand: Self.hand(.plus, fingers: V(0, 0, -1), palm: V(-1, 0, 0)), w: w * ok)
        reach(
            &sk, .minus, to: V(hip.x + 0.035, hip.y + 0.035, -0.155), pole: V(-0.6, 0.1, -1),
            hand: Self.hand(.minus, fingers: V(0.5, -0.8, 0.2), palm: V(0, 0, 1)), w: w * ok)
        worn.curl(.plus, 1.75, w * max(up, ok))
        worn.curl(.minus, mixf(1.75, 1.4, ok), w * max(up, ok))
        // He admires one arm and then the other.
        let first = take.span(Flex.pumps[0] - 0.2, Flex.pumps[1] - 0.25, soft: 0.14)
        let second = take.span(Flex.pumps[1] - 0.15, Flex.pumps[2] - 0.25, soft: 0.14)
        sk.swivel(.head, ry((0.6 * second - 0.6 * first) * up * w))
        sk.swivel(.head, rx(0.12 * (first - second) * up * w))
    }
}

// MARK: - Making surfaces

extension FirefighterCast {
    fileprivate enum Make {

        /// The same numbers every time.
        struct Dice {
            var state: UInt64
            mutating func roll() -> CGFloat {
                state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return CGFloat((state >> 33) & 0xFFFFFF) / CGFloat(0x1000000)
            }
            mutating func roll(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * roll() }
        }

        static func shade(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
            CGColor(
                srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255,
                alpha: alpha)
        }

        /// A smooth curve through points given in rising order of x.
        static func through(_ keys: [(Float, Float)], _ x: Float) -> Float {
            guard let first = keys.first, let last = keys.last else { return 0 }
            if x <= first.0 { return first.1 }
            if x >= last.0 { return last.1 }
            var i = 0
            while i < keys.count - 2 && keys[i + 1].0 < x { i += 1 }
            let a = keys[i], b = keys[i + 1]
            let before = keys[max(0, i - 1)], after = keys[min(keys.count - 1, i + 2)]
            let width = b.0 - a.0
            let m0 = (b.1 - before.1) / max(0.00001, b.0 - before.0) * width
            let m1 = (after.1 - a.1) / max(0.00001, after.0 - a.0) * width
            let t = (x - a.0) / width, t2 = t * t, t3 = t2 * t
            return (2 * t3 - 3 * t2 + 1) * a.1 + (t3 - 2 * t2 + t) * m0 + (-2 * t3 + 3 * t2) * b.1 + (t3 - t2) * m1
        }

        /// A power that keeps its sign: rounds a circle toward a box below 1.
        static func swell(_ x: Float, _ e: Float) -> Float { x < 0 ? -pow(-x, e) : pow(x, e) }
        static func bump(_ x: Float, _ width: Float) -> Float { exp(-(x / width) * (x / width)) }

        // Surfaces
            /// A surface through a grid of points: `at(v, u)` with both from 0 to 1,
            /// `u` going round when `closed`. Normals come from the grid itself, and
            /// with them a soft light from above that is kept in the colour, as the
            /// photographs keep theirs. `uv` is a place on the paint's page.
            static func surface(
                _ mesh: inout Skin, _ bone: Bone, _ paint: Paint, rows: Int, sides: Int, closed: Bool = true, bake: Float = 1,
                uv: ((Float, Float) -> UV)? = nil, _ at: (Float, Float) -> V
            ) {
                let page = mesh[paint.page]
                let cols = sides + 1
                var grid = [V]()
                grid.reserveCapacity((rows + 1) * cols)
                var centre = V.zero
                for j in 0...rows {
                    let v = Float(j) / Float(rows)
                    for i in 0...sides {
                        let p = at(v, Float(closed && i == sides ? 0 : i) / Float(sides))
                        grid.append(p)
                        centre += p
                    }
                }
                centre /= Float(grid.count)
                var normals = [V](repeating: .zero, count: grid.count)
                var outward: Float = 0
                for j in 0...rows {
                    for i in 0...sides {
                        let left = closed ? (i == 0 ? sides - 1 : i - 1) : max(0, i - 1)
                        let right = closed ? (i == sides ? 1 : i + 1) : min(sides, i + 1)
                        let du = grid[j * cols + right] - grid[j * cols + left]
                        let dv = grid[min(rows, j + 1) * cols + i] - grid[max(0, j - 1) * cols + i]
                        var n = simd_cross(dv, du)
                        let size = simd_length(n)
                        n = size > 1e-10 ? n / size : .zero
                        normals[j * cols + i] = n
                        outward += simd_dot(n, grid[j * cols + i] - centre)
                    }
                }
                if outward < 0 { normals = normals.map { -$0 } }
                // Where a ring has closed to a point, take the direction of the ring next to it.
                for j in [0, rows] where rows > 1 {
                    let next = j == 0 ? 1 : rows - 1
                    var sum = V.zero
                    var lost = false
                    for i in 0...sides {
                        sum += normals[next * cols + i]
                        if simd_length_squared(normals[j * cols + i]) < 0.5 { lost = true }
                    }
                    if lost, simd_length_squared(sum) > 1e-8 {
                        let n = simd_normalize(sum)
                        for i in 0...sides { normals[j * cols + i] = n }
                    }
                }
                let base = UInt32(mesh.vertices.count)
                var bounds = mesh.regions[bone.rawValue]
                for j in 0...rows {
                    let v = Float(j) / Float(rows)
                    for i in 0...sides {
                        let p = grid[j * cols + i]
                        var n = normals[j * cols + i]
                        if simd_length_squared(n) < 0.5 { n = up3 }
                        bounds.add(p)
                        let lit = 0.86 + 0.17 * n.y + 0.03 * n.x - 0.06 * max(0, -n.y) * max(0, -n.y)
                        let tex = page.tex(uv?(v, Float(i) / Float(sides)) ?? paint.at)
                        mesh.vertices.append(
                            MeshPoint(
                                point: V4(p, Float(bone.rawValue)), normal: V4(n, paint.light * mixf(1, lit, bake)),
                                uv: V4(tex.x, tex.y, paint.material.rawValue, paint.finish)))
                        if j < rows && i < sides {
                            let a = base + UInt32(j * cols + i), b = a + 1, c = a + UInt32(cols), d = c + 1
                            mesh.indices += [a, b, c, b, d, c]
                        }
                    }
                }
                mesh.regions[bone.rawValue] = bounds
            }

            /// A round bar through a list of heights and radii along the y axis of
            /// `rot`, lit like `surface`. `flat` narrows it across (in z).
            static func turned(
                _ mesh: inout Skin, _ bone: Bone, _ paint: Paint, at centre: V = .zero, rot: Rotation = eye3, profile: [(y: Float, r: Float)],
                flat: Float = 1, sides: Int = 14, bake: Float = 1
            ) {
                guard profile.count >= 2 else { return }
                let last = Float(profile.count - 1)
                surface(&mesh, bone, paint, rows: profile.count - 1, sides: sides, bake: bake) { v, u in
                    let ring = profile[Int((v * last).rounded())]
                    let angle = (u - 0.5) * 2 * Float.pi
                    return centre + rot * V(cos(angle) * ring.r, ring.y, sin(angle) * ring.r * flat)
                }
            }

            /// A bar with round ends from one point to another.
            static func bar(
                _ mesh: inout Skin, _ bone: Bone, _ paint: Paint, from a: V, to b: V, radius: Float, end: Float? = nil, flat: Float = 1,
                sides: Int = 10, bake: Float = 1
            ) {
                let d = b - a
                let length = simd_length(d)
                guard length > 0.00001 else { return }
                let r1 = end ?? radius
                var profile = [(y: Float, r: Float)]()
                for k in 0...3 {
                    let angle = (Float(k) / 3 - 1) * Float.pi / 2
                    profile.append((y: radius * sin(angle), r: max(0.00002, radius * cos(angle))))
                }
                for k in 0...3 {
                    let angle = Float(k) / 3 * Float.pi / 2
                    profile.append((y: length + r1 * sin(angle), r: max(0.00002, r1 * cos(angle))))
                }
                turned(
                    &mesh, bone, paint, at: a, rot: Skeleton.swing(from: up3, to: d), profile: profile, flat: flat, sides: sides,
                    bake: bake)
            }

            /// An ellipsoid, lit like `surface`.
            static func blob(
                _ mesh: inout Skin, _ bone: Bone, _ paint: Paint, at centre: V = .zero, radii: V, rot: Rotation = eye3, rows: Int = 10,
                sides: Int = 14, bake: Float = 1
            ) {
                surface(&mesh, bone, paint, rows: rows, sides: sides, bake: bake) { v, u in
                    let phi = (0.5 - v) * Float.pi, angle = (u - 0.5) * 2 * Float.pi
                    let ring = max(0.0002, cos(phi))
                    return centre + rot * (V(cos(angle) * ring, sin(phi), sin(angle) * ring) * radii)
                }
            }

            /// A band of reflective tape round a limb or the coat: yellow, silver,
            /// yellow. The yellow shines by itself a little and the silver is
            /// polished, so that it catches the light as the body turns.
            static func tape(
                _ mesh: inout Skin, _ bone: Bone, _ kit: Kit, from top: Float, to bottom: Float, sides: Int = 18,
                ring: (_ y: Float, _ angle: Float) -> V
            ) {
                FireGear.tape(&mesh, bone, Body.gear(kit), top: top, bottom: bottom, at: ring)
            }

    }
}

// MARK: - The parts

extension FirefighterCast {
fileprivate enum Body {

    // The head, in the axes of its bone: the origin is where the rig turns
    // it, under the ear; x is ahead and y up.
    private static let study = HeadStudy(.firefighter)
    static let chin = study.chin, crown = study.crown

    static func skull(_ y: Float, _ angle: Float) -> V {
        study.point(y, angle)
    }

    static func head(_ mesh: inout Skin, _ kit: Kit) {
        let skin = Paint(kit.face, 0.5, 0.5).finished(PortraitMaterial.available ? .photograph : .plain)
        Make.surface(&mesh, .head, skin, rows: 60, sides: 84, uv: { v, u in UV(u, v * 256 / Float(Pages.faceTall)) }) { v, u in
            skull(mixf(crown, chin, v), (u - 0.5) * 2 * Float.pi)
        }
        for side: Float in [1, -1] {
            study.ear(&mesh, side: side, skin: kit.ink(.skin, light: 0.96))
        }
        // A nape between the moving mandible and collar. The sternomastoid
        // rolls toward the clavicle at the base of the neck.
        Make.surface(&mesh, .neck, kit.ink(.skin, light: 0.93), rows: 24, sides: 40) { v, u in
            let a = (u - 0.5) * 2 * Float.pi
            let tendon = 0.0019 * Make.bump(abs(a) - 1.9 + 1.25 * v, 0.22) * sin(v * .pi)
            let r: Float = 0.031 + 0.006 * pow(1 - v, 2) + 0.011 * pow(v, 5) + tendon
            return V(0.012 + r * cos(a), mixf(0.038, -0.087, v), r * sin(a))
        }
    }

    /// Lids over both eyes on a bone of their own, hung at the brow: drawn
    /// down by its height, from nothing (open) to all of it (shut).
    static let lidLine: Float = 0.0548

    static func lids(_ mesh: inout Skin, _ kit: Kit, on bone: Bone) {
        for side: Float in [1, -1] {
            Make.surface(&mesh, bone, kit.ink(.skin, light: 0.84), rows: 3, sides: 5, closed: false) { v, u in
                let y = mixf(lidLine, 0.0452, v)
                let across = mixf(0.0078, 0.0302, u) / study.width(y)
                var p = skull(y, side * asin(min(1, across)))
                p.x += 0.0017
                return p - V(0, lidLine, 0)
            }
        }
    }

    // The helmet, in axes of its own: the origin in the middle of the
    // brim, y up through the crown. It sits on the head tipped back.
    static let helmetSeat = V(0.033, 0.072, 0), helmetTilt: Float = 0.135

    static func dome(_ lat: Float, _ angle: Float, lift: Float = 0) -> V {
        let c = cos(angle), s = sin(angle)
        let ring = pow(max(0, cos(lat)), 0.82)
        // Ribs that run from the brim toward the crown, and a comb over the top.
        let ribs = 1 + 0.03 * pow(max(0, cos(4 * angle)), 10) * sin(2 * max(0, lat)) + lift
        var p = V(0.0735 * ring * c * ribs, 0.087 * sin(lat) * (1 + lift), 0.0675 * ring * s * ribs)
        let comb = 0.0058 * Make.bump(p.z, 0.0085) * sat(1.2 - abs(lat - 0.9) * 0.2)
        let out = V(p.x, p.y, 0)
        if simd_length_squared(out) > 1e-10 { p += simd_normalize(out) * comb }
        return p
    }

    static func helmet(_ mesh: inout Skin, _ kit: Kit, on bone: Bone) {
        let shell = kit.ink(.helmet, gloss: 0.76, light: 0.943)
        Make.surface(&mesh, bone, shell, rows: 36, sides: 84, bake: 0.45) { v, u in
            dome(mixf(Float.pi / 2, -0.10, v), (u - 0.5) * 2 * Float.pi)
        }
        // The brim: short in front, long behind to shed water off the neck.
        Make.surface(&mesh, bone, shell, rows: 16, sides: 72, bake: 0.58) { v, u in
            let angle = (u - 0.5) * 2 * Float.pi, round = v * 2 * Float.pi
            let behind = (1 - cos(angle)) / 2
            let inner: Float = 0.060, outer = 0.0945 + 0.017 * pow(behind, 1.6)
            let reach = (inner + outer) / 2 + (outer - inner) / 2 * cos(round)
            let along = (reach - inner) / (outer - inner)
            let y = -0.001 - (0.011 + 0.012 * behind) * along * along + 0.0034 * sin(round)
            return V(reach * cos(angle), y, reach * sin(angle) * 0.9)
        }
        // The black rubber rim follows the actual dip of the brim.
        let edge = (0...80).map { i -> V in
            let a = Float(i) / 40 * .pi
            let behind = (1 - cos(a)) / 2
            let r = 0.0945 + 0.017 * pow(behind, 1.6)
            return V(r * cos(a), -0.012 - 0.012 * behind, r * sin(a) * 0.9)
        }
        mesh.aerialTube(bone, kit.ink(.charcoal, gloss: 0.25), edge, radius: 0.0023, sides: 8)
        let band = (0...84).map { dome(0.003, Float($0) / 42 * .pi, lift: 0.004) }
        mesh.aerialTube(bone, kit.ink(.helmetTrim, gloss: 0.34), band, radius: 0.0021)
        // Lining and headband, dark under the shell.
        Make.blob(&mesh, bone, kit.ink(.black), at: V(0, 0.001, 0), radii: V(0.066, 0.011, 0.060), rows: 6, sides: 20)
        // The front piece, standing on the brim against the shell.
        let badge = Paint(kit.face, 0, 0, gloss: 0.5)
        Make.surface(
            &mesh, bone, badge, rows: 16, sides: 14, closed: false,
            uv: { v, u in Pages.spot(Pages.badge, 1 - u, v, tall: Pages.faceTall) }
        ) { v, u in
            dome(mixf(0.80, 0.05, v), mixf(-0.37, 0.37, u), lift: 0.05)
        }
        let trim = kit.ink(.helmetTrim, gloss: 0.42)
        let reflector = kit.ink(.silver, gloss: 0.41, light: 0.96)
        let dark = kit.ink(.black, gloss: 0.21)
        let metal = kit.ink(.steel, gloss: 0.69)
        for side: Float in [1, -1] {
            for start: Float in [0.65, 1.56, 2.51] {
                // Small cuttable strips, splayed towards the brow.
                Make.surface(&mesh, bone, reflector, rows: 16, sides: 9, closed: false) { v, u in
                    let span = 0.138 * (1 - 0.32 * v)
                    let a = (start + (u - 0.5) * 2 * span + 0.16 * v) * side
                    let lat = (start == 1.56 ? 0.54 : 0.19) + 0.32 * v
                    return dome(lat, a, lift: 0.013)
                }
            }
            for yaw: Float in [0.76, 2.30] {
                let bead = (0...35).map { j -> V in
                    let f = Float(j) / 35
                    return dome(mixf(0.08, 1.44, f), side * (yaw + 0.07 * f), lift: 0.003)
                }
                mesh.aerialTube(bone, shell, bead, radius: 0.0026, sides: 9)
            }
            let latch = dome(0.085, 1.76 * side, lift: 0.018)
            mesh.block(bone, dark, at: latch, radii: V(0.012, 0.006, 0.0036), square: 2.5)
            mesh.rod(bone, metal, from: latch, to: latch + V(0, 0, side * 0.004),
                     radius: 0.003, rounded: false, sides: 6)
            // A sealed lamp on a two-piece clamp, with retaining ring,
            // reflector, recessed hot centre and a tinted outer window.
            let z = side * 0.072
            let turn = rz(-Float.pi / 2 + 0.064)
            let p = V(-0.008, 0.022, z)
            mesh.block(bone, trim, at: p + V(0.018, -0.004, -side * 0.007),
                       radii: V(0.012, 0.013, 0.008), square: 2.2)
            mesh.lathe(bone, dark, at: p, rot: turn, profile: [
                (-0.002, 0.0003), (0, 0.009), (0.005, 0.0095), (0.007, 0.008),
                (0.033, 0.008), (0.039, 0.011), (0.049, 0.011), (0.05, 0.009),
            ], sides: 22)
            for d: Float in [0.009, 0.021, 0.034] {
                mesh.lathe(bone, kit.ink(.iron, gloss: 0.32), at: p, rot: turn,
                           profile: [(d, 0.008), (d + 0.001, 0.009), (d + 0.003, 0.009), (d + 0.004, 0.008)], sides: 18)
            }
            mesh.lathe(bone, metal, at: p, rot: turn,
                       profile: [(0.048, 0.011), (0.050, 0.0113), (0.052, 0.010), (0.052, 0.008)], sides: 24)
            mesh.ball(bone, kit.ink(.lamp, gloss: 0.69, glow: 0.6).finished(.glass),
                      at: p + turn * V(0, 0.050, 0), radii: V(0.0026, 0.008, 0.008), rings: 9, sides: 20)
        }
        // The neck shroud hangs out of the inner shell. It has enough
        // clearance to move past the ear as the helmet is lifted.
        func curtain(_ v: Float, _ u: Float) -> V {
            let a = mixf(1.48, 2 * .pi - 1.48, u)
            let tuck = sin(.pi * u)
            let y = mixf(-0.005, -0.066 - 0.023 * tuck, v) - 0.002 * sin(17 * u) * v
            let flare = 1 + 0.088 * v + 0.11 * v * v * tuck
            let pleat = v * (0.0022 * sin(26 * u + 1.6 * v) + 0.0018 * sin(45 * u - 2 * v))
            return V(-0.0005 + (0.061 * flare + pleat) * cos(a), y, (0.057 * flare + pleat) * sin(a))
        }
        let skirt = kit.ink(.charcoal, gloss: 0.08, light: 1.22).finished(.woven)
        Make.surface(&mesh, bone, skirt, rows: 20, sides: 52, closed: false, curtain)
        for v: Float in [0.924, 1] {
            let path = (0...52).map { curtain(v, Float($0) / 52) }
            mesh.aerialTube(bone, v == 1 ? dark : kit.ink(.soot), path, radius: v == 1 ? 0.00165 : 0.00083)
        }
        // Follow the cheek with a flat webbing strap, from its swivel at
        // the liner to a cushioned cup just below the jaw.
        let web = kit.ink(.charcoal, light: 0.81).finished(.woven)
        let pathX: [(Float, Float)] = [(0, 0.008), (0.42, 0.014), (0.71, 0.021), (0.91, 0.030), (1, 0.032)]
        let pathY: [(Float, Float)] = [(0, -0.003), (0.42, -0.049), (0.71, -0.077), (0.91, -0.092), (1, -0.097)]
        let pathZ: [(Float, Float)] = [(0, 0.056), (0.42, 0.045), (0.71, 0.0365), (0.91, 0.021), (1, 0.008)]
        for side: Float in [1, -1] {
            func strap(_ t: Float) -> V {
                V(AerialRig.profile(pathX, t), AerialRig.profile(pathY, t), side * AerialRig.profile(pathZ, t))
            }
            Make.surface(&mesh, bone, web, rows: 32, sides: 12) { v, u in
                let a = u * 2 * Float.pi, roll = 1.25 * ease((v - 0.4) / 0.59)
                let thickness = 0.00135 * sin(a)
                return strap(v) + V(0.0051 * cos(a), -sin(roll) * thickness, side * cos(roll) * thickness)
            }
            Make.blob(&mesh, bone, kit.ink(.black), at: strap(0.51),
                      radii: V(0.0072, 0.0063, 0.0023), rot: rz(0.23), rows: 9, sides: 16)
            Make.blob(&mesh, bone, kit.ink(.steel, gloss: 0.55), at: strap(0.51) + V(0, 0, side * 0.0021),
                      radii: V(0.002, 0.002, 0.0009), rows: 6, sides: 12)
        }
        Make.blob(&mesh, bone, web, at: V(0.031, -0.096, 0), radii: V(0.011, 0.0045, 0.018), rows: 12, sides: 24)
    }

    // The coat, in the axes of the trunk: the origin between the hips.
    static let coatTop: Float = 0.316, coatHem: Float = -0.042
    static let coatMiddle: [(Float, Float)] = [
        (-0.042, 0.015), (0.0, 0.015), (0.05, 0.015), (0.09, 0.017), (0.15, 0.021), (0.20, 0.022), (0.245, 0.019),
        (0.268, 0.016), (0.285, 0.014), (0.300, 0.014), (0.316, 0.014),
    ]
    static let coatDeep: [(Float, Float)] = [
        (-0.042, 0.105), (0.0, 0.099), (0.05, 0.091), (0.09, 0.090), (0.15, 0.093), (0.20, 0.095), (0.245, 0.090),
        (0.268, 0.080), (0.285, 0.066), (0.300, 0.053), (0.316, 0.041),
    ]
    static let coatWide: [(Float, Float)] = [
        (-0.042, 0.136), (0.0, 0.126), (0.05, 0.111), (0.09, 0.107), (0.15, 0.108), (0.20, 0.110), (0.245, 0.108),
        (0.268, 0.100), (0.285, 0.083), (0.300, 0.060), (0.316, 0.041),
    ]

    static func coat(_ y: Float, _ angle: Float, out: Float = 0) -> V {
        FireGear.coat(y, angle, out: out)
    }

    static func gear(_ kit: Kit) -> FireGear.Paints {
        FireGear.Paints(canvas: kit.ink(.coat, gloss: 0.035), dark: kit.ink(.soot, light: 0.82),
                        thread: kit.ink(.coat, light: 1.13), webbing: kit.ink(.belt, gloss: 0.08),
                        steel: kit.ink(.steel, gloss: 0.65), rubber: kit.ink(.rubber, gloss: 0.12),
                        silver: kit.ink(.silver, gloss: 0.35, light: 0.92).finished(.woven),
                        lime: kit.ink(.lime, gloss: 0.12, glow: 0.06).finished(.woven))
    }

    static func trunk(_ mesh: inout Skin, _ kit: Kit) {
        let cloth = Paint(kit.cloth, 0.5, 0.2).finished(.woven)
        let tall = Float(Pages.coat.height) / 512
        Make.surface(&mesh, .trunk, cloth, rows: 64, sides: 64,
                     uv: { v, u in UV(u, min(v, 0.999) * tall) }) { v, u in
            let angle = (u - 0.5) * 2 * Float.pi
            if v > 0.985 { return V(0.014, coatHem + 0.004, 0) + V(cos(angle), 0, sin(angle)) * 0.03 }
            return coat(mixf(coatTop, coatHem, v / 0.97), angle)
        }
        let p = gear(kit)
        FireGear.jacket(&mesh, p)
        Make.tape(&mesh, .trunk, kit, from: 0.214, to: 0.172) { y, angle in coat(y, angle, out: 0.0020) }
        Make.tape(&mesh, .trunk, kit, from: 0.034, to: -0.012) { y, angle in coat(y, angle, out: 0.0020) }
        let handset = coat(0.239, -0.5, out: 0.004)
        let turn = ry(0.50) * rz(0.24)
        mesh.box(.trunk, kit.ink(.black, gloss: 0.18), at:handset,size: V(0.027,0.044,0.034),rot:turn)
        for k in 0..<4 {
            mesh.box(.trunk, kit.ink(.iron,gloss:0.42), at:handset + turn * V(0.014, Float(k) * 0.006 - 0.013,0),
                size:V(0.002,0.002,0.025),rot:turn)
        }
        mesh.box(.trunk, kit.ink(.red), at:handset + turn * V(0.014,0.013,0.007),
            size:V(0.003,0.008,0.009),rot:turn)
        // Trousers remain inside the layered skirt when the hips bend.
        Make.blob(&mesh, .pelvis, kit.ink(.trousers, light: 0.9), at: V(0.004, -0.012, 0),
                  radii: V(0.084, 0.066, 0.114), rows: 14, sides: 28)
    }

    static func tank(_ mesh: inout Skin, _ kit: Kit) {
        FireGear.tank(&mesh, gear(kit), label: kit.ink(.white, light: 0.85), red: kit.ink(.red),
                      gauge: kit.ink(.cream, gloss: 0.22))
    }

    /// One length of sleeve or trouser leg down the y axis of its bone,
    /// with round ends that stay inside the joints as they bend. `profile`
    /// is its radius at each height, from the lower end up.
    static func tube(
        _ mesh: inout Skin, _ bone: Bone, _ kit: Kit, _ area: CGRect, _ profile: [(Float, Float)], cap: Float,
        tip: Float, flat: Float = 0.96, mirrored: Bool = false
    ) {
        let bottom = profile[0].0, top = profile[profile.count - 1].0
        Make.surface(
            &mesh, bone, Paint(kit.cloth, 0.5, 0.2).finished(.woven), rows: 48, sides: 40,
            uv: { v, u in Pages.spot(area, mirrored ? 1 - u : u, 0.02 + 0.96 * v) }
        ) { v, u in
            let angle = (u - 0.5) * 2 * Float.pi
            let y: Float, r: Float
            if v < 0.16 {
                let turn = (1 - v / 0.16) * Float.pi / 2
                r = max(0.0003, Make.through(profile, top) * cos(turn)); y = top + cap * sin(turn)
            } else if v > 0.86 {
                let turn = (v - 0.86) / 0.14 * Float.pi / 2
                r = max(0.0003, Make.through(profile, bottom) * cos(turn)); y = bottom - tip * sin(turn)
            } else {
                y = mixf(top, bottom, (v - 0.16) / 0.70); r = Make.through(profile, y)
            }
            // Bunched canvas above the guard, with smaller folds at the
            // stitched edge of the reflective band.
            let gather = sin(.pi * v) * (0.55 + 0.45 * cos(11 * v))
            let crease = sin(36 * v + 2.3 * sin(angle * 2)) + 0.55 * sin(9 * angle - 3 * v)
            let cuff = bone == .elbowL || bone == .elbowR
            let arm = bone == .armL || bone == .armR
            let shoulder = arm ? (1 - ease((top - y) / 0.086)) : 0
            let seal = cuff ? ease((-y - 0.112) / 0.032) : 0
            let rumple = 0.042 * crease * gather
            let pleats = 0.024 * sin(55 * v + 3 * sin(angle * 2 + 6 * v)) * (1 - seal)
            let tape: Float
            if arm { tape = abs(y + 0.102) / 0.027 }
            else if cuff { tape = abs(y + 0.096) / 0.026 }
            else if bone == .calfL || bone == .calfR { tape = abs(y + 0.142) / 0.032 }
            else { tape = 2 }
            let fold = (rumple + pleats) * (0.29 + 0.71 * ease((tape - 0.8) / 0.31))
            let radius = r * (1 + fold - 0.22 * seal)
            let slope = 0.009 * shoulder * (mirrored ? 1 : -1)
            return V(radius * cos(angle), y, radius * sin(angle) * flat + slope)
        }
    }

    static let upperArm: [(Float, Float)] = [(-0.166, 0.0455), (-0.11, 0.05), (-0.05, 0.055), (0.0, 0.055)]
    static let foreArm: [(Float, Float)] = [(-0.158, 0.035), (-0.131, 0.036), (-0.10, 0.041), (-0.04, 0.0455), (0.0, 0.0465)]
    static let thigh: [(Float, Float)] = [(-0.236, 0.0615), (-0.15, 0.066), (-0.074, 0.069), (-0.046, 0.064), (0.0, 0.055)]
    static let shin: [(Float, Float)] = [(-0.186, 0.0555), (-0.12, 0.0585), (-0.05, 0.0605), (0.0, 0.0615)]

    static func limbs(_ mesh: inout Skin, _ kit: Kit, near: Bool) {
        let upper: Bone = near ? .armL : .armR, fore: Bone = near ? .elbowL : .elbowR
        tube(&mesh, upper, kit, Pages.sleeve, upperArm, cap: 0.039, tip: 0.022, mirrored: !near)
        tube(&mesh, fore, kit, Pages.cuff, foreArm, cap: 0.022, tip: 0.012, mirrored: !near)
        Make.tape(&mesh, upper, kit, from: -0.082, to: -0.122, sides: 14) { y, angle in
            let r = Make.through(upperArm, y) + 0.0036
            return V(r * cos(angle), y, r * sin(angle) * 0.96)
        }
        Make.tape(&mesh, fore, kit, from: -0.078, to: -0.114, sides: 14) { y, angle in
            let r = Make.through(foreArm, y) + 0.0036
            return V(r * cos(angle), y, r * sin(angle) * 0.96)
        }
        let high: Bone = near ? .thighL : .thighR, low: Bone = near ? .calfL : .calfR
        tube(&mesh, high, kit, Pages.thigh, thigh, cap: 0.032, tip: 0.028, flat: 0.94, mirrored: !near)
        tube(&mesh, low, kit, Pages.shin, shin, cap: 0.028, tip: 0.006, flat: 0.95, mirrored: !near)
        Make.tape(&mesh, low, kit, from: -0.118, to: -0.166, sides: 16) { y, angle in
            let r = Make.through(shin, y) + 0.0031
            return V(r * cos(angle), y, r * sin(angle) * 0.95)
        }
        let side: Float = near ? 1 : -1
        let p = gear(kit)
        FireGear.armhole(&mesh, upper, side: side, paint: p.canvas)
        FireGear.joint(&mesh, upper: upper, lower: fore, length: 0.166, span: 0.022,
                       radii: (0.048, 0.045), paint: p.canvas)
        FireGear.joint(&mesh, upper: high, lower: low, length: 0.236, span: 0.027,
                       radii: (0.0625, 0.0605), paint: kit.ink(.trousers, light: 1.2))
        for (bone, profile) in [(upper, upperArm), (fore, foreArm), (high, thigh), (low, shin)] {
            let length = abs(profile[0].0)
            let path = (0...36).map { i -> V in
                let y = mixf(-0.016, -length + 0.014, Float(i) / 36), a = side * 1.95
                let r = Make.through(profile, y) + 0.0009
                return V(r * cos(a), y, r * sin(a) * 0.96)
            }
            FireGear.seam(&mesh, bone, path, ink: p.dark, thread: p.thread)
        }
        var trousers = p; trousers.canvas = kit.ink(.trousers, light: 1.2)
        FireGear.pocket(&mesh, high, trousers, width: 0.076, height: 0.072, depth: 0.007) { v, u in
            let x = -0.006 + (u - 0.5) * 0.076, y = mixf(-0.155, -0.083, v)
            let r = Make.through(thigh, y) + 0.0014
            return V(x, y, side * 0.94 * sqrt(max(0.0001, r * r - x * x)))
        }
        for y: Float in [-0.178, -0.187] {
            FireGear.seam(&mesh, low, (0...48).map { i -> V in
                let a = Float(i) / 48 * 2 * .pi, r = Make.through(shin, y) + 0.001
                return V(r * cos(a), y + 0.001 * sin(3 * a), r * sin(a) * 0.95)
            }, ink: p.dark, thread: p.thread, double: false)
        }
        boot(&mesh, kit, near ? .footL : .footR)
    }

    // A boot, in the axes of the foot: the ankle at the origin, the toes
    // ahead and the sole this far below.
    static let sole: Float = -0.085

    static func boot(_ mesh: inout Skin, _ kit: Kit, _ bone: Bone) {
        let wide: [(Float, Float)] = [(0, 0.018), (0.06, 0.033), (0.25, 0.040), (0.55, 0.0445), (0.80, 0.043), (0.94, 0.031), (1.0, 0.003)]
        let tall: [(Float, Float)] = [
            (0, 0.036), (0.05, 0.076), (0.2, 0.100), (0.38, 0.100), (0.52, 0.072), (0.7, 0.054), (0.9, 0.046),
            (0.97, 0.032), (1.0, 0.010),
        ]
        func last(_ t: Float, _ round: Float, grow: Float, height: Float?) -> V {
            let w = Make.through(wide, t) + grow, h = height ?? (Make.through(tall, t) + grow)
            return V(
                -0.050 + 0.170 * t + (t < 0.5 ? -grow : grow) * 0.6, sole + h / 2 + h / 2 * Make.swell(sin(round), 0.62),
                w * Make.swell(cos(round), 0.62))
        }
        Make.surface(&mesh, bone, kit.ink(.rubber, gloss: 0.32, light: 1.64), rows: 38, sides: 30) { v, u in
            last(v, u * 2 * Float.pi, grow: 0, height: nil)
        }
        // The sole, a welt round it, and the heel.
        Make.surface(&mesh, bone, kit.ink(.black, light: 0.9), rows: 22, sides: 12) { v, u in
            last(v, u * 2 * Float.pi, grow: 0.003, height: 0.014)
        }
        mesh.box(bone, kit.ink(.black, light: 0.9), at: V(-0.028, sole + 0.004, 0), size: V(0.046, 0.012, 0.074))
        // The cap over the toes, polished.
        Make.blob(
            &mesh, bone, kit.ink(.charcoal, gloss: 0.7, light: 1.3), at: V(0.083, sole + 0.027, 0),
            radii: V(0.036, 0.0235, 0.041), rows: 8, sides: 14)
        // What goes up into the trouser leg.
        Make.turned(
            &mesh, bone, kit.ink(.rubber, gloss: 0.3, light: 1.4), at: V(-0.001, 0, 0),
            profile: [(-0.05, 0.038), (-0.023, 0.041), (0.0, 0.039), (0.018, 0.036), (0.043, 0.031), (0.045, 0.029)], sides: 22)
        // Loops to pull it on by.
        for side: Float in [1, -1] {
            Make.bar(
                &mesh, bone, kit.ink(.lime, glow: 0.3), from: V(-0.006, -0.009, side * 0.038), to: V(-0.006, 0.011, side * 0.037),
                radius: 0.0045, flat: 0.5, sides: 6)
        }
    }

    // The glove, in the axes of the hand: the wrist at the origin, the
    // fingers toward -y, the thumb ahead and the palm toward the body.
    static let knuckles = V(0.001, -0.064, 0)

    static func glove(_ mesh: inout Skin, _ kit: Kit, near: Bool) {
        let hand: Bone = near ? .handL : .handR
        let fingers: Bone = near ? Part.fingersL : Part.fingersR
        let palmward: Float = near ? -1 : 1
        let leather = kit.ink(.black, gloss: 0.22, light: 1.25), guardInk = kit.ink(.charcoal, gloss: 0.15, light: 1.2)
        // The gauntlet over the end of the sleeve.
        Make.turned(
            &mesh, hand, guardInk,
            profile: [(-0.023, 0.029), (-0.012, 0.034), (0.003, 0.0375), (0.018, 0.0415),
                      (0.026, 0.043), (0.028, 0.041), (0.027, 0.034), (0.017, 0.026)],
            flat: 0.938, sides: 28)
        Make.blob(&mesh, hand, leather, at: V(0.001, -0.038, 0), radii: V(0.0285, 0.031, 0.0155), rows: 8, sides: 14)
        Make.blob(
            &mesh, hand, guardInk, at: V(0.001, -0.046, -palmward * 0.011), radii: V(0.022, 0.016, 0.008), rows: 6, sides: 10)
        // The thumb stands off the palm, so that a closed fist shows it.
        Make.bar(&mesh, hand, leather, from: V(0.020, -0.020, palmward * 0.004), to: V(0.039, -0.040, palmward * 0.008), radius: 0.0105, end: 0.0095, sides: 8)
        Make.bar(&mesh, hand, leather, from: V(0.039, -0.040, palmward * 0.008), to: V(0.043, -0.060, palmward * 0.011), radius: 0.0095, end: 0.008, sides: 8)
        // Four fingers on a bone of their own, hinged along the knuckles.
        let across: [Float] = [0.0185, 0.0065, -0.0055, -0.0170], reach: [Float] = [0.021, 0.024, 0.022, 0.017]
        for k in 0..<4 {
            let root = V(across[k], 0.002, 0)
            let middle = root + V(0, -reach[k], palmward * 0.003)
            let tip = middle + V(0, -reach[k] * 0.82, palmward * 0.0125)
            Make.bar(&mesh, fingers, leather, from: root, to: middle, radius: 0.0078, end: 0.0072, sides: 8)
            Make.bar(&mesh, fingers, leather, from: middle, to: tip, radius: 0.0072, end: 0.0062, sides: 8)
        }
        FireGear.glove(&mesh, hand: hand, fingers: fingers, palmward: palmward, gear(kit))

    }
}
}

// MARK: - What he handles

extension FirefighterCast {
fileprivate enum Props {
    /// The nozzle of the hose: +y the way the water goes, held at the origin.
    static func nozzle(_ mesh: inout Skin, _ kit: Kit, on bone: Bone) {
        Make.turned(
            &mesh, bone, kit.ink(.gold, gloss: 0.85),
            profile: [(-0.054, 0.0003), (-0.054, 0.027), (-0.03, 0.027), (-0.028, 0.021)], sides: 12)
        Make.turned(
            &mesh, bone, kit.ink(.red, gloss: 0.6),
            profile: [(-0.03, 0.021), (0.03, 0.022), (0.09, 0.026), (0.1, 0.026)], sides: 12)
        let rubber = kit.ink(.black, gloss: 0.3, light: 1.4).finished(.rubber)
        let alloy = kit.ink(.silver, gloss: 0.79, light: 0.86).finished(.metal)
        for y: Float in [-0.053, -0.043, 0.034, 0.094] {
            let r: Float = y < 0 ? 0.027 : (y > 0.05 ? 0.026 : 0.023)
            mesh.lathe(bone, alloy, at: V(0,y,0), profile: [
                (-0.0035, r - 0.001),(-0.002, r + 0.0016),(0.002, r + 0.0016),(0.0035, r - 0.001)], sides: 32)
        }
        for i in 0..<24 {
            let a = Float(i) * .pi / 12
            mesh.rod(bone, rubber, from: V(0.033*cos(a),0.113,0.033*sin(a)),
                     to: V(0.036*cos(a),0.145,0.036*sin(a)), radius: 0.0017, sides: 6)
        }
        mesh.lathe(bone, alloy, at: V(0,0.148,0), profile: [
            (-0.012, 0.017), (-0.002,0.022), (0,0.025), (0,0.031), (-0.004,0.033)], sides: 32)
        Make.turned(
            &mesh, bone, rubber, profile: [(0.098, 0.027), (0.11, 0.033), (0.15, 0.036), (0.152, 0.03), (0.13, 0.02)],
            sides: 12)
        // The grip under it and the bail that opens it on top.
        Make.bar(&mesh, bone, rubber, from: V(0.018, 0.012, 0), to: V(0.068, -0.002, 0), radius: 0.012, sides: 8)
        let steel = kit.ink(.steel, gloss: 0.8)
        for side: Float in [1, -1] {
            Make.bar(
                &mesh, bone, steel, from: V(-0.004, 0.035, side * 0.024), to: V(-0.046, 0.076, side * 0.02), radius: 0.005,
                sides: 6)
        }
        Make.bar(&mesh, bone, steel, from: V(-0.046, 0.076, -0.02), to: V(-0.046, 0.076, 0.02), radius: 0.006, sides: 6)
    }

    static func hose(_ mesh: inout Skin, _ kit: Kit, on bones: [Bone]) {
        let paint = kit.ink(.red, gloss: 0.24, light: 0.87).finished(.woven)
        let swatch = mesh[paint.page].tex(paint.at)
        let sides = 32
        let start = UInt32(mesh.vertices.count)
        for (j, bone) in bones.enumerated() {
            for i in 0..<sides {
                let a = Float(i) * 2 * .pi / Float(sides)
                let n = V(cos(a), 0, sin(a))
                let point = n * 0.017
                let seam: Float = i % 16 == 7 ? 0.65 : (i % 16 == 8 ? 1.14 : 1)
                mesh.vertices.append(MeshPoint(
                    point: V4(point, Float(bone.rawValue)), normal: V4(n, paint.light * seam),
                    uv: V4(swatch.x, swatch.y, paint.material.rawValue, paint.finish)))
                mesh.regions[bone.rawValue].add(point)
                if j > 0 {
                    let k = start + UInt32((j - 1) * sides)
                    let a = k + UInt32(i), b = k + UInt32((i + 1) % sides)
                    let c = a + UInt32(sides), d = b + UInt32(sides)
                    mesh.indices += [a, b, c, b, d, c]
                }
            }
        }
        if let end = bones.last {
            let brass = kit.ink(.gold, gloss: 0.84).finished(.metal)
            mesh.lathe(end, brass, profile: [(-0.010,0.014),(-0.010,0.021),(0.008,0.021),(0.013,0.017)], sides: 32)
            mesh.lathe(end, kit.ink(.black), profile: [(-0.009,0.0001),(-0.009,0.016)], sides: 32)
        }
    }

    // A narrow moving core breaks into spray. The identical radii are
    // used by the solver below to keep every drop clear of the floor.
    static let dropLumps: [(at: V, radii: V, medium: AirVolume.Medium)] = [
        (.zero, V(0.014, 0.066, 0.014), .water),
        (V(0.005, 0.035, 0.008), V(0.007, 0.041, 0.006), .water),
        (V(-0.011, -0.028, -0.002), V(0.004, 0.023, 0.005), .foam),
        (V(0.023, 0.016, 0.007), V(0.003, 0.009, 0.003), .water),
        (V(-0.020, -0.041, 0.015), V(0.002, 0.004, 0.002), .foam),
        (V(-0.018, 0.046, -0.015), V(0.004, 0.006, 0.004), .water),
    ]
    static func dropSize(_ k: Int) -> Float { 0.96 + 0.08 * Float(k % 4) / 3 }
    static func dropFloorReach(_ k: Int, turn: Rotation, stretch: Float) -> Float {
        let row = V(turn.columns.0.y, turn.columns.1.y * stretch, turn.columns.2.y)
        var reach: Float = 0
        for lump in dropLumps {
            let low = simd_dot(row, lump.at) - simd_length(row * lump.radii)
            reach = max(reach, -low * dropSize(k))
        }
        return reach
    }

    static func drops(_ mesh: inout Skin, on bones: [Bone]) {
        mesh.volume(Part.stream, .water, at: V(0, 0.042, 0), radii: V(0.015, 0.067, 0.015))
        for k in 0..<18 {
            let a = Float(k) * 2.39996
            let height = 0.011 + 0.083 * pow(0.5 + 0.5 * sin(4.1 * a), 2)
            let radius = 0.022 + 0.088 * abs(sin(1.8 * a))
            let p = V(radius * cos(a), height, radius * sin(a))
            let r: Float = 0.0018 + 0.0038 * abs(cos(3.8 * a))
            mesh.volume(Part.splash, k % 3 == 0 ? .foam : .water, at: p, radii: V(r, 1.4 * r, r))
        }
        for (k, bone) in bones.enumerated() {
            let f = dropSize(k)
            for lump in dropLumps {
                mesh.volume(bone, lump.medium, at: lump.at * f, radii: lump.radii * f)
            }
        }
    }

    static let puffLumps: [(V, Float)] = [
        (V(0, 0, 0), 0.066), (V(0.045, 0.012, 0.01), 0.045), (V(-0.04, 0.02, -0.015), 0.04),
        (V(0.008, 0.045, 0.012), 0.052), (V(-0.012, -0.03, 0.03), 0.032),
    ]
    static var puffFloorReach: Float { puffLumps.map { $0.1 - $0.0.y }.max() ?? 0 }

    static func puffs(_ mesh: inout Skin, on bones: [Bone], medium: AirVolume.Medium) {
        for (k, bone) in bones.enumerated() {
            let turn = ry(Float(k) * 1.3)
            for (at, r) in puffLumps {
                mesh.volume(bone, medium, at: turn * at, radii: V(repeating: r))
            }
        }
    }

    // The fire has a luminous foot and independently veering side plumes.
    static func flame(_ mesh: inout Skin, on bone: Bone, tongues: Bone) {
        mesh.volume(bone, .ember, at: V(0, 0.008, 0), radii: V(0.086, 0.008, 0.058))
        mesh.volume(bone, .flame, at: V(0, 0.101, 0), radii: V(0.084, 0.100, 0.079))
        mesh.volume(tongues, .flame, at: V(0.036, 0.069, -0.007), radii: V(0.046, 0.063, 0.042))
        mesh.volume(tongues, .flame, at: V(-0.042, 0.064, 0.005), radii: V(0.042, 0.059, 0.040))
    }

    /// The axe: +y from the butt to the head, the edge toward +x, the lower hand at the origin.
    static func axe(_ mesh: inout Skin, _ kit: Kit, on bone: Bone) {
        Make.bar(
            &mesh, bone, kit.ink(.wood, light: 1.05), from: V(0, -0.1, 0), to: V(0, 0.3, 0), radius: 0.0125, flat: 0.8,
            sides: 8)
        Make.bar(&mesh, bone, kit.ink(.black, light: 1.3), from: V(0, -0.104, 0), to: V(0, -0.066, 0), radius: 0.0145, flat: 0.8, sides: 8)
        // The head widens to its edge and thins to it; a pick behind.
        func wedge(_ paint: Paint, _ from: Float, _ to: Float) {
            Make.surface(&mesh, bone, paint, rows: 5, sides: 12) { v, u in
                let x = mixf(from, to, v), k = (x + 0.03) / 0.125
                let tall = mixf(0.034, 0.064, k * k), thick = mixf(0.021, 0.0015, k)
                let round = u * 2 * Float.pi
                return V(x, 0.272 - 0.012 * k + tall * Make.swell(sin(round), 0.5), thick * Make.swell(cos(round), 0.5))
            }
        }
        wedge(kit.ink(.red, gloss: 0.55), -0.03, 0.064)
        wedge(kit.ink(.steel, gloss: 0.95, light: 1.1), 0.064, 0.095)
        Make.bar(
            &mesh, bone, kit.ink(.red, gloss: 0.55), from: V(-0.02, 0.274, 0), to: V(-0.078, 0.266, 0), radius: 0.014,
            end: 0.003, sides: 8)
    }

    /// A bottle of water: +y to its mouth, held round the middle.
    static func bottle(_ mesh: inout Skin, _ kit: Kit, on bone: Bone) {
        Make.turned(
            &mesh, bone, kit.ink(.glass, gloss: 0.9),
            profile: [(-0.07, 0.0003), (-0.07, 0.022), (-0.062, 0.026), (0.02, 0.026), (0.04, 0.02), (0.052, 0.011), (0.066, 0.011)],
            sides: 12)
        Make.turned(
            &mesh, bone, kit.ink(.water, glow: 0.3),
            profile: [(-0.04, 0.0265), (-0.038, 0.027), (-0.004, 0.027), (-0.002, 0.0265)], sides: 12)
        Make.turned(
            &mesh, Part.bottleCap, kit.ink(.white, gloss: 0.5),
            profile: [(0.064, 0.0125), (0.08, 0.0125), (0.081, 0.0003)], sides: 10)
    }

    /// The extinguisher: carried by the handle on top, at the origin; +y up,
    /// the horn toward +x, and this is where the powder leaves it.
    static let horn = V(0.17, -0.061, 0)

    static func extinguisher(_ mesh: inout Skin, _ kit: Kit, on bone: Bone) {
        Make.turned(
            &mesh, bone, kit.ink(.red, gloss: 0.7),
            profile: [(-0.222, 0.0003), (-0.222, 0.04), (-0.214, 0.043), (-0.07, 0.043), (-0.05, 0.036), (-0.036, 0.022), (-0.03, 0.016)],
            sides: 14)
        Make.turned(
            &mesh, bone, kit.ink(.black, light: 1.2),
            profile: [(-0.227, 0.0003), (-0.227, 0.044), (-0.212, 0.0446), (-0.21, 0.043)], sides: 14)
        Make.turned(
            &mesh, bone, kit.ink(.white),
            profile: [(-0.16, 0.0436), (-0.158, 0.0442), (-0.105, 0.0442), (-0.103, 0.0436)], sides: 14)
        Make.turned(
            &mesh, bone, kit.ink(.steel, gloss: 0.8), profile: [(-0.032, 0.017), (-0.008, 0.017), (-0.006, 0.012)],
            sides: 10)
        let black = kit.ink(.black, gloss: 0.3, light: 1.4)
        Make.bar(&mesh, bone, black, from: V(-0.016, 0.002, 0), to: V(0.06, 0.014, 0), radius: 0.0075, flat: 1.6, sides: 6)
        Make.bar(&mesh, bone, black, from: V(-0.006, -0.014, 0), to: V(0.055, -0.016, 0), radius: 0.007, flat: 1.6, sides: 6)
        let run: [V] = [V(0.014, -0.022, 0), V(0.058, -0.034, 0), V(0.08, -0.068, 0)]
        for k in 1..<run.count { Make.bar(&mesh, bone, black, from: run[k - 1], to: run[k], radius: 0.008, sides: 6) }
        Make.turned(
            &mesh, bone, black, at: V(0.08, -0.068, 0), rot: rz(-Float.pi / 2 + 0.08),
            profile: [(0, 0.011), (0.03, 0.014), (0.09, 0.03), (0.092, 0.024)], sides: 10)
    }

    /// A kitten, held upright: +y to its head, +x the way it looks. Its head
    /// and its tail are on bones of their own, hung here.
    static let kittenNeck = V(0.004, 0, 0), kittenRump = V(-0.026, -0.1, 0)

    static func kitten(_ mesh: inout Skin, _ kit: Kit, body: Bone, head: Bone, tail: Bone) {
        let start = mesh.vertices.count, triangles = mesh.indices.count
        let fur = kit.ink(.ginger), pale = kit.ink(.cream), dark = kit.ink(.ginger, light: 0.60)
        // The chest, hanging limbs and forepaws retain the original hand
        // support coordinates. Finer sections give the small animal volume.
        Make.blob(&mesh, body, fur, at: V(0, -0.058, 0), radii: V(0.038, 0.064, 0.042), rows: 20, sides: 32)
        Make.blob(&mesh, body, pale, at: V(0.02, -0.062, 0), radii: V(0.024, 0.046, 0.028), rows: 16, sides: 28)
        for side: Float in [1, -1] {
            Make.bar(&mesh, body, fur, from: V(0.006, -0.1, side * 0.024), to: V(0.02, -0.148, side * 0.027),
                     radius: 0.015, end: 0.013, sides: 18)
            Make.blob(&mesh, body, pale, at: V(0.024, -0.157, side * 0.027), radii: V(0.016, 0.012, 0.014), rows: 10, sides: 20)
            Make.bar(&mesh, body, fur, from: V(0.016, -0.012, side * 0.03), to: V(0.052, -0.032, side * 0.036),
                     radius: 0.013, end: 0.012, sides: 18)
            Make.blob(&mesh, body, pale, at: V(0.058, -0.035, side * 0.036), radii: V(0.014, 0.012, 0.013), rows: 10, sides: 20)
        }
        let back: [(Float, Float)] = [(0.001, 0.002), (0.010, -0.020), (0.025, -0.031), (0.045, -0.032), (0.063, -0.026), (0.077, -0.012), (0.083, 0.006)]
        let front: [(Float, Float)] = [(0.001, 0.009), (0.010, 0.032), (0.025, 0.048), (0.045, 0.049), (0.063, 0.040), (0.077, 0.023), (0.083, 0.006)]
        let wide: [(Float, Float)] = [(0.001, 0.001), (0.010, 0.025), (0.025, 0.038), (0.045, 0.044), (0.063, 0.040), (0.077, 0.029), (0.083, 0.001)]
        func skull(_ y: Float, _ a: Float) -> V {
            let f = Make.through(front, y), b = Make.through(back, y)
            return V((f + b) * 0.5 + (f - b) * 0.5 * cos(a), y, Make.through(wide, y) * sin(a))
        }
        Make.surface(&mesh, head, fur, rows: 40, sides: 56) { v, u in skull(mixf(0.083, 0.001, v), (u - 0.5) * 2 * .pi) }
        for side: Float in [-1, 1] {
            Make.blob(&mesh, head, pale, at: V(0.045, 0.026, side * 0.009), radii: V(0.012, 0.008, 0.012), rows: 14, sides: 24)
            // Thin, cupped triangular ears with a furred rolled rim.
            func ear(_ v: Float, _ u: Float) -> V {
                V(-0.004 + 0.011 * sin(.pi * u) * (1 - v) - 0.005 * sin(.pi * v) * sin(.pi * u),
                  0.064 + 0.035 * v, side * (0.029 + 0.010 * v) + (u - 0.5) * 0.031 * (1 - 0.94 * v))
            }
            AerialRig.surface(&mesh, head, fur, rows: 20, sides: 20, closed: false, textured: false, at: ear)
            let rim = (0...20).map { ear(Float($0) / 20, 0) } + (0...20).reversed().map { ear(Float($0) / 20, 1) }
            mesh.aerialTube(head, fur, rim, radius: 0.00125, sides: 7)
        }
        let run: [V] = [.zero, V(-0.022, -0.035, 0), V(-0.05, -0.055, 0), V(-0.082, -0.05, 0), V(-0.1, -0.028, 0)]
        for k in 1..<run.count { Make.bar(&mesh, tail, k == run.count - 1 ? pale : fur, from: run[k - 1], to: run[k], radius: 0.0125 - 0.001 * Float(k), sides: 18) }
        FireGear.kittenCoat(&mesh, page: kit.kittenFur, first: start, triangles: triangles, body: body, head: head, tail: tail)
        Make.blob(&mesh, head, kit.ink(.pink, light: 0.76), at: V(0.056, 0.034, 0), radii: V(0.0034, 0.0023, 0.004), rows: 12, sides: 20)
        mesh.aerialTube(head, dark, [V(0.057, 0.032, 0), V(0.055, 0.026, 0), V(0.048, 0.022, 0)], radius: 0.00035, sides: 5)
        for side: Float in [-1, 1] {
            let a = asin(side * 0.021 / Make.through(wide, 0.051))
            let at = skull(0.051, a) + V(0.00045, 0, 0)
            FireGear.kittenEye(&mesh, head, page: kit.kittenFur, side: side, at: at, ink: kit.ink(.black), fur: dark)
            AerialRig.surface(&mesh, head, kit.ink(.pink, light: 0.60), rows: 14, sides: 16, closed: false, textured: false) { v, u in
                V(0.0003 - 0.004 * sin(.pi * v) * sin(.pi * u), 0.068 + 0.025 * v,
                  side * (0.0295 + 0.009 * v) + (u - 0.5) * 0.020 * (1 - 0.96 * v))
            }
            for k in 0..<4 {
                let y = 0.022 + Float(k) * 0.003
                mesh.aerialTube(head, kit.ink(.cream, light: 0.76), [V(0.052, y, side * 0.013), V(0.056, y + 0.001, side * 0.030),
                                      V(0.049, y + 0.004 + Float(k) * 0.001, side * 0.046)], radius: 0.00013, sides: 5)
            }
            // Fine toe divisions replace the unbroken spherical mitten.
            for toe in 0..<3 {
                let z = side * 0.027 + (Float(toe) - 1) * 0.005
                mesh.aerialTube(body, dark, [V(0.036, -0.154, z), V(0.038, -0.161, z)], radius: 0.00028, sides: 5)
            }
        }

    }
}
}

// MARK: - Painted pages

extension FirefighterCast {
fileprivate enum Pages {
    /// Where things are on the page of cloth, in its pixels.
    static let coat = CGRect(x: 0, y: 0, width: 512, height: 276)
    static let sleeve = CGRect(x: 0, y: 280, width: 256, height: 112)
    static let cuff = CGRect(x: 256, y: 280, width: 256, height: 112)
    static let thigh = CGRect(x: 0, y: 396, width: 256, height: 116)
    static let shin = CGRect(x: 256, y: 396, width: 256, height: 116)
    /// And on the page of the face, under the face.
    static let faceTall: CGFloat = 364
    static let badge = CGRect(x: 4, y: 262, width: 72, height: 96)
    /// A place in one of those, as the page of cloth has it.
    static func spot(_ area: CGRect, _ u: Float, _ v: Float, tall: CGFloat = 512) -> UV {
        UV((Float(area.minX) + u * Float(area.width)) / 512, (Float(area.minY) + v * Float(area.height)) / Float(tall))
    }

    private static func mottle(_ c: CGContext, _ area: CGRect, _ dice: inout Make.Dice, base: Int, count: Int) {
        c.saveGState()
        c.clip(to: area)
        c.setFillColor(Make.shade(base))
        c.fill(area)
        let tones: [(Int, CGFloat)] = [(0x8f7d4e, 0.16), (0x7d7a45, 0.13), (0xd2c08c, 0.16), (0x5e5647, 0.12), (0xa08a55, 0.18)]
        for _ in 0..<count {
            let tone = tones[Int(dice.roll() * 4.999)]
            let r = dice.roll(10, 44)
            let p = CGPoint(x: dice.roll(area.minX - 10, area.maxX + 10), y: dice.roll(area.minY - 10, area.maxY + 10))
            let squash = dice.roll(0.5, 1.6)
            // A soft stain: the same ellipse a few times, smaller and smaller.
            for k in 0..<5 {
                let f = 1 - CGFloat(k) * 0.17
                c.setFillColor(Make.shade(tone.0, tone.1 * 0.34))
                c.fillEllipse(in: CGRect(x: p.x - r * f, y: p.y - r * f * squash, width: 2 * r * f, height: 2 * r * f * squash))
            }
        }
        // Start each garment panel on a different bias so highlights
        // from the canvas do not repeat on the arm and the trouser leg.
        if let turnout = FieldCloth.turnout.page {
            c.saveGState()
            c.setAlpha(area == coat ? 0.64 : 0.58)
            c.translateBy(x: area.midX, y: area.midY)
            c.rotate(by: (area == coat ? -0.20 : (area == thigh || area == cuff ? 0.48 : -0.62)))
            let w = max(area.width, area.height) * 1.22
            c.draw(turnout, in: CGRect(x: -w / 2, y: -w / 2, width: w, height: w))
            c.restoreGState()
        }
        // Folds of heavy cloth, falling.
        for _ in 0..<Int(area.width / 22) {
            let x = dice.roll(area.minX, area.maxX), dark = dice.roll() < 0.6
            c.setStrokeColor(Make.shade(dark ? 0x5c4f30 : 0xe2d3a4, dice.roll(0.05, 0.13)))
            c.setLineWidth(dice.roll(2, 7))
            c.move(to: CGPoint(x: x, y: area.minY))
            c.addCurve(
                to: CGPoint(x: x + dice.roll(-10, 10), y: area.maxY),
                control1: CGPoint(x: x + dice.roll(-8, 8), y: area.minY + area.height * 0.3),
                control2: CGPoint(x: x + dice.roll(-8, 8), y: area.minY + area.height * 0.7))
            c.strokePath()
        }
        c.restoreGState()
    }

    private static func stripes(_ c: CGContext, _ area: CGRect) {
        c.setFillColor(Make.shade(0xcfe32a))
        c.fill(area)
        c.setFillColor(Make.shade(0xd9ddd6))
        c.fill(CGRect(x: area.minX, y: area.minY + area.height * 0.3, width: area.width, height: area.height * 0.4))
    }

    static func cloth() -> CGImage? {
        paintPage(width: 512, height: 512) { c in
            var dice = Make.Dice(state: 119)
            c.setFillColor(Make.shade(0xb9a570))
            c.fill(CGRect(x: 0, y: 0, width: 512, height: 512))
            mottle(c, coat, &dice, base: 0xb9a570, count: 90)
            mottle(c, sleeve, &dice, base: 0xb9a570, count: 26)
            mottle(c, cuff, &dice, base: 0xb9a570, count: 26)
            // The coat, unrolled: its front in the middle of the page, its
            // back at both edges, the collar at the top and the hem below.
            let high = coat.height
            func row(_ y: Float) -> CGFloat {
                CGFloat((Body.coatTop - y) / (Body.coatTop - Body.coatHem)) * 0.97 * high
            }
            // Shade under the arms and at the waist, where the belt pulls it in.
            for x: CGFloat in [128, 384] {
                for k in 0..<6 {
                    let w = 64 - CGFloat(k) * 9
                    c.setFillColor(Make.shade(0x3d3320, 0.055))
                    c.fillEllipse(in: CGRect(x: x - w, y: row(0.25), width: 2 * w, height: row(0.06) - row(0.25)))
                }
            }
            // Soot round the hem and the cuffs.
            for _ in 0..<26 {
                let p = CGPoint(x: dice.roll(0, 512), y: row(Float(dice.roll(-0.04, 0.09))))
                let r = dice.roll(8, 26)
                for k in 0..<4 {
                    let f = 1 - CGFloat(k) * 0.2
                    c.setFillColor(Make.shade(0x40382c, 0.05))
                    c.fillEllipse(in: CGRect(x: p.x - r * f, y: p.y - r * f * 0.7, width: 2 * r * f, height: 1.4 * r * f))
                }
            }
            // The sleeves: the tape, and creases at the elbow.
            c.setStrokeColor(Make.shade(0x4a3f26, 0.22))
            c.setLineWidth(3)
            for k in 0..<3 {
                let y = cuff.minY + 10 + CGFloat(k) * 7
                c.move(to: CGPoint(x: cuff.minX, y: y))
                c.addLine(to: CGPoint(x: cuff.maxX, y: y + 3))
                let y2 = sleeve.maxY - 12 - CGFloat(k) * 7
                c.move(to: CGPoint(x: sleeve.minX, y: y2))
                c.addLine(to: CGPoint(x: sleeve.maxX, y: y2 - 3))
            }
            c.strokePath()
            // The trousers: darker with use, patched at the knee, a pocket
            // on the outside of the thigh, tape above the boot.
            mottle(c, thigh, &dice, base: 0xa5925f, count: 34)
            mottle(c, shin, &dice, base: 0xa5925f, count: 34)
            for area in [thigh, shin] {
                for _ in 0..<16 {
                    let p = CGPoint(x: dice.roll(area.minX, area.maxX), y: dice.roll(area.minY, area.maxY))
                    let r = dice.roll(8, 22)
                    for k in 0..<4 {
                        let f = 1 - CGFloat(k) * 0.2
                        c.setFillColor(Make.shade(0x3a3226, 0.06))
                        c.fillEllipse(in: CGRect(x: p.x - r * f, y: p.y - r * f, width: 2 * r * f, height: 2 * r * f))
                    }
                }
            }
            // Flexible abrasion panels are part of the same cloth surface,
            // including the turning knee caps: no separate pad can cut
            // through the trouser leg while crouching or kneeling.
            for (area, rect) in [(thigh, CGRect(x: thigh.midX - 36, y: thigh.maxY - 34, width: 72, height: 44)),
                                 (shin, CGRect(x: shin.midX - 36, y: shin.minY - 10, width: 72, height: 50))] {
                c.saveGState(); c.clip(to: area)
                let path = CGPath(roundedRect: rect, cornerWidth: 9, cornerHeight: 7, transform: nil)
                c.setFillColor(Make.shade(0x6e6247)); c.addPath(path); c.fillPath()
                c.setStrokeColor(Make.shade(0x9f9068, 0.8)); c.setLineWidth(1)
                c.setLineDash(phase: 0, lengths: [2, 2]); c.addPath(CGPath(roundedRect: rect.insetBy(dx: 2, dy: 2), cornerWidth: 7, cornerHeight: 5, transform: nil)); c.strokePath()
                c.restoreGState()
            }
            // Low contrast aramid warp/weft, shared by the cut fabric
            // panels. Reflective strips and pockets are actual surfaces.
            c.setLineWidth(0.55)
            for i in stride(from: 0, to: 512, by: 2) {
                c.setStrokeColor(Make.shade(0xe9dbb1, 0.035))
                c.move(to: CGPoint(x: i, y: 0)); c.addLine(to: CGPoint(x: i + 2, y: 512)); c.strokePath()
                c.setStrokeColor(Make.shade(0x4b412f, 0.025))
                c.move(to: CGPoint(x: 0, y: i)); c.addLine(to: CGPoint(x: 512, y: i + 1)); c.strokePath()
            }
        }
    }

    /// The front piece of the helmet: a shield with the number to call.
    private static func emblem(_ c: CGContext, _ r: CGRect) {
        func outline(_ inset: CGFloat) -> CGPath {
            let a = r.insetBy(dx: inset, dy: inset)
            let path = CGMutablePath()
            path.move(to: CGPoint(x: a.midX, y: a.minY))
            path.addCurve(
                to: CGPoint(x: a.maxX, y: a.minY + a.height * 0.22),
                control1: CGPoint(x: a.midX + a.width * 0.22, y: a.minY + a.height * 0.10),
                control2: CGPoint(x: a.maxX - a.width * 0.1, y: a.minY + a.height * 0.06))
            path.addCurve(
                to: CGPoint(x: a.midX + a.width * 0.30, y: a.maxY),
                control1: CGPoint(x: a.maxX, y: a.minY + a.height * 0.6),
                control2: CGPoint(x: a.midX + a.width * 0.36, y: a.maxY - a.height * 0.1))
            path.addLine(to: CGPoint(x: a.midX - a.width * 0.30, y: a.maxY))
            path.addCurve(
                to: CGPoint(x: a.minX, y: a.minY + a.height * 0.22),
                control1: CGPoint(x: a.midX - a.width * 0.36, y: a.maxY - a.height * 0.1),
                control2: CGPoint(x: a.minX, y: a.minY + a.height * 0.6))
            path.addCurve(
                to: CGPoint(x: a.midX, y: a.minY),
                control1: CGPoint(x: a.minX + a.width * 0.1, y: a.minY + a.height * 0.06),
                control2: CGPoint(x: a.midX - a.width * 0.22, y: a.minY + a.height * 0.10))
            path.closeSubpath()
            return path
        }
        c.addPath(outline(1))
        c.setFillColor(Make.shade(0xe7b93e))
        c.fillPath()
        c.addPath(outline(6))
        c.setFillColor(Make.shade(0xb01c12))
        c.fillPath()
        c.setFillColor(Make.shade(0x1d1c1a))
        c.fill(CGRect(x: r.minX + 14, y: r.minY + 62, width: r.width - 28, height: 16))
        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 27, nil)
        let attributes = [kCTFontAttributeName: font, kCTForegroundColorAttributeName: Make.shade(0xfdf6e0)] as CFDictionary
        if let string = CFAttributedStringCreate(nil, "119" as CFString, attributes) {
            let line = CTLineCreateWithAttributedString(string)
            let wide = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
            c.saveGState()
            c.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
            c.textPosition = CGPoint(x: r.midX - wide / 2, y: r.minY + 52)
            CTLineDraw(line, c)
            c.restoreGState()
        }
    }

    /// The head, unrolled: the face in the middle of the page, the back of
    /// the head at both edges, the crown at the top.
    static func face() -> CGImage? {
        paintPage(width: 512, height: Int(faceTall)) { c in
            emblem(c, badge)
            func col(_ angle: Float) -> CGFloat { 256 + CGFloat(angle / Float.pi) * 256 }
            func row(_ y: Float) -> CGFloat { CGFloat((Body.crown - y) / (Body.crown - Body.chin)) * 256 }
            func soft(_ hex: Int, _ alpha: CGFloat, _ box: CGRect, steps: Int = 6) {
                for k in 0..<steps {
                    let f = CGFloat(k) / CGFloat(steps) * 0.5
                    c.setFillColor(Make.shade(hex, alpha / CGFloat(steps) * 1.6))
                    c.fillEllipse(in: box.insetBy(dx: box.width * f, dy: box.height * f))
                }
            }
            c.setFillColor(Make.shade(0xcf9377))
            c.fill(CGRect(x: 0, y: 0, width: 512, height: 256))
            let portrait = PortraitMaterial.page(.firefighter, tone: 0xcf9377)
            if let portrait {
                c.saveGState()
                c.translateBy(x: 0, y: 256)
                c.scaleBy(x: 1, y: -1)
                c.interpolationQuality = .high
                c.draw(portrait, in: CGRect(x: 0, y: 0, width: 512, height: 256))
                c.restoreGState()
            }
            // Warmth in the cheeks and the nose, a shadow of beard on the jaw.
            if portrait == nil {
                soft(0xd96a52, 0.30, CGRect(x: sideColumn(0.040) - 30, y: row(0.046), width: 60, height: row(0.022) - row(0.046)))
                soft(0xd96a52, 0.30, CGRect(x: sideColumn(-0.040) - 30, y: row(0.046), width: 60, height: row(0.022) - row(0.046)))
                soft(0xd9735c, 0.28, CGRect(x: 256 - 22, y: row(0.046), width: 44, height: row(0.031) - row(0.046)))
                soft(0x6f6a6e, 0.34, CGRect(x: col(-1.7), y: row(0.030), width: col(1.7) - col(-1.7), height: row(-0.012) - row(0.030)))
                soft(0x9a5f4c, 0.30, CGRect(x: 256 - 60, y: row(0.0), width: 120, height: row(-0.02) - row(0.0)))
            }
            // Hair: under the helmet, down in front of the ears and to the nape.
            let hair = CGMutablePath()
            hair.move(to: CGPoint(x: 0, y: 0))
            hair.addLine(to: CGPoint(x: 0, y: row(0.016)))
            let line: [(Float, Float)] = [
                (-2.6, 0.016), (-2.0, 0.020), (-1.82, 0.036), (-1.62, 0.040), (-1.50, 0.036), (-1.36, 0.058), (-1.1, 0.078),
                (-0.7, 0.090), (-0.3, 0.0935), (0, 0.092), (0.3, 0.0935), (0.7, 0.090), (1.1, 0.078), (1.36, 0.058),
                (1.50, 0.036), (1.62, 0.040), (1.82, 0.036), (2.0, 0.020), (2.6, 0.016),
            ]
            for (angle, y) in line { hair.addLine(to: CGPoint(x: col(angle), y: row(y))) }
            hair.addLine(to: CGPoint(x: 512, y: row(0.016)))
            hair.addLine(to: CGPoint(x: 512, y: 0))
            hair.closeSubpath()
            c.addPath(hair)
            c.setFillColor(Make.shade(0x2b2118))
            c.fillPath()
            c.addPath(hair)
            c.setStrokeColor(Make.shade(0x2b2118, 0.35))
            c.setLineWidth(5)
            c.strokePath()
            if portrait != nil { return }
            for side: Float in [-1, 1] {
                let inner = sideColumn(side * 0.0095), outer = sideColumn(side * 0.0285)
                let middle = (inner + outer) / 2, wide = abs(outer - inner)
                // Brows, set low and level: good-humoured, not fierce.
                c.setStrokeColor(Make.shade(0x2b2118))
                c.setLineWidth(8)
                c.setLineCap(.round)
                c.move(to: CGPoint(x: sideColumn(side * 0.0065), y: row(0.0585)))
                c.addQuadCurve(
                    to: CGPoint(x: sideColumn(side * 0.032), y: row(0.0575)),
                    control: CGPoint(x: middle, y: row(0.0635)))
                c.strokePath()
                // The eye: its white, the iris, the pupil and a point of light.
                let eye = CGRect(x: middle - wide / 2, y: row(0.0535), width: wide, height: row(0.0462) - row(0.0535))
                soft(0x8a5a48, 0.5, eye.insetBy(dx: -5, dy: -5), steps: 3)
                c.setFillColor(Make.shade(0xf4efe6))
                c.fillEllipse(in: eye)
                let iris = CGRect(x: middle - 6.2, y: eye.midY - 8.4, width: 12.4, height: 16.8)
                c.saveGState()
                c.addEllipse(in: eye)
                c.clip()
                c.setFillColor(Make.shade(0x4a3220))
                c.fillEllipse(in: iris)
                c.setFillColor(Make.shade(0x140e0a))
                c.fillEllipse(in: iris.insetBy(dx: 3.2, dy: 4.4))
                c.setFillColor(Make.shade(0xffffff))
                c.fillEllipse(in: CGRect(x: middle - 4.2, y: eye.midY - 6.2, width: 3.4, height: 4.4))
                c.restoreGState()
                c.setStrokeColor(Make.shade(0x24180f))
                c.setLineWidth(3.2)
                c.move(to: CGPoint(x: eye.minX - 1, y: eye.midY))
                c.addQuadCurve(to: CGPoint(x: eye.maxX + 1, y: eye.midY), control: CGPoint(x: eye.midX, y: eye.minY - 4))
                c.strokePath()
                // The side of the nose and the nostril.
                soft(0x8a4f3e, 0.42, CGRect(x: sideColumn(side * 0.0062) - 5, y: row(0.0365), width: 10, height: row(0.031) - row(0.0365)), steps: 3)
                // A line from the nose round the mouth, when he smiles.
                c.setStrokeColor(Make.shade(0x8f5645, 0.5))
                c.setLineWidth(2.4)
                c.move(to: CGPoint(x: sideColumn(side * 0.012), y: row(0.033)))
                c.addQuadCurve(
                    to: CGPoint(x: sideColumn(side * 0.0205), y: row(0.0195)),
                    control: CGPoint(x: sideColumn(side * 0.021), y: row(0.028)))
                c.strokePath()
            }
            // The mouth, its corners up.
            c.setStrokeColor(Make.shade(0x6e2f28))
            c.setLineWidth(4.2)
            c.setLineCap(.round)
            c.move(to: CGPoint(x: sideColumn(-0.0165), y: row(0.0245)))
            c.addQuadCurve(to: CGPoint(x: sideColumn(0.0165), y: row(0.0245)), control: CGPoint(x: 256, y: row(0.0165)))
            c.strokePath()
            soft(0xb86a5c, 0.5, CGRect(x: sideColumn(-0.011), y: row(0.0205), width: sideColumn(0.011) - sideColumn(-0.011), height: row(0.0145) - row(0.0205)), steps: 3)
            // Soot from the last job.
            soft(0x3b352e, 0.30, CGRect(x: sideColumn(0.030), y: row(0.040), width: 34, height: 26), steps: 4)
            soft(0x3b352e, 0.22, CGRect(x: sideColumn(-0.036), y: row(0.072), width: 30, height: 18), steps: 4)
        }
    }

    /// The column on the page of the face for a point so far to the side of the nose.
    static func sideColumn(_ z: Float) -> CGFloat {
        let s = min(1, pow(abs(z) / 0.049, 1 / 0.86))
        return 256 + CGFloat((z < 0 ? -1 : 1) * asin(s) / Float.pi) * 256
    }
}
}

// MARK: - Personal prop work
extension FirefighterCast {
    private static let individualityColors = Swatches([
        0xE6C992, 0x426B73, 0x70AEB3, 0x628A41, 0xAC753E, 0xF3EFE0, 0x4D392C, 0xCF7861,
    ])
    func pages() -> [CGImage] {
        // Tripo's firefighter's texture comes last (CastFigure.dress).
        individualityBasePages() + [Self.individualityColors.page()].compactMap { $0 } + FelinePortrait.pages(.tabby)
            + [CastFigure.whole(.firefighter)?.page].compactMap { $0 }
    }
    /// Keep the face details together, including the lids and whiskers already fitted.
    private func individualityLook(_ sk: inout Skeleton, pitch: Float, yaw: Float = 0, w: Float) {
        sk.move([.head, .prop0, .prop3], turn: ry(yaw * w) * rz(pitch * w), about: sk.origin(.head))
    }

    /// Solve the reach with the rig's actual segment lengths.
    @discardableResult private func individualityHand(
        _ sk: inout Skeleton, near: Bool, to target: V, w: Float, angle: Float = 0, elbow: V? = nil
    ) -> V {
        let upper: Bone = near ? .armL : .armR, lower: Bone = near ? .elbowL : .elbowR
        let hand: Bone = near ? .handL : .handR
        let old = sk.origin(hand), oldTurn = sk.turn(hand)
        let goal = mix3(old, target, sat(w))
        let shoulder = sk.origin(upper)
        let bend = sk.origin(lower) - (shoulder + old) * 0.5
        // A radio crosses the shoulder height while it is lowered. Keeping its
        // elbow outward avoids projecting a hanging-arm pole through zero.
        let natural = simd_length_squared(bend) > 1e-8 ? simd_normalize(bend) : V(-1, 0, near ? 0.2 : -0.2)
        let pole = elbow.map { mix3(natural, $0, sat(w)) } ?? natural
        let reach = sk.limb(upper, lower, from: shoulder, to: goal, pole: pole)
        let end = reach.end
        sk.put(hand, at: end, rot: rz(angle * w) * oldTurn)
        return end
    }

    private func buildIndividuality(_ mesh: inout Skin, page: Int) {
        func ink(_ n: Int, gloss: Float = 0) -> Paint { Self.individualityColors.paint(n, on: page, gloss: gloss) }

        FireGear.carrier(&mesh, shell: ink(1).finished(.enamel), lid: ink(5).finished(.enamel),
                         dark: ink(6).finished(.rubber), metal: Self.swatches.paint(Ink.steel.rawValue, on: page - 3, gloss: 0.55).finished(.metal), bed: ink(0).finished(.woven))

    }
    private func finishIndividuality(_ sk: inout Skeleton, _ m: LiveMotion) {
        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        guard a.name == "rescue" else { return }
        let work = a.during(0.04, 0.96, soft: 0.10)
        let open = a.ramp(0.13, 0.27) * (1 - a.ramp(0.83, 0.94))
        let lift = a.ramp(0.33, 0.53) * (1 - a.ramp(0.72, 0.84))
        let carrier = V(0.41, 0, side * 0.025)
        sk.put(.prop17, at: carrier, scale: work * w)
        sk.put(.prop18, at: carrier + V(-0.12, 0.03, -0.10) * (work * w), rot: ry(-1.65 * open), scale: work * w)
        // A top-loading shell opens before the original straight lift,
        // keeping the animal clear of the roof without moving either hand.
        sk.put(Part.carrierLid, at: carrier + V(0, 0.270, -0.109) * (work * w),
               rot: rx(-1.42 * open), scale: work * w)
        individualityLook(&sk, pitch: -0.30 * work + 0.10 * lift, w: w)
        let rest = carrier + V(0, 0.20, 0)
        let held = sk.origin(.trunk) + V(0.21, 0.16, side * 0.035)
        let neck = mix3(rest, held, lift)
        let cradle = a.during(0.27, 0.86)
        let h1 = individualityHand(&sk, near: near, to: neck + V(0.025, -0.055, side * 0.035), w: work * w * cradle)
        let h2 = individualityHand(&sk, near: !near, to: neck + V(-0.01, -0.08, -side * 0.025), w: work * w * cradle)
        let supported = (h1 + h2) * 0.5 + V(0, 0.065, 0)
        let kitten = mix3(neck, supported, lift) + V(0, 0.006 * sin(a.t * 3) * lift, 0)
        sk.put(Part.kitten, at: kitten, rot: rz(-0.10 * lift), scale: work * w * open)
        sk.put(
            Part.kittenHead, at: kitten + Props.kittenNeck, rot: ry(0.14 * sin(a.t * 3) * lift), scale: work * w * open)
        sk.put(
            Part.kittenTail, at: kitten + Props.kittenRump, rot: ry(0.35 * sin(a.t * 6) * lift), scale: work * w * open)
        for (f, h, z) in [(Part.fingersL, Bone.handL, Float(1)), (Part.fingersR, Bone.handR, Float(-1))] {
            sk.attach(f, to: h, at: Body.knuckles, rot: rx(z * 0.65))
        }

    }
    private func directIndividuality(_ m: inout LiveMotion) {
        guard let a = Take(m) else { return }

        guard a.name == "rescue" else { return }
        let crouch = a.during(0.12, 0.37) * a.w + (1 - a.ramp(0.85, 0.94)) * a.ramp(0.74, 0.84) * a.w
        m.load += CGFloat(0.90 * crouch)
        m.lean += CGFloat(0.30 * crouch)
        m.gaze -= CGFloat(0.25 * crouch)

    }
}

// MARK: - A radio reply and a proper water break
extension FirefighterCast {
    private func buildQuietKit(_ mesh: inout Skin, page: Int) {
        func ink(_ n: Int, gloss: Float = 0, glow: Float = 0) -> Paint {
            Self.individualityColors.paint(n, on: page, gloss: gloss, glow: glow)
        }
        mesh.box(Part.radio, ink(6), at: V(0, 0.025, 0), size: V(0.049, 0.104, 0.033))
        mesh.box(Part.radio, ink(1), at: V(0, 0.028, 0.019), size: V(0.039, 0.073, 0.008))
        for i in 0..<5 {
            let y = 0.017 + Float(i) * 0.009
            mesh.rod(Part.radio, ink(6), from: V(-0.013, y, 0.025), to: V(0.013, y, 0.025), radius: 0.0018, sides: 5)
        }
        mesh.rod(Part.radio, ink(6), from: V(-0.014, 0.075, 0), to: V(-0.018, 0.15, 0), radius: 0.0032, end: 0.002, sides: 7)
        mesh.ball(Part.radio, ink(3, glow: 0.5), at: V(0.009, 0.066, 0.025), radii: V(0.004, 0.004, 0.003), rings: 5, sides: 8)
        mesh.box(Part.radio, ink(7), at: V(0.026, 0.042, 0), size: V(0.006, 0.018, 0.014))
        for i in 0..<3 {
            let r = 0.024 + Float(i) * 0.014
            for j in 0..<8 {
                func at(_ u: Float) -> V { V(r * cos(u), r * sin(u), 0) }
                let a = -0.7 + Float(j) * 1.4 / 8, b = -0.7 + Float(j + 1) * 1.4 / 8
                mesh.rod(Part.radioPulse, ink(2), from: at(a), to: at(b), radius: 0.0018, sides: 5)
            }
        }
    }

    private func finishQuietKit(_ sk: inout Skeleton, _ m: LiveMotion) {
        guard let a = Take(m) else { return }
        let (lead, off, side) = sides(sk), w = a.w
        let work = a.during(0.06, 0.94, soft: 0.12)
        switch a.name {
        case "radioCheck":
            let listen = a.during(0.20, 0.70, soft: 0.12), answer = a.during(0.64, 0.86, soft: 0.08)
            individualityLook(&sk, pitch: 0.04 * listen - 0.07 * sin(a.t * 9) * answer, yaw: -side * 0.15 * listen, w: w)
            let ear = sk.point(.head, V(0.015, 0.035, side * 0.11))
            let low = sk.point(.trunk, V(0.13, 0.11, side * 0.09))
            let hand = individualityHand(&sk, near: side > 0, to: mix3(low, ear, listen), w: work * w, angle: 0.25 * listen, elbow: V(-0.35, -0.5, side * 0.9))
            individualityHand(&sk, near: side < 0, to: sk.point(.pelvis, V(0.055, 0.10, -side * 0.10)), w: work * w)
            sk.put(Part.radio, at: hand + V(0.01, -0.025, 0), rot: sk.facingViewer * rz(0.10 * answer), scale: work * w)
            let chatter = a.during(0.28, 0.82) * (0.7 + 0.3 * sin(a.t * 16))
            sk.put(Part.radioPulse, at: hand + V(0.005, 0.12, 0) + sk.toScreenRight * 0.02,
                   rot: sk.facingViewer, scale: chatter * w)
            sk.attach(side > 0 ? Part.fingersL : Part.fingersR, to: lead.hand, at: Body.knuckles, rot: rx(side * 0.8))
        case "waterBreak":
            let sip = a.ramp(0.33, 0.46) * (1 - a.ramp(0.65, 0.77))
            let open = a.ramp(0.17, 0.30) * (1 - a.ramp(0.79, 0.90))
            individualityLook(&sk, pitch: 0.13 * sip, w: w)
            let mouth = sk.point(.head, V(0.08, 0.025, side * 0.005)), r = rz(1.65 * sip)
            let atMouth = mouth - r * V(0, 0.076, 0)
            let low = sk.point(.trunk, V(0.14, 0.12, side * 0.08))
            let wanted = mix3(low, atMouth, sip)
            let got = individualityHand(&sk, near: side > 0, to: wanted - V(0, 0.025, -side * 0.015), w: work * w)
            let bottle = got + V(0, 0.025, -side * 0.015)
            sk.put(Part.bottle, at: bottle, rot: r, scale: work * w)
            let capOnBottle = bottle + r * V(0, 0.072, 0)
            let spare = sk.point(.trunk, V(0.13, 0.10, -side * 0.075))
            let capHand = individualityHand(&sk, near: side < 0, to: mix3(capOnBottle, spare, open), w: work * w)
            let capAt = mix3(capOnBottle, capHand + V(0, -0.04, 0), open)
            // The cap mesh is built at its original bottle-mouth height.
            sk.put(Part.bottleCap, at: capAt - V(0, 0.072, 0), rot: ry(open * a.t * 4), scale: work * w)
            sk.attach(Part.lids, to: .head, at: V(0, Body.lidLine, 0), scale: V(1, 0.55 * sip * w, 1))
            for (arm, bone) in [(lead, side > 0 ? Part.fingersL : Part.fingersR),
                                (off, side > 0 ? Part.fingersR : Part.fingersL)] {
                sk.attach(bone, to: arm.hand, at: Body.knuckles, rot: rx(arm.z * 0.7))
            }
        default: break
        }
    }
}
