import LoopCore
import simd

/// The robot, to whoever watches: knees stiff and a little bent, he goes
/// from one square pose to the next in a snap that overshoots and settles
/// with a tick, and holds each. Arms up like goalposts, one forearm down
/// and the other up with the chest turned, both arms out level, the head
/// looking one way and the other, a stiff wave. Then he runs down, slumps
/// with his arms hanging, judders and comes back on, upright.
extension FootballCast {
    func robot(_ sk: inout Skeleton, _ take: Take, _ grips: inout Grips, _ m: LiveMotion) {
        let t = take.t
        let end = take.length - 0.4
        let w = take.w * take.rise(0.05, 0.38) * (1 - take.rise(end - 0.35, end))
        guard w > 0.001 else { return }
        let way: Float = take.seed < 0.5 ? 1 : -1

        // Which move this is, and how far it has gone.
        let keys = RobotMove.routine(way)
        var k = 0
        while k + 1 < keys.count, t >= keys[k + 1].at { k += 1 }
        let now = keys[k], was = keys[max(0, k - 1)].pose
        let since = t - now.at
        let f: Float
        switch now.kind {
        case .snap: f = robotSnap(since)
        case .wind(let seconds):
            // Running down: quick at first, slower and slower.
            let x = sat(since / seconds)
            f = 1 - (1 - x) * (1 - x) * (1 - x)
        }
        let pose = k == 0 ? now.pose : RobotPose.between(was, now.pose, f)
        // A judder before it comes back on.
        let judder = take.span(RobotMove.judder, RobotMove.reboot, soft: 0.03) * sin(2 * .pi * 23 * t)
        // The arms hang and swing a little once the power is off.
        let off = take.rise(RobotMove.down, RobotMove.down + 0.5) * (1 - take.rise(RobotMove.reboot - 0.02, RobotMove.reboot + 0.06))
        let sway = off * 0.25 * exp(-2.5 * max(0, t - RobotMove.down - 0.35)) * sin(7 * (t - RobotMove.down))

        var s = Stance()
        s.near = V(0, 0, 0.1) - (sk.origin(.footL) - V(0, sk.origin(.footL).y, 0))
        s.far = V(0, 0, -0.1) - (sk.origin(.footR) - V(0, sk.origin(.footR).y, 0))
        s.hips = V(0, -0.035 - pose.sag, 0)
        s.twist = pose.twist + 0.04 * judder
        s.tilt = pose.tilt
        s.lean = pose.lean
        s.splay = 0.15 + pose.sag
        stand(&sk, s, w)
        sk.swivel(.head, ry(pose.look * w) * rx((pose.cock + 0.05 * judder) * w) * rz(pose.nod * w))

        // The arms go with the chest.
        let chest = ry(pose.twist) * rx(pose.tilt) * rz(-pose.lean)
        for near in [true, false] {
            let shoulder = sk.origin(near ? .armL : .armR)
            var upper = chest * (near ? pose.nearUpper : pose.farUpper)
            var fore = chest * (near ? pose.nearFore : pose.farFore)
            let palm = chest * (near ? pose.nearPalm : pose.farPalm)
            let swing = rz(sway * (near ? 1 : 0.8))
            upper = swing * upper
            fore = swing * fore
            let elbow = shoulder + upper * 0.166
            let wrist = elbow + fore * 0.161
            let bend = simd_length(simd_cross(upper, fore)) > 0.05 ? upper : upper + V(-0.2, 0, 0)
            arm(&sk, near: near, wrist: wrist, elbow: bend, fingers: fore, palm: palm, w)
        }
        palmBall(&sk, w)
        let stiff = Grip(index: 0.06, middle: 0.04, rest: 0.08, thumb: 0.15)
        let tray = Grip(index: 0.22, middle: 0.22, rest: 0.28, thumb: 0.35)
        grips.near = Grip.loose.toward(stiff, w * (1 - off)).toward(.loose, w * off)
        grips.far = Grip.hold.toward(tray, w * (1 - off))
    }
}

/// A rise from 0 to 1 that overshoots by a tenth and settles: a stiff
/// spring, nearly there in a twelfth of a second.
private func robotSnap(_ since: Float) -> Float {
    guard since > 0 else { return 0 }
    let omega: Float = 45, zeta: Float = 0.6
    let damped = omega * (1 - zeta * zeta).squareRoot()
    return 1 - exp(-zeta * omega * since) * (cos(damped * since) + zeta * omega / damped * sin(damped * since))
}

/// Where each part of him is in one pose: each arm's upper arm and forearm
/// as directions and its palm, the chest and the head.
private struct RobotPose {
    var nearUpper: V, nearFore: V, nearPalm: V
    var farUpper: V, farFore: V, farPalm: V
    var twist: Float = 0, tilt: Float = 0, lean: Float = 0, sag: Float = 0
    var look: Float = 0, cock: Float = 0, nod: Float = 0

    /// Part of the way from one pose to another, past it for `f` over 1:
    /// each direction turned about the axis between them.
    static func between(_ a: RobotPose, _ b: RobotPose, _ f: Float) -> RobotPose {
        func turn(_ x: V, _ y: V) -> V {
            let u = simd_normalize(x), v = simd_normalize(y)
            let c = min(1, max(-1, simd_dot(u, v)))
            let angle = acos(c)
            guard angle > 1e-4 else { return v }
            var axis = simd_cross(u, v)
            // Straight round: through the front.
            if simd_length_squared(axis) < 1e-6 { axis = simd_cross(u, V(1, 0, 0)) }
            if simd_length_squared(axis) < 1e-6 { axis = simd_cross(u, V(0, 1, 0)) }
            return rot(simd_normalize(axis), angle * f) * u
        }
        var p = b
        p.nearUpper = turn(a.nearUpper, b.nearUpper); p.nearFore = turn(a.nearFore, b.nearFore)
        p.nearPalm = turn(a.nearPalm, b.nearPalm)
        p.farUpper = turn(a.farUpper, b.farUpper); p.farFore = turn(a.farFore, b.farFore)
        p.farPalm = turn(a.farPalm, b.farPalm)
        p.twist = mixf(a.twist, b.twist, f); p.tilt = mixf(a.tilt, b.tilt, f)
        p.lean = mixf(a.lean, b.lean, f); p.sag = mixf(a.sag, b.sag, f)
        p.look = mixf(a.look, b.look, f); p.cock = mixf(a.cock, b.cock, f); p.nod = mixf(a.nod, b.nod, f)
        return p
    }
}

/// The routine: each pose and when it is snapped to.
private struct RobotMove {
    enum Kind { case snap, wind(Float) }
    let at: Float
    let pose: RobotPose
    var kind = Kind.snap

    /// When the power goes, when it judders and when it is back.
    static let down: Float = 4.12, judder: Float = 4.92, reboot: Float = 5.08

    static func routine(_ way: Float) -> [RobotMove] {
        let ahead = V(1, 0, 0), up = V(0, 1, 0)
        func out(_ side: Float) -> V { V(0, 0, side) }
        // Forearms level in front, the near hand flat, the ball on the far palm.
        let ready = RobotPose(
            nearUpper: simd_normalize(V(0.06, -1, 0.1)), nearFore: ahead, nearPalm: V(0, -1, 0),
            farUpper: simd_normalize(V(0.06, -1, -0.1)), farFore: ahead, farPalm: up)
        // Upper arms out level, forearms up: goalposts.
        var nearPost = ready
        nearPost.nearUpper = out(1); nearPost.nearFore = up; nearPost.nearPalm = ahead
        nearPost.look = -0.55
        var bothPosts = nearPost
        bothPosts.farUpper = out(-1); bothPosts.farFore = up; bothPosts.farPalm = V(0, 0, 1)
        bothPosts.look = 0
        // One forearm down, the other up, the chest turned toward the low one.
        var nearDown = bothPosts
        nearDown.nearFore = V(0, -1, 0); nearDown.nearPalm = V(0, 0, -1)
        nearDown.twist = -0.32; nearDown.look = -0.4
        var farDown = bothPosts
        farDown.farFore = V(0, -1, 0); farDown.farPalm = V(1, 0, 0)
        farDown.twist = 0.32; farDown.look = 0.4
        // Both arms out level, palms down; the ball on the far palm.
        var level = ready
        level.nearUpper = out(1); level.nearFore = out(1); level.nearPalm = V(0, -1, 0)
        level.farUpper = out(-1); level.farFore = out(-1); level.farPalm = up
        var lookNear = level
        lookNear.look = -0.85
        var lookFar = level
        lookFar.look = 0.85
        var cocked = level
        cocked.cock = 0.3
        // A wave, the forearm ticking over from one side to the other.
        var wave = ready
        wave.nearUpper = out(1); wave.nearFore = up; wave.nearPalm = ahead
        wave.look = -0.3
        var waveIn = wave
        waveIn.nearFore = simd_normalize(V(0, 1, -0.55))
        var waveOut = wave
        waveOut.nearFore = simd_normalize(V(0, 1, 0.55))
        // Run down: bent over at the hips, head down, arms hanging.
        var slumped = ready
        slumped.nearUpper = simd_normalize(V(0.05, -1, 0.06)); slumped.nearFore = simd_normalize(V(0.12, -1, 0.02))
        slumped.nearPalm = V(0, 0, -1)
        slumped.farUpper = simd_normalize(V(0.05, -1, -0.06)); slumped.farFore = simd_normalize(V(0.12, -1, -0.02))
        slumped.farPalm = ahead
        slumped.lean = 0.42; slumped.sag = 0.07; slumped.tilt = 0.12 * way; slumped.nod = -0.5; slumped.cock = 0.15 * way
        // The order: even steps, mostly, of 0.4 s.
        var moves: [RobotMove] = [
            RobotMove(at: 0, pose: ready),
            RobotMove(at: 0.45, pose: nearPost),
            RobotMove(at: 0.85, pose: bothPosts),
            RobotMove(at: 1.25, pose: way > 0 ? nearDown : farDown),
            RobotMove(at: 1.65, pose: way > 0 ? farDown : nearDown),
            RobotMove(at: 2.05, pose: level),
            RobotMove(at: 2.42, pose: way > 0 ? lookNear : lookFar),
            RobotMove(at: 2.72, pose: way > 0 ? lookFar : lookNear),
            RobotMove(at: 3.02, pose: cocked),
            RobotMove(at: 3.3, pose: wave),
            RobotMove(at: 3.48, pose: waveIn),
            RobotMove(at: 3.64, pose: waveOut),
            RobotMove(at: 3.8, pose: waveIn),
            RobotMove(at: 3.96, pose: wave),
        ]
        moves.append(RobotMove(at: Self.down, pose: slumped, kind: .wind(0.7)))
        moves.append(RobotMove(at: Self.reboot, pose: ready))
        return moves
    }
}
