import LoopCore
import simd

/// The floss, to whoever watches: both arms hang nearly straight and swing
/// together from one side of the hips to the other. Each time they come
/// to a side, the arm of that side is behind the hip and the other arm is
/// across the front; on the next swing the two change over. The hips go
/// the other way every time, the knees soft and the feet where they are.
/// It begins at an easy swing and speeds up to four a second.
extension FootballCast {
    func floss(_ sk: inout Skeleton, _ take: Take, _ grips: inout Grips, _ m: LiveMotion) {
        let t = take.t
        let start: Float = 0.45, end = take.length - 0.6
        let w = take.w * take.rise(0.05, start) * (1 - take.rise(end, end + 0.35))
        guard w > 0.001 else { return }
        let way: Float = take.seed < 0.5 ? 1 : -1

        // How many swings have been made: from one in 0.42 s to one in
        // 0.25 s over the first two seconds, and on at that.
        let slow: Float = 1 / 0.42, fast: Float = 1 / 0.25, quickening: Float = 2
        let swings = slow * max(0, t - start) + (fast - slow) * quickening * flossSpeeding((t - start) / quickening)
        // Where the hands are, from one side (-1) to the other (1). The
        // swing is quick through the middle and checks at each side.
        let firm: Float = 2.2
        let side = way * -tanh(firm * cos(.pi * swings)) / tanh(firm)
        // Each arrival at a side is a small drop of the knees.
        let hit = side * side

        // The feet a little apart and level, and they stay so.
        var s = Stance()
        s.near = V(0.01, 0, 0.1) - (sk.origin(.footL) - V(0, sk.origin(.footL).y, 0))
        s.far = V(0.01, 0, -0.1) - (sk.origin(.footR) - V(0, sk.origin(.footR).y, 0))
        s.hips = V(0, -0.022 - 0.016 * hit, -0.085 * side)
        s.twist = -0.26 * side
        s.tilt = 0.13 * side
        s.lean = 0.04
        s.splay = 0.12
        // The hip the hands come to drops as the hips go the other way.
        sk.move(Self.hips, turn: rx(0.1 * side * w), about: sk.origin(.pelvis))
        stand(&sk, s, w)
        // The head stays level and to the front, nodding on each side.
        sk.swivel(.head, rx(-0.1 * side * w) * rz(-0.06 * hit * w))

        for near in [true, false] {
            let sigma: Float = near ? 1 : -1
            // 1 with the hands at this arm's own side (behind the hip),
            // 0 at the other side (across the front).
            let own = 0.5 * (sigma * side + 1)
            // Across the front of the other hip; in front of its own; round
            // the outside of it; and behind it.
            let keys: [V] = [
                V(0.2, 0.43, -0.18 * sigma), V(0.19, 0.43, 0.09 * sigma), V(0.01, 0.45, 0.27 * sigma),
                V(-0.16, 0.46, 0.12 * sigma),
            ]
            let at = flossPath(own, keys)
            arm(&sk, near: near, wrist: at, elbow: V(-0.5, 0, sigma), w)
        }
        palmBall(&sk, w)
        grips.near = Grip.loose.toward(.fist, w)
        grips.far = Grip.hold
    }
}

/// The distance gone at speed rising smoothly from 0 to 1 over 0…1, and
/// then on at 1: the integral of the smoothstep.
private func flossSpeeding(_ x: Float) -> Float {
    x <= 0 ? 0 : x >= 1 ? 0.5 + (x - 1) : x * x * x - 0.5 * x * x * x * x
}

/// A smooth way through evenly spaced keys at 0…1 (Catmull–Rom).
private func flossPath(_ u: Float, _ keys: [V]) -> V {
    let n = keys.count - 1
    let x = min(Float(n), max(0, u * Float(n)))
    let i = min(n - 1, Int(x)), f = x - Float(i)
    let p0 = keys[max(0, i - 1)], p1 = keys[i], p2 = keys[i + 1], p3 = keys[min(n, i + 2)]
    let f2 = f * f, f3 = f2 * f
    let a = 2 * p1, b = p2 - p0, c = 2 * p0 - 5 * p1 + 4 * p2 - p3, d = -p0 + 3 * p1 - 3 * p2 + p3
    return 0.5 * (a + b * f + c * f2 + d * f3)
}
