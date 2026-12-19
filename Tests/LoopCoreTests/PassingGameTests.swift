import CoreGraphics
import Foundation
import Testing

@testable import LoopCore

/// Catch and passing with two teammates on the floor of the screen. See
/// LoopCore/PassingGame.swift.
@Suite struct PassingGameTests {
    static let screen = CGRect(x: 0, y: 80, width: 1512, height: 860)
    static let h: CGFloat = 132

    private func game(_ actor: DesktopActor, seed: UInt64 = 7, main: CGPoint? = CGPoint(x: 700, y: 86)) -> PassingGame {
        PassingGame(actor: actor, field: Self.screen, height: Self.h, main: main, seed: seed)
    }

    private func finite(_ p: CGPoint) -> Bool { p.x.isFinite && p.y.isFinite }

    private func check(_ g: PassingGame) {
        for v in g.views {
            #expect(finite(v.foot))
            #expect(v.motion.heading.isFinite && v.motion.stride.isFinite && v.motion.lean.isFinite)
            if v.shown, v.index == 0 || !g.isLeaving {
                // Teammates come in from beyond the edges; once in, nobody leaves the screen.
                if v.foot.x > Self.screen.minX && v.foot.x < Self.screen.maxX {
                    #expect(v.foot.y >= Self.screen.minY - 0.5)
                }
            }
        }
        if let b = g.looseBall {
            #expect(finite(b.center))
            #expect(b.center.x >= Self.screen.minX - 1 && b.center.x <= Self.screen.maxX + 1)
            #expect(b.center.y >= Self.screen.minY - 1)
        }
    }

    private func play(_ g: inout PassingGame, seconds: Double, every: Double = 1.0 / 60, _ look: ((PassingGame) -> Void)? = nil) {
        var t = 0.0
        while t < seconds {
            g.advance(by: every)
            t += every
            look?(g)
        }
    }

    @Test(arguments: [DesktopActor.football, .soccer])
    func theyPlayAmongThemselves(_ actor: DesktopActor) {
        var g = game(actor)
        var inside = 0
        play(&g, seconds: 45) { g in
            check(g)
            if g.views.dropFirst().allSatisfy({ $0.foot.x > Self.screen.minX && $0.foot.x < Self.screen.maxX }) { inside += 1 }
        }
        #expect(inside > 2000)
        #expect(g.passes >= 6, "passes \(g.passes)")
        #expect(g.catches + g.pickups >= 5, "catches \(g.catches) pickups \(g.pickups)")
        // Everyone has had the ball at some point is not required; but the
        // game is still going and somebody has it or it is in play.
        #expect(!g.finished)
    }

    @Test(arguments: [DesktopActor.football, .soccer])
    func sameSeedSameGame(_ actor: DesktopActor) {
        var a = game(actor, seed: 99), b = game(actor, seed: 99)
        play(&a, seconds: 12)
        play(&b, seconds: 12)
        #expect(a.views == b.views)
        #expect(a.passes == b.passes)
        var c = game(actor, seed: 100)
        play(&c, seconds: 12)
        #expect(c.views != a.views)
    }

    @Test(arguments: [DesktopActor.football, .soccer])
    func aClickPassesToATeammate(_ actor: DesktopActor) {
        var g = game(actor)
        g.autoplay = false
        play(&g, seconds: 3)
        #expect(g.holder == 0)
        let ok = g.beginAim(by: 0)
        #expect(ok)
        play(&g, seconds: 0.3)
        let released = g.releaseAim(at: nil)
        #expect(released)
        var caught = false
        play(&g, seconds: 6) { g in if let h = g.holder, h != 0 { caught = true } }
        #expect(caught)
        #expect(g.passes == 1)
    }

    @Test func anAimedThrowGoesWhereThePointerIs() {
        var g = game(.football)
        g.autoplay = false
        play(&g, seconds: 3)
        let target = CGPoint(x: 1150, y: 86 + 1.1 * Self.h)
        let ok = g.beginAim(by: 0)
        #expect(ok)
        g.aim(at: target)
        let line = g.aimLine(gap: 12, phase: 0)
        #expect(line != nil)
        // The dotted line passes by the pointer.
        let nearest = line?.dots.map { $0.distance(to: target) }.min() ?? .infinity
        #expect(nearest < 0.25 * Self.h, "nearest dot \(nearest)")
        play(&g, seconds: 0.2)
        let released = g.releaseAim(at: target)
        #expect(released)
        var closest = CGFloat.infinity
        play(&g, seconds: 1.6) { g in if let b = g.looseBall { closest = min(closest, b.center.distance(to: target)) } }
        // Unless someone caught it on the way, it went through the pointer.
        #expect(closest < 0.3 * Self.h || g.catches > 0, "closest \(closest)")
        play(&g, seconds: 6)
        #expect(g.holder != nil || g.catches + g.pickups > 0)
    }

    @Test func anAimedGroundPassStopsNearThePointer() {
        var g = game(.soccer)
        g.autoplay = false
        play(&g, seconds: 3)
        // Make room: nobody should get to it before it stops.
        let target = CGPoint(x: 700 - 3.2 * Self.h, y: 90)
        let ok = g.beginAim(by: 0)
        #expect(ok)
        g.aim(at: target)
        let line = g.aimLine(gap: 12, phase: 0)
        #expect(line != nil)
        let released = g.releaseAim(at: target)
        #expect(released)
        var rest: CGPoint?
        play(&g, seconds: 6) { g in
            if let b = g.looseBall, rest == nil, abs(b.center.x - target.x) < 0.5 * Self.h { rest = b.center }
        }
        #expect(rest != nil || g.catches + g.pickups > 0)
        play(&g, seconds: 6)
        #expect(g.holder != nil)
    }

    @Test(arguments: [DesktopActor.football, .soccer])
    func aFlungBallIsRunDown(_ actor: DesktopActor) {
        var g = game(actor)
        g.autoplay = false
        play(&g, seconds: 3)
        // Put the ball loose by passing it, then take it out of the air.
        let ok = g.beginAim(by: 0)
        #expect(ok)
        let released = g.releaseAim(at: CGPoint(x: 1000, y: 86 + 1.5 * Self.h))
        #expect(released)
        var grabbed = false
        var t = 0.0
        while t < 2, !grabbed {
            g.advance(by: 1.0 / 60)
            t += 1.0 / 60
            if let b = g.looseBall { grabbed = g.grabBall(at: b.center) }
        }
        #expect(grabbed)
        #expect(g.ballInHand)
        // A quick flick up and to the left.
        var p = g.looseBall?.center ?? .zero
        for _ in 0..<8 {
            p.x -= 14
            p.y += 9
            g.moveBall(to: p)
            g.advance(by: 1.0 / 60)
        }
        g.releaseBall(at: p)
        #expect(!g.ballInHand)
        let v = g.looseBall.map { _ in true } ?? false
        #expect(v)
        var gathered = false
        play(&g, seconds: 10) { g in if g.holder != nil { gathered = true } }
        #expect(gathered)
    }

    @Test(arguments: [DesktopActor.football, .soccer])
    func theOwnCharacterLeavesAndComesBack(_ actor: DesktopActor) {
        var g = game(actor)
        play(&g, seconds: 4)
        g.removeMain()
        #expect(g.mainAway)
        #expect(g.holder != 0)
        let before = g.passes
        play(&g, seconds: 25)
        #expect(g.passes > before, "the other two keep playing")
        #expect(g.views[0].shown == false)
        // Put back up on a window edge: it walks off it and drops to the floor.
        g.rejoin(at: CGPoint(x: 400, y: 500), ledge: 250...620)
        #expect(g.mainPlaying)
        var landed = false
        play(&g, seconds: 6) { g in if abs(g.views[0].foot.y - 86) < 1 { landed = true } }
        #expect(landed)
        play(&g, seconds: 30)
        #expect(g.views[0].foot.x > Self.screen.minX && g.views[0].foot.x < Self.screen.maxX)
    }

    @Test(arguments: [DesktopActor.football, .soccer])
    func comingAndGoing(_ actor: DesktopActor) {
        var g = game(actor)
        // They come in from beyond the edges.
        #expect(g.views.dropFirst().allSatisfy { $0.foot.x < Self.screen.minX || $0.foot.x > Self.screen.maxX })
        play(&g, seconds: 6)
        #expect(g.views.dropFirst().allSatisfy { $0.foot.x > Self.screen.minX && $0.foot.x < Self.screen.maxX })
        play(&g, seconds: 7)
        g.leave()
        play(&g, seconds: 20)
        #expect(g.finished)
        // The ball ends up with the player's own character.
        #expect(g.holder == 0)
        #expect(g.views.dropFirst().allSatisfy { !$0.shown })
    }

    @Test func goingWhileAwayTakesTheBallAlong() {
        var g = game(.soccer)
        play(&g, seconds: 5)
        g.removeMain()
        g.leave()
        play(&g, seconds: 20)
        #expect(g.finished)
    }

    @Test func aTeammateCanBePickedUpAndDropped() {
        var g = game(.football)
        play(&g, seconds: 6)
        let mate = g.views[1]
        let grip = CGPoint(x: mate.foot.x, y: mate.foot.y + 0.6 * Self.h)
        let ok = g.grabPlayer(1, at: grip)
        #expect(ok)
        var p = grip
        for _ in 0..<20 {
            p.y += 6
            g.movePlayer(to: p)
            g.advance(by: 1.0 / 60)
        }
        #expect(g.views[1].airborne)
        g.releasePlayer(at: p)
        play(&g, seconds: 3)
        #expect(abs(g.views[1].foot.y - 86) < 1)
        play(&g, seconds: 15)
        #expect(g.passes > 0)
    }

    @Test func spotsFitTheScreen() {
        let spots = PassingGame.spots(around: 100, count: 2, in: Self.screen, h: Self.h)
        #expect(spots.count == 2)
        for s in spots { #expect(s > Self.screen.minX && s < Self.screen.maxX) }
        let narrow = PassingGame.spots(around: 300, count: 2, in: CGRect(x: 0, y: 0, width: 600, height: 400), h: 200)
        for s in narrow { #expect(s > 0 && s < 600) }
    }

    /// Watches a game for `seconds` and measures what the second round of
    /// requests asks of it.
    private struct Watch {
        var touches = [0, 0, 0]
        var longestWait = [0.0, 0.0, 0.0]
        var longestStill = [0.0, 0.0, 0.0]
        var nearest: [CGFloat] = []
        var fromMain: [CGFloat] = []
        var callFrames = 0
        var groundStarts = 0
        var groundRise: CGFloat = 0
    }

    private func watch(_ actor: DesktopActor, h: CGFloat = 132, seed: UInt64 = 7, seconds: Double = 90) -> Watch {
        var g = PassingGame(actor: actor, field: Self.screen, height: h, main: CGPoint(x: 700, y: 86), seed: seed)
        var w = Watch()
        var last = [0.0, 0.0, 0.0], since = [0.0, 0.0, 0.0]
        var lastX = g.views.map(\.foot.x)
        var holder: Int? = 0
        var before: LooseBall?
        var follow = 0
        var t = 0.0
        while t < seconds {
            g.advance(by: 1.0 / 60)
            t += 1.0 / 60
            if let now = g.holder {
                if now != holder { w.touches[now] += 1 }
                w.longestWait[now] = max(w.longestWait[now], t - last[now])
                last[now] = t
            }
            holder = g.holder
            let xs = g.views.map(\.foot.x)
            if t > 4 {
                for i in 0..<3 {
                    w.nearest.append((0..<3).filter { $0 != i }.map { abs(xs[$0] - xs[i]) }.min()! / h)
                    if i > 0 { w.fromMain.append(abs(xs[i] - xs[0]) / h) }
                    if abs(xs[i] - lastX[i]) > 0.06 * h { lastX[i] = xs[i]; since[i] = t }
                    w.longestStill[i] = max(w.longestStill[i], t - since[i])
                }
            }
            for v in g.views where v.motion.touch > 0.5 && v.index != g.holder { w.callFrames += 1 }
            let floor = g.world.ground.y
            if actor == .soccer, let b = g.looseBall, before == nil, abs(b.center.y - (floor + b.radius)) < 1 {
                w.groundStarts += 1
                follow = 12
            }
            if follow > 0, let b = g.looseBall {
                w.groundRise = max(w.groundRise, b.center.y - (floor + b.radius))
                follow -= 1
            }
            before = g.looseBall
        }
        for i in 0..<3 { w.longestWait[i] = max(w.longestWait[i], t - last[i]) }
        w.nearest.sort()
        w.fromMain.sort()
        return w
    }

    @Test(arguments: [DesktopActor.football, .soccer])
    func allThreeGetTheBall(_ actor: DesktopActor) {
        for seed: UInt64 in [7, 3] {
            let w = watch(actor, seed: seed)
            #expect(w.touches.allSatisfy { $0 >= 6 }, "\(w.touches)")
            #expect(w.longestWait.allSatisfy { $0 < 25 }, "\(w.longestWait)")
        }
    }

    @Test(arguments: [DesktopActor.football, .soccer])
    func offTheBallNobodyStandsStill(_ actor: DesktopActor) {
        let w = watch(actor, seconds: 60)
        // Steps, shuffles and runs; a little longer only for the one busy with the ball.
        #expect(w.longestStill.allSatisfy { $0 < 9 }, "\(w.longestStill)")
        // A hand up for it now and then, not all the time.
        #expect(w.callFrames > 60 && w.callFrames < 60 * 60 * 3 / 5, "\(w.callFrames)")
    }

    @Test(arguments: [DesktopActor.football, .soccer])
    func theyKeepTogetherAndApart(_ actor: DesktopActor) {
        for h: CGFloat in [132, 64] {
            let w = watch(actor, h: h, seconds: 60)
            let median = w.nearest[w.nearest.count / 2]
            #expect(median > 3.2 && median < 8.5, "median nearest \(median) at \(h)")
            #expect(w.fromMain[w.fromMain.count * 95 / 100] < 11, "far from the own character at \(h)")
        }
    }

    @Test func aPassAlongTheFloorLeavesFromTheFloor() {
        let w = watch(.soccer, seconds: 60)
        #expect(w.groundStarts >= 5)
        #expect(w.groundRise < 0.5)
    }

    @Test func teammatesWearTheTeamButAreNotCopies() {
        var main = SportsKit()
        main.teamID = "soccer-kor"
        main.number = 7
        main.tone = .deep
        let kits = PassingGame.teammateKits(main: main, count: 2)
        #expect(kits.count == 2)
        #expect(kits.allSatisfy { $0.teamID == "soccer-kor" })
        let numbers = Set(kits.map(\.number) + [main.number])
        #expect(numbers.count == 3)
        #expect(Set(kits.map(\.appearanceID) + [main.appearanceID]).count == 3)
    }

    @Test func releaseVelocityFollowsThePointer() {
        let trail = (0..<10).map { i in (Double(i) / 100, CGPoint(x: CGFloat(i) * 5, y: 0)) }
        let v = PassingGame.releaseVelocity(trail, at: 0.09)
        #expect(abs(v.x - 500) < 1)
        #expect(abs(v.y) < 0.001)
    }
}
