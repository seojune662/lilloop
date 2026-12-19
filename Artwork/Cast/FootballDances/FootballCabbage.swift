import LoopCore
import simd

/// The Cabbage Patch, to whoever watches: the ball held between both
/// fists in front of the chest, stirred round a big pot, elbows out. The
/// shoulders go round with the hands and the hips the other way, and the
/// knees give on every beat. Halfway through the stirring turns about.
extension FootballCast {
    func cabbage(_ sk: inout Skeleton, _ take: Take, _ grips: inout Grips, _ m: LiveMotion) {
        let t = take.t
        let start: Float = 0.4, end = take.length - 0.6
        let w = take.w * take.rise(0.05, start + 0.05) * (1 - take.rise(end, end + 0.38))
        guard w > 0.001 else { return }
        let way: Float = take.seed < 0.5 ? 1 : -1

        // Round once in 0.84 s; the other way round after the middle,
        // slowing, stopping and setting off again over half a second.
        let period: Float = 0.84, turnover: Float = 0.5
        let middle = 0.5 * (start + end) - turnover / 2
        let gone = max(0, t - start) - 2 * turnover * cabbageEased((t - middle) / turnover)
        let angle = way * 2 * .pi * gone / period - .pi / 2
        let c = cos(angle), s = sin(angle)
        // Twice round, two beats: the knees give as the hands pass the middle.
        let beat = 0.5 - 0.5 * cos(2 * angle)

        // Where the ball is: a flat circle in front of the chest.
        let middleOfIt = V(0.225 + 0.06 * c, 0.635 + 0.012 * cos(2 * angle), 0.15 * s)

        var st = Stance()
        st.near = V(0.01, 0, 0.11) - (sk.origin(.footL) - V(0, sk.origin(.footL).y, 0))
        st.far = V(0.01, 0, -0.11) - (sk.origin(.footR) - V(0, sk.origin(.footR).y, 0))
        // The hips round the other way from the hands, the chest after the hands.
        st.hips = V(-0.03 * c, -0.035 - 0.032 * beat, -0.065 * s)
        st.twist = -0.32 * s
        st.tilt = 0.15 * s
        st.lean = 0.08 + 0.06 * c
        st.splay = 0.3
        sk.move(Self.hips, turn: ry(0.14 * s * w) * rx(-0.06 * s * w), about: sk.origin(.pelvis))
        stand(&sk, st, w)
        // The head bobs with the knees and keeps to the front.
        sk.swivel(.head, ry(0.18 * s * w) * rx(-0.08 * s * w) * rz((0.05 - 0.12 * beat) * w))

        // A fist at each end of the ball, the elbows out.
        for near in [true, false] {
            let sigma: Float = near ? 1 : -1
            let end = middleOfIt + V(0, 0, 0.058 * sigma)
            let fingers = V(0.7, 0.45, 0), palm = V(0, 0, -sigma)
            arm(
                &sk, near: near, wrist: wrist(for: end, fingers: fingers, palm: palm), elbow: V(-0.35, 0.1, sigma),
                fingers: fingers, palm: palm, w)
        }
        place(&sk, at: middleOfIt, ballTurn(front3, laces: up3), w)
        grips.near = Grip.loose.toward(.hold, w)
        grips.far = Grip.hold
    }
}

/// The distance gone at a speed easing from 0 to 1 over 0…1 and on at 1
/// afterwards: the integral of the smoothstep.
private func cabbageEased(_ x: Float) -> Float {
    x <= 0 ? 0 : x >= 1 ? 0.5 + (x - 1) : x * x * x - 0.5 * x * x * x * x
}
