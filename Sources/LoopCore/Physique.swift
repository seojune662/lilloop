import Foundation
import CoreGraphics

/// What holds the body up decides which parts are free to move.
package enum Stance: Sendable, Equatable {
    /// Feet, knees or a sitting base on a surface.
    case standing
    /// On a lip with the legs hanging.
    case seated
    /// Hanging from the pointer.
    case held
    /// Let go: falling or thrown.
    case airborne
    /// Seen from the ceiling. There is no profile to bend.
    case overhead
}

/// The body's shape at one instant, relative to the photograph it is drawn
/// from. Lengths are fractions of the person's height and angles are radians,
/// so one simulation serves every size on every display.
package struct Posture: Sendable, Equatable {
    /// Whole-body rotation about the point of support. Counter-clockwise.
    package var turn: CGFloat = 0
    /// Sideways travel of the head while the feet stay planted.
    package var lean: CGFloat = 0
    /// A second, faster bend through the middle of the body.
    package var curl: CGFloat = 0
    /// Swing of whatever hangs below the support.
    package var dangle: CGFloat = 0
    /// Change in standing height. Negative on impact, positive in free fall.
    package var squash: CGFloat = 0
    /// Air in the chest, about zero to one at rest and deeper after exertion.
    package var breath: CGFloat = 0
    /// Tilt of the head on the neck.
    package var nod: CGFloat = 0
    /// Height of the feet above the support during a small jump.
    package var rise: CGFloat = 0
    package static let still = Posture()
    package init() {}
}

/// Mass on a damped spring, integrated with the symplectic Euler method.
package struct Spring: Sendable, Equatable {
    package var x: CGFloat = 0
    package var v: CGFloat = 0
    package init() {}
    package mutating func step(_ dt: CGFloat, toward rest: CGFloat = 0, hertz: CGFloat, damping: CGFloat) {
        let w = 2 * CGFloat.pi * hertz
        v += (-w * w * (x - rest) - 2 * damping * w * v) * dt
        x += v * dt
    }
}

/// Repeatable smooth noise in -1...1. The same seed always fidgets the same.
package enum Wander {
    package static func value(_ t: Double, seed: UInt64) -> Double {
        let cell = floor(t), f = t - cell
        func knot(_ n: Double) -> Double {
            var x = UInt64(bitPattern: Int64(n)) &+ seed &* 0x9E37_79B9_7F4A_7C15
            x ^= x >> 30; x &*= 0xBF58_476D_1CE4_E5B9
            x ^= x >> 27; x &*= 0x94D0_49BB_1331_11EB
            x ^= x >> 31
            return Double(x >> 11) / Double(1 << 53) * 2 - 1
        }
        let a = knot(cell), b = knot(cell + 1)
        return a + (b - a) * (f * f * (3 - 2 * f))
    }
}

/// A person is modelled as a few coupled bodies instead of a picture:
/// a two-link pendulum when hanging, a sprung column when supported, a
/// compressible height, a chest that fills and empties, and muscles that
/// never hold perfectly still. The only input is where the support is.
/// Everything else follows from integrating the motion at a fixed step,
/// so a pose change never resets what the body was doing.
package struct Physique: Sendable {
    package struct Cue: Sendable, Equatable {
        /// The supporting point in desktop points: feet, seat or grip.
        package var anchor: CGPoint
        package var height: CGFloat
        package var stance: Stance
        /// Resting breaths per second.
        package var breaths: Double
        /// Position in the stride, 0..<24, while walking or crawling.
        package var gait: Int?
        /// Where the pointer is, -1 (far left) to 1. Zero when not near.
        package var attention: CGFloat
        /// Drowsy or concentrating. Slower, deeper breathing, fewer fidgets.
        package var calm: Bool
        /// Faded out. The next position is a cut, not a movement.
        package var hidden: Bool
        package init(
            anchor: CGPoint, height: CGFloat, stance: Stance = .standing, breaths: Double = 0.3,
            gait: Int? = nil, attention: CGFloat = 0, calm: Bool = false, hidden: Bool = false
        ) {
            self.anchor = anchor; self.height = max(1, height); self.stance = stance
            self.breaths = breaths; self.gait = gait; self.attention = attention
            self.calm = calm; self.hidden = hidden
        }
    }

    package enum Nudge: Sendable, Equatable {
        /// Crouch, then leave the ground. Launch speed in heights per second.
        case hop(CGFloat)
        /// A sideways shove at the shoulders.
        case sway(CGFloat)
        /// A push down on the head, as from a fingertip.
        case press(CGFloat)
        /// Swing the hanging legs.
        case kick(CGFloat)
    }

    /// The simulation always advances in steps of this length.
    package static let step = 1.0 / 240
    /// Resting breaths per second. Infants breathe about twice as fast.
    package static func breaths(_ stage: Stage) -> Double {
        [0.58, 0.46, 0.40, 0.34, 0.31, 0.30, 0.31][stage.rawValue]
    }
    /// Matches the fall in `Gravity`, so a released body is truly weightless.
    package static func gravity(height: CGFloat) -> CGFloat { min(4600, max(2550, height * 24)) }

    private var cue: Cue?
    private var clock = 0.0
    private var seen = 0.0
    private var velocity = CGVector.zero
    private var seed: UInt64

    private var lean = Spring()
    private var curl = Spring()
    private var squash = Spring()
    private var turn = Spring()
    private var dangle = Spring()
    private var nod = Spring()
    private var gaze = Spring()
    private var rise: CGFloat = 0
    private var climb: CGFloat = 0
    private var crouch: (at: Double, speed: CGFloat)?

    // Hanging: chest and feet as two point masses below the grip.
    private var chest = CGPoint.zero, chestBefore = CGPoint.zero
    private var feet = CGPoint.zero, feetBefore = CGPoint.zero
    private var pivot = CGPoint.zero
    private var swinging = false

    private var lungs = 0.0
    private var exertion: CGFloat = 0
    private var stride = 0.0
    private var strideRate = 0.0
    private var lastGait: Int?
    private var strideSeen = 0.0
    /// How far the grip moved during the current step.
    private var carried = CGVector.zero
    private var walking: CGFloat = 0

    package init(seed: UInt64 = 0x1F2E_3D4C) { self.seed = seed }

    /// How much is still moving. Zero is a body that only breathes.
    package var activity: CGFloat {
        abs(lean.v) + abs(curl.v) + abs(squash.v) * 2 + abs(turn.v) + abs(dangle.v) + abs(climb) + exertion * 0.2
            + (swinging ? 1 : 0) + (crouch == nil ? 0 : 1) + walking
    }

    package mutating func nudge(_ kind: Nudge) {
        switch kind {
        case .hop(let speed):
            guard rise == 0, crouch == nil, !swinging else { return }
            squash.v -= 0.9 + speed * 0.35
            crouch = (clock + 0.13, speed)
        case .sway(let amount): lean.v += amount; curl.v -= amount * 0.6
        case .press(let amount): squash.v -= amount; nod.v += amount * 0.25
        case .kick(let amount): dangle.v += amount
        }
        exertion = min(1, exertion + 0.08)
    }

    /// Bring the body up to `time` with the support at a new place.
    package mutating func observe(_ next: Cue, at time: Double) -> Posture {
        guard let old = cue, time - clock < 0.5, time >= clock else {
            reset(next, at: time)
            return posture()
        }
        let dt = time - seen
        // Two reports within the same frame say nothing about speed.
        guard dt >= 0.002 else {
            var merged = next
            merged.anchor = old.anchor
            cue = merged
            advance(to: time, grip: nil)
            return posture()
        }
        let h = next.height
        let move = CGVector(dx: next.anchor.x - old.anchor.x, dy: next.anchor.y - old.anchor.y)
        let cut =
            next.hidden || old.hidden || (next.stance == .overhead) != (old.stance == .overhead)
            || hypot(move.dx, move.dy) > h * 2.6
        let hanging = next.stance == .held || next.stance == .airborne
        if cut {
            velocity = .zero
            shift(by: move)
        } else {
            let fresh = CGVector(dx: move.dx / CGFloat(dt), dy: move.dy / CGFloat(dt))
            let kick = CGVector(dx: (fresh.dx - velocity.dx) / h, dy: (fresh.dy - velocity.dy) / h)
            velocity = fresh
            let dx = max(-9, min(9, kick.dx)), dy = max(-16, min(16, kick.dy))
            if !hanging {
                // The support changed speed; everything above it lags.
                // Let a walking stop carry the torso forward even when
                // the idle weight shift is leaning the other way.
                lean.v -= dx * 0.60
                curl.v += dx * 0.16
                dangle.v -= dx * 0.9
                turn.v -= dx * 0.05
            }
            // A hand gives a little; the ground does not.
            squash.v -= dy * (next.stance == .held ? 0.22 : 0.5)
            exertion = min(1, exertion + min(1.5, hypot(fresh.dx, fresh.dy) / h) * 0.25 * CGFloat(dt))
        }
        cue = next
        if hanging != swinging {
            if hanging { hang(at: old.anchor) } else { land() }
        }
        advance(to: time, grip: hanging ? next.anchor : nil)
        seen = time
        return posture()
    }

    /// The pointer moved; the support did not.
    package mutating func notice(_ attention: CGFloat) { cue?.attention = attention }

    /// Bring the body up to `time` while the support stays where it was.
    package mutating func settle(at time: Double) -> Posture {
        guard let cue, time - clock < 0.5, time >= clock else { return posture() }
        advance(to: time, grip: swinging ? cue.anchor : nil)
        return posture()
    }

    private mutating func reset(_ next: Cue, at time: Double) {
        cue = next; clock = time; seen = time
        velocity = .zero
        lean = Spring(); curl = Spring(); squash = Spring(); turn = Spring(); dangle = Spring(); nod = Spring()
        gaze = Spring()
        rise = 0; climb = 0; crouch = nil; walking = 0
        lastGait = nil; strideRate = 0
        swinging = next.stance == .held || next.stance == .airborne
        if swinging { hang(at: next.anchor) }
    }

    private mutating func shift(by move: CGVector) {
        for keyPath in [\Physique.chest, \.chestBefore, \.feet, \.feetBefore, \.pivot] {
            self[keyPath: keyPath].x += move.dx
            self[keyPath: keyPath].y += move.dy
        }
    }

    private var torso: CGFloat { (cue?.height ?? 1) * 0.32 }
    private var legs: CGFloat { (cue?.height ?? 1) * 0.30 }

    /// Start hanging in the attitude the body already had.
    private mutating func hang(at grip: CGPoint) {
        swinging = true
        pivot = grip
        let a = turn.x, b = turn.x + dangle.x
        chest = CGPoint(x: pivot.x + torso * sin(a), y: pivot.y - torso * cos(a))
        feet = CGPoint(x: chest.x + legs * sin(b), y: chest.y - legs * cos(b))
        // Carry over the sideways speed the body had on the ground.
        let carry = CGFloat(Self.step)
        chestBefore = CGPoint(x: chest.x - turn.v * torso * carry, y: chest.y)
        feetBefore = CGPoint(x: feet.x - (turn.v + dangle.v) * legs * carry, y: feet.y)
        rise = 0; climb = 0; crouch = nil
    }

    /// Feet are down again. Whatever swing is left becomes a stagger.
    private mutating func land() {
        swinging = false
        let angles = hangingAngles()
        // Planted feet cannot hold much of a tilt. What the trunk was
        // doing goes into the spine, which bends and recovers.
        turn.x = max(-0.16, min(0.16, angles.torso * 0.35)); turn.v = angles.torsoRate * 0.3
        dangle.x = angles.legs - angles.torso; dangle.v = angles.legsRate - angles.torsoRate
        lean.v += angles.torsoRate * 0.12 + angles.torso * 0.55
        curl.v -= angles.legsRate * 0.05
        exertion = min(1, exertion + 0.25)
    }

    private func hangingAngles() -> (torso: CGFloat, legs: CGFloat, torsoRate: CGFloat, legsRate: CGFloat) {
        func angle(_ from: CGPoint, _ to: CGPoint) -> CGFloat { atan2(to.x - from.x, from.y - to.y) }
        let a = angle(pivot, chest), b = angle(chest, feet)
        let dt = CGFloat(Self.step)
        let was = CGPoint(x: pivot.x - carried.dx, y: pivot.y - carried.dy)
        let before = angle(was, chestBefore), legsBefore = angle(chestBefore, feetBefore)
        func wrapped(_ d: CGFloat) -> CGFloat { atan2(sin(d), cos(d)) }
        return (a, b, wrapped(a - before) / dt, wrapped(b - legsBefore) / dt)
    }

    /// A gripping or falling support moves smoothly between two reports.
    private mutating func advance(to time: Double, grip: CGPoint?) {
        var remaining = Int(((time - clock) / Self.step).rounded(.down))
        // After a stall, catch up on the last quarter second only.
        if remaining > 60 { clock += Double(remaining - 60) * Self.step; remaining = 60 }
        guard remaining > 0 else { return }
        let origin = pivot, total = CGFloat(remaining)
        var done: CGFloat = 0
        while remaining > 0 {
            done += 1
            if let grip {
                let u = done / total
                let next = CGPoint(x: origin.x + (grip.x - origin.x) * u, y: origin.y + (grip.y - origin.y) * u)
                carried = CGVector(dx: next.x - pivot.x, dy: next.y - pivot.y)
                pivot = next
            }
            tick(Self.step)
            clock += Self.step
            remaining -= 1
        }
    }

    private mutating func tick(_ step: Double) {
        guard let cue else { return }
        let dt = CGFloat(step)
        let now = clock + step
        let quiet: CGFloat = cue.calm ? 0.45 : 1

        // Lungs. Effort makes them faster and deeper, then eases off.
        lungs += step * cue.breaths * (cue.calm ? 0.74 : 1) * Double(1 + 0.9 * exertion)
        exertion = max(0, exertion - dt / 7)

        // Stride clock, locked to the reported footfall.
        if let gait = cue.gait {
            if let last = lastGait {
                var delta = Double(gait - last)
                if delta < -12 { delta += 24 } else if delta > 12 { delta -= 24 }
                if delta != 0 {
                    let target = Double(gait) / 24
                    var error = target - stride.truncatingRemainder(dividingBy: 1)
                    if error > 0.5 { error -= 1 } else if error < -0.5 { error += 1 }
                    stride += error * 0.35
                    strideRate += (delta / 24 / max(step, now - strideSeen) - strideRate) * 0.3
                    strideSeen = now
                }
            } else { stride = Double(gait) / 24; strideSeen = now }
            lastGait = gait
            stride += strideRate * step
            walking = min(1, walking + dt * 6)
        } else {
            lastGait = nil; strideRate = 0
            walking = max(0, walking - dt * 4)
        }

        if swinging { swing(dt, cue) } else { stand(dt, cue, now: now, quiet: quiet) }

        // A pressed head springs back; a falling body stretches. Standing
        // knees are never locked: they give and take a little all the time.
        let flex =
            swinging || cue.stance == .overhead
            ? 0 : CGFloat(Wander.value(now * 0.37, seed: seed &+ 6)) * 0.007 * quiet
        squash.step(dt, toward: flex, hertz: 2.7, damping: 0.36)
        squash.x = max(-0.5, min(0.4, squash.x))

        // Small jump: crouch, leave the ground, come down, absorb.
        if let pending = crouch, now >= pending.at {
            crouch = nil
            if cue.stance == .standing || cue.stance == .seated {
                climb = pending.speed
                rise = 0.0001
            }
        }
        if rise > 0 {
            climb -= 24 * dt
            rise += climb * dt
            if rise <= 0 {
                squash.v += climb * 0.55
                lean.v += CGFloat(Wander.value(now * 3, seed: seed &+ 9)) * 0.25
                rise = 0; climb = 0
            }
        }
    }

    private mutating func stand(_ dt: CGFloat, _ cue: Cue, now: Double, quiet: CGFloat) {
        // Balance is never still: weight shifts slowly from side to side.
        // Large enough to be seen at desktop size, and smaller mid-stride.
        let drift =
            (CGFloat(Wander.value(now * 0.21, seed: seed)) * 0.034
                + CGFloat(Wander.value(now * 0.57, seed: seed &+ 1)) * 0.012) * (1 - 0.6 * walking)
        gaze.step(dt, toward: cue.attention, hertz: 0.9, damping: 0.85)
        // Each footfall rocks the trunk a little.
        let rock = walking * 0.006 * CGFloat(sin(stride * 2 * .pi))
        let seated = cue.stance == .seated
        if cue.stance == .overhead {
            lean.step(dt, hertz: 2.2, damping: 0.6)
            curl.step(dt, hertz: 4.6, damping: 0.5)
            turn.step(
                dt, toward: CGFloat(Wander.value(now * 0.23, seed: seed &+ 4)) * 0.022 * quiet, hertz: 1.2,
                damping: 0.7)
            dangle.step(dt, hertz: 1.3, damping: 0.7)
            nod.step(dt, hertz: 1.4, damping: 0.75)
            return
        }
        lean.step(dt, toward: drift * quiet + gaze.x * 0.030 + rock, hertz: 1.85, damping: 0.40)
        curl.step(dt, toward: -drift * 0.35 * quiet, hertz: 4.4, damping: 0.30)
        // The righting reflex after being put down at an angle.
        turn.step(dt, hertz: 1.7, damping: 0.46)
        let idleKick =
            seated
            ? CGFloat(Wander.value(now * 0.83, seed: seed &+ 2)) * 0.10 * quiet
                + CGFloat(sin(now * 2.9)) * 0.035 * max(0, CGFloat(Wander.value(now * 0.11, seed: seed &+ 3))) * quiet
            : 0
        dangle.step(dt, toward: idleKick, hertz: seated ? 1.25 : 2.2, damping: seated ? 0.16 : 0.6)
        let wonder =
            CGFloat(Wander.value(now * 0.43, seed: seed &+ 5)) * 0.085 * quiet + gaze.x * 0.085
            - lean.v * 0.03
        nod.step(dt, toward: wonder, hertz: 1.5, damping: 0.62)
    }

    /// Verlet integration of two point masses on rigid links. Gravity acts
    /// on both whether or not a hand is holding the top, so a released body
    /// falls with its support and the legs simply keep the motion they had.
    private mutating func swing(_ dt: CGFloat, _ cue: Cue) {
        let g = Self.gravity(height: cue.height)
        // Joints and muscle damp motion relative to the grip; air barely does.
        let joint = 1 - dt * (cue.stance == .held ? 2.0 : 3.0), air = 1 - dt * 0.3
        // Hips and knees are stiffer than a rope.
        let hip = 1 - dt * 4.5
        // In the air nothing pulls the legs back under the body except the
        // body itself: muscle tone, with the stiffness gravity would give.
        let tone = cue.stance == .airborne ? g * dt * dt : 0
        func move(
            _ p: inout CGPoint, _ before: inout CGPoint, under top: CGPoint, _ length: CGFloat,
            against frame: CGVector, _ damping: CGFloat
        ) {
            let vx = (p.x - before.x - frame.dx) * damping + frame.dx
            let vy = (p.y - before.y - frame.dy) * damping + frame.dy
            let aside = (p.x - top.x) / length
            before = p
            p.x += vx * air - tone * aside
            p.y += vy * air - g * dt * dt
        }
        let shoulder = chest
        let trunkStep = CGVector(dx: chest.x - chestBefore.x, dy: chest.y - chestBefore.y)
        move(&chest, &chestBefore, under: pivot, torso, against: carried, joint)
        move(&feet, &feetBefore, under: shoulder, legs, against: trunkStep, hip)
        func link(_ a: CGPoint, _ b: inout CGPoint, _ length: CGFloat) {
            let dx = b.x - a.x, dy = b.y - a.y
            let d = max(0.0001, hypot(dx, dy))
            b = CGPoint(x: a.x + dx / d * length, y: a.y + dy / d * length)
        }
        for _ in 0..<3 {
            link(pivot, &chest, torso)
            // The trunk is three times heavier than the legs.
            let dx = feet.x - chest.x, dy = feet.y - chest.y
            let d = max(0.0001, hypot(dx, dy)), error = (d - legs) / d
            chest.x += dx * error * 0.25; chest.y += dy * error * 0.25
            feet.x -= dx * error * 0.75; feet.y -= dy * error * 0.75
        }
        link(pivot, &chest, torso)
        link(chest, &feet, legs)
        // Joints stop before the body can go over the hand.
        limit(&chest, &chestBefore, around: pivot, moving: carried, length: torso, base: 0, range: 0.92)
        let trunk = atan2(chest.x - pivot.x, pivot.y - chest.y)
        let body = CGVector(dx: chest.x - chestBefore.x, dy: chest.y - chestBefore.y)
        limit(&feet, &feetBefore, around: chest, moving: body, length: legs, base: trunk, range: 0.70)
        let angles = hangingAngles()
        turn.x = angles.torso; turn.v = angles.torsoRate
        dangle.x = angles.legs - angles.torso; dangle.v = angles.legsRate - angles.torsoRate
        lean.step(dt, hertz: 2.2, damping: 0.5)
        curl.step(dt, hertz: 4.4, damping: 0.4)
        // The head trails the trunk a little.
        nod.step(dt, toward: max(-0.08, min(0.08, -angles.torsoRate * 0.018)), hertz: 2.4, damping: 0.6)
    }

    /// A joint that has reached its stop gives back a third of the speed it
    /// arrived with. Speeds are measured against the part it hangs from.
    private func limit(
        _ p: inout CGPoint, _ before: inout CGPoint, around center: CGPoint, moving frame: CGVector,
        length: CGFloat, base: CGFloat, range: CGFloat
    ) {
        let angle = atan2(p.x - center.x, center.y - p.y)
        let offset = atan2(sin(angle - base), cos(angle - base))
        guard abs(offset) > range else { return }
        let side: CGFloat = offset > 0 ? 1 : -1
        let stop = base + side * range
        let along = CGVector(dx: cos(stop), dy: sin(stop))
        var speed = (p.x - before.x - frame.dx) * along.dx + (p.y - before.y - frame.dy) * along.dy
        if speed * side > 0 { speed *= -0.3 }
        p = CGPoint(x: center.x + length * sin(stop), y: center.y - length * cos(stop))
        before = CGPoint(x: p.x - frame.dx - speed * along.dx, y: p.y - frame.dy - speed * along.dy)
    }

    private func posture() -> Posture {
        var out = Posture()
        guard let cue else { return out }
        func soft(_ x: CGFloat, _ limit: CGFloat) -> CGFloat { limit * tanh(x / limit) }
        // Inhaling takes less time than exhaling.
        let phase = lungs - floor(lungs)
        let inhale = 0.42
        let air = phase < inhale ? 0.5 - 0.5 * cos(.pi * phase / inhale) : 0.5 + 0.5 * cos(.pi * (phase - inhale) / (1 - inhale))
        out.breath = CGFloat(air) * (1 + 0.7 * exertion) * (cue.calm ? 1.2 : 1)
        // A carried person tenses up well before the joints would stop.
        out.turn = soft(turn.x, 0.50)
        out.dangle = soft(dangle.x, 0.58)
        out.lean = soft(lean.x, 0.11)
        out.curl = soft(curl.x, 0.05)
        out.nod = soft(nod.x, 0.15)
        // Double support is the low point of a stride, mid-stance the high.
        let bob = walking * 0.011 * CGFloat(-cos((stride - 0.125) * 4 * .pi))
        out.squash = soft(squash.x, squash.x < 0 ? 0.20 : 0.11) + bob * 0.4
        out.rise = max(0, rise) + max(0, bob * 0.5)
        if cue.stance == .overhead {
            out.lean = 0; out.curl = 0; out.dangle = 0; out.nod = 0
            out.rise = 0
        }
        return out
    }
}

/// A thrown body: a parabola with air drag, walls that return part of the
/// speed, and surfaces that either bounce it or bring it to a sliding stop.
/// Platforms are one-way and only catch a descending body, the same rule
/// `Gravity` uses for a plain drop.
package struct Toss: Sendable {
    package enum Sample: Equatable, Sendable {
        case flying(CGPoint)
        /// Struck something this step and kept going. Speed in points per second.
        case bounced(CGPoint, CGFloat)
        case sliding(CGPoint)
        case landed(Perch)
        case floor(CGPoint)
    }
    package private(set) var point: CGPoint
    package private(set) var velocity: CGVector
    package let gravity: CGFloat
    package let height: CGFloat
    package private(set) var bounces = 0
    package private(set) var grounded = false
    private var clock: Double

    /// Slower than this, a release is a drop and not a throw.
    package static func isThrow(_ velocity: CGVector, height: CGFloat) -> Bool {
        hypot(velocity.dx, velocity.dy) > max(260, height * 2.4)
    }

    package init(from: CGPoint, velocity: CGVector, at time: Double, height: CGFloat) {
        point = from
        self.height = max(1, height)
        gravity = Physique.gravity(height: height)
        // A wrist flick can report an absurd speed for one frame.
        let top = max(900, height * 17)
        let speed = hypot(velocity.dx, velocity.dy)
        let k = speed > top ? top / speed : 1
        self.velocity = CGVector(dx: velocity.dx * k, dy: velocity.dy * k)
        clock = time
    }

    package mutating func advance(to time: Double, in terrain: Terrain) -> Sample {
        var steps = Int(((time - clock) / Physique.step).rounded(.down))
        if steps > 240 { clock = time - 240 * Physique.step; steps = 240 }
        var struck: CGFloat?
        while steps > 0 {
            steps -= 1
            clock += Physique.step
            if let done = tick(CGFloat(Physique.step), in: terrain, struck: &struck) { return done }
        }
        if let struck { return .bounced(point, struck) }
        return grounded ? .sliding(point) : .flying(point)
    }

    private mutating func tick(_ dt: CGFloat, in terrain: Terrain, struck: inout CGFloat?) -> Sample? {
        let box = terrain.field.limits
        let left = box.minX, right = box.maxX
        if grounded {
            // Coulomb friction on the seat of the pants.
            let slow = 0.62 * gravity * dt
            if abs(velocity.dx) <= max(slow, 14) { return .floor(CGPoint(x: point.x, y: terrain.floor)) }
            velocity.dx -= velocity.dx > 0 ? slow : -slow
            point.x += velocity.dx * dt
            if point.x < left || point.x > right {
                point.x = min(right, max(left, point.x))
                struck = max(struck ?? 0, abs(velocity.dx))
                velocity.dx *= -0.4
            }
            return nil
        }
        let drag = 1 - 0.22 * dt
        velocity.dx *= drag
        velocity.dy = velocity.dy * drag - gravity * dt
        let before = point
        point.x += velocity.dx * dt
        point.y += velocity.dy * dt
        if point.x < left || point.x > right {
            point.x = min(right, max(left, point.x))
            struck = max(struck ?? 0, abs(velocity.dx))
            velocity.dx *= -0.46
        }
        let ceiling = max(box.maxY, terrain.floor)
        if point.y > ceiling {
            point.y = ceiling
            if velocity.dy > 0 { struck = max(struck ?? 0, velocity.dy); velocity.dy *= -0.3 }
        }
        guard velocity.dy < 0 else { return nil }
        let impact = -velocity.dy
        // Soft bodies lose most of their energy, and less each time.
        let lively = impact > max(520, height * 5.2) && bounces < 3
        if let seat = terrain.below(CGPoint(x: point.x, y: before.y), through: point.y) {
            guard lively else { return .landed(seat) }
            point.y = seat.foot.y
            rebound(impact, struck: &struck)
            return nil
        }
        if point.y <= terrain.floor {
            point.y = terrain.floor
            if lively {
                rebound(impact, struck: &struck)
            } else if abs(velocity.dx) > max(150, height * 1.3) {
                velocity.dy = 0
                grounded = true
                struck = max(struck ?? 0, impact)
            } else {
                return .floor(point)
            }
        }
        return nil
    }

    private mutating func rebound(_ impact: CGFloat, struck: inout CGFloat?) {
        velocity.dy = impact * (bounces == 0 ? 0.40 : 0.32)
        velocity.dx *= 0.74
        bounces += 1
        struck = max(struck ?? 0, impact)
    }
}

/// Recent pointer positions while the character is carried. The release
/// speed is a least-squares fit over the last tenth of a second, so one
/// late or duplicated event cannot fake a throw.
package struct Flick: Sendable {
    private var samples = [(time: Double, point: CGPoint)]()
    package init() {}
    package mutating func clear() { samples.removeAll(keepingCapacity: true) }
    package mutating func add(_ point: CGPoint, at time: Double) {
        if let last = samples.last, time <= last.time { return }
        samples.append((time, point))
        if samples.count > 24 { samples.removeFirst(samples.count - 24) }
    }
    package func velocity(at time: Double) -> CGVector {
        let recent = samples.filter { time - $0.time <= 0.11 }
        // A hand that stopped before letting go did not throw.
        guard recent.count >= 3, let first = recent.first, let last = recent.last,
            last.time - first.time >= 0.024, time - last.time <= 0.06
        else { return .zero }
        let n = Double(recent.count)
        let mean = recent.reduce(0) { $0 + $1.time } / n
        var spread = 0.0, sx = 0.0, sy = 0.0
        var cx: CGFloat = 0, cy: CGFloat = 0
        for sample in recent { cx += sample.point.x; cy += sample.point.y }
        cx /= CGFloat(n); cy /= CGFloat(n)
        for sample in recent {
            let t = sample.time - mean
            spread += t * t
            sx += t * Double(sample.point.x - cx)
            sy += t * Double(sample.point.y - cy)
        }
        guard spread > 1e-7 else { return .zero }
        return CGVector(dx: sx / spread, dy: sy / spread)
    }
}
