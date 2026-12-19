import LoopCore
import Foundation
import simd

/// A periodic contact constraint, not a list of poses. In the planted
/// part of the cycle the paw travels backwards at exactly ground speed.
/// On release it follows a zero-height, tangent-continuous recovery arc.
struct Footfall {
    let offset: Float, height: Float, toe: Float, airborne: Float
    /// Blend the two physical foot paths. Sliding the phase itself can
    /// traverse most of a stride in a single frame after a sudden stop.
    init(from a: Footfall, to b: Footfall, amount f: Float) {
        offset = mixf(a.offset, b.offset, f)
        height = mixf(a.height, b.height, f)
        toe = mixf(a.toe, b.toe, f)
        airborne = mixf(a.airborne, b.airborne, f)
    }
    init(_ cycles: Float, duty: Float, span: Float, rise: Float) {
        let phase = cycles - floor(cycles)
        if phase < duty {
            offset = (duty / 2 - phase) * span
            height = 0; toe = 0; airborne = 0
        } else {
            let u = (phase - duty) / (1 - duty)
            let hump = sin(u * Float.pi)
            offset = span * (-duty / 2 - (1 - duty) * u + ease(u))
            height = rise * hump * hump
            toe = -sin(2 * u * Float.pi) * hump
            airborne = hump
        }
    }
}
/// A shoe does not leave or meet the ground flat. `push` is how far it has
/// rolled onto its toes around lift-off, `strike` how far the toes are still
/// raised as the heel arrives. Both pass through contact without a corner.
struct FootRoll {
    let push: Float, strike: Float
    init(_ cycles: Float, duty: Float) {
        let phase = cycles - floor(cycles)
        if phase < duty {
            let u = phase / duty
            push = ease((u - 0.52) / 0.48)
            strike = 1 - ease(u / 0.16)
        } else {
            let u = (phase - duty) / (1 - duty)
            push = 1 - ease(u / 0.42)
            strike = ease((u - 0.58) / 0.42)
        }
    }
    init(from a: FootRoll, to b: FootRoll, amount f: Float) {
        push = mixf(a.push, b.push, f)
        strike = mixf(a.strike, b.strike, f)
    }
}
/// Quantities shared by bipeds, quadrupeds, birds and crawling infants.
struct Drive {
    var t, phase, cycles, run, pace, air, grip, load, gaze, lean, wobble, tired, look, dtail, reach: Float
    var hand, other: UV
    var sit, touch: Float
    var aim: UV
    var lift, flutter, stance, headLead, breathOffset, lead: Float
    /// Which way the figure faces across the screen: 1 to the right, -1
    /// to the left, 0 straight at the viewer.
    var facing: Float = 1
    init(_ m: LiveMotion, run speed: Float) {
        t = Float(m.seconds)
        cycles = Float(m.stride.truncatingRemainder(dividingBy: 1024))
        phase = cycles * 2 * Float.pi
        pace = Float(m.pace)
        run = sat(Float(m.speed) / speed)
        grip = Float(m.grip)
        air = Float(m.air) * (1 - grip)
        load = Float(m.load)
        gaze = Float(m.gaze)
        lean = Float(m.lean)
        wobble = Float(m.wobble)
        tired = Float(m.tired)
        let side = min(1, max(-1, cos(Float(m.heading)) * 1.3))
        facing = side
        // A support can vanish under a seated figure. Release the hands
        // and hips as the flight solver takes over, also during a turn.
        let planted = (1 - air) * (1 - grip)
        sit = Float(m.sit) * planted
        aim = UV(Float(m.touchAt.x) * side, Float(m.touchAt.y))
        touch = Float(m.touch) * planted * ease((abs(side) - 0.22) / 0.78)
        hand = UV(Float(m.hand.x) * side, Float(m.hand.y))
        other = m.otherHand.map { UV(Float($0.x) * side, Float($0.y)) } ?? hand
        lift = Float(m.lift)
        flutter = Float(m.flutter) * 2 * Float.pi
        look = Float(m.alert)
        reach = Float(m.vertical)
        dtail = sin(1.7 * t + 0.62 * sin(0.76 * t))
        stance = Float(m.stance)
        lead = Float(m.lead)
        headLead = Float(m.headLead)
        breathOffset = Float(m.breathOffset)
    }
    var breath: Float { sin(t * 2.17 + breathOffset + 0.13 * sin(t * 0.89)) }
    var stretch: Float { tanh(reach * 0.34) }
    var yaw: Float { headLead + (0.04 + 0.17 * (1 - look)) * (0.53 + 0.47 * sin(t * 1.49)) }
}
