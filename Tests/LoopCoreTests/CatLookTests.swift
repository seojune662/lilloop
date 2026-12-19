import CoreGraphics
import Foundation
import ImageIO
import LoopCore
import Testing

@testable import LoopArt

/// Pictures of a cat for whoever works on its look and its gait, drawn
/// straight to files. Nothing here opens a window. It runs only when
/// CAT_LOOK names a folder to write into; CAT_ACTOR picks the cat (tabby).
@Suite(.serialized) struct CatLookTests {
    private func save(_ image: CGImage, _ url: URL) {
        guard let file = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(file, image, nil)
        CGImageDestinationFinalize(file)
    }

    /// Figures side by side on one floor; `columns` wraps them into rows.
    private func sheet(_ figures: [RenderedFigure?], pixels: CGFloat, columns: Int? = nil, paper: CGFloat = 0.95,
                       low: CGPoint = CGPoint(x: -0.62, y: -0.06), high: CGPoint = CGPoint(x: 0.62, y: 0.86)) -> CGImage? {
        let cell = CGSize(width: ceil((high.x - low.x) * pixels), height: ceil((high.y - low.y) * pixels))
        let across = max(1, min(columns ?? figures.count, figures.count))
        let down = (figures.count + across - 1) / across
        let width = Int(cell.width) * across, height = Int(cell.height) * down
        guard width > 0, height > 0, let c = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        c.interpolationQuality = .high
        c.setFillColor(CGColor(gray: paper, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: width, height: height))
        for (i, figure) in figures.enumerated() {
            let col = i % across, row = down - 1 - i / across
            let floor = CGFloat(row) * cell.height - low.y * pixels
            c.setFillColor(CGColor(gray: paper - 0.08, alpha: 1))
            c.fill(CGRect(x: CGFloat(col) * cell.width, y: CGFloat(row) * cell.height, width: cell.width, height: -low.y * pixels))
            c.setStrokeColor(CGColor(gray: paper - 0.2, alpha: 1))
            c.stroke(CGRect(x: CGFloat(col) * cell.width, y: CGFloat(row) * cell.height, width: cell.width, height: cell.height))
            guard let figure else { continue }
            let x = CGFloat(col) * cell.width - low.x * pixels
            c.draw(figure.image, in: CGRect(
                x: x + figure.rect.minX * pixels, y: floor + figure.rect.minY * pixels,
                width: figure.rect.width * pixels, height: figure.rect.height * pixels))
        }
        return c.makeImage()
    }

    @Test func pictures() throws {
        let env = ProcessInfo.processInfo.environment
        guard let folder = env["CAT_LOOK"] else { return }
        let out = URL(fileURLWithPath: folder)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let actor = env["CAT_ACTOR"].flatMap(DesktopActor.init(rawValue:)) ?? .tabby
        let size = Int(env["CAT_PIXELS"] ?? "") ?? 420
        func draw(_ m: LiveMotion, _ pixels: Int? = nil) -> RenderedFigure? {
            Kinetic.shared.draw(m, actor: actor, stage: .adult, pixels: pixels ?? size)
        }
        func standing(_ degrees: Double, at seconds: CGFloat = 1.3) -> LiveMotion {
            var m = LiveMotion()
            m.seconds = seconds
            m.heading = CGFloat(degrees) * .pi / 180
            return m
        }
        func moving(_ speed: CGFloat, _ part: CGFloat) -> LiveMotion {
            var m = LiveMotion()
            m.seconds = 1 + part
            m.pace = 1; m.speed = speed; m.stride = part; m.lean = speed * 0.12
            return m
        }
        // A close look: CAT_CROP="x0:y0:x1:y1:pixels:heading,heading…".
        if let crop = env["CAT_CROP"] {
            let parts = crop.split(separator: ":").map(String.init)
            if parts.count == 6, let x0 = Double(parts[0]), let y0 = Double(parts[1]), let x1 = Double(parts[2]),
               let y1 = Double(parts[3]), let px = Int(parts[4]) {
                let headings = parts[5].split(separator: ",").compactMap { Double($0) }
                if let image = sheet(headings.map { draw(standing($0), px) }, pixels: CGFloat(px),
                                     low: CGPoint(x: x0, y: y0), high: CGPoint(x: x1, y: y1)) {
                    save(image, out.appendingPathComponent("crop.png"))
                }
            }
            if env["CAT_ONLY_CROP"] != nil { return }
        }
        // One picture per view, for measuring: CAT_SINGLES=1.
        if env["CAT_SINGLES"] != nil {
            func single(_ name: String, _ m: LiveMotion) {
                if let image = sheet([draw(m, 900)], pixels: 900) {
                    save(image, out.appendingPathComponent("single-\(name).png"))
                }
            }
            for degrees in [0.0, 20, 45, 70, 90, 135, 180] { single("view\(Int(degrees))", standing(degrees)) }
            for (i, part) in [0.0, 0.25, 0.5, 0.75].enumerated() { single("walk\(i)", moving(0.8, CGFloat(part))) }
            var sit = standing(0); sit.sit = 1; single("sit0", sit)
            var sitFront = standing(70); sitFront.sit = 1; single("sit70", sitFront)
            if env["CAT_ONLY_SINGLES"] != nil { return }
        }
        let turns: [Double] = [0, 30, 60, 90, 135, 180]
        if let image = sheet(turns.map { draw(standing($0)) }, pixels: CGFloat(size), columns: 3) {
            save(image, out.appendingPathComponent("turn.png"))
        }
        // Large, as the home page and the store show it.
        if let image = sheet([0, 45].map { draw(standing($0), 900) }, pixels: 900) {
            save(image, out.appendingPathComponent("big.png"))
        }
        // The head, close: side, three quarters, front.
        let close = size * 3
        if let image = sheet([0, 45, 90].map { draw(standing($0), close) }, pixels: CGFloat(close),
                             low: CGPoint(x: -0.05, y: 0.32), high: CGPoint(x: 0.50, y: 0.80)) {
            save(image, out.appendingPathComponent("head.png"))
        }
        // Gaits: twelve phases of a stride each.
        for (name, speed) in [("walk", CGFloat(0.8)), ("trot", CGFloat(1.5)), ("run", CGFloat(2.4))] {
            let frames = (0..<12).map { draw(moving(speed, CGFloat($0) / 12), 300) }
            if let image = sheet(frames, pixels: 300, columns: 6) {
                save(image, out.appendingPathComponent("\(name).png"))
            }
        }
        // Idle over a few seconds: breathing, tail, ears, blinks.
        let idle = (0..<12).map { draw(standing(20, at: 1 + CGFloat($0) * 0.45), 300) }
        if let image = sheet(idle, pixels: 300, columns: 6) {
            save(image, out.appendingPathComponent("idle.png"))
        }
        var specials = [LiveMotion]()
        var sit = standing(0); sit.sit = 1; specials.append(sit)
        var sitFront = standing(70); sitFront.sit = 1; specials.append(sitFront)
        var crouch = standing(0); crouch.load = 0.9; specials.append(crouch)
        var up = standing(0); up.air = 1; up.vertical = 2; up.speed = 1.4; specials.append(up)
        var down = standing(0); down.air = 1; down.vertical = -2.4; down.speed = 1.4; specials.append(down)
        var touch = standing(0); touch.touch = 1; touch.touchAt = CGPoint(x: 0.42, y: 0.5); specials.append(touch)
        if let image = sheet(specials.map { draw($0, 300) }, pixels: 300, columns: 3) {
            save(image, out.appendingPathComponent("other.png"))
        }
        // As small as it is on a desktop.
        if let image = sheet(turns.map { draw(standing($0), 140) }, pixels: 140) {
            save(image, out.appendingPathComponent("small.png"))
        }
        // One moment of a turn, large: CAT_ACTS="flop:2.33,wash:2.8".
        for item in (env["CAT_ACTS"] ?? "").split(separator: ",") {
            let parts = item.split(separator: ":").map(String.init)
            guard parts.count == 2 else { continue }
            // CAT_LEFT plays it walking to the left.
            let left = env["CAT_LEFT"] != nil
            _ = CastSheet.run([actor.rawValue, "--act", parts[0], "--at", parts[1], "--pixels", "520",
                               "--out", out.appendingPathComponent("act-\(parts[0])-\(parts[1])\(left ? "-left" : "").png").path]
                              + (left ? ["--left"] : []))
        }
        if env["CAT_SHEETS"] != nil {
            _ = CastSheet.run([actor.rawValue, "--frames", "7", "--pixels", "200",
                               "--out", out.appendingPathComponent("antics.png").path])
        }
        if env["CAT_AUDIT"] != nil {
            final class Result: @unchecked Sendable { var code: Int32 = -1 }
            let result = Result(), done = DispatchSemaphore(value: 0)
            let thread = Thread {
                result.code = CastSheet.run([actor.rawValue, "--audit"])
                done.signal()
            }
            thread.stackSize = 64 << 20
            thread.start()
            done.wait()
            print("audit result:", result.code)
        }
    }
}
