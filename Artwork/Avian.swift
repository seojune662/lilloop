import Foundation
import LoopCore
import simd

struct Avian: Rigging {
    let actor: DesktopActor
    struct Study {
        var height: Float = 0.69, aspect: Float = 1.088
        var hip = xy(0.464, 0.736), shoulder = xy(0.67, 0.456), head = xy(0.712, 0.246)
        var leg = xy(0.484, 0.929), toes = xy(0.567, 0.962)
        var profile: [Skin.Slice] = [
            (0.006, 0.54, 0.68), (0.22, 0.394, 0.79), (0.469, 0.293, 0.803), (0.622, 0.271, 0.764),
            (0.765, 0.261, 0.647), (0.846, 0.345, 0.552),
        ]
        var skull: [Skin.Slice] = [(0.006, 0.576, 1), (0.207, 0.596, 1), (0.314, 0.631, 0.774)]
        var face = Skin.Face(1, 0.739, 0.163, 0.43, 0.32)
        var origin = xy(0.472, 0.544)
        var wing: [Skin.Slice] = [(0.008, 0, 0.443), (0.168, 0, 0.614), (0.339, 0, 0.739), (0.509, 0.246, 0.559)]
        var wingSize: Float = 0.99
        var span: Float = 0.63, pace: Float = 2.91
        var foot: Float = 0.03
        /// The tip of the bill from the head's pivot, when it is not the
        /// photograph's (a whole model's: BirdFigure).
        var bill: UV?
        var ratio: UV { UV(aspect, -1) * height }
    }
    private var s: Study
    private var bill: UV {
        if let bill = s.bill { return bill }
        let tip: UV =
            switch actor {
            case .penguin: UV(0.993, 0.151)
            case .chick: UV(0.987, 0.301)
            case .puffin: UV(0.978, 0.281)
            case .parrot: UV(0.981, 0.339)
            case .owl: UV(0.914, 0.333)
            default: UV(0.988, 0.273)
            }
        return (tip - s.head) * s.ratio
    }
    init(_ actor: DesktopActor) {
        self.actor = actor
        var a = Study()
        switch actor {
        case .penguin:
            a.height = 0.866; a.aspect = 0.602; a.pace = 1.54; a.span = 0.55
            a.hip = xy(0.271, 0.773); a.shoulder = xy(0.362, 0.292); a.head = xy(0.516, 0.141)
            a.leg = xy(0.292, 0.932); a.toes = xy(0.414, 0.958)
            a.profile = [
                (0.015, 0.356, 0.94), (0.163, 0.166, 0.857), (0.319, 0.094, 0.845), (0.522, 0.095, 0.783),
                (0.679, 0.209, 0.581), (0.738, 0.26, 0.475),
            ]
            a.skull = [(0.003, 0.337, 1), (0.113, 0.337, 1), (0.187, 0.308, 0.646)]
            a.face = Skin.Face(1, 0.55, 0.094, 0.795, 0.19)
            a.origin = xy(0.489, 0.267)
            a.wing = [(0.014, 0, 0.189), (0.156, 0, 0.267), (0.332, 0.061, 0.326), (0.495, 0.17, 0.282)]
            a.wingSize = 0.943
        case .chick:
            a.height = 0.566; a.aspect = 0.925; a.pace = 1.54; a.span = 0.55
            a.hip = xy(0.367, 0.715); a.shoulder = xy(0.577, 0.402); a.head = xy(0.69, 0.274)
            a.leg = xy(0.379, 0.92); a.toes = xy(0.476, 0.952)
            a.profile = [
                (0.016, 0.352, 0.537), (0.149, 0.255, 0.729), (0.31, 0.137, 0.788), (0.527, 0.131, 0.785),
                (0.728, 0.221, 0.692), (0.824, 0.204, 0.49),
            ]
            a.skull = [(0.006, 0.426, 1), (0.16, 0.442, 1), (0.253, 0.45, 1), (0.356, 0.496, 0.816)]
            a.face = Skin.Face(1, 0.698, 0.174, 0.602, 0.341)
            a.origin = xy(0.456, 0.364)
            a.wing = [(0.014, 0.062, 0.265), (0.137, 0.03, 0.419), (0.357, 0.066, 0.476), (0.499, 0.158, 0.361)]
            a.wingSize = 0.58
        case .owl:
            a.height = 0.733; a.aspect = 1.189
            a.hip = xy(0.54, 0.715); a.shoulder = xy(0.638, 0.362); a.head = xy(0.748, 0.289)
            a.leg = xy(0.607, 0.938); a.toes = xy(0.69, 0.951)
            a.profile = [
                (0.005, 0.603, 0.879), (0.131, 0.467, 0.877), (0.39, 0.258, 0.841), (0.555, 0.17, 0.821),
                (0.723, 0.135, 0.727), (0.812, 0.222, 0.541),
            ]
            a.skull = [(0.006, 0.562, 1), (0.223, 0.595, 1), (0.355, 0.62, 0.97), (0.409, 0.697, 0.837)]
            a.face = Skin.Face(1, 0.70, 0.179, 0.551, 0.356)
            a.origin = xy(0.524, 0.544)
            a.wing = [
                (0.014, 0.036, 0.393), (0.155, 0.011, 0.544), (0.34, 0.038, 0.692), (0.45, 0.136, 0.676),
                (0.567, 0.266, 0.541),
            ]
        case .parrot:
            a.height = 0.625; a.aspect = 1.679; a.hip = xy(0.63, 0.739); a.shoulder = xy(0.724, 0.398);
            a.head = xy(0.808, 0.264)
            a.leg = xy(0.633, 0.919); a.toes = xy(0.699, 0.948)
            a.profile = [
                (0.016, 0.844, 0.99), (0.184, 0.701, 0.986), (0.406, 0.455, 0.799), (0.6, 0.19, 0.821),
                (0.789, 0.126, 0.683), (0.884, 0.208, 0.437),
            ]
            a.skull = [(0.007, 0.703, 1), (0.185, 0.728, 1), (0.33, 0.728, 1), (0.377, 0.737, 0.829)]
            a.face = Skin.Face(1, 0.865, 0.12, 0.299, 0.271)
            a.origin = xy(0.55, 0.441)
            a.wing = [
                (0.014, 0, 0.335), (0.182, 0, 0.437), (0.371, 0.01, 0.563), (0.506, 0.071, 0.553), (0.59, 0.16, 0.459),
            ]
            a.wingSize = 1.062
        case .puffin:
            a.height = 0.688; a.aspect = 1.06
            a.hip = xy(0.456, 0.697); a.shoulder = xy(0.605, 0.395); a.head = xy(0.721, 0.223)
            a.leg = xy(0.486, 0.931); a.toes = xy(0.561, 0.948)
            a.profile = [
                (0.003, 0.692, 0.834), (0.201, 0.477, 0.809), (0.445, 0.281, 0.811), (0.622, 0.169, 0.72),
                (0.753, 0.208, 0.596), (0.864, 0.308, 0.491),
            ]
            a.skull = [(0.003, 0.557, 1), (0.173, 0.561, 1), (0.259, 0.606, 1), (0.322, 0.612, 0.816)]
            a.face = Skin.Face(1, 0.742, 0.127, 0.505, 0.257)
            a.origin = xy(0.46, 0.511)
            a.wing = [
                (0.014, 0, 0.327), (0.174, 0, 0.512), (0.316, 0.041, 0.647), (0.471, 0.351, 0.645),
                (0.551, 0.411, 0.545),
            ]
        default: break
        }
        Cast.member(actor, stage: .adult, look: .first).tune(&a)
        // A bird drawn as its whole model is fitted to the model instead.
        BirdFigure.tune(actor, &a)
        self.s = a
    }
    func build(_ mesh: inout Skin) {
        if BirdFigure.active(actor) {
            // Tripo's bird, whole (Cast/BirdFigure.swift): its texture is
            // the first page, and it is bound where the rig and the bird's
            // own turns put each bone at rest.
            let member = Cast.member(actor, stage: .adult, look: .first)
            let rest = Performer(base: self, member: member, paint: 1).pose(BirdFigure.rest, view: .wall)
            BirdFigure.bind(&mesh, actor: actor, page: 0, rest: rest)
            return
        }
        mesh.loft(
            .trunk, 0, s.hip, s.height, s.profile, across: true, depth: 0.92, maxDepth: 0.157, rows: 68, sides: 30)
        mesh.loft(.head, 0, s.head, s.height, s.skull, depth: 0.81, maxDepth: 0.105, face: s.face, rows: 52, sides: 32)
        let reach = simd_length((s.head - s.shoulder) * s.ratio)
        mesh.shaft(.neck, 0, s.shoulder, s.head, reach, 0.081, 0.06, radius: 0.062)
        for near in [false, true] {
            mesh.loft(
                near ? .wingL : .wingR, 3, s.origin, s.wingSize, s.wing, across: true, depth: 0.18, maxDepth: 0.032,
                rows: 61, sides: 18)
            let length = s.height * (s.leg.y - s.hip.y)
            let joint = mix2(s.hip, s.leg, 0.57)
            let thick: Float = actor == .penguin ? 0.024 : 0.016
            mesh.shaft(near ? .thighL : .thighR, 0, s.hip, joint, length * 0.65, thick * 1.46, thick, radius: 0.022)
            mesh.shaft(near ? .calfL : .calfR, 0, joint, s.leg, length * 0.56, thick, thick * 0.87, radius: 0.021)
            mesh.ovoid(
                near ? .footL : .footR, 0, s.toes, xy(0.122, 0.028), V(0.065, 0.018, 0.04), offset: V(0.031, 0, 0))
        }
        // The outstretched wing keeps the study's measured planform, but
        // has overlapping, rounded feather edges instead of a single foil.
        if actor != .chick && actor != .mallard && actor != .penguin {
            Plumage.contour(&mesh, bones: [.wingL, .wingR], density: 3900,
                            length: 0.025, width: 0.009, lift: 0.0020,
                            flow: V(-0.8, -0.45, 0), salt: actor == .owl ? 31 : 37)
        }
    }

    func pose(_ m: LiveMotion, view: SurfaceView) -> Skeleton {
        let d = Drive(m, run: s.pace)
        var sk = Skeleton(m, view: view)
        let flying = d.lift
        let walk = d.pace * (1 - d.air) * (1 - flying)
        let side = 0.091 * sin(d.phase) * walk + 0.08 * d.wobble
        let flightPitch: Float = actor == .penguin ? -0.421 : actor == .mallard ? -0.25 : -0.49
        // Perched birds investigate with their beak. Counterbalance the
        // forward nod by shifting weight backwards over their claws.
        let rest = flightPitch * flying + 0.123 * d.stretch * d.air - 0.204 * d.lean - 0.15 * d.load
        let bob = 0.017 * walk * cos(d.phase * 2) + 0.005 * d.breath + 0.019 * sin(d.flutter) * flying
        let stand = UV(
            -0.038 + 0.022 * sin(d.phase) * walk,
            s.height * (1 - s.hip.y) - 0.01 + bob - 0.058 * d.load + 0.097 * flying)
        let nod = d.gaze * 0.25 + 0.072 * d.dtail
        // Free-play toys use the finished sculpted bills. The photographic
        // study landmarks remain the contract for the existing repertoires.
        let liveToy = abs(m.ballGesture) > 0.001 && m.touch > 0
        var objectBill = V(bill.x, bill.y, 0)
        if liveToy, let model = s.bill {
            objectBill = V(model.x, model.y, 0)
        } else if liveToy {
            switch actor {
            case .owl: objectBill = V(0.181, -0.014, 0)
            case .puffin: objectBill = V(0.188, -0.035, 0)
            case .chick: objectBill = V(0.178, 0.014, 0)
            case .penguin: objectBill = V(0.239, 0.030, 0)
            case .parrot: objectBill = V(0.185, -0.025, 0)
            case .mallard:
                let a = MallardCast.Manner(m), hinge = MallardCast.Plan.atlas
                let tip = MallardCast.Plan.nib - hinge
                objectBill = V(hinge.x, hinge.y, 0) + ry(a.yaw) * rz(a.nod) * rx(a.roll) * V(tip.x, tip.y + 0.001, 0)
            default: break
            }
        }
        let normalYaw = -d.yaw * (actor == .owl ? 2.5 : 1)
        let headYaw = liveToy ? mixf(normalYaw, atan2(objectBill.z, objectBill.x), d.touch) : normalYaw
        let aimingBill = ry(headYaw) * objectBill
        var peck: Float = 0, shift: Float = 0
        if d.touch > 0.001 {
            let back = (s.shoulder - s.hip) * s.ratio
            let neck = (s.head - s.shoulder) * s.ratio
            let beak = liveToy ? UV(aimingBill.x, aimingBill.y) : bill
            func tip(_ amount: Float) -> UV {
                let a = rest - 0.76 * amount
                return stand - UV(0, 0.045 * amount) + turned(back, a)
                    + turned(neck, a + d.gaze * 0.185 - 0.796 * amount)
                    + turned(beak, nod + 0.18 * a - 0.911 * amount)
            }
            // Find the pitch that places this species' bill on the top
            // of the object. Stop short when outside its reach.
            let tipOffset: Float = liveToy ? 0 : actor == .owl ? 0.045 : actor == .parrot ? -0.023 : -0.009
            let y = max(0, d.aim.y) + tipOffset
            var lower: Float = 0, upper: Float = 1.255
            for _ in 0..<11 {
                let a = (lower + upper) * 0.5
                if tip(a).y > y { lower = a } else { upper = a }
            }
            peck = d.touch * lower
            shift = d.touch * min(0.047, max(-0.105, d.aim.x - tip(lower).x))
        }
        let theta = rest - 0.76 * peck
        let pivot = stand + UV(shift, -0.045 * peck)
        let shoulder = pivot + turned((s.shoulder - s.hip) * s.ratio, theta)
        // A walking fowl holds its head still over the ground while the
        // body catches up, then thrusts it forward for the next step.
        let pace = 2 * d.cycles - floor(2 * d.cycles)
        let held: Float = 0.66
        let carry = pace < held ? 0.5 - pace / held : ease((pace - held) / (1 - held)) - 0.5
        let bobs = actor == .penguin || actor == .owl ? Float(0) : 1
        let thrust = mixf(0.029 * cos(d.phase), 0.052 * carry, bobs) * walk
        let head =
            shoulder + turned((s.head - s.shoulder) * s.ratio, theta + d.gaze * 0.185 - 0.796 * peck)
            + UV(thrust, 0)
        sk.set(.trunk, pivot, 0, theta, turn: 0.36 * side, tilt: side)
        sk.length(.neck, shoulder, head, 0, simd_length((s.head - s.shoulder) * s.ratio))
        sk.set(.head, head, 0, nod + 0.18 * theta - 0.911 * peck, turn: headYaw)
        for near in [false, true] {
            let sign: Float = near ? 1 : -1
            let gain: Float = near ? 1 : 0.788
            let expose = sat(flying + d.grip + 0.095 * walk + 0.17 * abs(d.wobble))
            let tilt = sign * (0.709 - 0.452 * cos(d.flutter) * flying)
            let wingAngle = 1.3 - expose * (0.795 + 0.768 * cos(d.flutter)) - (actor == .parrot ? 0.14 * flying : 0)
            // A penguin's flipper is visible at rest and folds against the
            // ribs; its rigid swimming surface does not retract to a point.
            let scale = actor == .penguin ? 0.82 + 0.18 * expose : 0.06 + 0.94 * expose
            let basis = rz(wingAngle) * rx(tilt) * ry(sign * 0.247)
            sk.set(
                near ? .wingL : .wingR, point3(shoulder, sign * (0.065 + 0.06 * expose)), rot: basis,
                scale: V(repeating: scale), gain: gain)
            let step = Footfall(
                d.cycles + (near ? 0 : 0.5), duty: 0.48, span: s.span * (0.69 + 0.31 * d.run), rise: 0.068)
            var toe = UV(-0.015 + 0.036 * sign + walk * step.offset, 0.018 + walk * step.height)
            toe = mix2(toe, pivot + UV(-0.114 - d.stretch * 0.04 + 0.021 * sign, -0.083), flying)
            toe = mix2(toe, d.hand + UV(sign * 0.022, 0.018), d.grip * ease((0.4 - d.hand.y) * 4))
            let length = s.height * (s.leg.y - s.hip.y)
            let footAngle = step.toe * walk * 0.51 - 1.91 * flying
            // Keep the stride within the overlap built into the two leg
            // segments. Long photographic feet otherwise outran the
            // capped shaft scaling, leaving a gap at the hock or ankle.
            let grounded = (1 - ease(d.air / 0.16)) * (1 - ease(flying / 0.16)) * (1 - ease(d.grip / 0.16))
            let front: Float = actor == .parrot ? 0.091 : actor == .chick ? 0.105 : actor == .owl ? 0.104 : 0.116
            let back: Float = actor == .parrot ? 0.091 : actor == .chick ? 0.052 : actor == .owl ? 0.073 : 0.032
            let sole: Float = actor == .parrot ? 0.024 : actor == .mallard ? 0.020 : 0.019
            // Rock over the entire toe or heel. Keep this through the
            // first part of takeoff, while the toes curl and the flight
            // pitch develops faster than the body gains ground clearance.
            let clearance = sole * abs(cos(footAngle)) + front * max(0, -sin(footAngle))
                + back * max(0, sin(footAngle)) + 0.001
            let contact = (1 - ease(d.air / 0.75)) * (1 - ease(d.grip / 0.16))
            toe.y = mixf(toe.y, max(toe.y, clearance), contact)
            if grounded > 0.001 {
                let reach = length * 1.21 * 1.15
                let vertical = toe.y - pivot.y
                let horizontal = sqrt(max(0.0001, reach * reach - vertical * vertical))
                toe.x = mixf(toe.x, min(pivot.x + horizontal, max(pivot.x - horizontal, toe.x)), grounded)
            }
            let knee = Skeleton.hinge(pivot, toe, length * 0.65, length * 0.56, -1)
            let z = sign * 0.044
            sk.length(near ? .thighL : .thighR, pivot, knee, z, length * 0.65, gain: gain)
            sk.length(near ? .calfL : .calfR, knee, toe, z, length * 0.56, gain: gain)
            sk.set(near ? .footL : .footR, toe, z, footAngle, gain: gain)
        }
        return sk
    }
}
