import CoreGraphics
import Foundation
import ImageIO
import LoopCore
import Testing

@testable import LoopArt

/// Pictures of the soccer player beside the football player, drawn straight
/// to files for whoever works on either look. Nothing here opens a window.
/// It runs only when PITCH_LOOK names a folder to write into.
///
///     PITCH_LOOK=<dir> swift test --filter PitchLookTests
///     PITCH_TEAM=soccer-bra PITCH_AWAY=1 PITCH_TONE=deep PITCH_SHEETS=1
@Suite(.serialized) struct PitchLookTests {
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
        let env = ProcessInfo.processInfo.environment
        guard let folder = env["PITCH_LOOK"] else { return }
        let out = URL(fileURLWithPath: folder)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        var kit = SportsKit()
        kit.teamID = env["PITCH_TEAM"] ?? "soccer-kor"
        kit.away = env["PITCH_AWAY"] != nil
        if let tone = env["PITCH_TONE"].flatMap(PlayerTone.init(rawValue:)) { kit.tone = tone }
        if let number = env["PITCH_NUMBER"].flatMap(Int.init) { kit.number = number }
        var gridiron = SportsKit()
        gridiron.teamID = "nfl-lar"
        gridiron.tone = kit.tone
        let size = Int(env["PITCH_PIXELS"] ?? "") ?? 568
        func figure(_ actor: DesktopActor, _ degrees: Double, stride: CGFloat = 0.61, pixels: Int? = nil) -> RenderedFigure? {
            var m = LiveMotion()
            m.seconds = 1.3
            m.heading = CGFloat(degrees) * .pi / 180
            m.stride = stride
            return Kinetic.shared.draw(m, actor: actor, stage: .adult, pixels: pixels ?? size,
                                       kit: actor == .soccer ? kit : gridiron)
        }
        let turns: [Double] = [90, 50, 0, -90, 180, 130]
        if let image = sheet(turns.map { figure(.soccer, $0) }, pixels: CGFloat(size)) {
            save(image, out.appendingPathComponent("turn.png"))
        }
        // The two players side by side at the same headings.
        let pair: [Double] = [90, 50, 0]
        if let image = sheet(pair.flatMap { [figure(.soccer, $0), figure(.football, $0)] }, pixels: CGFloat(size)) {
            save(image, out.appendingPathComponent("pair.png"))
        }
        if let image = sheet([90, 50].map { figure(.soccer, $0, pixels: 1100) }, pixels: 1100) {
            save(image, out.appendingPathComponent("big.png"))
        }
        let close = size * 3
        if let image = sheet([90, 50, 0, -90].map { figure(.soccer, $0, pixels: close) }, pixels: CGFloat(close),
                             low: CGPoint(x: -0.20, y: 0.66), high: CGPoint(x: 0.20, y: 1.04)) {
            save(image, out.appendingPathComponent("head.png"))
        }
        if let image = sheet([90, 50, 0].map { figure(.soccer, $0, pixels: close) }, pixels: CGFloat(close),
                             low: CGPoint(x: -0.22, y: -0.03), high: CGPoint(x: 0.22, y: 0.52)) {
            save(image, out.appendingPathComponent("legs.png"))
        }
        if let image = sheet(turns.map { figure(.soccer, $0, pixels: 180) }, pixels: 180) {
            save(image, out.appendingPathComponent("small.png"))
        }
        // A close look at one band of the body: PITCH_CROP="low:high:heading,heading…".
        if let crop = env["PITCH_CROP"] {
            let parts = crop.split(separator: ":")
            if parts.count == 3, let low = Double(parts[0]), let high = Double(parts[1]) {
                let headings = parts[2].split(separator: ",").compactMap { Double($0) }
                let px = Int(1500 / max(0.2, high - low) * 0.5)
                if let image = sheet(headings.map { figure(.soccer, $0, pixels: px) }, pixels: CGFloat(px),
                                     low: CGPoint(x: -0.26, y: low), high: CGPoint(x: 0.26, y: high)) {
                    save(image, out.appendingPathComponent("crop.png"))
                }
            }
        }
        if env["PITCH_AUDIT"] != nil {
            print("audit result:", CastSheet.run(["soccer", "--audit"]))
        }
        if env["PITCH_SHEETS"] != nil {
            _ = CastSheet.run(["soccer", "--poses", "--pixels", "300", "--out", out.appendingPathComponent("poses.png").path])
            _ = CastSheet.run(["soccer", "--frames", "7", "--pixels", "230", "--out", out.appendingPathComponent("turns.png").path])
        }
    }
}
