import CensusKit
import CoreGraphics
import Foundation
import Testing

@testable import LoopCensus
@testable import LoopCore

/// Reading a window through Accessibility alone (2026-12-20 default): the
/// app answers in global points with y downwards, the play field stands in
/// AppKit points with y upwards, and what another window hides is left out.
struct ListedReadingTests {
    /// The primary display is 1000 points tall.
    let top: CGFloat = 1000
    /// A 400 × 300 window whose top-left corner is 50 points below the top.
    let bounds = CGRect(x: 100, y: 650, width: 400, height: 300)

    func close(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 0.01 && abs(a.minY - b.minY) < 0.01 && abs(a.width - b.width) < 0.01
            && abs(a.height - b.height) < 0.01
    }

    @Test func globalPointsTurnIntoAppKitPoints() {
        let window = CensusReading.global(bounds, top: top)
        #expect(close(window, CGRect(x: 100, y: 50, width: 400, height: 300)))
        var census = Census(window: window)
        // 30 points under the window's top edge, 20 in from its left.
        census.items.append(Item(.button, frame: CGRect(x: 120, y: 80, width: 80, height: 24)))
        census.items.append(Item(.text, frame: CGRect(x: 240, y: 200, width: 120, height: 16)))
        let map = CensusReading.listed(census, bounds: bounds, top: top, visible: nil).landmarks(source: 7, number: 9)
        #expect(map.source == 7 && map.number == 9 && map.window == bounds)
        let button = map.elements.first { $0.kind == .button }?.rect
        let text = map.elements.first { $0.kind == .text }?.rect
        #expect(button.map { close($0, CGRect(x: 120, y: 950 - 54, width: 80, height: 24)) } == true)
        #expect(text.map { close($0, CGRect(x: 240, y: 950 - 166, width: 120, height: 16)) } == true)
    }

    @Test func hiddenPartsAreFlippedAndLeftOut() {
        let window = CensusReading.global(bounds, top: top)
        // Only the bottom half shows: regions are measured from the bottom-left.
        let bottom = CensusReading.hidden(window, visible: [CGRect(x: 0, y: 0, width: 400, height: 150)])
        #expect(bottom.count == 1 && close(bottom[0], CGRect(x: 100, y: 50, width: 400, height: 150)))
        #expect(CensusReading.hidden(window, visible: nil).isEmpty)

        var census = Census(window: window)
        census.items.append(Item(.button, frame: CGRect(x: 120, y: 300, width: 80, height: 24)))
        // In the right half, which a window in front covers.
        census.items.append(Item(.button, frame: CGRect(x: 420, y: 300, width: 60, height: 24)))
        let left = [CGRect(x: 0, y: 0, width: 200, height: 300)]
        let map = CensusReading.listed(census, bounds: bounds, top: top, visible: left).landmarks()
        let buttons = map.elements.filter { $0.kind == .button }.map(\.rect)
        #expect(buttons.count == 1)
        #expect(buttons.first.map { $0.maxX <= bounds.minX + 200 } == true)
    }

    @Test func measuredLinesStandForTheirBlock() {
        let window = CensusReading.global(bounds, top: top)
        var census = Census(window: window)
        census.items.append(Item(.text, frame: CGRect(x: 120, y: 100, width: 300, height: 40)))
        census.lines = [
            TextLine(owner: 0, rect: CGRect(x: 120, y: 100, width: 300, height: 18)),
            TextLine(owner: 0, rect: CGRect(x: 120, y: 120, width: 180, height: 18)),
        ]
        let map = CensusReading.listed(census, bounds: bounds, top: top, visible: nil).landmarks()
        let lines = map.elements.filter { $0.kind == .text }.map(\.rect).sorted { $0.maxY > $1.maxY }
        #expect(lines.count == 2)
        #expect(lines.first.map { close($0, CGRect(x: 120, y: 950 - 68, width: 300, height: 18)) } == true)
        #expect(lines.last.map { close($0, CGRect(x: 120, y: 950 - 88, width: 180, height: 18)) } == true)
    }
}
