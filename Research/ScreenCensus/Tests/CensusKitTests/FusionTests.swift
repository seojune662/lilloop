import CoreGraphics
import Testing

@testable import CensusKit

@Suite struct SnapTests {
    @Test func aFrameRoundedToWholePointsLandsOnTheOuterFaceOfItsOutline() {
        var canvas = Canvas(CGSize(width: 320, height: 160))
        let drawn = CGRect(x: 130.5, y: 70.5, width: 120, height: 30)
        canvas.outline(drawn, 185, thick: 2, inside: 255)
        // What Chromium says: the same box rounded to whole points, which
        // is exactly between the two faces of the outline.
        var census = Census(window: canvas.frame, items: [Item(.field, frame: CGRect(x: 131, y: 71, width: 120, height: 30))])
        let raster = canvas.raster
        let report = Fusion.fuse(&census, raster: raster, segments: Edges.segments(in: raster))
        #expect(report.snapped == 1)
        #expect(census.items[0].drawn.map { near($0, drawn) } == true)
        #expect(census.items[0].contact == census.items[0].drawn)
    }

    @Test func aBezelSmallerThanItsFrameIsFound() {
        var canvas = Canvas(CGSize(width: 320, height: 160))
        let bezel = CGRect(x: 124.5, y: 75, width: 109, height: 22)
        canvas.fill(bezel, 255)
        var census = Census(window: canvas.frame, items: [Item(.button, frame: CGRect(x: 123, y: 69, width: 112, height: 34))])
        let raster = canvas.raster
        Fusion.fuse(&census, raster: raster, segments: Edges.segments(in: raster))
        #expect(census.items[0].drawn.map { near($0, bezel) } == true)
    }

    @Test func aPillKeepsItsEndsAndSnapsItsFlatSides() {
        var canvas = Canvas(CGSize(width: 320, height: 160))
        let pill = CGRect(x: 130, y: 70.5, width: 60, height: 22)
        canvas.fill(pill, 90)
        canvas.round(pill, radius: 11)
        let frame = CGRect(x: 130, y: 71, width: 60, height: 22)
        var census = Census(window: canvas.frame, items: [Item(.toggle, frame: frame)])
        let raster = canvas.raster
        Fusion.fuse(&census, raster: raster, segments: Edges.segments(in: raster))
        let drawn = census.items[0].drawn
        #expect(drawn?.minY == 70.5 && drawn?.maxY == 92.5)
        #expect(drawn?.minX == frame.minX && drawn?.maxX == frame.maxX)
    }

    @Test func nothingDrawnLeavesTheFrameAlone() {
        let canvas = Canvas(CGSize(width: 320, height: 160))
        var census = Census(window: canvas.frame, items: [Item(.button, frame: CGRect(x: 130, y: 70, width: 90, height: 30))])
        let raster = canvas.raster
        let report = Fusion.fuse(&census, raster: raster, segments: Edges.segments(in: raster))
        #expect(report.snapped == 0 && census.items[0].drawn == nil)
        #expect(census.items[0].contact == census.items[0].shown)
    }

    @Test func aPictureSmallerThanItsFrameIsMeasuredByItsInk() {
        var canvas = Canvas(CGSize(width: 320, height: 200))
        let picture = CGRect(x: 150, y: 80, width: 60, height: 44)
        canvas.fill(picture, 120)
        canvas.round(picture, radius: 10)
        var census = Census(window: canvas.frame, items: [Item(.image, frame: CGRect(x: 130, y: 70, width: 110, height: 86))])
        let raster = canvas.raster
        Fusion.fuse(&census, raster: raster, segments: Edges.segments(in: raster))
        #expect(census.items[0].drawn.map { near($0, picture) } == true)
    }

    @Test func aPasswordFieldIsNeverMeasured() {
        var canvas = Canvas(CGSize(width: 320, height: 160))
        canvas.outline(CGRect(x: 130, y: 70, width: 120, height: 30), 185, inside: 255)
        var census = Census(
            window: canvas.frame,
            items: [Item(.field, frame: CGRect(x: 130, y: 70, width: 120, height: 30), flags: .secure)])
        let raster = canvas.raster
        Fusion.fuse(&census, raster: raster, segments: Edges.segments(in: raster))
        #expect(census.items[0].drawn == nil)
    }
}

@Suite struct WritingTests {
    /// A label whose frame is much wider than what is written in it.
    private func label(underline: Bool = false, border: Bool = false) -> (Census, Raster, CGRect, [CGRect]) {
        var canvas = Canvas(CGSize(width: 400, height: 140))
        let (ink, words) = canvas.line(at: CGPoint(x: 140, y: 82), words: [4, 2, 5], size: 12)
        if underline { canvas.fill(CGRect(x: ink.minX, y: ink.maxY + 1, width: ink.width, height: 1), 30) }
        if border { canvas.fill(CGRect(x: 131, y: 70, width: 0.5, height: 40), 120) }
        let frame = CGRect(x: 130, y: 78, width: 300, height: 20)
        var census = Census(window: canvas.frame, items: [Item(.text, frame: frame)])
        // The app says where the line box is; the ink is inside it.
        census.lines = [TextLine(owner: 0, rect: CGRect(x: 139, y: 79, width: ink.width + 2, height: 18))]
        return (census, canvas.raster, ink, words)
    }

    @Test func aLineIsTightenedToItsInkAndCutIntoWords() {
        var (census, raster, ink, words) = label()
        let report = Fusion.fuse(&census, raster: raster, segments: Edges.segments(in: raster))
        #expect(report.lines == 1 && report.inked == 1)
        #expect(near(census.lines[0].rect, ink))
        #expect(census.lines[0].words.count == 3)
        for (found, drawn) in zip(census.lines[0].words, words) { #expect(near(found, drawn)) }
        #expect(census.items[0].drawn.map { near($0, ink) } == true)
        words.removeAll()
    }

    @Test func anUnderlineDoesNotJoinTheWords() {
        var (census, raster, _, _) = label(underline: true)
        Fusion.fuse(&census, raster: raster, segments: Edges.segments(in: raster))
        #expect(census.lines[0].words.count == 3)
    }

    @Test func theBorderOfTheBoxAroundALineIsNotItsInk() {
        var (census, raster, ink, _) = label(border: true)
        Fusion.fuse(&census, raster: raster, segments: Edges.segments(in: raster))
        #expect(census.lines[0].rect.minX == ink.minX)
    }

    @Test func aGlyphCutOffTheEndOfALineIsRecovered() {
        var (census, raster, ink, _) = label()
        // WebKit's answer for a line that wraps: short by most of a glyph.
        census.lines[0].rect.size.width -= 6
        Fusion.fuse(&census, raster: raster, segments: Edges.segments(in: raster))
        #expect(census.lines[0].rect.maxX == ink.maxX)
    }

    @Test func writingTheAppCouldNotPlaceIsFoundLineByLine() {
        var canvas = Canvas(CGSize(width: 400, height: 160))
        let first = canvas.line(at: CGPoint(x: 140, y: 80), words: [4, 2, 5], size: 12).0
        let second = canvas.line(at: CGPoint(x: 140, y: 100), words: [3, 3], size: 12).0
        var census = Census(window: canvas.frame, items: [Item(.text, frame: CGRect(x: 138, y: 76, width: 200, height: 40))])
        let raster = canvas.raster
        Fusion.fuse(&census, raster: raster, segments: Edges.segments(in: raster))
        #expect(census.lines.count == 2)
        #expect(near(census.lines[0].rect, first) && near(census.lines[1].rect, second))
    }

    @Test func aFloatingScrollBarIsNotWriting() {
        var canvas = Canvas(CGSize(width: 400, height: 140))
        let ink = canvas.line(at: CGPoint(x: 140, y: 82), words: [4, 2, 5], size: 12).0
        canvas.fill(CGRect(x: 300, y: 60, width: 4, height: 60), 120)
        var census = Census(
            window: canvas.frame,
            items: [
                Item(.text, frame: CGRect(x: 130, y: 60, width: 180, height: 60)),
                Item(.scrollbar, frame: CGRect(x: 296, y: 60, width: 14, height: 60)),
            ])
        census.lines = [TextLine(owner: 0, rect: CGRect(x: 139, y: 79, width: 170, height: 18))]
        let raster = canvas.raster
        Fusion.fuse(&census, raster: raster, segments: Edges.segments(in: raster))
        #expect(near(census.lines[0].rect, ink))
    }
}

@Suite struct LeftoverTests {
    @Test func lettersOnAButtonAreNotLines() {
        var canvas = Canvas(CGSize(width: 320, height: 160))
        let button = CGRect(x: 130, y: 70, width: 120, height: 34)
        canvas.fill(button, 255)
        // Tall letters: each side of each is a straight stroke.
        canvas.word(at: CGPoint(x: 150, y: 78), letters: 6, size: 18, value: 20)
        var census = Census(window: canvas.frame, items: [Item(.button, frame: button)])
        let raster = canvas.raster
        let report = Fusion.fuse(
            &census, raster: raster, segments: Edges.segments(in: raster), activity: Activity.measure(raster))
        #expect(report.rules == 0 && report.boxes == 0 && report.marks == 0)
        #expect(census.items.count == 1)
    }

    @Test func aCardNobodyDeclaredIsFound() {
        var canvas = Canvas(CGSize(width: 420, height: 220))
        let card = CGRect(x: 130, y: 70, width: 300, height: 110)
        canvas.outline(card, 208, inside: 255)
        canvas.round(card, radius: 10)
        let button = CGRect(x: 144, y: 130, width: 80, height: 30)
        canvas.fill(button, 90)
        var census = Census(window: canvas.frame, items: [Item(.button, frame: button)])
        let raster = canvas.raster
        let report = Fusion.fuse(&census, raster: raster, segments: Edges.segments(in: raster))
        #expect(report.boxes == 1)
        let found = census.items.first { $0.kind == .box }
        #expect(found?.flags.contains(.visual) == true)
        #expect(found.map { near($0.contact, card) } == true)
    }

    @Test func boxesInsideAPictureAreKeptAndSaidToBeInOne() {
        var canvas = Canvas(CGSize(width: 520, height: 200))
        let first = CGRect(x: 150, y: 80, width: 120, height: 38)
        let second = CGRect(x: 320, y: 80, width: 140, height: 38)
        canvas.fill(first, 120)
        canvas.outline(second, 30)
        var census = Census(window: canvas.frame, items: [Item(.image, frame: CGRect(x: 130, y: 70, width: 400, height: 60))])
        let raster = canvas.raster
        Fusion.fuse(&census, raster: raster, segments: Edges.segments(in: raster))
        let found = census.items.filter { $0.kind == .box }
        #expect(found.count == 2 && found.allSatisfy { $0.flags.contains(.pictured) })
        #expect(found.contains { near($0.contact, first) } && found.contains { near($0.contact, second) })
        // The picture itself shrinks to what is drawn in it.
        #expect(census.items[0].drawn.map { near($0, first.union(second)) } == true)
    }

    @Test func aSmallBoxWithALabelStaysABox() {
        var canvas = Canvas(CGSize(width: 320, height: 160))
        let chip = CGRect(x: 140, y: 80, width: 64, height: 20)
        canvas.outline(chip, 60, inside: 255)
        canvas.word(at: CGPoint(x: 150, y: 85), letters: 5, size: 10)
        var census = Census(window: canvas.frame)
        let raster = canvas.raster
        let report = Fusion.visualOnly(
            &census, raster: raster, segments: Edges.segments(in: raster), activity: Activity.measure(raster))
        #expect(report.boxes == 1 && report.marks == 0 && report.rules == 0)
        #expect(census.items.count == 1)
        #expect(census.items.first.map { $0.kind == .box && near($0.contact, chip) } == true)
        // Nothing says it is a button, but it is a box that holds something.
        #expect(census.items.first?.flags.contains(.inscribed) == true)
    }

    @Test func aBoxWithALabelLooksLikeAButtonAndACardDoesNot() {
        var canvas = Canvas(CGSize(width: 520, height: 300))
        let button = CGRect(x: 140, y: 80, width: 120, height: 36)
        canvas.outline(button, 60, inside: 255)
        canvas.word(at: CGPoint(x: 170, y: 92), letters: 5, size: 12)
        let card = CGRect(x: 140, y: 150, width: 300, height: 150)
        canvas.outline(card, 60, inside: 255)
        canvas.line(at: CGPoint(x: 160, y: 170), words: [4, 3, 5], size: 12)
        var census = Census(window: canvas.frame)
        let raster = canvas.raster
        _ = Fusion.visualOnly(
            &census, raster: raster, segments: Edges.segments(in: raster), activity: Activity.measure(raster))
        let boxes = census.items.filter { $0.kind == .box }
        #expect(boxes.count == 2)
        #expect(boxes.first { near($0.contact, button) }?.flags.contains(.inscribed) == true)
        #expect(boxes.first { near($0.contact, card) }?.flags.contains(.inscribed) == false)
        // The label is still there to look at, as a mark with a line.
        #expect(census.items.filter { $0.kind == .mark }.count == 2 && census.lines.count == 2)
        // A baby cannot leave a button alone, and this is the nearest thing.
        let offers = Terrain.survey(census).offers(for: .baby, in: census)
        #expect(offers.contains { $0.act == .touch && near($0.place, button) })
        #expect(!offers.contains { $0.act == .touch && near($0.place, card) })
    }

    @Test func strokesOfTwoLinesOfWritingDoNotCloseABox() {
        // Square letters, as Hangul has, above flat strokes in the next
        // line that end near where the squares do.
        var canvas = Canvas(CGSize(width: 420, height: 200))
        for column in 0..<9 {
            let x = CGFloat(140 + column * 20)
            canvas.outline(CGRect(x: x, y: 80, width: 12, height: 12), 20, thick: 3)
            canvas.fill(CGRect(x: x + 14, y: 80, width: 3, height: 12), 20)
            canvas.fill(CGRect(x: x + CGFloat(column % 3), y: 101, width: 13, height: 2), 20)
            canvas.fill(CGRect(x: x + 15, y: 101, width: 2, height: 12), 20)
        }
        var census = Census(window: canvas.frame)
        let raster = canvas.raster
        let report = Fusion.visualOnly(
            &census, raster: raster, segments: Edges.segments(in: raster), activity: Activity.measure(raster))
        #expect(report.boxes == 0 && report.rules == 0)
        #expect(census.items.allSatisfy { $0.kind == .mark })
        // Two lines of writing, each whole.
        #expect(census.lines.count == 2)
        #expect(census.lines.allSatisfy { abs($0.rect.minX - 140) <= 2.5 && $0.rect.width >= 170 })
    }

    @Test func aDrawnBoxAroundListedWritingLooksLikeAButton() {
        // A page draws a box around a word and says nothing about the box:
        // the app lists the word only.
        var canvas = Canvas(CGSize(width: 420, height: 200))
        let drawn = CGRect(x: 140, y: 80, width: 110, height: 34)
        canvas.outline(drawn, 60, inside: 255)
        let word = canvas.word(at: CGPoint(x: 165, y: 91), letters: 6, size: 12)
        // And another around a real button, which is the button's business.
        let around = CGRect(x: 280, y: 80, width: 110, height: 34)
        canvas.outline(around, 60, inside: 255)
        let inner = CGRect(x: 290, y: 86, width: 60, height: 22)
        canvas.fill(inner, 120)
        var census = Census(
            window: canvas.frame,
            items: [
                Item(.text, frame: word.insetBy(dx: -1, dy: -2)),
                Item(.button, frame: inner),
            ],
            lines: [TextLine(owner: 0, rect: word.insetBy(dx: -1, dy: -2))])
        let raster = canvas.raster
        Fusion.fuse(&census, raster: raster, segments: Edges.segments(in: raster), activity: Activity.measure(raster))
        let boxes = census.items.filter { $0.kind == .box }
        #expect(boxes.count == 2)
        #expect(boxes.first { near($0.contact, drawn) }?.flags.contains(.inscribed) == true)
        #expect(boxes.first { near($0.contact, around) }?.flags.contains(.inscribed) == false)
        #expect(census.items.filter { $0.kind == .mark }.isEmpty)
    }

    @Test func writingWhoseLinesTheAppCannotGiveIsReadFromItsInk() {
        // A paragraph in two runs with a link between them, as a browser
        // at its basic level describes it: each run gets the box of all
        // its lines, the link gets its own, and nobody says where a line is.
        var canvas = Canvas(CGSize(width: 520, height: 200))
        let (first, _) = canvas.line(at: CGPoint(x: 140, y: 80), words: [5, 4, 6, 3], size: 12)
        let (second, _) = canvas.line(at: CGPoint(x: 140, y: 101), words: [3, 5, 4], size: 12)
        let link = CGRect(x: 163, y: 100, width: 36, height: 14)
        let block = first.union(second).insetBy(dx: -1, dy: -2)
        var census = Census(
            window: canvas.frame,
            items: [
                Item(.text, frame: block),
                Item(.link, frame: link),
                Item(.text, frame: link, depth: 1, parent: 1),
                Item(.text, frame: block),
            ],
            lines: [TextLine(owner: 2, rect: link)])
        let raster = canvas.raster
        let report = Fusion.fuse(
            &census, raster: raster, segments: Edges.segments(in: raster), activity: Activity.measure(raster))
        // Two lines, each whole and each once, with their words once.
        #expect(census.lines.count == 2)
        #expect(census.lines.contains { near($0.rect, first, 0.6) } && census.lines.contains { near($0.rect, second, 0.6) })
        #expect(census.lines.map(\.words.count).sorted() == [3, 4])
        // And none of the letters is taken for a drawn line or a mark.
        #expect(report.rules == 0 && report.boxes == 0 && report.marks == 0)
    }

    @Test func aPlainContainerDrawnAsABoxWithALabelLooksLikeAButton() {
        // What a page's own button is to a browser that was only asked the
        // basics: a container with no role, and a word in it.
        var canvas = Canvas(CGSize(width: 420, height: 200))
        let drawn = CGRect(x: 140, y: 80, width: 110, height: 34)
        canvas.outline(drawn, 60, inside: 255)
        let word = canvas.word(at: CGPoint(x: 165, y: 91), letters: 6, size: 12)
        // And a container that is not drawn at all.
        let loose = CGRect(x: 280, y: 80, width: 110, height: 34)
        let other = canvas.word(at: CGPoint(x: 300, y: 91), letters: 6, size: 12)
        var census = Census(
            window: canvas.frame,
            items: [
                Item(.group, frame: drawn.insetBy(dx: -1, dy: -1)),
                Item(.text, frame: word.insetBy(dx: -1, dy: -2), depth: 1, parent: 0),
                Item(.group, frame: loose),
                Item(.text, frame: other.insetBy(dx: -1, dy: -2), depth: 1, parent: 2),
            ],
            lines: [
                TextLine(owner: 1, rect: word.insetBy(dx: -1, dy: -2)),
                TextLine(owner: 3, rect: other.insetBy(dx: -1, dy: -2)),
            ])
        let raster = canvas.raster
        Fusion.fuse(&census, raster: raster, segments: Edges.segments(in: raster), activity: Activity.measure(raster))
        #expect(census.items[0].flags.isSuperset(of: [.snapped, .inscribed]))
        #expect(census.items[0].drawn.map { near($0, drawn) } == true)
        #expect(!census.items[2].flags.contains(.inscribed) && !census.items[2].flags.contains(.snapped))
        // A baby reaches for the one that looks like a button, and it is
        // one solid thing to whoever runs past.
        let terrain = Terrain.survey(census)
        #expect(terrain.offers(for: .baby, in: census).filter { $0.act == .touch }.map(\.item) == [0])
        #expect(terrain.ledges.filter { $0.item == 0 }.map(\.inside) == [false])
        #expect(!terrain.ledges.contains { $0.item == 1 })
    }

    @Test func aBlockOfCloseLinesIsWritingAllTheWayDown() {
        // Five lines too close together to come apart, with the long flat
        // and upright strokes that Hangul has.
        var canvas = Canvas(CGSize(width: 420, height: 240))
        for row in 0..<5 {
            let y = CGFloat(80 + row * 15)
            for column in 0..<9 {
                let x = CGFloat(140 + column * 20)
                canvas.outline(CGRect(x: x, y: y, width: 12, height: 12), 20, thick: 3)
                canvas.fill(CGRect(x: x + 14, y: y, width: 3, height: 12), 20)
            }
        }
        var census = Census(window: canvas.frame)
        let raster = canvas.raster
        let report = Fusion.visualOnly(
            &census, raster: raster, segments: Edges.segments(in: raster), activity: Activity.measure(raster))
        #expect(report.boxes == 0 && report.rules == 0)
        #expect(census.items.count == 1 && census.items[0].kind == .mark)
        #expect(census.lines.count == 5)
    }

    @Test func anEmptyBoxIsNotSaidToHoldAnything() {
        var canvas = Canvas(CGSize(width: 320, height: 160))
        let chip = CGRect(x: 140, y: 80, width: 64, height: 20)
        canvas.outline(chip, 60, inside: 255)
        var census = Census(window: canvas.frame)
        let raster = canvas.raster
        let report = Fusion.visualOnly(
            &census, raster: raster, segments: Edges.segments(in: raster), activity: Activity.measure(raster))
        #expect(report.boxes == 1 && report.marks == 0 && report.rules == 0)
        #expect(census.items.first?.flags.contains(.inscribed) == false)
    }

    @Test func writingNobodyDeclaredBecomesAMarkWithItsWords() {
        var canvas = Canvas(CGSize(width: 420, height: 160))
        let (ink, words) = canvas.line(at: CGPoint(x: 140, y: 82), words: [4, 2, 5], size: 12)
        var census = Census(window: canvas.frame)
        let raster = canvas.raster
        let report = Fusion.visualOnly(
            &census, raster: raster, segments: Edges.segments(in: raster), activity: Activity.measure(raster))
        #expect(report.marks == 1)
        // The straight sides of the letters are not reported as lines.
        #expect(census.items.count == 1 && census.items[0].kind == .mark)
        #expect(near(census.items[0].contact, ink))
        #expect(census.lines.count == 1 && census.lines[0].words.count == words.count)
    }

    @Test func theBorderOfAKnownBoxIsNotAMark() {
        var canvas = Canvas(CGSize(width: 420, height: 220))
        let card = CGRect(x: 130, y: 70, width: 300, height: 110)
        canvas.outline(card, 150, inside: 255)
        var census = Census(window: canvas.frame)
        let raster = canvas.raster
        let report = Fusion.visualOnly(
            &census, raster: raster, segments: Edges.segments(in: raster), activity: Activity.measure(raster))
        #expect(report.marks == 0 && report.boxes == 1)
    }

    @Test func anIconNobodyDeclaredBecomesAMark() {
        var canvas = Canvas(CGSize(width: 320, height: 160))
        let icon = CGRect(x: 160, y: 80, width: 16, height: 16)
        canvas.fill(icon, 40)
        canvas.round(icon, radius: 8)
        var census = Census(window: canvas.frame)
        let raster = canvas.raster
        let report = Fusion.visualOnly(
            &census, raster: raster, segments: Edges.segments(in: raster), activity: Activity.measure(raster))
        #expect(report.marks == 1)
        // The drawn disc is a pixel short of its square on each side.
        #expect(census.items.first.map { $0.kind == .mark && near($0.contact, icon, 1) } == true)
        #expect(census.lines.isEmpty)
    }
}
