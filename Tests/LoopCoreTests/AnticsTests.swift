import CoreGraphics
import Foundation
import Testing
@testable import LoopCore

/// Turns of a character's own: when the simulation begins one, what the
/// skeleton is told meanwhile, and what ends it. Every character's own list
/// is run here; how each turn looks is the artwork's business.
@Suite struct AnticsTests {
    private let screen = CGRect(x: 0, y: 0, width: 1280, height: 800)
    private var yard: Playground { Playground(visible: screen, height: 100) }
    /// Nine body lengths of shelf with five of air above it.
    private let shelf = CGRect(x: 100, y: 240, width: 900, height: 60)

    private func player(_ actor: DesktopActor, _ stage: Stage = .adult, seed: UInt64, playful: Bool = true) throws
        -> PlaySimulation
    {
        let map = Landmarks(window: screen, boxes: [shelf], source: 1, number: 2, elements: [])
        let seat = try #require(yard.perch(on: shelf, in: map, x: 520))
        var s = PlaySimulation(
            in: Terrain(yard: yard, maps: [map]), from: seat.foot, on: seat, actor: actor, stage: stage, seed: seed)
        // The desktop turns both on together.
        s.isCurious = playful
        s.isPlayful = playful
        return s
    }

    /// Asks for a turn as soon as the character stands still enough for one.
    private func ask(_ s: inout PlaySimulation, for name: String) -> Bool {
        for _ in 0..<(120 * 30) {
            if s.perform(name) { return true }
            s.advance(by: PlaySimulation.step)
        }
        return false
    }

    /// Every character, and the player's own at each end of its life.
    private var cast: [(DesktopActor, Stage)] {
        DesktopActor.allCases.map { ($0, Stage.adult) } + [(.original, .baby), (.original, .child)]
    }

    @Test func everyListCanBeUsed() {
        for (actor, stage) in cast {
            let list = Repertoire.of(actor, stage: stage)
            #expect(Set(list.antics.map(\.name)).count == list.antics.count, "\(actor) \(stage): a name twice")
            #expect((0...1).contains(list.eagerness) && (0...1).contains(list.answers) && list.lull.lowerBound >= 1)
            for antic in list.antics {
                #expect(!antic.name.isEmpty && !antic.title.isEmpty, "\(actor): \(antic.name)")
                #expect(antic.seconds.lowerBound >= 0.8 && antic.seconds.upperBound <= 30, "\(actor): \(antic.name)")
                #expect(antic.weight > 0 && antic.room > 0, "\(actor): \(antic.name)")
                // The desktop panel ends 1.9 body lengths above the soles.
                #expect(antic.headroom > 0 && antic.headroom <= 1.9, "\(actor): \(antic.name)")
                #expect(antic.energy.lowerBound >= 0 && antic.energy.upperBound <= 1, "\(actor): \(antic.name)")
            }
        }
    }

    @Test func aBareSimulationDoesNoTurns() throws {
        for actor in DesktopActor.allCases {
            var s = try player(actor, seed: 3, playful: false)
            for _ in 0..<(120 * 40) {
                s.advance(by: PlaySimulation.step)
                #expect(s.antic == nil && s.motion.act == nil)
            }
            #expect(s.turns == 0)
        }
    }

    @Test func everyTurnCanBeAskedForAndEndsByItself() throws {
        for (actor, stage) in cast {
            for antic in Repertoire.of(actor, stage: stage).antics where !antic.seated {
                var s = try player(actor, stage, seed: 11)
                let begun = ask(&s, for: antic.name)
                #expect(begun, "\(actor) \(antic.name) would not begin")
                var most: CGFloat = 0, length: CGFloat = 0, turned: CGFloat = 0
                for _ in 0..<Int((antic.seconds.upperBound + 1.5) * 120) {
                    s.advance(by: PlaySimulation.step)
                    guard let act = s.motion.act else { continue }
                    #expect(act.name == antic.name && (0...1).contains(act.presence))
                    most = max(most, act.presence)
                    length = act.length
                    turned = max(turned, 1 - abs(s.motion.heading - .pi / 2) / (.pi / 2))
                }
                // It took the body over, for as long as the list says.
                #expect(most > 0.97, "\(actor) \(antic.name)")
                #expect(
                    Double(length) >= antic.seconds.lowerBound - 0.001 && Double(length) <= antic.seconds.upperBound + 0.001,
                    "\(actor) \(antic.name)")
                if antic.facesViewer { #expect(turned > 0.9, "\(actor) \(antic.name) did not turn to the viewer") }
                // And gave it back.
                #expect(s.antic == nil && s.motion.act == nil, "\(actor) \(antic.name) did not end")
            }
        }
    }

    @Test func leftToItselfItDoesTurnsOfItsOwn() throws {
        for (actor, stage) in cast {
            let list = Repertoire.of(actor, stage: stage)
            guard list.antics.contains(where: { $0.occasion == .idle && !$0.cheeky && $0.energy.contains(0.9) }) else {
                continue
            }
            var s = try player(actor, stage, seed: 7)
            var names = Set<String>()
            for _ in 0..<(120 * 90) {
                s.advance(by: PlaySimulation.step)
                guard let antic = s.antic else { continue }
                names.insert(antic.name)
                // Nobody touched it, and nobody allowed the rude ones.
                #expect(antic.occasion == .idle && !antic.cheeky, "\(actor) \(antic.name)")
                #expect(s.support != nil, "\(actor) \(antic.name) begun in the air")
            }
            #expect(s.turns > 0, "\(actor) \(stage) did nothing in a minute and a half")
            #expect(!names.isEmpty)
        }
    }

    @Test func aPokeIsAnsweredWithATurnForIt() throws {
        for (actor, stage) in cast {
            let list = Repertoire.of(actor, stage: stage)
            guard list.antics.contains(where: { $0.occasion == .poked && !$0.cheeky && $0.energy.contains(0.9) }) else {
                continue
            }
            var s = try player(actor, stage, seed: 5)
            var answered = 0
            for step in 0..<(120 * 80) {
                if step % (120 * 8) == 240 { s.acknowledge(1, touch: true) }
                s.advance(by: PlaySimulation.step)
                if let antic = s.antic, antic.occasion == .poked {
                    answered += 1
                    #expect(!antic.cheeky)
                }
            }
            #expect(answered > 0, "\(actor) \(stage) never answered ten pokes")
        }
    }

    @Test func rudeTurnsWaitForTheSwitchAndForAGrownUp() throws {
        for (actor, stage) in cast {
            let list = Repertoire.of(actor, stage: stage)
            guard list.antics.contains(where: \.cheeky) else { continue }
            // Once left alone and once touched every few seconds: a rude
            // turn may be either kind, and touching crowds out the idle ones.
            func rude(_ allowed: Bool) throws -> Int {
                var seen = 0
                for touched in [false, true] {
                    var s = try player(actor, stage, seed: 9)
                    s.isCheeky = allowed
                    for step in 0..<(120 * 400) {
                        if touched, step % (120 * 6) == 120 { s.acknowledge(1, touch: true) }
                        s.advance(by: PlaySimulation.step)
                        if s.antic?.cheeky == true { seen += 1 }
                    }
                }
                return seen
            }
            #expect(try rude(false) == 0, "\(actor) \(stage) was rude without leave")
            let grown = actor != .original || stage.isAdult
            if grown {
                #expect(try rude(true) > 0, "\(actor) \(stage) is never rude even when allowed")
            } else {
                #expect(try rude(true) == 0, "a child was rude")
            }
        }
    }

    @Test func aJumpEndsATurnAtOnce() throws {
        for (actor, stage) in cast {
            guard let antic = Repertoire.of(actor, stage: stage).antics.first(where: { !$0.seated }) else { continue }
            var s = try player(actor, stage, seed: 13)
            let begun = ask(&s, for: antic.name)
            #expect(begun)
            for _ in 0..<Int(antic.seconds.lowerBound * 0.45 * 120) { s.advance(by: PlaySimulation.step) }
            #expect(s.motion.act?.name == antic.name)
            let leapt = s.jump()
            guard leapt else { continue }
            var gone: Int?
            for step in 0..<120 {
                s.advance(by: PlaySimulation.step)
                if s.motion.act == nil, gone == nil { gone = step }
            }
            // The body has itself back within half a second, without a cut:
            // the hold on it falls away over several frames.
            #expect(s.antic == nil, "\(actor) \(antic.name)")
            #expect(gone.map { $0 > 3 && $0 < 60 } == true, "\(actor) \(antic.name): \(String(describing: gone))")
        }
    }

    @Test func theSameSeedDoesTheSameThing() throws {
        for actor in [DesktopActor.tuxedo, .knight, .owl] {
            var a = try player(actor, seed: 21), b = try player(actor, seed: 21)
            for step in 0..<(120 * 60) {
                if step % (120 * 9) == 300 {
                    a.acknowledge(1, touch: true)
                    b.acknowledge(1, touch: true)
                }
                a.advance(by: PlaySimulation.step)
                b.advance(by: PlaySimulation.step)
            }
            #expect(a.motion == b.motion && a.foot == b.foot && a.turns == b.turns)
        }
    }

    @Test func pokeAndIdleVarietyKeepSeparateMemories() {
        let field = Playfield(Terrain(yard: yard, maps: [])), base = field.ground
        let point = base.point(640), body = Ability(.tuxedo, stage: .adult)
        var compared = 0
        for seed in UInt64(1)...128 {
            func prepared(_ names: [String]) -> Interest {
                var mind = Interest(.tuxedo, stage: .adult, seed: seed)
                mind.enabled = true
                mind.playful = true
                for (i, name) in names.enumerated() {
                    let length = mind.begin(name, from: point, on: base, facing: 1, time: Double(i) * 10)
                    #expect(length != nil && mind.turn?.antic.name == name)
                }
                var motor = MotorControl(right: true)
                _ = mind.drive(&motor, foot: point, height: 100, support: base, busy: false, time: 100)
                return mind
            }
            // Same history within each occasion and the same random draws,
            // even though the last overall performance is a different kind.
            var a = prepared(["groom", "startle"]), b = prepared(["startle", "groom"])
            _ = a.decide(from: point, on: base, facing: 1, height: 100, energy: 0.8, in: field, time: 200, body: body)
            _ = b.decide(from: point, on: base, facing: 1, height: 100, energy: 0.8, in: field, time: 200, body: body)
            #expect(a.turn?.antic.name == b.turn?.antic.name, "Idle history changed after a poke, seed \(seed)")
            if a.turn != nil { compared += 1 }

            // The same independence also applies when choosing a poke reply.
            var c = prepared(["groom", "startle"]), d = prepared(["startle", "groom"])
            c.poke(at: 200)
            d.poke(at: 200)
            _ = c.react(from: point, on: base, facing: 1, height: 100, energy: 0.8, in: field, time: 200, body: body)
            _ = d.react(from: point, on: base, facing: 1, height: 100, energy: 0.8, in: field, time: 200, body: body)
            #expect(c.turn?.antic.name == d.turn?.antic.name, "Poke history changed after an idle turn, seed \(seed)")
        }
        #expect(compared > 60)
    }

    @Test func anUnseenQuietTurnGetsAChanceOnlyWhenEligible() {
        let field = Playfield(Terrain(yard: yard, maps: [])), base = field.ground
        let point = base.point(640), body = Ability(.firefighter, stage: .adult)
        var unseen = 0, familiar = 0
        for seed in UInt64(1)...128 {
            func prepared(quietSeen: Bool) -> Interest {
                var mind = Interest(.firefighter, stage: .adult, seed: seed)
                mind.enabled = true
                mind.playful = true
                // The quiet action is outside the three recent performances.
                // Both histories consume exactly the same number of draws.
                for (i, name) in [quietSeen ? "waterBreak" : "salute", "rescue", "hose", "flame"].enumerated() {
                    let length = mind.begin(name, from: point, on: base, facing: 1, time: Double(i) * 10)
                    #expect(length != nil && mind.turn?.antic.name == name)
                }
                var motor = MotorControl(right: true)
                _ = mind.drive(&motor, foot: point, height: 100, support: base, busy: false, time: 100)
                return mind
            }
            var a = prepared(quietSeen: false), b = prepared(quietSeen: true)
            var energetic = a
            _ = a.decide(from: point, on: base, facing: 1, height: 100, energy: 0.4, in: field, time: 200, body: body)
            _ = b.decide(from: point, on: base, facing: 1, height: 100, energy: 0.4, in: field, time: 200, body: body)
            if a.turn?.antic.name == "waterBreak" { unseen += 1 }
            if b.turn?.antic.name == "waterBreak" { familiar += 1 }
            _ = energetic.decide(from: point, on: base, facing: 1, height: 100, energy: 0.9, in: field, time: 200, body: body)
            #expect(energetic.turn?.antic.name != "waterBreak", "Novelty bypassed the energy gate")
        }
        #expect(unseen >= familiar + 8)
        #expect(familiar > 20) // Seen actions remain possible, rather than a forced cycle.
    }
}
