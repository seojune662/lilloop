import Testing
import Foundation
import CoreGraphics
import LoopCore
import LoopArt

@Suite struct DesktopTests {
    let field = Playground(visible: CGRect(x: 0, y: 55, width: 1512, height: 895), height: 132)

    @Test func coordinatesOnLeftAndUpperScreens() {
        let map = Landmarks(
            window: CGRect(x: -1130, y: -840, width: 690, height: 710),
            buttons: [CGRect(x: -960, y: -680, width: 40, height: 20)]
        ).inAppKit(primaryTop: 982)
        #expect(map.window == CGRect(x: -1130, y: 1112, width: 690, height: 710))
        #expect(map.buttons[0] == CGRect(x: -960, y: 1642, width: 40, height: 20))
        let left = Playground(visible: CGRect(x: -1512, y: 982, width: 1512, height: 982), height: 122)
        #expect(left.reach(map.buttons[0])?.pose == .reach)
    }

    @Test func unsuitableButtonsHaveSafeFallback() {
        let targets: [CGRect] = [
            CGRect(x: -500, y: 90, width: 70, height: 30),
            CGRect(x: 500, y: 90, width: 70, height: 30),
            CGRect(x: 100, y: 305, width: 500, height: 40), .zero, .null,
        ]
        for rect in targets { #expect(field.reach(rect) == nil) }
        let largeWindow = field.visible.insetBy(dx: -2, dy: -7)
        let lower = field.ledge(largeWindow, fraction: 0.8)
        #expect(lower?.foot.y == field.limits.minY)
        #expect(field.ledge(CGRect(x: 1600, y: 20, width: 800, height: 300), fraction: 0.2) == nil)
    }

    @Test func movementAndSafeReach() throws {
        let box = CGRect(x: 400, y: 90, width: 820, height: 515)
        let ledge = try #require(field.ledge(box, fraction: 0.3))
        #expect(ledge.foot.y == box.maxY)
        let target = CGRect(x: 597, y: 444, width: 59, height: 32)
        let reach = try #require(field.reach(target))
        #expect(reach.faceRight == false)
        #expect(reach.target == CGPoint(x: target.maxX, y: target.midY))
        let motion = Journey(from: ledge.foot, to: reach, start: 100, speed: 95)
        #expect(motion.point(99) == ledge.foot)
        #expect(motion.point(120) == reach.foot)
        var last = 0.0
        for index in 0...100 {
            let t = 100 + motion.duration * Double(index) / 100
            #expect(motion.fraction(t) >= last)
            last = motion.fraction(t)
            #expect(field.visible.contains(motion.point(t)))
        }
    }

    @Test func entryMovesAlongWindowEdgeOnHigherFloors() throws {
        let box = CGRect(x: 200, y: 90, width: 680, height: 490)
        let floor = field.home(left: true)
        let target = try #require(field.ledge(box, fraction: 0.9))
        let start = field.approach(from: floor, to: target, window: box)
        #expect(start.y == target.foot.y)
        #expect(start.x > box.minX && start.x < target.foot.x)
        let sameFloor = field.approach(from: start, to: target, window: box)
        #expect(sameFloor == start)
        let reach = try #require(field.reach(CGRect(x: 450, y: 640, width: 80, height: 24)))
        let approach = field.approach(from: floor, to: reach, window: box)
        #expect(approach.y == reach.foot.y)
        #expect(approach.x > reach.foot.x)
        #expect(field.visible.contains(approach))
    }

    @Test func characterStaysOnScreenForEverySize() {
        for size in [80.0, 132, 220, 280] {
            for screen in [
                CGRect(x: -1920, y: 0, width: 1920, height: 1080),
                CGRect(x: 10, y: 800, width: 650, height: 450), CGRect(x: 0, y: 40, width: 1440, height: 820),
            ] {
                let area = Playground(visible: screen, height: size)
                for xy in [-10000.0, -900, 0, 400, 12000] {
                    let p = area.clamp(CGPoint(x: xy, y: xy))
                    #expect(screen.contains(p))
                    #expect(p.y + area.height <= screen.maxY)
                    #expect(p.x - area.height / 2 >= screen.minX)
                    #expect(p.x + area.height / 2 <= screen.maxX)
                }
            }
        }
    }

    @Test func bundledArtAndTransparentEdges() throws {
        var frames = Stage.allCases.map { ArtFrame.portrait($0.rawValue) }
        for stage in Stage.allCases.dropFirst() {
            frames += [.rest(stage.rawValue), .point(stage.rawValue)]
            for i in 0..<4 { frames.append(.step(age: stage.rawValue, frame: i)) }
        }
        for n in 0..<8 { frames += [.crawling(n), .idle(n)] }
        for n in 0..<4 { frames.append(.feeling(n)) }
        for n in 4...6 { frames.append(.tease(n)) }
        for item in Felt.allCases { frames.append(.felt(item)) }
        #expect(Art.image(.meadow) != nil)
        for n in 0..<4 { #expect(Art.image(.family(n)) != nil) }
        let context = try #require(
            CGContext(
                data: nil, width: 48, height: 48, bitsPerComponent: 8, bytesPerRow: 48,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        for frame in frames {
            let image = try #require(Art.image(frame))
            #expect(image.height >= 340, "\(frame)")
            let box = CGRect(x: 0, y: 0, width: 48, height: 48)
            context.setFillColor(gray: 0, alpha: 1)
            context.fill(box)
            context.draw(image, in: box)
            let bytes = try #require(context.data?.assumingMemoryBound(to: UInt8.self))
            let bright = (0..<2304).filter { bytes[$0] > 15 }
            #expect(bright.count > 135 && bright.count < 2040, "Bad alpha for \(frame)")
            let corners = [0, 47, 2256, 2303].map { bytes[$0] }
            #expect(corners.filter { $0 < 10 }.count >= 2, "Corners \(frame)")
        }
    }
}
