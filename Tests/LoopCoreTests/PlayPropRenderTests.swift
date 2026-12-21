import CoreGraphics
import Foundation
import Testing
@testable import LoopArt
import LoopCore

@Suite(.serialized) struct PlayPropRenderTests {
    @Test func heelStrikeAndToeOffUseTheActualOutsole() throws {
        for actor in DesktopActor.allCases where (actor.wearsGear || actor == .original) && actor.hasItsFiles {
            let stage: Stage = actor == .original ? .toddler : .adult
            let body = try #require(Kinetic.shared.load(actor, stage: stage, look: .first, kit: SportsKit()))
            for speed: CGFloat in [0.65, 2.8] {
                var m = LiveMotion()
                m.pace = 1
                m.speed = speed
                var worst: CGFloat = 0
                for step in 0..<48 {
                    m.stride = CGFloat(step) / 48
                    m.seconds = m.stride / speed
                    let f = try #require(body.draw(m, pixels: 160))
                    worst = max(worst, f.visibleOverhang)
                }
                #expect(worst <= 0.013, "\(actor) sank by \(worst) body lengths at speed \(speed)")
            }
        }
    }

    @Test func aVisibleModelKeepsItsKitWhenTheStoreCyclesThroughOtherCharacters() throws {
        let studio = Kinetic.shared
        var kit = SportsKit()
        kit.teamID = "nfl-buf"
        let football = try #require(studio.load(.football, stage: .adult, look: .first, kit: kit))
        var m = LiveMotion()
        m.heading = .pi / 2
        let original = try #require(football.draw(m, pixels: 144))
        for actor in [DesktopActor.silk, .jet, .soccer, .fox, .tuxedo] {
            let next = try #require(studio.load(actor, stage: .adult, look: .first, kit: kit, reusing: football))
            let changed = try #require(next.draw(m, pixels: 144))
            #expect(changed.alpha != original.alpha)
        }
        kit.roots = ["한국", "브라질"]
        let same = try #require(studio.load(.football, stage: .adult, look: .first, kit: kit, reusing: football))
        let still = try #require(same.draw(m, pixels: 144))
        #expect(still.rect == original.rect && still.alpha == original.alpha)
        kit.away.toggle()
        let away = try #require(studio.load(.football, stage: .adult, look: .first, kit: kit, reusing: same))
        let newShirt = try #require(away.draw(m, pixels: 144))
        let colors = try #require(original.image.dataProvider?.data)
        let newColors = try #require(newShirt.image.dataProvider?.data)
        #expect(!CFEqual(colors, newColors))
    }

    /// Probe the actual mask while joints rotate and props come into view.
    /// Static frame bounds alone once missed a rattle rolling through the
    /// shelf, a resting fox's tail and the tabby's paws during recovery.
    @Test func groundedTurnsKeepTheirPropsAndPawsAboveTheShelf() throws {
        let yard = Playground(visible: CGRect(x: 0, y: 0, width: 1200, height: 720), height: 100)
        let terrain = Terrain(yard: yard, maps: [])
        let actions: [(DesktopActor, String)] = [
            (.original, "rattle"), (.tabby, "chase"), (.fox, "nestle"), (.fox, "sneeze"),
            (.raccoon, "treasurePolish"), (.corgi, "slipperGuard"), (.panda, "bamboo"),
            (.original, "blockHug"), (.knight, "kneel"), (.knight, "fence"), (.firefighter, "hose"),
            (.mallard, "nap"), (.rabbit, "flop"), (.siamese, "feather"), (.fox, "scratch"),
            (.corgi, "tug"), (.tabby, "feast"), (.astronaut, "flag"), (.astronaut, "stumble"),
            (.tuxedo, "box"), (.astronaut, "sample"), (.robot, "service"), (.original, "toyCar"),
            (.parrot, "nut"), (.puffin, "sandEels"), (.raccoon, "rinse"), (.firefighter, "rescue"),
        ]
        for (actor, name) in actions {
            let age: Stage = actor == .original ? (name == "rattle" ? .baby : .toddler) : .adult
            let model = try #require(Kinetic.shared.load(actor, stage: age, look: .first, kit: SportsKit()))
            for right in [true, false] {
                var s = PlaySimulation(
                    in: terrain, from: yard.ground(at: 600), actor: actor,
                    stage: age, right: right, seed: 17)
                s.isCheeky = true
                s.advance(by: 0.05)
                let started = s.perform(name)
                try #require(started)
                var samples = 0, worst: CGFloat = 0
                for _ in 0..<160 {
                    s.advance(by: 1 / 12.0)
                    guard s.motion.act != nil else { break }
                    let figure = try #require(model.draw(s.sample.motion, pixels: 132))
                    worst = max(worst, figure.visibleOverhang)
                    samples += 1
                }
                #expect(samples > 24, "\(actor) \(name) ended early")
                #expect(worst <= 0.023, "\(actor) \(name) right=\(right) crossed the floor by \(worst) body lengths")
            }
        }
    }
}
