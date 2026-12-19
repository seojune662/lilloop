import LoopCore
import simd

// MARK: - The horse-riding dance

/// The beats of the horse-riding dance, in seconds.
private enum Gallop {
    /// One hop.
    static let beat: Float = 0.42
    /// When the first hop lands, after the reins come up.
    static let start: Float = 0.5
    /// Hops on the reins, then hops with the lasso going round.
    static let reins = 6, lasso = 4
    static var end: Float { start + Float(reins + lasso) * beat }
    /// Feet apart, as a rider's would be in the stirrups.
    static let wide: Float = 0.105
}

/// One foot stepping out to where a dance wants it, between two moments
/// in seconds, and back again between two more: how far it has gone, and
/// how high it is off the floor on the way.
private func stepOut(_ t: Float, _ a: Float, _ b: Float, back c: Float, _ d: Float) -> (along: Float, up: Float) {
    let out = ease((t - a) / (b - a)), home = ease((t - c) / (d - c))
    return (out * (1 - home), 0.045 * (sin(.pi * out) + sin(.pi * home)))
}

extension FootballCast {
    /// Facing whoever watches, wrists crossed in front as if on the reins,
    /// the ball held across in the far fist. He gallops on the spot: two
    /// hops on one foot while the other knee is up, then two on the other.
    /// For the last four hops the near hand goes up over his helmet and
    /// swings round like a lasso, the ball hand still on the reins.
    func horse(_ sk: inout Skeleton, _ take: Take, _ grips: inout Grips, _ m: LiveMotion) {
        let t = take.t, beat = Gallop.beat
        let w = take.w * (1 - take.rise(take.length - 0.62, take.length - 0.16))
        // Into the saddle, and out of it once the hops are done.
        let on = take.rise(0.05, Gallop.start) * (1 - take.rise(Gallop.end - 0.05, Gallop.end + 0.35))
        let b = max(0, t - Gallop.start) / beat
        let hops = Float(Gallop.reins + Gallop.lasso)
        let galloping = take.rise(Gallop.start - 0.2, Gallop.start) * (1 - take.rise(Gallop.end - 0.2, Gallop.end))
        let part = b - floor(b)
        // Off the ground in the middle of each hop and down at its ends:
        // the knees take each landing.
        let hop = b < hops ? sin(.pi * part) : 0
        let land = b < hops ? 1 - hop : 1
        // Which foot hops: the near foot for the first two, the far foot for
        // the next two. The knee that is up comes down for the change, so
        // over a beat either side of it each foot's lift goes smoothly from
        // up to down.
        func lift(near: Bool) -> Float {
            // The far knee is up while the near foot hops (beats 0, 1, 4, 5…).
            let x = b + (near ? 2 : 0)
            let pair = x / 2
            let phase = pair - 2 * floor(pair / 2)  // 0 to 2: 0…1 up, 1…2 down
            let up = phase < 1
                ? ease(phase / 0.28) * ease((1 - phase) / 0.22)
                : 0
            return up
        }
        let nearUp = lift(near: true) * galloping, farUp = lift(near: false) * galloping
        let lasso = take.rise(Gallop.start + Float(Gallop.reins) * beat - 0.35, Gallop.start + Float(Gallop.reins) * beat)
            * (1 - take.rise(Gallop.end - 0.15, Gallop.end + 0.3))

        // The legs: wide, knees bent, the free knee up and out.
        var s = Stance()
        let ankles = [sk.origin(.footL), sk.origin(.footR)]
        func ankle(near: Bool, up: Float) -> V {
            let side: Float = near ? 1 : -1
            return V(0.035 * up, 0.082 + 0.1 * up, side * (Gallop.wide + 0.012 * up))
        }
        // Out to the wide stance a foot at a time, and back the same way.
        let out = Gallop.end - 0.05
        let nearStep = stepOut(t, 0.05, 0.28, back: out, out + 0.23)
        let farStep = stepOut(t, 0.2, 0.45, back: out + 0.15, out + 0.4)
        s.near = (ankle(near: true, up: nearUp) - ankles[0]) * nearStep.along + V(0, nearStep.up, 0)
        s.far = (ankle(near: false, up: farUp) - ankles[1]) * farStep.along + V(0, farStep.up, 0)
        s.nearHeel = 0.45 * nearUp + 0.25 * hop * farUp
        s.farHeel = 0.45 * farUp + 0.25 * hop * nearUp
        s.splay = 0.55 * on
        // Down into the knees on each landing, and over the foot that hops.
        let sway = (farUp - nearUp)
        s.hips = V(-0.012 * on, (-0.036 - 0.026 * land * galloping) * on, 0.022 * sway * on)
        s.lean = (0.06 + 0.03 * land * galloping) * on
        s.tilt = -0.05 * sway * on
        stand(&sk, s, w)
        let nod = (0.07 * land - 0.03) * galloping + 0.08 * lasso * sin(2 * .pi * b)
        sk.swivel(.head, rz(nod * w) * rx(0.06 * sway * on * w))

        // The reins: wrists crossed in front of the belly, elbows out,
        // fists bobbing a little with each landing. The far fist holds the
        // ball across under the cross, like the bar of a bridle.
        let sn = sk.origin(.armL), sf = sk.origin(.armR)
        let middle = (sn + sf) * 0.5
        let reins = middle + V(0.205, -0.095 - 0.022 * land * galloping, 0)
        let cross: Float = 0.03
        let nearRein = reins + V(0.018, 0.012, -cross)
        let farRein = reins + V(0, -0.01, cross)
        arm(
            &sk, near: false, wrist: farRein, elbow: V(-0.35, -0.35, -1), fingers: V(0.45, 0.05, 0.9),
            palm: V(0.25, -1, 0), w * on)
        let bar = sk.point(.handR, V(0, -0.035, 0.062))
        place(&sk, at: bar, ballTurn(V(0.12, -0.05, 1), laces: V(0.6, 0.8, 0)), w * on)
        // The lasso: the near hand up over the helmet, round once a beat.
        let round = 2 * Float.pi * b
        let over = sn + V(0.02 + 0.085 * cos(round), 0.255, -0.085 + 0.085 * sin(round))
        // Up and down round the near side, clear of the facemask.
        let near = mix3(nearRein, over, lasso) + V(0.06, 0, 0.5) * (lasso * (1 - lasso))
        let nearElbow = simd_normalize(mix3(V(-0.35, -0.35, 1), V(0.05, 0.25, 1), lasso))
        let nearFingers = simd_normalize(mix3(V(0.45, 0.15, -0.9), V(0.25 * cos(round), 1, 0.25 * sin(round)), lasso))
        let nearPalm = simd_normalize(mix3(V(0, -1, 0), V(-sin(round), 0, cos(round)), lasso))
        arm(&sk, near: true, wrist: near, elbow: nearElbow, fingers: nearFingers, palm: nearPalm, w * on)
        grips.near = Grip.loose.toward(.fist, w * on)
        grips.far = Grip.hold.toward(Grip(index: 0.78, middle: 0.82, rest: 0.88, thumb: 0.62), w * on)

        // A small hop: the whole of him leaves the floor in the middle of each beat.
        sk.moveAll(by: V(0, 0.022 * hop * galloping * w, 0))
    }
}
