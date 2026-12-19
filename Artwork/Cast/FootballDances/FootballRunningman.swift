import LoopCore
import simd

// MARK: - The running man

/// The running man's timing, in seconds, and where the feet go.
private enum Shuffle {
    /// One of the four moves of a cycle: a foot down in front, or a knee up.
    static let move: Float = 0.25
    static let start: Float = 0.45
    /// Cycles of four moves.
    static let cycles: Float = 3.5
    static var end: Float { start + 4 * move * cycles }
    /// Where an ankle is, ahead of the hips and above the ground: set down
    /// in front, under the body, slid out behind, and lifted with the knee.
    static let front: Float = 0.1, back: Float = -0.13
    static let lifted = (x: Float(0.165), y: Float(0.2))
    static let ground: Float = 0.082
    static let gauge: Float = 0.075
}

extension FootballCast {
    /// On the spot, turned a little to whoever watches: a knee comes up
    /// in front; that foot comes down ahead as the other slides back along
    /// the floor; the back knee comes up as the front foot slides back
    /// under him. The fists push down every time a knee comes up. The
    /// ball stays in the far fist.
    func runningman(_ sk: inout Skeleton, _ take: Take, _ grips: inout Grips, _ m: LiveMotion) {
        let t = take.t, move = Shuffle.move
        let w = take.w * (1 - take.rise(take.length - 0.6, take.length - 0.15))
        let on = take.rise(0.05, Shuffle.start) * (1 - take.rise(Shuffle.end - 0.1, Shuffle.end + 0.35))
        // The moves, counted from the first: the near foot begins with its
        // knee up, coming down. Before the first and after the last, the
        // feet ease in from where they stand and back.
        let c = (t - Shuffle.start) / move
        let dancing = take.rise(Shuffle.start - 0.3, Shuffle.start) * (1 - take.rise(Shuffle.end - 0.25, Shuffle.end))
        /// Where one ankle is at move `c` of its own cycle (0 to 4): coming
        /// down in front, sliding under, sliding back, lifted again.
        func foot(_ c: Float) -> (x: Float, y: Float, heel: Float) {
            let k = c - 4 * floor(c / 4)
            let f = k - floor(k)
            switch Int(k) {
            case 0:
                // Down from the knee-up to the floor ahead, landing flat.
                let d = ease(f)
                return (mixf(Shuffle.lifted.x, Shuffle.front, d), mixf(Shuffle.lifted.y, Shuffle.ground, ease(f * 1.15)),
                        0.35 * (1 - d))
            case 1:
                // Slid back to under the hips, flat.
                return (mixf(Shuffle.front, 0, f), Shuffle.ground, 0)
            case 2:
                // On back along the floor, rising onto the ball of the foot.
                return (mixf(0, Shuffle.back, f), Shuffle.ground, 0.4 * ease(f))
            default:
                // Up and forward, the knee driving: off the floor at once,
                // high in the middle of the swing.
                let d = ease(min(1, f * 1.3))
                let x = mixf(Shuffle.back, Shuffle.lifted.x, d)
                let y = Shuffle.ground + (Shuffle.lifted.y - Shuffle.ground) * sin(.pi / 2 * min(1, f * 1.4))
                return (x, y, 0.4 * (1 - d) + 0.35 * d)
            }
        }
        let n = foot(c), f = foot(c + 2)
        var s = Stance()
        let ankles = [sk.origin(.footL), sk.origin(.footR)]
        let hips = sk.origin(.pelvis)
        let nearAt = V(hips.x + n.x, n.y, Shuffle.gauge), farAt = V(hips.x + f.x, f.y, -Shuffle.gauge)
        // Before the steps begin the feet go to under him, and come back there at the end.
        let rest = (near: V(hips.x, Shuffle.ground, Shuffle.gauge), far: V(hips.x, Shuffle.ground, -Shuffle.gauge))
        s.near = (mix3(rest.near, nearAt, dancing) - ankles[0]) * on
        s.far = (mix3(rest.far, farAt, dancing) - ankles[1]) * on
        s.nearHeel = n.heel * dancing * on
        s.farHeel = f.heel * dancing * on
        // Down on each landing and up as the knee comes through.
        let k = c - 2 * floor(c / 2)
        let sink = dancing * (k < 1 ? ease(k / 0.6) : 1 - ease((k - 1) / 0.9))
        s.hips = V(0.01 * on, (-0.035 - 0.03 * sink) * on, 0)
        s.lean = (0.1 + 0.04 * sink) * on
        s.splay = 0.15 * on
        stand(&sk, s, w)
        sk.swivel(.head, rz((-0.04 + 0.06 * sink) * on * w))

        // The fists: up at chest height as a foot lands, pushed down to the
        // belt as the knee comes up.
        let push = dancing * (k < 1 ? ease(k) : 1 - ease(k - 1))
        for near in [true, false] {
            let side: Float = near ? 1 : -1
            let shoulder = sk.origin(near ? .armL : .armR)
            let wrist = shoulder + mix3(V(0.21, -0.09, -side * 0.045), V(0.15, -0.29, -side * 0.02), 1 - push)
            arm(
                &sk, near: near, wrist: wrist, elbow: V(-0.6, -0.5, side * 0.5), fingers: V(0.7, -0.4, -side * 0.6),
                palm: V(0, -1, 0), w * on)
        }
        palmBall(&sk, w * on, axis: right3, laces: up3)
        grips.near = Grip.loose.toward(.fist, w * on)
        grips.far = Grip.hold.toward(Grip(index: 0.8, middle: 0.85, rest: 0.9, thumb: 0.6), w * on)

        // A third of the way round to whoever watches, so both legs show.
        let v = sk.toViewer
        turnAll(&sk, 0.38 * atan2(-v.z, v.x) * w * on)
    }
}
