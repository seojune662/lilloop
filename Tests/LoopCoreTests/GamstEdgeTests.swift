import CoreGraphics
import Foundation
import Testing
@testable import LoopArt
@testable import LoopCore

/// 감스트 at the edges of things, in free play as the app runs it
/// (GamstStage). Put on a high window he rides off it by himself and,
/// landing hard, sometimes goes over the handlebar ("crash") with his
/// "아유" on its moment. No turn of his is ever drawn past the end of what
/// he stands on or off the side of the screen: not one that comes of
/// itself, nor after a landing, nor one asked for from the 개인기 menu at
/// the very edge, which he rides back from first, or not at all where there
/// is no room for it.
@MainActor
@Suite struct GamstEdgeTests {
    static let screen = CGRect(x: 0, y: 0, width: 1280, height: 800)
    static let yard = Playground(visible: screen, height: 100)

    static func scene(_ windows: [CGRect]) -> Terrain {
        Terrain(yard: yard, maps: windows.map { Landmarks(window: $0, boxes: [], elements: []) })
    }

    /// How far a turn on screen is drawn past the end of what he stands on
    /// or the side of the screen (points): its reach ahead of his feet, the
    /// way he faced as it began, and behind them.
    static func overhang(_ shot: GamstStage.Shot, facingRight: Bool) -> CGFloat {
        guard let act = shot.act, let reach = GamstCues.reach[act.name], let base = shot.support else { return 0 }
        let h = yard.height
        let ahead: CGFloat = facingRight ? 1 : -1
        let front = shot.foot.x + ahead * reach.ahead * h, back = shot.foot.x - ahead * reach.behind * h
        let low = min(front, back), high = max(front, back)
        return max(0, base.low - low, high - base.high, screen.minX - low, high - screen.maxX)
    }

    /// The worst overhang of every scripted turn on the stage so far, and
    /// how many there were.
    static func worst(_ stage: GamstStage) -> (CGFloat, Int, String) {
        var facing = [CGFloat: Bool](), worst: CGFloat = 0, seen = Set<CGFloat>(), at = ""
        for shot in stage.shots {
            guard let act = shot.act, GamstCues.scripted.contains(act.name) else { continue }
            let right = facing[act.seed] ?? shot.facesRight
            facing[act.seed] = right
            seen.insert(act.seed)
            let over = overhang(shot, facingRight: right)
            if over > worst {
                worst = over
                at = String(format: "%@ at %.0f on %.0f…%.0f", act.name, shot.foot.x, shot.support?.low ?? 0, shot.support?.high ?? 0)
            }
        }
        return (worst, seen.count, at)
    }

    /// Put on top of a window six body heights up, with nothing asked and
    /// nothing touched, he rides off it by himself within a few seconds and
    /// lands hard on the floor. About half the time, with room ahead, he
    /// goes over the handlebar there and then; "아유" comes as he lands on
    /// his face and "아유 씨발" as he gets up (rude turns allowed), each once,
    /// on its moment.
    @Test func heRidesOffAHighWindowByHimselfAndSometimesGoesOverTheBars() throws {
        let window = CGRect(x: 380, y: 80, width: 520, height: 520)
        let terrain = Self.scene([window])
        var crashes = 0
        for seed in UInt64(1)...30 {
            let stage = GamstStage(terrain, from: CGPoint(x: 640, y: window.maxY), seed: seed, start: 0)
            stage.rude = true
            var left: Double?, landing: (at: Double, speed: CGFloat)?, fall: CGFloat = 0
            for _ in 0..<(60 * 12) {
                let before = stage.sim.support
                stage.frame()
                if stage.sim.support == nil { fall = abs(stage.sim.velocity.y) }
                if before?.kind == .window, stage.sim.support == nil, left == nil { left = stage.clock.now }
                if left != nil, landing == nil, before == nil, let now = stage.sim.support, now.isFloor {
                    landing = (stage.clock.now, fall / Self.yard.height)
                }
            }
            #expect(left != nil, "seed \(seed): stayed on the window")
            let landed = try #require(landing, "seed \(seed): never landed")
            #expect(landed.speed > GamstCues.crashImpact, "seed \(seed): landed at \(landed.speed)")
            // Over the handlebar as he lands, or not at all from this landing.
            let crash = stage.shots.first { $0.act?.name == "crash" && $0.at >= landed.at - 0.001 }
            guard let first = crash, let act = first.act, first.at - landed.at < 0.1 else { continue }
            crashes += 1
            stage.run(10)
            let decks = stage.decks(during: act)
            #expect(decks.map(\.name) == [GamstLines.fall.groan, GamstLines.fall.swear], "seed \(seed): \(decks.map(\.name))")
            for (deck, cue) in zip(decks, [GamstCues.crashGroan, GamstCues.crashSwear]) {
                let due = try #require(stage.when(act, reached: cue))
                #expect(abs((deck.origin ?? 0) - due - GamstTalk.lag) < 0.02, "seed \(seed) \(deck.name)")
            }
            let (over, _, at) = Self.worst(stage)
            #expect(over < 0.5, "seed \(seed): \(over) pt over, \(at)")
        }
        #expect(crashes >= 6 && crashes <= 24, "\(crashes) of 30 went over the bars")
        print("gamst edge: \(crashes) of 30 landings went over the bars")
    }

    /// Hard enough for a crash is a drop of about one and a half of him at
    /// the play's own gravity: an ordinary hop down is not, and the drops of
    /// a real desktop (0.5 to 2.1 of him on 2026-12-21) can be.
    @Test func aDropOfOneAndAHalfOfHimIsHardEnough() {
        let g = DesktopActor.gamst.limits().gravity
        func landing(_ drop: CGFloat) -> CGFloat { (2 * g * drop).squareRoot() }
        #expect(landing(1.5) > GamstCues.crashImpact, "1.5 of him lands at \(landing(1.5))")
        #expect(landing(1.2) < GamstCues.crashImpact, "1.2 of him lands at \(landing(1.2))")
    }

    /// Off a window twice his height, as high as the ones he rode off on a
    /// real desktop, he rides off by himself, lands hard enough, and goes
    /// over the bars about half the time.
    @Test func offAWindowTwiceHisHeightHeSometimesGoesOverTheBars() throws {
        let window = CGRect(x: 380, y: 26, width: 520, height: 180)
        let terrain = Self.scene([window])
        var crashes = 0, landings = 0
        for seed in UInt64(1)...30 {
            let stage = GamstStage(terrain, from: CGPoint(x: 640, y: window.maxY), seed: seed, start: 0)
            var left: Double?, landing: (at: Double, speed: CGFloat)?, fall: CGFloat = 0
            for _ in 0..<(60 * 14) {
                let before = stage.sim.support
                stage.frame()
                if stage.sim.support == nil { fall = abs(stage.sim.velocity.y) }
                if before?.kind == .window, stage.sim.support == nil, left == nil { left = stage.clock.now }
                if left != nil, landing == nil, before == nil, let now = stage.sim.support, now.isFloor {
                    landing = (stage.clock.now, fall / Self.yard.height)
                }
            }
            guard let landed = landing else { continue }
            landings += 1
            #expect(landed.speed > GamstCues.crashImpact, "seed \(seed): landed at \(landed.speed)")
            if stage.shots.contains(where: { $0.act?.name == "crash" && $0.at >= landed.at - 0.001 && $0.at - landed.at < 0.1 }) {
                crashes += 1
            }
            let (over, _, at) = Self.worst(stage)
            #expect(over < 0.5, "seed \(seed): \(over) pt over, \(at)")
        }
        #expect(landings >= 24, "only \(landings) of 30 rode off and landed on the floor")
        #expect(crashes >= 5 && crashes <= landings - 5, "\(crashes) of \(landings) landings went over the bars")
        print("gamst edge: off a window twice his height, \(crashes) of \(landings) landings went over the bars")
    }

    /// A crash he was asked for counts as much as one after a landing. Up
    /// on a high window he goes over the bars when asked, gets back on and
    /// rides off the window; he lands hard on the floor, but is not thrown
    /// over the bars again a moment after the last time.
    @Test func afterACrashTheNextHardLandingDoesNotThrowHimAgain() throws {
        let window = CGRect(x: 380, y: 80, width: 520, height: 520)
        let terrain = Self.scene([window])
        var hard = 0, thrown = 0
        for seed in UInt64(1)...16 {
            let stage = GamstStage(terrain, from: CGPoint(x: 640, y: window.maxY), seed: seed, start: 0)
            stage.run(0.3)
            let act = try #require(stage.ask("crash", within: 6), "seed \(seed): no crash when asked")
            #expect(stage.sim.support?.kind == .window, "seed \(seed): not on the window")
            // Through the crash, and on until he has ridden off the window
            // and landed on the floor (often within a second of getting up).
            var left: Double?, landing: (at: Double, speed: CGFloat)?, fall: CGFloat = 0
            for _ in 0..<(60 * 24) {
                let before = stage.sim.support
                stage.frame()
                if stage.sim.support == nil { fall = abs(stage.sim.velocity.y) }
                if before?.kind == .window, stage.sim.support == nil, left == nil { left = stage.clock.now }
                if left != nil, landing == nil, before == nil, let now = stage.sim.support, now.isFloor {
                    landing = (stage.clock.now, fall / Self.yard.height)
                }
            }
            guard let landed = landing, landed.speed > GamstCues.crashImpact else { continue }
            hard += 1
            let again = stage.shots.contains { $0.act?.name == "crash" && $0.act?.seed != act.seed && $0.at >= landed.at - 0.001 }
            #expect(!again, "seed \(seed): over the bars again on landing at \(landed.at)")
            if again { thrown += 1 }
        }
        #expect(hard >= 10, "only \(hard) of 16 rode off and landed hard after the crash")
        print("gamst edge: \(hard) hard landings soon after a crash, \(thrown) over the bars again")
    }

    /// Windows at both sides of the screen: dropping off them he often
    /// lands near the side, facing it. There, with no room ahead, he never
    /// goes over the bars, and nothing of his is ever drawn off the screen
    /// or past the end of what he stands on.
    @Test func atTheSidesOfTheScreenNothingGoesOffIt() {
        let terrain = Self.scene([CGRect(x: 4, y: 60, width: 300, height: 460), CGRect(x: 976, y: 60, width: 300, height: 460)])
        let h = Self.yard.height
        var nearSide = 0, crashes = 0, turns = 0
        for seed in UInt64(1)...60 {
            let start = seed % 2 == 0 ? CGPoint(x: 150, y: 520) : CGPoint(x: 1130, y: 520)
            let stage = GamstStage(terrain, from: start, seed: seed, start: 0)
            var was = stage.sim.support
            var tight = [Double]()
            for _ in 0..<(60 * 30) {
                stage.frame()
                if was == nil, let now = stage.sim.support, now.isFloor {
                    let right = stage.sim.motion.facesRight
                    let ahead = right ? now.high - stage.sim.foot.x : stage.sim.foot.x - now.low
                    let behind = right ? stage.sim.foot.x - now.low : now.high - stage.sim.foot.x
                    let reach = GamstCues.reach["crash"]!
                    if ahead < reach.ahead * h || behind < reach.behind * h { tight.append(stage.clock.now) }
                }
                was = stage.sim.support
            }
            // Landed with no room for it: never over the bars there.
            for at in tight {
                nearSide += 1
                let over = stage.shots.contains { $0.act?.name == "crash" && $0.at >= at - 0.001 && $0.at < at + 0.2 }
                #expect(!over, "seed \(seed): over the bars at the side of the screen")
            }
            crashes += Set(stage.shots.compactMap { $0.act?.name == "crash" ? $0.act?.seed : nil }).count
            let (over, count, at) = Self.worst(stage)
            turns += count
            #expect(over < 0.5, "seed \(seed): \(over) pt over, \(at)")
        }
        #expect(nearSide >= 4, "only \(nearSide) landings near a side")
        #expect(crashes >= 3, "only \(crashes) crashes")
        print("gamst edge: \(nearSide) landings with no room ahead or behind, none over the bars there;",
              "\(crashes) crashes elsewhere; \(turns) scripted turns, none over an edge")
    }

    /// Asked for at either end of the floor (the sides of the screen), each
    /// of his turns off the scooter is done where it fits: he rides back
    /// from the edge first, then does it facing the way he rode, and it
    /// never goes past the end of the floor or off the screen.
    @Test func askedAtTheEdgeHeRidesBackToWhereItFits() throws {
        let terrain = Self.scene([])
        for name in ["crash", "shotgun", "peach", "dismount"] {
            for (k, x) in [CGFloat(1270), 10].enumerated() {
                let stage = GamstStage(terrain, from: CGPoint(x: x, y: 6), seed: UInt64(60 + k), start: 0)
                stage.run(0.5)
                let floor = try #require(stage.sim.support)
                let act = try #require(stage.ask(name, within: 14), "\(name) at \(x): never began")
                let began = try #require(stage.shots.first { $0.act?.seed == act.seed })
                let reach = try #require(GamstCues.reach[name])
                let h = Self.yard.height
                // Clear of the end it was asked at by all it needs.
                let room = began.facesRight ? floor.high - began.foot.x : began.foot.x - floor.low
                #expect(room >= reach.ahead * h - 0.5, "\(name) at \(x): \(room / h) ahead")
                stage.finish(act)
                let (over, count, at) = Self.worst(stage)
                #expect(count >= 1 && over < 0.5, "\(name) at \(x): \(over) pt over, \(at)")
            }
        }
    }

    /// On a window top too short for going over the handlebar, asking for
    /// it does nothing; stretching off the scooter, which needs less room,
    /// he does there.
    @Test func notWhereThereIsNoRoomForIt() throws {
        // Its top is 1.02 body lengths long; a crash needs 1.46 of it.
        let small = CGRect(x: 500, y: 6, width: 150, height: 150)
        let terrain = Self.scene([small])
        let stage = GamstStage(terrain, from: CGPoint(x: small.midX, y: small.maxY), seed: 70, start: 0)
        stage.run(0.3)
        let top = try #require(stage.sim.support)
        #expect(top.kind == .window)
        let asked = stage.ask("crash", within: 3)
        #expect(asked == nil || stage.shots.last?.support?.id != top.id, "a crash on a top \(top.high - top.low) pt long")
        #expect(!stage.shots.contains { $0.act?.name == "crash" && $0.support?.id == top.id })
        // Back on it, stretching (0.73 body lengths of it) is done there.
        let again = GamstStage(terrain, from: CGPoint(x: small.midX, y: small.maxY), seed: 71, start: 0)
        again.run(0.3)
        let stretch = try #require(again.ask("dismount", within: 3))
        let shot = try #require(again.shots.first { $0.act?.seed == stretch.seed })
        #expect(shot.support?.id == top.id)
        again.finish(stretch)
        #expect(Self.worst(again).0 < 0.5)
    }

    /// Minutes of free play on the free play test's window and on a high
    /// one, with nothing asked: every turn of his that comes of itself fits
    /// on what he stands on.
    @Test func turnsOfHisOwnAlwaysFit() {
        let high = Self.scene([CGRect(x: 380, y: 80, width: 520, height: 520), CGRect(x: 60, y: 200, width: 260, height: 90)])
        var turns = 0
        for (k, terrain) in [GamstStage.scene, high].enumerated() {
            for seed in UInt64(1)...3 {
                let start = k == 0 ? Self.yard.home(left: seed % 2 == 0) : CGPoint(x: 640, y: 600)
                let stage = GamstStage(terrain, from: start, seed: seed + 80, start: 0)
                stage.run(240)
                let (over, count, at) = Self.worst(stage)
                turns += count
                #expect(over < 0.5, "scene \(k) seed \(seed): \(over) pt over, \(at)")
            }
        }
        #expect(turns >= 20, "only \(turns) turns of his own")
        print("gamst edge: \(turns) scripted turns of his own in 24 minutes, none over an edge")
    }
}
