import Foundation
import CoreGraphics
import simd
import LoopCore

struct Biped: Rigging {
    /// Landmarks on the standing reference, fractions from top left. The
    /// head, chest, shoulder pad, upper/lower limbs and shoe each have
    /// independent local frames. Armor changes widths as well as depth.
    struct Study {
        var head = xy(0.467, 0.144), hat: Float = 0.171
        var shoulder = xy(0.334, 0.213), elbow = xy(0.28, 0.364), wrist = xy(0.462, 0.505), palm = xy(0.514, 0.548)
        var hip = xy(0.282, 0.467), knee = xy(0.306, 0.693), heel = xy(0.238, 0.918)
        var floor: Float = 0.933
        var foot: Skin.Slice = (0.084, 0.782, 0.218)
        var chest: [Skin.Slice] = []
        var large: Float = 1.0, shoulderSpan: Float = 0.108
        var front = Skin.Face(1, 0.51, 0.083, 0.43, 0.17)
        var pace: Float = 2.83, span: Float = 1.17
        var thigh: Float = 0.064, ankle: Float = 0.028
        /// The football player's chest leans ahead of its shoulders, by
        /// the first in play and the second less at rest.
        var chestLean: (Float, Float) = (0.183, 0.144)
        /// Upper arm and forearm, thigh and shin, where a whole model
        /// brings its own (SoccerModel); otherwise from the landmarks.
        var arm: UV?, leg: UV?
        /// The arms drawn out to these while a hand holds on, touches or
        /// climbs, and through the turns in `reachActs`: what the moves
        /// were measured with, where a whole model's own arms are shorter
        /// (CastFigure).
        var gripArm: UV?
        var reachActs: Set<String> = []
        /// With `gripArm`, the arms drawn out through every turn too, and
        /// while the ball is handled: gathered, caught, thrown or passed
        /// (FootballCast, whose every move was measured with those arms).
        var reachHandling = false
    }
    let actor: DesktopActor
    let age: Stage
    private var s: Study
    // Convex lower edge of the finished shoes in the ankle plane. The
    // contact can move all the way from heel to toe during a single step.
    private var outsole: [UV] = []
    /// The same edge, as the athletes' planted boots roll on it.
    private var sole = Sole([])

    func fitted(to mesh: Skin) -> Biped {
        var result = self
        var points = Set<UV>()
        let left = Float(Bone.footL.rawValue), right = Float(Bone.footR.rawValue)
        // Use referenced triangles only. Armour may have replaced the
        // original shoes while building the mesh.
        for index in mesh.indices {
            let p = mesh.vertices[Int(index)].point
            if p.w == left || p.w == right { points.insert(UV(p.x, p.y)) }
        }
        // Boots of a model bound whole (SkinBinding.swift).
        for p in mesh.boundPoints(on: .footL) + mesh.boundPoints(on: .footR) { points.insert(UV(p.x, p.y)) }
        var edge = [UV]()
        for p in points.sorted(by: { $0.x == $1.x ? $0.y < $1.y : $0.x < $1.x }) {
            while edge.count > 1 {
                let last = edge[edge.count - 1]
                let a = last - edge[edge.count - 2], b = p - last
                if a.x * b.y > b.x * a.y { break }
                edge.removeLast()
            }
            edge.append(p)
        }
        result.outsole = edge
        result.sole = Sole(edge)
        return result
    }

    private func floorHeight(_ pitch: Float) -> Float {
        let down = UV(-sin(pitch), -cos(pitch))
        return outsole.reduce(0) { max($0, simd_dot(down, $1)) }
    }

    private var isPlayer: Bool { actor == .football }
    /// The two whose walk, jog and run are captured ones (AthleteGait).
    private var athlete: Bool { actor == .football || actor == .soccer }
    private var dress: Bool { actor == .original && (age == .senior || age == .child) }
    private var hem: Float { age == .child ? 0.687 : age == .senior ? 0.892 : 0.568 }
    private var young: Bool { age == .toddler || age == .child }
    /// `kit` matters to the football player only: a uniform worn on the
    /// whole model (FootballModel) brings that model's proportions.
    init(_ actor: DesktopActor, kit: SportsKit = SportsKit()) {
        self.actor = actor; self.age = .adult
        var p = Study()
        switch actor {
        case .football:
            p.chest = [
                (0.113, 0.597, 0.763), (0.166, 0.558, 0.839), (0.254, 0.545, 0.806), (0.306, 0.501, 0.778),
                (0.38, 0.485, 0.749), (0.454, 0.489, 0.696),
            ]
        case .astronaut:
            p.head = xy(0.538, 0.152); p.hat = 0.176; p.shoulder = xy(0.471, 0.223); p.elbow = xy(0.55, 0.366)
            p.wrist = xy(0.651, 0.482); p.palm = xy(0.685, 0.522); p.hip = xy(0.548, 0.479); p.knee = xy(0.573, 0.696)
            p.heel = xy(0.481, 0.923); p.foot = (0.243, 0.965, 0.463)
            p.chest = [
                (0.123, 0.282, 0.764), (0.172, 0.015, 0.916), (0.38, 0.012, 0.971), (0.402, 0.213, 0.952),
                (0.498, 0.302, 0.89),
            ]
            p.pace = 1.68; p.span = 0.87; p.large = 1.29; p.thigh = 0.069; p.ankle = 0.046
        case .robot:
            p.head = xy(0.526, 0.146); p.shoulder = xy(0.351, 0.226); p.elbow = xy(0.206, 0.367)
            p.wrist = xy(0.604, 0.481); p.palm = xy(0.67, 0.524); p.hip = xy(0.446, 0.464); p.knee = xy(0.438, 0.687)
            p.heel = xy(0.265, 0.903); p.foot = (0.039, 0.99, 0.264)
            p.chest = [
                (0.113, 0.243, 0.621), (0.174, 0.034, 0.776), (0.278, 0.014, 0.916), (0.411, 0.159, 0.756),
                (0.489, 0.192, 0.756),
            ]
            p.pace = 1.84; p.span = 0.91; p.large = 0.89; p.thigh = 0.053
        case .knight:
            p.head = xy(0.449, 0.161); p.hat = 0.183; p.shoulder = xy(0.335, 0.227); p.elbow = xy(0.437, 0.348)
            p.wrist = xy(0.619, 0.47); p.palm = xy(0.692, 0.513); p.hip = xy(0.405, 0.481); p.knee = xy(0.443, 0.692)
            p.heel = xy(0.32, 0.914); p.foot = (0.163, 0.898, 0.304)
            p.chest = [
                (0.118, 0.206, 0.694), (0.163, 0.034, 0.777), (0.273, 0.043, 0.917), (0.392, 0.118, 0.756),
                (0.531, 0.083, 0.816),
            ]
            p.pace = 1.84; p.span = 0.91; p.large = 1.15; p.thigh = 0.061; p.ankle = 0.037
        case .ninja:
            p.head = xy(0.529, 0.164); p.hat = 0.188; p.shoulder = xy(0.424, 0.239); p.elbow = xy(0.372, 0.377)
            p.wrist = xy(0.463, 0.475); p.palm = xy(0.514, 0.529); p.hip = xy(0.513, 0.49); p.knee = xy(0.478, 0.707)
            p.heel = xy(0.316, 0.921); p.foot = (0.116, 0.947, 0.302)
            p.chest = [
                (0.135, 0.147, 0.701), (0.213, 0.023, 0.864), (0.335, 0.05, 0.966), (0.402, 0.182, 0.875),
                (0.554, 0.118, 0.923),
            ]
            p.pace = 2.95; p.span = 1.15; p.large = 1.09; p.thigh = 0.071; p.ankle = 0.038
        default:
            p.head = xy(0.611, 0.156); p.hat = 0.189; p.shoulder = xy(0.483, 0.24); p.elbow = xy(0.483, 0.368)
            p.wrist = xy(0.665, 0.472); p.palm = xy(0.711, 0.514); p.hip = xy(0.526, 0.498); p.knee = xy(0.525, 0.728)
            p.heel = xy(0.418, 0.914); p.foot = (0.197, 0.854, 0.398)
            p.chest = [
                (0.127, 0.408, 0.731), (0.204, 0.012, 0.913), (0.409, 0.007, 0.927), (0.449, 0.255, 0.907),
                (0.539, 0.222, 0.846),
            ]
            p.pace = 1.84; p.span = 0.91; p.large = 1.22; p.thigh = 0.071; p.ankle = 0.051
        }
        Cast.member(actor, stage: .adult, look: .first, kit: kit).tune(&p)
        s = p
    }

    init(age: Stage, look: Look, side: CGImage) {
        actor = .original; self.age = age
        let little = age == .toddler, girl = age == .child, older = age == .senior
        var p = Study()
        let cx: Float = little ? 0.523 : girl ? 0.478 : older ? 0.524 : 0.567
        p.head = xy(cx, little ? 0.192 : 0.155); p.hat = little ? 0.209 : 0.164
        p.front = Skin.Face(1, 0.50, p.hat * 0.5 + 0.002, little ? 0.96 : 0.69, p.hat - 0.003, fitted: true)
        p.hip = xy(cx + 0.012, little ? 0.539 : 0.491)
        p.shoulder = xy(cx + 0.033, little ? 0.282 : 0.231)
        // Use the hand between the sleeve and the trouser seam on each
        // growth-stage study. The adult seam is behind the wrist.
        p.palm =
            switch age {
            case .baby, .toddler: xy(0.827, 0.548)
            case .child: xy(0.622, 0.573)
            case .teen: xy(0.823, 0.586)
            case .adult: xy(0.676, 0.582)
            case .midlife: xy(0.669, 0.591)
            case .senior: xy(0.754, 0.581)
            }
        p.elbow = mix2(p.shoulder, p.palm, 0.46) - xy(0.044, 0.008)
        p.wrist = p.palm - xy(0.022, 0.053)
        p.knee = xy(cx + 0.126, little ? 0.743 : 0.692)
        p.heel = xy(cx + 0.076, 0.912)
        p.foot = (cx - 0.068, 0.985, cx + 0.08)
        p.floor = 0.931
        p.chest = [
            (p.head.y + 0.011, cx - 0.085, cx + 0.096),
            (p.shoulder.y - 0.029, cx - 0.27, cx + 0.242), (p.shoulder.y, 0.193, 0.884),
            (p.hip.y - 0.085, 0.254, 0.886), (p.hip.y + 0.037, 0.142, 0.969),
        ]
        p.ankle = little ? 0.048 : 0.035
        p.thigh = little ? 0.066 : 0.055
        p.large = little ? 1.02 : 0.869; p.shoulderSpan = age == .child ? 0.101 : little ? 0.099 : 0.108
        p.pace = older || little ? 1.52 : 2.18; p.span = older || little ? 0.84 : 1.02
        Cast.member(.original, stage: age, look: look).tune(&p)
        s = p
    }
    private var leg: UV { s.leg ?? UV(s.knee.y - s.hip.y + 0.006, s.heel.y - s.knee.y + 0.007) }
    private var arm: UV { s.arm ?? (young ? UV(0.148, 0.149) : Self.adultArm) }
    /// Upper arm and forearm of a grown figure built from the landmarks.
    static let adultArm = UV(0.166, 0.161)
    private var toe: Float { 1 - s.heel.y }
    func build(_ mesh: inout Skin) {
        if actor == .original {
            PortraitRig(age: age, study: s, arm: arm, leg: leg).build(&mesh)
            return
        }
        let ratio = mesh[0].ratio
        let left: Float = 0.005
        let head: [Skin.Slice] = [(0.003, left, 1), (s.hat * 0.74, left, 1), (s.hat, s.head.x - 0.20, 0.962)]
        mesh.loft(
            .head, 0, s.head, 1, head, depth: 0.965, maxDepth: 0.081, face: s.front, rows: 64, sides: 40)
        let neckScale = s.large
        mesh.shaft(.neck, 0, s.head, s.shoulder, 0.119, 0.046 * neckScale, 0.058 * neckScale, radius: 0.045)
        if isPlayer {
            mesh.loft(
                .trunk, 2, xy(0.579, 0.447), 1.03, s.chest, depth: 1.297, maxDepth: 0.126,
                face: Skin.Face(1, 0.524, 0.286, 0.558, 0.338), rows: 64, sides: 40)
            mesh.ovoid(.ball, 3, xy(0.525, 0.288), xy(0.037, 0.026), V(0.081, 0.052, 0.052), angle: 0.23, light: 1.21)
            for i in -3...3 {
                let x = Float(i) * 0.008
                mesh.ovoid(
                    .ball, 0, xy(0.326, 0.54), xy(0.02, 0.01), V(0.0017, 0.009, 0.002),
                    offset: V(x, 0.009 + x * 0.23, 0.051 - 3.45 * x * x), angle: 0.23)
            }
        } else {
            mesh.loft(
                .trunk, 0, s.hip, 1, s.chest, depth: 0.975, maxDepth: s.shoulderSpan * 1.08, rows: 72, sides: 32)
        }
        mesh.ovoid(
            .pelvis, isPlayer ? 2 : 0, isPlayer ? xy(0.61, 0.465) : s.hip,
            isPlayer ? xy(0.103, 0.046) : xy(min(0.245, 0.056 / ratio), 0.061),
            V(0.071 * s.large, 0.069, 0.087 * s.large))
        if actor == .knight || actor == .ninja {
            mesh.loft(
                .gear, 0, s.hip, 1, [(s.hip.y - 0.096, 0.196, 0.901), (hem, 0.009, 0.997)],
                depth: 0.879, rows: 44)
        }
        for near in [false, true] {
            let upper: Bone = near ? .armL : .armR, fore: Bone = near ? .elbowL : .elbowR,
                hand: Bone = near ? .handL : .handR
            let armSize = s.large
            mesh.shaft(
                upper, 0, s.shoulder, s.elbow, arm.x, 0.046 * armSize, 0.034 * armSize,
                mid: 0.041 * armSize, radius: 0.036 * armSize, depth: 1.02, cap: 0.91)
            if isPlayer {
                mesh.ovoid(
                    near ? .wristL : .wristR, 0, xy(0.303, 0.196), xy(0.209, 0.042),
                    V(0.065, 0.051, 0.062), offset: V(0, 0.007, 0))
            }
            mesh.shaft(
                fore, 0, s.elbow, s.wrist, arm.y, 0.035 * armSize, 0.022 * armSize, mid: 0.031 * armSize,
                radius: 0.032 * armSize)
            let patch = xy(0.024 * armSize / ratio, 0.044)
            mesh.ovoid(
                hand, 0, s.palm, patch, V(0.027 * armSize, 0.047 * armSize, 0.022 * armSize),
                offset: V(0, -0.023, 0))
            let thigh: Bone = near ? .thighL : .thighR, shin: Bone = near ? .calfL : .calfR,
                shoe: Bone = near ? .footL : .footR
            let middle: Float = actor == .football ? 0.044 : 0.046 * s.large
            mesh.shaft(
                thigh, isPlayer ? 2 : 0, isPlayer ? xy(0.607, 0.481) : s.hip, isPlayer ? xy(0.928, 0.513) : s.knee,
                leg.x, s.thigh, middle, mid: s.thigh * 0.894, radius: 0.055 * s.large, depth: 0.925)
            mesh.shaft(
                shin, 0, s.knee, s.heel, leg.y, middle, s.ankle, mid: (middle + s.ankle) * 0.56, radius: 0.039 * s.large
            )
            let profile: [Skin.Slice] = [
                (s.heel.y - 0.019, s.foot.0, s.foot.2 + 0.181), (s.floor, s.foot.0, s.foot.2 + 0.251),
                (0.964, s.foot.0, s.foot.1), (0.999, s.foot.0, s.foot.1),
            ]
            mesh.loft(
                shoe, 0, xy(s.foot.2, s.heel.y), 1, profile, depth: 1, maxDepth: 0.04 * s.large, rows: 28, sides: 22)
        }
    }

    func pose(_ m: LiveMotion, view: SurfaceView) -> Skeleton {
        var sk = Skeleton(m, view: view)
        let d = Drive(m, run: s.pace)
        let moving = d.pace * (1 - d.air) * (1 - d.grip)
        let power = mixf(0.68, 1, d.run)
        let stride = s.span * (0.69 + 0.31 * d.run)
        let duty = mixf(0.598, 0.309, d.run)
        // Below a jog the body vaults over a nearly straight leg, highest
        // in the middle of each step, and one foot is always down.
        // The change of gait comes at about the same speed for a sprinter
        // and for a figure in armour, not at the same share of their best.
        let stroll = 1 - ease((d.run * s.pace - 0.95) / 0.5)
        let walkDuty: Float = 0.63
        let reach = d.grip * ease((d.hand.y - 0.172) / 0.151)
        let mantle = d.grip * ease((0.755 - d.hand.y) / 0.468)
        let handLoad = mantle * ease(d.hand.y / 0.357)
        let wind = d.load
        let strideLift = (0.035 + 0.028 * d.run) * (0.5 + 0.5 * cos(d.phase * 2.0 + 0.84))
        let vault = 0.036 * (0.5 + 0.5 * cos(2 * d.phase - 2 * Float.pi * walkDuty))
        // The football and soccer players walk, jog and run as people were
        // measured to: hips, trunk, feet and hands all from one gait.
        // Where the motor saw each boot go down, so that it stays there.
        func contact(_ p: AthleteStride.Plant?, _ offset: CGFloat) -> AthleteGait.Contact? {
            guard let p else { return nil }
            let rise = p.from.map { min(0.06, 0.45 * abs(Float($0 - p.spot))) * sin(.pi * sat(Float(p.step))) } ?? 0
            return AthleteGait.Contact(
                since: Float(m.stride + offset - p.down), place: Float(p.place(travel: m.travel)),
                rose: p.rose.map { Float($0 - p.down) }, rise: rise, backward: p.backward, hold: Float(p.hold))
        }
        let gait = athlete
            ? AthleteGait(actor, speed: Float(m.speed), leg: leg.x + leg.y).frame(
                cycles: d.cycles, sole: sole, arm: arm, contacts: [contact(m.nearPlant, 0), contact(m.farPlant, 0.5)],
                moving: moving, standing: [0.068 * d.stance, -0.068 * d.stance], pitched: moving * (1 - wind))
            : nil
        let step = gait.map { $0.hip - (1 - s.hip.y - 0.015) } ?? mixf(strideLift - 0.067, vault - 0.054, stroll)
        let dip = moving * step - wind * 0.143 - 0.089 * handLoad - reach * 0.038
        // The hips, rather than the soles, end up on the support. Keep
        // the foot pivot in world space so the ledge itself never moves.
        let seat = d.sit
        let transfer = seat * (1 - seat) * 4
        let low = d.touch * ease((0.55 - d.aim.y) / 0.49)
        // Rest on one of the legs. All contacts still use the same
        // sole and heel targets. Yield to the authored poses as their
        // influence rises, including the first step out of a pause.
        let idle = (1 - moving) * (1 - d.air) * (1 - d.grip) * (1 - d.sit)
        let shift = idle * sin(0.47 * d.t + 0.8 * sin(0.21 * d.t))
        let handle = Float(max(abs(m.ballGesture), m.catching, m.pass?.presence ?? 0))
        let free = 1 - max(Take(m)?.w ?? 0, sat(handle), sat(wind), sat(Float(m.touch)))
        let resting = ease(idle) * free
        let bias: Float = (0.52 + 0.43 * shift) * d.stance
        let lift: Float = (young ? 0.005 : 0.009) * resting
        let standing = 1 - s.hip.y - 0.015 + dip + 0.028 * d.air + lift
        let pelvisHeight = mixf(standing, 0.074 * s.large, seat) - low * (standing - 0.197)
        let transferWeight = UV(0.014 * bias * resting, lift - 0.0025 * resting * d.breath)
        let root = UV(
            -0.036 * wind - 0.077 * reach + 0.059 * handLoad - seat * 0.039 - low * 0.079 + transferWeight.x
                + moving * (gait?.hipX ?? 0),
            pelvisHeight + (0.004 - 0.0025 * resting) * d.breath)
        let sway = (0.13 * power * cos(d.phase - 0.27) * moving + 0.123 * d.wobble) + 0.035 * shift
        // The athletes' shoulders and pelvis turn as captured, each its own
        // way; the head does not roll with them.
        let swaying = gait == nil ? sway : 0.123 * d.wobble + 0.035 * shift
        let chestYaw = moving * (gait?.chestYaw ?? 0), pelvisYaw = moving * (gait?.pelvisYaw ?? 0)
        let pelvisList = moving * (gait?.list ?? 0)
        let chestTurn = swaying + chestYaw, pelvisTurn = pelvisYaw - swaying
        let settle = 0.093 * seat + 0.273 * transfer + 0.114 * d.touch + 0.92 * low
        let rocking = -moving * (gait?.trunk ?? 0)
        let bend =
            -0.303 * d.lean - 0.371 * wind - 0.189 * reach - 0.583 * handLoad + 0.021 * d.breath - settle + rocking
        let shoulders = root + turned(UV(0.002, s.hip.y - s.shoulder.y), bend)
        let settleHead: Float = actor == .soccer || actor == .silk || actor == .jet ? 0.009 : 0
        let pivot = shoulders + turned(UV(0.022 - settleHead * resting, s.shoulder.y - s.head.y), bend * 0.88)
        let neck = pivot + turned(actor == .original ? UV(-0.015, -0.001) : UV(0.008, -0.017), bend)
        let pitch = (bend - rocking) * 0.46 + d.gaze * 0.222 - d.tired * 0.054 + d.wobble * 0.071
        sk.set(.head, pivot, 0, pitch, turn: -d.yaw, tilt: swaying * 0.33)
        sk.length(.neck, neck, shoulders + UV(0, -0.031), 0, 0.119)
        sk.set(
            .trunk, root, 0, bend + (isPlayer ? s.chestLean.0 - s.chestLean.1 * resting : 0), turn: chestTurn,
            tilt: 0.023 * d.wobble,
            span: 1 + 0.011 * d.breath)
        sk.set(.pelvis, root, 0, 0.31 * bend, turn: pelvisTurn, tilt: -swaying * 0.26 - pelvisList)
        sk.set(.gear, root, 0, -0.127 * moving * cos(d.phase) - 0.106 * wind, turn: -0.5 * sway, tilt: 0.095 * d.run)
        // The free ball finishes its flight at a fixed chest target.
        // Shift the weight underneath it without raising the catch.
        let tucked = shoulders + turned(UV(0.128 + 0.009 * d.breath, -0.105), bend) - transferWeight
        if isPlayer { sk.set(.ball, tucked, -0.071, bend + 0.048 * d.dtail, turn: chestTurn) }
        var knees = UV.zero, heels = UV.zero
        // How far the arms are drawn out to the reach the moves were made with.
        var drawnOut: Float = 0
        if s.gripArm != nil {
            let acting = Take(m).map { s.reachHandling || s.reachActs.contains($0.name) ? $0.w : 0 } ?? 0
            drawnOut = max(d.grip, sat(Float(m.poleGrip)), sat(Float(m.touch)), acting)
            if s.reachHandling {
                // As the hands close round a ball coming back, and until
                // it is tucked away (FootballCast.gather).
                let gathering = m.gather.map { g -> Float in
                    let t = Float(g.phase)
                    return (g.caught ? 1 : ease(t / 0.43)) * (1 - ease((t - 0.64) / 0.36))
                } ?? 0
                let handling = max(abs(m.ballGesture), m.catching, m.pass?.presence ?? 0)
                drawnOut = max(drawnOut, sat(Float(handling)), gathering)
            }
        }
        for near in [false, true] {
            let sign: Float = near ? 1 : -1
            let gain: Float = near ? 1 : 0.859
            let phase = d.cycles + (near ? 0 : 0.5)
            let running = Footfall(phase, duty: duty, span: stride, rise: 0.078 + 0.184 * d.run)
            let walking = Footfall(phase, duty: walkDuty, span: stride, rise: 0.052)
            let f = Footfall(from: running, to: walking, amount: stroll)
            let roll = FootRoll(
                from: FootRoll(phase, duty: duty), to: FootRoll(phase, duty: walkDuty), amount: stroll)
            let grounded = moving * (1 - wind)
            let side = 0.052 * sign * s.large
            let foot = gait?.feet[near ? 0 : 1]
            var hip = root + UV(-0.042 * swaying * sign, 0.014 * swaying * sign)
            if gait != nil { hip += UV(side * sin(pelvisYaw), side * sin(pelvisList)) }
            let length = leg
            let stance = 0.068 * sign * d.stance
            var heel = UV(mixf(stance, f.offset, moving), toe + f.height * moving * (1 - 0.56 * wind))
            if let foot {
                // A captured step: the boot rolls on its own sole while it
                // is down, so the ankle needs nothing added to clear it. One
                // the motor keeps in place stays there, standing or not.
                // Turning round, it steps round: each foot in turn, one
                // step to every quarter turn.
                let round = Float(m.turning) * max(0, sign * sin(Float(m.turned) * 2)) * (1 - d.air)
                heel = UV(
                    foot.kept ? foot.ankle.x : mixf(stance, foot.ankle.x, moving),
                    toe + (foot.ankle.y - toe) * mixf(moving, 1, foot.lifted) * (1 - 0.56 * wind) + foot.rise
                        + 0.05 * round)
            } else {
                // The ankle rides up and forward over the ball of the foot
                // before the shoe leaves the ground.
                heel += UV(0.021, 0.047) * (roll.push * grounded)
            }
            let clock = phase * Float.pi * 2
            let forward = 0.5 + 0.5 * sign * d.lead
            let reachX = 0.57 + 0.43 * d.run
            let precision = 1 - d.stance
            let leading = UV(reachX * (0.129 + 0.097 * d.stretch), toe + 0.137 + 0.084 * d.stretch + 0.048 * precision)
            let trailing = UV(
                reachX * (-0.168 - 0.091 * d.stretch), toe + 0.126 - 0.051 * d.stretch + 0.052 * precision)
            heel = mix2(heel, mix2(trailing, leading, forward), d.air)
            // Lift one shoe over the rim before moving it forward. The
            // loaded knee always stays on the forward side of the shin.
            // The trailing shoe pushes on the face until the last transfer.
            let press = sin(clock)
            let rim = d.hand.y
            let over = ease(((near ? 0.325 : 0.187) - rim) / (near ? 0.125 : 0.117))
            let up = ease(((near ? 0.56 : 0.367) - rim) / (near ? 0.296 : 0.208))
            let xOnWall = min(0.146 + 0.038 * press, d.hand.x - 0.103)
            let across = mixf(d.hand.x + (near ? 0.097 : 0.061), stance, ease((0.174 - rim) / 0.149))
            let sole = mixf(toe + 0.093 + press * 0.079, toe + max(0, rim) + 0.041 * sin(up * .pi), up)
            let wallFoot = UV(mixf(xOnWall, across, over), min(hip.y - 0.111, sole))
            heel = mix2(heel, wallFoot, d.grip)
            let pendulum = 0.125 + sign * 0.253 * sin(d.t * 3.91 + sign * 0.275)
            let dangling = UV(length.x + sign * 0.014, 0.003) + turned(UV(0, -length.y), pendulum)
            heel = mix2(heel, hip + dangling, seat)
            heel.x -= low * 0.061
            let room = 0.108 + 0.048 * (1 - max(seat, d.grip, low))
            heel.y = min(heel.y, hip.y - room)
            var anklePitch = f.toe * moving * 0.69 - 0.36 * d.air + d.grip * (1 - over) * 0.37
            anklePitch += (0.3 * roll.strike - 0.52 * roll.push) * grounded
            if let foot {
                let pitched = mixf(moving, 1, foot.lifted) * (1 - wind)
                anklePitch = foot.pitch * pitched - 0.36 * d.air + d.grip * (1 - over) * 0.37
            }
            anklePitch -= (1 - forward) * 0.44 * d.air
            anklePitch += seat * (pendulum - 0.33)
            if m.poleGrip > 0 {
                // A climbing boot braces opposite the load-bearing hand.
                // While the hand stays on the line the toe keeps the same
                // world height. Both release to take the next step.
                let lock = ease(Float(m.poleGrip))
                let hold = near ? d.other : d.hand
                anklePitch = mixf(anklePitch, 0.26, lock)
                let front = max(0.07, floorHeight(anklePitch - .pi / 2))
                let brace = UV(hold.x - front + 0.014, 0.194 + hold.y - Float(m.poleReach))
                heel = mix2(heel, brace, lock)
            }
            // Let a seated figure dangle freely and a climber use the
            // wall. A grounded boot pivots on its tread, including the
            // longer metal toe of a sabaton and the studs of a cleat.
            let onFloor = (1 - seat) * (1 - d.air) * (1 - d.grip)
            heel.y += max(0, floorHeight(anklePitch) - heel.y) * onFloor
            // A deep reach folds the rear leg. Tuck that foot under the
            // hip before solving the knee so the shin stays above ground.
            let tuck = ease((low - 0.55) / 0.45)
            heel.x = mixf(heel.x, max(heel.x, hip.x + 0.014), tuck)
            let loaded = 0.5 + 0.5 * sign * bias
            let extensionWeight: Float = young ? 0.44 : actor == .ninja || isPlayer ? 0.56 : 0.68
            let relaxed = resting * (extensionWeight + 0.24 * (loaded - 0.5))
            // A walking knee is all but straight at heel strike and again
            // before the heel lifts; the usual give would bend it by 20°.
            let flexed = Skeleton.hinge(hip, heel, length.x, length.y, 1, give: athlete ? mixf(0.035, 0.004, moving) : 0.035)
            let straight = mix2(hip, heel, length.x / (length.x + length.y))
            let knee = mix2(flexed, straight, relaxed)
            knees += 0.5 * knee
            heels += 0.5 * heel
            sk.length(near ? .thighL : .thighR, hip, knee, side, length.x, gain: gain)
            sk.length(near ? .calfL : .calfR, knee, heel, side, length.y, gain: gain)
            sk.set(near ? .footL : .footR, heel, side, anklePitch, gain: gain)

            var shoulder = shoulders + UV(sign * swaying * 0.06, sign * 0.014 * swaying)
            if gait != nil { shoulder.x += sign * s.shoulderSpan * sin(chestYaw) }
            let swing = -cos(clock - 0.29)
            let az = sign * s.shoulderSpan
            let swingRest = 0.017 * sign * (0.78 + 0.22 * d.dtail)
            var hand = shoulder + UV(0.028 + 0.021 * d.breath, -0.311)
            hand += UV(-swingRest - 0.013 * d.breath, -0.006 + 0.002 * sign) * resting
            let armSwing = UV(0.047 + swing * 0.209, -0.187 + 0.097 * swing)
            // A walking arm hangs long and swings from the shoulder.
            let armWalk = UV(0.024 + swing * 0.142, -0.296 + 0.026 * swing * swing)
            hand = mix2(hand, shoulder + (gait?.hands[near ? 0 : 1] ?? mix2(armSwing, armWalk, stroll)), moving)
            let landing = ease((-d.reach - 0.38) * 0.59)
            let counterweight = mix2(UV(-0.219, -0.173), UV(0.186, -0.171), landing)
            hand = mix2(hand, shoulder + counterweight, wind)
            let jumpArm = mix2(
                UV(0.182 + 0.042 * d.run, 0.074 + 0.119 * d.stretch),
                UV(-0.099 - 0.054 * d.run, -0.226 + 0.044 * d.stretch), forward)
            hand = mix2(hand, shoulder + jumpArm, d.air)
            // Sweep the wrist in front of the ribs on takeoff. A straight
            // line between downswing and upswing would cross the shoulder.
            let arc: Float = 4 * d.air * (1 - d.air) * (1 - forward)
            hand += UV(0.163, -0.037) * (arc * (1 - 0.78 * landing))
            if isPlayer && !near {
                hand = tucked + turned(UV(0.049, 0.004), bend)
                // Without the ball the far arm swings as the near one does,
                // wherever the football cast lets it.
                if m.hasLooseBall, let gait { hand = mix2(hand, shoulder + gait.hands[1], moving) }
            } else {
                let grip = near ? d.hand : d.other
                let pinned = grip + UV(near ? -0.011 : -0.029, 0.021)
                hand = mix2(hand, pinned, reach)
                let rest = near ? root + UV(0.177, 0.092) : root + UV(-0.073, 0.024)
                hand = mix2(hand, rest, seat)
                if near {
                    let wrist = UV(max(shoulder.x + 0.047, d.aim.x - 0.035), max(0.043, d.aim.y))
                    hand = mix2(hand, wrist, d.touch)
                } else {
                    hand = mix2(hand, root + UV(-0.103, 0.108), low)
                }
            }
            // A hand beyond reach changes the shoulder line; arm segments
            // never disconnect when an observed edge moves during a catch.
            // Keep the elbow out of the singularity when the wrist passes the shoulder.
            let relief = ease((0.16 - abs(hand.y - shoulder.y)) / 0.13) * reach
            hand.x = mixf(hand.x, max(hand.x, shoulder.x + 0.109), relief)
            if m.poleGrip > 0 {
                // Sweep the wrist ahead of the shoulder on the way up.
                // A straight line from a backswing can fold the elbow
                // through the chest before the arm takes the load.
                let arc = Float(m.poleGrip)
                let room = max(0, (near ? d.hand : d.other).x - 0.024 - hand.x)
                hand.x += min(room, 0.124 * 4 * arc * (1 - arc))
            }
            let direction = hand - shoulder
            let arm = mix2(self.arm, s.gripArm ?? self.arm, drawnOut)
            let reachLimit = (arm.x + arm.y) * 1.072
            if simd_length(direction) > reachLimit { hand = shoulder + simd_normalize(direction) * reachLimit }
            let elbow = Skeleton.hinge(shoulder, hand, arm.x, arm.y, -1)
            let upper: Bone = near ? .armL : .armR, lower: Bone = near ? .elbowL : .elbowR
            if s.gripArm != nil {
                sk.length(upper, shoulder, elbow, az, arm.x, made: self.arm.x, gain: gain)
                sk.length(lower, elbow, hand, az, arm.y, made: self.arm.y, gain: gain)
            } else {
                sk.length(upper, shoulder, elbow, az, arm.x, gain: gain)
                sk.length(lower, elbow, hand, az, arm.y, gain: gain)
            }
            if isPlayer {
                sk.set(near ? .wristL : .wristR, shoulder, az, angleDown(elbow - shoulder) * 0.28, gain: gain)
            }
            let freeAngle = angleDown(hand - elbow)
            let handAngle =
                isPlayer && !near ? freeAngle : freeAngle + reach * atan2(sin(1.26 - freeAngle), cos(1.26 - freeAngle))
            let palm: Bone = near ? .handL : .handR
            sk.set(palm, hand, az, handAngle - 0.088 * resting, gain: gain)
            if let gait, moving > 0, !isPlayer || near || m.hasLooseBall {
                // Walking the hands pass a little outside the shoulders,
                // running a little inside them, as captured.
                let drop = moving * atan2(gait.handOut[near ? 0 : 1], max(0.08, shoulder.y - hand.y))
                sk.move([upper, lower, palm], turn: rx(-sign * drop), about: sk.origin(upper))
            }
            if resting > 0, !isPlayer || near {
                // The elbows clear the ribs. Rotate the whole chain about
                // the humeral head, without moving the socket or changing
                // either segment length.
                let spacing: Float = switch actor {
                case .soccer: 0.121
                case .silk, .original: 0.092
                case .robot: 0.045
                case .firefighter, .astronaut, .jet, .football: 0.117
                default: 0.081
                }
                let drop = (spacing + sign * 0.012 * d.dtail) * resting
                sk.move([upper, lower, palm], turn: rx(-sign * drop), about: sk.origin(upper))
            }
        }
        if dress {
            // A continuous tube, gathered over the thighs and falling
            // from the knees under gravity. The silhouette follows both
            // legs through a crouch and can fold over a window's lip.
            let weight = max(seat, low, d.air, wind, d.grip)
            let follow = 0.13 + weight * 0.87
            let tilt = angleDown(knees - root) * follow
            let below = angleDown(heels - knees) * follow * 0.57
            let lag = -0.137 * moving * cos(d.phase)
            let bendAt = leg.x * mixf(1, 0.77, low)
            let joint = root + turned(UV(0, -bendAt), tilt)
            for (index, band) in Bone.cloth.enumerated() {
                let t = Float(index) / Float(Bone.cloth.count - 1)
                let u = mixf(-0.096, hem - s.hip.y, t)
                let over = ease((u - bendAt + 0.081) / 0.155)
                let onLeg = tilt * ease((u + 0.06) / 0.137)
                let first = root + turned(UV(0, -u), onLeg)
                let next = joint + turned(UV(0, bendAt - u), below)
                let drop = mix2(first, next, over)
                let angle = mixf(onLeg, below, over) + lag * t
                let pivot = drop - turned(UV(0, -u), angle)
                let width = 1 - 0.28 * weight * ease((u + 0.03) / 0.11)
                sk.set(band, point3(pivot), rot: rz(angle) * ry(-0.5 * sway), scale: V(width, 1, 1))
            }
        }
        return sk
    }
}
