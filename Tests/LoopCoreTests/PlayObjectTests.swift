import Foundation
import Testing
@testable import LoopCore

@Suite struct PlayObjectTests {
    let screen = CGRect(x: 0, y: 0, width: 760, height: 265)
    let line = CGRect(x: 440, y: 6, width: 7, height: 227)
    var yard: Playground { Playground(visible: screen, height: 90) }
    var stage: Terrain {
        Terrain(
            yard: yard,
            maps: [
                Landmarks(
                    window: screen,
                    boxes: [
                        CGRect(x: 246, y: 6, width: 68, height: 43), CGRect(x: 560, y: 6, width: 118, height: 120),
                    ], uprights: [line])
            ])
    }
    func runner(_ actor: DesktopActor, seed: UInt64 = 3) -> PlaySimulation {
        PlaySimulation(in: stage, from: yard.ground(at: 96), actor: actor, seed: seed)
    }

    @Test func dividerKeepsOnlyVisibleSpansAndMovesWithWindow() throws {
        let cover = CGRect(x: 400, y: 83, width: 120, height: 46)
        let map = Landmarks(
            window: screen, source: 4, number: 19, covers: [cover],
            uprights: [line, line, .null, .zero, screen])
        let scene = Terrain(yard: yard, maps: [map])
        let world = Playfield(scene)
        #expect(world.poles.map(\.rect.height).sorted() == [77, 104])
        #expect(world.rails.count == 1)
        #expect(scene.direct(pointer: CGPoint(x: 442, y: 184), grip: .zero) == nil)
        let moved = try #require(map.aligned(to: screen.offsetBy(dx: -800, dy: 33)))
        #expect(moved.uprights.first == line.offsetBy(dx: -800, dy: 33))
        #expect(moved.inAppKit(primaryTop: 1050).uprights.first?.minY == 1050 - line.maxY - 33)
        var ball = LooseBall(
            toy: .football, radius: 6, center: CGPoint(x: 430, y: 100),
            speed: CGPoint(x: 2400, y: 0), spin: 3)
        ball.move(PlaySimulation.step, in: world)
        #expect(ball.hits == 0 && ball.speed.x > 0)
        ball.center = CGPoint(x: 430, y: 153)
        ball.move(PlaySimulation.step, in: world)
        #expect(ball.hits == 1 && ball.speed.x < 0)
        #expect(ball.center.x <= line.minX - ball.radius)
    }

    @Test func aPoleMovesInTheWindowAndNeverLeaksIntoCoveredControls() {
        let window = CGRect(x: 300, y: 0, width: 240, height: 249)
        let map = Landmarks(window: window, source: 4, number: 19, uprights: [line])
        let world = Terrain(yard: yard, maps: [map])
        var sim = PlaySimulation(in: world, from: CGPoint(x: 423, y: 67), actor: .firefighter, seed: 5)
        let accepted = sim.grabPole(at: CGPoint(x: 444, y: 137))
        #expect(accepted)
        sim.advance(by: 0.11)
        let before = sim.foot
        if let shifted = map.aligned(to: window.offsetBy(dx: 6, dy: 8)) {
            sim.observe(Terrain(yard: yard, maps: [shifted]))
            #expect(sim.isOnPole && sim.foot == CGPoint(x: before.x + 6, y: before.y + 8))
        } else {
            Issue.record("Missing aligned pole")
        }
        let control = ScreenElement(.field, CGRect(x: 417, y: 100, width: 70, height: 90))
        let covered = Landmarks(
            window: window, source: 4, number: 19, elements: [control],
            uprights: [line, .infinite, CGRect(x: 380, y: 0, width: 32, height: 218)])
        #expect(covered.visibleUprights(in: screen).map(\.height) == [94, 43])
        sim.observe(Terrain(yard: yard, maps: [covered]))
        #expect(!sim.isOnPole)
    }

    @Test func aRideUsesBothHandsGoesUpSlidesAndLetsGo() {
        for actor in [DesktopActor.firefighter, .ninja, .silk, .soccer, .football, .tabby, .raccoon] {
            var s = runner(actor)
            let accepted = s.play(.pole)
            #expect(accepted)
            var high: CGFloat = 0, low = CGFloat.infinity, down = false, staggered = false
            for _ in 0..<1500 {
                s.advance(by: PlaySimulation.step)
                if !s.isOnPole && s.rides > 0 { break }
                if s.isOnPole {
                    high = max(high, s.foot.y)
                    low = min(low, s.foot.y)
                    down = down || s.velocity.y < -30
                    if s.motion.grip > 0.8, let other = s.motion.otherHand {
                        staggered = staggered || abs(s.motion.hand.y - other.y) > 0.055
                    }
                }
            }
            // At the top it may also go on somewhere else: PoleDismountTests.
            #expect(s.rides == 1 && high - low > 84 && staggered && (down || s.dismounts == 1), "\(actor)")
            if s.dismounts == 0 { #expect(!s.isClimbing && s.support?.isFloor == true, "\(actor)") }
        }
    }

    @Test func aClimberRepositionsEachHandSmoothlyBeforeSliding() {
        for actor in [DesktopActor.firefighter, .silk, .football, .ninja, .tabby, .panda] {
            var sim = runner(actor)
            let started = sim.play(.pole)
            #expect(started)
            var previous: LiveMotion?
            var maxShift: CGFloat = 0, still = 0
            for _ in 0..<1700 {
                sim.advance(by: PlaySimulation.step)
                let m = sim.motion
                if sim.rides == 0 { continue }
                if !sim.isOnPole && m.poleGrip == 0 { break }
                if sim.isOnPole && m.poleGrip > 0.95 && abs(sim.velocity.y) < 0.01, let old = previous,
                    let other = m.otherHand, let second = old.otherHand
                {
                    maxShift = max(maxShift, abs(m.hand.y - old.hand.y), abs(other.y - second.y))
                    still += 1
                }
                previous = m
            }
            #expect(still >= 35 && maxShift < 0.02, "\(actor) moved a hold by \(maxShift)")
            #expect(!sim.isOnPole && sim.motion.poleGrip == 0)
        }
    }

    @Test func dropOntoDividerAndCoverOrJumpOff() {
        let start = CGPoint(x: 443, y: 121)
        var s = PlaySimulation(in: stage, from: start, actor: .firefighter, seed: 12)
        let slide = s.grabPole(at: CGPoint(x: 442, y: 199))
        #expect(slide)
        s.advance(by: 0.12)
        #expect(s.velocity.y < 0 && s.isOnPole)
        let cover = CGRect(x: 435, y: 146, width: 40, height: 88)
        s.observe(Terrain(yard: yard, maps: [Landmarks(window: screen, covers: [cover], uprights: [line])]))
        #expect(!s.isOnPole && s.releases == 1 && s.support == nil)
        var n = PlaySimulation(in: stage, from: start, actor: .ninja, seed: 28)
        let grip = n.grabPole(at: CGPoint(x: 442, y: 199))
        #expect(grip)
        #expect(n.jump() && !n.isClimbing)
        #expect(n.velocity.x != 0)
        var bird = runner(.owl)
        let birdClimbs = bird.play(.pole)
        #expect(!birdClimbs)
    }

    @Test func wideGapAndClosedWindowDoNotTurnIntoPhantomPoles() {
        let world = Terrain(yard: yard, maps: [Landmarks(window: CGRect(x: 300, y: 6, width: 400, height: 258))])
        var s = PlaySimulation(in: world, from: yard.ground(at: 250), actor: .silk, seed: 11)
        #expect(!s.play(.pole) && s.world.poles.isEmpty)
        s.observe(stage)
        let accepted = s.play(.pole)
        #expect(accepted)
        s.advance(by: 0.1)
        s.observe(world)
        for _ in 0..<300 { s.advance(by: PlaySimulation.step) }
        #expect(!s.isOnPole && s.rides == 0)
    }

    @Test func twoSportsCanThrowBankAndRecoverAcrossTheCourse() {
        for actor in [DesktopActor.football, .soccer] {
            for seed in 1...9 {
                for action in [PlayRequest.bank, .toss] {
                    var s = runner(actor, seed: UInt64(seed))
                    let accepted = s.play(action)
                    #expect(accepted)
                    var distance: CGFloat = 0, release = false, pickup = false, catchReady = false
                    for _ in 0..<1700 {
                        s.advance(by: PlaySimulation.step)
                        release = release || s.motion.ballGesture > 0.95
                        pickup = pickup || s.motion.ballGesture < -0.9
                        catchReady = catchReady || s.motion.catching > 0.96
                        if let ball = s.sample.ball {
                            #expect(s.sample.motion.hasLooseBall)
                            distance = max(distance, abs(ball.center.x - s.foot.x))
                        }
                        if s.returns > 0 { break }
                    }
                    #expect(s.returns == 1 && release && (pickup || catchReady), "\(actor) \(seed) \(action)")
                    #expect(!s.motion.hasLooseBall && s.looseBall == nil)
                    if action == .bank { #expect(s.banks >= 1 && distance > 150) }
                    if action == .bank && actor == .football { #expect(catchReady && !pickup) }
                }
            }
        }
    }

    @Test func everyCharacterCanChaseItsOwnObjectAndUseItsAccessiblePoles() {
        // A rider keeps his hands on the grips: no throws (GamstRideTests).
        for actor in DesktopActor.allCases where !actor.onWheels {
            for age in actor == .original ? Stage.allCases : [.adult] {
                var game = PlaySimulation(in: stage, from: yard.ground(at: 96), actor: actor, stage: age, seed: 5)
                game.isPlayful = true
                game.isCurious = true
                let acceptedToss = game.play(.toss)
                #expect(acceptedToss)
                var sawObject = false
                for _ in 0..<150 {
                    game.advance(by: 0.1)
                    if let ball = game.looseBall {
                        sawObject = true
                        #expect(ball.toy == actor.toy)
                    }
                    if game.returns == 1 { break }
                }
                #expect(sawObject && game.returns == 1 && !game.isPlayingCatch, "\(actor) \(age)")
                var rider = PlaySimulation(in: stage, from: yard.ground(at: 96), actor: actor, stage: age, seed: 1)
                let accepted = rider.play(.pole)
                #expect(accepted == actor.canRide(stage: age))
                guard accepted else { continue }
                var reachedTop = false
                for _ in 0..<170 {
                    rider.advance(by: 0.1)
                    if rider.isOnPole && rider.foot.y > 95 { reachedTop = true }
                    if reachedTop && !rider.isOnPole { break }
                }
                #expect(reachedTop && !rider.isOnPole, "\(actor) \(age)")
            }
        }
    }

    @Test func toysAreVisibleBeforeReleaseAndReachedBeforeTheyDisappear() {
        for actor in DesktopActor.allCases where !actor.playsBall && actor != .corgi && !actor.onWheels {
            for age in actor == .original ? Stage.allCases : [.adult] {
                for right in [true, false] {
                    var game = PlaySimulation(
                        in: stage, from: yard.ground(at: right ? 96 : 684),
                        actor: actor, stage: age, right: right, seed: right ? 5 : 22)
                    let started = game.play(.toss)
                    #expect(started)
                    var prepared = false, released = false, reached = false, faded = false
                    var pickup: CGPoint?
                    var shift: CGFloat = 0
                    for _ in 0..<850 {
                        game.advance(by: 2 * PlaySimulation.step)
                        if game.returns == 1 { break }
                        let s = game.sample, m = s.motion
                        guard let toy = s.ball else { continue }
                        if !m.hasLooseBall, m.touch > 0.94, toy.opacity > 0.95 { prepared = true }
                        if m.hasLooseBall, !released { released = prepared }
                        if m.ballGesture < -0.01 {
                            if pickup == nil { pickup = toy.center }
                            if m.touch > 0.96 && toy.opacity > 0.98 {
                                let reach = s.foot.x + m.touchAt.x * s.height
                                #expect(abs(reach - toy.center.x) < 0.01)
                                #expect(abs(m.touchAt.y * s.height - (toy.center.y - s.foot.y)) < toy.radius)
                                shift = max(shift, abs((pickup?.x ?? toy.center.x) - toy.center.x) / s.height)
                                reached = released
                            }
                            if toy.opacity < 0.1 && reached { faded = true }
                        }
                    }
                    let name = "\(actor) \(age) \(right)"
                    #expect(faded && game.returns == 1 && !game.isPlayingCatch, "\(name) missed a contact")
                    #expect(shift < 0.095, "\(name) moved a resting toy by \(shift) before contact")
                }
            }
        }
    }

    @Test func eachMenuTurnCanStartOnThePracticeCourse() {
        for actor in DesktopActor.allCases {
            for age in actor == .original ? Stage.allCases : [.adult] {
                for action in Repertoire.of(actor, stage: age).antics {
                    var game = PlaySimulation(in: stage, from: yard.ground(at: 96), actor: actor, stage: age, seed: 5)
                    game.isCurious = true
                    game.isPlayful = true
                    if action.cheeky {
                        let blocked = !game.play(.turn(action.name))
                        #expect(blocked)
                        if actor == .original && !age.isAdult { continue }
                        game.isCheeky = true
                    }
                    let accepted = game.play(.turn(action.name))
                    #expect(accepted)
                    game.advance(by: 0.17)
                    #expect(game.motion.act?.name == action.name, "\(actor) \(age) \(action.name)")
                }
            }
        }
    }

    @Test func corgiCarriesItsBallBackToTheThrower() {
        for seed in 1...12 {
            var dog = runner(.corgi, seed: UInt64(seed))
            let origin = dog.foot
            let accepted = dog.play(.toss)
            #expect(accepted)
            var carried = false
            var traveled: CGFloat = 0
            for _ in 0..<2400 {
                dog.advance(by: PlaySimulation.step)
                if dog.motion.fetched > 0.98 && dog.looseBall == nil {
                    carried = true
                    traveled = max(traveled, abs(dog.foot.x - origin.x))
                }
                if dog.returns > 0 { break }
            }
            #expect(carried && dog.returns == 1, "seed \(seed)")
            #expect(dog.foot.distance(to: origin) < 34, "seed \(seed) ended at \(dog.foot)")
            #expect(dog.motion.fetched == 0 && dog.looseBall == nil && !dog.isPlayingCatch)
            if seed == 1 { #expect(traveled > 54) }
        }
    }

    @Test func droppingAnObjectOrTransferringToADragLeavesNoGhostProps() {
        var pose = LiveMotion()
        pose.hasLooseBall = true
        pose.fetched = 1
        pose.ballGesture = -1
        pose.gather = BallGather(center: CGPoint(x: 0.2, y: 0.1), phase: 0.5, caught: false)
        pose.thrust = 0.9
        pose.tether = CGPoint(x: 1, y: 3)
        var guide = MotionGuide(actor: .silk, stage: .adult, facingRight: true, at: 1, from: pose)
        let dragged = guide.follow(at: 1, facingRight: true, velocity: .zero, airborne: true)
        let fresh = PlaySimulation(in: stage, from: yard.ground(at: 30), actor: .football, seed: 1, continuing: pose)
        for m in [dragged, fresh.motion] {
            #expect(!m.hasLooseBall && m.fetched == 0 && m.ballGesture == 0)
            #expect(m.tether == nil && m.thrust == 0 && m.gather == nil)
        }
    }

    @Test func anAimedPreviewShowsTheSameBounceWithoutAdvancingPlay() throws {
        var sim = runner(.football)
        let target = CGPoint(x: 495, y: 105)
        let path = sim.previewToss(to: target)
        #expect(sim.time == 0 && sim.canAim && sim.looseBall == nil)
        #expect(path.count >= 20 && path.map(\.x).max()! < line.minX)
        let accepted = sim.play(.toss, at: target)
        #expect(accepted && sim.previewToss(to: target).isEmpty)
        var flight = [CGPoint]()
        for _ in 0..<270 {
            sim.advance(by: PlaySimulation.step)
            if let ball = sim.looseBall { flight.append(ball.center) }
        }
        #expect(sim.banks >= 1)
        for dot in path.dropFirst() {
            #expect(flight.contains { $0.distance(to: dot) < 0.001 })
        }
    }

    @Test func aVeryNearOrDistantDividerStillReceivesThePass() {
        let monitor = CGRect(x: -1200, y: -500, width: 2120, height: 800)
        let yard = Playground(visible: monitor, height: 72)
        let line = CGRect(x: -950, y: -496, width: 0.5, height: 330)
        let world = Terrain(yard: yard, maps: [Landmarks(window: monitor, uprights: [line])])
        for start in [-928.0, 120.0] {
            for actor in [DesktopActor.football, .soccer] {
                var sim = PlaySimulation(in: world, from: yard.ground(at: start), actor: actor, seed: 37)
                let ok = sim.play(.bank)
                #expect(ok)
                for _ in 0..<2300 {
                    sim.advance(by: PlaySimulation.step)
                    if sim.returns > 0 { break }
                }
                #expect(sim.banks > 0 && sim.returns == 1, "\(actor) at \(start), \(sim.foot)")
            }
        }
    }

    @Test func aBankUsesTheAvailableScreenEdgeWhenThereIsNoWindow() {
        let monitor = CGRect(x: -2200, y: -960, width: 1960, height: 960)
        let field = Playground(visible: monitor, height: 84)
        let terrain = Terrain(yard: field, maps: [])
        for right in [true, false] {
            for actor in [DesktopActor.football, .soccer] {
                for gap: CGFloat in [113, 246, 867] {
                    let x = right ? monitor.maxX - gap : monitor.minX + gap
                    var sim = PlaySimulation(
                        in: terrain, from: field.ground(at: x), actor: actor, right: !right, seed: 13)
                    let started = sim.play(.bank)
                    #expect(started)
                    var nearEdge = false, reacted = false, met = false
                    var last: CGFloat = 0, jump: CGFloat = 0
                    for _ in 0..<1800 {
                        sim.advance(by: PlaySimulation.step)
                        let m = sim.motion
                        jump = max(jump, abs(last - m.ballGesture))
                        last = m.ballGesture
                        if let ball = sim.looseBall {
                            let margin = right ? monitor.maxX - ball.center.x : ball.center.x - monitor.minX
                            if margin < ball.radius + 9 { nearEdge = true }
                            if sim.banks > 0, m.catching > 0.95 {
                                reacted = true
                                let y = (ball.center.y - sim.foot.y) / sim.sample.height
                                if actor == .soccer {
                                    met = met || (m.ballGesture < -0.95 && y < 0.10 && y >= 0.07)
                                } else {
                                    met = met || (0.55...0.75).contains(y)
                                }
                            }
                        }
                        if sim.returns == 1 { break }
                    }
                    let label = "\(actor) screen edge right=\(right) at \(gap)"
                    #expect(sim.returns == 1 && sim.banks == 1 && nearEdge, "\(label) missed a bank")
                    #expect(reacted && met, "\(label) missed the return")
                    #expect(jump < 0.12, "\(label) changed gesture by \(jump)")
                }
            }
        }
    }

    @Test func aTimedReturnClearsTheShelfAndTouchesTheVisibleDivider() {
        // Some poses stand below a shelf, some on it. The ball can cross
        // the top from below, but it must not land there on the way back.
        for (actor, pole, start, low, high) in [
            (DesktopActor.football, 440, 709, 43, 120),
            (.football, 305, 709, 40, 100),
            (.football, 621, 96, 59, 142),
            (.soccer, 536, 96, 45, 134),
            (.soccer, 195, 370, 40, 100),
            (.soccer, 440, 96, 43, 120),
        ] {
            let divider = CGRect(x: pole, y: 6, width: 7, height: 227)
            let map = Landmarks(
                window: screen,
                boxes: [
                    CGRect(x: 246, y: 6, width: 68, height: low), CGRect(x: 560, y: 6, width: 118, height: high),
                ], uprights: [divider])
            let world = Terrain(yard: yard, maps: [map])
            var sim = PlaySimulation(
                in: world, from: yard.ground(at: CGFloat(start)),
                actor: actor, right: start < 400, seed: 1)
            sim.isCurious = true
            sim.isPlayful = true
            for _ in 0..<5 { sim.advance(by: 1.0 / 30) }
            let started = sim.play(.bank)
            #expect(started)
            var caught = false
            var gap = CGFloat.infinity
            for _ in 0..<1700 {
                sim.advance(by: PlaySimulation.step)
                if let ball = sim.looseBall {
                    let x = ball.center.x
                    let distance = max(divider.minX - x, x - divider.maxX) - ball.radius
                    gap = min(gap, distance)
                }
                caught = caught || sim.motion.gather?.caught == true
                if sim.returns > 0 { break }
            }
            let label = "\(actor), pole \(pole), shelf \(low)"
            #expect(abs(gap) < 0.001, "\(label) missed the divider by \(gap) points")
            #expect(caught && sim.banks == 1 && sim.returns == 1, "\(label)")
        }
    }

    @Test func featherFlutterStillAllowsBanksFromEitherSide() {
        for start: CGFloat in [96, 684] {
            var sim = PlaySimulation(
                in: stage, from: yard.ground(at: start), actor: .tuxedo,
                right: start < 400, seed: 1)
            let started = sim.play(.bank)
            #expect(started)
            for _ in 0..<1700 {
                sim.advance(by: PlaySimulation.step)
                if sim.returns > 0 { break }
            }
            #expect(sim.banks > 0 && sim.returns == 1)
        }
    }

    @Test func customAimIsFrameRateIndependentAndCanBeReplayed() {
        var a = runner(.football), b = runner(.football)
        let place = CGPoint(x: 353, y: 138)
        #expect(a.play(.toss, at: place) && b.play(.toss, at: place))
        var gap = CGFloat.infinity
        for _ in 0..<120 {
            a.advance(by: 1 / 30)
            for _ in 0..<4 { b.advance(by: PlaySimulation.step) }
            #expect(a.looseBall == b.looseBall && a.foot == b.foot)
            if let ball = a.looseBall { gap = min(gap, ball.center.distance(to: place)) }
        }
        #expect(gap < 10)
        let invalid = b.play(.toss, at: CGPoint(x: CGFloat.nan, y: 0))
        #expect(!invalid)
    }

    @Test func idleAthletesReallyPlayWithoutBeingAsked() {
        for actor in [DesktopActor.football, .soccer] {
            var s = runner(actor)
            s.isCurious = true
            s.isPlayful = true
            for _ in 0..<600 { s.advance(by: 0.2) }
            #expect(s.returns > 0, "\(actor)")
        }
    }

    @Test func aerialistsUseTheirEquipmentDuringTraversal() {
        var acrobat = runner(.silk), pilot = runner(.jet)
        #expect(acrobat.play(.swing) && pilot.play(.boost))
        var anchor: CGPoint?, hooked = false, fuel: CGFloat = 0, travel: CGFloat = 0
        for _ in 0..<300 {
            acrobat.advance(by: PlaySimulation.step)
            pilot.advance(by: PlaySimulation.step)
            if let tether = acrobat.motion.tether {
                // Each line holds its own anchor; a new line may take another.
                let point = CGPoint(x: acrobat.foot.x + tether.x * 90, y: acrobat.foot.y + tether.y * 90)
                if let anchor { #expect(anchor.distance(to: point) < 1.5) }
                anchor = point
                hooked = true
                travel = max(travel, acrobat.foot.x - 96)
            } else {
                anchor = nil
            }
            fuel = max(fuel, pilot.motion.thrust)
        }
        #expect(hooked && travel > 70 && acrobat.motion.tether == nil)
        #expect(fuel > 0.85)
        #expect(!acrobat.play(.boost) && !pilot.play(.swing))
    }

    @Test func uniformsAreSeparateAndNeverChangeTheOriginalIdentity() throws {
        var game = Game(now: Date(timeIntervalSince1970: 1))
        let identity = game.companion.identity
        var football = SportsKit()
        football.teamID = "nfl-buf"
        football.number = 17
        football.tone = .deep
        football.roots = [" 흑인  ", "흑인", "복합 배경"]
        var soccer = SportsKit()
        soccer.teamID = "soccer-bra"
        soccer.hair = .curls
        soccer.away = true
        game.preferences.dress(.football, in: football)
        game.preferences.dress(.soccer, in: soccer)
        game.preferences.dress(.original, in: soccer)
        let data = try JSONEncoder().encode(game)
        let read = try JSONDecoder().decode(Game.self, from: data)
        football.roots = ["흑인", "복합 배경"]
        #expect(read.preferences.uniform(for: .football) == football)
        #expect(read.preferences.uniform(for: .soccer) == soccer)
        #expect(read.preferences.uniform(for: .original) == SportsKit())
        #expect(read.companion.identity == identity)
    }
}
