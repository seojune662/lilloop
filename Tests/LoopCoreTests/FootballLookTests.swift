import CoreGraphics
import Foundation
import ImageIO
import LoopCore
import Testing

@testable import LoopArt

/// Pictures of the football player for whoever works on its look, drawn
/// straight to files. Nothing here opens a window. It runs only when
/// FOOTBALL_LOOK names a folder to write into.
@Suite(.serialized) struct FootballLookTests {
    private func save(_ image: CGImage, _ url: URL) {
        guard let file = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(file, image, nil)
        CGImageDestinationFinalize(file)
    }

    private func sheet(_ figures: [RenderedFigure?], pixels: CGFloat, paper: CGFloat = 0.96,
                       low: CGPoint = CGPoint(x: -0.36, y: -0.06), high: CGPoint = CGPoint(x: 0.36, y: 1.06)) -> CGImage? {
        let cell = CGSize(width: ceil((high.x - low.x) * pixels), height: ceil((high.y - low.y) * pixels))
        let width = Int(cell.width) * figures.count, height = Int(cell.height)
        guard let c = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        c.interpolationQuality = .high
        c.setFillColor(CGColor(gray: paper, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let floor = -low.y * pixels
        c.setFillColor(CGColor(gray: paper - 0.09, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: CGFloat(width), height: floor))
        for (i, figure) in figures.enumerated() {
            guard let figure else { continue }
            let x = CGFloat(i) * cell.width - low.x * pixels
            c.draw(figure.image, in: CGRect(
                x: x + figure.rect.minX * pixels, y: floor + figure.rect.minY * pixels,
                width: figure.rect.width * pixels, height: figure.rect.height * pixels))
        }
        return c.makeImage()
    }

    @Test func pictures() throws {
        guard let folder = ProcessInfo.processInfo.environment["FOOTBALL_LOOK"] else { return }
        let out = URL(fileURLWithPath: folder)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let team = ProcessInfo.processInfo.environment["FOOTBALL_TEAM"] ?? "nfl-ne"
        var kit = SportsKit()
        kit.teamID = team
        kit.away = ProcessInfo.processInfo.environment["FOOTBALL_AWAY"] != nil
        if let tone = ProcessInfo.processInfo.environment["FOOTBALL_TONE"].flatMap(PlayerTone.init(rawValue:)) { kit.tone = tone }
        let size = Int(ProcessInfo.processInfo.environment["FOOTBALL_PIXELS"] ?? "") ?? 568
        func figure(_ degrees: Double, stride: CGFloat = 0.61, pixels: Int? = nil) -> RenderedFigure? {
            var m = LiveMotion()
            m.seconds = 1.3
            m.heading = CGFloat(degrees) * .pi / 180
            m.stride = stride
            return Kinetic.shared.draw(m, actor: .football, stage: .adult, pixels: pixels ?? size, kit: kit)
        }
        let turns: [Double] = [90, 50, 0, -90, 180, 130]
        if let image = sheet(turns.map { figure($0) }, pixels: CGFloat(size)) {
            save(image, out.appendingPathComponent("turn.png"))
        }
        if let image = sheet([90, 50, 0].map { figure($0) }, pixels: CGFloat(size)) {
            save(image, out.appendingPathComponent("front.png"))
        }
        if let image = sheet([-90, 180, 130].map { figure($0) }, pixels: CGFloat(size)) {
            save(image, out.appendingPathComponent("back.png"))
        }
        // A close look at one band of the body: FOOTBALL_CROP="low:high:heading,heading…".
        if let crop = ProcessInfo.processInfo.environment["FOOTBALL_CROP"] {
            let parts = crop.split(separator: ":")
            if parts.count == 3, let low = Double(parts[0]), let high = Double(parts[1]) {
                let headings = parts[2].split(separator: ",").compactMap { Double($0) }
                let px = Int(1500 / max(0.2, high - low) * 0.5)
                if let image = sheet(headings.map { figure($0, pixels: px) }, pixels: CGFloat(px),
                                     low: CGPoint(x: -0.26, y: low), high: CGPoint(x: 0.26, y: high)) {
                    save(image, out.appendingPathComponent("crop.png"))
                }
            }
        }
        // Large, as the home page and the store show him.
        if let image = sheet([90, 50].map { figure($0, pixels: 1100) }, pixels: 1100) {
            save(image, out.appendingPathComponent("big.png"))
        }
        // The head and shoulders, close.
        let close = size * 3
        if let image = sheet([90, 50, 0, -90].map { figure($0, pixels: close) }, pixels: CGFloat(close),
                             low: CGPoint(x: -0.20, y: 0.66), high: CGPoint(x: 0.20, y: 1.04)) {
            save(image, out.appendingPathComponent("head.png"))
        }
        if let image = sheet([90, 0].map { figure($0, pixels: close) }, pixels: CGFloat(close),
                             low: CGPoint(x: -0.22, y: -0.03), high: CGPoint(x: 0.22, y: 0.42)) {
            save(image, out.appendingPathComponent("legs.png"))
        }
        if ProcessInfo.processInfo.environment["FOOTBALL_AUDIT"] != nil {
            // The audit plays every turn through the whole simulation, which
            // overflows a test thread's small stack; give it a main-sized one.
            final class Result: @unchecked Sendable { var code: Int32 = -1 }
            let result = Result(), done = DispatchSemaphore(value: 0)
            let thread = Thread {
                result.code = CastSheet.run(["football", "--audit"])
                done.signal()
            }
            thread.stackSize = 64 << 20
            thread.start()
            done.wait()
            print("audit result:", result.code)
        }
        // Every pose of the rig and every turn, as the cast sheet draws them.
        if ProcessInfo.processInfo.environment["FOOTBALL_SHEETS"] != nil {
            _ = CastSheet.run(["football", "--poses", "--pixels", "300", "--out", out.appendingPathComponent("poses.png").path])
            _ = CastSheet.run(["football", "--frames", "7", "--pixels", "230", "--out", out.appendingPathComponent("turns.png").path])
            for (act, at) in [("flex", "1.8"), ("dance", "4.3"), ("spike", "1.25"), ("breather", "3.9"), ("dance", "1.7")] {
                _ = CastSheet.run(["football", "--act", act, "--at", at, "--pixels", "520",
                                   "--out", out.appendingPathComponent("act-\(act)-\(at).png").path])
            }
        }
        // As small as it is on a desktop.
        if let image = sheet(turns.map { figure($0, pixels: 180) }, pixels: 180) {
            save(image, out.appendingPathComponent("small.png"))
        }
    }
}
