import LoopCore
import simd

// MARK: - The sprinkler

/// The sprinkler's timing, in seconds, and the way the arm points: 0
/// straight at whoever watches, more toward the far side. The ticks go
/// from a little off the front out to the far side, where an arm
/// pointing at the viewer would hardly be seen.
private enum Sprinkle {
    static let start: Float = 0.5
    /// Ticks across, each a quick move and a hold.
    static let ticks = 6
    static let tick: Float = 0.2, snap: Float = 0.085
    /// The quick sweep back to where the ticks began.
    static let sweep: Float = 0.3
    /// Two passes.
    static let passes = 2
    static var pass: Float { Float(ticks) * tick + sweep }
    static var end: Float { start + Float(passes) * pass }
    static let from: Float = 0.2, to: Float = 1.55
}

/// One foot stepping out to where a dance wants it, between two moments
/// in seconds, and back again between two more: how far it has gone, and
/// how high it is off the floor on the way.
private func stepOut(_ t: Float, _ a: Float, _ b: Float, back c: Float, _ d: Float) -> (along: Float, up: Float) {
    let out = ease((t - a) / (b - a)), home = ease((t - c) / (d - c))
    return (out * (1 - home), 0.045 * (sin(.pi * out) + sin(.pi * home)))
}

extension FootballCast {
    /// Facing whoever watches: the near hand on the back of his helmet, the
    /// elbow out; the ball arm straight out, going across in ticks with a
    /// bounce of the knees on each, the chest turning with it a step at a
    /// time; then swept back the other way in one go. Twice, and the last
    /// tick held with a nod.
    func sprinkler(_ sk: inout Skeleton, _ take: Take, _ grips: inout Grips, _ m: LiveMotion) {
        let t = take.t
        let w = take.w * (1 - take.rise(take.length - 0.65, take.length - 0.15))
        let on = take.rise(0.05, Sprinkle.start) * (1 - take.rise(Sprinkle.end + 0.3, Sprinkle.end + 0.75))
        // Where the arm points, and how much the knees give.
        var aim = Sprinkle.from, dip: Float = 0
        let x = t - Sprinkle.start
        let step = (Sprinkle.from - Sprinkle.to) / Float(Sprinkle.ticks)
        let ticking = Float(Sprinkle.ticks) * Sprinkle.tick
        let last = Float(Sprinkle.passes - 1)
        if x > 0 {
            let p = min(last, floor(x / Sprinkle.pass))
            let into = x - p * Sprinkle.pass
            if into < ticking {
                // A tick: quick at first, then held, the knees giving under it.
                let k = floor(into / Sprinkle.tick)
                let f = into - k * Sprinkle.tick
                aim = Sprinkle.from - step * (k + ease(f / Sprinkle.snap))
                dip = pulse(f, 0, 0.05, 0.14)
            } else if p < last {
                // Swept back in one go.
                let f = sat((into - ticking) / Sprinkle.sweep)
                aim = mixf(Sprinkle.to, Sprinkle.from, ease(f))
                dip = 0.6 * sin(.pi * f)
            } else {
                // The last pass ends held out at the side, with a nod.
                aim = Sprinkle.to
                dip = 0.8 * pulse(into - ticking, 0.1, 0.08, 0.25)
            }
        }
        // Before the first tick the arm comes up already pointing out to
        // the far side; afterwards it comes down from wherever it was.
        let ready = take.rise(0.05, Sprinkle.start)
        var s = Stance()
        let ankles = [sk.origin(.footL), sk.origin(.footR)]
        // Out to a wide stance a foot at a time, and back the same way.
        let out = Sprinkle.end + 0.3
        let nearStep = stepOut(t, 0.05, 0.28, back: out, out + 0.23)
        let farStep = stepOut(t, 0.2, 0.45, back: out + 0.15, out + 0.4)
        s.near = (V(0, 0.082, 0.1) - ankles[0]) * nearStep.along + V(0, nearStep.up, 0)
        s.far = (V(0, 0.082, -0.1) - ankles[1]) * farStep.along + V(0, farStep.up, 0)
        s.splay = 0.4 * on
        s.hips = V(0, (-0.03 - 0.035 * dip) * on, 0)
        // The chest turns after the arm, a little behind it.
        s.twist = 0.4 * aim * on
        s.lean = 0.02 * on
        stand(&sk, s, w)
        sk.swivel(.head, ry(0.28 * aim * on * w) * rz((-0.05 * dip + 0.03) * on * w))

        // The near hand on the back of the helmet, the elbow out and up.
        // On the way there and back it goes out round the shoulder, not through it.
        let nape = sk.point(.head, Helmet.centre + V(-0.085, 0.015, 0.035))
        let k = ready * on
        arm(
            &sk, near: true, wrist: nape + V(0.05, -0.1, 0.55) * (1 - k), elbow: V(-0.15, 0.45, 1),
            fingers: V(-0.2, 0.35, -1), palm: V(-0.6, 0, -0.5), w * k)
        // The ball arm straight out from the shoulder, along the aim.
        let shoulder = sk.origin(.armR)
        let along = V(cos(aim), 0.06, -sin(aim))
        arm(
            &sk, near: false, wrist: shoulder + along * 0.3, elbow: V(-0.2, -1, 0), fingers: along,
            palm: V(0, -1, 0), w * on)
        palmBall(&sk, w * on, axis: right3, laces: up3)
        grips.near = Grip.loose.toward(.open, w * on)
        grips.far = Grip.hold.toward(Grip(index: 0.75, middle: 0.8, rest: 0.85, thumb: 0.55), w * on)
    }
}
