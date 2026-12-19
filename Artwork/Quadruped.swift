import Foundation
import simd
import LoopCore

struct Quadruped: Rigging {
    struct Study {
        var size: Float, aspect: Float
        var hip, shoulder, ear: UV
        var back: [Skin.Slice], head: [Skin.Slice]
        var near: Skin.Face
        var tail: [UV]
        var tailRadius: Float
        var paws: (UV, UV)
        var thickness: Float
        var step, speed: Float
        /// Where the tail leaves the rump, if not where the photograph has
        /// it, and how long it is against the photographed one. The coat
        /// is still read off the photographed tail.
        var tailRoot: UV? = nil
        var tailGrowth: Float = 1
        /// A whole model's own legs, where one is bound to the rig
        /// (Cast/TabbyModel.swift): each leg's three lengths, how far out
        /// from the midline each pair stands, and the rest angle of each
        /// leg's last part from straight down. The rig's own otherwise.
        var fore: V? = nil, hind: V? = nil
        var spread: UV? = nil, ankles: UV? = nil
        /// How high a sitting animal's hip joint stays over the floor: the
        /// depth of its rump under the joint.
        var seat: Float? = nil
        /// How far a hind paw trails behind its hock through the swing, in
        /// radians at the top of the lift: a real cat carries the paw low
        /// with the toes back, so the hock stays low and the knee open.
        var pawTrail: Float = 0
        /// A whole model's own stance (Cast/QuadrupedFigure.swift): how far
        /// each knee and elbow straightens at rest (the rig's own by
        /// animal otherwise), how far ahead of its joint each pair's toes
        /// stand beyond where the rig puts them, its ear joints from the
        /// head's pivot, near and far, and where the rabbit's scut is.
        var flex: UV? = nil, toes: UV? = nil
        var modelEars: (near: V, far: V)? = nil
        var puff: UV? = nil
        /// For a whole model: how low a hind knee may come over the paw's
        /// height while walking or running; below it the heel lifts.
        var kneeFloor: Float? = nil
        /// For a whole model: its steps against the animal made in code
        /// (more than 1, shorter and quicker), and how far its body comes
        /// down as it walks against that one's (a low belly, less).
        var cadence: Float? = nil, walkDrop: Float? = nil
        /// For a whole model: how far its hind paws go from where they
        /// stand toward where the animal made in code flings them in a
        /// leap, across and down (a folded leg that cannot open all the
        /// way without stretching its skin stays nearer its stance).
        var hindFlight: UV? = nil
        /// For a whole model: the hind ankle's angle sitting, the hock
        /// laid down along the floor (otherwise it stays as it stands and
        /// the knee is pushed up into the haunch).
        var sitHock: Float? = nil
        var units: UV { UV(aspect, -1) * size }
        var pivot: UV { (hip + shoulder) * 0.5 }
        var tailLength: Float {
            zip(tail, tail.dropFirst()).reduce(0) { $0 + simd_length(($1.1 - $1.0) * units) }
        }
    }
    private let s: Study
    let actor: DesktopActor
    /// The measures it was built with, after its cast member's corrections.
    var study: Study { s }
    init(_ actor: DesktopActor) {
        self.actor = actor
        var a = Study(
            size: 0.69, aspect: 1.765, hip: xy(0.344, 0.431), shoulder: xy(0.729, 0.438), ear: xy(0.839, 0.265),
            back: [
                (0.205, 0.27, 0.44), (0.26, 0.16, 0.58), (0.37, 0.13, 0.59), (0.55, 0.13, 0.67), (0.71, 0.13, 0.60),
                (0.78, 0.15, 0.55), (0.84, 0.22, 0.42),
            ],
            head: [(0.008, 0.77, 1), (0.17, 0.785, 1), (0.28, 0.807, 1), (0.35, 0.816, 0.931), (0.397, 0.851, 0.895)],
            near: Skin.Face(1, 0.802, 0.164, 0.352, 0.335),
            tail: [
                xy(0.293, 0.304), xy(0.241, 0.361), xy(0.197, 0.577), xy(0.157, 0.709), xy(0.089, 0.789),
                xy(0.014, 0.795),
            ],
            tailRadius: 0.034, paws: (xy(0.327, 0.947), xy(0.744, 0.947)), thickness: 1, step: 1.26, speed: 2.76)
        switch actor {
        case .tuxedo:
            a.aspect = 1.876; a.shoulder = xy(0.692, 0.421); a.ear = xy(0.831, 0.255)
            a.hip = xy(0.372, 0.408)
            a.back = [
                (0.236, 0.21, 0.4), (0.31, 0.08, 0.54), (0.55, 0.05, 0.585), (0.722, 0.10, 0.528),
                (0.814, 0.205, 0.407),
            ]
            a.paws = (xy(0.367, 0.941), xy(0.704, 0.948))
            a.tail = [
                xy(0.308, 0.232), xy(0.259, 0.337), xy(0.197, 0.61), xy(0.156, 0.757), xy(0.086, 0.82), xy(0.02, 0.83),
            ]
            a.near = Skin.Face(1, 0.832, 0.158, 0.393, 0.328)
        case .siamese:
            a.aspect = 1.778; a.shoulder = xy(0.728, 0.414); a.ear = xy(0.842, 0.245)
            a.hip = xy(0.368, 0.434)
            a.tail = [
                xy(0.346, 0.326), xy(0.276, 0.476), xy(0.219, 0.584), xy(0.151, 0.643), xy(0.065, 0.62),
                xy(0.016, 0.59),
            ]
            a.paws = (xy(0.267, 0.94), xy(0.804, 0.929))
        case .corgi:
            a.size = 0.714; a.aspect = 1.519; a.hip = xy(0.139, 0.562); a.shoulder = xy(0.623, 0.575);
            a.ear = xy(0.765, 0.395)
            a.back = [
                (0.01, 0.37, 0.70), (0.11, 0.305, 0.775), (0.28, 0.326, 0.75), (0.43, 0.321, 0.83), (0.64, 0.257, 0.77),
                (0.745, 0.346, 0.676), (0.804, 0.39, 0.585),
            ]
            a.head = [
                (0.01, 0.647, 1), (0.193, 0.687, 1), (0.36, 0.688, 1), (0.486, 0.705, 0.988), (0.573, 0.731, 0.844),
            ]
            a.near = Skin.Face(1, 0.746, 0.216, 0.492, 0.416)
            a.tail = []; a.paws = (xy(0.095, 0.955), xy(0.651, 0.957)); a.thickness = 1.2; a.step = 1.13; a.speed = 2.54
        case .fox:
            a.size = 0.661; a.aspect = 1.937; a.hip = xy(0.405, 0.424); a.shoulder = xy(0.686, 0.424);
            a.ear = xy(0.813, 0.283)
            a.tail = [
                xy(0.365, 0.38), xy(0.274, 0.51), xy(0.21, 0.602), xy(0.103, 0.704), xy(0.058, 0.807), xy(0.02, 0.876),
            ]
            a.tailRadius = 0.079
            a.back = [
                (0.286, 0.34, 0.51), (0.35, 0.2, 0.55), (0.51, 0.13, 0.611), (0.698, 0.14, 0.613),
                (0.796, 0.195, 0.529), (0.848, 0.309, 0.443),
            ]
            a.head = [
                (0.011, 0.744, 1), (0.15, 0.77, 1), (0.28, 0.777, 1), (0.393, 0.821, 0.957), (0.437, 0.824, 0.873),
            ]
            a.near = Skin.Face(1, 0.78, 0.192, 0.372, 0.38)
            a.paws = (xy(0.433, 0.931), xy(0.691, 0.94)); a.thickness = 1.05; a.step = 1.13; a.speed = 2.54
        case .rabbit:
            a.size = 0.675; a.aspect = 1.202; a.hip = xy(0.226, 0.509); a.shoulder = xy(0.655, 0.532);
            a.ear = xy(0.773, 0.435)
            a.back = [
                (0.075, 0.415, 0.608), (0.18, 0.25, 0.67), (0.345, 0.256, 0.681), (0.581, 0.294, 0.718),
                (0.752, 0.335, 0.654), (0.815, 0.432, 0.546),
            ]
            a.head = [(0.01, 0.619, 1), (0.241, 0.642, 1), (0.359, 0.704, 1), (0.526, 0.728, 1), (0.576, 0.777, 0.887)]
            a.near = Skin.Face(1, 0.747, 0.212, 0.487, 0.428)
            a.paws = (xy(0.169, 0.95), xy(0.677, 0.946)); a.tail = []; a.thickness = 1.22; a.step = 0.94; a.speed = 2.26
        case .panda:
            a.size = 0.705; a.aspect = 1.763; a.hip = xy(0.17, 0.475); a.shoulder = xy(0.587, 0.444);
            a.ear = xy(0.774, 0.343)
            a.tail = []; a.paws = (xy(0.206, 0.925), xy(0.687, 0.92))
            a.back = [
                (0.008, 0.19, 0.57), (0.128, 0.088, 0.663), (0.268, 0.008, 0.707), (0.44, 0.014, 0.705),
                (0.588, 0.05, 0.64), (0.746, 0.04, 0.545), (0.821, 0.19, 0.433),
            ]
            a.head = [
                (0.013, 0.645, 1), (0.242, 0.642, 1), (0.448, 0.712, 1), (0.561, 0.782, 0.952), (0.6, 0.806, 0.846),
            ]
            a.near = Skin.Face(1, 0.548, 0.238, 0.535, 0.465)
            a.thickness = 2.12; a.step = 0.79; a.speed = 1.48
        case .raccoon:
            a.size = 0.681; a.aspect = 1.866; a.hip = xy(0.323, 0.42); a.shoulder = xy(0.626, 0.422);
            a.ear = xy(0.771, 0.234)
            a.back = [
                (0.143, 0.345, 0.50), (0.236, 0.144, 0.582), (0.46, 0.014, 0.67), (0.645, 0.063, 0.607),
                (0.775, 0.08, 0.472), (0.853, 0.18, 0.349),
            ]
            a.head = [(0.004, 0.687, 1), (0.166, 0.707, 1), (0.361, 0.755, 1), (0.448, 0.79, 0.851)]
            a.near = Skin.Face(1, 0.779, 0.166, 0.416, 0.318)
            a.tail = [xy(0.244, 0.366), xy(0.166, 0.483), xy(0.102, 0.613), xy(0.053, 0.807), xy(0.042, 0.931)]
            a.tailRadius = 0.062; a.paws = (xy(0.303, 0.923), xy(0.643, 0.933)); a.thickness = 1.29; a.step = 1.13;
            a.speed = 2.54
        default: break
        }
        // A cat steps short and often: about one and a quarter leg lengths a
        // stride at a walk, not two (PlayPlanner's Ability.stride agrees).
        if actor.isCat { a.step = 0.86 }
        Cast.member(actor, stage: .adult, look: .first).tune(&a)
        self.s = a
    }

    /// The pinnae have independent bases on the skull. A single revolved
    /// profile would join them into one peak when seen from the front.
    private struct Pinna {
        let crown, low, high, base, spread, thick, lean: Float
        var pivot: UV { xy((low + high) * 0.5, base) }
        init(_ crown: Float, _ low: Float, _ high: Float, _ base: Float, _ spread: Float, _ thick: Float, _ lean: Float)
        {
            self.crown = crown; self.low = low; self.high = high; self.base = base
            self.spread = spread; self.thick = thick; self.lean = lean
        }
    }
    private var ears: Pinna? {
        switch actor {
        // The tabby's ears stand where its photographs have them: on the
        // top corners of its own head (Cast/TabbyHead.swift), well apart,
        // grown with it about the joint with the neck (TabbyHead.grow).
        case .tabby: Pinna(0.084, 0.8113, 0.8903, 0.1026, 0.1008, 0.031, 0.2)
        case .tuxedo: Pinna(0.091, 0.849, 0.931, 0.151, 0.058, 0.033, 0.25)
        case .siamese: Pinna(0.107, 0.844, 0.938, 0.173, 0.057, 0.031, 0.331)
        case .fox: Pinna(0.105, 0.83, 0.923, 0.176, 0.061, 0.034, 0.26)
        case .corgi: Pinna(0.173, 0.717, 0.822, 0.259, 0.065, 0.037, 0.34)
        case .rabbit: Pinna(0.252, 0.68, 0.812, 0.32, 0.052, 0.034, 0.209)
        case .raccoon: Pinna(0.058, 0.761, 0.864, 0.147, 0.071, 0.043, 0.33)
        default: nil
        }
    }
    private var footHeight: Float { min(0.057, 0.034 * s.thickness) }
    /// How far a cat at ease carries its tail up from the line it was
    /// photographed (or made) with.
    static let catTailLift: Float = 0.73
    /// The trunk is one skin over a row of vertebrae. A quadruped wears no
    /// cloth, so the cloth bands carry its back.
    private static let rings = 73
    private static func vertebra(_ ring: Int) -> Int { min(Bone.cloth.count - 1, ring * Bone.cloth.count / (rings + 1)) }
    /// Where each vertebra sits at rest, along the body from the middle of the back.
    private var vertebrae: [Float] {
        var sum = [Float](repeating: 0, count: Bone.cloth.count), n = sum
        let start = s.back.first!.0, end = s.back.last!.0
        for ring in 0...Self.rings {
            let x = mixf(start, end, Float(ring) / Float(Self.rings))
            sum[Self.vertebra(ring)] += (x - s.pivot.x) * s.units.x
            n[Self.vertebra(ring)] += 1
        }
        return zip(sum, n).map { $0 / max(1, $1) }
    }
    /// How far this animal's back folds and opens when it gathers itself.
    private var supple: Float {
        switch actor {
        case .rabbit: 1.15
        case .fox: 0.9
        case .raccoon: 0.75
        case .corgi: 0.6
        case .panda: 0.4
        default: 1
        }
    }
    /// The back between hip and shoulder bends as one arc. The pelvis and
    /// the rib cage beyond them stay straight. A positive bend arches it.
    private struct Spine {
        let half: Float, bend: Float
        private var limit: Float { 1.12 * half }
        func angle(_ x: Float) -> Float { -bend * max(-limit, min(limit, x)) / half }
        func point(_ x: Float) -> UV {
            let inside = max(-limit, min(limit, x))
            let k = bend / half
            var p =
                abs(k) < 0.0001
                ? UV(inside, -0.5 * k * inside * inside) : UV(sin(k * inside) / k, (cos(k * inside) - 1) / k)
            let beyond = x - inside
            if beyond != 0 {
                let a = angle(x)
                p += UV(cos(a), sin(a)) * beyond
            }
            return p
        }
    }
    private var segment: Float { s.tailLength * s.tailGrowth / Float(Bone.tail.count) }
    private func fur(at fraction: Float) -> UV {
        var remaining = s.tailLength * fraction
        for (a, b) in zip(s.tail, s.tail.dropFirst()) {
            let length = simd_length((b - a) * s.units)
            if length >= remaining { return mix2(a, b, remaining / length) }
            remaining -= length
        }
        return s.tail.last ?? .zero
    }
    private func lengths(_ front: Bool) -> V {
        if let made = front ? s.fore : s.hind { return made }
        let reach = s.size * (1 - (front ? s.shoulder.y : s.hip.y)) - footHeight
        return front ? V(0.47, 0.441, 0.117) * reach : V(0.487, 0.448, 0.231) * reach
    }
    func build(_ mesh: inout Skin) {
        mesh.loft(
            .trunk, 0, s.pivot, s.size, s.back, across: true, depth: 0.86, rows: Self.rings, sides: 34,
            bands: (0...Self.rings).map { Bone.cloth[Self.vertebra($0)] })
        var profile = s.head
        var portrait = s.near
        if let ears {
            for near in [true, false] {
                let ear: [Skin.Slice] = [
                    (0.004, ears.low, ears.high),
                    (ears.base * 0.68, ears.low, ears.high), (ears.base, ears.low + 0.012, ears.high - 0.009),
                ]
                let end = s.head.last!.0
                let frontScale = portrait.size.y / end
                let x = portrait.middle.x + (near ? -1 : 1) * portrait.size.x * 0.31
                let face = Skin.Face(
                    1, x, ears.base * frontScale * 0.51, 0.334 * portrait.size.x, ears.base * frontScale)
                mesh.loft(
                    near ? .earL : .earR, 0, ears.pivot, s.size, ear, depth: 0.823, maxDepth: ears.thick,
                    face: face, rows: 34, sides: 22)
            }
            let crown = ears.crown
            let cut = (crown - s.head.first!.0) / (s.head.last!.0 - s.head.first!.0)
            portrait.middle.y += portrait.size.y * cut * 0.5
            portrait.size.y *= 1 - cut
            profile = [(crown, ears.low - 0.048, min(1, ears.high + 0.009))] + s.head.filter { $0.0 > crown }
        }
        mesh.loft(.head, 0, s.ear, s.size, profile, depth: 0.91, maxDepth: 0.138, face: portrait, rows: 64, sides: 36)
        let girth = s.thickness
        mesh.shaft(
            .neck, 0, s.shoulder, s.ear, simd_length((s.ear - s.shoulder) * s.units),
            0.129 * sqrt(girth), 0.077 * sqrt(girth), radius: 0.123, depth: 0.91)
        if actor == .rabbit {
            mesh.ovoid(.tail0, 0, xy(0.054, 0.544), xy(0.032, 0.058), V(0.069, 0.06, 0.051))
        }
        for (i, bone) in Bone.tail.enumerated() where !s.tail.isEmpty {
            let t = Float(i) / Float(Bone.tail.count), end = t + 1 / Float(Bone.tail.count)
            let width: Float = actor == .fox ? 0.62 + 0.66 * sin(t * .pi) : 1 - 0.36 * t
            let r = s.tailRadius * width
            mesh.shaft(
                bone, 0, fur(at: t), fur(at: end), segment, r, r * (i == 11 ? 0.58 : 0.95),
                radius: 0.88 * r / s.size, cap: 0.72, sides: 13)
        }
        for near in [false, true] {
            for front in [false, true] {
                let l = lengths(front)
                let leg = front ? s.shoulder : s.hip, paw = front ? s.paws.1 : s.paws.0
                var knee = mix2(leg, paw, 0.48)
                if actor == .siamese { knee.x = front ? 0.771 : 0.286 }
                if actor == .fox && !front { knee.x = 0.385 }
                var ankle = mix2(knee, paw, 0.71)
                if !front && actor == .siamese { ankle.x = 0.259 }
                if !front && actor == .fox { ankle.x = 0.389 }
                let thigh: Bone = front ? (near ? .armL : .armR) : (near ? .thighL : .thighR)
                let calf: Bone = front ? (near ? .elbowL : .elbowR) : (near ? .calfL : .calfR)
                let end: Bone = front ? (near ? .wristL : .wristR) : (near ? .shinL : .shinR)
                let foot: Bone = front ? (near ? .handL : .handR) : (near ? .footL : .footR)
                let r: Float = front ? 0.071 : 0.091
                let mid: Float = (front ? 0.041 : 0.054) * girth
                mesh.shaft(
                    thigh, 0, leg, knee, l.x, r * pow(girth, 0.75), mid,
                    mid: (front ? 0.062 : 0.082) * pow(girth, 0.81), radius: front ? 0.086 : 0.108, depth: 0.90, cap: 0.70, sides: 24)
                mesh.shaft(calf, 0, knee, ankle, l.y, mid, 0.026 * girth, radius: 0.047 * girth, cap: 0.72, sides: 24)
                mesh.shaft(end, 0, ankle, paw, l.z, 0.028 * girth, 0.026 * girth, radius: 0.036 * girth, cap: 0.67, sides: 22)
                mesh.ovoid(
                    foot, 0, paw, xy(0.039, 0.042), V(footHeight * 1.56, footHeight, footHeight * 1.01),
                    offset: V(0.013, 0, 0))
                if [.corgi, .fox, .raccoon, .panda].contains(actor) {
                    let toes = actor == .panda || actor == .raccoon ? 5 : 4
                    for i in 0..<toes {
                        let z = (Float(i) - Float(toes - 1) * 0.5) * footHeight * 0.36
                        // The sole remains the original measured support surface.
                        mesh.ovoid(foot, 0, paw, xy(0.014, 0.022),
                            V(footHeight * 0.64, footHeight * 0.61, footHeight * 0.28),
                            offset: V(footHeight * (1.01 - 0.10 * abs(Float(i) - Float(toes - 1) * 0.5)), -footHeight * 0.08, z))
                    }
                }
            }
        }
        let limbs: [Bone] = [.armL, .armR, .elbowL, .elbowR, .wristL, .wristR,
            .thighL, .thighR, .calfL, .calfR, .shinL, .shinR, .neck]
        AnimalCoat.grow(&mesh, actor: actor, bones: Set(Bone.cloth + Bone.tail + limbs))
    }

    func pose(_ given: LiveMotion, view: SurfaceView) -> Skeleton {
        // A model's own steps: shorter and more of them over the same
        // ground, so a planted paw still keeps still on it.
        var m = given
        if let cadence = s.cadence { m.stride *= CGFloat(cadence) }
        let d = Drive(m, run: s.speed)
        var sk = Skeleton(m, view: view)
        let stride = s.step * (0.69 + 0.31 * d.run) / (s.cadence ?? 1)
        let drive = d.pace * (1 - d.air) * (1 - d.grip)
        let gallop = actor == .rabbit ? Float(1) : ease((d.run - 0.41) / 0.58)
        // A walking cat glides: its back hardly rises and falls.
        let lift: Float = actor.isCat ? mixf(0.011, 0.024, gallop) : 0.024
        let bob = lift * drive * (0.5 - 0.5 * cos(2 * d.phase)) + gallop * drive * 0.016 * sin(d.phase)
        let pull = d.grip * ease((d.hand.y - 0.239) / 0.501)
        let press = d.grip * ease((0.654 - d.hand.y) / 0.315) * ease(d.hand.y / 0.317)
        let sit = d.sit
        // The resting wrist bears weight directly below the shoulder.
        // Retain the full flexion reserve for running, gathering and taking
        // props. None of this shifts a toe or a contact target.
        let work = max(d.grip, d.air, max(d.touch, sit), sat(Float(m.act?.presence ?? 0)))
        let repose = (1 - ease(drive / 0.82)) * (1 - ease(work)) * (1 - ease(abs(d.load) * 2))
        let bow = d.touch * ease((0.41 - d.aim.y) / 0.31)
        // Pitch the back around the loaded front legs. A corgi and a
        // long-legged cat lower their haunches by different amounts.
        let spine = (s.shoulder - s.hip) * s.units
        let drop = max(0, s.size * (1 - s.hip.y) - (s.seat ?? 0.024 + 0.132 * sqrt(s.thickness)))
        let slope = asin(min(0.76, drop / simd_length(spine)))
        let pitch = sit * slope - 0.193 * bow
        // A gallop rocks the whole back: the forehand rises as the front
        // legs push off and comes down again for their next landing.
        let rock = (0.039 + 0.052 * gallop * supple) * sin(d.phase) * drive
        let steady = d.air * d.stretch * 0.46 + pull * 1.176 - 0.091 * d.lean + 0.048 * d.wobble + pitch
        let bank = steady + rock
        // Gathered once per stride, after the front legs leave the ground
        // and the hind legs swing under; opened as the hind legs push off.
        // A crouch and a landing fold the back, a leap opens it.
        let gather = cos(d.phase - 2.07)
        let fold =
            supple * (0.3 * gallop * drive * gather + 0.028 * (1 - gallop) * drive * sin(2 * d.phase))
            + supple * (0.24 * max(0, d.load) + 0.15 * sit - 0.2 * d.air * d.stretch - 0.12 * pull)
            + 0.012 * d.breath
        let arch = Spine(half: 0.5 * (s.shoulder.x - s.hip.x) * s.units.x, bend: fold)
        let sag = arch.point(arch.half).y
        let rootHeight =
            s.size * (1 - s.pivot.y) - 0.025 - drive * mixf(actor.isCat ? 0.02 : 0.052, 0.038, gallop) * (s.walkDrop ?? 1) + bob
            - d.load * 0.131
            + d.breath * 0.005
        let weight = UV(0.052 * sit + 0.043 * d.touch, -0.5 * drop * sit - 0.035 * bow)
        let root =
            UV(-0.014 + 0.033 * d.lean - 0.048 * pull, rootHeight + 0.125 * pull + 0.16 * press + d.air * 0.064)
            + weight
        // Hip and shoulder keep their height while the back between them
        // rises into an arch or sinks as it opens.
        func place(_ uv: UV) -> UV {
            let rest = (uv - s.pivot) * s.units
            let bent = arch.point(rest.x) + turned(UV(0, rest.y), arch.angle(rest.x)) - UV(0, sag)
            return root + turned(bent, bank)
        }
        let hip = place(s.hip), shoulder = place(s.shoulder)
        let aim = d.gaze * 0.22 + 0.058 * d.breath + d.wobble * 0.091 - 0.45 * pitch
        // The neck takes up most of what the chest does, so the eyes
        // travel level while the body works underneath them.
        let carried = steady + 0.3 * rock + 0.3 * arch.angle(arch.half)
        let head = shoulder + turned((s.ear - s.shoulder) * s.units, carried + aim - 0.22 * pull)
        let roll = rx(0.046 * drive * sin(d.phase)), breathing = V(1, 1 + 0.016 * d.breath, 1)
        sk.set(.trunk, point3(root), rot: rz(bank) * roll, scale: breathing)
        for (band, x) in zip(Bone.cloth, vertebrae) {
            let turn = bank + arch.angle(x)
            let at = root + turned(arch.point(x) - UV(0, sag), bank) - turned(UV(x, 0), turn)
            sk.set(band, point3(at), rot: rz(turn) * roll, scale: breathing)
        }
        // The idle glance turns the face a little towards the viewer. The
        // tabby keeps it towards the viewer whichever way it faces, rather
        // than looking away from the room each time it walks to the left.
        let glance = actor == .tabby ? d.headLead + (d.yaw - d.headLead) * d.facing : d.yaw
        let skull = rz(carried * 0.48 + aim + 0.027 * sin(d.phase * 2) * drive) * ry(-glance) * rx(0.04 * d.dtail)
        sk.set(.head, point3(head), rot: skull)
        if let made = s.modelEars {
            // A model's ears stand where it has them on its skull, and turn
            // as the rig turns its own, without their resting lean.
            for near in [true, false] {
                let sign: Float = near ? 1 : -1
                let base = point3(head) + skull * (near ? made.near : made.far)
                let restless = pow(sat(0.51 + 0.49 * sin(d.t * 2.73 + 1.2 * sign)), 11)
                let late = 0.26 * max(0, d.load) + 0.21 * d.wobble + (actor == .rabbit ? 0.11 * sin(d.phase - 1.1) * drive : 0)
                let angle = 0.23 * drive + 0.131 * d.stretch * d.air + 0.121 * restless + late
                sk.set(near ? .earL : .earR, base, rot: skull * rz(angle), gain: near ? 1 : 0.946)
            }
        } else if let ear = ears {
            for near in [true, false] {
                let sign: Float = near ? 1 : -1
                let y = sign * ear.spread
                let base = point3(head) + skull * point3((ear.pivot - s.ear) * s.units, y)
                let restless = pow(sat(0.51 + 0.49 * sin(d.t * 2.73 + 1.2 * sign)), 11)
                // Ears trail what the head does: back in a run, flat as
                // a landing is taken up, thrown by a sudden stop.
                let late = 0.26 * max(0, d.load) + 0.21 * d.wobble + (actor == .rabbit ? 0.11 * sin(d.phase - 1.1) * drive : 0)
                let angle = 0.068 * sign + 0.23 * drive + 0.131 * d.stretch * d.air + 0.121 * restless + late
                let axes = skull * rz(angle) * rx(sign * ear.lean) * ry(-0.23 * sign)
                sk.set(near ? .earL : .earR, base, rot: axes, gain: near ? 1 : 0.946)
            }
        }
        sk.length(.neck, shoulder, head, 0, simd_length((s.ear - s.shoulder) * s.units))
        if actor == .rabbit { sk.set(.tail0, place(s.puff ?? xy(0.073, 0.522)), 0) }
        if let first = s.tail.first {
            var last = point3(place(s.tailRoot ?? first))
            for (i, bone) in Bone.tail.enumerated() {
                let t = Float(i) / Float(Bone.tail.count)
                let wave = 0.34 * sin(2.9 * d.t - 4.4 * t) + 0.19 * sin(d.phase - 3.1 * t) * drive
                // A cat at ease walks with its tail up; it streams out behind
                // only at a gallop.
                let up = actor.isCat
                    ? Self.catTailLift * (1 - drive) + drive * 0.12 * gallop
                    : (actor == .fox ? 0.59 * d.air : 0)
                let pelvis = bank - pitch + 0.6 * arch.angle(-arch.half)
                // The far end of a tail is late: it hangs below a rising
                // body, streams above a falling one and dips at a landing.
                let trailing = t * (0.42 * d.air * d.stretch + 0.38 * max(0, d.load))
                let sweep = pelvis * (1 - t) + wave - up - 0.44 * d.lean * (1 - t) + 0.48 * d.wobble + trailing
                let delta = (fur(at: t + 1 / 12) - fur(at: t)) * s.units
                var theta = angleDown(delta) + sweep
                if actor.isCat {
                    // Walking, the tail goes up from the root and hooks over
                    // at the tip, swaying a little with each step.
                    let carry = 0.92 * drive * (1 - gallop) * (1 - d.air)
                    let hooked = -2.3 - 0.3 * t - 1.15 * t * t * t + 0.35 * wave + pelvis * (1 - t)
                    theta = mixf(theta, hooked, carry)
                }
                if last.y < 0.14 { theta -= ease((0.14 - last.y) / 0.13) * 1.14 }
                let side = 0.32 * sin(1.94 * d.t - t * 4.2) + 0.27 * d.wobble
                // When a gallop stops, the last links can drop faster
                // than the pelvis. Lay the brush along the ground without
                // shortening the segments or suppressing the sideways wag.
                if actor == .fox || actor == .raccoon {
                    let clearance: Float = actor == .fox ? 0.118 : 0.074
                    let floor = clearance - 0.55 * max(d.air, d.grip)
                    let span = segment * cos(side)
                    if last.y - span * cos(theta) < floor {
                        theta = -acos(max(-1, min(1, (last.y - floor) / span)))
                    }
                }
                let basis = rz(theta) * rx(side)
                sk.set(bone, last, rot: basis)
                last += basis * V(0, -segment, 0)
            }
        }
        for near in [false, true] {
            let side: Float = near ? 1 : -1
            let gain: Float = near ? 1.005 : 0.835
            for front in [false, true] {
                let sign: Float = front ? 1 : -1
                let l = lengths(front)
                let rootJoint = front ? shoulder : hip
                // A cat stands with its legs under it, the paws almost in
                // one line, not out at the sides like a table's.
                let z = side * (s.spread.map { front ? $0.x : $0.y }
                    ?? (actor == .tabby ? (front ? 0.064 : 0.062) : (front ? 0.083 : 0.076)) * sqrt(s.thickness))
                let feline = actor.isCat
                let duty = feline ? mixf(0.66, 0.3, d.run) : mixf(0.57, 0.279, d.run)
                let rise = (0.073 + 0.069 * d.run) * (front ? 0.94 : 1)
                // A cat walks in lateral sequence: each hind paw comes down a
                // quarter of a stride before the fore paw on its own side and
                // lands where that fore paw stood. Faster, the pairs become
                // diagonal, a trot, until the gallop takes over.
                let lag: Float = feline ? mixf(0.25, 0.5, ease((d.run - 0.28) / 0.14)) : 0.42
                let walk = Footfall(
                    d.cycles + (near ? 0 : 0.5) + (front ? 0 : lag), duty: duty, span: stride, rise: rise)
                let bound = Footfall(
                    d.cycles + (near ? 0 : 0.145) + (front ? 0 : 0.48), duty: duty, span: stride, rise: rise)
                let footstep = Footfall(from: walk, to: bound, amount: gallop)
                let rest = (front ? s.shoulder.x - s.pivot.x : s.hip.x - s.pivot.x) * s.units.x
                let own = s.toes.map { front ? $0.x : $0.y } ?? 0
                let center = (rest + own) * (0.6 + 0.4 * d.stance) + side * 0.029 * (1 - drive)
                var toe = UV(center + drive * footstep.offset, footHeight + footstep.height * drive)
                let high = d.stretch
                let extent = (0.167 + 0.087 * high) * (0.66 + 0.39 * d.run) + side * d.lead * 0.051
                var flying =
                    rootJoint
                    + UV(
                        sign * extent + high * 0.089,
                        -0.168 + sign * high * 0.128 + 0.041 * side * d.lead + 0.046 * (1 - d.stance))
                if !front, let k = s.hindFlight {
                    flying = UV(mixf(center, flying.x, k.x), mixf(footHeight, flying.y, k.y))
                }
                toe = mix2(toe, flying, d.air)
                let cycle = sin(d.phase + (near ? 0 : Float.pi))
                let target = near ? d.hand : d.other
                let rim = target.y
                var planted: UV
                if front {
                    // Reach farther onto the horizontal surface one paw at
                    // a time. A contact below the head is no longer a wall.
                    let step = near ? ease((0.53 - rim) / 0.229) : ease((0.307 - rim) / 0.193)
                    let x = mixf(target.x + 0.021, center, step)
                    planted = UV(x, rim + footHeight * (0.61 + 0.39 * step) + 0.064 * sin(step * .pi))
                } else {
                    let push = ease((0.37 + side * 0.022 - rim) / 0.158)
                    let step = ease((0.202 + side * 0.019 - rim) / 0.139)
                    let wall = min(0.231 + 0.029 * cycle, target.x - 0.037)
                    let up = mixf(0.139 + 0.094 * cycle, max(0, rim) + 0.038 * sin(step * .pi), push)
                    planted = UV(mixf(wall, center, step), footHeight + up)
                    if m.poleGrip > 0 {
                        let opposite = near ? d.other : d.hand
                        let brace = UV(opposite.x - 0.019, footHeight + 0.151 + opposite.y - Float(m.poleReach))
                        planted = mix2(planted, brace, ease(Float(m.poleGrip)))
                    }
                }
                toe = mix2(toe, planted, d.grip)
                if front {
                    if near {
                        let goal = UV(max(0.031, d.aim.x - 0.012), max(footHeight, d.aim.y + 0.011))
                        toe = mix2(toe, goal, d.touch)
                        toe.y += 0.109 * sin(d.touch * Float.pi)
                    }
                    toe.x += 0.021 * sit
                } else {
                    var reach: Float = 0.11
                    if let hock = s.sitHock {
                        // A model sits on its hocks: the thigh forward and
                        // a little down from the hip, the shank back down to
                        // the hock on the floor, the foot ahead of it, so
                        // the haunch folds round the leg instead of the knee
                        // being pushed up through it.
                        let ankleY = footHeight + l.z * cos(hock)
                        let kneeY = mixf(ankleY, hip.y, 0.45)
                        let ahead = sqrt(max(0, l.x * l.x - (hip.y - kneeY) * (hip.y - kneeY)))
                        let back = sqrt(max(0, l.y * l.y - (kneeY - ankleY) * (kneeY - ankleY)))
                        reach = ahead - back + l.z * sin(hock)
                    }
                    toe.x = mixf(toe.x, hip.x + reach + side * 0.022, sit)
                }
                // A compressed hind leg folds at the hock. Keep the
                // ankle below its pole during transfer to the flight arc.
                let limit = max(footHeight, rootJoint.y - l.z - 0.084)
                let extended = front ? max(d.grip, d.touch, d.air) : 0
                toe.y = mixf(min(toe.y, limit), toe.y, extended)
                // Bound the metacarpal chain on a large, unexpected gap.
                let length = (l.x + l.y + l.z) * 1.085
                let delta = toe - rootJoint
                if simd_length_squared(delta) > length * length { toe = rootJoint + simd_normalize(delta) * length }
                // A cat folds its wrist right back as a fore paw leaves the
                // ground and opens it again only to reach for the next step.
                let swing = actor.isCat
                    ? (front ? 1.25 * min(0, footstep.toe) + 0.3 * max(0, footstep.toe)
                        : 0.42 * footstep.toe)
                    : (front ? 0.38 : 0.34) * footstep.toe
                var ankleAngle =
                    front
                    ? (s.ankles?.x ?? 0.072) + swing * drive + 0.71 * pull
                    : (s.ankles?.y ?? 0.26) + (swing - s.pawTrail * footstep.airborne) * drive + 0.56 * pull
                if !front, let hock = s.sitHock { ankleAngle = mixf(ankleAngle, hock, sit) }
                var ankle = toe - turned(xy(0, -l.z), ankleAngle)
                var bent = Skeleton.hinge(rootJoint, ankle, l.x, l.y, front ? -1 : 1)
                if !front, let floor = s.kneeFloor {
                    // A model's long hind leg, folded under a low hip: as the
                    // paw goes back under the hip the knee would go down to
                    // the floor. The heel comes up off it instead, as a
                    // rabbit's does when it pushes off; the toe stays put.
                    var angle = ankleAngle
                    let lowest = (floor + footHeight) * (1 - sit)
                    for _ in 0..<10 where bent.y < lowest {
                        angle -= 0.12
                        ankle = toe - turned(xy(0, -l.z), angle)
                        bent = Skeleton.hinge(rootJoint, ankle, l.x, l.y, 1)
                    }
                }
                let straight = mix2(rootJoint, ankle, l.x / max(0.001, l.x + l.y))
                var flex: Float
                switch actor {
                case .panda: flex = front ? 0.91 : 0.65
                case .rabbit: flex = front ? 0.66 : 0.18
                case .corgi: flex = front ? 0.83 : 0.42
                case .fox: flex = front ? 0.83 : 0.37
                default: flex = front ? 0.76 : 0.40
                }
                if let made = s.flex { flex = front ? made.x : made.y }
                let knee = mix2(bent, straight, flex * repose)
                let thigh: Bone = front ? (near ? .armL : .armR) : (near ? .thighL : .thighR)
                let calf: Bone = front ? (near ? .elbowL : .elbowR) : (near ? .calfL : .calfR)
                let end: Bone = front ? (near ? .wristL : .wristR) : (near ? .shinL : .shinR)
                let foot: Bone = front ? (near ? .handL : .handR) : (near ? .footL : .footR)
                sk.length(thigh, rootJoint, knee, z, l.x, gain: gain)
                sk.length(calf, knee, ankle, z, l.y, gain: gain)
                sk.length(end, ankle, toe, z, l.z, gain: gain)
                sk.set(foot, toe, z, 0.61 * footstep.toe * drive + 0.47 * d.air * sign + pull * 0.9, gain: gain)
            }
        }
        return sk
    }
}
