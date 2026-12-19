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
    /// Watch me whip, then nae nae. Wide and low, the near arm cracks an
    /// imaginary whip out in front twice, the hips popping with it; then
    /// that arm goes up high, the open hand waving from side to side over
    /// the helmet while the body rocks and bounces under it and the head
    /// nods. The ball stays low in the far hand.
    func naenae(_ sk: inout Skeleton, _ take: Take, _ grips: inout Grips, _ m: LiveMotion) {
        let t = take.t
        let carried = Carried(sk)
        let end = take.length - 0.25
        let w = take.w * (1 - take.rise(end - 0.3, end))

        // Two whips, each up by the ear and cracked out in front.
        let cracks: [Float] = [0.78, 1.38]
        var wind: Float = 0, crack: Float = 0, pop: Float = 0
        for at in cracks {
            wind += take.rise(at - 0.3, at - 0.08) * (1 - take.rise(at - 0.08, at + 0.04))
            crack += take.rise(at - 0.08, at + 0.04) * (1 - take.rise(at + 0.3, at + 0.5))
            pop += pulse(t, at - 0.02, 0.07, 0.28)
        }
        let whipping = take.rise(0.15, 0.45) * (1 - take.rise(cracks[1] + 0.3, cracks[1] + 0.55))
        let up = take.rise(cracks[1] + 0.35, cracks[1] + 0.7) * (1 - take.rise(end - 0.75, end - 0.35))
        let beat: Float = 0.45, from = cracks[1] + 0.55
        let b = (t - from) / beat
        let rock = take.rise(from - 0.1, from + 0.3) * (1 - take.rise(end - 0.8, end - 0.35))
        let sway = sin(.pi * b) * rock
        let bounce = (0.5 - 0.5 * cos(2 * .pi * b)) * rock

        var s = Stance()
        s.hips = V(0.01 * whipping - 0.01 * rock, -0.06 * whipping - 0.04 * pop - 0.035 * rock - 0.03 * bounce,
                   0.04 * pop - 0.02 * crack + 0.055 * sway)
        s.lean = 0.12 * whipping + 0.08 * crack - 0.04 * rock + 0.03 * bounce
        s.tilt = -0.08 * pop - 0.12 * sway - 0.06 * up * (1 - rock)
        s.twist = 0.15 * crack * whipping - 0.1 * sway
        s.splay = 0.45 * whipping + 0.25 * rock
        s.near = V(0, 0, 0.07 * whipping + 0.03 * rock)
        s.far = V(0, 0, -0.07 * whipping - 0.03 * rock)
        s.nearHeel = 0.4 * max(0, -sway)
        s.farHeel = 0.4 * max(0, sway)
        stand(&sk, s, w)
        let nod = -0.1 * crack * whipping - 0.12 * bounce + 0.08 * rock
        sk.swivel(.head, rx(0.12 * sway * w) * rz(nod * w))

        let sn = sk.origin(.armL), sf = sk.origin(.armR)
        // The whip: from up beside the helmet to straight out in front, palm down.
        let ready = sn + V(0.1, -0.18, 0.04)
        let wound = sn + V(0.03, 0.17, 0.09)
        let cracked = sn + V(0.3, -0.1, -0.01)
        var whipAt = mix3(ready, wound, wind)
        whipAt = mix3(whipAt, cracked, crack)
        let reach = crack * (1 - wind)
        arm(&sk, near: true, wrist: whipAt, elbow: mix3(V(0.2, -0.3, 1), V(-0.2, -1, 0.4), reach),
            fingers: mix3(V(0.3, 0.6, 0), V(1, -0.15, 0), reach), palm: mix3(V(0.2, 0, -1), V(0, -1, 0), reach),
            w * whipping)
        // The nae nae: up high, the open hand waving over the helmet.
        let wave = sin(.pi * b + 0.5) * rock
        let high = sn + V(0.04, 0.29, -0.02 + 0.1 * wave)
        arm(&sk, near: true, wrist: high, elbow: V(0.1, -0.2, 1), fingers: V(0.05, 1, -0.45 * wave),
            palm: V(1, 0, 0.1), w * up)

        // The far hand low with the ball, swinging a little.
        let low = sf + V(0.02 + 0.09 * rock + 0.05 * sway, -0.27 + 0.02 * bounce, -0.07 + 0.01 * rock)
        arm(&sk, near: false, wrist: low, elbow: V(-0.4, -1, -0.5), fingers: V(0.6, -0.5, -0.3), palm: V(0.1, 0.4, 0.9),
            w * max(whipping, rock))
        carried.hold(&sk)

        grips.near = Grip.loose.toward(Grip(index: 0.55, middle: 0.6, rest: 0.65, thumb: 0.6), w * whipping)
            .toward(.open, w * up)

        // Turned a little toward the whip, then square to whoever watches.
        sk.moveAll(turn: ry(0.75 * whipping * (1 - up) * w + 0.12 * up * w))
    }
}
