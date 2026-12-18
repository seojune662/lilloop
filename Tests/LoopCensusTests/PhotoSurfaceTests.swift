import CensusKit
import CoreGraphics
import Testing
@testable import LoopCensus
@testable import LoopCore

extension CensusReadingTests {
    @Test func aStrikeThroughDoesNotCatchFeetButTheNextDividerDoes() {
        let label = CGRect(x: 83, y: 103, width: 193, height: 21)
        let mark = CGRect(x: 141.5, y: 114.5, width: 134, height: 1)
        let divider = mark.offsetBy(dx: 0, dy: 15)
        var census = Census(window: CGRect(origin: .zero, size: bounds.size))
        census.items = [Item(.rule, frame: mark, flags: .visual), Item(.rule, frame: divider, flags: .visual)]
        let text = ScreenElement(.text, screen(label))
        let result = CensusReading(census, bounds: bounds).landmarks(
            joining: Landmarks(window: bounds, elements: [text]))
        #expect(result.elements.contains(text))
        #expect(result.elements.filter { $0.kind == .separator }.map(\.rect) == [screen(divider)])
    }

    @Test func thePhotographSupportsFeetButItsTextureDoesNot() {
        let photo = CGRect(x: 20, y: 65, width: 262, height: 182)
        let branch = CGRect(x: 89, y: 87, width: 14, height: 12)
        let trunk = CGRect(x: 57, y: 78, width: 1, height: 147)
        let border = CGRect(x: 322, y: 78, width: 1, height: 147)
        let detail = CGRect(x: 57, y: 111, width: 67, height: 23)
        let mark = CGRect(x: 338, y: 111, width: 18, height: 18)
        let label = CGRect(x: 105, y: 185, width: 105, height: 18)
        let control = CGRect(x: 160, y: 78, width: 97, height: 31)
        var census = Census(window: CGRect(origin: .zero, size: bounds.size))
        census.items = [
            Item(.box, frame: photo, flags: .visual),
            Item(.mark, frame: branch, flags: .visual),
            Item(.rule, frame: trunk, flags: .visual),
            Item(.rule, frame: border, flags: .visual),
            Item(.box, frame: detail, flags: .visual),
            Item(.mark, frame: mark, flags: .visual),
        ]
        let layout = ScreenLayout(
            in: bounds,
            objects: [
                VisibleObject(.image, screen(photo)), VisibleObject(.button, screen(control)),
                VisibleObject(.text, screen(label)),
            ], protected: [])
        let reading = CensusReading(census, bounds: bounds)
        #expect(reading.elements.contains { $0.rect == screen(branch) })
        #expect(reading.elements.contains { $0.rect == screen(detail) })
        let result = reading.landmarks(joining: layout, source: 11, number: 27)
        #expect(result.source == 11 && result.number == 27)
        #expect(result.boxes == [screen(photo)])
        #expect(result.uprights == [screen(border)])
        #expect(result.elements.count == 3)
        #expect(result.elements.contains(ScreenElement(.icon, screen(mark))))
        #expect(result.elements.contains(ScreenElement(.button, screen(control))))
        #expect(result.elements.contains(ScreenElement(.text, screen(label))))
        let field = Playground(visible: CGRect(x: 0, y: 0, width: 800, height: 700), height: 85)
        let world = Playfield(Terrain(yard: field, maps: [result]))
        #expect(world.rails.contains { $0.perch?.frame == screen(photo) })
        #expect(!world.rails.contains { $0.perch?.frame == screen(branch) || $0.perch?.frame == screen(detail) })
    }

    @Test func drawnElementsInsideOrdinaryCardsRemainIndependent() {
        let card = CGRect(x: 62, y: 76, width: 226, height: 160)
        let icon = CGRect(x: 97, y: 121, width: 18, height: 17)
        var census = Census(window: CGRect(origin: .zero, size: bounds.size))
        census.items = [Item(.mark, frame: icon, flags: .visual)]
        let layout = ScreenLayout(
            in: bounds, objects: [VisibleObject(.card, screen(card))], protected: [])
        let result = CensusReading(census, bounds: bounds).landmarks(joining: layout)
        #expect(result.boxes == [screen(card)])
        #expect(result.elements == [ScreenElement(.icon, screen(icon))])
    }

    @Test func groupedWindowControlsAndProtectedLinesDoNotBecomeFootholds() {
        let dots = CGRect(x: 16, y: 17.5, width: 47, height: 11)
        let title = CGRect(x: 106, y: 17.5, width: 89, height: 14)
        let label = CGRect(x: 17, y: 48, width: 44, height: 12)
        let more = CGRect(x: 218, y: 12, width: 103, height: 26)
        var census = Census(window: CGRect(origin: .zero, size: bounds.size))
        census.items = [
            Item(.mark, frame: dots, flags: .visual),
            Item(.mark, frame: title, flags: .visual),
            Item(.mark, frame: label, flags: .visual),
            Item(.text, frame: label.offsetBy(dx: 0, dy: 29), flags: .covered),
            Item(.field, frame: label.offsetBy(dx: 0, dy: 57), flags: .secure),
            Item(.button, frame: label.offsetBy(dx: 0, dy: 81), flags: .windowControl),
            Item(.button, frame: more),
        ]
        census.lines = (0...5).map { TextLine(owner: $0, rect: census.items[$0].frame) }
        let result = CensusReading(census, bounds: bounds).landmarks()
        #expect(result.elements.count == 3)
        #expect(result.elements.contains(ScreenElement(.text, screen(title))))
        #expect(result.elements.contains(ScreenElement(.text, screen(label))))
        #expect(result.elements.contains(ScreenElement(.button, screen(more))))
    }

    @Test func aCircularIconHasOneTopEvenWhenTheDetectorsSeeDifferentParts() {
        let top = CGRect(x: 32, y: 60, width: 16, height: 36)
        let disc = CGRect(x: 22, y: 60, width: 36, height: 36)
        let neighbour = CGRect(x: 59, y: 60, width: 20, height: 32)
        let layout = ScreenLayout(
            in: bounds,
            objects: [
                VisibleObject(.icon, screen(top)), VisibleObject(.icon, screen(neighbour)),
                VisibleObject(.icon, screen(CGRect(x: 29, y: 64, width: 13, height: 32))),
            ], protected: [])
        for delta: CGFloat in [0, 7] {
            var census = Census(window: CGRect(origin: .zero, size: bounds.size))
            let lower = CGRect(x: 22, y: 60 + delta, width: 36, height: 36 - delta)
            census.items = [Item(.mark, frame: lower, flags: .visual)]
            let result = CensusReading(census, bounds: bounds).landmarks(joining: layout)
            #expect(result.elements.count == 2)
            #expect(result.elements.contains(ScreenElement(.icon, screen(disc))))
            #expect(result.elements.contains(ScreenElement(.icon, screen(neighbour))))
        }
    }
}
