import Foundation
import CoreGraphics

package struct LiveSample: Equatable, Sendable {
    package var foot: CGPoint
    package var height: CGFloat
    package var motion: LiveMotion
    package var shadow: CGFloat?
    package var airborne: Bool
    package var ball: LooseBall?
    func blend(to b: Self, amount f: CGFloat) -> Self {
        var result = b
        result.foot = foot.interpolate(to: b.foot, amount: f)
        result.height = height + (b.height - height) * f
        if let ball, let end = b.ball {
            result.ball = ball.interpolating(to: end, by: f)
        } else {
            result.ball = f < 0.5 ? ball : b.ball
        }
        result.motion = motion.blended(toward: b.motion, by: f)
        if let y = shadow, let z = b.shadow, abs(z - y) < height * 0.3 { result.shadow = y + (z - y) * f }
        return result
    }
}

/// A fixed-step dynamics world independent of AppKit, wall time, rendering
/// rate, and recognition cadence. All memory is local to one play session.
package struct PlaySimulation: Sendable {
    package static let step: Double = 1.0 / 120
    /// The most one frame on screen moves play on (FreePlay): a frame held
    /// up for longer leaves play that much behind the clock.
    package static let frameLimit: Double = 0.083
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
        var visible = looseBall
        if let pass, let handling = pass.handling, time - pass.start < pass.windup {
            visible = handling.windup(pass, at: (time - pass.start) / pass.windup)
        }
        return LiveSample(foot: foot, height: height, motion: motor.pose, shadow: shadow, airborne: support == nil, ball: visible)
    }
    private let ability: Ability
    private let stage: Stage
    private var request: (action: PlayRequest, at: CGPoint?, until: Double)?
    private var pass: Pass?
    private var ride: PoleRide?
    private var swing: RopeSwing?
    private var flight: JetFlight?
    /// Lines the acrobat may still throw before coming down.
    private var linesLeft = 0
    private var nextLine = 0.0
    private var lineSide: CGFloat = 1
    /// A somersault on the way down: when it started, how long it takes,
    /// and which way round (2π forward, -2π backward).
    private var flip: (start: Double, duration: Double, spin: CGFloat)?
    /// A way off the top of a divider, chosen as the hands get there and
    /// taken once the body has gathered for it. Nil: slide back down.
    private var exit: PoleDismount?
    /// On a slide down a tall line, the height at which to kick off it.
    private var kickAt: CGFloat?
    /// The way off a divider now being flown. See PoleDismount.swift.
    private var leaving: PoleDismount?
    /// Dividers taken in a row by leaping from one to the next.
    private var chained = 0
    package private(set) var dismounts = 0
    /// The last way off a divider, and where the feet were as it began.
    private(set) var lastWayOff: (move: PoleDismount.Move, from: CGPoint, to: CGPoint)?
    /// The next landing is taken braced, and when the last one was.
    private var heroLanding = false
    private var braced: Double?
    private var nextTrick = 0.0
    private var manualTurnUntil = 0.0
    private var nextApproach = 0.0
    package private(set) var looseBall: LooseBall?
    package private(set) var returns = 0
    package private(set) var banks = 0
    package private(set) var rides = 0
    package var isOnPole: Bool { ride != nil }
    package var isPlayingCatch: Bool { pass != nil }
    private var occupied: Bool {
        pass != nil || ride != nil || swing != nil || flight != nil || request != nil || hold != nil
    }
    private var following: Bool { keen && !occupied && time >= manualTurnUntil }
    package var trickTitle: String? {
        if let exit, ride != nil { return exit.gatherTitle }
        if let ride { return ride.descending ? "폴을 타고 내려오는 중" : "폴을 잡고 올라가는 중" }
        if let leaving, support == nil { return leaving.flightTitle }
        if let swing { return swing.bitten ? "줄에 매달려 건너는 중" : "줄을 던져 거는 중" }
        if let flight {
            switch flight.phase {
            case .crouch: return "추진기 시동을 거는 중"
            case .climb: return "추진기로 날아오르는 중"
            case .cruise: return "추진기로 날아가는 중"
            case .hover: return "손바닥 추진기로 떠 있는 중"
            case .descend: return "착지 지점으로 내려가는 중"
            }
        }
        if support == nil, let flip, time >= flip.start {
            return flip.spin < 0 ? "벽을 차고 뒤로 공중제비를 도는 중" : "공중제비를 도는 중"
        }
        if support == nil && linesLeft > 0 { return "다음 줄을 걸 곳을 찾는 중" }
        if let braced, time - braced < 0.95 { return "한 손을 짚고 착지하는 중" }
        if actor == .jet && intent == .fly { return "추진기로 날아가는 중" }
        if let hold { return hold.thrown == nil ? "던질 곳을 겨누는 중" : "공을 던지는 중" }
        if let pass {
            if pass.caught { return actor == .soccer ? "발바닥으로 공을 멈추는 중" : "두 손으로 공을 받아 안는 중" }
            if let expected = pass.catchTime, let ball = looseBall, pass.pickup == nil, ball.age < expected + 0.14 {
                return actor == .soccer ? "벽 패스를 받는 중" : "돌아오는 공을 기다리는 중"
            }
            if actor == .corgi, let pickup = pass.pickup {
                if pass.delivering != nil { return "테니스공을 내려놓는 중" }
                return time - pickup < 0.52 ? "테니스공을 무는 중" : "공을 물고 돌아오는 중"
            }
            if pass.pickup != nil {
                if let handling = pass.handling { return handling.pickupCaption }
                return actor == .soccer ? "발로 공을 멈추는 중" : "다시 집어 드는 중"
            }
            if looseBall == nil { return pass.banked ? (actor.bankTitle ?? actor.throwTitle) : actor.throwTitle }
            return actor.playsBall ? "공을 따라가는 중" : actor.throwTitle
        }
        if request?.action == .pole { return "세로선으로 다가가는 중" }
        if request?.action == .bank { return "벽과 거리를 맞추는 중" }
        return nil
    }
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
    /// A pass the player is aiming by hand. See the end of this file.
    private var hold: AimHold?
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
        self.stage = stage
        nextTrick = (actor.playsBall || actor == .silk || actor == .jet ? 5 : 11) + Double(seed % 7)
        self.velocity = velocity
        mind = Curiosity(ability, seed: seed)
        motor = MotorControl(right: right)
        interest = Interest(actor, stage: stage, seed: seed)
        if let continuing { motor.pose = continuing.withoutPlayObjects }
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
        if let trip = ride { followPole(trip, in: map) }
        if var rope = swing {
            if rope.follow(map) { swing = rope } else { letGo(rope, chain: false) }
        }
        if var trip = flight { trip.follow(map, height: height); flight = trip }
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
            interest.poke(at: time)
            motor.impact(1.14)
            motor.balance(0.85 * attentionSide)
            energy = min(1, energy + 0.07)
        }
    }

    /// A push at the shoulders from the player. The same notice as a touch,
    /// with a sway the body has to catch.
    package mutating func shove(_ side: Int) {
        acknowledge(side, touch: true)
        motor.balance(2.3 * attentionSide)
    }

    /// One turn of the repertoire, by name, where it stands: for a preview,
    /// a check, or a player who asks for it. False when it cannot just now.
    @discardableResult package mutating func perform(_ name: String) -> Bool {
        guard !occupied, let base = support, !attached, loading == 0, abs(velocity.x) < 0.6 * h,
            let seconds = interest.begin(name, from: foot, on: base, facing: motor.face, time: time)
        else { return false }
        aim = nil; chosenAt = time; intent = .investigate
        nextChoice = time + seconds
        return true
    }

    /// A jump requested by the player is an impulse in the same world.
    @discardableResult package mutating func jump() -> Bool {
        if ride != nil || swing != nil || flight != nil {
            detach()
            velocity = CGPoint(x: -motor.face * 1.08 * h, y: h)
            aim = nil
            return true
        }
        guard support != nil, world.top - foot.y - height > 0.12 * h else { return false }
        request = nil
        hold = nil
        if looseBall == nil { pass = nil }
        manualTurnUntil = 0
        let lift = min(ability.jump * h * 0.89, world.top - foot.y - height)
        velocity.y = sqrt(2 * g * lift)
        velocity.x += motor.face * 0.32 * h
        liftOff = time
        support = nil; aim = nil; loading = 0; followGoal = nil
        intent = .jump
        return true
    }

    private mutating func detach() {
        ride = nil; swing = nil; flight = nil
        linesLeft = 0; flip = nil; heroLanding = false
        exit = nil; kickAt = nil; leaving = nil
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
        leaving = nil; chained = 0
        settle = min(0.35, 0.09 + force * 0.018)
        let curious = ability.actor.isCat && edge.width < h && mind.next() > 0.42
        nextChoice = time + settle + mind.next() * (isPursuing ? 0.16 : curious ? 1.45 : 0.42)
        gaze = min(0.6, max(-0.8, 0.5 - force * 0.14))
        glanceAt = time + 0.24
        linesLeft = 0; flip = nil
        if heroLanding {
            // One knee and one hand down, held for a beat, then up.
            heroLanding = false
            braced = time
            velocity.x = 0
            nextChoice = max(nextChoice, time + 1.05)
        }
        if ability.wheels, force > GamstCues.crashImpact { crash(after: force, on: edge) }
    }

    /// On a scooter, a hard landing now and then throws him over the
    /// handlebar ("crash", Antics/Gamst.swift): not twice within a minute or
    /// so, counting a crash he was asked for or did of his own (Interest.start),
    /// and only where he lands with room ahead for all of it and behind
    /// for the scooter (its `reach`), so never over the end of a window or
    /// off the side of the screen.
    private mutating func crash(after force: CGFloat, on edge: Foothold) {
        guard interest.playful, time >= interest.crashFree,
            let turn = repertoire.antics.first(where: { $0.name == "crash" }),
            turn.placement(at: foot.x, facing: motor.face, on: edge, height: h) == .here,
            mind.next() < GamstCues.crashChance,
            let seconds = interest.begin("crash", from: foot, on: edge, facing: motor.face, time: time)
        else { return }
        let rest = GamstCues.crashRest
        interest.crashFree = time + seconds + rest.lowerBound + (rest.upperBound - rest.lowerBound) * Double(mind.next())
        velocity.x = 0
        aim = nil; chosenAt = time; intent = .investigate
        nextChoice = time + seconds
    }

    private mutating func choose(on base: Foothold) {
        decisions += 1
        aimSpeed = .zero; lastAimChange = -100
        if energy < 0.19 {
            intent = .recover
            nextChoice = time + 1.75 + 1.9 * mind.next()
            return
        }
        if spontaneous(on: base) { return }
        chased = following ? lure : nil
        if let answer = interest.react(
            from: foot, on: base, facing: motor.face, height: height, energy: energy, in: world, time: time,
            body: ability)
        {
            // The player touched it a moment ago, and it has an answer.
            switch answer {
            case .stay(let seconds, let face):
                motor.face = face; chosenAt = time; intent = .investigate; nextChoice = time + seconds
                return
            case .go(let plan): aim = plan
            }
        } else if let lure, following {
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
        let h = world.scale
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
        if let traveled = playStep(dt, on: base) { return traveled }
        if following, loading == 0, time - chosenAt > 0.2, let lure, chased.map({ $0.distance(to: lure) > 0.4 * h }) ?? true
        {
            // The pointer went somewhere else. Turn the run towards it
            // without stopping first. A jump in the air is not called back.
            aim = nil; nextChoice = min(nextChoice, time)
        }
        if !occupied && aim == nil && time >= nextChoice && !influenced && settle == 0 { choose(on: base) }
        if influenced && !occupied && loading == 0 && time >= manualTurnUntil {
            if time < noticeUntil && abs(velocity.x) < 0.29 * h && interest.turn == nil { motor.face = attentionSide }
            aim = nil
            nextChoice = max(nextChoice, time + 0.24)
            intent = .investigate
        }
        var desired: CGFloat = 0
        if let plan = aim {
            let delta = plan.launchX - foot.x, distance = abs(delta)
            let sign: CGFloat = delta > 0 ? 1 : -1
            let aligned = cos(motor.pose.heading) * motor.face
            // A scooter keeps its speed however tired the rider is.
            let pace = plan.pace * h * (tired && !ability.wheels ? 0.73 : 1)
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
                // On wheels the turn waits: it brakes to a stop, turns
                // round and sets off, rather than run on backwards.
                let reversing = ability.wheels && velocity.x * sign < 0 && abs(velocity.x) > 0.12 * h
                if !reversing { motor.face = sign }
                if reversing {
                    desired = 0
                } else if aligned > 0.26 {
                    let stopping: CGFloat = ability.wheels ? 4.6 : 9.3
                    let brake = plan.runningJump && sign == plan.side ? pace : sqrt(2 * stopping * h * distance)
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
        // A scooter gathers speed and sheds it more slowly than legs.
        let rate: CGFloat = ability.wheels ? (decel ? 5.4 : 2.5) : (decel ? 12.8 : 6.5)
        velocity.x = approach(velocity.x, desired, by: rate * h * dt)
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
                let grip = !ability.wheels && high > h * min(0.84, ability.jump - 0.2)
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
        let h = world.scale, g = h * ability.gravity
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
        leaving = nil; flip = nil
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
        let h = world.scale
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
        let h = world.scale, g = h * ability.gravity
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
        if request?.action == .pole, velocity.y >= 0 {
            let handY = foot.y + poleReach * h
            if let line = world.poles.first(where: { line in
                abs(line.x - foot.x) < 0.4 * h && handY >= line.rect.minY + 0.08 * h && handY < line.rect.maxY
                    && (request?.at.map { p in abs(p.x - line.x) <= 18 } ?? true)
            }), catchPole(line, side: foot.x < line.x ? 1 : -1) { return }
        }
        if let move = leaving, move.move == .transfer, takeNextLine(move) { return }
        // Half way round a somersault the hands are on the shins, not
        // reaching for the lip of a box.
        let turning = flip.map { time >= $0.start && time < $0.start + $0.duration } ?? false
        if !flying, !turning, let hit = sideHit(from: before, to: foot, lipWithin: (ability.reach + 0.05) * h),
            !clears(hit.edge.y - foot.y)
        {
            foot.x = hit.x
            if !ability.wheels, let face = hit.edge.side(hit.sign), hit.edge.y - foot.y > 0.24 * h, velocity.y > -3.5 * h {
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
        let h = world.scale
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
        if hold != nil { advanceAim(dt) }
        if pass != nil { advancePass(dt) }
        let oldFoot = foot
        var traveled: CGFloat = 0
        if swing != nil {
            swingStep(dt)
        } else if flight != nil {
            flightStep(dt)
        } else if let on = support {
            traveled = groundStep(dt, on: on)
        } else if ride != nil {
            rideStep(dt)
        } else if attached, let plan = aim {
            ascend(dt, plan)
        } else {
            gripTarget = nil; otherTarget = nil
            if !throwNextLine() { airStep(dt) }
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
        } else if let lure, following, support != nil, time >= noticeUntil {
            // Waiting beside the pointer, the eyes stay on it.
            motor.aim = atan2(lure.y - foot.y - 0.8 * height, max(0.27 * h, abs(lure.x - foot.x)))
        } else {
            motor.aim = time < noticeUntil ? 0.49 : gaze
        }
        if let look = interest.drive(
            &motor, foot: foot, height: height, support: support,
            busy: occupied || following || influenced || aim != nil,
            pressed: occupied || (following && !interest.isReacting) || distracted || aim != nil, time: time)
        {
            motor.aim = look
        }
        if let ball = looseBall {
            motor.aim = atan2(ball.center.y - foot.y - height * 0.68, max(0.24 * h, abs(ball.center.x - foot.x)))
        } else if let exit, ride != nil {
            // Gathered at the top, the eyes are on where it is going.
            motor.aim = atan2(exit.end.y - foot.y - 0.16 * h, max(0.27 * h, abs(exit.end.x - foot.x)))
        } else if let ride {
            motor.aim = ride.descending ? -0.74 : 0.79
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
            observed: time < noticeUntil && support != nil && !occupied, onPole: ride != nil)
        if ride != nil {
            motor.pose.poleGrip = motor.pose.grip
            motor.pose.poleReach = poleReach
        } else {
            motor.pose.poleGrip = min(motor.pose.grip, max(0, motor.pose.poleGrip - dt * 3.8))
        }
        poseTrick(dt)
    }
}

// MARK: - Player requests and games with loose objects

extension PlaySimulation {
    /// Queue during a jump instead of cancelling gravity. Explicit input
    /// takes precedence over idle turns and a resting pointer.
    @discardableResult
    package mutating func play(_ action: PlayRequest, at point: CGPoint? = nil) -> Bool {
        if let point, !point.x.isFinite || !point.y.isFinite { return false }
        switch action {
        case .pole:
            guard actor.canRide(stage: stage), world.poles.contains(where: {
                PoleRide.limits($0, in: world, reach: poleReach) != nil
            }) else { return false }
        case .swing: guard actor == .silk else { return false }
        case .boost: guard actor == .jet else { return false }
        case .turn(let name):
            guard let turn = repertoire.antics.first(where: { $0.name == name }),
                !turn.cheeky || (isCheeky && (actor != .original || stage.isAdult)) else { return false }
        case .toss, .bank: guard !actor.onWheels else { return false }
        }
        if ride != nil || swing != nil || flight != nil { detach() }
        if support != nil { aim = nil; loading = 0 }
        request = (action, point, time + 14)
        nextChoice = time
        nextApproach = 0
        manualTurnUntil = 0
        nextTrick = time + 13
        return true
    }

    /// An aiming gesture only starts on a planted foot, without a live
    /// projectile or a queued action competing for the next step.
    package var canAim: Bool { !actor.onWheels && support != nil && !occupied && !attached }

    /// A dotted path is a short simulation, including the first rebound.
    /// Moving the pointer never consumes randomness or changes the world.
    package func previewToss(to point: CGPoint) -> [CGPoint] {
        guard canAim, let base = support, point.x.isFinite, point.y.isFinite else { return [] }
        let h = world.scale
        let coast = velocity.x * abs(velocity.x) / (27 * h)
        let from = base.point(foot.x + coast)
        var ball = Pass.launch(actor: actor, stage: stage, from: from, height: height, in: world, wall: false, target: point,
            direction: motor.face, power: 0.5, arc: 0.5, time: time).ball
        var path = [ball.center]
        for step in 1...162 {
            let hits = ball.hits
            let speed = ball.speed.y
            ball.move(Self.step, in: world)
            let contact = hits != ball.hits || (speed < 0 && ball.speed.y >= 0)
            if step.isMultiple(of: 4) || contact { path.append(ball.center) }
            if ball.resting || ball.hits >= 2 || (step > 30 && speed < 0 && ball.speed.y >= 0) { break }
        }
        return path
    }

    private var poleReach: CGFloat { min(0.93, ability.reach) }

    /// Start where the user actually released the character. A drop onto
    /// the upper part of a divider goes straight into a slide.
    @discardableResult
    package mutating func grabPole(at point: CGPoint) -> Bool {
        guard actor.canRide(stage: stage), pass == nil, swing == nil, flight == nil, !attached,
            let line = world.poles.filter({ $0.rect.insetBy(dx: -12, dy: -2).contains(point) })
                .min(by: { abs($0.x - point.x) < abs($1.x - point.x) }),
            let (bottom, top) = PoleRide.limits(line, in: world, reach: poleReach),
            abs(foot.x - line.x) <= 0.48 * h, foot.y >= bottom - 0.35 * h, foot.y <= top + 0.45 * h
        else { return false }
        let side: CGFloat = foot.x > line.x || line.x < world.ground.low + 0.26 * h ? -1 : 1
        return catchPole(line, side: side)
    }

    private mutating func catchPole(_ line: PlayPole, side: CGFloat) -> Bool {
        guard let (bottom, top) = PoleRide.limits(line, in: world, reach: poleReach),
            world.ground.contains(line.x - side * 0.245 * h)
        else { return false }
        let descending = foot.y > bottom + (top - bottom) * 0.58
        let y = max(bottom, min(top, foot.y))
        ride = PoleRide(line: line, side: side, bottom: bottom, top: top, descending: descending, origin: y)
        exit = nil; leaving = nil; flip = nil
        foot.y = y
        if let trip = ride, descending { planKick(trip, chance: actor.flipsOffWalls ? 0.5 : 0.3) } else { kickAt = nil }
        rides += 1
        attached = true
        attachedAt = time
        motor.face = side
        velocity = .zero
        support = nil; aim = nil; skip = nil; followGoal = nil; loading = 0
        request = nil
        intent = .climb
        gripTarget = CGPoint(x: line.x, y: y + poleReach * h)
        otherTarget = gripTarget
        return true
    }

    private mutating func spontaneous(on base: Foothold) -> Bool {
        guard !actor.onWheels, isPlayful, isCurious, !keen, !occupied, time >= nextTrick, !tired, energy > 0.39,
            interest.turn == nil, interest.current == nil, base.width > h * 0.58
        else { return false }
        let pick = mind.next()
        let action: PlayRequest
        if actor == .silk && pick < 0.64 { action = .swing }
        else if actor == .jet && pick < 0.62 { action = .boost }
        else if actor.canRide(stage: stage), !world.poles.isEmpty, pick < (actor.playsBall ? 0.24 : 0.64) {
            action = .pole
        } else {
            action = actor.playsBall && !world.poles.isEmpty && pick < 0.69 ? .bank : .toss
        }
        let accepted = play(action)
        nextTrick = time + (actor.playsBall ? 10 : 19) + 9 * mind.next()
        return accepted
    }

    /// Drive toward the current object through the same side contacts,
    /// takeoffs, footholds and landings as ordinary walking. Replan only
    /// on the ground and at most a few times per second.
    private mutating func approachObject(_ point: CGPoint, on base: Foothold) {
        let h = world.scale
        guard loading == 0, time >= nextApproach, aim == nil || aim?.intent == .trot else { return }
        nextApproach = time + 0.19
        let x = base.nearest(point.x)
        if abs(point.y - base.y) < 0.28 * h && abs(point.x - x) < 0.36 * h {
            aim = Aim(edge: base, end: base.point(x), launchX: x, side: x > foot.x ? 1 : -1,
                lift: 0, pace: ability.run, intent: .trot)
        } else {
            aim = mind.pursue(point, from: foot, on: base, energy: energy, in: world, time: time)
            if aim == nil && point.y < base.y - 0.25 * h && !base.isFloor {
                // A divider can be directly under a long shelf. The sides
                // need not be within reach to drop through a one-way ledge.
                let ground = world.ground.point(point.x)
                aim = Aim(edge: world.ground, end: ground, launchX: base.nearest(point.x),
                    side: point.x > foot.x ? 1 : -1, lift: 0, pace: ability.run, intent: .descend)
            }
        }
        if let aim {
            intent = aim.intent
            motor.face = abs(aim.launchX - foot.x) > 0.07 * h ? (aim.launchX > foot.x ? 1 : -1) : aim.side
            chosenAt = time
            lastMoved = time
        }
    }

    private mutating func stopForPlay(_ dt: CGFloat, on base: Foothold) -> CGFloat {
        aim = nil; loading = 0
        let old = foot.x
        velocity.x = approach(velocity.x, 0, by: 13.5 * dt * h)
        foot.x = base.nearest(old + velocity.x * dt)
        intent = .investigate
        return abs(foot.x - old) / h
    }

    /// On a wide monitor a pass from the centre would stop well short
    /// of the edge. Walk into range, and step back from an adjacent line.
    private func positionForBank(on base: Foothold) -> CGPoint? {
        let h = world.scale
        let floor = foot.y
        let start = foot.x
        let lines = world.poles.filter { $0.rect.maxY > floor + 0.18 * h && $0.rect.minY < floor + 1.62 * h }
        let nearest = lines.min { abs($0.x - start) < abs($1.x - start) }
        let boundary = start < world.frame.midX ? world.frame.minX : world.frame.maxX
        let x = nearest?.x ?? boundary
        let gap = abs(x - start)
        // Enter the two-way passing range before braking. A throw from
        // farther away can reach the divider but not return to the player.
        let range: CGFloat = actor.playsBall ? 4.25 : 5.75
        guard gap < 1.05 * h || gap > range * h else { return nil }
        let sign: CGFloat = start < x ? -1 : 1
        var goal = x + sign * 2.74 * h
        if abs(base.nearest(goal) - x) < h { goal = x - sign * 2.74 * h }
        if base.contains(goal) || abs(base.nearest(goal) - x) > 1.15 * h && abs(base.nearest(goal) - x) < range * h {
            return base.point(goal)
        }
        return world.ground.point(goal)
    }

    /// Take a short step back when a toy lands under the body. Pick the
    /// other side if there is no room to stand near the end of a shelf.
    /// No new route is needed for a step along the current support.
    private mutating func lineUpForToy(_ x: CGFloat, reach: ClosedRange<CGFloat>, on base: Foothold, dt: CGFloat) -> CGFloat? {
        let coast = velocity.x * abs(velocity.x) / (27 * h)
        let stop = base.nearest(foot.x + coast)
        var side: CGFloat = abs(x - stop) < 0.02 * height ? motor.face : (x > stop ? 1 : -1)
        let near = height * reach.lowerBound, far = height * reach.upperBound
        func place(_ side: CGFloat) -> CGFloat {
            base.nearest(x - side * max(near, min(far, side * (x - stop))))
        }
        var target = place(side)
        if (x - target) * side < near - 0.02 * height, (place(-side) - x) * side >= near - 0.02 * height {
            side = -side
            target = place(side)
        }
        motor.face = side
        let delta = target - foot.x
        let tolerance: CGFloat = actor == .soccer ? 0.008 : 0.022
        guard abs(delta) > tolerance * height || abs(velocity.x) > 0.22 * h else { return nil }
        aim = nil
        loading = 0
        let old = foot.x
        let speed = min(1.68 * h, sqrt(27 * h * abs(delta)))
        velocity.x = approach(velocity.x, delta < 0 ? -speed : speed, by: 13.5 * h * dt)
        foot.x = base.nearest(old + velocity.x * dt)
        intent = .investigate
        return abs(foot.x - old) / h
    }

    private mutating func playStep(_ dt: CGFloat, on base: Foothold) -> CGFloat? {
        let h = world.scale
        if hold != nil { return stopForPlay(dt, on: base) }
        if let pass {
            // The arm of an aimed pass follows through before the legs go after it.
            if let thrown = pass.byHand, time - thrown.began < Double(PassPose.recover) {
                return stopForPlay(dt, on: base)
            }
            if actor == .corgi, let pickup = pass.pickup, time - pickup >= 0.52 {
                if pass.delivering != nil { return stopForPlay(dt, on: base) }
                // The home ledge may have gone away during the chase.
                let target = time - pickup > 6 ? world.ground.point(pass.home.x) : pass.home
                if abs(foot.x - target.x) <= 0.20 * h && abs(foot.y - target.y) < 0.17 * h || time - pickup > 10 {
                    self.pass?.delivering = time
                    return stopForPlay(dt, on: base)
                }
                approachObject(target, on: base)
                return nil
            }
            guard let ball = looseBall, pass.pickup == nil, ball.age > 0.18 else { return stopForPlay(dt, on: base) }
            let d = ball.center.x - foot.x
            if let expected = pass.catchTime, ball.age < expected + 0.14 {
                let arrival = d * pass.side / height
                let receiveAt: CGFloat = actor == .soccer ? 0.091 : 0.65
                let tolerance: CGFloat = actor == .soccer ? 0.065 : 0.15
                if ball.hits > 0, ball.speed.x * pass.side < 0,
                    (0.18...0.33).contains(arrival), abs(ball.center.y - foot.y - receiveAt * height) < tolerance * height {
                    self.pass?.caught = true
                    self.pass?.pickup = time
                    self.pass?.pickedAt = ball.center
                }
                return stopForPlay(dt, on: base)
            }
            let near = abs(ball.center.y - ball.radius - foot.y) < 0.17 * height
            let pickupDistance: CGFloat = pass.handling.map { $0.reach.upperBound + 0.035 } ?? (actor == .corgi ? 0.54 : 0.4)
            var withinReach = abs(d) <= pickupDistance * height
            if actor == .soccer, near, ball.age < 11 {
                // A loose shot can still be at shin height as the player
                // catches up. Approach from a boot length away and let
                // the last bounce come down before trapping it with the sole.
                let low = abs(ball.center.y - ball.radius - foot.y) < 0.012 * height
                withinReach = false
                if abs(d) < 0.53 * height, abs(ball.speed.x) < 1.65 * h {
                    if let step = lineUpForToy(ball.center.x, reach: 0.242...0.247, on: base, dt: dt) {
                        return step
                    }
                    guard low, abs(ball.speed.y) < 0.65 * h,
                        cos(motor.pose.heading) * motor.face > 0.98 else { return stopForPlay(dt, on: base) }
                    withinReach = true
                }
            } else if let handling = pass.handling, near, ball.age < 11 {
                // Wait for the last bounce so a paw does not stop a toy
                // in midair. Move the body into reach while it slows.
                let slow = abs(ball.speed.x) < 0.62 * h && abs(ball.speed.y) < 0.58 * h
                withinReach = slow && abs(d) < (pickupDistance + 0.1) * height
                if withinReach, let step = lineUpForToy(ball.center.x, reach: handling.reach, on: base, dt: dt) {
                    return step
                }
            }
            if withinReach && near && abs(ball.speed.x) < 2.25 * h && abs(ball.speed.y) < 1.85 * h {
                self.pass?.pickup = time
                self.pass?.pickedAt = ball.center
                if abs(d) > 0.02 * h { motor.face = d > 0 ? 1 : -1 }
                return stopForPlay(dt, on: base)
            }
            // Anticipate a rolling ball, then slow down to stop just behind it.
            let lead = max(-h, min(h, ball.speed.x * 0.21))
            let offset = pass.handling.map { ($0.reach.lowerBound + $0.reach.upperBound) / 2 } ?? (actor == .corgi ? 0.45 : actor == .soccer ? 0.26 : 0.18)
            let follow = CGPoint(x: ball.center.x + lead - (d > 0 ? 1 : -1) * offset * height,
                y: ball.resting ? ball.center.y - ball.radius : min(base.y, ball.center.y - ball.radius))
            approachObject(follow, on: base)
            return nil
        }
        guard let order = request else { return nil }
        guard time < order.until else { request = nil; aim = nil; nextChoice = time; return nil }
        if order.action == .bank && order.until > time + 4, let position = positionForBank(on: base),
            position.distance(to: foot) > 0.18 * h {
            approachObject(position, on: base)
            return nil
        }
        if order.action == .pole {
            let wanted = order.at ?? foot
            let candidates = world.poles.filter { line in
                PoleRide.limits(line, in: world, reach: poleReach) != nil &&
                    (order.at == nil || line.rect.insetBy(dx: -18, dy: -12).contains(wanted))
            }
            guard let line = candidates.min(by: {
                abs($0.x - wanted.x) + max(0, $0.rect.minY - wanted.y) <
                    abs($1.x - wanted.x) + max(0, $1.rect.minY - wanted.y)
            }), let (low, high) = PoleRide.limits(line, in: world, reach: poleReach)
            else { request = nil; return nil }
            var side: CGFloat = line.x >= foot.x ? 1 : -1
            if !world.ground.contains(line.x - side * 0.245 * h) { side = -side }
            let goal = CGPoint(x: line.x - side * 0.245 * h, y: min(high, max(low, foot.y)))
            if abs(foot.x - goal.x) <= 0.14 * h, abs(foot.y - goal.y) <= 0.12 * h {
                motor.face = side
                if abs(velocity.x) > 0.78 * h { return stopForPlay(dt, on: base) }
                if catchPole(line, side: side) { return 0 }
            }
            if goal.y > foot.y + 0.12 * h && goal.y - foot.y < ability.jump * h * 0.92,
                abs(goal.x - foot.x) < 0.15 * h {
                motor.face = side
                support = nil; aim = nil; loading = 0
                velocity = CGPoint(x: 0, y: sqrt(2 * g * (goal.y - foot.y + 0.08 * h)))
                liftOff = time; intent = .jump
                return 0
            }
            let y = goal.y - foot.y < ability.jump * h * 0.92 && goal.y >= foot.y ? foot.y : goal.y
            approachObject(CGPoint(x: goal.x, y: y), on: base)
            return nil
        }
        if case .turn(let name) = order.action, let turn = repertoire.antics.first(where: { $0.name == name }),
            turn.reach != nil
        {
            // Drawn further one way than the other (감스트 over his
            // handlebar): done only with that much clear ahead and behind,
            // here or a little way along; not on a foothold too short for it.
            switch turn.placement(at: foot.x, facing: motor.face, on: base, height: h) {
            case .here: break
            case .go(let x):
                approachObject(base.point(x), on: base)
                return nil
            case .nowhere:
                request = nil
                return nil
            }
        }
        let travel = stopForPlay(dt, on: base)
        guard abs(velocity.x) < 0.08 * h else { return travel }
        request = nil
        let side: CGFloat = foot.x > world.frame.midX ? -1 : 1
        switch order.action {
        case .turn(let name):
            if perform(name) { manualTurnUntil = nextChoice }
        case .toss, .bank:
            let direction = order.action == .bank ? -side : (mind.next() < 0.69 ? side : -side)
            let power = mind.next(), arc = mind.next()
            let game = Pass.launch(actor: actor, stage: stage, from: foot, height: height, in: world, wall: order.action == .bank,
                target: order.at, direction: direction, power: power, arc: arc, time: time)
            pass = game
            motor.face = game.side
            nextApproach = 0
        case .swing:
            // Three lines at most, the first thrown from where it stands.
            let hand = CGPoint(x: foot.x, y: foot.y + 0.93 * height)
            if let hook = RopeSwing.hook(from: hand, toward: side, in: world)
                ?? RopeSwing.hook(from: hand, toward: -side, in: world)
            {
                let way: CGFloat = hook.point.x > foot.x ? 1 : -1
                swing = RopeSwing(hook: hook, side: way, cast: 0.24, letGo: 0.6, remaining: 2, grip: 0.93 * height)
                motor.face = way; intent = .fly; velocity = .zero
            } else { _ = jump() }
        case .boost:
            if let trip = JetFlight.plan(from: foot, on: base, toward: side, in: world, height: height)
                ?? JetFlight.plan(from: foot, on: base, toward: -side, in: world, height: height)
            {
                flight = trip; motor.face = trip.side; intent = .fly; velocity = .zero
            } else { _ = jump() }
        case .pole: break
        }
        return travel
    }
}

extension PlaySimulation {
    private mutating func advancePass(_ dt: CGFloat) {
        guard let pass else { return }
        let elapsed = time - pass.start
        if let phase = pass.pickupPhase(at: time) {
            if phase >= 1 {
                if actor == .corgi {
                    // Carry the tennis ball home in the rig's jaws.
                    looseBall = nil
                    guard let delivery = pass.delivering, time - delivery >= 0.61 else { return }
                }
                returns += 1
                finishPass()
            } else if var object = looseBall {
                pass.collect(&object, phase: phase, foot: foot, height: height,
                             facing: motor.face, heading: motor.pose.heading, dt: dt)
                looseBall = object
            }
            return
        }
        if elapsed < pass.windup {
            if support == nil { finishPass() }
            return
        }
        var ball = looseBall ?? pass.ball
        let previous = ball.hits
        if actor == .football, let expected = pass.catchTime, ball.age >= expected + 0.14 {
            // A moving obstacle can spoil a bank. Let the missed ball
            // tumble and come to rest on its side like any other throw.
            ball.oval = true
        }
        ball.move(dt, in: world)
        banks += ball.hits - previous
        // A window may move out of reach under a resting toy. Send it
        // rolling over the lip before giving up on this round.
        if ball.resting && ball.age > 5 && ball.age < 11 && ball.center.y > world.ground.y + 2 * ball.radius,
            abs(foot.y + ball.radius - ball.center.y) > 0.44 * h {
            ball.speed.x = (foot.x > ball.center.x ? 1 : -1) * 1.85 * h
        }
        if ball.age > 13 { ball.opacity = max(0, 1 - (ball.age - 13) * 2) }
        looseBall = ball
        if ball.opacity <= 0 { finishPass() }
    }

    private mutating func finishPass() {
        looseBall = nil
        pass = nil
        if support != nil { aim = nil; loading = 0 }
        nextChoice = time + 0.38
        nextTrick = max(nextTrick, time + 7)
    }

    /// Both palms must still have support after an observation. Carry
    /// the planted limbs in local window coordinates for small movements.
    private mutating func followPole(_ old: PoleRide, in map: Playfield) {
        let h = map.scale
        guard let line = old.line.match(in: map, at: gripTarget),
            let (bottom, top) = PoleRide.limits(line, in: map, reach: poleReach)
        else { detach(); return }
        let dy = line.window.maxY - old.line.window.maxY
        let y = foot.y + dy
        guard y >= bottom - h * 0.08, y <= top + h * 0.08,
            map.ground.contains(line.x - old.side * 0.245 * h),
            otherTarget.map({ (line.rect.minY...line.rect.maxY).contains($0.y + dy) }) ?? true
        else { detach(); return }
        var trip = old
        trip.line = line
        trip.bottom = bottom
        trip.top = top
        trip.origin += dy
        foot.x += line.x - old.line.x
        foot.y = max(bottom, min(top, y))
        gripTarget = trip.hold(0, height: h, reach: poleReach, foot: foot)
        otherTarget = trip.hold(0.5, height: h, reach: poleReach, foot: foot)
        ride = trip
    }

    private mutating func rideStep(_ dt: CGFloat) {
        let h = world.scale
        guard var trip = ride else { return }
        let side = trip.side
        let goalX = trip.line.x - 0.245 * h * side
        let old = foot
        foot.x = approach(foot.x, goalX, by: dt * 1.57 * h)
        let slow: CGFloat = tired ? 0.78 : 1
        if trip.pause > 0 {
            trip.pause -= dt
            velocity.y = 0
            // Gathering for a way off: the knees come up against the wall.
            if exit != nil { loading = min(0.06, loading + Double(dt) * 0.17) }
        } else if let exit {
            ride = trip
            takeExit(exit)
            return
        } else if !trip.descending, foot.y == trip.origin, motor.pose.grip < 0.62 {
            // Let the first hold take the load before pulling upwards.
            velocity.y = 0
        } else if trip.descending {
            let speed: CGFloat = actor == .firefighter ? 2.9 : actor.isCat ? 1.28 : 1.83
            // Squeeze to a stop just above the height chosen for a kick.
            let braking = kickAt.map { foot.y - $0 < 0.3 * h } ?? false
            velocity.y = approach(velocity.y, braking ? 0 : -speed * h * slow, by: dt * (braking ? 9 : 6.2) * h)
            foot.y = max(trip.bottom, foot.y + dt * velocity.y)
            if braking, velocity.y > -0.12 * h, foot.y > trip.bottom {
                kickAt = nil
                ride = trip
                if let move = pickExit(trip, top: false) {
                    takeExit(move)
                    return
                }
            }
            if foot.y <= trip.bottom {
                ride = nil; attached = false
                gripTarget = nil; otherTarget = nil
                skip = nil; kickAt = nil
                nextTrick = max(nextTrick, time + 9)
                if foot.y <= world.ground.y + 0.01 {
                    landed(on: world.ground, at: foot.x)
                } else {
                    intent = .descend; liftOff = time
                    velocity.x = -side * 0.43 * h
                }
                return
            }
        } else {
            let drive = 0.84 + 0.25 * cos((foot.y - trip.origin) * .pi / (0.08 * h))
            velocity.y = approach(velocity.y, ability.climb * slow * drive * h, by: 8 * h * dt)
            foot.y = min(trip.top, foot.y + velocity.y * dt)
            if foot.y >= trip.top {
                trip.pause = PoleRide.turnaround
                exit = chooseExit(trip)
                trip.descending = exit == nil
            }
        }
        velocity.x = (foot.x - old.x) / dt
        gripTarget = trip.hold(0, height: h, reach: poleReach, foot: foot)
        otherTarget = trip.hold(0.5, height: h, reach: poleReach, foot: foot)
        ride = trip
    }

    // MARK: Ways off a divider

    /// At the top of a divider: slide back down, or go on somewhere else.
    /// On a tall line the slide may end in a kick off it part way down.
    private mutating func chooseExit(_ trip: PoleRide) -> PoleDismount? {
        guard !tired, energy > 0.3 else { return nil }
        let flips = actor.flipsOffWalls
        if mind.next() < (flips ? 0.8 : 0.62), let move = pickExit(trip, top: true) { return move }
        planKick(trip, chance: flips ? 0.6 : 0.4)
        return nil
    }

    private mutating func planKick(_ trip: PoleRide, chance: CGFloat) {
        kickAt = nil
        guard !tired, energy > 0.3, mind.next() < chance else { return }
        let k = max(trip.bottom + 0.3 * h, world.ground.y + (1.2 + 0.8 * mind.next()) * h)
        if k < foot.y - 0.6 * h { kickAt = k }
    }

    /// Somewhere new is worth more than the floor; the pointer, if it is
    /// out, draws the choice its way.
    private mutating func pickExit(_ trip: PoleRide, top: Bool) -> PoleDismount? {
        var options = PoleDismount.options(
            from: foot, ride: trip, in: world, body: ability, height: height, reach: poleReach,
            flips: actor.flipsOffWalls, top: top)
        if chained >= 2 { options.removeAll { $0.move == .transfer } }
        var best: (CGFloat, PoleDismount)?
        for move in options {
            var score = move.score + 1.4 * mind.next()
            if let lure { score += 1.5 * max(0, 1 - move.end.distance(to: lure) / (4 * h)) }
            if score > (best?.0 ?? -.infinity) { best = (score, move) }
        }
        return best?.1
    }

    /// Off the divider the chosen way, planned again from where the body
    /// is now, as the window may have moved while it gathered. If that
    /// way has closed it slides down after all.
    private mutating func takeExit(_ planned: PoleDismount) {
        exit = nil
        guard let trip = ride else { return }
        let fresh = PoleDismount.options(
            from: foot, ride: trip, in: world, body: ability, height: height, reach: poleReach,
            flips: actor.flipsOffWalls, top: !trip.descending)
        guard let move = fresh.first(where: { $0.same(as: planned, scale: h) }) else {
            loading = 0
            ride?.descending = true
            ride?.pause = PoleRide.turnaround
            return
        }
        ride = nil; attached = false
        gripTarget = nil; otherTarget = nil
        loading = 0; skip = nil; followGoal = nil; followVelocity = .zero; kickAt = nil
        dismounts += 1
        lastWayOff = (move.move, foot, move.end)
        nextTrick = max(nextTrick, time + 9)
        energy = max(0, energy - 0.05)
        if move.move == .mantle, let edge = move.edge {
            // The hands go from the end of the line onto the edge, and the
            // arms take the body up and over as on the side of a box.
            beginClimb(
                Aim(
                    edge: edge, end: move.end, launchX: foot.x, lip: trip.line.x, side: trip.side, lift: 0,
                    pace: ability.run, intent: .vault))
            leaving = move
            return
        }
        motor.face = move.face
        velocity = move.velocity
        liftOff = time
        intent = .jump
        leaving = move
        aim = move.edge.map {
            Aim(
                edge: $0, end: move.end, launchX: foot.x, side: move.end.x > foot.x ? 1 : -1, lift: 0,
                pace: ability.run, intent: .jump)
        }
        if move.move == .backTuck {
            // Over at once, and open again well before the feet come down.
            let turn = min(0.72, max(0.4, move.flight - 0.16))
            flip = (time + 0.04, Double(turn), -2 * .pi)
            heroLanding = actor == .silk
        }
    }

    /// On a leap between dividers: both hands onto the next one as the
    /// body reaches it. If it has gone, the body falls like any other.
    private mutating func takeNextLine(_ move: PoleDismount) -> Bool {
        guard let wanted = move.line, let line = wanted.match(in: world, at: nil) else {
            leaving = nil
            return false
        }
        let side = move.face
        let x = line.x - side * 0.245 * h
        guard (foot.x - x) * side >= -0.04 * h else {
            if velocity.y < 0, foot.y < move.end.y - 0.5 * h { leaving = nil }
            return false
        }
        leaving = nil
        guard let (bottom, top) = PoleRide.limits(line, in: world, reach: poleReach),
            foot.y >= bottom - 0.3 * h, foot.y <= top + 0.3 * h, catchPole(line, side: side)
        else { return false }
        chained += 1
        motor.balance(0.7 * side)
        return true
    }

    private mutating func swingStep(_ dt: CGFloat) {
        guard var rope = swing else { return }
        if !rope.bitten {
            // The line is in the air. Standing, the acrobat waits for it;
            // in flight the body keeps falling as it would anyway.
            rope.wait(dt)
            if support != nil {
                velocity = .zero
            } else {
                airStep(dt)
                if support != nil || attached { swing = nil; return }
            }
            if rope.reach >= 1 {
                if let base = support {
                    skip = base.id
                    support = nil
                    velocity = CGPoint(x: rope.side * 1.2 * h, y: 1.5 * h)
                    liftOff = time
                }
                rope.bite(hand: CGPoint(x: foot.x, y: foot.y + rope.grip), velocity: velocity, scale: h)
            }
            swing = rope
            return
        }
        let old = foot
        let hand = rope.step(dt, gravity: g, lowest: world.ground.y + rope.grip + 0.1 * h, scale: h)
        foot.x = world.ground.nearest(hand.x)
        foot.y = min(world.top - h * 1.04, max(world.ground.y, hand.y - rope.grip))
        velocity = CGPoint(x: (foot.x - old.x) / dt, y: (foot.y - old.y) / dt)
        let arc = rope.velocity
        let fall = (arc.y + sqrt(max(0, arc.y * arc.y + 2 * g * (foot.y - world.ground.y)))) / g
        let limit = rope.side > 0 ? world.ground.high - 0.8 * h : world.ground.low + 0.8 * h
        let clear = (foot.x + arc.x * 1.08 * fall - limit) * rope.side < 0
        if rope.shouldLetGo(clear: clear) { letGo(rope, chain: true) } else { swing = rope }
    }

    /// Off the rope with the speed of the arc. Another line follows if
    /// any are left and there is room ahead; otherwise a somersault and a
    /// braced landing.
    private mutating func letGo(_ rope: RopeSwing, chain: Bool) {
        swing = nil
        guard rope.bitten else { return }
        let arc = rope.velocity
        // The top of the flight stays a body clear of the top of the screen.
        let rise = sqrt(2 * g * max(0, world.top - 1.08 * h - foot.y))
        velocity = CGPoint(x: max(-5 * h, min(5 * h, arc.x * 1.08)), y: max(-3 * h, min(rise, 3.4 * h, arc.y * 1.08)))
        intent = .descend; liftOff = time; skip = nil
        let room = rope.side > 0 ? world.ground.high - foot.x : foot.x - world.ground.low
        linesLeft = chain && room > 2.2 * h ? rope.remaining : 0
        lineSide = rope.side
        nextLine = time + 0.16
        heroLanding = true
        if linesLeft == 0 { somersault() }
    }

    /// Near the top of the flight, throw the next line if an edge is in
    /// reach ahead. Gives up once the body is falling fast.
    private mutating func throwNextLine() -> Bool {
        guard linesLeft > 0, time >= nextLine, velocity.y < 1.2 * h else { return false }
        let grip = 0.93 * height
        let hand = CGPoint(x: foot.x + velocity.x * 0.1, y: foot.y + grip + velocity.y * 0.1)
        guard let hook = RopeSwing.hook(from: hand, toward: lineSide, in: world) else {
            if velocity.y < -0.4 * h { linesLeft = 0; somersault() }
            return false
        }
        let last = linesLeft == 1
        swing = RopeSwing(hook: hook, side: lineSide, cast: 0.14, letGo: last ? 0.78 : 0.6,
            remaining: linesLeft - 1, grip: grip)
        linesLeft = 0
        motor.face = lineSide
        swingStep(PlaySimulation.step)
        return true
    }

    /// A forward turn timed to finish before the feet come down.
    private mutating func somersault() {
        var p = foot, v = velocity, t: CGFloat = 0
        let step: CGFloat = 1.0 / 60
        while t < 2.5 {
            let a = p
            v.y -= g * step
            p.x += v.x * step; p.y += v.y * step
            t += step
            if v.y <= 0, p.y <= world.ground.y || world.impact(from: a, to: p, passing: skip) != nil { break }
        }
        // Start late on a long drop, so the turn ends just before the feet land.
        guard t >= 0.42 else { return }
        let turn = min(0.78, 0.82 * t)
        flip = (time + Double(max(0, t - turn - 0.08)), Double(turn), 2 * .pi)
    }

    private mutating func flightStep(_ dt: CGFloat) {
        guard var trip = flight else { return }
        let before = foot
        let (p, v) = trip.step(dt, foot: foot, velocity: velocity, in: world, height: height, time: time)
        flight = trip
        if trip.phase == .crouch { velocity = .zero; return }
        if let base = support {
            skip = base.id; support = nil; liftOff = time; intent = .fly
        }
        foot = CGPoint(x: p.x, y: max(world.ground.y, p.y)); velocity = v
        guard trip.phase == .descend else { return }
        heroLanding = true
        let edge = trip.target
        if before.y >= edge.y, foot.y <= edge.y, abs(foot.x - trip.landX) < 0.3 * h {
            flight = nil
            landed(on: edge, at: edge.nearest(foot.x))
        } else if let (edge, x) = world.impact(from: before, to: foot, passing: nil) {
            flight = nil
            landed(on: edge, at: x)
        } else if foot.y <= world.ground.y {
            flight = nil
            landed(on: world.ground, at: foot.x)
        } else if trip.since > 3 {
            flight = nil; intent = .descend
        }
    }

    private mutating func poseTrick(_ dt: CGFloat) {
        motor.pose.hasLooseBall = looseBall != nil
        motor.pose.ballGesture = 0
        motor.pose.strike = 0
        motor.pose.fetched = 0
        motor.pose.catching = 0
        motor.pose.gather = nil
        poseAim(dt)
        motor.pose.tether = swing.map {
            CGPoint(x: ($0.anchor.x - foot.x) / height, y: ($0.anchor.y - foot.y) / height)
        }
        motor.pose.tetherReach = swing?.reach ?? 1
        // Knees bend before the takeoff: under the turbines, or as the line flies.
        if let flight, flight.phase == .crouch {
            motor.pose.load = max(motor.pose.load, min(1, flight.since / 0.16))
        } else if let swing, !swing.bitten, support != nil {
            motor.pose.load = max(motor.pose.load, 0.6 * swing.reach)
        }
        var thrust: CGFloat = actor == .jet && intent == .fly && support == nil ? 1 : 0
        var palms: CGFloat = 0
        if let flight { (thrust, palms) = flight.thrust }
        motor.pose.thrust += (thrust - motor.pose.thrust) * (1 - exp(-14 * dt))
        motor.pose.palmThrust += (palms - motor.pose.palmThrust) * (1 - exp(-12 * dt))
        if let turn = flip {
            let u = max(0, min(1, (time - turn.start) / turn.duration))
            motor.pose.tumble = turn.spin * CGFloat(u * u * (3 - 2 * u))
            if u >= 1 || support != nil { flip = nil; motor.pose.tumble = 0 }
        } else {
            motor.pose.tumble = 0
        }
        if let start = braced {
            let u = time - start
            let down = min(1, u / 0.07), up = max(0, min(1, (u - 0.5) / 0.45))
            motor.pose.brace = CGFloat(down * (1 - up * up * (3 - 2 * up)))
            motor.pose.braceAge = CGFloat(u)
            if u > 0.95 { braced = nil }
        } else {
            motor.pose.brace = 0
            motor.pose.braceAge = 0
        }
        guard let pass else { return }
        if let handling = pass.handling {
            if let phase = pass.pickupPhase(at: time), let toy = looseBall {
                motor.pose.ballGesture = -sin(.pi * phase)
                handling.pose(&motor.pose, toward: toy, from: foot, height: height, phase: phase, pickingUp: true)
            } else {
                let phase = (time - pass.start) / pass.windup
                if phase < 1.47 {
                    let toy = handling.windup(pass, at: phase)
                    handling.pose(&motor.pose, toward: toy, from: foot, height: height, phase: phase, pickingUp: false)
                    motor.pose.ballGesture = motor.pose.touch
                }
            }
            return
        }
        if actor.playsBall, let phase = pass.pickupPhase(at: time), let ball = looseBall {
            let center = CGPoint(x: (ball.center.x - foot.x) / height, y: (ball.center.y - foot.y) / height)
            // The two ends of an oval are interchangeable. Follow the
            // end nearest its final direction throughout the pickup, even
            // when the ball tilts past vertical or the player turns around.
            let axis = (motor.face < 0 ? CGFloat.pi : 0) + motor.face * 0.23
            let angle = actor == .football ? axis + (ball.angle - axis).remainder(dividingBy: .pi) : ball.angle
            let roll = cos(angle - ball.angle) < 0 ? -ball.roll : ball.roll
            motor.pose.gather = BallGather(
                center: center, phase: phase, caught: pass.caught, angle: angle, roll: roll)
        }
        if pass.caught, let pick = pass.pickup {
            if actor == .soccer {
                let phase = min(1, max(0, (time - pick - 0.19) / 0.27))
                motor.pose.catching = 1 - phase * phase * (3 - 2 * phase)
                motor.pose.ballGesture = -motor.pose.catching
            } else {
                motor.pose.catching = max(0, 1 - (time - pick) / 0.32)
            }
            return
        }
        if let expected = pass.catchTime, let ball = looseBall, pass.pickup == nil {
            // Give the kicking leg time to lower before lifting the sole to
            // trap a fast return. Be ready before the ball reaches the boot.
            let prepare = actor == .soccer ? 0.26 : 0.20
            motor.pose.catching = max(0, min(1, (ball.age - expected + 0.33) / prepare, (expected + 0.18 - ball.age) * 6))
        }
        if let phase = pass.pickupPhase(at: time) {
            let release = pass.delivering.map { min(1, (time - $0) / 0.61) }
            let load = sin(.pi * (release ?? phase))
            if actor == .corgi {
                motor.pose.fetched = min(1, max(0, (phase - 0.38) * 4)) * min(1, max(0, (0.78 - (release ?? 0)) * 4))
            }
            motor.pose.ballGesture = -load
            if !actor.playsBall { motor.pose.load = max(motor.pose.load, load * 0.89) }
        } else if pass.byHand == nil {
            let f = (time - pass.start) / pass.windup
            let reach = f < 1 ? max(0, (f - 0.26) / 0.74) : max(0, 1 - (f - 1) * 1.71)
            motor.pose.ballGesture = reach * reach * (3 - 2 * reach)
            // A pass against a wall is played with the inside of the boot;
            // a shot to chase goes through the laces.
            if actor == .soccer && !pass.banked { motor.pose.strike = 1 }
            if actor == .soccer {
                // On short passes the return starts before the kicking leg has
                // completed its follow-through. Ease into the receiving pose.
                let load = motor.pose.catching
                let trap = load * load * (3 - 2 * load)
                motor.pose.ballGesture = motor.pose.ballGesture * (1 - trap) - trap
            }
            if f < 1 { motor.pose.load = max(motor.pose.load, 0.51 * sin(.pi * f)) }
            if !actor.playsBall && f < 1.6 {
                motor.pose.touch = motor.pose.ballGesture
                motor.pose.touchAt = CGPoint(x: 0.38 * pass.side, y: actor.wearsGear ? 0.63 : 0.28)
            }
        }
    }
}

// MARK: - A pass aimed by the player

/// The pointer rests on the football player, the ball comes up, a drag
/// moves the dotted line and letting go throws it. See AimedThrow.swift.
extension PlaySimulation {
    /// Whether this character has a pass to aim.
    package var aimsPasses: Bool { actor == .football }
    /// Whether it could bring the ball up to throw just now.
    package var canTakeAim: Bool {
        aimsPasses && support != nil && !attached && pass == nil && ride == nil && swing == nil && flight == nil
    }
    package var isAiming: Bool { hold != nil }
    /// The arm has started forward. Nothing calls it back.
    package var isThrowing: Bool { hold?.thrown != nil }

    /// The pointer rests on it: it stays where it is and looks round, for
    /// as long as this is said again every few frames.
    package mutating func linger() {
        guard support != nil, !occupied else { return }
        if attentionSide == 0 || time >= noticeUntil { attentionSide = motor.face }
        noticeUntil = max(noticeUntil, time + 0.45)
    }

    /// Brings the ball up to throw. False when it cannot just now.
    @discardableResult package mutating func takeAim() -> Bool {
        if hold != nil { return true }
        guard canTakeAim else { return false }
        request = nil
        aim = nil; loading = 0
        // With a wall close in front of him he offers it the other way.
        var side = motor.face
        let ahead = side > 0 ? world.frame.maxX - foot.x : foot.x - world.frame.minX
        if ahead < 1.6 * h, world.frame.width - ahead > ahead { side = -side }
        hold = AimHold(side: side, velocity: AimedThrow.ready(side: side, scale: h))
        chosenAt = time
        intent = .investigate
        return true
    }

    /// Where the player points now, in desktop points. Nil: nowhere yet.
    package mutating func aimPass(at point: CGPoint?) {
        guard hold != nil, hold?.thrown == nil else { return }
        hold?.pointed = point.flatMap { $0.x.isFinite && $0.y.isFinite ? $0 : nil }
    }

    /// Lets it go: the arm comes forward and the ball leaves along the
    /// dotted line. False when there is no pass to let go.
    @discardableResult package mutating func letFly() -> Bool {
        guard var now = hold, now.thrown == nil, support != nil else { return false }
        let wanted = wantedThrow(&now)
        // Let go half way through a turn to the other side.
        if now.velocity.x * now.side < 0 { now.velocity = wanted }
        now.thrown = time
        hold = now
        return true
    }

    /// Lowers the ball again without throwing it.
    package mutating func lowerAim() {
        guard hold != nil, hold?.thrown == nil else { return }
        hold = nil
        nextChoice = max(nextChoice, time + 0.3)
    }

    /// The dotted line for the pass as it is aimed now, with dots `gap`
    /// points apart. Nil when none is being aimed.
    package func passPreview(gap: CGFloat, phase: CGFloat = 0) -> AimedThrow.Trajectory? {
        guard let now = hold else { return nil }
        return AimedThrow.trajectory(of: thrownBall(now), in: world, gap: gap, phase: phase)
    }

    /// Where the ball is when the hand lets go of it.
    private func throwStart(_ velocity: CGPoint, side: CGFloat) -> CGPoint {
        let radius = height * AimedThrow.ballRadius
        let from = PassPose.release(loft: AimedThrow.loft(of: velocity))
        return CGPoint(
            x: min(world.frame.maxX - radius, max(world.frame.minX + radius, foot.x + side * from.x * height)),
            y: max(foot.y + radius, min(world.top - radius, foot.y + from.y * height)))
    }

    private func thrownBall(_ now: AimHold) -> LooseBall {
        let power = AimedThrow.draw(for: now.velocity, scale: h)
        var ball = LooseBall(
            toy: actor.toy, radius: height * AimedThrow.ballRadius, center: throwStart(now.velocity, side: now.side),
            speed: now.velocity, spin: 0, twist: -now.side * (26 + 14 * power))
        ball.angle = atan2(now.velocity.y, now.velocity.x)
        ball.oval = true
        return ball
    }

    /// What the ball should leave with for where the player points, and
    /// which way that turns the body.
    private func wantedThrow(_ now: inout AimHold) -> CGPoint {
        let chest = CGPoint(x: foot.x, y: foot.y + 0.6 * height)
        // A pointer that is still on the body has pointed at nothing yet.
        guard let point = now.pointed, point.distance(to: chest) > 0.66 * height else {
            return AimedThrow.ready(side: now.side, scale: h)
        }
        if abs(point.x - foot.x) > 0.14 * height { now.side = point.x > foot.x ? 1 : -1 }
        // The hand lets go of a high ball and a flat one in different
        // places. Twice round settles which.
        var v = now.velocity
        for _ in 0..<2 { v = AimedThrow.velocity(from: throwStart(v, side: now.side), to: point, scale: h) }
        return v
    }

    private mutating func advanceAim(_ dt: CGFloat) {
        guard var now = hold else { return }
        guard support != nil, !attached, pass == nil, ride == nil, swing == nil, flight == nil else { hold = nil; return }
        guard let thrown = now.thrown else {
            if request != nil { hold = nil; return }
            let wanted = wantedThrow(&now)
            now.velocity = now.velocity.interpolate(to: wanted, amount: 1 - exp(-16 * dt))
            motor.face = now.side
            hold = now
            return
        }
        motor.face = now.side
        guard time - thrown >= Double(PassPose.releaseAt) else { return }
        var game = Pass(side: now.side, windup: 0, start: time, ball: thrownBall(now), home: foot, catchTime: nil)
        game.byHand = HandThrow(
            began: thrown, loft: AimedThrow.loft(of: now.velocity), draw: AimedThrow.draw(for: now.velocity, scale: h))
        pass = game
        hold = nil
        nextApproach = 0
        energy = max(0, energy - 0.03)
    }

    /// The skeleton is told about the pass from the ball coming up until
    /// the arm has followed through. See `PassPose`.
    private mutating func poseAim(_ dt: CGFloat) {
        var wanted: (draw: CGFloat, loft: CGFloat, clock: CGFloat)?
        if let now = hold {
            wanted = (
                AimedThrow.draw(for: now.velocity, scale: h), AimedThrow.loft(of: now.velocity),
                CGFloat(now.thrown.map { time - $0 } ?? 0)
            )
        } else if let thrown = pass?.byHand, pass?.pickup == nil, time - thrown.began < Double(PassPose.recover) {
            wanted = (thrown.draw, thrown.loft, CGFloat(time - thrown.began))
        }
        guard var pose = motor.pose.pass ?? wanted.map({ PassPose(draw: $0.draw, loft: $0.loft, presence: 0) })
        else { return }
        if let wanted {
            pose.draw = wanted.draw
            pose.loft = wanted.loft
            pose.clock = wanted.clock
            pose.release = PassPose.release(loft: wanted.loft)
        } else if pose.clock > 0 {
            // Thrown: the arm goes on through as the body is given back.
            pose.clock += dt
        }
        let k: CGFloat = wanted == nil ? 9 : 14
        pose.rate += (k * k * ((wanted == nil ? 0 : 1) - pose.presence) - 2 * k * pose.rate) * dt
        pose.presence = min(1, max(0, pose.presence + pose.rate * dt))
        motor.pose.pass = wanted == nil && pose.presence < 0.003 ? nil : pose
    }
}
