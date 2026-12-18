import CoreGraphics
import Foundation
import Testing
@testable import LoopCore

/// 사용자 결정(2026-12-18): 캐릭터는 마우스 포인터(없으면 글자 커서) 쪽으로
/// 다가간다. 순간이동하지 않고 발판을 이어서 가며, 벽은 타지 않는다. 갈 길이
/// 없으면 설 수 있는 곳 가운데 가장 가까운 데서 멈춘다.
@Suite struct PursuitTests {
    private let screen = CGRect(x: 0, y: 0, width: 1280, height: 800)
    private var yard: Playground { Playground(visible: screen, height: 100) }
    private var empty: Terrain { Terrain(yard: yard, maps: []) }
    /// Three cards, each a short jump above the one before.
    private var stairs: Terrain {
        Terrain(yard: yard, maps: [Landmarks(window: screen, boxes: [
            CGRect(x: 300, y: 6, width: 170, height: 84), CGRect(x: 500, y: 6, width: 170, height: 168),
            CGRect(x: 700, y: 6, width: 220, height: 252),
        ])])
    }
    private func run(_ s: inout PlaySimulation, seconds: Double, each: ((PlaySimulation) -> Void)? = nil) {
        for _ in 0..<Int(seconds * 120) {
            s.advance(by: 1.0 / 120)
            each?(s)
        }
    }

    @Test func aPointerOnTheGroundIsReachedByRunningThere() {
        for actor in [DesktopActor.tabby, .football, .original, .panda, .parrot] {
            var s = PlaySimulation(in: empty, from: yard.home(left: true), actor: actor, seed: 3)
            let start = s.foot
            s.lure = CGPoint(x: 900, y: start.y + 40)
            var worst: CGFloat = 0, last = s.foot, highest = s.foot.y
            run(&s, seconds: 9) {
                worst = max(worst, last.distance(to: $0.foot)); last = $0.foot
                highest = max(highest, $0.foot.y)
            }
            // Every step is a step: nothing skips ahead to the goal.
            #expect(worst < 9, "\(actor) moved \(worst) in one step")
            // Beside the pointer, not over it, and on the ground it ran along.
            let gap = abs(s.foot.x - 900)
            #expect(gap > 30 && gap < 70 && s.support?.isFloor == true, "\(actor) stopped \(gap) away")
            #expect(s.catches == 0 && (actor == .parrot || highest < start.y + 20))
        }
    }

    @Test func aPointerAboveFootholdsIsReachedOverThem() {
        for actor in [DesktopActor.tabby, .football, .original, .corgi, .robot] {
            var s = PlaySimulation(in: stairs, from: yard.ground(at: 120), actor: actor, seed: 11)
            s.lure = CGPoint(x: 820, y: 258 + 150)
            var stood = Set<CGFloat>(), worst: CGFloat = 0, last = s.foot
            var arrival: CGPoint?
            run(&s, seconds: 12) {
                guard arrival == nil else { return }
                if let on = $0.support { stood.insert(on.y) }
                worst = max(worst, last.distance(to: $0.foot)); last = $0.foot
                if !$0.isPursuing { arrival = $0.foot }
            }
            // Up the three cards one after another, to right below the pointer.
            #expect(arrival?.y == 258 && abs((arrival?.x ?? 0) - 820) < 12, "\(actor) stopped at \(String(describing: arrival))")
            #expect(stood.count >= 3 && worst < 9, "\(actor) stood at \(stood.sorted())")
        }
    }

    @Test func withNothingToStandOnItWaitsBelowAndNeverScalesTheScreen() {
        for actor in [DesktopActor.tabby, .football, .ninja, .original] {
            var s = PlaySimulation(in: empty, from: yard.home(left: true), actor: actor, seed: 5)
            let floor = s.foot.y
            s.lure = CGPoint(x: 1240, y: 640)
            var highest = floor
            var arrival: CGPoint?
            run(&s, seconds: 20) {
                highest = max(highest, $0.foot.y)
                if arrival == nil, !$0.isPursuing { arrival = $0.foot }
            }
            // As near as the floor allows: right below, by the screen's edge.
            #expect(arrival.map { abs($0.x - s.world.ground.nearest(1240)) < 12 && $0.y == floor } == true, "\(actor) stopped at \(String(describing: arrival))")
            // Not up the edge of the display, with a pointer high above or after it rests.
            #expect(s.catches == 0 && highest < floor + 130, "\(actor) rose to \(highest)")
        }
    }

    @Test func theSideOfAWindowIsPassedInFrontOfAndNotClimbed() {
        let window = CGRect(x: 420, y: 6, width: 520, height: 560)
        let tall = Terrain(yard: yard, maps: [Landmarks(window: window)])
        for actor in [DesktopActor.tabby, .football, .ninja, .original] {
            var s = PlaySimulation(in: tall, from: yard.ground(at: 120), actor: actor, seed: 7)
            let floor = s.foot.y
            s.lure = CGPoint(x: 680, y: 620)
            var highest = floor, climbed = false
            run(&s, seconds: 10) { highest = max(highest, $0.foot.y); climbed = climbed || $0.isClimbing }
            #expect(!climbed && s.catches == 0 && highest < floor + 20, "\(actor) rose to \(highest)")
            #expect(s.support?.isFloor == true && abs(s.foot.x - 680) < 12, "\(actor) ended at \(s.foot)")
        }
        // Left alone, it still never goes up that side or the display's edge.
        for actor in [DesktopActor.tabby, .football, .ninja] {
            var s = PlaySimulation(in: tall, from: yard.ground(at: 120), actor: actor, seed: 7)
            var reach: CGFloat = 0
            run(&s, seconds: 40) { if $0.isClimbing, let goal = $0.target { reach = max(reach, goal.y - $0.foot.y) } }
            #expect(s.catches == 0 && reach == 0 && s.decisions > 4)
        }
    }

    @Test func aLipIsOnlyEverTakenWithinArmsReach() {
        // Two bodies up: too high to jump onto, low enough to catch and pull up.
        let ledge = Terrain(yard: yard, maps: [Landmarks(window: screen, boxes: [CGRect(x: 520, y: 6, width: 260, height: 200)])])
        var s = PlaySimulation(in: ledge, from: yard.ground(at: 200), actor: .football, seed: 2)
        s.lure = CGPoint(x: 660, y: 206 + 160)
        var arrival: CGPoint?
        run(&s, seconds: 9) { if arrival == nil, !$0.isPursuing { arrival = $0.foot } }
        #expect(s.catches >= 1 && arrival?.y == 206 && abs((arrival?.x ?? 0) - 660) < 12, "stopped at \(String(describing: arrival))")
        // With or without a pointer to go to, every catch begins with the
        // lip no higher than the hands reach. Nothing is scaled hand over hand.
        let demo = Landmarks(window: CGRect(x: 94, y: 6, width: 1080, height: 672), boxes: [
            CGRect(x: 110, y: 8, width: 142, height: 102), CGRect(x: 358, y: 15, width: 208, height: 170),
            CGRect(x: 935, y: 230, width: 219, height: 192), CGRect(x: 881, y: 20, width: 172, height: 113)],
            elements: [ScreenElement(.button, CGRect(x: 227, y: 226, width: 104, height: 42)),
                ScreenElement(.field, CGRect(x: 703, y: 143, width: 166, height: 76))])
        let scene = Terrain(yard: yard, maps: [demo])
        for actor in DesktopActor.allCases where !Ability(actor, stage: .adult).wings {
            let reach = Ability(actor, stage: .adult).reach * 100
            for lure in [nil, CGPoint(x: 1044, y: 480), CGPoint(x: 279, y: 250)] {
                var s = PlaySimulation(in: scene, from: yard.ground(at: 600), actor: actor, seed: 21)
                s.lure = lure
                var holding = false, longest: CGFloat = 0, highest: CGFloat = 0
                run(&s, seconds: 30) {
                    if $0.isClimbing, !holding, let goal = $0.target { longest = max(longest, goal.y - $0.foot.y) }
                    holding = $0.isClimbing
                    if $0.support != nil { highest = max(highest, $0.foot.y) }
                }
                #expect(longest <= reach + 7, "\(actor) caught a lip \(longest) above its feet")
                // The window's own top, 672 up its side, is never stood on.
                #expect(highest < 600, "\(actor) stood at \(highest)")
            }
        }
    }

    @Test func aPointerThatMovesAwayTurnsTheRunAround() {
        var s = PlaySimulation(in: empty, from: yard.ground(at: 640), actor: .football, seed: 9)
        s.lure = CGPoint(x: 1150, y: 60)
        run(&s, seconds: 1.2)
        #expect(s.velocity.x > 100 && s.foot.x > 660)
        s.lure = CGPoint(x: 150, y: 60)
        var worst: CGFloat = 0, last = s.foot, jolt: CGFloat = 0, speed = s.velocity.x
        run(&s, seconds: 7) {
            worst = max(worst, last.distance(to: $0.foot)); last = $0.foot
            jolt = max(jolt, abs($0.velocity.x - speed)); speed = $0.velocity.x
        }
        // It brakes and turns. Neither the position nor the speed jumps.
        #expect(worst < 9 && jolt < 20, "step \(worst), change of speed \(jolt)")
        #expect(abs(s.foot.x - 150) < 70 && s.support?.isFloor == true)
    }

    @Test func aRestingPointerDoesNotFreezeThePlay() {
        var s = PlaySimulation(in: stairs, from: yard.ground(at: 120), actor: .tabby, seed: 4)
        let lure = CGPoint(x: 560, y: 60)
        s.lure = lure
        run(&s, seconds: 6)
        let arrived = s.foot
        #expect(abs(arrived.x - lure.x) < 70 && !s.isPursuing)
        var farthest: CGFloat = 0, moved: CGFloat = 0
        run(&s, seconds: 40) {
            farthest = max(farthest, $0.foot.distance(to: lure)); moved = max(moved, $0.foot.distance(to: arrived))
        }
        // It plays again, and stays in the neighbourhood while it does.
        #expect(moved > 100 && farthest < 520, "moved \(moved), strayed \(farthest)")
        // The pointer leaves: over or around the cards, it follows.
        s.lure = CGPoint(x: 1100, y: 60)
        var nearest = CGFloat.infinity
        run(&s, seconds: 20) { nearest = min(nearest, abs($0.foot.x - 1100) + abs($0.foot.y - 6)) }
        #expect(nearest < 70, "came within \(nearest)")
    }

    @Test func withoutALureNothingChanges() {
        var plain = PlaySimulation(in: stairs, from: yard.ground(at: 120), actor: .tabby, seed: 4)
        var other = plain
        other.lure = CGPoint(x: 500, y: 300); other.lure = nil
        run(&plain, seconds: 8); run(&other, seconds: 8)
        #expect(plain.foot == other.foot && plain.intent == other.intent)
    }

    @Test func aCrowdedScreenIsPlannedQuickly() {
        var boxes = [CGRect]()
        for row in 0..<11 { for column in 0..<22 {
            boxes.append(CGRect(x: 40 + CGFloat(column) * 54, y: 30 + CGFloat(row) * 62 + CGFloat(column % 3) * 11, width: 47, height: 19))
        } }
        let dense = Terrain(yard: Playground(visible: screen, height: 60), maps: [Landmarks(window: screen, boxes: boxes)])
        var s = PlaySimulation(in: dense, from: CGPoint(x: 90, y: 6), actor: .tabby, seed: 1)
        s.lure = CGPoint(x: 1100, y: 640)
        var slowest = 0.0, highest: CGFloat = 0
        for _ in 0..<1800 {
            let began = Date()
            s.advance(by: 1.0 / 120)
            slowest = max(slowest, Date().timeIntervalSince(began))
            highest = max(highest, s.foot.y)
        }
        print("pursuit over", s.world.rails.count, "footholds: slowest step", slowest * 1000, "ms, highest", highest, "decisions", s.decisions)
        #expect(s.world.rails.count > 200 && highest > 500)
        // This guards against a search that grows out of hand, not against
        // a slow day: it is an unoptimized build, run beside every other
        // test. Alone it takes about 0.02 s here, and the optimized build
        // about 0.001 s, against the 0.0083 s of a frame at 120 Hz.
        #expect(slowest < 0.25)
    }
}
