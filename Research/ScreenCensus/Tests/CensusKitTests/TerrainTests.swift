import CoreGraphics
import Testing

@testable import CensusKit

/// A window with one long floor drawn across it, and whatever the test
/// stands on that floor.
private func room(_ things: [Item], lines: [TextLine] = []) -> Census {
    let floor = Item(.rule, frame: CGRect(x: 100, y: 300, width: 600, height: 1), flags: .visual)
    return Census(window: CGRect(x: 0, y: 0, width: 800, height: 500), items: [floor] + things, lines: lines)
}

private func acts(_ body: Body, _ census: Census, at rect: CGRect) -> Set<Act> {
    Set(Terrain.survey(census).offers(for: body, in: census).filter { near($0.place, rect) }.map(\.act))
}

@Suite struct LedgeTests {
    @Test func aButtonIsABenchAndAHairlineIsABeam() {
        let button = CGRect(x: 200, y: 100, width: 120, height: 30)
        let census = room([Item(.button, frame: button)])
        let terrain = Terrain.survey(census)
        let bench = terrain.ledges.first { $0.kind == .button }
        #expect(bench?.y == 100 && bench?.body == 30)
        // The ends are drawn in a little: corners are round.
        #expect(bench.map { $0.from > 200 && $0.to < 320 && $0.length > 100 } == true)
        let beam = terrain.ledges.first { $0.kind == .rule }
        #expect(beam?.y == 300 && beam?.body == 1)

        func seats(_ body: Body) -> [Act: Int] {
            var counts = [Act: Int]()
            for offer in terrain.offers(for: body, in: census) where offer.place.height == 0 {
                counts[offer.act, default: 0] += 1
            }
            return counts
        }
        // Someone grown sits on the button and walks the line like a beam.
        #expect(seats(.athlete) == [.sit: 1, .balance: 1])
        // A baby sits on the button and can do nothing with a hairline.
        #expect(seats(.baby) == [.sit: 1])
        // A bird perches on either.
        #expect(seats(.bird) == [.sit: 2])
    }

    @Test func writingIsStoodOnLineByLineAndLookedAt() {
        let paragraph = CGRect(x: 200, y: 100, width: 300, height: 40)
        let census = room(
            [Item(.text, frame: paragraph)],
            lines: [
                TextLine(owner: 1, rect: CGRect(x: 200, y: 100, width: 300, height: 16)),
                TextLine(owner: 1, rect: CGRect(x: 200, y: 122, width: 180, height: 16)),
            ])
        let terrain = Terrain.survey(census)
        let tops = terrain.ledges.filter { $0.kind == .text }
        // The lines, not the block they are set in.
        #expect(tops.map(\.y) == [100, 122] && tops.map(\.length) == [300, 180])
        #expect(tops[0].headroom == 100 && tops[1].headroom == 6)
        // A cat watches each line. Someone grown does not stare at prose.
        #expect(terrain.offers(for: .cat, in: census).filter { $0.act == .look && $0.kind == .text }.count == 2)
        #expect(terrain.offers(for: .athlete, in: census).filter { $0.act == .look }.isEmpty)
    }

    @Test func aBoxCanBeStoodIn() {
        let card = CGRect(x: 200, y: 80, width: 300, height: 160)
        let census = room([Item(.box, frame: card, flags: .visual)])
        let ledges = Terrain.survey(census).ledges.filter { $0.kind == .box }
        #expect(ledges.count == 2)
        #expect(ledges.contains { !$0.inside && $0.y == 80 })
        #expect(ledges.contains { $0.inside && $0.y == 240 && $0.headroom == 160 })
    }

    @Test func aLowBoxIsOneSolidThingLabelAndAll() {
        // What a button looks like when no app says it is one.
        let chip = CGRect(x: 200, y: 264, width: 110, height: 34)
        let label = CGRect(x: 225, y: 275, width: 50, height: 12)
        let census = room(
            [Item(.box, frame: chip, flags: [.visual, .inscribed]), Item(.mark, frame: label, flags: .visual)],
            lines: [TextLine(owner: 2, rect: label)])
        let terrain = Terrain.survey(census)
        // One top to sit on, none inside it, and its label is not a step.
        #expect(terrain.ledges.filter { $0.kind == .box }.map(\.inside) == [false])
        #expect(!terrain.ledges.contains { $0.kind == .mark || $0.kind == .text })
        #expect(terrain.obstacles.map(\.kind) == [.box])
        // Too long to go over in one move: it is got up onto.
        #expect(acts(.athlete, census, at: chip).isSuperset(of: [.climb, .look]))
        // The label is still something to look at.
        #expect(terrain.offers(for: .cat, in: census).contains { $0.act == .look && $0.kind == .mark })
    }

    @Test func whatIsHiddenOrPrivateIsNeverOffered() {
        let census = room([
            Item(.button, frame: CGRect(x: 120, y: 100, width: 80, height: 30), flags: .covered),
            Item(.field, frame: CGRect(x: 240, y: 100, width: 160, height: 30), flags: .secure),
            Item(.button, frame: CGRect(x: 440, y: 100, width: 14, height: 14), flags: .windowControl),
            Item(.button, frame: CGRect(x: 500, y: 100, width: 80, height: 30), flags: .disabled),
        ])
        let terrain = Terrain.survey(census)
        #expect(terrain.ledges.filter { $0.kind == .button || $0.kind == .field }.count == 1)
        let offers = terrain.offers(for: .baby, in: census)
        // The one that is only switched off can be seen and sat on, but a
        // hand is not put on it.
        #expect(Set(offers.compactMap(\.item)) == [4])
        #expect(!offers.contains { $0.act == .touch })
    }
}

@Suite struct ObstacleTests {
    /// Something `wide` by `tall` standing on the floor, `before` points
    /// along it, or held `gap` points above it.
    private func thing(_ wide: CGFloat, _ tall: CGFloat, before: CGFloat, gap: CGFloat = 0) -> CGRect {
        CGRect(x: 104 + before, y: 300 - gap - tall, width: wide, height: tall)
    }

    @Test func somethingLowWithARunUpIsAHurdle() {
        let low = thing(30, 20, before: 150)
        let census = room([Item(.box, frame: low, flags: .visual)])
        let terrain = Terrain.survey(census)
        #expect(terrain.obstacles.count == 1)
        #expect(terrain.obstacles.first.map { $0.rise == 20 && $0.before == 150 && $0.gap == 0 } == true)
        #expect(acts(.athlete, census, at: low).contains(.hurdle))
        #expect(acts(.cat, census, at: low).contains(.hurdle))
        // A baby is not getting over it, and does not try.
        #expect(acts(.baby, census, at: low).isDisjoint(with: [.hurdle, .vault, .climb, .step]))
    }

    @Test func withoutARunUpItIsVaulted() {
        let low = thing(30, 20, before: 12)
        let census = room([Item(.box, frame: low, flags: .visual)])
        #expect(acts(.athlete, census, at: low).contains(.vault))
        #expect(!acts(.athlete, census, at: low).contains(.hurdle))
    }

    @Test func somethingTallIsVaultedOrClimbedByItsLength() {
        let tall = thing(40, 50, before: 150)
        let long = thing(240, 50, before: 300)
        let census = room([Item(.box, frame: tall, flags: .visual), Item(.image, frame: long)])
        #expect(acts(.athlete, census, at: tall).contains(.vault))
        #expect(acts(.athlete, census, at: long).contains(.climb))
        // Too high for anyone but a cat, which gets up anything.
        let wall = thing(240, 100, before: 150)
        let other = room([Item(.image, frame: wall)])
        #expect(acts(.athlete, other, at: wall).isDisjoint(with: [.hurdle, .vault, .climb]))
        #expect(acts(.cat, other, at: wall).contains(.climb))
    }

    @Test func aBoxBigEnoughToStandInIsNotInTheWay() {
        // A card on the floor: one runs into it, not over it.
        let card = thing(240, 100, before: 150)
        let census = room([Item(.box, frame: card, flags: .visual)])
        let terrain = Terrain.survey(census)
        #expect(terrain.obstacles.isEmpty)
        #expect(terrain.ledges.contains { $0.kind == .box && $0.inside })
    }

    @Test func somethingHeldUpIsDuckedUnderAndAThresholdIsSteppedOver() {
        let bar = thing(60, 10, before: 150, gap: 30)
        let sill = thing(60, 5, before: 300)
        let census = room([Item(.image, frame: bar), Item(.image, frame: sill)])
        #expect(acts(.athlete, census, at: bar).contains(.duck))
        #expect(acts(.athlete, census, at: sill).contains(.step))
        // High enough to walk under, it is not in the way at all.
        let high = thing(60, 10, before: 150, gap: 80)
        let other = room([Item(.image, frame: high)])
        #expect(acts(.athlete, other, at: high).isDisjoint(with: [.duck, .hurdle, .vault, .climb, .step]))
    }

    @Test func whatIsHeldUpOverSomethingElseIsNotDuckedUnder() {
        // Two short cells, one on top of the other, on a long floor.
        let lower = thing(40, 30, before: 150)
        let upper = thing(40, 30, before: 150, gap: 30)
        let census = room([Item(.image, frame: lower), Item(.image, frame: upper)])
        let terrain = Terrain.survey(census)
        #expect(terrain.obstacles.map(\.rect) == [lower])
        #expect(acts(.athlete, census, at: upper).isDisjoint(with: [.duck, .vault, .hurdle, .climb]))
        #expect(acts(.athlete, census, at: lower).contains(.hurdle))
    }

    @Test func thingsStandOnTheNearestFloorBeneathThem() {
        // Two floors, one above the other. The word stands on the upper.
        let shelf = Item(.rule, frame: CGRect(x: 100, y: 200, width: 600, height: 1), flags: .visual)
        let word = CGRect(x: 300, y: 184, width: 40, height: 14)
        let census = room(
            [shelf, Item(.text, frame: word)], lines: [TextLine(owner: 2, rect: word)])
        let terrain = Terrain.survey(census)
        let found = terrain.obstacles.first { $0.kind == .text }
        #expect(found.map { terrain.ledges[$0.floor].y == 200 && $0.rise == 16 && $0.gap == 2 } == true)
        // A short word with room before it: something to hurdle.
        #expect(acts(.athlete, census, at: word).contains(.hurdle))
    }

    @Test func aCatSwatsWhatIsSmallAndABabyPressesWhatItCan() {
        let knob = CGRect(x: 300, y: 150, width: 16, height: 16)
        let toggle = CGRect(x: 400, y: 150, width: 40, height: 22)
        let census = room([Item(.knob, frame: knob), Item(.toggle, frame: toggle)])
        #expect(acts(.cat, census, at: knob).contains(.bat))
        // Longer than the cat is tall: a paw is put on it instead.
        #expect(acts(.cat, census, at: toggle).contains(.touch))
        #expect(acts(.baby, census, at: toggle).isSuperset(of: [.look, .touch]))
        #expect(acts(.athlete, census, at: toggle).isDisjoint(with: [.touch, .bat, .look]))
    }
}
