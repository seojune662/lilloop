import LoopCore
import simd

// MARK: The high-step

/// Prime time, side on and on the spot: a strut with the knees coming up
/// past the hips and the toes pointed, leaning back, the ball held up and
/// away behind him at arm's length, the other arm pumping and his head
/// turned to whoever watches. Then the feet together, the ball overhead
/// and a finger pointed at them.
extension FootballCast {
    private enum Strut {
        static let first: Float = 0.42, step: Float = 0.38, steps = 8
        static var last: Float { first + Float(steps) * step }
    }

    /// A hand at an angle about its shoulder in the plane the body faces
    /// along (0 hanging, π/2 out in front, π overhead), `reach` from the
    /// shoulder, `out` to its own side.
    private func strutArm(_ sk: inout Skeleton, near: Bool, angle: Float, reach: Float, out: Float, _ w: Float) {
        let side: Float = near ? 1 : -1
        let shoulder = sk.origin(near ? .armL : .armR)
        let wrist = shoulder + V(sin(angle), -cos(angle), 0) * reach + V(0, 0, side * out)
        arm(&sk, near: near, wrist: wrist, elbow: V(-cos(angle), -sin(angle), side * 0.4), w)
    }

    func highstep(_ sk: inout Skeleton, _ take: Take, _ grips: inout Grips, _ m: LiveMotion) {
        let t = take.t
        let w = take.w * (1 - take.rise(4.0, 4.4))
        let on = take.rise(0.05, Strut.first)
        let finish = take.rise(Strut.last - 0.05, Strut.last + 0.3) * (1 - take.rise(3.85, 4.25))

        // Each leg in turn: up fast, held a moment at the top, and down
        // hard onto the ball of the foot.
        var lift: [Float] = [0, 0], stomp: Float = 0
        for k in 0..<Strut.steps {
            let x = (t - Strut.first - Float(k) * Strut.step) / Strut.step
            guard x > -0.2, x < 1.3 else { continue }
            let up = ease(x / 0.42) * (1 - ease((x - 0.6) / 0.36))
            lift[k % 2] = max(lift[k % 2], up)
            stomp += pulse(x, 0.94, 0.05, 0.22)
        }
        let either = max(lift[0], lift[1])
        // The arm that pumps goes forward with the far knee and back with the near.
        let pump = lift[1] - lift[0]

        var s = Stance()
        s.hips = V(-0.012 * on, (0.022 * either - 0.022 * stomp) * on, 0)
        s.lean = (-0.13 - 0.03 * either + 0.04 * stomp) * on * (1 - finish) - 0.04 * finish
        s.twist = 0.1 * pump * on
        let tread = V(0.122, -0.081, 0)
        for (i, near) in [true, false].enumerated() {
            // The knee up past the hip, the toes pointed at the ground.
            let up = lift[i] * on
            let point = 1.15 * up
            let raised = tread - rz(-point * w) * tread
            let target = V(0.085, 0.31, 0) * up - raised
            // The foot under him rises a little onto its toes.
            let toes = 0.3 * lift[1 - i] * on
            if near {
                s.near = target; s.nearHeel = point + toes
            } else {
                s.far = target; s.farHeel = point + toes
            }
        }
        s.splay = 0.12 * on
        stand(&sk, s, w)

        // Head round to whoever watches, chin up, with a nod on each step.
        let nod = 0.12 * on * (1 - finish) - 0.07 * stomp * on + 0.16 * pulse(t, Strut.last + 0.35, 0.12, 0.3)
        sk.swivel(.head, ry(-0.75 * sk.toViewer.z * (on * (1 - finish) + finish) * w) * rz(nod * w))

        // The ball up and back at arm's length; at the end straight up.
        // Taken there and back round the outside, never through the body.
        let held = 1 - finish
        let d = sk.origin(.handR) - sk.origin(.armR)
        let rest = (angle: atan2(d.x, -d.y), reach: simd_length(V(d.x, d.y, 0)), out: -d.z)
        var angle = mixf(mixf(rest.angle, -2.35, on), -3.3, finish) + 0.05 * stomp * held
        var reach = mixf(rest.reach, 0.315, on), out = mixf(mixf(rest.out, 0.17, on), 0.04, finish)
        strutArm(&sk, near: false, angle: angle, reach: reach, out: out, w)
        palmBall(&sk, w, axis: V(0.3, 1, 0), laces: front3)
        // The other arm bent and pumping; at the end a finger out at the viewer.
        angle = 0.45 + 0.75 * pump
        reach = 0.2
        strutArm(&sk, near: true, angle: angle, reach: reach, out: 0.03, w * on * held)
        _ = out
        let shoulder = sk.origin(.armL)
        arm(&sk, near: true, wrist: shoulder + V(0.12, 0.02, 0.24), elbow: V(-0.4, -0.6, 1),
            fingers: V(0.4, 0.15, 1), palm: V(0, -1, 0), w * finish)
        grips.near = Grip.loose.toward(.fist, w * on * held).toward(.point, w * finish)
    }
}
