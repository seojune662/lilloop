import CensusKit
import CoreGraphics
import Foundation
import Testing

@testable import LoopCensus
@testable import LoopCore

/// A sheet of brightness to draw a window on, two pixels to the point, with
/// the origin at the top-left as a captured window has it.
struct Sheet {
    let scale: CGFloat = 2
    let width: Int
    let height: Int
    var luma: [UInt8]

    init(_ size: CGSize, ground: UInt8 = 244) {
        width = Int(size.width * 2)
        height = Int(size.height * 2)
        luma = [UInt8](repeating: ground, count: width * height)
    }

    var raster: Raster { Raster(width: width, height: height, scale: scale, origin: .zero, luma: luma) }

    var image: CGImage? {
        guard let provider = CGDataProvider(data: Data(luma) as CFData) else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    mutating func fill(_ rect: CGRect, _ value: UInt8) {
        let x0 = max(0, Int((rect.minX * scale).rounded())), y0 = max(0, Int((rect.minY * scale).rounded()))
        let x1 = min(width, Int((rect.maxX * scale).rounded())), y1 = min(height, Int((rect.maxY * scale).rounded()))
        guard x1 > x0, y1 > y0 else { return }
        for y in y0..<y1 { for x in x0..<x1 { luma[y * width + x] = value } }
    }

    mutating func outline(_ rect: CGRect, _ value: UInt8, inside: UInt8? = nil) {
        if let inside { fill(rect, inside) }
        let t = 1 / scale
        fill(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: t), value)
        fill(CGRect(x: rect.minX, y: rect.maxY - t, width: rect.width, height: t), value)
        fill(CGRect(x: rect.minX, y: rect.minY, width: t, height: rect.height), value)
        fill(CGRect(x: rect.maxX - t, y: rect.minY, width: t, height: rect.height), value)
    }

    mutating func disc(_ centre: CGPoint, radius: CGFloat, _ value: UInt8) {
        let r = Int(radius * scale), cx = Int(centre.x * scale), cy = Int(centre.y * scale)
        for y in max(0, cy - r)...min(height - 1, cy + r) {
            for x in max(0, cx - r)...min(width - 1, cx + r)
            where (x - cx) * (x - cx) + (y - cy) * (y - cy) <= r * r { luma[y * width + x] = value }
        }
    }

    /// Blocks for letters, a point apart and not all one height.
    @discardableResult
    mutating func word(at point: CGPoint, letters: Int, size: CGFloat, value: UInt8 = 30) -> CGRect {
        let wide = (size * 0.5 * scale).rounded() / scale
        var x = point.x
        for letter in 0..<letters {
            let top: CGFloat = letter % 2 == 1 ? 1.5 : 0, foot: CGFloat = letter % 3 == 2 ? 1.5 : 0
            fill(CGRect(x: x, y: point.y + top, width: wide, height: size - top - foot), value)
            x += wide + 1
        }
        return CGRect(x: point.x, y: point.y, width: x - 1 - point.x, height: size)
    }

    @discardableResult
    mutating func line(at point: CGPoint, words: [Int], size: CGFloat) -> CGRect {
        var all = CGRect.null
        var x = point.x
        for letters in words {
            let rect = word(at: CGPoint(x: x, y: point.y), letters: letters, size: size)
            all = all.union(rect)
            x = rect.maxX + (size * 0.4 * scale).rounded() / scale
        }
        return all
    }
}

private func close(_ a: CGRect, _ b: CGRect, _ slack: CGFloat = 1) -> Bool {
    abs(a.minX - b.minX) <= slack && abs(a.minY - b.minY) <= slack && abs(a.maxX - b.maxX) <= slack
        && abs(a.maxY - b.maxY) <= slack
}

@Suite struct CensusReadingTests {
    /// The window sits away from the corner of the screen, and AppKit counts
    /// upwards: both have to come out right.
    let bounds = CGRect(x: 100, y: 200, width: 520, height: 300)
    func screen(_ local: CGRect) -> CGRect {
        CGRect(x: bounds.minX + local.minX, y: bounds.maxY - local.maxY, width: local.width, height: local.height)
    }

    @Test func everyDrawnThingBecomesSomethingToStandOn() {
        var sheet = Sheet(bounds.size)
        let button = CGRect(x: 140, y: 80, width: 120, height: 36)
        sheet.outline(button, 60, inside: 255)
        sheet.word(at: CGPoint(x: 170, y: 92), letters: 5, size: 12)
        let card = CGRect(x: 140, y: 150, width: 300, height: 130)
        sheet.outline(card, 60, inside: 255)
        let written = sheet.line(at: CGPoint(x: 160, y: 170), words: [4, 3, 5], size: 12)
        let rule = CGRect(x: 40, y: 40, width: 400, height: 1)
        sheet.fill(rule, 150)
        let upright = CGRect(x: 30, y: 60, width: 1, height: 200)
        sheet.fill(upright, 150)
        sheet.disc(CGPoint(x: 480, y: 100), radius: 8, 40)

        var census = Census(window: CGRect(origin: .zero, size: bounds.size))
        let reading = CensusReading.read(&census, raster: sheet.raster, bounds: bounds, origin: .zero)

        // The box with a word in it looks like a button; the word is kept
        // as its caption and is not a foothold of its own.
        #expect(reading.elements.contains { $0.kind == .button && close($0.rect, screen(button)) })
        // The card is a shelf, and the line written in it a foothold.
        #expect(reading.boxes.contains { close($0, screen(card)) })
        #expect(reading.elements.contains { $0.kind == .text && close($0.rect, screen(written), 1.5) })
        // A drawn line lying down can be stood on. One standing up cannot,
        // but it was seen.
        #expect(reading.elements.contains { $0.kind == .separator && close($0.rect, screen(rule)) })
        #expect(reading.uprights.contains { close($0, screen(upright)) })
        #expect(!reading.elements.contains { $0.kind == .separator && $0.rect.height > $0.rect.width })
        // Something with no straight side is a mark the size of an icon.
        #expect(reading.elements.contains { $0.kind == .icon && close($0.rect, screen(CGRect(x: 472, y: 92, width: 16, height: 16)), 2.5) })
        #expect(reading.tally.boxes == 2 && reading.tally.lines == 2 && reading.tally.words == 4)

        let map = reading.landmarks(source: 7, number: 9)
        #expect(map.window == bounds && map.source == 7 && map.number == 9)
        #expect(map.uprights.contains { close($0, screen(upright)) })
        let yard = Playground(visible: bounds, height: 64)
        let field = Playfield(Terrain(yard: yard, maps: [map]))
        #expect(field.poles.contains { close($0.rect, screen(upright)) })
        #expect(!field.rails.contains { $0.perch?.frame == screen(upright) })
        let caption = map.elements.first { $0.kind == .text && screen(button).contains($0.rect) }
        #expect(caption != nil)
        #expect(caption?.isCaption(in: map) == true)
    }

    @Test func oneDrawnDividerCanSupportBothHandsAndReturnAThrow() throws {
        // The only input is the generated picture. No foothold or pole is
        // passed to the simulation by the fixture.
        var sheet = Sheet(bounds.size)
        let stroke = CGRect(x: 322, y: 17, width: 1, height: 260)
        sheet.fill(stroke, 72)
        let image = try #require(sheet.image)
        let reading = try #require(CensusReading.pixels(image, bounds: bounds))
        let yard = Playground(visible: bounds, height: 80)
        let world = Terrain(yard: yard, maps: [reading.landmarks(source: 8, number: 12)])
        let home = yard.ground(at: bounds.minX + 114)
        var climber = PlaySimulation(in: world, from: home, actor: .firefighter, seed: 3)
        var passer = PlaySimulation(in: world, from: home, actor: .football, seed: 7)
        let climb = climber.play(.pole, at: CGPoint(x: screen(stroke).midX, y: screen(stroke).midY))
        let pass = passer.play(.bank)
        #expect(climb && pass)
        var high = home.y, contactX = home.x, caught = false
        for _ in 0..<1450 {
            climber.advance(by: PlaySimulation.step)
            passer.advance(by: PlaySimulation.step)
            if climber.isOnPole { high = max(high, climber.foot.y) }
            if let ball = passer.looseBall { contactX = max(contactX, ball.center.x + ball.radius) }
            caught = caught || passer.motion.catching > 0.95
            if high > home.y + 100 && !climber.isOnPole && passer.returns > 0 { break }
        }
        #expect(high > home.y + 100 && !climber.isOnPole)
        #expect(abs(contactX - screen(stroke).minX) < 6)
        #expect(caught && passer.banks == 1 && passer.returns == 1)
    }

    @Test func aPictureOfTheWindowIsReadTheSameWay() throws {
        var sheet = Sheet(bounds.size)
        let chip = CGRect(x: 60, y: 20, width: 90, height: 30)
        sheet.outline(chip, 60, inside: 255)
        sheet.word(at: CGPoint(x: 80, y: 29), letters: 5, size: 12)
        let image = try #require(sheet.image)
        let reading = try #require(CensusReading.pixels(image, bounds: bounds))
        // Near the top of the picture is high on the screen.
        let found = try #require(reading.elements.first { $0.kind == .button })
        #expect(close(found.rect, screen(chip)))
        #expect(found.rect.maxY == bounds.maxY - 20)
    }

    @Test func whatAWindowInFrontHidesIsNotRead() throws {
        var sheet = Sheet(bounds.size)
        let seen = CGRect(x: 40, y: 60, width: 120, height: 36)
        let hidden = CGRect(x: 320, y: 60, width: 120, height: 36)
        let astride = CGRect(x: 200, y: 160, width: 120, height: 36)
        for box in [seen, hidden, astride] {
            sheet.outline(box, 60, inside: 255)
            sheet.word(at: CGPoint(x: box.minX + 30, y: box.minY + 12), letters: 5, size: 12)
        }
        let image = try #require(sheet.image)
        // Only the left half shows. Regions count up from the bottom-left.
        let left = [CGRect(x: 0, y: 0, width: 260, height: 300)]
        let reading = try #require(CensusReading.pixels(image, bounds: bounds, visible: left))
        #expect(reading.elements.contains { $0.kind == .button && close($0.rect, screen(seen)) })
        #expect(!reading.elements.contains { $0.rect.maxX > bounds.minX + 258 })
        #expect(reading.boxes.isEmpty)
        // With nothing in front, all three are there.
        let whole = try #require(CensusReading.pixels(image, bounds: bounds))
        #expect(whole.elements.filter { $0.kind == .button }.count == 3)
    }

    @Test func joiningKeepsWhatOnlyTheOtherDetectorFound() {
        var sheet = Sheet(bounds.size)
        let button = CGRect(x: 140, y: 80, width: 120, height: 36)
        sheet.outline(button, 60, inside: 255)
        sheet.word(at: CGPoint(x: 170, y: 92), letters: 5, size: 12)
        let written = sheet.line(at: CGPoint(x: 40, y: 200), words: [4, 3, 5], size: 12)
        let rule = CGRect(x: 40, y: 40, width: 400, height: 1)
        sheet.fill(rule, 150)
        var census = Census(window: CGRect(origin: .zero, size: bounds.size))
        let reading = CensusReading.read(&census, raster: sheet.raster, bounds: bounds, origin: .zero)

        // The other detector works at half the resolution: the same button
        // a point off, the same line as a taller region, and the same rule.
        // It also saw a pill and a photograph that have no straight side.
        let pill = CGRect(x: 400, y: 300, width: 80, height: 24)
        let photo = CGRect(x: 420, y: 340, width: 150, height: 110)
        let elsewhere = CGRect(x: 150, y: 215, width: 90, height: 14)
        let base = Landmarks(
            window: bounds, boxes: [photo], source: 3, number: 4,
            elements: [
                ScreenElement(.button, screen(button).offsetBy(dx: 1, dy: -1)),
                ScreenElement(.text, screen(written).insetBy(dx: -2, dy: -3)),
                ScreenElement(.separator, screen(rule).insetBy(dx: 3, dy: -0.5)),
                ScreenElement(.button, pill), ScreenElement(.text, elsewhere),
            ])
        let map = reading.landmarks(joining: base)
        #expect(map.source == 3 && map.number == 4 && map.window == bounds)
        #expect(map.elements.filter { $0.kind == .button && $0.rect.intersects(screen(button)) }.count == 1)
        #expect(map.elements.contains { $0.kind == .button && close($0.rect, screen(button)) })
        #expect(map.elements.filter { $0.kind == .text && $0.rect.intersects(screen(written)) }.count == 1)
        #expect(map.elements.filter { $0.kind == .separator }.count == 1)
        #expect(map.elements.contains { $0.kind == .button && $0.rect == pill })
        #expect(map.elements.contains { $0.kind == .text && $0.rect == elsewhere })
        #expect(map.boxes == [photo])
        // On its own the reading is the whole map.
        #expect(reading.landmarks().elements == reading.elements)
    }

    @Test func aLineFoundBothWaysEndsWhereBothSayItEnds() {
        // A check box drawn beside its label was measured as part of the
        // line. The other detector saw the label alone, a little padded.
        var census = Census(window: CGRect(origin: .zero, size: bounds.size))
        let ink = CGRect(x: 358.5, y: 210.5, width: 63.5, height: 12.5)
        let label = CGRect(x: 370, y: 210.5, width: 52, height: 12.5)
        let alone = CGRect(x: 40, y: 100, width: 120, height: 12)
        census.items = [Item(.mark, frame: ink, flags: .visual), Item(.mark, frame: alone, flags: .visual)]
        census.lines = [TextLine(owner: 0, rect: ink), TextLine(owner: 1, rect: alone)]
        let reading = CensusReading(census, bounds: bounds)
        let base = Landmarks(
            window: bounds,
            elements: [
                ScreenElement(.text, screen(label).insetBy(dx: 0, dy: -1)),
                ScreenElement(.text, screen(alone).insetBy(dx: -3, dy: -2)),
            ])
        let map = reading.landmarks(joining: base)
        #expect(map.elements.count == 2)
        // Trimmed to the label on the left; the measured top is kept.
        #expect(map.elements.contains { $0.rect == screen(label) })
        // Padding on the other detector's side does not widen a clean line.
        #expect(map.elements.contains { $0.rect == screen(alone) })
    }

    @Test func aLongBoxWithItsLabelAtOneEndIsAField() {
        var sheet = Sheet(bounds.size)
        let field = CGRect(x: 78, y: 200, width: 242, height: 29)
        sheet.outline(field, 60, inside: 255)
        sheet.word(at: CGPoint(x: 85, y: 208), letters: 3, size: 12)
        let wide = CGRect(x: 78, y: 120, width: 242, height: 29)
        sheet.outline(wide, 60, inside: 255)
        sheet.word(at: CGPoint(x: 181, y: 128), letters: 5, size: 12)
        var census = Census(window: CGRect(origin: .zero, size: bounds.size))
        let reading = CensusReading.read(&census, raster: sheet.raster, bounds: bounds, origin: .zero)
        #expect(reading.elements.contains { $0.kind == .field && close($0.rect, screen(field)) })
        // As wide, but the label sits in the middle: a button.
        #expect(reading.elements.contains { $0.kind == .button && close($0.rect, screen(wide)) })
    }

    @Test func aGlyphOnAButtonIsNotAFootholdOfItsOwn() {
        var census = Census(window: CGRect(origin: .zero, size: bounds.size))
        let plus = CGRect(x: 236, y: 162, width: 30, height: 30)
        let glyph = CGRect(x: 245.5, y: 171.5, width: 11, height: 11)
        let loose = CGRect(x: 400, y: 171.5, width: 14, height: 14)
        let corner = CGRect(x: 9, y: 8, width: 14, height: 14)
        census.items = [
            Item(.box, frame: plus, flags: [.visual, .inscribed]), Item(.mark, frame: glyph, flags: .visual),
            Item(.mark, frame: loose, flags: .visual), Item(.mark, frame: corner, flags: .visual),
        ]
        let reading = CensusReading(census, bounds: bounds)
        let map = reading.landmarks()
        #expect(map.elements.contains { $0.kind == .button && $0.rect == screen(plus) })
        #expect(map.elements.filter { $0.kind == .icon }.map(\.rect) == [screen(loose)])
        // The same when the other detector is the one that saw the glyph.
        let other = Landmarks(window: bounds, elements: [ScreenElement(.icon, screen(glyph).insetBy(dx: -1, dy: -1))])
        #expect(reading.landmarks(joining: other).elements.filter { $0.kind == .icon }.count == 1)
    }

    @Test func aPageOfSmallPrintIsBounded() {
        var reading = CensusReading(bounds: bounds)
        _ = reading
        var census = Census(window: CGRect(origin: .zero, size: bounds.size))
        for row in 0..<600 {
            census.items.append(
                Item(.button, frame: CGRect(x: CGFloat(row % 20) * 25, y: CGFloat(row / 20) * 9.5, width: 20, height: 9)))
        }
        reading = CensusReading(census, bounds: bounds)
        #expect(reading.elements.count == 600 && reading.tally.listed == 600)
        #expect(reading.landmarks().elements.count == CensusReading.most.elements)
    }

    @Test func listedKindsKeepTheirMeaning() {
        let window = CGRect(x: 300, y: 120, width: 520, height: 300)  // as Accessibility gives it
        var census = Census(window: window)
        func at(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: window.minX + x, y: window.minY + y, width: w, height: h)
        }
        census.items = [
            Item(.button, frame: at(20, 20, 80, 24)),
            Item(.toggle, frame: at(120, 20, 40, 22)),
            Item(.field, frame: at(20, 60, 200, 24)),
            Item(.slider, frame: at(20, 100, 160, 18)),
            Item(.text, frame: at(20, 140, 220, 34)),
            Item(.button, frame: at(8, 8, 14, 14), flags: .windowControl),
            Item(.field, frame: at(20, 200, 200, 24), flags: .secure),
            Item(.button, frame: at(300, 20, 80, 24), flags: .covered),
            Item(.image, frame: at(300, 60, 30, 30)),
            Item(.image, frame: at(300, 110, 160, 120)),
            Item(.group, frame: at(300, 240, 120, 30)),
            Item(.group, frame: at(20, 240, 120, 30), flags: [.snapped, .roleless]),
        ]
        census.lines = [
            TextLine(owner: 4, rect: at(20, 141, 200, 14)), TextLine(owner: 4, rect: at(20, 158, 150, 14)),
        ]
        let reading = CensusReading(census, bounds: bounds, origin: window.origin)
        let kinds = reading.elements.map(\.kind)
        #expect(kinds.filter { $0 == .button }.count == 3)
        #expect(kinds.filter { $0 == .field }.count == 1 && kinds.filter { $0 == .slider }.count == 1)
        #expect(kinds.filter { $0 == .text }.count == 2 && kinds.filter { $0 == .icon }.count == 1)
        #expect(reading.boxes == [screen(CGRect(x: 300, y: 110, width: 160, height: 120))])
        #expect(reading.buttons.count == 2 && reading.blocked.count == 2)
        // The first line of the paragraph, in AppKit terms.
        #expect(reading.elements.contains { $0.kind == .text && $0.rect == screen(CGRect(x: 20, y: 141, width: 200, height: 14)) })
        // Neither the password field, the close button nor what is covered.
        #expect(!reading.elements.contains { $0.rect.minY == screen(CGRect(x: 20, y: 200, width: 200, height: 24)).minY })
        #expect(!reading.elements.contains { $0.rect.width == 14 })
    }
}
