import LoopCore
import simd

/// How the rig carries the ball in the far hand, taken from the pose it
/// has before the dance moves anything: wherever the hand goes, the ball
/// goes with it, held just so, and it is back where the rig wants it as
/// the hand comes back.
private struct Carried {
    let offset: V, rot: Rotation
    init(_ sk: Skeleton) {
        let hand = sk.turn(.handR)
        offset = hand.transpose * (sk.origin(.ball) - sk.origin(.handR))
        rot = hand.transpose * sk.turn(.ball)
    }
    /// Where the ball is, and how it lies, for a far hand turned `hand` with its wrist at `wrist`.
    func ball(wrist: V, hand: Rotation) -> (at: V, rot: Rotation) { (wrist + hand * offset, hand * rot) }
    func hold(_ sk: inout Skeleton) {
        let now = ball(wrist: sk.origin(.handR), hand: sk.turn(.handR))
        sk.put(.ball, at: now.at, rot: now.rot)
    }
}

extension FootballCast {
    /// The Griddy, as Justin Jefferson does it in the end zone. He lets the
    /// ball drop at his feet; then a quick, bouncing skip on the balls of
    /// the feet, each foot in turn tapped out in front on its heel with the
    /// toe up, the arms swinging against the legs, shown at three quarters
    /// so the taps can be seen. Then he stops square and wide with both
    /// hands round his eyes like goggles, looks about through them, and
    /// bends to pick the ball up.
    func griddy(_ sk: inout Skeleton, _ take: Take, _ grips: inout Grips, _ m: LiveMotion) {
        let t = take.t, g = Flight.gravity
        let carried = Carried(sk)
        let end = take.length - 0.25
        let w = take.w * (1 - take.rise(end - 0.3, end))

        // When: the drop, eight taps, the goggles, the pick-up.
        let release: Float = 0.42
        let beat: Float = 0.3, first: Float = 0.78, taps = 8
        let stop = first + Float(taps) * beat
        let grab = end - 0.78
        let bend = grab - 0.5

        let skip = take.rise(first - 0.25, first + 0.05) * (1 - take.rise(stop - 0.05, stop + 0.22))
        let view = -0.55 * take.rise(first - 0.25, first + 0.15) * (1 - take.rise(stop - 0.1, stop + 0.25))
        let goggle = take.rise(stop - 0.02, stop + 0.3) * (1 - take.rise(bend - 0.35, bend))
        let wide = take.rise(stop - 0.1, stop + 0.2) * (1 - take.rise(bend - 0.3, bend + 0.1))
        let lowered = take.rise(0.08, release) * (1 - take.rise(release + 0.05, release + 0.4))
        let down = take.rise(bend, grab) * (1 - take.rise(grab + 0.05, end - 0.3))
        let reaching = take.rise(bend, grab - 0.05) * (1 - take.rise(grab + 0.02, end - 0.32))

        // Which beat, and how far through it. On even beats the near foot taps.
        let x = max(0, t - first) / beat
        let k = min(taps - 1, Int(x))
        let dancing = t >= first && Int(x) < taps
        let p = dancing ? x - floor(x) : 0
        let nearTaps = k % 2 == 0
        // Out on its heel by a little before the middle of the beat, back under him by its end.
        let out = dancing ? ease(p / 0.36) * (1 - ease((p - 0.66) / 0.34)) : 0
        let reach = out * skip
        // A skip at each change of foot, the knees giving as the heel lands.
        let hop = dancing ? Float(pow(Double(0.5 + 0.5 * cos(2 * .pi * p)), 3)) * skip : 0
        let dip = (0.5 - 0.5 * cos(2 * .pi * p)) * skip
        // The arms swing against the legs: the near arm back while the near foot is out.
        let swing = -sin(.pi * x) * skip

        var s = Stance()
        let weight: Float = nearTaps ? -1 : 1
        s.hips = V(-0.01 * skip + 0.07 * down, -0.035 * skip - 0.03 * dip - 0.04 * wide - 0.21 * down,
                   0.022 * weight * reach - 0.03 * down)
        s.lean = 0.14 * skip + 0.04 * dip - 0.04 * goggle + 0.12 * lowered + 1.05 * down
        s.twist = 0.16 * swing + 0.12 * down
        s.tilt = 0.05 * weight * reach
        s.splay = 0.3 * wide + 0.15 * skip + 0.3 * down
        // The tapping foot out in front, toe up, turning on its heel; the other on its ball.
        let toe: Float = 0.6 * reach
        let heelPoint = V(-0.04, -0.08, 0), tread = V(0.122, -0.081, 0)
        func tap(_ foot: Bone) -> V {
            let r0 = sk.turn(foot), r1 = r0 * rz(toe)
            return V(0.17 * reach, 0.055 * sin(.pi * out) * skip, 0) + (r0 - r1) * (heelPoint - tread)
        }
        let spring: Float = 0.3 * skip
        if nearTaps {
            s.near = tap(.footL)
            s.nearHeel = -toe
            s.farHeel = spring
        } else {
            s.far = tap(.footR)
            s.farHeel = -toe
            s.nearHeel = spring
        }
        s.near += V(-0.03 * down, 0, 0.065 * wide)
        s.far += V(0.04 * down, 0, -0.065 * wide - 0.03 * down)
        stand(&sk, s, w)

        // The head bounces with the skip; through the goggles it looks one way and the other.
        let looking = take.span(stop + 0.4, bend - 0.4, soft: 0.2)
        let scan = sin(2 * .pi * (t - stop - 0.4) / 1.2) * looking
        let bob = 0.5 - 0.5 * cos(2 * .pi * (t - stop) / 0.42)
        let nod = 0.08 * dip - 0.06 * skip + 0.06 * goggle * bob - 0.25 * lowered + 0.35 * down
        sk.swivel(.head, ry(0.2 * scan * w) * rz(nod * w))

        // Arms bent, swinging from the shoulders.
        func swingAt(_ shoulder: V, _ sw: Float, _ side: Float) -> V {
            let front = V(0.19, -0.1, -0.035 * side), middle = V(0.03, -0.235, 0.02 * side)
            let back = V(-0.13, -0.175, 0.04 * side)
            return shoulder + middle + (front - back) * (0.5 * sw) + ((front + back) * 0.5 - middle) * (sw * sw)
        }
        let sn = sk.origin(.armL), sf = sk.origin(.armR)
        arm(&sk, near: true, wrist: swingAt(sn, swing, 1), elbow: V(-0.6, -1, 0.35), w * skip)
        arm(&sk, near: false, wrist: swingAt(sf, -swing, -1), elbow: V(-0.6, -1, -0.35), w * skip)

        // The goggles: thumb and finger round each eye, in front of the facemask, the elbows out.
        let head = sk.turn(.head)
        for near in [true, false] {
            let side: Float = near ? 1 : -1
            let eye = sk.point(.head, V(0.175, -0.012, 0.042 * side))
            arm(&sk, near: near, wrist: eye, elbow: V(0.05, -0.25, side), fingers: head * V(-0.15, 1, 0.1 * side),
                palm: head * V(-1, 0, -0.15 * side), w * goggle)
        }

        // The ball: let go of low in front, a bounce, and still at his feet until he picks it up.
        let rest = V(0.27, 0.054, -0.25)
        let dropFingers = simd_normalize(V(0.5, -0.6, -0.2)), dropPalm = simd_normalize(V(0.2, -0.3, -0.9))
        let dropWrist = sf + V(0.2, -0.27, -0.03)
        let grabFingers = simd_normalize(V(0.3, -0.1, -1)), grabPalm = V(0, -1, 0)
        let grabHand = grasp(grabFingers, palm: grabPalm, near: false)
        let lying = carried.ball(wrist: .zero, hand: grabHand)
        let grabWrist = rest - lying.at
        // Where it leaves the hand, and the drop and the little bounce that bring it to rest.
        let let_ = carried.ball(wrist: dropWrist, hand: grasp(dropFingers, palm: dropPalm, near: false))
        let fall = Flight(from: let_.at, velocity: V(0, -0.4, 0), start: release)
        let hit = fall.down(to: rest.y)
        let hop1: Float = 0.16
        let landing = rest - V(0.03, 0, -0.05)
        var drop = Flight(from: let_.at, velocity: V(0, -0.4, 0), start: release)
        drop.velocity.x = (landing.x - let_.at.x) / (hit - release)
        drop.velocity.z = (landing.z - let_.at.z) / (hit - release)
        let bounce = Flight(from: landing, velocity: V((rest.x - landing.x) / hop1, 0.5 * g * hop1, (rest.z - landing.z) / hop1),
                            start: hit)
        let settled = hit + hop1

        arm(&sk, near: false, wrist: dropWrist, elbow: V(-0.4, -1, -0.5), fingers: dropFingers, palm: dropPalm, w * lowered)
        arm(&sk, near: false, wrist: grabWrist, elbow: V(-0.2, 0.3, -1), fingers: grabFingers, palm: grabPalm, w * reaching)
        // The near hand on the near knee as he bends.
        arm(&sk, near: true, wrist: sk.origin(.calfL) + V(-0.01, 0.08, 0.03), elbow: V(-0.5, 0.2, 1),
            fingers: V(0.35, -1, 0.1), palm: V(-0.7, -0.3, -0.6), w * down)

        if t < release || t >= grab {
            carried.hold(&sk)
            if t >= grab {
                // It turns into the hand as it is taken up.
                let settle = ease((t - grab) / 0.18)
                sk.put(.ball, at: sk.origin(.ball), rot: slerp(lying.rot, sk.turn(.ball), settle))
            }
        } else {
            let tumble = ease((t - release) / (settled + 0.1 - release))
            let at = t < hit ? drop.at(t) : t < settled ? bounce.at(t) : rest
            let wobble = t < settled ? 0 : 0.12 * exp(-7 * (t - settled)) * sin(20 * (t - settled))
            let rot = rz(wobble) * slerp(let_.rot, lying.rot, tumble)
            // It stays where it fell as he turns: given in the turned body's axes.
            let unturn = ry(-view * w)
            place(&sk, at: unturn * at, unturn * rot, w)
        }

        let ring = Grip(index: 0.72, middle: 0.12, rest: 0.22, thumb: 0.85, size: 1.12)
        let opened = take.rise(release - 0.04, release + 0.06) * (1 - take.rise(bend, grab))
        grips.near = Grip.loose.toward(Grip(index: 0.35, middle: 0.4, rest: 0.45, thumb: 0.5), w * skip)
            .toward(ring, w * goggle).toward(.open, w * reaching * 0.6)
        grips.far = Grip.hold.toward(.open, w * opened).toward(Grip(index: 0.35, middle: 0.4, rest: 0.45, thumb: 0.5), w * skip)
            .toward(ring, w * goggle).toward(.hold, w * take.rise(grab - 0.08, grab + 0.05))

        // Shown at three quarters while he skips, about the ground under
        // him, and off the ground at every change of foot. The ball stays
        // on the ground.
        sk.moveAll(turn: ry(view * w))
        if hop > 0.001 {
            sk.move(Bone.allCases.filter { $0 != .ball || (t < release || t >= grab) }, by: V(0, 0.026 * hop * w, 0))
        }
    }
}
