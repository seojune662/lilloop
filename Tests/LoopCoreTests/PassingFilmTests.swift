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
///     PASS_MATES=2 (teammates; the game starts with one)
///     PASS_WINDOWS=1 (two windows, the player's own character on one of them)
@Suite(.serialized) struct PassingFilmTests {
    static let screen = CGRect(x: 0, y: 80, width: 1512, height: 860)

    private func save(_ image: CGImage, _ url: URL) {
        guard let file = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(file, image, nil)
        CGImageDestinationFinalize(file)
    }

    private func kits(_ actor: DesktopActor, mates: Int) -> [SportsKit] {
        var main = SportsKit()
        main.teamID = actor == .football ? "nfl-lar" : "soccer-kor"
        return [main] + PassingGame.teammateKits(main: main, count: mates)
    }

    /// The windows of the PASS_WINDOWS film, and where the own character stands.
    static let windows = [
        Landmarks(window: CGRect(x: 260, y: 230, width: 520, height: 240), source: 4242, number: 7),
        Landmarks(window: CGRect(x: 980, y: 330, width: 420, height: 260), source: 4243, number: 8),
    ]

    /// One frame: the band of the screen above the floor, `scale` points to a pixel.
    private func draw(_ game: PassingGame, actor: DesktopActor, kits: [Kinetic.Prepared], into c: CGContext,
                      at origin: CGPoint, band: CGRect, scale: CGFloat, caption: String, windows: [Landmarks] = []) {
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
        for map in windows {
            let a = project(CGPoint(x: map.window.minX, y: map.window.minY))
            let b = project(CGPoint(x: map.window.maxX, y: map.window.maxY))
            c.setFillColor(CGColor(gray: 0.88, alpha: 1))
            c.fill(CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y))
            c.setFillColor(CGColor(gray: 0.55, alpha: 1))
            c.fill(CGRect(x: a.x, y: b.y - 2, width: b.x - a.x, height: 2))
        }
        for v in game.views where v.shown {
            // The shadow on whatever it stands on, or is over.
            let p = project(CGPoint(x: v.foot.x, y: v.ground))
            c.setFillColor(CGColor(gray: 0, alpha: v.airborne ? 0.12 : 0.22))
            c.fillEllipse(in: CGRect(x: p.x - 0.22 * h * scale, y: p.y - 0.03 * h * scale, width: 0.44 * h * scale, height: 0.06 * h * scale))
        }
        for v in game.views where v.shown {
            guard kits.indices.contains(v.index), let figure = kits[v.index].draw(v.motion, pixels: Int(h * scale * 2)) else { continue }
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

    private func start(_ actor: DesktopActor, seed: UInt64, mates: Int, windows: Bool) -> PassingGame {
        let maps = windows ? Self.windows : []
        let main = windows ? CGPoint(x: 520, y: Self.windows[0].window.maxY) : CGPoint(x: 700, y: 86)
        let seat = windows ? Perch(frame: Self.windows[0].window, map: Self.windows[0], x: 520) : nil
        let numbers = kits(actor, mates: mates).map(\.number)
        return PassingGame(actor: actor, field: Self.screen, height: 132, main: main, seat: seat, maps: maps,
                           numbers: numbers, teammates: mates, seed: seed)
    }

    private func strip(_ actor: DesktopActor, seconds: Double, rate: Double, seed: UInt64, name: String, out: URL,
                       mates: Int, windows: Bool, script: ((inout PassingGame, Double) -> Void)? = nil) {
        var game = start(actor, seed: seed, mates: mates, windows: windows)
        // Held here: the shared cache is too small for three football bodies at once.
        let kits = kits(actor, mates: mates).compactMap { Kinetic.shared.load(actor, stage: .adult, look: .first, kit: $0) }
        let scale: CGFloat = 0.5
        let band = windows ? CGRect(x: Self.screen.minX, y: Self.screen.minY - 10, width: Self.screen.width, height: 132 * 5.4)
            : CGRect(x: Self.screen.minX, y: Self.screen.minY - 10, width: Self.screen.width, height: 132 * 2.9)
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
            draw(game, actor: actor, kits: kits, into: c, at: origin, band: band, scale: scale, caption: "",
                 windows: windows ? Self.windows : [])
            log.append(String(format: "%5.2f  %@   %@", t, game.status, game.debugLine))
        }
        if let image = c.makeImage() { save(image, out.appendingPathComponent("\(name).png")) }
        try? (log.joined(separator: "\n") + "\npasses \(game.passes) catches \(game.catches) pickups \(game.pickups)\n")
            .write(to: out.appendingPathComponent("\(name).txt"), atomically: true, encoding: .utf8)
    }

    /// A close look at one stretch, around whoever has to do with the ball.
    private func close(_ actor: DesktopActor, from: Double, seconds: Double, rate: Double, seed: UInt64, name: String, out: URL,
                       mates: Int, windows: Bool) {
        var game = start(actor, seed: seed, mates: mates, windows: windows)
        let kits = kits(actor, mates: mates).compactMap { Kinetic.shared.load(actor, stage: .adult, look: .first, kit: $0) }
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
            var bottom = Self.screen.minY - 10
            if let b = game.looseBall { bottom = max(bottom, b.center.y - 132 * 1.3) }
            else if let i = game.holder { bottom = max(bottom, game.views[i].foot.y - 132 * 0.6) }
            let band = CGRect(x: focus - span / 2, y: bottom, width: span, height: 132 * 2.6)
            let row = f / columns, col = f % columns
            let origin = CGPoint(x: CGFloat(col) * (cell.width + 6), y: CGFloat(height) - CGFloat(row + 1) * (cell.height + 6))
            draw(game, actor: actor, kits: kits, into: c, at: origin, band: band, scale: scale, caption: "",
                 windows: windows ? Self.windows : [])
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
        let mates = Int(env["PASS_MATES"] ?? "") ?? 1
        let windows = env["PASS_WINDOWS"] == "1"
        // PASS_HOLD=1: the pointer picks teammate 1 up after four seconds and holds it up there.
        var hold: ((inout PassingGame, Double) -> Void)?
        if env["PASS_HOLD"] == "1" {
            var grip: CGPoint?
            hold = { game, t in
                guard t >= 4 else { return }
                if grip == nil, game.views.count > 1 {
                    let v = game.views[1]
                    let at = CGPoint(x: v.foot.x, y: v.foot.y + 0.6 * 132)
                    if game.grabPlayer(1, at: at) { grip = at }
                }
                if let start = grip {
                    let lift = CGFloat(min(1, (t - 4) / 0.6))
                    game.movePlayer(to: CGPoint(x: start.x, y: start.y + lift * 1.3 * 132 + 8 * sin(CGFloat(t) * 2)))
                }
            }
        }
        for actor in [DesktopActor.football, .soccer] {
            strip(actor, seconds: seconds, rate: rate, seed: seed, name: "\(actor.rawValue)-strip", out: out,
                  mates: mates, windows: windows, script: hold)
            if let from = env["PASS_CLOSE"].flatMap(Double.init) {
                close(actor, from: from, seconds: Double(env["PASS_CLOSE_SECONDS"] ?? "") ?? 2.4, rate: 10, seed: seed,
                      name: "\(actor.rawValue)-close", out: out, mates: mates, windows: windows)
            }
        }
    }
}
