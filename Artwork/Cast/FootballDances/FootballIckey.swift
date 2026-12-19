import LoopCore
import simd

/// The Ickey Shuffle, to whoever watches: the ball held out on the palm,
/// three hopping steps to one side and three back, three hops on the spot,
/// the ball spiked into the ground (it comes back up and he catches it),
/// and a finger twirled over his head.
extension FootballCast {
    func ickey(_ sk: inout Skeleton, _ take: Take, _ grips: inout Grips, _ m: LiveMotion) {
        typealias Shuffle = IckeyShuffle
        let t = take.t
        let end = take.length - 0.4
        let w = take.w * take.rise(0.05, 0.4) * (1 - take.rise(end - 0.3, end))
        guard w > 0.001 else { return }
        let way: Float = take.seed < 0.5 ? 1 : -1
        let g = Flight.gravity

        // MARK: The steps
        // Which step this is, which way it goes and how far through it.
        var across: Float = 0, nearFoot = V.zero, farFoot = V.zero, bob: Float = 0, swing: Float = 0
        let stepping = t - Shuffle.first
        if stepping > 0, stepping < 6 * Shuffle.step {
            let k = min(5, Int(stepping / Shuffle.step))
            let p = stepping / Shuffle.step - Float(k)
            let d: Float = k < 3 ? way : -way
            let before = Shuffle.stride * way * Float(k <= 3 ? k : 6 - k)
            across = before + Shuffle.stride * d * ease(p)
            // The foot on the side it goes to leads; the other closes up to it.
            let lead = ease(p / 0.5), trail = ease((p - 0.42) / 0.5)
            let leadLift = 0.065 * sin(.pi * sat(p / 0.5)), trailLift = 0.045 * sin(.pi * sat((p - 0.42) / 0.5))
            let leadAt = before + Shuffle.stride * d * lead, trailAt = before + Shuffle.stride * d * trail
            let nearLeads = d > 0
            nearFoot = V(0, nearLeads ? leadLift : trailLift, (nearLeads ? leadAt : trailAt) - across)
            farFoot = V(0, nearLeads ? trailLift : leadLift, (nearLeads ? trailAt : leadAt) - across)
            bob = sin(.pi * p)
            swing = sin(2 * .pi * p)
        }
        let shuffling = take.span(Shuffle.first - 0.05, Shuffle.first + 6 * Shuffle.step + 0.05, soft: 0.2)

        // MARK: The hops
        var lift: Float = 0, crouch: Float = 0, tucked: Float = 0
        for k in 0..<3 {
            let off = Shuffle.hops + Float(k) * Shuffle.hop
            let a = t - off
            if a > 0, a < Shuffle.air {
                let v = g * Shuffle.air / 2
                lift = v * a - 0.5 * g * a * a
                tucked = sin(.pi * a / Shuffle.air)
            }
            crouch += pulse(t, off - 0.1, 0.08, 0.06) + pulse(t, off + Shuffle.air - 0.02, 0.05, 0.12)
        }
        crouch = min(1, crouch)

        // MARK: The spike, the bounce and the catch
        let held = V(0.27, 0.6, -0.19)
        let top = V(0.03, 1.0, -0.17), release = V(0.31, 0.52, -0.08)
        let slam = Flight(from: release, velocity: V(0.7, -6.4, 0.02), start: Shuffle.release)
        let hit = slam.down(to: 0.055)
        let ground = slam.at(hit)
        let up = Flight(from: ground, velocity: V(-0.22, 4.3, 0.01), start: hit)
        let caught = up.down(to: 0.66)
        let got = up.at(caught)
        let tucked2 = V(0.2, 0.6, -0.13)
        let windUp = take.rise(Shuffle.wind, Shuffle.release - 0.14)
        let throwDown = take.rise(Shuffle.release - 0.14, Shuffle.release)
        // In the hand: out on the palm, up behind the shoulder, down hard.
        let inHand = track(t, [
            (Shuffle.wind, held), (Shuffle.release - 0.14, top), (Shuffle.release, release),
        ])
        let after = track(t, [(caught, got), (caught + 0.12, got + V(0.01, -0.05, 0)), (caught + 0.5, tucked2)])
        let ball: V
        if t < Shuffle.release {
            ball = inHand
        } else if t < hit {
            ball = slam.at(t)
        } else if t < caught {
            ball = up.at(t)
        } else {
            ball = after
        }
        // End over end from the slam until it is caught, then square in the hands.
        let a1 = 1.2 - 10 * (hit - Shuffle.release), a2 = a1 - 17 * (caught - hit)
        let nose: Float
        if t < Shuffle.release {
            nose = 1.2 * throwDown
        } else if t < hit {
            nose = 1.2 - 10 * (t - Shuffle.release)
        } else if t < caught {
            nose = a1 - 17 * (t - hit)
        } else {
            nose = mixf(a2, (a2 / (2 * .pi)).rounded() * 2 * .pi, ease((t - caught) / 0.3))
        }
        let flat = ballTurn(front3, laces: up3), pointed = rz(nose) * ballTurn(right3)
        let spun = take.rise(Shuffle.wind + 0.05, Shuffle.release - 0.1) * (1 - take.rise(caught + 0.15, caught + 0.5))
        let turn = slerp(flat, pointed, spun)
        let crunch = take.rise(Shuffle.release - 0.16, Shuffle.release) * (1 - take.rise(hit + 0.05, caught - 0.1))
        let reach = take.rise(hit + 0.02, caught - 0.04) * (1 - take.rise(caught + 0.25, caught + 0.55))

        // MARK: The finger
        let twirl = take.rise(caught + 0.2, caught + 0.45) * (1 - take.rise(end - 0.45, end - 0.15))
        let round = 2 * .pi * 2.6 * (t - caught)

        // MARK: The body
        let ready = take.rise(0.05, 0.4)
        var s = Stance()
        s.near = V(0.0, 0, 0.09) - (sk.origin(.footL) - V(0, sk.origin(.footL).y, 0)) + nearFoot
        s.far = V(0.0, 0, -0.09) - (sk.origin(.footR) - V(0, sk.origin(.footR).y, 0)) + farFoot
        s.hips = V(
            0.02 * crunch, -0.04 * ready - 0.025 * shuffling * (1 - bob) - 0.06 * crouch - 0.09 * crunch,
            -0.012 * shuffling * swing)
        s.lean = 0.07 * ready + 0.05 * crouch + 0.45 * crunch - 0.04 * twirl
        s.tilt = 0.04 * shuffling * swing
        s.twist = 0.12 * windUp * (1 - throwDown) - 0.1 * crunch
        s.nearHeel = 0.5 * tucked + 0.25 * windUp * (1 - throwDown)
        s.farHeel = 0.5 * tucked + 0.25 * windUp * (1 - throwDown)
        s.splay = 0.25
        stand(&sk, s, w)
        let watching = max(crunch, reach)
        look(&sk, at: ball, w * watching * 0.8, most: 0.6)
        sk.swivel(.head, rz((0.08 * bob * shuffling - 0.08 * crouch + 0.22 * twirl) * w * (1 - watching)))

        // MARK: The arms
        let sf = sk.origin(.armR)
        // The far hand under the ball while it has it; open after.
        let k = throwDown
        let up3d = V(0, 1, 0)
        let ffOut = V(1, 0.15, 0), pfOut = up3d
        let ffTop = V(0.1, 1, 0), pfTop = V(1, 0.15, 0)
        let ffDown = V(0.9, -0.4, 0), pfDown = V(-0.4, -0.9, 0)
        var ff = simd_normalize(mix3(ffOut, ffTop, windUp)), pf = simd_normalize(mix3(pfOut, pfTop, windUp))
        ff = simd_normalize(mix3(ff, ffDown, k))
        pf = simd_normalize(mix3(pf, pfDown, k))
        let inHandWeight = t < Shuffle.release ? Float(1) : 1 - take.rise(Shuffle.release, Shuffle.release + 0.12)
        arm(
            &sk, near: false, wrist: wrist(for: inHand, fingers: ff, palm: pf), elbow: V(-0.5, -0.4, -1), fingers: ff,
            palm: pf, w * inHandWeight)
        // Flung out a little as it goes down, then both hands in for it.
        let free = 1 - inHandWeight
        arm(&sk, near: false, wrist: sf + V(0.12, -0.24, -0.08), elbow: V(-0.4, -0.5, -1), w * free * (1 - reach))
        let sn = sk.origin(.armL)
        // The near fist pumps with the steps and balances the throw.
        let pumping = sn + V(0.13, -0.2 + 0.05 * swing * shuffling, 0.09)
        arm(&sk, near: true, wrist: pumping, elbow: V(-0.6, -0.5, 1), w)
        arm(&sk, near: true, wrist: sn + V(0.1, -0.12, 0.16), elbow: V(-0.4, -0.2, 1), w * crunch)
        for near in [true, false] {
            let side: Float = near ? 1 : -1
            let fingers = V(0.9, 0.2, 0), palm = V(0, 0.15, -side)
            let at = ball + V(0, 0, 0.05 * side)
            arm(
                &sk, near: near, wrist: wrist(for: at, fingers: fingers, palm: palm), elbow: V(-0.4, -0.6, side),
                fingers: fingers, palm: palm, w * reach)
        }
        // After the catch the ball goes to the far hand by the chest, and
        // the near hand goes up with one finger to twirl.
        let keep = take.rise(caught + 0.2, caught + 0.5)
        let fk = V(1, 0.1, 0), pk = up3d
        arm(
            &sk, near: false, wrist: wrist(for: after, fingers: fk, palm: pk), elbow: V(-0.5, -0.6, -1), fingers: fk,
            palm: pk, w * keep)
        let overhead = sn + V(0.04 + 0.035 * cos(round), 0.3, 0.03 + 0.035 * sin(round))
        arm(&sk, near: true, wrist: overhead, elbow: V(0.1, -0.3, 1), fingers: up3d, palm: V(1, 0, 0), w * twirl)

        place(&sk, at: ball, turn, w)
        grips.far = Grip.hold.toward(.open, w * free * (1 - reach)).toward(.hold, w * reach)
        grips.near = Grip.loose.toward(.fist, w * shuffling).toward(.open, w * reach * (1 - keep))
            .toward(.point, w * twirl)

        // Along the floor, the whole figure, shuffle by shuffle; up for each hop.
        turnAll(&sk, 0, lift: lift * w, shift: V(0, 0, across * w))
    }
}

/// The Ickey Shuffle's timing, in seconds from the start of the turn.
private enum IckeyShuffle {
    /// The first of the six steps, how long each is and how far it goes.
    static let first: Float = 0.45, step: Float = 0.34, stride: Float = 0.14
    /// The first of three hops, one every `hop`, each `air` off the ground.
    static let hops: Float = 2.58, hop: Float = 0.28, air: Float = 0.17
    /// The ball goes up behind the shoulder and is let go of going down.
    static let wind: Float = 3.32, release: Float = 3.64
}
