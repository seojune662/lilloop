import Foundation
import Testing
@testable import LoopCore

/// The pass the player aims by hand. See Sources/LoopCore/AimedThrow.swift.
@Suite struct AimedThrowTests {
    let screen = CGRect(x: 0, y: 0, width: 1600, height: 900)
    var yard: Playground { Playground(visible: screen, height: 120) }
    var open: Terrain { Terrain(yard: yard, maps: []) }

    func passer(_ actor: DesktopActor = .football, at x: CGFloat = 500, in terrain: Terrain? = nil) -> PlaySimulation {
        var s = PlaySimulation(in: terrain ?? open, from: yard.ground(at: x), actor: actor, seed: 5)
        for _ in 0..<60 { s.advance(by: PlaySimulation.step) }
        return s
    }
    func run(_ s: inout PlaySimulation, _ seconds: Double) {
        for _ in 0..<Int((seconds / PlaySimulation.step).rounded()) { s.advance(by: PlaySimulation.step) }
    }
    func nearest(_ dots: [CGPoint], to p: CGPoint) -> CGFloat { dots.map { $0.distance(to: p) }.min() ?? .infinity }

    @Test func withAWallCloseInFrontOfHimHeOffersItTheOtherWay() throws {
        // He faces right, a few steps from the right edge of the display.
        var s = PlaySimulation(in: open, from: yard.ground(at: screen.maxX - 70), actor: .football, right: true, seed: 5)
        var took = false
        for _ in 0..<40 where !took {
            s.advance(by: PlaySimulation.step)
            if s.canTakeAim, s.motion.facesRight { took = s.takeAim() }
        }
        #expect(took && screen.maxX - s.foot.x < 1.6 * 120, "he took aim facing the wall, \(screen.maxX - s.foot.x) from it")
        run(&s, 0.7)
        let line = try #require(s.passPreview(gap: 12))
        let end = try #require(line.dots.last)
        #expect(end.x < s.foot.x - 200 && line.dots.count > 20, "\(line.dots.count) dots, to \(end)")
        #expect(!s.motion.facesRight)
        // With room in front of him it goes the way he faces.
        var open = passer(at: 500)
        let taken = open.takeAim()
        run(&open, 0.7)
        let ahead = try #require(open.passPreview(gap: 12)?.dots.last)
        #expect(taken && ahead.x > open.foot.x + 200 && open.motion.facesRight)
    }

    @Test func theBallFliesAlongTheDottedLineAsASpiralAndIsFetched() throws {
        var s = passer()
        let ready = s.canTakeAim, taken = s.takeAim()
        #expect(ready && taken && s.isAiming)
        let pointed = CGPoint(x: s.foot.x + 520, y: s.foot.y + 260)
        s.aimPass(at: pointed)
        run(&s, 0.7)
        #expect(s.looseBall == nil && s.motion.pass?.clock == 0)
        #expect((s.motion.pass?.presence ?? 0) > 0.98)
        #expect(abs(s.velocity.x) < 1 && s.motion.facesRight)
        let line = try #require(s.passPreview(gap: 12))
        // The line goes through the pointer and ends where the ball comes down.
        #expect(nearest(line.dots, to: pointed) < 9)
        let landing = try #require(line.landing)
        #expect(landing.x > pointed.x && abs(landing.y - s.foot.y) < 1)

        let stood = s.foot
        let thrown = s.letFly()
        #expect(thrown && s.isThrowing)
        s.lowerAim()
        #expect(s.isAiming, "a pass on its way cannot be lowered")
        run(&s, Double(PassPose.releaseAt) - PlaySimulation.step * 1.5)
        #expect(s.looseBall == nil && !s.motion.hasLooseBall)
        run(&s, PlaySimulation.step * 3)
        let first = try #require(s.looseBall)
        #expect(s.motion.hasLooseBall && !s.isAiming && s.isPlayingCatch)
        // It leaves from where the skeleton is told the hand lets go.
        let hand = try #require(s.motion.pass?.release)
        let from = CGPoint(x: stood.x + hand.x * 120, y: stood.y + hand.y * 120)
        #expect(first.center.distance(to: from) < 30)

        var rolled: CGFloat = 0, last = first.roll, flown = 0, held = 0.0
        var seen = first
        while let ball = s.looseBall, ball.spirals, flown < 400 {
            #expect(nearest(line.dots, to: ball.center) < 8.5, "left the line at \(ball.center)")
            // Nose along the flight, turning steadily about its length.
            let along = atan2(ball.center.y - seen.center.y, ball.center.x - seen.center.x)
            if flown > 2 { #expect(abs((ball.angle - along).remainder(dividingBy: 2 * .pi)) < 0.12) }
            rolled += abs(ball.roll - last)
            last = ball.roll
            seen = ball
            flown += 1
            if abs(s.velocity.x) < 1 { held += PlaySimulation.step }
            s.advance(by: PlaySimulation.step)
        }
        #expect(flown > 60 && rolled > 3 * 2 * .pi, "\(flown) steps, \(rolled) radians")
        // The arm follows through before the legs go.
        #expect(held >= Double(PassPose.recover - PassPose.releaseAt) - 0.05)
        #expect(seen.center.distance(to: CGPoint(x: landing.x, y: landing.y + seen.radius)) < 14)

        var far: CGFloat = 0
        for _ in 0..<1800 where s.returns == 0 {
            s.advance(by: PlaySimulation.step)
            far = max(far, abs(s.foot.x - stood.x))
        }
        #expect(s.returns == 1 && s.looseBall == nil && !s.motion.hasLooseBall && !s.isPlayingCatch)
        #expect(far > 300, "it went after the ball: \(far)")
        run(&s, 1)
        #expect(s.motion.pass == nil)
    }

    @Test func aimFollowsThePointerToEitherSideAndCanBeLowered() throws {
        var s = passer()
        let taken = s.takeAim()
        #expect(taken)
        run(&s, 0.4)
        // Nothing pointed at yet: a pass of its own, the way it faces.
        let ready = try #require(s.passPreview(gap: 14))
        #expect(ready.dots.count > 8 && (ready.landing?.x ?? 0) > s.foot.x + 200)
        // Still on the body: the same.
        s.aimPass(at: CGPoint(x: s.foot.x + 20, y: s.foot.y + 80))
        run(&s, 0.3)
        #expect(s.passPreview(gap: 14) == ready)

        let behind = CGPoint(x: s.foot.x - 150, y: s.foot.y + 420)
        s.aimPass(at: behind)
        run(&s, 0.9)
        #expect(!s.motion.facesRight)
        let turned = try #require(s.passPreview(gap: 14))
        #expect(nearest(turned.dots, to: behind) < 9)
        #expect((turned.landing?.x ?? .infinity) < behind.x)
        #expect((s.motion.pass?.loft ?? 0) > 0.9, "a high ball is thrown upward")

        s.lowerAim()
        #expect(!s.isAiming && s.passPreview(gap: 14) == nil)
        run(&s, 1.5)
        #expect(s.motion.pass == nil && s.looseBall == nil && s.returns == 0)
        let nothing = s.letFly()
        #expect(!nothing)
    }

    @Test func whatIsOutOfReachFallsShortAndTheArmComesBackFurtherForIt() {
        let h: CGFloat = 120
        let start = CGPoint(x: 100, y: 130)
        var last: CGFloat = 0
        for distance in stride(from: CGFloat(150), through: 3000, by: 150) {
            let v = AimedThrow.velocity(from: start, to: CGPoint(x: start.x + distance, y: start.y), scale: h)
            let speed = hypot(v.x, v.y)
            #expect(speed <= AimedThrow.fastest * h + 0.5 && speed >= AimedThrow.slowest * h - 0.5)
            #expect(speed >= last - 0.5)
            last = speed
            let draw = AimedThrow.draw(for: v, scale: h)
            #expect(draw >= 0 && draw <= 1)
        }
        #expect(AimedThrow.draw(for: AimedThrow.velocity(from: start, to: CGPoint(x: 3100, y: 130), scale: h), scale: h) > 0.99)
        // Straight up comes straight down.
        let up = AimedThrow.velocity(from: start, to: CGPoint(x: start.x, y: start.y + 300), scale: h)
        #expect(abs(up.x) < 0.001 && up.y > 0)
        let over = AimedThrow.velocity(from: start, to: CGPoint(x: start.x, y: start.y + 3000), scale: h)
        #expect(hypot(over.x, over.y) <= AimedThrow.fastest * h + 0.5)
    }

    @Test func theLineBouncesOffWhatStandsInTheWayAndLandsOnWhatIsUnderIt() throws {
        let shelf = CGRect(x: 900, y: yard.limits.minY, width: 420, height: 300)
        let wall = CGRect(x: 760, y: yard.limits.minY, width: 8, height: 520)
        let scene = Terrain(yard: yard, maps: [Landmarks(window: screen, boxes: [shelf])])
        var s = passer(in: scene)
        let taken = s.takeAim()
        #expect(taken)
        // Onto the top of the box.
        s.aimPass(at: CGPoint(x: shelf.midX, y: shelf.maxY + 60))
        run(&s, 0.8)
        let line = try #require(s.passPreview(gap: 12))
        let landing = try #require(line.landing)
        #expect(abs(landing.y - shelf.maxY) < 1 && shelf.insetBy(dx: -1, dy: 0).contains(CGPoint(x: landing.x, y: shelf.midY)))
        let thrown = s.letFly()
        #expect(thrown)
        var top: CGFloat = 0
        for _ in 0..<240 {
            s.advance(by: PlaySimulation.step)
            if let ball = s.looseBall, ball.center.x > shelf.minX { top = max(top, ball.center.y) }
        }
        #expect(top > shelf.maxY)

        let blocked = Terrain(yard: yard, maps: [Landmarks(window: screen, uprights: [wall])])
        var t = passer(in: blocked)
        let aimed = t.takeAim()
        #expect(aimed)
        t.aimPass(at: CGPoint(x: 1300, y: t.foot.y + 200))
        run(&t, 0.8)
        let bounced = try #require(t.passPreview(gap: 12))
        #expect(bounced.dots.allSatisfy { $0.x < wall.minX })
        #expect((bounced.landing?.x ?? .infinity) < wall.minX)
        let away = t.letFly()
        #expect(away)
        run(&t, 1.2)
        // Knocked out of its spiral, it tumbles.
        let ball = try #require(t.looseBall)
        #expect(ball.twist == 0 && ball.center.x < wall.minX)
    }

    @Test func aimedPassesReplayAtAnyFrameRate() {
        var a = passer(), b = passer()
        let place = CGPoint(x: 1010, y: 470)
        for _ in 0..<90 {
            if !a.isAiming {
                let first = a.takeAim(), second = b.takeAim()
                #expect(first && second)
            }
            a.aimPass(at: place); b.aimPass(at: place)
            a.advance(by: 1 / 30)
            for _ in 0..<4 { b.advance(by: PlaySimulation.step) }
        }
        #expect(a.passPreview(gap: 10) == b.passPreview(gap: 10))
        let first = a.letFly(), second = b.letFly()
        #expect(first && second)
        for _ in 0..<150 {
            a.advance(by: 1 / 30)
            for _ in 0..<4 { b.advance(by: PlaySimulation.step) }
            #expect(a.looseBall == b.looseBall && a.foot == b.foot)
        }
        #expect(a.returns + (a.looseBall == nil ? 0 : 1) > 0)
    }

    @Test func onlyThePasserAimsAndOnlyWithItsFeetDown() {
        for actor in [DesktopActor.tabby, .soccer, .robot, .original] {
            var other = passer(actor)
            let taken = other.takeAim()
            #expect(!other.aimsPasses && !taken && !other.isAiming && other.passPreview(gap: 12) == nil)
        }
        var s = passer()
        let jumped = s.jump()
        #expect(jumped)
        run(&s, 0.1)
        let inAir = s.takeAim()
        #expect(!s.canTakeAim && !inAir)
        run(&s, 1.5)
        let landed = s.takeAim()
        #expect(landed)
        // A jump asked for meanwhile puts the ball down.
        let again = s.jump()
        #expect(again && !s.isAiming)
        run(&s, 2)
        #expect(s.looseBall == nil && s.motion.pass == nil)
    }

    @Test func aPointerRestingOnItKeepsItStill() {
        var s = passer()
        s.isCurious = true
        s.isPlayful = true
        // It may have been on its way somewhere: it pulls up first.
        for _ in 0..<60 {
            s.linger()
            s.advance(by: PlaySimulation.step)
        }
        let stood = s.foot
        for _ in 0..<480 {
            s.linger()
            s.advance(by: PlaySimulation.step)
        }
        #expect(abs(s.foot.x - stood.x) < 2 && s.canTakeAim)
        // Left alone again, it goes on with its day.
        var moved: CGFloat = 0
        for _ in 0..<1200 {
            s.advance(by: PlaySimulation.step)
            moved = max(moved, abs(s.foot.x - stood.x))
        }
        #expect(moved > 30)
    }
}
