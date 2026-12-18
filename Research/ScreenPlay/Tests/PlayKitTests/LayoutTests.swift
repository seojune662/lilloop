import CoreGraphics
import LoopArt
import LoopCore
import PlayKit
import Testing
import Foundation

@Suite struct LayoutTests {
    let body = CGRect(x: -0.3, y: -0.1, width: 0.65, height: 1.12)
    let tip = CGPoint(x: 0.35, y: 0.65)
    let screen = CGRect(x: -1280, y: 900, width: 1280, height: 780)

    @Test func retinaAndAboveOrLeftAreStillPoints() {
        let space = DesktopSpace(primaryTop: 900)
        let region = CGRect(x: -1234.5, y: -776.75, width: 87.5, height: 34)
        let expected = CGRect(x: -1234.5, y: 1642.75, width: 87.5, height: 34)
        #expect(space.reflect(region) == expected)
        #expect(space.reflect(space.reflect(region)) == region)
        #expect(space.reflect(space.reflect(expected.middle)) == expected.middle)
    }
    @Test func seatRemainsAtThumbCenter() throws {
        for n in 0...120 {
            let r = CGRect(x: -1100 + CGFloat(n) * 6.5, y: 1203, width: 22, height: 22)
            let mark = Mark(89, .thumb, rect: r, clip: screen)
            let seat = try #require(
                Contact.place(
                    mark, near: CGPoint(x: 0.86, y: 0.11),
                    in: screen, size: 116, body: body, tip: nil))
            #expect(seat.point == r.at(0.5, 1))
            #expect(screen.contains(seat.bounds(body)))
        }
    }
    @Test func noInventedOrClippedEdges() {
        for r in [
            CGRect.null, .zero, .infinite, CGRect(x: -501, y: 1100, width: -60, height: 11),
            CGRect(x: 0, y: CGFloat.nan, width: 12, height: 56), CGRect(x: -600, y: 1672, width: 82, height: 22),
        ] {
            let mark = Mark(10, .row, rect: r, clip: screen)
            #expect(Contact.place(mark, near: .zero, in: screen, size: 115, body: body, tip: nil) == nil)
        }
        let r = CGRect(x: -959, y: 1230, width: 115, height: 84)
        let clip = CGRect(x: -1200, y: 1100, width: 440, height: 200)
        let partial = Mark(44, .thumbnail, rect: r, clip: clip)
        #expect(Contact.place(partial, near: .zero, in: screen, size: 124, body: body, tip: nil) == nil)
    }
    @Test func alternateSideAndNoDrift() throws {
        let r = CGRect(x: -1274, y: 1230, width: 115, height: 44)
        let mark = Mark(1, .check, rect: r, clip: screen)
        let hit = try #require(
            Contact.place(mark, near: .zero, in: screen, size: 132, body: body, tip: tip, preferLeft: true))
        #expect(hit.mirror)
        #expect(hit.position(tip) == r.at(1, 0.5))
        let clipped = Mark(1, .check, rect: r, clip: r.insetBy(dx: 9, dy: 3))
        #expect(Contact.place(clipped, near: .zero, in: screen, size: 132, body: body, tip: tip) == nil)
    }

    @Test func posesAcrossLooks() throws {
        let exhaustive = ProcessInfo.processInfo.environment["FULL_RIG"] == "1"
        var count = 0
        var largest = 0.0
        for stage in Stage.allCases {
            for tick in (exhaustive ? Array(0..<24) : [0]) {
                let pose = PortraitPose(stage, .wall, .reach, tick: tick)
                let main = try #require(Studio.shared.draw(pose, features: .preset(.first), pixels: 384)?.indexTip)
                for look in Look.allCases {
                    let frame = try #require(Studio.shared.draw(pose, features: .preset(look), pixels: 384))
                    let local = try #require(frame.indexTip, "\(stage) \(tick) \(look)")
                    let delta = local.distance(to: main)
                    largest = max(largest, delta)
                    #expect(delta < 0.025, "Different hand for \(look) \(stage) #\(tick) -> \(local)")
                    count += 1
                }
            }
        }
        print("Rig coverage", count, "max offset changing the face at 132pt", largest * 132)
    }
}
