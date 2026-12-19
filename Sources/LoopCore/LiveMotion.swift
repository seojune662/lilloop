import Foundation
import CoreGraphics

/// Match the 3D ball to its free-flight image when hands or boots take
/// control. The centre is relative to the soles, in body heights and
/// with the same world axes as a handhold.
package struct BallGather: Equatable, Sendable {
    package var center: CGPoint
    package var phase: CGFloat
    package let caught: Bool
    package var angle: CGFloat = 0
    package var roll: CGFloat = 0

    /// Once touched, draw the ball with the limbs in the same depth buffer.
    package var attached: Bool { caught || phase >= 0.41 }

    /// Leave the ball down until the fingers have closed around it.
    package static func lift(at phase: CGFloat) -> CGFloat {
        let u = min(1, max(0, (phase - 0.46) / 0.54))
        return u * u * (3 - 2 * u)
    }
}

/// Continuous inputs to the skeleton. Lengths and velocities are in body
/// lengths and seconds. A hand target, when present, is relative to the
/// soles, in world axes. No exposure number participates in locomotion.
package struct LiveMotion: Sendable, Equatable {
    /// The carried ball leaves the rig only during a world-space pass.
    package var hasLooseBall = false
    /// Fraction of the fetched toy visible between the corgi's jaws.
    package var fetched: CGFloat = 0
    package var ballGesture: CGFloat = 0
    /// How a soccer ball is struck while `ballGesture` is above zero: 0 is
    /// a pass with the inside of the boot, 1 a shot through the laces.
    package var strike: CGFloat = 0
    package var catching: CGFloat = 0
    package var gather: BallGather?
    /// Anchor relative to the soles in body heights, in world coordinates.
    package var tether: CGPoint?
    /// How far a thrown line has flown toward its anchor, 0...1. The rope
    /// is drawn from the hand to this fraction of the way to `tether`.
    package var tetherReach: CGFloat = 1
    package var thrust: CGFloat = 0
    /// Stabilising jets in the palms, 0...1, apart from the main thrust.
    package var palmThrust: CGFloat = 0
    /// A forward somersault in progress, in radians. Zero when upright.
    package var tumble: CGFloat = 0
    /// A braced landing, 0...1: one knee and one hand down to take it.
    package var brace: CGFloat = 0
    /// Seconds since that landing, for the dust it raises.
    package var braceAge: CGFloat = 0
    package var seconds: CGFloat = 0
    package var stride: CGFloat = 0
    package var pace: CGFloat = 0
    package var lead: CGFloat = 1  // weight on the left/right limb at takeoff
    package var speed: CGFloat = 0
    package var vertical: CGFloat = 0
    package var heading: CGFloat = 0  // 0 right, pi/2 faces camera, pi left
    package var gaze: CGFloat = 0
    package var lean: CGFloat = 0
    package var load: CGFloat = 0
    package var air: CGFloat = 0
    package var grip: CGFloat = 0
    /// Portion of the grip wrapped around a vertical rail, as opposed
    /// to a palm planted on the top edge of a ledge.
    package var poleGrip: CGFloat = 0
    /// Neutral height of a climbing hold, used to time the opposing foot.
    package var poleReach: CGFloat = 0.9
    package var hand: CGPoint = .zero
    package var otherHand: CGPoint?
    package var lift: CGFloat = 0
    package var flutter: CGFloat = 0
    package var wobble: CGFloat = 0
    package var tired: CGFloat = 0
    package var alert: CGFloat = 0
    package var headLead: CGFloat = 0
    package var breathOffset: CGFloat = 0
    package var stance: CGFloat = 1
    /// Sitting down, 0...1, and one hand or paw held out to a point given
    /// like `hand`: from the soles, in body lengths, in world axes.
    package var sit: CGFloat = 0
    package var touch: CGFloat = 0
    package var touchAt: CGPoint = .zero
    /// A turn of the character's own, while one is on. See Antics.swift.
    /// Kept out of line: poses are copied about a great deal.
    package var act: Act? {
        get { acts.first }
        set {
            if let newValue {
                if acts.isEmpty { acts = [newValue] } else { acts[0] = newValue }
            } else if !acts.isEmpty {
                acts = []
            }
        }
    }
    private var acts = [Act]()
    /// A pass the player is aiming or has just let go. See AimedThrow.swift.
    /// Out of line, like `act`.
    package var pass: PassPose? {
        get { passes.first }
        set {
            if let newValue {
                if passes.isEmpty { passes = [newValue] } else { passes[0] = newValue }
            } else if !passes.isEmpty {
                passes = []
            }
        }
    }
    private var passes = [PassPose]()
    package init() {}
    package var facesRight: Bool { heading < .pi / 2 }

    /// Objects belong to the old world. A drag or a new simulation keeps
    /// the articulation but releases its rope, ball and active thrusters.
    var withoutPlayObjects: Self {
        var pose = self
        pose.hasLooseBall = false
        pose.fetched = 0
        pose.ballGesture = 0
        pose.strike = 0
        pose.catching = 0
        pose.gather = nil
        pose.thrust = 0
        pose.palmThrust = 0
        pose.tether = nil
        pose.tetherReach = 1
        pose.tumble = 0
        pose.brace = 0
        pose.braceAge = 0
        // Nothing in the new world lowers an arm drawn back for a pass.
        pose.pass = nil
        return pose
    }

    func blended(toward b: Self, by f: CGFloat) -> Self {
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + f * (b - a) }
        var out = self
        out.hasLooseBall = f < 0.5 ? hasLooseBall : b.hasLooseBall
        out.fetched = mix(fetched, b.fetched)
        out.ballGesture = mix(ballGesture, b.ballGesture)
        out.strike = mix(strike, b.strike)
        out.catching = mix(catching, b.catching)
        if let a = gather, let end = b.gather, a.caught == end.caught {
            out.gather = BallGather(
                center: a.center.interpolate(to: end.center, amount: f),
                phase: mix(a.phase, end.phase), caught: a.caught,
                angle: mix(a.angle, end.angle), roll: mix(a.roll, end.roll))
        } else {
            out.gather = f < 0.5 ? gather : b.gather
        }
        out.thrust = mix(thrust, b.thrust)
        out.palmThrust = mix(palmThrust, b.palmThrust)
        // A finished turn comes back to zero. Never draw it unwinding.
        out.tumble = abs(b.tumble - tumble) < .pi ? mix(tumble, b.tumble) : b.tumble
        out.brace = mix(brace, b.brace)
        out.braceAge = mix(braceAge, b.braceAge)
        if let a = tether, let end = b.tether {
            out.tether = a.interpolate(to: end, amount: f)
            out.tetherReach = mix(tetherReach, b.tetherReach)
        } else {
            out.tether = f < 0.5 ? tether : b.tether
            out.tetherReach = f < 0.5 ? tetherReach : b.tetherReach
        }
        out.seconds = mix(seconds, b.seconds)
        out.stride = mix(stride, b.stride)
        out.pace = mix(pace, b.pace)
        out.lead = mix(lead, b.lead)
        out.speed = mix(speed, b.speed)
        out.vertical = mix(vertical, b.vertical)
        out.heading = mix(heading, b.heading)
        out.gaze = mix(gaze, b.gaze)
        out.lean = mix(lean, b.lean)
        out.load = mix(load, b.load)
        out.air = mix(air, b.air)
        out.grip = mix(grip, b.grip)
        out.poleGrip = mix(poleGrip, b.poleGrip)
        out.poleReach = mix(poleReach, b.poleReach)
        out.hand = hand.interpolate(to: b.hand, amount: f)
        if otherHand != nil || b.otherHand != nil {
            out.otherHand = (otherHand ?? hand).interpolate(to: b.otherHand ?? b.hand, amount: f)
        }
        out.lift = mix(lift, b.lift)
        out.flutter = mix(flutter, b.flutter)
        out.wobble = mix(wobble, b.wobble)
        out.tired = mix(tired, b.tired)
        out.alert = mix(alert, b.alert)
        out.headLead = mix(headLead, b.headLead)
        out.breathOffset = mix(breathOffset, b.breathOffset)
        out.stance = mix(stance, b.stance)
        out.sit = mix(sit, b.sit)
        out.touch = mix(touch, b.touch)
        out.touchAt = touchAt.interpolate(to: b.touchAt, amount: f)
        if var mine = act, let other = b.act, mine.index == other.index, mine.seed == other.seed {
            mine.time = mix(mine.time, other.time)
            mine.presence = mix(mine.presence, other.presence)
            out.act = mine
        } else {
            out.act = f < 0.5 ? act : b.act
        }
        if let mine = pass, let other = b.pass {
            out.pass = mine.blended(toward: other, by: f)
        } else {
            out.pass = f < 0.5 ? pass : b.pass
        }
        return out
    }
}

struct MotorControl: Sendable {
    var pose = LiveMotion()
    var compression: CGFloat = 0
    var spring: CGFloat = 0
    var spin: CGFloat = 0
    var wobbleSpeed: CGFloat = 0
    var leanSpeed: CGFloat = 0
    var aim: CGFloat = 0
    var face: CGFloat
    var lastVelocity: CGFloat = 0
    var gripVelocity: CGFloat = 0
    private var seatVelocity: CGFloat = 0
    private var cadenceRate: CGFloat = 0
    private var flightRate: CGFloat = 0
    private var paceRate: CGFloat = 0
    private var shock: CGFloat = 0
    private var sideShock: CGFloat = 0
    var lead: CGFloat = 1
    var free = false
    /// What the body is asked to show besides moving. Whoever drives the
    /// motor sets these each step; left alone they are zero, so a body
    /// that is picked up while seated simply stands up again.
    var seat: CGFloat = 0
    var reach: CGFloat = 0
    var reachAt = CGPoint.zero
    /// The turn being performed, given each step like the seat and the
    /// reach. Only which one it is and how long it lasts are read from it.
    var show: Act? {
        get { shows.first }
        set {
            if let newValue {
                if shows.isEmpty { shows = [newValue] } else { shows[0] = newValue }
            } else if !shows.isEmpty {
                shows = []
            }
        }
    }
    private var shows = [Act]()
    /// Turned to the screen for it.
    var front = false
    private var showRate: CGFloat = 0
    init(right: Bool) {
        face = right ? 1 : -1
        pose.heading = right ? 0 : .pi
    }
    /// A landing reaches the body through its legs over a few hundredths
    /// of a second. Handing it over within one step would start every
    /// arm, ear and tail at full speed in a single frame.
    mutating func impact(_ force: CGFloat) {
        shock = min(29, shock + max(0, force) * 4.1)
        sideShock -= min(4, force * 0.6)
    }
    mutating func balance(_ force: CGFloat) {
        wobbleSpeed = min(7, max(-7, wobbleSpeed - force))
    }
    mutating func step(
        _ dt: CGFloat, body: Ability, velocity v: CGPoint, traveled: CGFloat,
        gap: CGFloat, windup: CGFloat, climbing: Bool, hold: CGPoint?, second: CGPoint?, air: Bool,
        flight: Bool, energy: CGFloat, attention: CGFloat, footing: CGFloat, observed: Bool = false,
        onPole: Bool = false
    ) {
        func damp(_ a: CGFloat, _ b: CGFloat, _ k: CGFloat) -> CGFloat { a + (b - a) * (1 - exp(-k * dt)) }
        func unit(_ x: CGFloat) -> CGFloat { min(1, max(0, x)) }
        let speed = abs(v.x)
        let acceleration = min(13, max(-13, (v.x - lastVelocity) / dt))
        let effort = min(1, speed / body.run)
        pose.seconds += dt
        // Integrate the faster breathing rhythm. Multiplying elapsed time by
        // the current effort instead would make even a tiny change of effort
        // flicker after a few minutes of running.
        pose.breathOffset += dt * (0.61 * pose.tired + 0.32 * effort)
        // A collision can stop translation in one tick. The legs still
        // have inertia, particularly through a change of gait.
        cadenceRate += (544 * (speed - pose.speed) - 46 * cadenceRate) * dt
        pose.speed = max(0, pose.speed + cadenceRate * dt)
        pose.vertical = damp(pose.vertical, v.y, 24)
        pose.tired = damp(pose.tired, 1 - energy, 3.7)
        pose.stance = damp(pose.stance, min(1, max(0.27, footing)), 12)
        // A change of intention produces an acceleration, without a
        // one-frame jump in hip velocity at the start of a sit or a stand.
        let targetSeat: CGFloat = air ? 0 : seat
        let stiffness: CGFloat = targetSeat > pose.sit ? 134 : 267
        seatVelocity += (stiffness * (targetSeat - pose.sit) - 2 * sqrt(stiffness) * seatVelocity) * dt
        pose.sit = unit(pose.sit + seatVelocity * dt)
        pose.touchAt = pose.touch < 0.04 ? reachAt : pose.touchAt.interpolate(to: reachAt, amount: min(1, dt * 26))
        pose.touch = damp(pose.touch, air ? 0 : reach, 12)
        // A turn takes the body over gradually and gives it back the same
        // way, whether it ends or is interrupted. Its own clock runs on
        // meanwhile, so that nothing about it is ever cut to.
        let wanted = air ? nil : show
        if let wanted, pose.act?.index != wanted.index || pose.act?.seed != wanted.seed {
            pose.act = Act(
                index: wanted.index, name: wanted.name, time: 0, length: wanted.length, seed: wanted.seed, presence: 0)
            showRate = 0
        }
        if var on = pose.act {
            let k: CGFloat = wanted == nil ? (air ? 30 : 15) : 13
            showRate += (k * k * ((wanted == nil ? 0 : 1) - on.presence) - 2 * k * showRate) * dt
            on.time += dt
            on.presence = unit(on.presence + showRate * dt)
            if wanted == nil && on.presence < 0.003 {
                pose.act = nil
                showRate = 0
            } else {
                pose.act = on
            }
        }
        if air && !free {
            // The last planted foot determines which knee drives upward.
            lead = cos((pose.stride - 0.21) * 2 * CGFloat.pi) >= 0 ? -1 : 1
        }
        free = air
        pose.lead = damp(pose.lead, lead, 29)
        // Extend before impact. A fast fall needs more distance for the
        // same preparation time. A late change of support still eases in.
        let descent = unit(gap / max(0.16, -v.y * 0.129) - 0.27)
        // Grabbing a divider transfers the weight to the hands. This
        // isn't a takeoff, even if neither shoe is on a level surface.
        let airborne: CGFloat = air && !onPole ? (v.y >= 0 || flight ? 1 : descent) : 0
        let response: CGFloat = airborne < pose.air ? 37 : 23
        flightRate += dt * (response * response * (airborne - pose.air) - 1.91 * response * flightRate)
        pose.air = unit(pose.air + flightRate * dt)
        // The gait fades in and out without a corner: its amplitude has
        // inertia too, at a landing as much as at a first step.
        let gait: CGFloat = air ? 0 : unit(speed * 2.2)
        paceRate += (484 * (gait - pose.pace) - 44 * paceRate) * dt
        pose.pace = unit(pose.pace + paceRate * dt)
        if pose.pace == 0 || pose.pace == 1 { paceRate = 0 }
        let taken = 1 - exp(-dt / 0.026)
        spring = min(29, spring + shock * taken)
        wobbleSpeed += sideShock * taken
        shock -= shock * taken
        sideShock -= sideShock * taken
        let pressure: CGFloat = hold == nil ? 0 : 1
        if onPole || pose.poleGrip > 0 {
            // A planned mount has time for the wrists to curve around
            // the shoulders. Retain the faster spring for a moving lip.
            gripVelocity += dt * (169 * (pressure - pose.grip) - 22 * gripVelocity)
        } else {
            gripVelocity += dt * (357 * (pressure - pose.grip) - 32 * gripVelocity)
        }
        pose.grip = unit(pose.grip + dt * gripVelocity)
        if let hold {
            pose.hand = pose.grip < 0.08 ? hold : pose.hand.interpolate(to: hold, amount: climbing ? 0.83 : 0.51)
        }
        if let second {
            let before = pose.otherHand ?? pose.hand
            let fraction = min(0.83, dt * 4.82 / max(0.0001, before.distance(to: second)))
            pose.otherHand = before.interpolate(to: second, amount: fraction)
        } else if pose.grip < 0.01 {
            pose.otherHand = nil
        }
        let aero = flight || (air && body.actor.isBird)
        pose.lift = damp(pose.lift, aero ? 1 : 0, aero ? 18 : 8)
        pose.flutter += dt * (3.1 + 0.91 * effort + 0.68 * unit(v.y / 2)) * (aero ? 1 : 0.20)
        let pelvisStep = max(0.29, body.stride * (0.69 + 0.31 * effort))
        if climbing {
            pose.stride += dt * abs(v.y) / 0.43
        } else if air {
            pose.stride += dt * (0.12 + 0.54 * (1 - pose.air) * effort)
        } else {
            pose.stride += traveled / pelvisStep
        }
        // A damped turn traverses the camera plane. The mesh keeps the
        // same joints and depth buffer when changing direction.
        let target: CGFloat = front && show != nil && !air ? .pi / 2 : (face > 0 ? 0 : .pi)
        // Let the face lead the chest around the turn by a few degrees.
        // Limit angular velocity at the narrowest, front-facing silhouette.
        let k: CGFloat = body.actor.isCat ? 113 : body.actor.isBird ? 124 : 99
        spin += dt * (k * (target - pose.heading) - 1.85 * sqrt(k) * spin)
        spin = min(9.6, max(-9.6, spin))
        let toLook = observed ? CGFloat.pi * 0.5 : target
        pose.headLead = damp(
            pose.headLead, min(0.44, max(-0.44, (toLook - pose.heading) * (observed ? 0.7 : 0.34))), 14)
        pose.heading = max(0, min(.pi, pose.heading + spin * dt))
        if abs(pose.heading - target) < 0.001 { pose.heading = target; spin = 0 }
        let pitch = min(1, max(-1, aim)) * (0.78 + 0.14 * attention) + 0.08 * sin(pose.seconds * 2.07)
        pose.gaze = damp(pose.gaze, pitch, 8.5)
        pose.alert = damp(pose.alert, attention, 6)
        let bank = min(0.86, max(-0.86, face * (v.x * 0.17 + acceleration * 0.037))) + 0.27 * windup
        leanSpeed += ((bank - pose.lean) * 219 - 24 * leanSpeed) * dt
        pose.lean += dt * leanSpeed
        spring += ((windup - compression) * 440 - 28 * spring) * dt
        compression += dt * spring
        pose.load = max(-0.12, min(1, compression))
        wobbleSpeed += dt * (-135 * pose.wobble - 9 * wobbleSpeed - acceleration * face * 0.82)
        pose.wobble = max(-0.94, min(0.94, pose.wobble + wobbleSpeed * dt))
        lastVelocity = v.x
    }
}

/// A player moving a body by hand still drives the same spring system.
/// The pointer, gravity or a throw supplies the trajectory instead of the
/// planner. Release transfers the last pose to the autonomous motor.
package struct MotionGuide {
    private var body: Ability
    private var control: MotorControl
    private var last: Double
    package init(actor: DesktopActor, stage: Stage, facingRight: Bool, at time: Double, from: LiveMotion?) {
        body = Ability(actor, stage: stage)
        control = MotorControl(right: facingRight)
        if let from { control.pose = from.withoutPlayObjects }
        last = time - PlaySimulation.step
    }

    package mutating func follow(
        at time: Double, facingRight: Bool, velocity: CGPoint, airborne: Bool,
        gap: CGFloat = 1, gaze: CGFloat = 0, pressure: CGFloat = 0, hold: CGPoint? = nil,
        held: Bool = false, reaction: CGFloat = 0
    ) -> LiveMotion {
        var dt = min(0.125, max(0, time - last))
        last = max(last, time)
        control.aim = gaze
        control.face = facingRight ? 1 : -1
        if reaction > 0 { control.impact(min(reaction, 6)) }
        while dt > 0.000001 {
            let step = min(PlaySimulation.step, dt)
            let v = CGPoint(x: min(6, max(-6, velocity.x)), y: min(9, max(-9, velocity.y)))
            control.step(
                step, body: body, velocity: v, traveled: step * abs(v.x), gap: gap,
                windup: pressure, climbing: hold != nil, hold: hold, second: nil, air: airborne,
                flight: false, energy: 1, attention: held ? 0.85 : 0.39, footing: 1)
            dt -= step
        }
        return control.pose
    }
}
