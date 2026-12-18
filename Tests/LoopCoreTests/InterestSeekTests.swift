import CoreGraphics
import Foundation
import Testing

@testable import LoopCore

/// What came out of playing on pictures of real windows: an athlete that
/// never happened to stand where a leap was on offer, a leap that came
/// down on the thing beside the one it went over, a cat sitting on a check
/// box.
@Suite struct InterestSeekTests {
    private let screen = CGRect(x: 0, y: 0, width: 1280, height: 800)
    private var yard: Playground { Playground(visible: screen, height: 100) }
    private let shelf = CGRect(x: 100, y: 240, width: 900, height: 60)
    /// A line of writing just above the shelf, low enough to go over.
    private let line = CGRect(x: 560, y: 304, width: 110, height: 16)
    private let body = Ability(.football, stage: .adult)

    private func rail(_ rect: CGRect, in field: Playfield) throws -> Foothold {
        try #require(field.rails.first { $0.perch?.frame == rect })
    }

    @Test func anAthleteGoesToWhereThereIsSomethingToGoOver() throws {
        // It stands on a ledge above the shelf the line is on.
        let ledge = CGRect(x: 150, y: 400, width: 320, height: 40)
        let map = Landmarks(window: screen, boxes: [shelf, ledge], elements: [ScreenElement(.text, line)])
        let field = Playfield(Terrain(yard: yard, maps: [map]))
        let above = try rail(ledge, in: field), floor = try rail(shelf, in: field)
        var went = 0, leapt = 0
        for seed in UInt64(0)..<200 {
            var mind = Interest(.football, stage: .adult, seed: seed)
            mind.enabled = true
            guard
                case .go(let way)? = mind.decide(
                    from: CGPoint(x: 300, y: ledge.maxY), on: above, facing: 1, height: 100, energy: 0.9, in: field,
                    time: 10, body: body), way.edge?.id == floor.id
            else { continue }
            went += 1
            #expect(mind.hurdles == 0)
            // Having got there, it goes over the line or steps back for it;
            // there is no second thought about whether.
            guard
                case .go(let next)? = mind.decide(
                    from: way.end, on: floor, facing: way.side, height: 100, energy: 0.85, in: field, time: 12.5,
                    body: body)
            else { continue }
            if next.obstacle?.perch?.frame == line || (next.intent == .trot && next.edge?.id == floor.id) { leapt += 1 }
        }
        #expect(went >= 30)
        #expect(leapt == went)
        // Somebody of a quieter temper stays where they are.
        var old = 0
        for seed in UInt64(0)..<200 {
            var mind = Interest(.original, stage: .senior, seed: seed)
            mind.enabled = true
            if case .go(let way)? = mind.decide(
                from: CGPoint(x: 300, y: ledge.maxY), on: above, facing: 1, height: 100, energy: 0.9, in: field, time: 10,
                body: Ability(.original, stage: .senior)), way.edge?.id == floor.id, way.intent != .trot || way.lift > 0
            {
                old += 1
            }
        }
        #expect(old <= 12)
    }

    @Test func theRunUpMayLieOnTheFarSideOfTheThing() throws {
        // Something tall stands on the left of the line, where the run-up
        // would be: room to land there, none to come from there. From the
        // right there is all the room.
        let block = CGRect(x: 380, y: 300, width: 60, height: 120)
        let map = Landmarks(window: screen, boxes: [shelf, block], elements: [ScreenElement(.text, line)])
        let field = Playfield(Terrain(yard: yard, maps: [map]))
        let floor = try rail(shelf, in: field)
        var round = 0
        for seed in UInt64(0)..<200 {
            var mind = Interest(.football, stage: .adult, seed: seed)
            mind.enabled = true
            // It stands between the block and the line, a step from the line.
            guard
                case .go(let way)? = mind.decide(
                    from: CGPoint(x: 545, y: shelf.maxY), on: floor, facing: 1, height: 100, energy: 0.9, in: field,
                    time: 10, body: body)
            else { continue }
            // Never into the block.
            #expect(!(way.intent == .trot && way.end.x < 545))
            if way.intent == .trot, way.end.x > line.maxX + 60 { round += 1 }
        }
        #expect(round >= 20)
    }

    @Test func aLeapThatWouldComeDownOnTheNextThingIsNotTaken() throws {
        // A low field begins where the feet would land beyond the line. Its
        // top is lower than the line's: it would be landed on all the same.
        let next = CGRect(x: 700, y: 304, width: 220, height: 12)
        var taken = [0, 0]
        for (index, elements) in [[ScreenElement(.text, line)], [ScreenElement(.text, line), ScreenElement(.field, next)]]
            .enumerated()
        {
            let map = Landmarks(window: screen, boxes: [shelf], elements: elements)
            let field = Playfield(Terrain(yard: yard, maps: [map]))
            let floor = try rail(shelf, in: field)
            for seed in UInt64(0)..<200 {
                var mind = Interest(.football, stage: .adult, seed: seed)
                mind.enabled = true
                if case .go(let way)? = mind.decide(
                    from: CGPoint(x: 440, y: shelf.maxY), on: floor, facing: 1, height: 100, energy: 0.9, in: field,
                    time: 10, body: body), way.obstacle?.perch?.frame == line, way.side > 0
                {
                    taken[index] += 1
                }
            }
        }
        #expect(taken[0] >= 60)
        #expect(taken[1] == 0)
    }

    @Test func nobodySitsOnACheckBox() throws {
        let box = CGRect(x: 520, y: 304, width: 14, height: 16)
        let wide = CGRect(x: 520, y: 304, width: 46, height: 30)
        var sat = [0, 0]
        for (index, rect) in [box, wide].enumerated() {
            let map = Landmarks(window: screen, boxes: [shelf], source: 1, number: 2, elements: [ScreenElement(.icon, rect)])
            let terrain = Terrain(yard: yard, maps: [map])
            for seed in UInt64(1)...8 {
                let seat = try #require(yard.perch(on: rect, in: map, x: rect.midX, detail: .icon))
                var s = PlaySimulation(in: terrain, from: seat.foot, on: seat, actor: .tabby, seed: seed)
                s.isCurious = true
                for _ in 0..<(120 * 40) {
                    s.advance(by: PlaySimulation.step)
                    if let now = s.engagement, now.act == .sit, now.subject == rect { sat[index] += 1 }
                }
            }
        }
        #expect(sat[0] == 0)
        #expect(sat[1] > 0)
    }
}
