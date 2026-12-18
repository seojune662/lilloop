import CoreGraphics
import Testing

@testable import CensusKit

@Suite struct LineTests {
    @Test func piecesOfOneVisualLineAreOneLine() {
        // Plain text, a link in the middle, more text; then the next line.
        let pieces = [
            TextLine(owner: 0, rect: CGRect(x: 10, y: 100, width: 80, height: 16), words: [CGRect(x: 10, y: 102, width: 30, height: 12)]),
            TextLine(owner: 1, rect: CGRect(x: 94, y: 100, width: 40, height: 16), words: [CGRect(x: 94, y: 102, width: 40, height: 12)]),
            TextLine(owner: 0, rect: CGRect(x: 138, y: 101, width: 60, height: 16)),
            TextLine(owner: 0, rect: CGRect(x: 10, y: 121, width: 120, height: 16)),
        ]
        let lines = TextLine.joined(pieces.shuffled())
        #expect(lines.count == 2)
        #expect(lines[0].rect == CGRect(x: 10, y: 100, width: 188, height: 17))
        #expect(lines[0].words.map(\.minX) == [10, 94])
        #expect(lines[1].rect.minY == 121)
    }

    @Test func whatIsFarApartOrOfAnotherSizeStaysApart() {
        let label = TextLine(owner: 0, rect: CGRect(x: 10, y: 100, width: 60, height: 16))
        // The next column of a table, on the same baseline.
        let column = TextLine(owner: 1, rect: CGRect(x: 120, y: 100, width: 60, height: 16))
        // A headline beside small print.
        let headline = TextLine(owner: 2, rect: CGRect(x: 184, y: 92, width: 90, height: 32))
        #expect(TextLine.joined([label, column, headline]).count == 3)
        #expect(TextLine.joined([]).isEmpty)
    }
}

@Suite struct RoleTests {
    @Test func rolesBecomeTheFewKindsACharacterCaresAbout() {
        #expect(RoleRule.of("AXButton", nil).kind == .button)
        #expect(RoleRule.of("AXButton", "AXSwitch").kind == .toggle)
        #expect(RoleRule.of("AXCheckBox", nil).kind == .toggle)
        #expect(RoleRule.of("AXRadioButton", "AXTabButton").kind == .tab)
        #expect(RoleRule.of("AXPopUpButton", nil).kind == .menu)
        #expect(RoleRule.of("AXComboBox", nil).kind == .field)
        #expect(RoleRule.of("AXStaticText", nil).kind == .text)
        #expect(RoleRule.of("AXValueIndicator", nil).kind == .knob)
        #expect(RoleRule.of("AXSomethingNew", nil).kind == .other)
    }

    @Test func whatMustNotBeTouchedIsFlagged() {
        for subrole in ["AXCloseButton", "AXMinimizeButton", "AXZoomButton", "AXFullScreenButton"] {
            #expect(RoleRule.of("AXButton", subrole).flags.contains(.windowControl))
        }
        #expect(RoleRule.of("AXTextField", "AXSecureTextField").flags.contains(.secure))
        #expect(RoleRule.of("AXSecureTextField", nil).flags.contains(.secure))
        #expect(!RoleRule.of("AXTextField", nil).flags.contains(.secure))
    }

    @Test func partsThatAreNotDrawnOrAreListedTwiceAreLeftOut() {
        #expect(RoleRule.of("AXButton", "AXIncrementPage").kind == nil)
        #expect(RoleRule.of("AXColumn", nil).kind == nil && !RoleRule.of("AXColumn", nil).descend)
        #expect(RoleRule.of("AXListMarker", nil).kind == nil)
    }

    @Test func longListsAreReadSparselyAndScrollAreasClip() {
        for role in ["AXTable", "AXOutline", "AXList"] {
            #expect(RoleRule.of(role, nil).sparse && RoleRule.of(role, nil).clips)
        }
        #expect(RoleRule.of("AXScrollArea", nil).clips && !RoleRule.of("AXScrollArea", nil).sparse)
        #expect(RoleRule.of("AXWebArea", nil).flags.contains(.web))
        // The label of a control is the control's own business.
        #expect(!RoleRule.of("AXButton", nil).descend && RoleRule.of("AXLink", nil).descend)
    }
}
