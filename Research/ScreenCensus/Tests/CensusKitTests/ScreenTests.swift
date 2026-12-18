import CoreGraphics
import Testing

@testable import CensusKit

@Suite struct OcclusionTests {
    @Test func whatIsLeftOfARectangleUnderOthers() {
        let rect = CGRect(x: 0, y: 0, width: 100, height: 100)
        #expect(ScreenCensus.exposed(rect, under: []) == [rect])
        #expect(ScreenCensus.exposed(rect, under: [CGRect(x: 200, y: 0, width: 50, height: 50)]) == [rect])
        #expect(ScreenCensus.exposed(rect, under: [rect.insetBy(dx: -1, dy: -1)]).isEmpty)
        // A cover over the right half leaves the left half.
        let half = ScreenCensus.exposed(rect, under: [CGRect(x: 50, y: -10, width: 100, height: 200)])
        #expect(half == [CGRect(x: 0, y: 0, width: 50, height: 100)])
        // A cover in the middle leaves a ring, and none of it is counted twice.
        func area(_ pieces: [CGRect]) -> CGFloat { pieces.reduce(CGFloat(0)) { $0 + $1.width * $1.height } }
        let ring = ScreenCensus.exposed(rect, under: [CGRect(x: 25, y: 25, width: 50, height: 50)])
        #expect(area(ring) == CGFloat(7500))
        // Two covers that overlap each other hide their union once.
        let both = ScreenCensus.exposed(
            rect, under: [CGRect(x: 0, y: 0, width: 60, height: 100), CGRect(x: 40, y: 0, width: 30, height: 100)])
        #expect(area(both) == CGFloat(3000))
    }

    @Test func aThingMostlyHiddenIsMarkedAndItsWritingIsGone() {
        var census = Census(
            window: CGRect(x: 0, y: 0, width: 400, height: 300),
            items: [
                Item(.button, frame: CGRect(x: 20, y: 20, width: 80, height: 30)),  // clear
                Item(.button, frame: CGRect(x: 180, y: 20, width: 80, height: 30)),  // a quarter shows
                Item(.button, frame: CGRect(x: 150, y: 80, width: 100, height: 30)),  // half shows
                Item(.text, frame: CGRect(x: 20, y: 150, width: 360, height: 60)),
            ],
            lines: [
                TextLine(owner: 3, rect: CGRect(x: 20, y: 150, width: 150, height: 16)),  // clear
                TextLine(owner: 3, rect: CGRect(x: 210, y: 170, width: 150, height: 16)),  // hidden
                TextLine(owner: 3, rect: CGRect(x: 100, y: 190, width: 200, height: 16)),  // half shows
            ])
        let cover = CGRect(x: 200, y: 0, width: 300, height: 400)
        let elsewhere = CGRect(x: 900, y: 900, width: 100, height: 100)
        ScreenCensus.markCovered(&census, covers: [cover, elsewhere])
        #expect(census.items.map { $0.flags.contains(.covered) } == [false, true, false, false])
        #expect(census.lines.map(\.rect.minX) == [20, 100])
        // Only what lies over this window is remembered.
        #expect(census.covers == [cover])
    }

    @Test func aTopStopsWhereAWindowInFrontBegins() {
        var census = Census(
            window: CGRect(x: 0, y: 0, width: 600, height: 400),
            items: [Item(.button, frame: CGRect(x: 100, y: 100, width: 300, height: 40))])
        let whole = Terrain.survey(census).ledges.first { $0.kind == .button }
        #expect(whole.map { $0.to - $0.from > 280 } == true)
        // A narrow window in front, across the middle of the button.
        ScreenCensus.markCovered(&census, covers: [CGRect(x: 220, y: 50, width: 60, height: 200)])
        let pieces = Terrain.survey(census).ledges.filter { $0.kind == .button }
        #expect(pieces.count == 2)
        #expect(pieces.contains { $0.to == 220 } && pieces.contains { $0.from == 280 })
        // And one that leaves only a stub too short to stand on at one end.
        ScreenCensus.markCovered(&census, covers: [CGRect(x: 108, y: 50, width: 172, height: 200)])
        let rest = Terrain.survey(census).ledges.filter { $0.kind == .button }
        #expect(rest.count == 1 && rest[0].from == 280)
    }
}

@Suite struct WholeScreenTests {
    /// One picture of two windows side by side, read as the left one.
    @Test func onlyWhatLiesInTheWindowIsReported() {
        var canvas = Canvas(CGSize(width: 600, height: 240))
        let mine = CGRect(x: 100, y: 50, width: 300, height: 240)
        let inside = CGRect(x: 140, y: 90, width: 120, height: 60)
        let outside = CGRect(x: 460, y: 90, width: 120, height: 60)
        canvas.outline(inside, 60, inside: 255)
        canvas.outline(outside, 60, inside: 255)
        canvas.line(at: CGPoint(x: 140, y: 190), words: [4, 3], size: 12)
        canvas.line(at: CGPoint(x: 460, y: 190), words: [4, 3], size: 12)
        var census = Census(window: mine)
        let raster = canvas.raster
        _ = Fusion.visualOnly(
            &census, raster: raster, segments: Edges.segments(in: raster), activity: Activity.measure(raster))
        #expect(census.items.filter { $0.kind == .box }.map(\.contact) == [inside])
        #expect(census.items.filter { $0.kind == .mark }.count == 1)
        #expect(census.items.allSatisfy { mine.contains($0.contact) })
    }

    /// The same window with another lying over its right part.
    @Test func whatAWindowInFrontHidesIsLeftAlone() {
        var canvas = Canvas(CGSize(width: 600, height: 240))
        let clear = CGRect(x: 140, y: 90, width: 120, height: 60)
        let under = CGRect(x: 460, y: 90, width: 120, height: 60)
        canvas.outline(clear, 60, inside: 255)
        canvas.outline(under, 60, inside: 255)
        canvas.line(at: CGPoint(x: 540, y: 190), words: [4, 3], size: 12)
        // The app describes both boxes a little larger than they are drawn.
        var census = Census(
            window: canvas.frame,
            items: [
                Item(.button, frame: clear.insetBy(dx: -2, dy: -2)),
                Item(.button, frame: under.insetBy(dx: -2, dy: -2)),
            ])
        ScreenCensus.markCovered(&census, covers: [CGRect(x: 520, y: 0, width: 400, height: 400)])
        let raster = canvas.raster
        let report = Fusion.fuse(
            &census, raster: raster, segments: Edges.segments(in: raster), activity: Activity.measure(raster))
        // The clear one is moved onto its drawn edge. The other is half
        // hidden: it keeps the frame the app gave.
        #expect(census.items[0].drawn.map { near($0, clear) } == true)
        #expect(census.items[1].drawn == nil && !census.items[1].flags.contains(.snapped))
        // And the writing under the window in front is nobody's mark.
        #expect(report.marks == 0 && report.boxes == 0)
    }
}
