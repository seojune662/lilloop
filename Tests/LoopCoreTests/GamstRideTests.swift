import CoreGraphics
import Foundation
import Testing
@testable import LoopCore

/// 감스트 on his scooter (DesktopActor.onWheels): he rolls about the same
/// windows as everyone, but seated with his hands on the grips. Nothing he
/// does needs a free hand, his wheels turn as far as he goes, and he brakes
/// before he turns round rather than run on backwards.
@Suite struct GamstRideTests {
    private let size = CGRect(x: 0, y: 0, width: 1280, height: 800)
    private var yard: Playground { Playground(visible: size, height: 100) }
    /// The free play test's window: boxes to get onto and over, and things
    /// to look at, touch and sit on.
    private var scene: Terrain {
        let demo = Landmarks(
            window: CGRect(x: 94, y: 6, width: 1080, height: 672),
            boxes: [
                CGRect(x: 110, y: 8, width: 142, height: 102), CGRect(x: 358, y: 15, width: 208, height: 170),
                CGRect(x: 935, y: 230, width: 219, height: 192), CGRect(x: 881, y: 20, width: 172, height: 113),
            ],
            elements: [
                ScreenElement(.button, CGRect(x: 227, y: 226, width: 104, height: 42)),
                ScreenElement(.text, CGRect(x: 394, y: 362, width: 244, height: 22)),
                ScreenElement(.icon, CGRect(x: 769, y: 512, width: 40, height: 44)),
                ScreenElement(.separator, CGRect(x: 455, y: 531, width: 136, height: 1)),
                ScreenElement(.field, CGRect(x: 703, y: 143, width: 166, height: 76)),
            ])
        return Terrain(yard: yard, maps: [demo])
    }

    @Test func heRollsAboutWithoutGrippingClimbingOrSitting() {
        for seed: UInt64 in [3, 41, 937] {
            var s = PlaySimulation(in: scene, from: yard.home(left: true), actor: .gamst, seed: seed)
            s.isCurious = true
            s.isPlayful = true
            let h = yard.height
            var ground: CGFloat = 0, rolled: CGFloat = 0, backwards = 0, rolling = 0, fastest: CGFloat = 0
            var last = s.foot, travel = s.motion.travel
            // Landing from a drop, the speed it had in the air runs out
            // over the next moments; cruising is measured apart from that.
            var landed = -10.0, landing: CGFloat = 0
            for _ in 0..<(120 * 150) {
                let flying = s.support == nil
                s.advance(by: PlaySimulation.step)
                #expect(s.intent != .climb && s.intent != .vault, "seed \(seed): \(s.intent)")
                #expect(!s.isClimbing && !s.isOnPole && s.looseBall == nil)
                #expect(s.motion.sit < 0.05, "seed \(seed): sat down")
                if flying && s.support != nil { landed = s.time; landing = max(landing, abs(s.velocity.x) / h) }
                if s.support != nil {
                    ground += abs(s.foot.x - last.x) / h
                    rolled += abs(s.motion.travel - travel)
                    if s.time - landed > 0.5 { fastest = max(fastest, abs(s.velocity.x) / h) }
                    if abs(s.velocity.x) > 0.2 * h {
                        rolling += 1
                        // Rolling the way his back is turned.
                        if s.velocity.x * cos(s.motion.heading) < -0.2 * h { backwards += 1 }
                    }
                }
                last = s.foot
                travel = s.motion.travel
            }
            #expect(ground > 8, "seed \(seed): only \(ground) body lengths in two and a half minutes")
            // The wheels go round as far as the ground goes by.
            #expect(abs(rolled - ground) < 0.1 * ground + 0.2, "seed \(seed): rolled \(rolled) for \(ground)")
            #expect(fastest < 2.3, "seed \(seed): cruising at \(fastest) body lengths a second")
            // A drop off an edge lands no faster than the launch allows.
            #expect(landing < 1.32 * 2.2 + 0.05, "seed \(seed): landed at \(landing)")
            print("gamst seed \(seed): \(ground) body lengths, rolled \(rolled), cruising \(fastest), landing \(landing), backwards \(backwards)/\(rolling)")
            #expect(CGFloat(backwards) < 0.03 * CGFloat(max(1, rolling)), "seed \(seed): \(backwards) of \(rolling)")
        }
    }

    @Test func nothingThatNeedsAFreeHand() {
        var s = PlaySimulation(in: scene, from: yard.home(left: true), actor: .gamst, seed: 5)
        s.isCurious = true
        s.isPlayful = true
        #expect(DesktopActor.gamst.onWheels && !DesktopActor.gamst.canRide(stage: .adult))
        #expect(!s.canAim)
        let toss = s.play(.toss), bank = s.play(.bank), pole = s.play(.pole)
        let swing = s.play(.swing), boost = s.play(.boost)
        #expect(!toss && !bank && !pole && !swing && !boost)
        let asked = s.play(.turn("ask"))
        #expect(asked)
        // Every other character keeps what it had.
        for actor in DesktopActor.allCases where !actor.onWheels {
            var other = PlaySimulation(in: scene, from: yard.home(left: true), actor: actor, seed: 5)
            let aims = other.canAim, throwsOne = other.play(.toss)
            #expect(aims && throwsOne, "\(actor)")
        }
    }

    @Test func aDoubleClickIsALittleHop() {
        var s = PlaySimulation(in: scene, from: yard.home(left: true), actor: .gamst, seed: 5)
        for _ in 0..<60 { s.advance(by: PlaySimulation.step) }
        let floor = s.foot.y
        let hopped = s.jump()
        #expect(hopped)
        var highest = floor
        for _ in 0..<240 {
            s.advance(by: PlaySimulation.step)
            highest = max(highest, s.foot.y)
        }
        let hop = (highest - floor) / yard.height
        #expect(hop > 0.2 && hop < 0.45, "a hop of \(hop) body lengths")
    }

    /// Dropped from high enough, he sometimes goes over the handlebar
    /// ("crash"); from a little hop, never.
    @Test func aHardLandingSometimesThrowsHimOverTheBars() {
        var crashed = 0
        let seeds = Array(UInt64(1)...UInt64(24))
        for seed in seeds {
            var s = PlaySimulation(in: scene, from: CGPoint(x: 640, y: 420), actor: .gamst, seed: seed)
            s.isCurious = true
            s.isPlayful = true
            var down: Double?
            for _ in 0..<(120 * 3) {
                s.advance(by: PlaySimulation.step)
                if s.support != nil, down == nil { down = s.time }
                if let down, s.time > down + 0.2 { break }
            }
            #expect(down != nil, "seed \(seed): never landed")
            if s.antic?.name == "crash" {
                crashed += 1
                // Stopped where it happened, the whole turn to do.
                #expect(abs(s.velocity.x) < 0.01)
            }
        }
        #expect(crashed >= 5 && crashed <= 19, "\(crashed) of \(seeds.count)")
        // Not with turns off, as the desktop has them when play is.
        var bare = PlaySimulation(in: scene, from: CGPoint(x: 640, y: 420), actor: .gamst, seed: 2)
        for _ in 0..<(120 * 3) {
            bare.advance(by: PlaySimulation.step)
            #expect(bare.antic == nil && bare.motion.act == nil)
        }
        // A hop lands too softly for it.
        for seed in seeds.prefix(8) {
            var s = PlaySimulation(in: scene, from: yard.home(left: true), actor: .gamst, seed: seed)
            s.isCurious = true
            s.isPlayful = true
            for _ in 0..<60 { s.advance(by: PlaySimulation.step) }
            _ = s.jump()
            for _ in 0..<240 {
                s.advance(by: PlaySimulation.step)
                #expect(s.antic?.name != "crash", "seed \(seed)")
            }
        }
    }
}
