import Foundation
import simd
import LoopCore

extension Sculpture {
    /// A waddle alternates the planted foot, with the sternum tilted over
    /// it. The same joints are seen from above when the camera changes.
    mutating func bird(_ actor: DesktopActor, _ pose: PortraitPose, jump: Bool) {
        let penguin = actor == .penguin, duck = actor == .mallard, chick = actor == .chick
        let owl = actor == .owl, parrot = actor == .parrot, puffin = actor == .puffin
        let colors: [Int]
        switch actor {
        case .chick: colors = [0xFFD447, 0xFFB222, 0xFFF1A1, 0xFF7D27]
        case .mallard: colors = [0x078270, 0x90634C, 0xF8D8AB, 0xF8AD27]
        case .owl: colors = [0xB26C42, 0x704237, 0xFFE7BD, 0xDB6D29]
        case .parrot: colors = [0xF84B37, 0x1688A2, 0xFFC13C, 0xFECC61]
        case .puffin: colors = [0x253044, 0x1C2737, 0xFFFCF2, 0xFC6030]
        default: colors = [0x263B59, 0x233452, 0xFFFCF5, 0xFF9826]
        }
        let crown = tint(colors[0]), mantle = tint(colors[1]), down = tint(colors[2]), bill = tint(colors[3])
        let cream = tint(0xFFF7E8), dark = tint(0x20192B), gold = tint(0xFFBD34)
        let t = pose.t, walk = pose.motion == .travel, climb = pose.motion == .climb
        let held = pose.motion == .lift && !jump, sleep = pose.motion == .sleepy
        let happy = pose.motion == .delighted || pose.motion == .balance
        let above = pose.view == .floor && !held && !jump && !climb
        let u = Float(pose.tick) / 23
        func ease(_ start: Float, _ end: Float) -> Float {
            let x = max(0, min(1, (u - start) / (end - start)))
            return x * x * (3 - 2 * x)
        }
        // Finish an approaching jump in exactly the stance at the lip.
        // Feet in flight are 30 behind and 72 below the corner.
        let reach = jump && pose.motion == .reach ? ease(0.36, 1) : 0
        let latchWeight: Float = climb ? 1 - ease(0.28, 0.75) : reach
        let arc: Float = jump ? sin(u * .pi) : 0
        let swing: Float = walk ? sin(t) : 0
        let bob: Float = walk ? 3.2 * abs(swing) : (happy ? 4 : 1.1) * sin(t)
        let yaw: Float =
            climb ? .pi / 2 : (walk || jump ? 1.25 + (.pi / 2 - 1.25) * reach : (pose.motion == .reach ? 0.96 : 0.30))
        let tilt: Float = walk ? 0.13 * swing : (happy ? 0.1 * cos(t) : 0)
        let world = Frame3(.zero, above ? rx(.pi / 2) : ry(yaw))
        let rise: Float = climb ? -72 + 82 * ease(0.09, 0.75) - 10 * ease(0.75, 1) : 0
        let advance: Float = climb ? -29 + 12 * ease(0, 0.52) + 49 * ease(0.48, 1) : reach
        let leg: Float = penguin ? 35 : 29
        let base = V(0, rise + leg, advance)
        let perch: Float = pose.motion == .sit || sleep ? -4 : 0
        let hip = base + V(2.4 * swing, (climb ? 0 : bob) + perch + (held ? 17 : 0), 0)
        let pitch: Float =
            (duck ? 0.54 : 0.09) + (climb ? 0.55 * sin(.pi * u) : 0) + (sleep ? 0.26 : 0) - 0.21 * latchWeight
        let torso = world.child(hip, rz(tilt) * rx(pitch))
        let headNod: Float =
            above && (pose.motion == .lookUp || happy || pose.motion == .smile)
            ? -1.05 : (sleep ? 0.39 : (held || climb ? -0.24 : 0.044 * cos(t) * (1 - reach) - 0.24 * reach))
        let neck = hip + V(-tilt * 16, penguin ? 23 : (duck ? 15 : 22), duck ? 22 - 18 * latchWeight : 6 + pitch * 12)
        let face = world.child(neck, ry((walk ? -0.32 : 0) + Float(pose.glance) * 0.18) * rx(headNod) * rz(tilt * 0.53))
        let headR: Float = owl ? 25 : (duck ? 17 : (chick ? 22 : 20))
        unit = 100
        field = 166
        centerAnchor = above || climb || held
        focus = SIMD2(climb ? advance : 0, above ? 0 : rise + (held ? 48 : 40))

        // Flattened webbing, toes and ankles follow the weight transfer.
        for s: Float in [-1, 1] {
            let step = max(0, s * cos(t))
            var ankle = base + V(s * 10, -leg + 4, 6 + 13 * s * swing)
            if walk { ankle.y += step * 8 }
            if climb {
                let delay: Float = s < 0 ? 0 : 0.13
                let plant = ease(0.32 + delay, 0.78 + delay)
                ankle = V(
                    s * 10, min(4, rise + 4) + 10 * sin(.pi * plant),
                    min(-16, advance + 8) + 37 * plant + 16 * ease(0.9, 1))
                if plant > 0.95 { ankle.y = 4 }
            }
            if held { ankle += V(0, 9, 6 * s * cos(t)) }
            if jump { ankle.z += s * arc * 11 + 2 * reach }
            let heel = world.child(ankle, rx(held ? 0.7 : -0.26 * arc * s))
            span(world, hip + V(s * 10, -8, 0), ankle, 3.2, bill, .matte, to: 2.4)
            orb(heel, .zero, V(6.2, 3.6, 9.4), bill, .matte, round: 0.72)
            for i: Float in [-1, 0, 1] {
                orb(heel, V(i * 4, -0.9, 6), V(2.8, 2.3, 5.8), bill, .matte, rotation: ry(i * 0.24))
            }
        }
        // Tail fan and bib.
        for i: Float in [-1, 0, 1] {
            let tail = torso.child(V(i * 5, -4, -15), ry(i * 0.25) * rx(duck ? 0.65 : -0.37))
            orb(tail, .zero, V(6, 5, parrot ? 23 : 14), parrot && i == 0 ? gold : mantle, .cloth)
        }
        let chest: Float = penguin ? 30 : 24
        orb(
            torso, .zero, V(21, chest, 20), duck || parrot ? crown * 0.87 : mantle, .cloth, round: 0.9, taper: -0.1,
            shadow: 16)
        orb(torso, V(0, -3.4, 6.9), V(18.6, chest * 0.86, 15.3), down, .cloth, shadow: 8)
        if duck {
            orb(torso, .zero, V(21.2, 24.2, 20.3), mantle, .cloth)
            orb(torso, V(0, 14, 5), V(17.6, 6.0, 16.1), cream, .cloth)
        } else if owl {
            for i: Float in [-1, 0, 1] {
                for row: Float in [0, 1] {
                    orb(
                        torso, V(i * 8, -11 + row * 7, 21.5 - abs(i) * 1.6), V(2.0, 3.0, 1.1), crown, .cloth,
                        rotation: rz(i * 0.41))
                }
            }
        }
        for s: Float in [-1, 1] {
            let joint = hip + V(s * 18, 10, 0)
            var end = hip + V(s * 23, -14, -8 - swing * 8 * s)
            if jump || held || happy || pose.motion == .reach {
                let flap: Float = (jump ? arc : 1) * (0.5 - 0.5 * cos(2 * t))
                end = hip + V(s * 41, -3 + 29 * flap, pose.motion == .reach ? 39 : 7)
            }
            if climb {
                let latch = V(s * 14, 4, 4)
                end = blend(latch, end, ease(0.64, 0.98))
            } else if reach > 0 {
                end = blend(end, V(s * 14, 76, 34), reach)
            }
            let elbow = (joint + end) * 0.5 + V(3 * s, 4, 2)
            span(world, joint, elbow, 8.8, mantle, .cloth, to: 8, depth: 1.14, shadow: true)
            span(world, elbow, end, 8, mantle, .cloth, to: 4.5, shadow: true)
            if parrot || duck {
                let tip = blend(joint, end, 0.47) + V(s * 5, 0, 0)
                orb(world, tip, V(5.4, 8, 8), parrot ? gold : tint(0x2855BF), .cloth)
            }
        }

        orb(face, .zero, V(headR, headR * 0.95, headR), crown, .cloth, shadow: 15)
        if chick || parrot {
            for i: Float in [-1, 0, 1] {
                orb(
                    face, V(i * 4, headR - 0.5, -6), V(3.5, 8 - abs(i) * 2, 4), crown, .cloth,
                    rotation: rz(-i * 0.38) * rx(-0.5))
            }
        }
        for s: Float in [-1, 1] {
            if owl {
                orb(face, V(s * 17, 16, 0), V(7, 11, 8), mantle, .cloth, rotation: rz(-s * 0.45), taper: -0.60)
            }
            let eye = face.child(V(s * headR * 0.42, 0, headR * 0.85), ry(s * 0.37))
            if !duck && !chick {
                orb(eye, V(0, -2, -1), V(headR * 0.55, headR * 0.68, 4.8), cream, .cloth)
            }
            if owl { orb(eye, .zero, V(10, 10, 5), gold, .matte) }
            let r: Float = owl ? 7 : 4
            if sleep || (!jump && !climb && !walk && pose.tick == 18) {
                stroke(eye, V(-r, 0, 5), V(0, -3, 6), V(r, 0, 5), 0.9, dark, .matte)
            } else {
                orb(eye, V(0, 0, 4.4), V(r, r * 1.1, r * 0.67), dark, .gloss)
                orb(eye, V(-r * 0.31, r * 0.35, 4.4 + r * 0.63), V(repeating: r * 0.25), cream, .glint)
            }
            if chick || penguin {
                orb(eye, V(s * 3, -6, 3), V(3.6, 2.0, 1.5), tint(0xF69876), .matte)
            }
        }
        let beak = face.child(V(0, -4, headR + 1))
        let beakLength: Float = duck ? 13 : (puffin ? 12 : 7)
        let depth: Float = duck ? 3.4 : (puffin || parrot ? 9 : 4.2)
        orb(
            beak, V(0, -3, 2), V(6, depth * 0.65, beakLength), parrot ? dark : bill * 0.84, .matte,
            rotation: rx(happy ? 0.3 : 0.07))
        orb(beak, V(0, 0, 2), V(duck ? 8.8 : 7.1, depth, beakLength), bill, .matte, rotation: rx(parrot ? 0.32 : 0))
        if puffin { orb(beak, V(0, 0, -2), V(7.6, 9.3, 4), gold, .matte) }
        if penguin {
            orb(world, hip + V(0, 14, 0), V(21, 5, 20), tint(0xEC493D), .cloth, round: 0.42)
            span(world, hip + V(-9, 16, 17), hip + V(-13, -3, 20), 4.2, tint(0xEC493D), .cloth, depth: 0.62)
        }
    }
}
