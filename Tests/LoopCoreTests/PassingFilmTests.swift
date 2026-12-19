import CoreGraphics
import Foundation
import ImageIO
import LoopCore
import Testing

@testable import LoopArt

/// Strips of the passing game for whoever works on it, drawn straight to
/// files: three players and the ball where the game has them, posed by the
/// real rig. Nothing here opens a window. It runs only when PASS_FILM names
/// a folder to write into.
///
///     PASS_FILM=<dir> swift test --filter PassingFilmTests
///     PASS_SECONDS=12 PASS_RATE=3 PASS_SEED=7
@Suite(.serialized) struct PassingFilmTests {
    static let screen = CGRect(x: 0, y: 80, width: 1512, height: 860)

    private func save(_ image: CGImage, _ url: URL) {
        guard let file = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(file, image, nil)
        CGImageDestinationFinalize(file)
    }

    private func kits(_ actor: DesktopActor) -> [SportsKit] {
        var main = SportsKit()
        main.teamID = actor == .football ? "nfl-lar" : "soccer-kor"
        var a = main, b = main
        a.number = 7; a.tone = .deep; a.hair = .curls
        b.number = 10; b.tone = .porcelain; b.hair = .tied
        return [main, a, b]
    }

    /// One frame: the band of the screen above the floor, `scale` points to a pixel.
    private func draw(_ game: PassingGame, actor: DesktopActor, kits: [Kinetic.Prepared], into c: CGContext,
                      at origin: CGPoint, band: CGRect, scale: CGFloat, caption: String) {
        let h = game.height
        c.saveGState()
        c.translateBy(x: origin.x, y: origin.y)
        c.clip(to: CGRect(x: 0, y: 0, width: band.width * scale, height: band.height * scale))
        c.setFillColor(CGColor(gray: 0.95, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: band.width * scale, height: band.height * scale))
        let floorY = (Self.screen.minY + 6 - band.minY) * scale
        c.setFillColor(CGColor(gray: 0.84, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: band.width * scale, height: floorY))
        func project(_ p: CGPoint) -> CGPoint { CGPoint(x: (p.x - band.minX) * scale, y: (p.y - band.minY) * scale) }
        for v in game.views where v.shown {
            guard let figure = kits[v.index].draw(v.motion, pixels: Int(h * scale * 2)) else { continue }
            let foot = project(v.foot)
            let r = figure.rect
            c.draw(figure.image, in: CGRect(x: foot.x + r.minX * h * scale, y: foot.y + r.minY * h * scale,
                                            width: r.width * h * scale, height: r.height * h * scale))
            let label = "\(v.index)" as NSString
            _ = label
            c.setFillColor(v.index == 0 ? CGColor(srgbRed: 0.1, green: 0.5, blue: 1, alpha: 1) : CGColor(gray: 0.3, alpha: 1))
            c.fill(CGRect(x: foot.x - 2, y: foot.y - 6, width: 4, height: 4))
        }
        if let b = game.looseBall {
            let p = project(b.center)
            let r = b.radius * scale
            c.saveGState()
            c.translateBy(x: p.x, y: p.y)
            c.rotate(by: b.angle)
            if b.toy == .football {
                c.setFillColor(CGColor(srgbRed: 0.55, green: 0.27, blue: 0.12, alpha: 1))
                c.fillEllipse(in: CGRect(x: -r * 1.66, y: -r, width: r * 3.32, height: 2 * r))
            } else {
                c.setFillColor(CGColor(gray: 1, alpha: 1))
                c.setStrokeColor(CGColor(gray: 0, alpha: 1))
                c.setLineWidth(1)
                c.fillEllipse(in: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r))
                c.strokeEllipse(in: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r))
                c.setFillColor(CGColor(gray: 0, alpha: 1))
                c.fillEllipse(in: CGRect(x: -r * 0.35, y: -r * 0.35, width: r * 0.7, height: r * 0.7))
            }
            c.restoreGState()
        }
        if let line = game.aimLine(gap: 10, phase: 0) {
            c.setFillColor(CGColor(srgbRed: 1, green: 0.5, blue: 0, alpha: 1))
            for d in line.dots { let p = project(d); c.fillEllipse(in: CGRect(x: p.x - 1.5, y: p.y - 1.5, width: 3, height: 3)) }
        }
        c.restoreGState()
        _ = caption
    }

    private func strip(_ actor: DesktopActor, seconds: Double, rate: Double, seed: UInt64, name: String, out: URL,
                       script: ((inout PassingGame, Double) -> Void)? = nil) {
        var game = PassingGame(actor: actor, field: Self.screen, height: 132, main: CGPoint(x: 700, y: 86),
                               numbers: [11, 7, 10], seed: seed)
        // Held here: the shared cache is too small for three football bodies at once.
        let kits = kits(actor).compactMap { Kinetic.shared.load(actor, stage: .adult, look: .first, kit: $0) }
        let scale: CGFloat = 0.5
        let band = CGRect(x: Self.screen.minX, y: Self.screen.minY - 10, width: Self.screen.width, height: 132 * 2.9)
        let frames = Int(seconds * rate)
        let columns = 2
        let cell = CGSize(width: band.width * scale, height: band.height * scale)
        let rows = (frames + columns - 1) / columns
        let width = Int(cell.width) * columns + 8, height = Int(cell.height + 4) * rows
        guard let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        c.setFillColor(CGColor(gray: 1, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: width, height: height))
        var log: [String] = []
        var t = 0.0
        for f in 0..<frames {
            let until = Double(f) / rate
            while t < until {
                game.advance(by: 1.0 / 120)
                t += 1.0 / 120
                script?(&game, t)
            }
            let row = f / columns, col = f % columns
            let origin = CGPoint(x: CGFloat(col) * (cell.width + 8), y: CGFloat(height) - CGFloat(row + 1) * (cell.height + 4))
            draw(game, actor: actor, kits: kits, into: c, at: origin, band: band, scale: scale, caption: "")
            log.append(String(format: "%5.2f  %@   %@", t, game.status, game.debugLine))
        }
        if let image = c.makeImage() { save(image, out.appendingPathComponent("\(name).png")) }
        try? (log.joined(separator: "\n") + "\npasses \(game.passes) catches \(game.catches) pickups \(game.pickups)\n")
            .write(to: out.appendingPathComponent("\(name).txt"), atomically: true, encoding: .utf8)
    }

    /// A close look at one stretch, around whoever has to do with the ball.
    private func close(_ actor: DesktopActor, from: Double, seconds: Double, rate: Double, seed: UInt64, name: String, out: URL) {
        var game = PassingGame(actor: actor, field: Self.screen, height: 132, main: CGPoint(x: 700, y: 86),
                               numbers: [11, 7, 10], seed: seed)
        let kits = kits(actor).compactMap { Kinetic.shared.load(actor, stage: .adult, look: .first, kit: $0) }
        var t = 0.0
        while t < from { game.advance(by: 1.0 / 120); t += 1.0 / 120 }
        let frames = Int(seconds * rate)
        let scale: CGFloat = 1
        let span: CGFloat = 132 * 5.5
        let cell = CGSize(width: span * scale, height: 132 * 2.6 * scale)
        let columns = 4
        let rows = (frames + columns - 1) / columns
        let width = Int(cell.width + 6) * columns, height = Int(cell.height + 6) * rows
        guard let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        c.setFillColor(CGColor(gray: 1, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: width, height: height))
        // Follow the ball, held or loose.
        for f in 0..<frames {
            let until = from + Double(f) / rate
            while t < until { game.advance(by: 1.0 / 120); t += 1.0 / 120 }
            let focus: CGFloat
            if let b = game.looseBall { focus = b.center.x } else if let i = game.holder { focus = game.views[i].foot.x } else { focus = 700 }
            let band = CGRect(x: focus - span / 2, y: Self.screen.minY - 10, width: span, height: 132 * 2.6)
            let row = f / columns, col = f % columns
            let origin = CGPoint(x: CGFloat(col) * (cell.width + 6), y: CGFloat(height) - CGFloat(row + 1) * (cell.height + 6))
            draw(game, actor: actor, kits: kits, into: c, at: origin, band: band, scale: scale, caption: "")
        }
        if let image = c.makeImage() { save(image, out.appendingPathComponent("\(name).png")) }
    }

    @Test func film() throws {
        let env = ProcessInfo.processInfo.environment
        guard let folder = env["PASS_FILM"] else { return }
        let out = URL(fileURLWithPath: folder)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let seconds = Double(env["PASS_SECONDS"] ?? "") ?? 12
        let rate = Double(env["PASS_RATE"] ?? "") ?? 3
        let seed = UInt64(env["PASS_SEED"] ?? "") ?? 7
        for actor in [DesktopActor.football, .soccer] {
            strip(actor, seconds: seconds, rate: rate, seed: seed, name: "\(actor.rawValue)-strip", out: out)
            if let from = env["PASS_CLOSE"].flatMap(Double.init) {
                close(actor, from: from, seconds: Double(env["PASS_CLOSE_SECONDS"] ?? "") ?? 2.4, rate: 10, seed: seed,
                      name: "\(actor.rawValue)-close", out: out)
            }
        }
    }
}
