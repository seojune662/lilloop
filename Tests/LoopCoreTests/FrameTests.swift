import CoreGraphics
import Foundation
import ImageIO
import LoopArt
import LoopCore
import Testing
import UniformTypeIdentifiers

@Suite struct FrameTests {
    @Test func packagedGameHasTwoDifferentViewsForEachLookAndAge() {
        #expect(Art.checkProjections())
    }

    @Test func touchMatchesTheVisibleFingertipOnBothSides() throws {
        let yard = Playground(visible: CGRect(x: -1512, y: 55, width: 1512, height: 895), height: 138, view: .wall)
        var measured = 0
        for look in Look.natural {
            for stage in Stage.allCases {
                let pose = PortraitPose(stage, .wall, .reach)
                let photo = try #require(Art.photo(pose, look: look))
                guard let tip = photo.pointingTip(for: pose) else { continue }
                measured += 1
                for x in [-990.0, -350.0] {
                    let button = CGRect(x: x, y: 480, width: 43, height: 25)
                    let visit = try #require(yard.reach(button, stage: stage, tip: tip))
                    let touch = CGPoint(
                        x: visit.foot.x + (visit.faceRight ? tip.x : -tip.x) * yard.height,
                        y: visit.foot.y + tip.y * yard.height)
                    let ripples = try #require(visit.target)
                    #expect(touch.distance(to: ripples) < 0.1, "\(photo.key) \(touch) != \(ripples)")
                }
            }
        }
        #expect(measured >= 75, "Measured \(measured) pointing hands")
    }

    @Test func photosStayAnchoredAndTransparent() throws {
        let size = 72
        let canvas = try #require(
            CGContext(
                data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size,
                space: nil, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.alphaOnly.rawValue)))
        let bytes = try #require(canvas.data?.assumingMemoryBound(to: UInt8.self))
        let bounds = CGRect(x: 0, y: 0, width: size, height: size)
        for look in Look.natural {
            for stage in Stage.allCases {
                var poses = [
                    PortraitPose(stage, .wall, .lift), PortraitPose(stage, .wall, .sit),
                    PortraitPose(stage, .floor, .lookUp),
                ]
                for tick in stride(from: 0, to: 24, by: 6) {
                    for view in SurfaceView.allCases {
                        poses.append(PortraitPose(stage, view, .travel, tick: tick))
                    }
                }
                for pose in poses {
                    let photo = try #require(Art.photo(pose, look: look))
                    let r = photo.rect
                    #expect(r.maxX > 0 && r.minX < 0 && r.width <= 1.12 && r.height <= 1.2, "\(photo.key) \(r)")
                    if pose.view == .floor {
                        #expect(r.minY < 0 && r.maxY > 0, "\(photo.key)")
                    } else if pose.motion == .sit {
                        #expect(r.minY < -0.15 && r.maxY > 0.2, "\(photo.key) \(r)")
                    } else if pose.motion == .travel {
                        #expect(r.minY == 0, "\(photo.key)")
                    }
                    canvas.clear(bounds)
                    canvas.draw(photo.image, in: bounds)
                    let occupied = (0..<(size * size)).filter { bytes[$0] > 45 }.count
                    #expect((810...5020).contains(occupied), "\(photo.key) alpha \(occupied)")
                    let solid = (0..<size).filter { bytes[(size / 2) * size + $0] > 100 }
                    #expect(!solid.isEmpty, "No body at the center of \(photo.key)")
                }
            }
        }
    }

    /// Optional QA contact sheet uses the production photo lookup and its
    /// true contact point, including head-down and ledge poses.
    @Test func allInfantsHaveDifferentGestures() throws {
        let review = ProcessInfo.processInfo.environment["LOOP_CONTACT_SHEET"] == "1"
        let n = 158
        let w = n * 8, h = n * 12
        let image =
            review
            ? CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 4 * w,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) : nil
        image?.interpolationQuality = .high
        for look in Look.natural {
            var key = Set<String>()
            let poses = [
                PortraitPose(.baby, .wall, .still), PortraitPose(.baby, .wall, .smile),
                PortraitPose(.baby, .wall, .travel), PortraitPose(.baby, .floor, .travel),
                PortraitPose(.baby, .floor, .lookUp), PortraitPose(.baby, .wall, .lift),
                PortraitPose(.baby, .wall, .sit), PortraitPose(.baby, .wall, .reach),
            ]
            for (col, pose) in poses.enumerated() {
                let photo = try #require(Art.photo(pose, look: look))
                key.insert(photo.key)
                guard let image else { continue }
                let side = CGFloat(n)
                let cell = CGRect(x: CGFloat(col) * side, y: CGFloat(11 - look.id) * side, width: side, height: side)
                image.setFillColor(CGColor(gray: (col + look.id) % 2 == 0 ? 0.90 : 0.96, alpha: 1))
                image.fill(cell)
                image.saveGState()
                let baseline = pose.view == .floor ? 0.5 : (pose.motion == .sit ? 0.36 : 0.16)
                image.translateBy(x: cell.midX, y: cell.minY + side * baseline)
                image.scaleBy(x: side * 0.73, y: side * 0.73)
                image.draw(photo.image, in: photo.rect)
                image.restoreGState()
            }
            #expect(key.count == poses.count, "\(look) \(key)")
        }
        if let image {
            let url = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent(".build/Photo-check.png")
            let file = try #require(
                CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(file, try #require(image.makeImage()), nil)
            #expect(CGImageDestinationFinalize(file))
        }
    }
}
