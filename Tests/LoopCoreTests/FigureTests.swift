import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import Testing
import LoopCore
import LoopArt

@Suite struct FigureTests {
    @Test func metalPreview() throws {
        #expect(Studio.shared.available)
        let env = ProcessInfo.processInfo.environment
        let sample = env["SCULPT"] ?? ""
        let poses: [PortraitPose] = [
            .init(), .init(.baby, .wall, .lift, tick: 4), .init(.baby, .wall, .travel, tick: 5),
            .init(.baby, .floor, .travel, tick: 3), .init(.baby, .floor, .still), .init(.baby, .wall, .reach),
            .init(.baby, .wall, .delighted), .init(.baby, .wall, .sit),
        ]
        func save(_ pose: PortraitPose, _ look: Look, _ filename: String) throws {
            let size = Int(env["SIZE"] ?? "") ?? (sample.isEmpty ? 240 : 680)
            let img = try #require(Studio.shared.draw(pose, features: Features.preset(look), pixels: size))
            #expect(img.rect.width > 0.12 && img.rect.height > 0.12)
            #expect(!img.opaque(u: -0.05, v: 1))
            if sample.isEmpty { return }
            let url = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(
                ".build/Sculpt/\(filename).png")
            let dest = try #require(
                CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(dest, img.image, nil)
            #expect(CGImageDestinationFinalize(dest))
        }
        if sample == "faces" {
            for look in Look.allCases { try save(.init(), look, "face\(look.id)") }
        } else if sample == "years" {
            for stage in Stage.allCases {
                for (n, pose) in [
                    PortraitPose(stage), PortraitPose(stage, .wall, .travel, tick: 6),
                    PortraitPose(stage, .floor, .travel, tick: 5), PortraitPose(stage, .wall, .lift, tick: 15),
                    PortraitPose(stage, .wall, .reach), PortraitPose(stage, .floor, .lookUp),
                ].enumerated() {
                    try save(pose, .fifth, "age\(stage.id)_\(n)")
                }
            }
        } else {
            for (i, pose) in poses.enumerated() {
                try save(pose, Look(rawValue: Int(env["LOOK"] ?? "6") ?? 6) ?? .first, "p\(i)")
            }
        }
    }
}
