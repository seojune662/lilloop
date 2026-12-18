import Foundation
import CoreGraphics

package struct LiveSample: Equatable, Sendable {
    package var foot: CGPoint
    package var height: CGFloat
    package var motion: LiveMotion
    package var shadow: CGFloat?
    package var airborne: Bool
    func blend(to b: Self, amount f: CGFloat) -> Self {
        var result = b
        result.foot = foot.interpolate(to: b.foot, amount: f)
        result.height = height + (b.height - height) * f
        result.motion = motion.blended(toward: b.motion, by: f)
        if let y = shadow, let z = b.shadow, abs(z - y) < height * 0.3 { result.shadow = y + (z - y) * f }
        return result
    }
}

/// A fixed-step dynamics world independent of AppKit, wall time, rendering
/// rate, and recognition cadence. All memory is local to one play session.
package struct PlaySimulation: Sendable {
    package static let step: Double = 1.0 / 120
    package private(set) var world: Playfield
    package private(set) var foot: CGPoint
    package private(set) var velocity: CGPoint = .zero
    package private(set) var support: Foothold?
    package private(set) var time: Double = 0
    package private(set) var energy: CGFloat = 1
    package private(set) var intent: PlayIntent = .consider
    package private(set) var arrivals = 0
    package private(set) var decisions = 0
    package private(set) var catches = 0
    package private(set) var clearances = 0
    package private(set) var releases = 0
    package var tired = false
    package var distracted = false
    /// Where the user is working, in desktop points: the pointer, or the
    /// text caret while they type. It steers the next choice. It is not
    /// part of the session's memory and is never written anywhere.
    package var lure: CGPoint?
    /// On the way to the lure, as opposed to playing near one that rests.
    package var isPursuing: Bool { lure != nil && reachedLure == nil }
    private var lureSeen: CGPoint?
    private var chased: CGPoint?
    private var reachedLure: Double?
    private var patience = 7.0
    /// A lure that moves is gone after at once. When the body is as near as
    /// it can get and the lure stays put, play resumes around it.
    private var keen: Bool { lure != nil && (reachedLure.map { time - $0 < patience } ?? true) }
    package var actor: DesktopActor { ability.actor }
    package var target: CGPoint? { aim?.end }
    package var crossing: Perch? { aim?.obstacle?.perch }
    package var targetSeat: Perch? { aim.flatMap { $0.edge?.seat(at: $0.end.x) } }
    package var seat: Perch? { support?.seat(at: foot.x) }
    package var isClimbing: Bool { attached }
    package var motion: LiveMotion { motor.pose }
    package var sample: LiveSample {
        if let before { return before.blend(to: current, amount: min(1, remainder / Self.step)) }
        return current
    }
    private var current: LiveSample {
        LiveSample(foot: foot, height: height, motion: motor.pose, shadow: shadow, airborne: support == nil)
    }
    private let ability: Ability
    private var mind: Curiosity
    private var motor: MotorControl
    /// What it makes of the things around it. See Interest.swift.
    var interest: Interest
    private var aim: Aim?
    private var height: CGFloat
    private var nextChoice: Double = 0
    private var chosenAt: Double = 0
    private var loading: Double = 0
    private var skip: Foothold.ID?
    private var remainder: Double = 0
    private var before: LiveSample?
    private var shadow: CGFloat?
    private var attached = false
    private var liftOff: Double = 0
    private var attachedAt: Double = 0
    private var lastMoved: Double = 0
    private var followVelocity = CGPoint.zero
    private var followGoal: CGPoint?
    private var glanceAt: Double = 0
    private var noticeUntil: Double = 0
    private var noticeAgain: Double = 0
    private var attentionSide: CGFloat = 0
    private var influenced: Bool { distracted || time < noticeUntil }
    private var gaze: CGFloat = 0
    private var settle: CGFloat = 0
    private var gripTarget: CGPoint?
    private var catchHeight: CGFloat = 0
    private var otherTarget: CGPoint?
    private var lastObserve: Double = 0
    private var aimSpeed = CGPoint.zero
    private var lastAimChange = -100.0
    private var h: CGFloat { world.scale }
    private var g: CGFloat { h * ability.gravity }

    package init(
        in terrain: Terrain, from p: CGPoint, on seat: Perch? = nil, actor: DesktopActor,
        stage: Stage = .adult, right: Bool = true, seed: UInt64, velocity: CGPoint = .zero,
        continuing: LiveMotion? = nil
    ) {
        let map = Playfield(terrain)
        let ability = Ability(actor, stage: stage)
        world = map
        self.ability = ability
        self.velocity = velocity
        mind = Curiosity(ability, seed: seed)
        motor = MotorControl(right: right)
        interest = Interest(actor, stage: stage, seed: seed)
        if let continuing { motor.pose = continuing }
        let base =
            seat.flatMap { map.rail(for: $0) } ?? (p.y <= map.ground.y + 0.51 && velocity.y <= 0 ? map.ground : nil)
        support = base
        height = base?.headroom ?? map.scale
        foot = base?.point(p.x) ?? CGPoint(x: map.ground.nearest(p.x), y: min(map.top - height, max(p.y, map.ground.y)))
        shadow = base?.y
        nextChoice = 0.14 + 0.17 * mind.next()
        if let base { mind.remember(foot, on: base, time: time) }
    }

    /// Reattach in local window coordinates. Fast disappearing supports
    /// release momentum instead of pulling the actor through the desktop.
    package mutating func observe(_ terrain: Terrain) {
        guard
            world.terrain.maps != terrain.maps || world.scale != terrain.field.height
                || world.frame != terrain.field.visible || world.ground.y != terrain.floor
        else { return }
        let map = Playfield(terrain)
        let noticed = mind.notice(map, after: world, from: foot, standingOn: support, at: time)
        if let point = noticed, support != nil, loading == 0 {
            gaze = atan2(point.y - foot.y - h * 0.43, max(0.26 * h, abs(point.x - foot.x)))
            glanceAt = time + 0.44
            if aim == nil && abs(velocity.x) < 0.11 * h && abs(point.x - foot.x) > 0.26 * h {
                motor.face = point.x > foot.x ? 1 : -1
            }
        }
        let more = map.rails.count > world.rails.count
        world = map
        if !interest.revalidate(in: map, at: time) { nextChoice = min(nextChoice, time + 0.18) }
        let elapsed = max(1.0 / 60, min(0.15, time - lastObserve))
        lastObserve = time
        if let base = support {
            if let (next, x) = map.match(base, x: followGoal?.x ?? foot.x), foot.distance(to: next.point(x)) < h * 0.96
            {
                let nextFoot = next.point(x)
                let old = followGoal ?? foot
                support = next
                if old.distance(to: nextFoot) > 0.02 {
                    followGoal = nextFoot
                    followVelocity = CGPoint(
                        x: min(3 * h, max(-3 * h, (nextFoot.x - old.x) / elapsed)),
                        y: min(3 * h, max(-3 * h, (nextFoot.y - old.y) / elapsed)))
                    motor.balance(followVelocity.x / h * 0.74)
                    settle = min(0.36, settle + 0.14)
                    nextChoice = max(nextChoice, time + 0.22)
                    if aim != nil { aim = nil; loading = 0 }
                    intent = .balance
                }
            } else {
                detach()
            }
        }
        if let obstacle = aim?.obstacle, let p = obstacle.perch, support != nil {
            // A run-up is still a decision. Re-evaluate if either corner
            // moves. Once airborne, momentum is conserved even if it vanishes.
            let now = map.match(obstacle, x: p.foot.x)?.0.perch?.frame
            if now.map({
                $0.origin.distance(to: p.frame.origin) + abs($0.width - p.frame.width) + abs($0.height - p.frame.height)
                    > 0.042 * h
            }) ?? true {
                aim = nil; loading = 0; nextChoice = time + 0.07; intent = .consider
            }
        }
        if var plan = aim, let goal = plan.edge {
            if let (next, x) = map.match(goal, x: plan.end.x) {
                let delta = plan.end.distance(to: next.point(x))
                let side = next.side(plan.side)
                if (plan.grips && side == nil) || (attached && delta > h * 0.22) || delta > h * 1.17 {
                    miss()
                } else {
                    if plan.grips { plan.lip = side }
                    let shift = CGPoint(x: x - plan.end.x, y: next.y - plan.end.y)
                    if hypot(shift.x, shift.y) > 0.013 * h {
                        // Extrapolate only a short, repeatedly observed drift.
                        // A single jump in detection never implies propulsion.
                        func speed(_ v: CGFloat) -> CGFloat { max(-2.8 * h, min(2.8 * h, v / elapsed)) }
                        let measured = CGPoint(x: speed(shift.x), y: speed(shift.y))
                        aimSpeed =
                            time - lastAimChange < 0.165 ? aimSpeed.interpolate(to: measured, amount: 0.54) : .zero
                        lastAimChange = time
                    }
                    plan.edge = next
                    plan.end = next.point(x)
                    if let on = support { plan.launchX = on.nearest(plan.launchX + x - (aim?.end.x ?? x)) }
                    aim = plan
                }
            } else {
                miss()
            }
        }
        if (more || noticed != nil) && support != nil && !attached && loading == 0 && time - chosenAt > 0.6 {
            // A new object can divert a walk but cannot reverse a jump.
            if aim?.intent == .trot || (aim == nil && intent != .recover) {
                aim = nil; nextChoice = min(nextChoice, time + 0.19)
            }
        }
    }

    /// A stalled display never advances seconds of action in one frame.
    /// The residual fraction is used only by the presentation interpolator.
    package mutating func advance(by elapsed: Double) {
        guard elapsed.isFinite, elapsed > 0 else { return }
        remainder += min(0.25, elapsed)
        while remainder + 1e-10 >= Self.step {
            before = current
            tick(Self.step)
            remainder = max(0, remainder - Self.step)
        }
    }

    /// A tiny near-field signal is sufficient to acknowledge the user.
    /// Habituation prevents a resting pointer from freezing the simulation.
    package mutating func acknowledge(_ side: Int, touch: Bool = false) {
        guard side != 0 || touch else { return }
        guard time >= noticeAgain || touch else { return }
        noticeUntil = time + (touch ? 1.17 : 0.52)
        noticeAgain = time + (touch ? 2.8 : 3.6)
        attentionSide = side == 0 ? motor.face : (side > 0 ? 1 : -1)
        if touch {
            motor.impact(1.14)
            motor.balance(0.85 * attentionSide)
            energy = min(1, energy + 0.07)
        }
    }

    /// A jump requested by the player is an impulse in the same world.
    @discardableResult package mutating func jump() -> Bool {
        guard support != nil, world.top - foot.y - height > 0.12 * h else { return false }
        let lift = min(ability.jump * h * 0.89, world.top - foot.y - height)
        velocity.y = sqrt(2 * g * lift)
        velocity.x += motor.face * 0.32 * h
        liftOff = time
        support = nil; aim = nil; loading = 0; followGoal = nil
        intent = .jump
        return true
    }

    private mutating func detach() {
        releases += 1
        aimSpeed = .zero; lastAimChange = -100
        if support != nil {
            velocity.x += min(2 * h, max(-2 * h, followVelocity.x))
            velocity.y = min(1.3 * h, max(-2 * h, followVelocity.y))
        }
        attached = false; support = nil; loading = 0; skip = nil
        liftOff = time
        followGoal = nil; followVelocity = .zero; gripTarget = nil; otherTarget = nil
        intent = .descend
        aim = mind.refuge(from: foot, velocity: velocity, in: world, time: time)
    }

    private mutating func miss() {
        if let plan = aim { mind.remember(plan.end, on: plan.edge, time: time, failed: true) }
        aim = nil; loading = 0
        if support == nil { detach() } else { nextChoice = time + 0.15; intent = .consider }
    }

    private mutating func landed(on edge: Foothold, at x: CGFloat) {
        if let plan = aim, let obstacle = plan.obstacle, let r = obstacle.perch?.frame {
            let cleared = plan.side > 0 ? x > r.maxX : x < r.minX
            mind.remember(obstacle.point(r.midX), on: obstacle, time: time, failed: !cleared)
            if cleared { clearances += 1 }
        }
        if let plan = aim, let goal = plan.edge, goal.id != edge.id {
            mind.remember(plan.end, on: goal, time: time, failed: true)
        }
        let force = abs(velocity.y) / h
        motor.impact(force)
        support = edge; foot = edge.point(x)
        velocity.x *= min(0.89, edge.width / h)
        velocity.y = 0
        attached = false; skip = nil; gripTarget = nil; otherTarget = nil
        arrivals += 1
        mind.landed(at: foot, on: edge, time: time, scale: h)
        aim = nil; intent = .balance
        settle = min(0.35, 0.09 + force * 0.018)
        let curious = ability.actor.isCat && edge.width < h && mind.next() > 0.42
        nextChoice = time + settle + mind.next() * (isPursuing ? 0.16 : curious ? 1.45 : 0.42)
        gaze = min(0.6, max(-0.8, 0.5 - force * 0.14))
        glanceAt = time + 0.24
    }

    private mutating func choose(on base: Foothold) {
        decisions += 1
        aimSpeed = .zero; lastAimChange = -100
        if energy < 0.19 {
            intent = .recover
            nextChoice = time + 1.75 + 1.9 * mind.next()
            return
        }
        chased = keen ? lure : nil
        if let lure, keen {
            aim = mind.pursue(lure, from: foot, on: base, energy: energy, in: world, time: time)
            if aim == nil {
                // As near as the footholds allow. Stay a while and watch it.
                if reachedLure == nil { reachedLure = time; patience = 3 + 4 * Double(mind.next()) }
                chosenAt = time
                intent = .investigate
                nextChoice = time + 0.35 + 0.5 * mind.next()
                if abs(lure.x - foot.x) > 0.2 * h { motor.face = lure.x > foot.x ? 1 : -1 }
                return
            }
            // A way that was closed by a failed jump has opened again.
            reachedLure = nil
        } else {
            // With a moment to spare it may sit down, go and pat something,
            // or take a line of writing as a hurdle. Otherwise the planner.
            switch interest.decide(
                from: foot, on: base, facing: motor.face, height: height, energy: energy, in: world, time: time,
                body: ability)
            {
            case .stay(let seconds, let face)?:
                motor.face = face; chosenAt = time; intent = .investigate; nextChoice = time + seconds
                return
            case .go(let plan)?: aim = plan
            case nil:
                aim = mind.choose(
                    from: foot, on: base, facing: motor.face, energy: energy, in: world, time: time, around: lure)
            }
        }
        chosenAt = time; lastMoved = time
        guard let aim else { intent = .investigate; nextChoice = time + 0.61; return }
        let delta = aim.launchX - foot.x
        intent = abs(delta) > 0.18 * h ? .trot : aim.intent
        motor.face = abs(delta) > 0.095 * h ? (delta > 0 ? 1 : -1) : aim.side
    }

    private func approach(_ current: CGFloat, _ desired: CGFloat, by amount: CGFloat) -> CGFloat {
        current + min(amount, max(-amount, desired - current))
    }

    private mutating func groundStep(_ dt: CGFloat, on base: Foothold) -> CGFloat {
        // Inertia belongs to the moving window, not the presentation
        // spring that smooths observations between WindowServer samples.
        followVelocity.x *= exp(-14 * dt)
        followVelocity.y *= exp(-14 * dt)
        if let goal = followGoal {
            let t = min(1, dt * 32)
            let gap = foot.distance(to: goal)
            foot = gap < 0.4 ? goal : foot.interpolate(to: goal, amount: t)
            if foot == goal { followGoal = nil }
            velocity = .zero
            return 0
        }
        if keen, loading == 0, time - chosenAt > 0.2, let lure, chased.map({ $0.distance(to: lure) > 0.4 * h }) ?? true
        {
            // The pointer went somewhere else. Turn the run towards it
            // without stopping first. A jump in the air is not called back.
            aim = nil; nextChoice = min(nextChoice, time)
        }
        if aim == nil && time >= nextChoice && !influenced && settle == 0 { choose(on: base) }
        if influenced && loading == 0 {
            if time < noticeUntil && abs(velocity.x) < 0.29 * h { motor.face = attentionSide }
            aim = nil
            nextChoice = max(nextChoice, time + 0.24)
            intent = .investigate
        }
        var desired: CGFloat = 0
        if let plan = aim {
            let delta = plan.launchX - foot.x, distance = abs(delta)
            let sign: CGFloat = delta > 0 ? 1 : -1
            let aligned = cos(motor.pose.heading) * motor.face
            let pace = plan.pace * h * (tired ? 0.73 : 1)
            let running = plan.runningJump && velocity.x * plan.side > 0.69 * h && sign == plan.side
            if running && distance < 0.128 * abs(velocity.x) {
                // Compress over the last planted stride while preserving
                // momentum. A standing jump needs a longer weight shift.
                loading += dt
                desired = velocity.x
                intent = plan.intent
                if distance < max(0.018 * h, abs(velocity.x) * dt) || loading >= 0.137 {
                    launch(plan, base: base)
                    return 0
                }
            } else if distance > 0.065 * h && loading == 0 {
                motor.face = sign
                if aligned > 0.26 {
                    let brake = plan.runningJump && sign == plan.side ? pace : sqrt(2 * 9.3 * h * distance)
                    desired = min(brake, pace) * sign
                }
                if abs(velocity.x) > 0.16 * h { lastMoved = time }
                if time - lastMoved > 0.86 || time - chosenAt > 14 { miss() }
            } else if plan.intent == .trot {
                if abs(velocity.x) < h * 0.34 {
                    mind.remember(foot, on: base, time: time)
                    aim = nil; intent = .investigate
                    nextChoice = time + 0.22 + 0.81 * mind.next()
                }
            } else {
                motor.face = plan.side; intent = plan.intent
                if cos(motor.pose.heading) * plan.side > 0.72 {
                    loading += dt
                    let preload = plan.intent == .descend ? 0.065 : 0.126 + 0.038 * plan.lift / h
                    if loading >= preload {
                        launch(plan, base: base)
                        return 0
                    }
                }
            }
        }
        let decel = desired == 0 || desired * velocity.x <= 0 || abs(desired) < abs(velocity.x)
        velocity.x = approach(velocity.x, desired, by: (decel ? 12.8 : 6.5) * h * dt)
        let old = foot.x
        let next = base.nearest(old + velocity.x * dt)
        if (next == base.low && velocity.x < 0) || (next == base.high && velocity.x > 0) {
            if abs(velocity.x) > 0.5 * h { motor.balance(velocity.x / h) }
            velocity.x = 0
        }
        // A raised box which intersects the current floor has a solid side
        // when its top is within a jump and an arm's length. Catches are a
        // consequence of contact even if another goal was chosen.
        if abs(next - old) > 0.001,
            let impact = sideHit(
                from: foot, to: CGPoint(x: next, y: foot.y),
                lipWithin: (ability.jump + ability.reach - 0.06) * h)
        {
            foot.x = base.nearest(impact.x)
            if let side = impact.edge.side(impact.sign) {
                let endX = impact.edge.nearest(side + impact.sign * 0.34 * h)
                let high = impact.edge.y - foot.y
                let grip = high > h * min(0.84, ability.jump - 0.2)
                aim = Aim(
                    edge: impact.edge, end: impact.edge.point(endX), launchX: foot.x, lip: grip ? side : nil,
                    side: impact.sign, lift: min(ability.jump * h, high + (grip ? -0.53 : 0.18) * h), pace: ability.run,
                    intent: grip ? .climb : .jump)
                loading = 0; chosenAt = time; motor.face = impact.sign
            }
            velocity.x = 0
        } else {
            foot.x = next
        }
        return abs(foot.x - old) / h
    }

    private mutating func launch(_ plan: Aim, base: Foothold) {
        let impulse = max(0, min(plan.lift, world.top - foot.y - min(height, plan.edge?.headroom ?? height)))
        velocity.y = sqrt(2 * g * impulse)
        let gap = plan.end.y - foot.y
        let duration = max(0.14, velocity.y / g + sqrt(2 * max(0, impulse - gap) / g))
        let run = ability.run * h
        if plan.grips {
            let t = max(0.14, velocity.y / g * 0.88)
            velocity.x = min(1.25 * run, max(-1.25 * run, (plan.catchX(h) - foot.x) / t))
        } else if plan.intent == .fly {
            velocity.y = min(3.5 * h, max(1.52 * h, gap * 1.92))
            velocity.x = min(run, max(-run, (plan.end.x - foot.x) * 2.2))
        } else {
            velocity.x = min(1.32 * run, max(-1.32 * run, (plan.end.x - foot.x) / duration))
        }
        if plan.end.y < foot.y - 0.5 { skip = base.id }
        support = nil; loading = 0; liftOff = time; followVelocity = .zero
        energy = max(0, energy - 0.038 - 0.038 * impulse / h)
    }

    /// 사용자 결정(2026-12-18): 벽을 타지 않는다. A side is solid only where
    /// its lip can be gripped from here. A taller one, such as the side of
    /// a window, is backdrop: the body passes in front and never scales it.
    private func sideHit(from a: CGPoint, to b: CGPoint, lipWithin reach: CGFloat) -> (
        edge: Foothold, x: CGFloat, sign: CGFloat
    )? {
        let sign: CGFloat = b.x > a.x ? 1 : -1
        let margin = 0.27 * h
        guard abs(b.x - a.x) > 0.0001 else { return nil }
        var nearest: (Foothold, CGFloat, CGFloat)?
        for edge in world.rails where !edge.isFloor && edge.id != skip && edge.y > min(a.y, b.y) + h * 0.08 {
            guard let face = edge.side(sign) else { continue }
            let x = face - sign * margin
            guard (a.x - x) * sign <= 0.0001, (b.x - x) * sign >= 0,
                abs(a.x - x) < (nearest.map { abs(a.x - $0.1) } ?? .infinity)
            else { continue }
            let y = a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x)
            let base = sign > 0 ? edge.climbLeft : edge.climbRight
            guard y < edge.y - h * 0.08, y + 0.64 * h > (base ?? edge.y), edge.y - y <= reach else { continue }
            nearest = (edge, x, sign)
        }
        return nearest
    }

    private mutating func beginClimb(_ plan: Aim) {
        if plan.edge?.id != aim?.edge?.id {
            // An intervening lip can intercept the jump. Remember that
            // the intended destination was missed before adopting the grip.
            if let intended = aim, let edge = intended.edge {
                mind.remember(intended.end, on: edge, time: time, failed: true)
            }
            aimSpeed = .zero; lastAimChange = -100
        }
        let up = max(-0.12 * h, min(ability.climb * h, velocity.y))
        velocity = CGPoint(x: 0, y: up)
        support = nil; attached = true; attachedAt = time; catches += 1
        loading = 0; skip = nil; aim = plan; intent = plan.intent
        motor.face = plan.side
        catchHeight = foot.y
        motor.balance(0.83 * plan.side)
    }

    private var targetDrift: CGPoint {
        let confidence = exp(-max(0, time - lastAimChange - 0.05) * 18)
        return CGPoint(x: aimSpeed.x * confidence, y: aimSpeed.y * confidence)
    }
    private mutating func ascend(_ dt: CGFloat, _ plan: Aim) {
        guard let lip = plan.lip else { detach(); return }
        let remaining = (plan.end.y - foot.y) / h
        let grip = ability.reach
        let rate = ability.climb * h * (0.72 + 0.28 * energy) * (tired ? 0.79 : 1)
        // Alternating arm loads drive upward acceleration. Hands stay on
        // the wall between catches, then share one last stationary corner.
        let effort = 0.89 + 0.21 * sin(motor.pose.stride * 4 * .pi)
        let drift = targetDrift
        let desiredY = min(rate, max(0.23 * h, remaining * 4.5 * h))
        let rise = remaining <= 0 ? max(-2.6 * h, remaining * h * 21.6) : desiredY * effort
        velocity.y = approach(velocity.y, rise + drift.y, by: 10.3 * h * dt)
        let pull = max(0, min(1, (0.47 - remaining) / 0.405))
        let ease = pull * pull * (3 - 2 * pull)
        let aimX = plan.catchX(h) + (plan.end.x - plan.catchX(h)) * ease
        let desiredX = drift.x + min(2.4 * h, max(-2.4 * h, 12.8 * (aimX - foot.x)))
        velocity.x = approach(velocity.x, desiredX, by: 14.2 * h * dt)
        foot.x += velocity.x * dt
        let nextY = foot.y + velocity.y * dt
        foot.y = remaining >= 0 ? min(plan.end.y, nextY) : max(plan.end.y, nextY)
        func nextHold(_ phase: CGFloat) -> CGPoint {
            let step = h * 0.43
            let along = (foot.y - catchHeight) / step + phase
            let plant = floor(along)
            let u = max(0, min(1, (along - plant - 0.51) / 0.49))
            // Both hands arrive at the first hold. The second should
            // not jump down by half a rung when the grip takes weight.
            let reachY = catchHeight + grip * h + max(0, plant - phase + u * u * (3 - 2 * u)) * step
            let top = plan.end.y
            let free = reachY < top ? 0.064 * h * sin(u * .pi) : 0
            return CGPoint(x: lip - plan.side * free, y: min(top, reachY))
        }
        gripTarget = nextHold(0)
        otherTarget = nextHold(0.5)
        if let edge = plan.edge, abs(foot.y - plan.end.y) < 0.014 * h,
            abs(foot.x - plan.end.x) < 0.039 * h && edge.contains(foot.x, pad: 0.009 * h)
        {
            velocity.x -= drift.x
            velocity.y = -0.87 * h
            landed(on: edge, at: foot.x)
        } else if time - attachedAt > 3.0 + world.frame.height / max(1, rate) * 1.7 {
            miss()
        }
    }

    private mutating func airStep(_ dt: CGFloat) {
        let before = foot
        var ay = -g
        let run = ability.run * h
        let flying = aim?.intent == .fly
        if let plan = aim {
            let dx = plan.end.x - foot.x, dy = plan.end.y - foot.y
            let drift = targetDrift
            if flying {
                let distance = abs(dx) / h
                let cruise = min(world.top - height * 1.03, plan.end.y + h * min(0.55, distance * 0.91))
                let goalY = min(2.77 * h, max(-2.95 * h, 4.83 * (cruise - foot.y) + drift.y))
                let beat = sin(2 * .pi * motor.pose.flutter)
                ay = min(1.38 * g, max(-g, 9 * (goalY - velocity.y) + 0.19 * g * beat))
                velocity.x = approach(velocity.x, min(run, max(-run, dx * 4.8 + drift.x)), by: dt * 9 * h)
                if distance < 0.29 && abs(dy) < h * 0.31 && velocity.y < 0.07 * h { ay = -g * 0.46 }
                if plan.inOpenAir && distance < 0.37 && abs(dy) < 0.64 * h {
                    mind.remember(foot, on: nil, time: time)
                    // Keep the current velocity through the bank. The wings
                    // brake naturally as a new landing moves into range.
                    aim = mind.refuge(from: foot, velocity: velocity, in: world, time: time)
                    if let landing = aim {
                        motor.face = landing.side
                        aim?.intent = .fly
                        liftOff = time
                    }
                    intent = aim?.intent ?? .descend
                }
                if time - liftOff > 2 + 1.6 * world.frame.width / run + world.frame.height / (2 * h) { miss() }
            } else if plan.grips, let lip = plan.lip {
                let x = plan.catchX(h)
                let horizontal = (x - foot.x) * plan.side
                // The hands take the lip itself, never the face below it.
                let inReach = dy <= (ability.reach + 0.05) * h
                let reachable = horizontal >= -0.14 * h && horizontal < 0.57 * h && dy > h * 0.13 && inReach
                if reachable {
                    gripTarget = CGPoint(x: lip, y: min(plan.end.y, foot.y + ability.reach * h))
                    if horizontal < 0.055 * h && (velocity.y < 1.9 * h || dy < 0.58 * h) {
                        beginClimb(plan)
                        return
                    }
                }
                let goal = min(1.25 * run, max(-1.25 * run, (x - foot.x) / max(0.06, velocity.y / g)))
                velocity.x = approach(velocity.x, goal, by: dt * h * 5.2)
            } else {
                let t = velocity.y / g + sqrt(max(0, velocity.y * velocity.y - 2 * g * dy)) / g
                if t > 0.02 {
                    let lead = drift.x * min(1, 0.32 / t)
                    let goal = max(-run * 1.38, min(run * 1.38, dx / t + lead))
                    velocity.x = approach(velocity.x, goal, by: dt * h * 3.7)
                }
            }
        }
        foot.x += velocity.x * dt
        foot.y += velocity.y * dt + 0.5 * ay * dt * dt
        velocity.y = max(-8.6 * h, velocity.y + ay * dt)
        let crown = world.top - min(height, aim?.edge?.headroom ?? height)
        if foot.y > crown { foot.y = max(world.ground.y, crown); velocity.y = min(velocity.y, 0) }
        let left = min(before.x, world.ground.low), right = max(before.x, world.ground.high)
        if foot.x < left || foot.x > right {
            foot.x = max(left, min(right, foot.x))
            if aim?.inOpenAir != true {
                velocity.x = -0.53 * velocity.x
                motor.face = velocity.x > 0 ? 1 : -1
                motor.balance(velocity.x / h)
            }
        }
        // Feet that will be above the lip by the time they are over it are
        // not stopped a quarter of a body short of the corner.
        func clears(_ lip: CGFloat) -> Bool {
            let t = 0.27 * h / max(1, abs(velocity.x))
            return lip <= 0.24 * h && velocity.y > 0 && velocity.y * t - 0.5 * g * t * t > lip
        }
        if !flying, let hit = sideHit(from: before, to: foot, lipWithin: (ability.reach + 0.05) * h),
            !clears(hit.edge.y - foot.y)
        {
            foot.x = hit.x
            if let face = hit.edge.side(hit.sign), hit.edge.y - foot.y > 0.24 * h, velocity.y > -3.5 * h {
                let end = hit.edge.point(face + hit.sign * 0.34 * h)
                beginClimb(
                    Aim(
                        edge: hit.edge, end: end, launchX: before.x, lip: face,
                        side: hit.sign, lift: 0, pace: ability.run, intent: .climb))
                return
            }
            velocity.x *= -0.17
        }
        if let (edge, x) = world.impact(from: before, to: foot, passing: skip) {
            landed(on: edge, at: x)
        } else if foot.y <= world.ground.y && velocity.y <= 0 {
            landed(on: world.ground, at: foot.x)
        }
    }

    private mutating func tick(_ dt: CGFloat) {
        time += dt
        if let lure {
            // A hand resting on the mouse is not a new destination.
            if lureSeen.map({ $0.distance(to: lure) > 0.3 * h }) ?? true { lureSeen = lure; reachedLure = nil }
        } else {
            // Switching to independent exploration can divert a run, but
            // must not interrupt a committed takeoff or release a grip.
            if chased != nil && support != nil && loading == 0 && !attached {
                aim = nil
                nextChoice = min(nextChoice, time)
            }
            lureSeen = nil; reachedLure = nil; chased = nil
        }
        settle = max(0, settle - dt)
        let oldFoot = foot
        var traveled: CGFloat = 0
        if let on = support {
            traveled = groundStep(dt, on: on)
        } else if attached, let plan = aim {
            ascend(dt, plan)
        } else {
            gripTarget = nil; otherTarget = nil; airStep(dt)
        }
        let resting = support != nil && abs(velocity.x) < h * 0.05 && loading == 0
        let cost = attached ? 0.083 : (aim?.intent == .fly ? 0.052 : 0.019 + abs(velocity.x) / h * 0.015)
        energy = min(
            1, max(0, energy + dt * (resting ? (intent == .recover ? 0.33 : 0.122) : -cost * (tired ? 1.75 : 1))))
        if time > glanceAt {
            glanceAt = time + 0.43 + 0.75 * mind.next()
            gaze = mind.next() * 1.28 - 0.44
        }
        if let goal = aim {
            let delta = abs(goal.end.x - foot.x)
            motor.aim = atan2(goal.end.y - foot.y - 0.16 * h, max(0.27 * h, delta))
        } else if let lure, keen, support != nil, time >= noticeUntil {
            // Waiting beside the pointer, the eyes stay on it.
            motor.aim = atan2(lure.y - foot.y - 0.8 * height, max(0.27 * h, abs(lure.x - foot.x)))
        } else {
            motor.aim = time < noticeUntil ? 0.49 : gaze
        }
        if let look = interest.drive(
            &motor, foot: foot, height: height, support: support,
            busy: keen || influenced || aim != nil, time: time)
        {
            motor.aim = look
        }
        let limit = min(h, (world.top - foot.y) / 1.045)
        let targetH = min(limit, support?.headroom ?? aim?.edge?.headroom ?? h)
        height = max(min(limit, h * 0.42), min(limit, height + (targetH - height) * (1 - exp(-9 * dt))))
        if let edge = support {
            shadow = edge.y
        } else if attached {
            shadow = nil
        } else {
            let closest = world.impact(from: foot, to: CGPoint(x: foot.x, y: world.ground.y), passing: skip)?.0
            shadow = closest?.y
        }
        let gap = max(0, (foot.y - (shadow ?? world.ground.y)) / h)
        let hand = gripTarget.map { CGPoint(x: ($0.x - foot.x) / height, y: ($0.y - foot.y) / height) }
        let second = otherTarget.map { CGPoint(x: ($0.x - foot.x) / height, y: ($0.y - foot.y) / height) }
        let localV = CGPoint(x: velocity.x / h, y: velocity.y / h)
        let speed = support == nil ? localV : CGPoint(x: localV.x, y: (foot.y - oldFoot.y) / (dt * h))
        let landing = support ?? (velocity.y < 0 && gap < 1.25 ? aim?.edge : nil)
        let footing = landing.map { ($0.perch?.frame.width ?? h) / (h * 0.71) } ?? 1
        motor.step(
            dt, body: ability, velocity: speed, traveled: traveled, gap: gap,
            windup: min(1, loading * 10), climbing: attached, hold: hand, second: second, air: support == nil,
            flight: aim?.intent == .fly && support == nil, energy: energy,
            attention: influenced || aim != nil ? 1 : 0.33, footing: footing,
            observed: time < noticeUntil && support != nil)
    }
}
