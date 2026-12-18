import CensusKit
import CoreGraphics
import Testing

@testable import LoopCensus
@testable import LoopCore

/// What was found on a real window and was not a thing of its own. Each of
/// these came out of reading a fixture that knows what it drew.
extension CensusReadingTests {
    @Test func aBandAcrossAControlIsPartOfTheControl() {
        // A small button with a stroke through it came out as three boxes:
        // the whole, the part above the stroke and the part below it.
        let whole = CGRect(x: 249, y: 100, width: 38, height: 20)
        let upper = CGRect(x: 249, y: 100, width: 38, height: 9.5)
        let lower = CGRect(x: 249, y: 108, width: 38, height: 12)
        // Two rows in a box too tall to be a control are two rows.
        let stack = CGRect(x: 320, y: 100, width: 120, height: 42)
        let first = CGRect(x: 320, y: 100, width: 120, height: 20)
        let second = CGRect(x: 320, y: 122, width: 120, height: 20)
        var census = Census(window: CGRect(origin: .zero, size: bounds.size))
        census.items = [whole, upper, lower, stack, first, second].map { Item(.box, frame: $0, flags: .visual) }
        let map = CensusReading(census, bounds: bounds).landmarks()
        let found = map.elements.map(\.rect) + map.boxes
        #expect(found.filter { $0.intersects(screen(whole)) } == [screen(whole)])
        #expect(Set(found.filter { $0.intersects(screen(stack)) }.map(\.height)) == [42, 20])
        #expect(found.filter { $0.intersects(screen(stack)) }.count == 3)
        // Nothing to stand on halfway down the button.
        let yard = Playground(visible: CGRect(x: 0, y: 0, width: 800, height: 700), height: 85)
        let world = Playfield(Terrain(yard: yard, maps: [map]))
        #expect(!world.rails.contains { abs($0.y - screen(lower).maxY) < 1 })
    }

    @Test func aControlMeasuredAsWritingIsTheControl() {
        // The knob of a switch is ink on a plain ground, like a word.
        let knob = CGRect(x: 507, y: 98, width: 43, height: 24).offsetBy(dx: -300, dy: 0)
        let track = CGRect(x: 502, y: 98, width: 43, height: 26).offsetBy(dx: -300, dy: 0)
        let button = CGRect(x: 40, y: 98, width: 110, height: 26)
        let caption = CGRect(x: 66, y: 105, width: 58, height: 12)
        var census = Census(window: CGRect(origin: .zero, size: bounds.size))
        census.items = [Item(.mark, frame: knob, flags: .visual), Item(.mark, frame: caption, flags: .visual)]
        census.lines = [TextLine(owner: 0, rect: knob), TextLine(owner: 1, rect: caption)]
        let base = Landmarks(
            window: bounds,
            elements: [ScreenElement(.button, screen(track)), ScreenElement(.button, screen(button))])
        let map = CensusReading(census, bounds: bounds).landmarks(joining: base)
        #expect(map.elements.filter { $0.rect.intersects(screen(track)) } == [ScreenElement(.button, screen(track))])
        // A caption leaves room above and below it, and stays what it is.
        #expect(map.elements.contains(ScreenElement(.text, screen(caption))))
        #expect(map.elements.count == 3)
    }

    @Test func theEdgesOfAFieldOnlyTheOtherDetectorFoundAreNotLines() {
        // A pill has no corner to close a box with: its top and bottom
        // were measured as two rules, and the other detector saw the pill.
        let pill = CGRect(x: 229, y: 144, width: 144, height: 26)
        let top = CGRect(x: 226.5, y: 144, width: 149, height: 1)
        let bottom = CGRect(x: 226.5, y: 169, width: 149, height: 1)
        let apart = CGRect(x: 24, y: 200, width: 400, height: 1)
        var census = Census(window: CGRect(origin: .zero, size: bounds.size))
        census.items = [top, bottom, apart].map { Item(.rule, frame: $0, flags: .visual) }
        let base = Landmarks(window: bounds, elements: [ScreenElement(.button, screen(pill))])
        let map = CensusReading(census, bounds: bounds).landmarks(joining: base)
        #expect(map.elements.filter { $0.kind == .separator }.map(\.rect) == [screen(apart)])
        #expect(map.elements.contains(ScreenElement(.button, screen(pill))))
    }

    @Test func theMarkCutOffALineIsAThingOfItsOwn() {
        // A radio button beside its label, measured as one line. The other
        // detector read the label alone.
        let ink = CGRect(x: 400, y: 102, width: 43.5, height: 16)
        let label = CGRect(x: 422, y: 104, width: 22, height: 12)
        var census = Census(window: CGRect(origin: .zero, size: bounds.size))
        census.items = [Item(.mark, frame: ink, flags: .visual)]
        census.lines = [TextLine(owner: 0, rect: ink)]
        let reading = CensusReading(census, bounds: bounds)
        let base = Landmarks(window: bounds, elements: [ScreenElement(.text, screen(label))])
        let map = reading.landmarks(joining: base)
        #expect(map.elements.count == 2)
        #expect(map.elements.contains(ScreenElement(.text, screen(CGRect(x: 422, y: 102, width: 21.5, height: 16)))))
        #expect(map.elements.contains(ScreenElement(.icon, screen(CGRect(x: 400, y: 102, width: 16, height: 16)))))
        // Where the other detector saw the mark itself, it is not added twice.
        let both = Landmarks(
            window: bounds,
            elements: [
                ScreenElement(.text, screen(label)),
                ScreenElement(.icon, screen(CGRect(x: 401, y: 103, width: 14, height: 14))),
            ])
        #expect(reading.landmarks(joining: both).elements.filter { $0.kind == .icon }.count == 1)
    }
}

extension CensusReadingTests {
    @Test func whatIsWrittenInAPillIsItsCaption() {
        // The other detector keeps the flat middle of a search field. The
        // magnifying glass and the word beside it begin under the round end.
        let pill = CGRect(x: 229, y: 144, width: 144, height: 26)
        let written = CGRect(x: 223.5, y: 151, width: 58, height: 12.5)
        let beside = CGRect(x: 60, y: 151, width: 120, height: 12.5)
        var census = Census(window: CGRect(origin: .zero, size: bounds.size))
        census.items = [Item(.mark, frame: written, flags: .visual), Item(.mark, frame: beside, flags: .visual)]
        census.lines = [TextLine(owner: 0, rect: written), TextLine(owner: 1, rect: beside)]
        let base = Landmarks(window: bounds, elements: [ScreenElement(.button, screen(pill))])
        let map = CensusReading(census, bounds: bounds).landmarks(joining: base)
        let caption = map.elements.first { $0.kind == .text && $0.rect.intersects(screen(pill)) }
        #expect(caption?.isCaption(in: map) == true)
        #expect(map.elements.contains(ScreenElement(.text, screen(beside))))
        // Nothing to stand on halfway down the field.
        let yard = Playground(visible: CGRect(x: 0, y: 0, width: 800, height: 700), height: 85)
        let world = Playfield(Terrain(yard: yard, maps: [map]))
        let inside = world.rails.filter { $0.perch?.frame != bounds && $0.perch?.frame.intersects(screen(pill)) == true }
        #expect(inside.map(\.kind) == [.button])
    }
}
