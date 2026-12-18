import CoreGraphics
import Foundation
import Testing
@testable import LoopCore

/// Scroll bar knobs found by shape. The pictures are painted here to the
/// measurements of real ones: a 5 pt grey knob in a bare lane beside the
/// border of a side pane, and a classic one in a tinted track at the edge
/// of a window.
@Suite struct ThumbFinderTests {
    private struct Canvas {
        let width: Int, height: Int, scale: Int
        var pixels: [UInt8]
        init(_ w: Int, _ h: Int, scale: Int = 2, fill: Int) {
            width = w * scale; height = h * scale; self.scale = scale
            pixels = [UInt8](repeating: 255, count: w * scale * h * scale * 4)
            rect(0, 0, w, h, fill)
        }
        mutating func set(_ x: Int, _ y: Int, _ rgb: Int) {
            guard x >= 0, y >= 0, x < width, y < height else { return }
            let i = (y * width + x) * 4
            pixels[i] = UInt8(rgb >> 16 & 255); pixels[i + 1] = UInt8(rgb >> 8 & 255); pixels[i + 2] = UInt8(rgb & 255)
        }
        /// In points.
        mutating func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ rgb: Int) {
            let s = Double(scale)
            for py in Int(y * s)..<Int((y + h) * s) { for px in Int(x * s)..<Int((x + w) * s) { set(px, py, rgb) } }
        }
        mutating func rect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ rgb: Int) {
            rect(Double(x), Double(y), Double(w), Double(h), rgb)
        }
        /// A bar with round ends, in points, softened where it meets `lane`.
        mutating func knob(_ r: CGRect, _ rgb: Int, on lane: Int) {
            let s = Double(scale)
            let x0 = Double(r.minX) * s, x1 = Double(r.maxX) * s, y0 = Double(r.minY) * s, y1 = Double(r.maxY) * s
            let upright = r.height > r.width
            let radius = (upright ? x1 - x0 : y1 - y0) / 2
            func mix(_ a: Int, _ b: Int, _ t: Double) -> Int {
                var out = 0
                for shift in [16, 8, 0] {
                    let u = Double(a >> shift & 255), v = Double(b >> shift & 255)
                    out |= Int((u + (v - u) * t).rounded()) << shift
                }
                return out
            }
            for py in Int(y0)..<Int(y1.rounded(.up)) {
                for px in Int(x0)..<Int(x1.rounded(.up)) {
                    let cx = Double(px) + 0.5, cy = Double(py) + 0.5
                    // Distance outside the rounded shape.
                    let ax = upright ? x0 + radius : min(max(cx, x0 + radius), x1 - radius)
                    let ay = upright ? min(max(cy, y0 + radius), y1 - radius) : y0 + radius
                    let d = ((cx - ax) * (cx - ax) + (cy - ay) * (cy - ay)).squareRoot() - radius
                    if d <= -0.5 { set(px, py, rgb) } else if d < 0.5 { set(px, py, mix(rgb, lane, d + 0.5)) }
                }
            }
        }
        var bitmap: Bitmap { Bitmap(width: width, height: height, scale: CGFloat(scale), pixels: pixels)! }
    }

    /// A side pane as measured on a real window: bare 0xf5 pane, a 5 pt
    /// 0xc8 knob a point and a half from the 0xe5 border, white beyond.
    private func sidePane(knob: CGRect) -> Canvas {
        var c = Canvas(420, 600, fill: 0xffffff)
        c.rect(0, 0, 280, 600, 0xf5f5f5)
        c.rect(280, 0, 1, 600, 0xe5e5e5)
        // Rules across the pane, above and below the list.
        c.rect(0, 100, 280, 1, 0xd4d4d6)
        c.rect(0, 520, 280, 1, 0xe5e5e5)
        // Rows of writing in the list, clear of the lane.
        for row in 0..<9 { c.rect(20, 126 + row * 42, 150, 12, 0x333333) }
        c.knob(knob, 0xc8c8c8, on: 0xf5f5f5)
        return c
    }

    @Test func aKnobInASidePaneIsFoundWithItsLane() throws {
        let drawn = CGRect(x: 273.5, y: 180, width: 5, height: 220)
        let image = sidePane(knob: drawn).bitmap
        let found = ThumbFinder.find(.vertical, in: image, near: CGRect(x: 150, y: 250, width: 200, height: 120))
        let thumb = try #require(found.first)
        #expect(found.count == 1 && thumb.axis == .vertical)
        #expect(abs(thumb.knob.minY - drawn.minY) <= 1.5 && abs(thumb.knob.maxY - drawn.maxY) <= 1.5, "\(thumb.knob)")
        #expect(abs(thumb.knob.midX - drawn.midX) <= 1 && thumb.knob.width >= 3.5 && thumb.knob.width <= 6)
        // The lane runs from one rule to the other.
        #expect(abs(thumb.track.minY - 101) <= 2 && abs(thumb.track.maxY - 520) <= 2, "\(thumb.track)")
        let handle = Handle(id: 1, axis: .vertical, knob: thumb.knob, track: thumb.track)
        #expect(handle.usable)
    }

    @Test func aKnobIsFoundWhereverItHasGotTo() throws {
        for top in stride(from: 104.0, through: 290, by: 31) {
            let drawn = CGRect(x: 273.5, y: top, width: 5, height: 220)
            let image = sidePane(knob: drawn).bitmap
            let found = ThumbFinder.find(.vertical, in: image, near: CGRect(x: 240, y: top + 60, width: 60, height: 60))
            let thumb = try #require(found.first, "knob at \(top)")
            #expect(abs(thumb.knob.minY - top) <= 1.5 && abs(thumb.knob.height - 220) <= 2.5, "\(thumb.knob)")
        }
    }

    @Test func aClassicKnobInItsTrackAtTheWindowEdge() throws {
        var c = Canvas(400, 300, fill: 0xffffff)
        c.rect(385, 0, 15, 300, 0xfafafa)
        c.rect(384, 0, 1, 300, 0xe8e8e8)
        for row in 0..<6 { c.rect(20, 20 + row * 44, 300, 14, 0x222222) }
        let drawn = CGRect(x: 388.5, y: 60, width: 8, height: 90)
        c.knob(drawn, 0xc1c1c1, on: 0xfafafa)
        let found = ThumbFinder.find(.vertical, in: c.bitmap, near: CGRect(x: 300, y: 40, width: 100, height: 150))
        let thumb = try #require(found.first)
        #expect(found.count == 1)
        #expect(abs(thumb.knob.minY - 60) <= 1.5 && abs(thumb.knob.maxY - 150) <= 1.5)
        #expect(thumb.track.minY <= 2 && thumb.track.maxY >= 298, "\(thumb.track)")
    }

    @Test func aDarkKnobLyingAlongTheBottom() throws {
        var c = Canvas(500, 240, fill: 0x1e1e1e)
        c.rect(0, 226, 500, 1, 0x3a3a3a)
        for row in 0..<5 { c.rect(16, 20 + row * 36, 380, 12, 0xd0d0d0) }
        let drawn = CGRect(x: 120, y: 230, width: 160, height: 7)
        c.knob(drawn, 0x6b6b6b, on: 0x1e1e1e)
        let found = ThumbFinder.find(.horizontal, in: c.bitmap, near: CGRect(x: 150, y: 200, width: 120, height: 40))
        let thumb = try #require(found.first)
        #expect(found.count == 1 && thumb.axis == .horizontal)
        #expect(abs(thumb.knob.minX - 120) <= 1.5 && abs(thumb.knob.maxX - 280) <= 1.5, "\(thumb.knob)")
        #expect(thumb.track.minX <= 2 && thumb.track.maxX >= 498)
        // Nothing upright is made of it.
        #expect(ThumbFinder.find(.vertical, in: c.bitmap, near: CGRect(x: 0, y: 0, width: 500, height: 240)).isEmpty)
    }

    @Test func strokesRulesAndBoxesAreNotKnobs() {
        var c = Canvas(500, 400, fill: 0xffffff)
        // A heading in heavy type: upright strokes as thick as a knob,
        // with other letters beside them and no edge.
        for letter in 0..<8 { c.rect(40 + letter * 22, 40, 5, 34, 0x111111) }
        // A quotation bar down the side of a paragraph.
        c.rect(40, 110, 4, 120, 0xf08030)
        for row in 0..<5 { c.rect(56, 114 + row * 24, 300, 12, 0x444444) }
        // The side of a filled box, and a thin rule from top to bottom.
        c.rect(300, 250, 120, 90, 0xc8c8c8)
        c.rect(250, 0, 1, 400, 0xdddddd)
        // A progress bar standing in the middle of the page.
        c.rect(200, 250, 8, 100, 0x3478f6)
        let whole = CGRect(x: 0, y: 0, width: 500, height: 400)
        let found = ThumbFinder.find(.vertical, in: c.bitmap, near: whole)
        #expect(found.isEmpty, "\(found)")
        #expect(ThumbFinder.find(.horizontal, in: c.bitmap, near: whole).isEmpty)
    }

    @Test func aKnobThatFillsItsLaneOrRunsOffThePictureIsLeft() {
        // No room to move: the knob is as long as the list.
        let full = sidePane(knob: CGRect(x: 273.5, y: 102, width: 5, height: 417)).bitmap
        let found = ThumbFinder.find(.vertical, in: full, near: CGRect(x: 240, y: 250, width: 60, height: 60))
        for thumb in found {
            #expect(!Handle(id: 1, axis: .vertical, knob: thumb.knob, track: thumb.track).usable)
        }
        // Cut off by the bottom of the picture: its end cannot be seen.
        var c = Canvas(300, 200, fill: 0xf5f5f5)
        c.rect(280, 0, 1, 200, 0xe5e5e5)
        c.rect(273.5, 120.0, 5.0, 80.0, 0xc8c8c8)
        #expect(ThumbFinder.find(.vertical, in: c.bitmap, near: CGRect(x: 240, y: 100, width: 60, height: 100)).isEmpty)
    }

    @Test func aWholeWindowIsReadQuickly() {
        var c = Canvas(1400, 900, fill: 0xffffff)
        for row in 0..<40 { for column in 0..<10 { c.rect(20 + column * 136, 16 + row * 22, 110, 11, 0x333333) } }
        c.rect(1385, 0, 15, 900, 0xfafafa)
        c.knob(CGRect(x: 1388.5, y: 300, width: 8, height: 120), 0xc1c1c1, on: 0xfafafa)
        let image = c.bitmap
        let began = ProcessInfo.processInfo.systemUptime
        let found = ThumbFinder.find(.vertical, in: image, near: CGRect(x: 1100, y: 200, width: 300, height: 320))
        let spent = ProcessInfo.processInfo.systemUptime - began
        print("thumb finder on", image.width, "x", image.height, "took", spent * 1000, "ms")
        #expect(found.count == 1 && spent < 0.25)
    }
}
