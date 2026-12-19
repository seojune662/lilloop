import LoopCore
import simd

/// How the rig carries the ball in the far hand, so that wherever a dance
/// moves that hand the ball goes with it, held as it was.
private struct Carried {
    let offset: V, rot: Rotation
    init(_ sk: Skeleton) {
        let hand = sk.turn(.handR)
        offset = hand.transpose * (sk.origin(.ball) - sk.origin(.handR))
        rot = hand.transpose * sk.turn(.ball)
    }
    func hold(_ sk: inout Skeleton) {
        let hand = sk.turn(.handR)
        sk.put(.ball, at: sk.origin(.handR) + hand * offset, rot: hand * rot)
    }
}

extension FootballCast {
    /// Teach Me How to Dougie: knees bent and leaning back, cool, the body
    /// swaying from side to side with the shoulders rolling one up as the
    /// other goes down and the hips the other way, the head nodding on the
    /// beat; and twice the near hand goes slowly over the helmet from the
    /// front to the back, as if smoothing the hair. The ball swings along
    /// in the far hand. Done to the front, turned a little to show the near side.
    func dougie(_ sk: inout Skeleton, _ take: Take, _ grips: inout Grips, _ m: LiveMotion) {
        let t = take.t
        let carried = Carried(sk)
        let end = take.length - 0.25
        let w = take.w * (1 - take.rise(end - 0.35, end))
        let beat: Float = 0.5, first: Float = 0.3
        let groove = take.rise(0.05, first + 0.2) * (1 - take.rise(end - 0.75, end - 0.3))
        let b = (t - first) / beat
        // Side to side over two beats, and down on every beat.
        let sway = sin(.pi * b) * groove
        let bounce = (0.5 - 0.5 * cos(2 * .pi * b)) * groove
        let roll = cos(.pi * b) * groove

        // The hand over the helmet: up to the brow, back over the top, and down behind.
        let passes: [Float] = [first + 2 * beat - 0.1, first + 6 * beat - 0.1]
        var brush: Float = 0, along: Float = 0
        for start in passes {
            let up = take.rise(start - 0.3, start), off = take.rise(start + 0.85, start + 1.15)
            brush = max(brush, up * (1 - off))
            if t > start - 0.35, t < start + 1.2 { along = sat((t - start) / 0.85) }
        }

        var s = Stance()
        s.hips = V(-0.02 * groove, -0.045 * groove - 0.035 * bounce, 0.065 * sway)
        s.lean = -0.1 * groove + 0.03 * bounce
        s.tilt = -0.17 * sway
        s.twist = 0.24 * roll
        // The heel of the foot the weight is off comes up.
        s.nearHeel = 0.4 * max(0, -sway)
        s.farHeel = 0.4 * max(0, sway)
        s.splay = 0.3 * groove
        s.near = V(0, 0, 0.025 * groove)
        s.far = V(0, 0, -0.025 * groove)
        stand(&sk, s, w)
        // The head nods on the beat and leans with the sway, chin up, and dips under the hand.
        let nod = 0.12 * groove - 0.13 * bounce - 0.12 * brush * sin(.pi * along)
        sk.swivel(.head, rx(0.1 * sway * w) * ry(-0.12 * roll * w) * rz(nod * w))

        // Both arms hang loose and swing a little with the shoulders.
        let sn = sk.origin(.armL), sf = sk.origin(.armR)
        arm(&sk, near: true, wrist: sn + V(0.08 + 0.12 * roll, -0.27 + 0.02 * bounce, 0.06 + 0.02 * sway),
            elbow: V(-0.4, -1, 0.5), w * groove)
        arm(&sk, near: false, wrist: sf + V(0.09 - 0.11 * roll, -0.26 + 0.02 * bounce, -0.06 + 0.02 * sway),
            elbow: V(-0.4, -1, -0.5), fingers: V(0.5, -0.6, -0.3), palm: V(0.1, 0.4, 0.9), w * groove)
        carried.hold(&sk)

        // Over the helmet: the palm flat on it, the fingers leading backwards.
        if brush * w > 0.001 {
            let head = sk.turn(.head)
            let centre = V(0.012, 0.058, 0.012)
            let a = mixf(0.55, 2.55, along)
            let surface = V(0.112 * cos(a), 0.108 * sin(a), 0)
            let normal = simd_normalize(V(cos(a) / 0.112, sin(a) / 0.108, 0))
            let back = simd_normalize(V(-0.112 * sin(a), 0.108 * cos(a), 0))
            let palm = centre + surface + V(0, 0, 0.02)
            let wristAt = palm - back * 0.045 + normal * 0.012
            arm(&sk, near: true, wrist: sk.point(.head, wristAt), elbow: V(0.1, 0.55, 1), fingers: head * back,
                palm: head * (-normal), w * brush)
        }
        grips.near = Grip.loose.toward(Grip(index: 0.12, middle: 0.1, rest: 0.15, thumb: 0.25), w * brush)

        sk.moveAll(turn: ry(0.42 * w))
    }
}
