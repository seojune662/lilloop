import CoreGraphics
import Testing

@testable import CensusKit

@Suite struct EdgeTests {
    @Test func aFilledBoxHasFourSides() {
        var canvas = Canvas(CGSize(width: 200, height: 120))
        let box = CGRect(x: 130, y: 70, width: 80, height: 30)
        canvas.fill(box, 60)
        let segments = Edges.segments(in: canvas.raster)
        let flat = segments.filter { $0.axis == .horizontal }.sorted { $0.at < $1.at }
        let upright = segments.filter { $0.axis == .vertical }.sorted { $0.at < $1.at }
        #expect(flat.count == 2 && upright.count == 2)
        // Darker going in at the top and the left, brighter coming out.
        #expect(flat.map(\.sign) == [-1, 1] && upright.map(\.sign) == [-1, 1])
        #expect(flat.map(\.at) == [40, 100] && upright.map(\.at) == [60, 220])
        #expect(flat.allSatisfy { $0.from == 60 && $0.to == 220 })
    }

    @Test func aSoftShadowIsOneEdgeNotMany() {
        var canvas = Canvas(CGSize(width: 200, height: 120))
        canvas.fill(CGRect(x: 130, y: 70, width: 80, height: 30), 60)
        // A shadow under the box, fading the way a blur does: fast at
        // first, then more and more slowly.
        for (step, value) in [150, 195, 220, 233, 240, 243].enumerated() {
            canvas.fill(CGRect(x: 130, y: 100 + CGFloat(step) / 2, width: 80, height: 0.5), UInt8(value))
        }
        let below = Edges.segments(in: canvas.raster).filter { $0.axis == .horizontal && $0.at >= 100 }
        #expect(below.count == 1)
    }

    @Test func aShortStrokeIsIgnored() {
        var canvas = Canvas(CGSize(width: 200, height: 120))
        canvas.fill(CGRect(x: 130, y: 70, width: 1, height: 8), 30)
        #expect(Edges.segments(in: canvas.raster).isEmpty)
    }
}

@Suite struct ShapeTests {
    @Test func filledAndOutlinedBoxesAreFoundWhereTheyAre() {
        var canvas = Canvas(CGSize(width: 320, height: 160))
        let filled = CGRect(x: 120, y: 70, width: 80, height: 30)
        let outlined = CGRect(x: 230, y: 70.5, width: 120, height: 60)
        canvas.fill(filled, 60)
        canvas.outline(outlined, 185, inside: 255)
        let raster = canvas.raster
        let shapes = Shapes.find(Edges.segments(in: raster), in: raster)
        #expect(shapes.boxes.contains { near($0, filled) })
        #expect(shapes.boxes.contains { near($0, outlined) })
    }

    @Test func roundedCornersDoNotHideABox() {
        var canvas = Canvas(CGSize(width: 320, height: 160))
        let box = CGRect(x: 120, y: 70, width: 140, height: 44)
        canvas.fill(box, 60)
        canvas.round(box, radius: 8)
        let raster = canvas.raster
        let shapes = Shapes.find(Edges.segments(in: raster), in: raster)
        #expect(shapes.boxes.contains { near($0, box) })
    }

    @Test func aHairlineIsARule() {
        var canvas = Canvas(CGSize(width: 320, height: 160))
        let line = CGRect(x: 120, y: 90, width: 200, height: 0.5)
        canvas.fill(line, 185)
        let raster = canvas.raster
        let shapes = Shapes.find(Edges.segments(in: raster), in: raster)
        #expect(shapes.rules.count == 1)
        #expect(shapes.rules.first.map { near($0.rect, line) && $0.horizontal } == true)
        #expect(shapes.boxes.isEmpty)
    }

    @Test func aBoxCutByDividersKeepsItsOuterEdge() {
        var canvas = Canvas(CGSize(width: 360, height: 220))
        let box = CGRect(x: 120, y: 70, width: 250, height: 96)
        canvas.outline(box, 185, inside: 255)
        for row in 1...2 {
            canvas.fill(CGRect(x: 120.5, y: 70 + CGFloat(row) * 32, width: 249, height: 0.5), 227)
        }
        let raster = canvas.raster
        let shapes = Shapes.find(Edges.segments(in: raster), in: raster)
        #expect(shapes.boxes.contains { near($0, box) })
    }
}

@Suite struct ActivityTests {
    @Test func writingIsBusyAndAPlainSurfaceIsNot() {
        var canvas = Canvas(CGSize(width: 300, height: 120))
        canvas.fill(CGRect(x: 120, y: 60, width: 100, height: 40), 200)
        canvas.line(at: CGPoint(x: 260, y: 70), words: [4, 3], size: 12)
        let activity = Activity.measure(canvas.raster)
        func count(_ point: CGPoint) -> Int {
            let x = Int((point.x - canvas.origin.x) * 2) / activity.tile, y = Int((point.y - canvas.origin.y) * 2) / activity.tile
            return Int(activity.counts[y * activity.columns + x])
        }
        #expect(count(CGPoint(x: 170, y: 80)) == 0)
        #expect(count(CGPoint(x: 264, y: 74)) > 4)
    }
}
