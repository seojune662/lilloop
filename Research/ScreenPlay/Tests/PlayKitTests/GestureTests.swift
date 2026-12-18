import CoreGraphics
import PlayKit
import Testing

@Suite struct GestureTests {
    @Test func oneDwellAndNoRepeatedHover() {
        var invitation = Invitation()
        let events = (0..<110).compactMap { i in
            invitation.sample(CGPoint(x: 500 + i % 6, y: 400), time: Double(i) * 0.03)
        }
        #expect(events == [.hover])
        #expect(invitation.sample(.zero, time: 100) == nil)
    }

    @Test func waveRequiresThreeTurnsAndNoDrag() {
        for busy in [true, false] {
            var invitation = Invitation()
            let result = [0, 66, 3, 62, 0, 61, 0].enumerated().compactMap { i, x in
                invitation.sample(CGPoint(x: x, y: 50), time: Double(i) * 0.11, busy: busy)
            }
            #expect(result == (busy ? [] : [.wave]))
        }
        var invitation = Invitation()
        for i in 0..<100 {
            let p = CGPoint(x: i * 6, y: 4)
            #expect(invitation.sample(p, time: Double(i) * 0.03) == nil)
        }
    }

    @Test func wavingAfterAnyLengthOfRest() {
        for rest in 0..<100 {
            var invitation = Invitation()
            for i in 0..<rest {
                _ = invitation.sample(CGPoint(x: 50, y: 100), time: Double(i) / 30)
            }
            let responses = [50, 90, 50, 90, 50].enumerated().compactMap { n, x in
                invitation.sample(CGPoint(x: x, y: 100), time: Double(rest) / 30 + Double(n) * 0.18)
            }
            #expect(responses.filter { $0 == .wave }.count == 1)
        }
    }

    @Test func ignoreVerticalMotionDragsAndJitter() {
        for path in [
            [0, 6, -3, 7, 0, 3, 8, 6, 0],
            [0, 27, -2, 26, -2, 21, 1, 26, 0],
            [0, 88, 110, 119, 90, 44, 16, 67, 92],
        ] {
            var invitation = Invitation()
            let results = path.enumerated().compactMap { n, x in
                invitation.sample(CGPoint(x: x, y: 20), time: Double(n) * 0.08)
            }
            #expect(!results.contains(.wave))
        }
        for busy in [true, false] {
            var invitation = Invitation()
            for i in 0..<120 {
                let p = CGPoint(x: i.isMultiple(of: 2) ? 60 : 0, y: busy ? 0 : i * 40)
                #expect(invitation.sample(p, time: Double(i) * 0.03, busy: busy) == nil)
            }
        }
    }

    @Test func clickFollowsOriginalObjectOnly() throws {
        var item = Mark(
            3, .button, rect: CGRect(x: 100, y: 200, width: 100, height: 40),
            clip: CGRect(x: 10, y: 170, width: 440, height: 200))
        let visit = try #require(Visit(.click, mark: item, at: CGPoint(x: 120, y: 230), time: 10))
        item.rect = CGRect(x: 125, y: 190, width: 200, height: 80)
        #expect(visit.point(on: item) == CGPoint(x: 165, y: 250))
        #expect(visit.active(item, at: 10.5))
        #expect(!visit.active(item, at: 12))
        item.token = 4
        #expect(!visit.active(item, at: 11))
        #expect(Visit(.click, mark: item, at: .zero, time: 12) == nil)
    }

    @Test func staleResults() {
        var tickets = Tickets()
        let first = tickets.advance()
        #expect(tickets.valid(first, started: 2, now: 2.03))
        #expect(!tickets.valid(first, started: 2, now: 2.19))
        _ = tickets.advance()
        #expect(!tickets.valid(first, started: 2, now: 2.08))
    }

    @Test func forbiddenAncestorsAndAllowedRoles() {
        for name in ["AXMenuBar", "AXTextField", "AXTextArea", "AXSheet", "AXPopover", "AXComboBox"] {
            #expect(RoleDecision(name, subrole: nil) == .stop)
        }
        #expect(RoleDecision("AXButton", subrole: "AXCloseButton") == .stop)
        #expect(RoleDecision("AXWindow", subrole: "AXSystemDialog") == .stop)
        #expect(RoleDecision("AXImage", subrole: nil) == .use(.thumbnail))
        #expect(RoleDecision("AXLink", subrole: nil) == .use(.link))
        #expect(RoleDecision("AXCheckBox", subrole: nil) == .use(.check))
        #expect(RoleDecision("AXUnknown", subrole: nil) == .skip)
    }
}
