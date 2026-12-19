import LoopCore
import simd

// MARK: Cartwheels

/// Facing whoever watches: arms up, a lunge to one side, over on one hand
/// with the ball tucked in the other arm, legs wide over the top, and down
/// foot after foot. A lob of the ball across to the other hand, and the
/// same back the other way to where he began; arms up, the ball back in
/// its usual hand, and the feet stepped in.
extension FootballCast {
    private enum Wheel {
        /// How far the hips go each time, sideways, in body heights.
        static let travel: Float = 0.7
        /// When each begins: the lunge, then over between `over.from` and `over.to` after it.
        static let starts: [Float] = [0.3, 2.2]
        static let lunge: Float = 0.24
        static let over: (from: Float, to: Float) = (0.2, 1.0)
        /// The legs apart in the air, each this far from straight down.
        static let spread: Float = 0.52, leg: Float = 0.44
        /// The arms in a Y, each this far out from straight up.
        static let y: Float = 0.36
        /// The ball lobbed from one hand to the other.
        static let release: Float = 1.68, flight: Float = 0.34
        static let ankle: Float = 0.082, palm: Float = 0.052
        /// The feet stepped back in at the end.
        static let home: (near: Float, far: Float) = (3.62, 3.78)
    }

    /// One cartwheel: which way (+1 to the near side), when, from where.
    private struct Wheeling {
        let way: Float, start: Float, from: Float

        /// How far round, from 0 to 1: slow tipping in, quick over the top,
        /// slow coming down.
        func round(_ t: Float) -> Float {
            let x = sat((t - start - Wheel.over.from) / (Wheel.over.to - Wheel.over.from))
            return x - 0.42 * sin(2 * .pi * x) / (2 * .pi)
        }
        func lunged(_ t: Float) -> Float { ease((t - start) / Wheel.lunge) }
        /// The hips: down into the lunge, up over the hand, a give as he
        /// lands, and across by `travel`.
        func shift(_ t: Float) -> V {
            let u = round(t), l = lunged(t)
            let after = t - start - Wheel.over.to + 0.06
            let give = after > 0 ? 0.045 * sin(.pi * sat(after / 0.42)) : 0
            let up = sin(.pi * u)
            return V(
                0, -0.045 * l * (1 - ease(u / 0.25)) + 0.075 * up * up - give,
                from + way * Wheel.travel * (0.14 * l + 0.86 * u))
        }
        /// The same partway round, with the lunge done and no landing yet.
        func shift(round u: Float) -> V {
            let up = sin(.pi * u)
            return V(0, 0.075 * up * up, from + way * Wheel.travel * (0.14 + 0.86 * u))
        }
        func turn(_ u: Float) -> Rotation { rx(2 * .pi * way * u) }
    }

    func cartwheel(_ sk: inout Skeleton, _ take: Take, _ grips: inout Grips, _ m: LiveMotion) {
        let t = take.t
        let w = take.w * (1 - take.rise(4.25, 4.6))
        let wheels = [
            Wheeling(way: 1, start: Wheel.starts[0], from: 0),
            Wheeling(way: -1, start: Wheel.starts[1], from: Wheel.travel),
        ]
        func wheel(_ at: Float) -> Wheeling { at < Wheel.starts[1] ? wheels[0] : wheels[1] }
        let now = wheel(t)
        let u = now.round(t)
        let first = t < Wheel.starts[1]

        // How the figure as a whole is turned and moved, as it will be once
        // every bone is placed. Taken away part way over, he comes upright
        // the shorter way from where he was.
        let middle = sk.origin(.pelvis)
        let then = t - lettingGo(take.w, quickly: m.air > 0.002)
        var r = wheel(then).round(then)
        if r > 0.5 { r -= 1 }
        let turned = rx(2 * .pi * wheel(then).way * r * take.w)
        let moved = now.shift(t) * w
        /// A place on the ground, in the body's axes before it is turned and moved.
        func body(_ p: V) -> V { middle + turned.transpose * (p - middle - moved) }
        /// Where a place in the body's axes will be, partway round one cartwheel.
        func ground(_ p: V, _ c: Wheeling, _ u: Float) -> V { middle + c.turn(u) * (p - middle) + c.shift(round: u) }

        // What the rig gave: the feet, the hands and the ball as he carries it.
        let rest = [sk.origin(.footL), sk.origin(.footR)]
        let feet = [sk.turn(.footL), sk.turn(.footR)]
        let hips = [sk.origin(.thighL), sk.origin(.thighR)]
        let shoulders = [sk.origin(.armL), sk.origin(.armR)]
        let carried = sk.origin(.handR), carriedTurn = sk.turn(.handR)
        let ballAt = sk.origin(.ball), ballTurned = sk.turn(.ball)
        // The ball in the far hand as the rig holds it, and the same mirrored in the near.
        let inHand = carriedTurn.transpose * (ballAt - carried), inHandTurn = carriedTurn.transpose * ballTurned
        let mirror = Rotation(diagonal: V(1, 1, -1))
        let fingersR = -(carriedTurn * up3), palmR = carriedTurn * front3
        let fingersL = mirror * fingersR, palmL = mirror * palmR
        let carriedL = mirror * carried
        let turnL = grasp(fingersL, palm: palmL, near: true)
        let inHandL = turnL.transpose * (mirror * ballAt - carriedL)
        let inHandTurnL = turnL.transpose * (mirror * ballTurned * mirror)

        // MARK: The feet

        /// Each leg in the air: out to its own side, the toes pointed.
        func star(_ i: Int) -> V {
            let side: Float = i == 0 ? 1 : -1
            return hips[i] + V(rest[i].x - hips[i].x, -Wheel.leg * cos(Wheel.spread), side * Wheel.leg * sin(Wheel.spread))
        }
        func down(_ p: V, x: Float) -> V { V(x, Wheel.ankle, p.z) }
        // Where each foot comes down, from where the leg is as it gets there.
        let lands: [[V]] = (0..<2).map { c in
            (0..<2).map { i in
                let leads = (c == 0) == (i == 0)
                return down(ground(star(i), wheels[c], leads ? 0.985 : 0.9), x: rest[i].x)
            }
        }
        let lunges = [
            V(rest[0].x, Wheel.ankle, 0.25), V(rest[1].x, Wheel.ankle, Wheel.travel - 0.25),
        ]
        /// A step from one place to another, lifted on the way.
        func step(_ a: V, _ b: V, _ from: Float, _ to: Float) -> V {
            let k = (t - from) / (to - from)
            return mix3(a, b, ease(k)) + V(0, 0.055 * sin(.pi * sat(k)), 0)
        }
        /// The place each foot is held to, and how firmly: 0 is in the air.
        func plan(_ i: Int) -> (spot: V, held: Float, flat: Float) {
            let c1 = wheels[0], c2 = wheels[1]
            let u1 = c1.round(t), u2 = c2.round(t)
            func off(_ u: Float, _ a: Float) -> Float { 1 - ease((u - a) / 0.07) }
            func on(_ u: Float, _ a: Float, _ b: Float) -> Float { ease((u - a) / (b - a)) }
            // The foot comes flat a little before it reaches the ground.
            func flat(_ u: Float, _ a: Float) -> Float { ease((u - a + 0.13) / 0.11) }
            if i == 0 {
                // The near foot leads the first and trails the second.
                if t < c1.start + Wheel.lunge { return (step(rest[0], lunges[0], c1.start, c1.start + 0.22), 1, 1) }
                if t < c1.start + Wheel.over.to + 0.02 {
                    return u1 < 0.5 ? (lunges[0], off(u1, 0.15), off(u1, 0.15)) : (lands[0][0], on(u1, 0.935, 0.985), flat(u1, 0.935))
                }
                if t < c2.start + Wheel.over.from + 0.1 { return (lands[0][0], off(u2, 0.03), off(u2, 0.03)) }
                if t < c2.start + Wheel.over.to + 0.02 {
                    return u2 < 0.5 ? (lands[0][0], off(u2, 0.03), off(u2, 0.03)) : (lands[1][0], on(u2, 0.85, 0.9), flat(u2, 0.85))
                }
                return (step(lands[1][0], rest[0], Wheel.home.near, Wheel.home.near + 0.22), 1, 1)
            }
            // The far foot trails the first and leads the second.
            if t < c1.start + Wheel.over.to + 0.02 {
                return u1 < 0.5 ? (rest[1], off(u1, 0.03), off(u1, 0.03)) : (lands[0][1], on(u1, 0.85, 0.9), flat(u1, 0.85))
            }
            if t < c2.start + Wheel.lunge { return (step(lands[0][1], lunges[1], c2.start, c2.start + 0.22), 1, 1) }
            if t < c2.start + Wheel.over.to + 0.02 {
                return u2 < 0.5 ? (lunges[1], off(u2, 0.15), off(u2, 0.15)) : (lands[1][1], on(u2, 0.935, 0.985), flat(u2, 0.935))
            }
            return (step(lands[1][1], rest[1], Wheel.home.far, Wheel.home.far + 0.22), 1, 1)
        }
        var s = Stance()
        var held: [Float] = [1, 1], flats: [Float] = [1, 1]
        for i in 0..<2 {
            let p = plan(i)
            held[i] = p.held
            flats[i] = p.flat
            let target = mix3(star(i), body(p.spot), p.held)
            if i == 0 { s.near = target - rest[0] } else { s.far = target - rest[1] }
        }
        s.splay = 0.2
        stand(&sk, s, w)
        // Flat on the ground when they are on it, whichever way he is turned;
        // pointed in the air.
        for (i, foot) in [Bone.footL, .footR].enumerated() {
            let flat = turned.transpose * feet[i], pointed = rz(-0.95) * feet[i]
            sk.put(foot, at: sk.origin(foot), rot: slerp(sk.turn(foot), slerp(pointed, flat, flats[i]), w))
        }

        // MARK: The arms

        /// Up and out in a Y.
        func y(_ i: Int) -> V {
            let side: Float = i == 0 ? 1 : -1
            return shoulders[i] + V(0.02, 0.31 * cos(Wheel.y), side * 0.31 * sin(Wheel.y))
        }
        /// The leading hand on the ground, and how firmly.
        func hand(_ c: Wheeling, _ i: Int) -> (at: V, held: Float) {
            let u = c.round(t)
            let spot = ground(y(i), c, 0.42)
            let held = ease((u - 0.26) / 0.07) * (1 - ease((u - 0.58) / 0.08))
            return (body(V(spot.x, Wheel.palm, spot.z)), held)
        }
        struct Reach { var at: V, fingers: V, palm: V }
        func toward(_ a: Reach, _ b: Reach, _ k: Float) -> Reach {
            Reach(at: mix3(a.at, b.at, k), fingers: mix3(a.fingers, b.fingers, k), palm: mix3(a.palm, b.palm, k))
        }
        func up(_ i: Int) -> Reach {
            let side: Float = i == 0 ? 1 : -1
            return Reach(at: y(i), fingers: V(0, cos(Wheel.y), side * sin(Wheel.y)), palm: V(0.5, 0, -side))
        }
        func flat(_ c: Wheeling, _ i: Int) -> (Reach, Float) {
            let h = hand(c, i)
            let fingers = turned.transpose * simd_normalize(V(0.35, 0, c.way)), palm = turned.transpose * V(0, -1, 0)
            return (Reach(at: h.at, fingers: fingers, palm: palm), h.held)
        }

        // The ball's way across, from the far hand low in front to the near.
        let lobbed = Reach(at: carried + V(0.05, -0.09, 0.03), fingers: fingersR, palm: palmR)
        let thrownFrom = lobbed.at + carriedTurn * inHand
        let caughtAt = mirror * ballAt
        let lob = Flight(
            from: thrownFrom,
            velocity: (caughtAt - thrownFrom) / Wheel.flight + V(0, 0.5 * Flight.gravity * Wheel.flight, 0),
            start: Wheel.release)
        let caught = Wheel.release + Wheel.flight

        // The near arm: up for the first, onto the ground, round to catch,
        // holding the ball through the second, up with it, and back.
        let carryL = Reach(at: carriedL, fingers: fingersL, palm: palmL)
        var near = Reach(at: sk.origin(.handL), fingers: -(sk.turn(.handL) * up3), palm: -(sk.turn(.handL) * front3))
        near = toward(near, up(0), take.rise(0.05, 0.3))
        let plantedL = flat(wheels[0], 0)
        near = toward(near, plantedL.0, first ? plantedL.1 : 0)
        near = toward(near, Reach(at: carriedL + V(0.03, -0.02, 0.02), fingers: fingersL, palm: palmL), take.rise(1.35, 1.6))
        near = toward(near, carryL, take.rise(caught - 0.05, caught + 0.1))
        let cheer = take.rise(3.3, 3.58) * (1 - take.rise(3.72, 3.95))
        near = toward(near, up(0), cheer)
        // The ball across into the far hand again, the near hand with it.
        let across = take.rise(3.95, 4.18)
        let handed = mix3(mirror * ballAt, ballAt, across)
        near = toward(near, Reach(at: handed - turnL * inHandL + V(0, 0, 0.02), fingers: fingersL, palm: palmL), take.rise(3.9, 4.0))
        near = toward(near, Reach(at: sk.origin(.handL), fingers: -(sk.turn(.handL) * up3), palm: -(sk.turn(.handL) * front3)),
                      take.rise(4.15, 4.45))
        arm(&sk, near: true, wrist: near.at, elbow: V(-0.4, -0.3, 1), fingers: near.fingers, palm: near.palm, w)

        // The far arm: the ball up, then tucked in for the first, lobbed
        // across, up for the second, onto the ground, and down to carry.
        let carryR = Reach(at: carried, fingers: fingersR, palm: palmR)
        var far = carryR
        far = toward(far, up(1), take.rise(0.05, 0.3) * (1 - take.rise(0.32, 0.55)))
        far = toward(far, lobbed, take.rise(1.4, Wheel.release - 0.04))
        far = toward(far, Reach(at: lobbed.at + V(0.08, 0.12, 0.08), fingers: V(0.3, 0.5, 1), palm: V(0, 1, 0)),
                     take.rise(Wheel.release - 0.04, Wheel.release + 0.12))
        far = toward(far, up(1), take.rise(1.88, 2.25))
        let plantedR = flat(wheels[1], 1)
        far = toward(far, plantedR.0, first ? 0 : plantedR.1)
        far = toward(far, carryR, take.rise(3.75, 4.05))
        arm(&sk, near: false, wrist: far.at, elbow: V(-0.4, -0.3, -1), fingers: far.fingers, palm: far.palm, w)

        // MARK: The ball

        let ball: V, ballTurn: Rotation
        if t < Wheel.release {
            ball = sk.origin(.handR) + sk.turn(.handR) * inHand
            ballTurn = sk.turn(.handR) * inHandTurn
        } else if t < caught {
            ball = lob.at(t)
            // End over end on its way, and round to how the other hand takes it.
            let k = (t - Wheel.release) / Wheel.flight
            ballTurn = slerp(carriedTurn * inHandTurn, mirror * ballTurned * mirror, ease(k)) * rz(2 * .pi * ease(k))
        } else if t < 3.95 {
            ball = sk.origin(.handL) + sk.turn(.handL) * inHandL
            ballTurn = sk.turn(.handL) * inHandTurnL
        } else {
            ball = handed
            ballTurn = slerp(mirror * ballTurned * mirror, ballTurned, across)
        }
        place(&sk, at: ball, ballTurn, w)
        let lobbing = take.span(Wheel.release - 0.3, caught + 0.15, soft: 0.12)
        look(&sk, at: ball, 0.7 * lobbing * w, most: 0.6)

        let flatL = first ? plantedL.1 : 0, flatR = first ? 0 : plantedR.1
        grips.near = Grip.loose.toward(.open, w * take.rise(0.05, 0.3)).toward(.hold, w * take.rise(caught - 0.04, caught + 0.04))
            .toward(.open, w * flatL).toward(.loose, w * take.rise(4.15, 4.4))
        grips.far = Grip.hold.toward(.open, w * take.span(Wheel.release - 0.02, 3.8, soft: 0.06)).toward(.open, w * flatR)

        sk.moveAll(by: moved, turn: turned, about: middle)
    }
}
