import LoopCore
import simd

/// The football player's dances beyond the touchdown dance in
/// Football.swift: one file each in this folder, all using the body
/// helpers there (`stand`, `arm`, `place`, `look`, `Grip`…). The list of
/// them, with how long each lasts and how much room it needs, is in
/// LoopCore/Antics/Football.swift.
///
/// Each is given its turn and the motion it is part of. `take.w` is how
/// much of the body the turn has: blend every change to the pose by it.
/// Axes are the body's own: x ahead, y up, z to the near side, in body
/// heights from the ground. The near arm is `armL`/`handL`, the far arm
/// `armR`/`handR`, which carries the ball unless the dance moves it.
extension FootballCast {
    func routine(_ sk: inout Skeleton, _ take: Take, _ grips: inout Grips, _ m: LiveMotion) {
        switch take.name {
        case "griddy": griddy(&sk, take, &grips, m)
        case "dougie": dougie(&sk, take, &grips, m)
        case "backflip": backflip(&sk, take, &grips, m)
        case "cartwheel": cartwheel(&sk, take, &grips, m)
        case "dab": dab(&sk, take, &grips, m)
        case "floss": floss(&sk, take, &grips, m)
        case "ickey": ickey(&sk, take, &grips, m)
        case "robot": robot(&sk, take, &grips, m)
        case "naenae": naenae(&sk, take, &grips, m)
        case "cabbage": cabbage(&sk, take, &grips, m)
        case "highstep": highstep(&sk, take, &grips, m)
        case "horse": horse(&sk, take, &grips, m)
        case "runningman": runningman(&sk, take, &grips, m)
        case "sprinkler": sprinkler(&sk, take, &grips, m)
        default: break
        }
    }

    /// The ball in the far hand, wherever the dance has put that hand, as
    /// the touchdown dance holds it: broadside, laces to whoever watches.
    func palmBall(_ sk: inout Skeleton, _ w: Float, axis: V = right3, laces: V = front3) {
        place(&sk, at: sk.point(.handR, V(0, -0.035, 0.062)), sk.turn(.handR) * ballTurn(axis, laces: laces), w)
    }

    /// The whole figure turned about the upright through the ground under
    /// its hips: a dance done to the front shown at three quarters, or a
    /// spin. Do it last, after every bone has been placed.
    func turnAll(_ sk: inout Skeleton, _ angle: Float, lift: Float = 0, shift: V = .zero) {
        let root = sk.origin(.pelvis)
        sk.moveAll(by: shift + V(0, lift, 0), turn: ry(angle), about: V(root.x, 0, root.z))
    }

    /// Where a beat of `seconds` is, counted from `start`: a sway from -1
    /// to 1 and back each two beats, and a bounce that bottoms out on
    /// every beat.
    func groove(_ t: Float, beat seconds: Float, from start: Float = 0) -> (sway: Float, bounce: Float) {
        let b = (t - start) / seconds
        return (sin(.pi * b), 0.5 - 0.5 * cos(2 * .pi * b))
    }
}
