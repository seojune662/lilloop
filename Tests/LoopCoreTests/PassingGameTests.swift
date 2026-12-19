import CoreGraphics
import Foundation
import Testing

@testable import LoopCore

/// Catch and passing with teammates, on the floor of the screen and on the
/// tops of windows. See LoopCore/PassingGame.swift. Most checks here play
/// with two teammates, as the game first did; the game itself starts with one.
@Suite struct PassingGameTests {
    static let screen = CGRect(x: 0, y: 80, width: 1512, height: 860)
    static let h: CGFloat = 132

    private func game(
        _ actor: DesktopActor, seed: UInt64 = 7, main: CGPoint? = CGPoint(x: 700, y: 86), teammates: Int = 2,
        seat: Perch? = nil, maps: [Landmarks] = []
    ) -> PassingGame {
        PassingGame(actor: actor, field: Self.screen, height: Self.h, main: main, seat: seat, maps: maps,
                    teammates: teammates, seed: seed)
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
        // Put back up on a window edge: it stays up there and plays from it.
        g.rejoin(at: CGPoint(x: 400, y: 500), ledge: 250...620)
        #expect(g.mainPlaying)
        var up = true, had = false
        play(&g, seconds: 40) { g in
            if abs(g.views[0].foot.y - 500) > 1 { up = false }
            if g.holder == 0 { had = true }
        }
        #expect(up)
        #expect(had, "the ball comes up to it")
        #expect(g.views[0].foot.x >= 250 && g.views[0].foot.x <= 620)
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
        var g = PassingGame(actor: actor, field: Self.screen, height: h, main: CGPoint(x: 700, y: 86), teammates: 2, seed: seed)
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

    // MARK: - One teammate to start with, more with +, and anywhere on the screen

    /// A window whose top is at `top`, from `left` to `right`.
    private func window(_ left: CGFloat, _ right: CGFloat, top: CGFloat, number: UInt32 = 7) -> Landmarks {
        Landmarks(window: CGRect(x: left, y: top - 260, width: right - left, height: 260), source: 4242, number: number)
    }

    private func seat(on map: Landmarks, x: CGFloat) -> Perch {
        Perch(frame: map.window, map: map, x: x)
    }

    @Test(arguments: [DesktopActor.football, .soccer])
    func oneTeammateToStartWith(_ actor: DesktopActor) {
        var g = PassingGame(actor: actor, field: Self.screen, height: Self.h, main: CGPoint(x: 700, y: 86), seed: 7)
        #expect(g.views.count == 2)
        #expect(g.teammates == 1)
        var touches = [0, 0]
        var holder: Int? = 0
        play(&g, seconds: 45) { g in
            check(g)
            if let now = g.holder, now != holder { touches[now] += 1 }
            holder = g.holder
        }
        #expect(g.passes >= 8, "passes \(g.passes)")
        #expect(touches.allSatisfy { $0 >= 4 }, "\(touches)")
    }

    @Test(arguments: [DesktopActor.football, .soccer])
    func moreTeammatesComeAndGo(_ actor: DesktopActor) {
        var g = game(actor, teammates: 1)
        play(&g, seconds: 6)
        g.setTeammates(3)
        #expect(g.teammates == 3)
        #expect(g.views.count == 4)
        play(&g, seconds: 8)
        #expect(g.views.allSatisfy { $0.shown && $0.foot.x > Self.screen.minX && $0.foot.x < Self.screen.maxX })
        var touched = Set<Int>()
        play(&g, seconds: 60) { g in check(g); if let i = g.holder { touched.insert(i) } }
        #expect(touched.count == 4, "\(touched)")
        g.setTeammates(1)
        play(&g, seconds: 15)
        #expect(g.views.filter(\.shown).count == 2)
        #expect(g.views.count == 2, "those who went home are let go")
        let before = g.passes
        play(&g, seconds: 15)
        #expect(g.passes > before)
        // And up again: as many as asked for, up to the most there is room for.
        g.setTeammates(99)
        #expect(g.teammates == PassingGame.mostTeammates)
        #expect(g.views.count == PassingGame.mostTeammates + 1)
        play(&g, seconds: 20) { g in check(g) }
    }

    @Test(arguments: [DesktopActor.football, .soccer])
    func theyPlayUpToAWindowTop(_ actor: DesktopActor) {
        let map = window(300, 800, top: 460)
        var g = game(actor, main: CGPoint(x: 520, y: 460), teammates: 2, seat: seat(on: map, x: 520), maps: [map])
        #expect(abs(g.views[0].foot.y - 460) < 0.5)
        #expect(g.mainSeat != nil)
        var up = true, had = 0, holder: Int? = 0
        play(&g, seconds: 60) { g in
            check(g)
            if abs(g.views[0].foot.y - 460) > 0.5 { up = false }
            if let now = g.holder, now != holder, now == 0 { had += 1 }
            holder = g.holder
        }
        #expect(up, "the own character stays on its window")
        #expect(had >= 3, "the ball comes up to it \(had) times")
        #expect(g.passes >= 8, "passes \(g.passes)")
    }

    @Test(arguments: [DesktopActor.football, .soccer])
    func aTeammatePutOnAWindowPlaysThere(_ actor: DesktopActor) {
        let map = window(900, 1400, top: 520)
        var g = game(actor, main: CGPoint(x: 500, y: 86), teammates: 1, maps: [map])
        play(&g, seconds: 6)
        let mate = g.views[1]
        let grip = CGPoint(x: mate.foot.x, y: mate.foot.y + 0.6 * Self.h)
        let grabbed = g.grabPlayer(1, at: grip)
        #expect(grabbed)
        // Carried up over the window and let go there.
        let to = CGPoint(x: 1150, y: 520 + 0.9 * Self.h)
        for k in 1...40 {
            g.movePlayer(to: grip.interpolate(to: to, amount: CGFloat(k) / 40))
            g.advance(by: 1.0 / 60)
        }
        for _ in 0..<10 { g.movePlayer(to: to); g.advance(by: 1.0 / 60) }
        g.releasePlayer(at: to)
        play(&g, seconds: 2)
        #expect(abs(g.views[1].foot.y - 520) < 0.5, "it came down on the window: \(g.views[1].foot)")
        var stayed = true, had = 0, holder = g.holder
        play(&g, seconds: 40) { g in
            check(g)
            if abs(g.views[1].foot.y - 520) > 0.5 { stayed = false }
            if let now = g.holder, now != holder, now == 1 { had += 1 }
            holder = g.holder
        }
        #expect(stayed)
        #expect(had >= 3, "it gets the ball up there \(had) times")
    }

    @Test func aHeldTeammateCatchesAndThrowsOn() {
        var g = game(.football, teammates: 1)
        g.autoplay = false
        play(&g, seconds: 4)
        #expect(g.holder == 0)
        let mate = g.views[1]
        let grip = CGPoint(x: mate.foot.x, y: mate.foot.y + 0.6 * Self.h)
        let grabbed = g.grabPlayer(1, at: grip)
        #expect(grabbed)
        let up = CGPoint(x: grip.x, y: grip.y + 1.2 * Self.h)
        for k in 1...20 { g.movePlayer(to: grip.interpolate(to: up, amount: CGFloat(k) / 20)); g.advance(by: 1.0 / 60) }
        let aiming = g.beginAim(by: 0)
        #expect(aiming)
        play(&g, seconds: 0.3)
        let released = g.releaseAim(at: nil)
        #expect(released)
        var caught = false
        play(&g, seconds: 4) { g in if g.holder == 1 { caught = true } }
        #expect(caught, "caught in the air, in the pointer's hand")
        #expect(g.views[1].held)
        // Still held up, it throws it back when left to itself.
        g.autoplay = true
        var back = false
        play(&g, seconds: 8) { g in if g.holder == 0 { back = true } }
        #expect(back)
    }

    @Test func aHeldTeammateHeadsItOn() {
        var g = game(.soccer, teammates: 1)
        g.autoplay = false
        play(&g, seconds: 4)
        #expect(g.holder == 0)
        let mate = g.views[1]
        let grip = CGPoint(x: mate.foot.x, y: mate.foot.y + 0.6 * Self.h)
        let grabbed = g.grabPlayer(1, at: grip)
        #expect(grabbed)
        let up = CGPoint(x: grip.x, y: grip.y + 0.8 * Self.h)
        for k in 1...20 { g.movePlayer(to: grip.interpolate(to: up, amount: CGFloat(k) / 20)); g.advance(by: 1.0 / 60) }
        let aiming = g.beginAim(by: 0)
        #expect(aiming)
        play(&g, seconds: 0.3)
        let released = g.releaseAim(at: nil)
        #expect(released)
        var back = false
        play(&g, seconds: 8) { g in if g.holder == 0 { back = true } }
        #expect(g.passes == 2, "the pass and the header: \(g.passes)")
        #expect(back)
    }

    @Test(arguments: [DesktopActor.football, .soccer])
    func theOwnCharacterHeldUpStaysInTheGame(_ actor: DesktopActor) {
        var g = game(actor, teammates: 2)
        play(&g, seconds: 5)
        // The desktop picks it up and carries it about.
        var caught = false
        for k in 0..<(60 * 20) {
            let foot = CGPoint(x: 700 + 120 * sin(CGFloat(k) / 90), y: 86 + 1.4 * Self.h)
            g.holdMain(at: foot)
            g.advance(by: 1.0 / 60)
            check(g)
            if actor == .football, g.holder == 0 { caught = true }
        }
        #expect(g.mainHeld)
        #expect(g.views[0].shown && g.views[0].held)
        if actor == .football { #expect(caught, "it catches up in the hand") }
        #expect(g.passes >= 3, "passes \(g.passes)")
        // Put down on a window: it plays from there.
        let map = window(200, 700, top: 420)
        g.update(maps: [map])
        g.rejoin(at: CGPoint(x: 450, y: 420), seat: seat(on: map, x: 450))
        #expect(!g.mainHeld)
        #expect(g.mainSeat != nil)
        var had = false
        play(&g, seconds: 40) { g in if g.holder == 0 { had = true } }
        #expect(had)
        #expect(abs(g.views[0].foot.y - 420) < 0.5)
    }

    @Test(arguments: [DesktopActor.football, .soccer])
    func windowsMoveAndGo(_ actor: DesktopActor) {
        let map = window(300, 800, top: 460)
        var g = game(actor, main: CGPoint(x: 520, y: 460), teammates: 1, seat: seat(on: map, x: 520), maps: [map])
        play(&g, seconds: 3)
        let x = g.views[0].foot.x
        // The window is dragged right and down: the own character goes with it.
        let moved = Landmarks(window: map.window.offsetBy(dx: 140, dy: -60), source: map.source, number: map.number)
        g.update(maps: [moved])
        g.advance(by: 1.0 / 60)
        #expect(abs(g.views[0].foot.y - 400) < 0.5)
        #expect(abs(g.views[0].foot.x - (x + 140)) < 0.3 * Self.h)
        play(&g, seconds: 3)
        // Closed: it drops to the floor and plays on.
        g.update(maps: [])
        play(&g, seconds: 2)
        #expect(abs(g.views[0].foot.y - 86) < 0.5)
        let before = g.passes
        play(&g, seconds: 20)
        #expect(g.passes > before)
    }

    /// A restless hand: players picked up and dropped anywhere, the own
    /// character carried about and put down on windows, windows opened,
    /// moved and closed, teammates added and sent home. The game never
    /// breaks, and once the hand is still it goes on.
    @Test(arguments: [DesktopActor.football, .soccer])
    func aRestlessHandNeverBreaksIt(_ actor: DesktopActor) {
        for seed: UInt64 in [1, 2, 3] {
            var dice = Dice(seed &* 77)
            func roll(_ range: ClosedRange<CGFloat>) -> CGFloat { range.lowerBound + dice.next() * (range.upperBound - range.lowerBound) }
            var maps = [window(200, 700, top: 420, number: 1), window(950, 1400, top: 560, number: 2)]
            var g = game(actor, seed: seed, teammates: 1, maps: maps)
            var t = 0.0
            var holding: Int?
            var mainHeld = false
            var hand = CGPoint(x: 700, y: 300)
            while t < 80 {
                // Something every half second or so.
                if dice.next() < 1.0 / 30 {
                    switch Int(dice.next() * 7) {
                    case 0:
                        g.setTeammates(1 + Int(dice.next() * 4))
                    case 1:
                        if holding == nil, g.views.count > 1 {
                            let i = 1 + Int(dice.next() * CGFloat(g.views.count - 1))
                            let v = g.views[i]
                            hand = CGPoint(x: v.foot.x, y: v.foot.y + 0.6 * Self.h)
                            if g.grabPlayer(i, at: hand) { holding = i }
                        } else if holding != nil {
                            g.releasePlayer(at: hand)
                            holding = nil
                        }
                    case 2:
                        mainHeld.toggle()
                        if !mainHeld {
                            // Put down on a window, or on the floor.
                            if dice.next() < 0.5, let map = maps.first {
                                let x = roll(map.window.minX + 40...map.window.maxX - 40)
                                g.rejoin(at: CGPoint(x: x, y: map.window.maxY), seat: seat(on: map, x: x))
                            } else {
                                g.rejoin(at: CGPoint(x: roll(100...1400), y: 86))
                            }
                        }
                    case 3:
                        // A window dragged somewhere else.
                        if !maps.isEmpty {
                            let k = Int(dice.next() * CGFloat(maps.count))
                            let m = maps[k]
                            maps[k] = Landmarks(
                                window: m.window.offsetBy(dx: roll(-200...200), dy: roll(-120...120)), source: m.source,
                                number: m.number)
                            g.update(maps: maps)
                        }
                    case 4:
                        // One closed, or one opened.
                        if maps.count > 1 || dice.next() < 0.3, !maps.isEmpty {
                            maps.removeLast()
                        } else {
                            let left = roll(60...1000)
                            maps.append(window(left, left + roll(240...500), top: roll(260...700), number: UInt32(10 + Int(t))))
                        }
                        g.update(maps: maps)
                    case 5:
                        if let b = g.looseBall, g.grabBall(at: b.center) {
                            g.moveBall(to: CGPoint(x: b.center.x + 20, y: b.center.y + 30))
                            g.advance(by: 1.0 / 60)
                            g.releaseBall(at: CGPoint(x: b.center.x + 40, y: b.center.y + 50))
                        }
                    default:
                        if g.canAim(0), g.beginAim(by: 0) {
                            g.aim(at: CGPoint(x: roll(100...1400), y: roll(90...700)))
                            g.advance(by: 1.0 / 60)
                            _ = g.releaseAim(at: dice.next() < 0.5 ? nil : CGPoint(x: roll(100...1400), y: roll(90...700)))
                        }
                    }
                }
                if holding != nil {
                    hand = CGPoint(x: min(1450, max(60, hand.x + roll(-9...9))), y: min(800, max(140, hand.y + roll(-6...7))))
                    g.movePlayer(to: hand)
                }
                if mainHeld { g.holdMain(at: CGPoint(x: 700 + 200 * sin(CGFloat(t)), y: 330 + 60 * cos(CGFloat(t) * 1.3))) }
                g.advance(by: 1.0 / 60)
                t += 1.0 / 60
                check(g)
                for v in g.views where v.shown {
                    #expect(v.ground <= v.foot.y + 0.5, "shadow above the feet: \(v)")
                }
            }
            // The hand lets go of everything, and they play on.
            if holding != nil { g.releasePlayer(at: hand) }
            if mainHeld { g.rejoin(at: CGPoint(x: 700, y: 86)) }
            play(&g, seconds: 6)
            let before = g.passes
            play(&g, seconds: 30) { g in check(g) }
            #expect(g.passes > before + 2, "seed \(seed): \(g.passes - before) passes once left alone")
        }
    }
}
