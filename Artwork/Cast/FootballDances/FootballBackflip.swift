import LoopCore
import simd

// MARK: The back tuck

/// A standing back tuck, side on, the ball kept in the far hand: arms up,
/// then down and back as the knees bend, then driven up as he jumps; the
/// knees pulled to the chest at the top and once right round backwards;
/// open, down deep on bent knees with the arms out in front, and up with
/// the ball over his head.
extension FootballCast {
    private enum Tuck {
        static let launch: Float = 1.02, air: Float = 0.6
        static var land: Float { launch + air }
        static var speed: Float { Flight.gravity * air / 2 }
        /// What he turns about, above the soles: the middle of him tucked.
        static let middle = V(0.05, 0.5, 0)
        /// Where the ankles go in the tuck, from the hip joints.
        static let ankle = V(0.06, -0.155, 0.004)
    }

    /// How far round he is, from 0 to 1, at `t` seconds into the turn: slow
    /// off the ground, fast while he is small, and all the way round a
    /// moment before the feet come down.
    private func tuckRound(_ t: Float) -> Float {
        let x = sat((t - Tuck.launch) / (Tuck.air * 0.93))
        return x - 0.55 * sin(2 * .pi * x) / (2 * .pi)
    }

    /// A hand at an angle about its shoulder, in the plane the body faces
    /// along: 0 hanging, π/2 straight out in front, π overhead, below 0
    /// behind. `reach` from the shoulder to the wrist, `out` to the side.
    /// The elbow bends the way an elbow does for that angle.
    private func swing(_ sk: inout Skeleton, near: Bool, _ a: (angle: Float, reach: Float, out: Float), _ w: Float) {
        let side: Float = near ? 1 : -1
        let shoulder = sk.origin(near ? .armL : .armR)
        let wrist = shoulder + V(sin(a.angle), -cos(a.angle), 0) * a.reach + V(0, 0, side * a.out)
        arm(&sk, near: near, wrist: wrist, elbow: V(-cos(a.angle), -sin(a.angle), side * 0.55), w)
    }

    /// The same three numbers for wherever a hand is now.
    private func swung(_ sk: Skeleton, near: Bool, _ at: V? = nil) -> (angle: Float, reach: Float, out: Float) {
        let side: Float = near ? 1 : -1
        let d = (at ?? sk.origin(near ? .handL : .handR)) - sk.origin(near ? .armL : .armR)
        return (atan2(d.x, -d.y), simd_length(V(d.x, d.y, 0)), side * d.z)
    }

    private func toward(
        _ a: (angle: Float, reach: Float, out: Float), _ b: (angle: Float, reach: Float, out: Float), _ k: Float
    ) -> (angle: Float, reach: Float, out: Float) {
        (mixf(a.angle, b.angle, k), mixf(a.reach, b.reach, k), mixf(a.out, b.out, k))
    }

    /// From 0 to 1 the way a body dropped onto its knees settles: past, and back.
    private func give(_ x: Float, stiff: Float = 11, damp: Float = 7) -> Float {
        x <= 0 ? 0 : 1 - exp(-damp * x) * (cos(stiff * x) + damp / stiff * sin(stiff * x))
    }

    func backflip(_ sk: inout Skeleton, _ take: Take, _ grips: inout Grips, _ m: LiveMotion) {
        let t = take.t
        let w = take.w * (1 - take.rise(3.05, 3.4))
        let land = Tuck.land
        let a = t - Tuck.launch
        let s = sat(a / Tuck.air)
        let flying = a > 0 && a < Tuck.air
        let height = flying ? Tuck.speed * a - 0.5 * Flight.gravity * a * a : 0

        // A look at whoever watches first: watch this.
        let glance = take.span(0.12, 0.55, soft: 0.16)
        // Down onto bent knees with the arms going back, then up out of it
        // onto the toes as the arms come through.
        let load = take.rise(0.55, 0.84) * (1 - take.rise(0.84, Tuck.launch - 0.02))
        let drive = take.rise(0.8, Tuck.launch) * (1 - (flying ? ease((s - 0.7) / 0.3) : t > land ? 1 : 0))
        let tuck = flying ? ease((s - 0.06) / 0.24) * (1 - ease((s - 0.58) / 0.26)) : 0
        // Down deep as the feet meet the ground, a little too far, and up.
        let deep = give(t - land + 0.02) * (1 - take.rise(land + 0.4, land + 0.85))
        let cheer = take.rise(land + 0.72, land + 1.0) * (1 - take.rise(2.85, 3.2))
        let bob = cheer * 0.5 * (1 - cos(2 * .pi * (t - land - 0.72) / 0.42))

        var st = Stance()
        st.hips = V(-0.035 * load - 0.03 * deep, -0.13 * load + 0.035 * drive - 0.075 * tuck - 0.16 * deep - 0.012 * bob, 0)
        st.lean = 0.45 * load - 0.1 * drive + 0.62 * tuck + 0.42 * deep - 0.05 * cheer
        st.splay = 0.25 * load + 0.3 * tuck + 0.35 * deep
        // On the toes as he leaves the ground and pointed in the air; flat
        // again for the landing.
        let toes = 0.55 * drive + 1.0 * tuck
        st.nearHeel = toes + 0.12 * bob
        st.farHeel = toes + 0.12 * bob
        // In the tuck the ankles come up under him, close to the seat.
        if tuck > 0.001 {
            // A raised heel carries the ankle forward and up about the ball
            // of the foot (see `stand`); that is taken off again here.
            let tread = V(0.122, -0.081, 0)
            let lifted = tread - rz(-toes * w) * tread
            let hipN = sk.origin(.thighL) + st.hips, hipF = sk.origin(.thighR) + st.hips
            st.near = (hipN + Tuck.ankle - sk.origin(.footL) - lifted) * tuck
            st.far = (hipF + Tuck.ankle * V(1, 1, -1) + V(-0.012, -0.008, 0) - sk.origin(.footR) - lifted) * tuck
        }
        stand(&sk, st, w)

        // The head: round at the viewer, then up and back for the ground
        // behind as he goes over, and up again on landing.
        let over = flying ? sin(.pi * s) : 0
        let nod = -0.18 * load + 0.22 * drive + 0.25 * over - 0.15 * tuck - 0.25 * deep + 0.18 * cheer
        sk.swivel(.head, ry(-0.8 * sk.toViewer.z * (glance + 0.9 * cheer) * w) * rz(nod * w))

        // The arms, as one angle about each shoulder, each part going on
        // from wherever the last left them.
        for near in [true, false] {
            let side: Float = near ? 1 : -1
            var p = swung(sk, near: near)
            p = toward(p, (2.95, 0.31, 0.02), take.rise(0.15, 0.5))
            p = toward(p, (-0.85, 0.3, 0.06), take.rise(0.52, 0.82))
            p = toward(p, (2.85, 0.315, 0.03), take.rise(0.82, Tuck.launch + 0.02))
            // Round the shins at the top.
            let hold = flying ? ease((s - 0.05) / 0.22) * (1 - ease((s - 0.56) / 0.2)) : 0
            var shin = V.zero, front = V(1, 0, 0), along = V(0, -1, 0)
            if hold > 0.001 {
                let hip = sk.origin(near ? .thighL : .thighR), knee = sk.origin(near ? .calfL : .calfR)
                let ankle = sk.origin(near ? .footL : .footR)
                along = simd_normalize(ankle - knee)
                let thigh = knee - hip
                front = simd_normalize(thigh - simd_dot(thigh, along) * along)
                // The ball in the far hand goes between the hand and the shin.
                shin = mix3(knee, ankle, 0.3) + front * (near ? 0.045 : 0.1) + V(0, 0, side * 0.035)
                p = toward(p, swung(sk, near: near, shin), hold)
            }
            // Out in front as he opens, for the landing.
            let open = flying ? ease((s - 0.55) / 0.3) : t > land ? 1 : 0
            p = toward(p, (1.45, 0.3, 0.09), open)
            p = toward(p, (0.2, 0.3, 0.03), take.rise(land + 0.4, land + 0.8))
            // The ball up over his head; the other fist up beside it.
            p = toward(p, near ? (2.35, 0.22, 0.1) : (2.9, 0.315, 0.04), cheer)
            p.angle += (near ? 0.12 : 0.06) * bob
            swing(&sk, near: near, p, w)
            if hold > 0.001 {
                // The palm on the shin and the fingers round it.
                let wrist = sk.origin(near ? .handL : .handR)
                arm(&sk, near: near, wrist: wrist, elbow: V(-0.2, -0.4, side), fingers: along - front * 0.4,
                    palm: -front, w * hold)
            }
        }
        palmBall(&sk, w, axis: right3, laces: front3)
        let swingHands = take.span(0.2, Tuck.launch + 0.05, soft: 0.2)
        grips.near = Grip.loose.toward(.open, w * swingHands).toward(.hold, w * tuck).toward(.fist, w * cheer)

        // Up, and right round backwards about the middle of him. Taken away
        // while he is in the air, he is brought upright the shorter way from
        // wherever he was when that began.
        var round = tuckRound(t - lettingGo(take.w, quickly: m.air > 0.002))
        if round > 0.5 { round -= 1 }
        sk.moveAll(by: V(0, height * w, 0), turn: rz(2 * .pi * round * take.w), about: Tuck.middle)
    }
}
