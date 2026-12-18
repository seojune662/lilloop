#if DEBUG
import CoreGraphics
import Foundation
import ImageIO
import LoopArt
import LoopCore

/// `LilLoop --throw-sheet [--out <folder>] [--left]`: pictures of the pass
/// aimed by hand, drawn straight into files.
///
/// Nothing here opens a window, starts the application or reads a save:
/// the simulation is stepped by itself and the figure and the ball are
/// drawn off screen, so it can run while someone is using the desktop.
/// `--check-throw` is the one that goes through the real controller and
/// panel. This one only shows how the throw, the flight and the bounce look.
@MainActor enum ThrowSheet {
    static func handles(_ arguments: [String]) -> Bool {
        guard arguments.dropFirst().first == "--throw-sheet" else { return false }
        exit(run(arguments))
    }

    private static let colors = CGColorSpace(name: CGColorSpace.sRGB)!
    private static let height: CGFloat = 145

    private static func canvas(_ width: Int, _ height: Int, paper: CGFloat = 0.92) -> CGContext? {
        guard
            let c = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: colors,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        c.interpolationQuality = .high
        c.setFillColor(CGColor(gray: paper, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return c
    }

    private static func save(_ image: CGImage?, _ file: URL) -> Bool {
        guard let image, let out = CGImageDestinationCreateWithURL(file as CFURL, "public.png" as CFString, 1, nil)
        else { return false }
        CGImageDestinationAddImage(out, image, nil)
        return CGImageDestinationFinalize(out)
    }

    /// One moment, as the desktop would show it through `camera`.
    private static func draw(
        _ sample: LiveSample, before: CGPoint?, on c: CGContext, camera: CGRect, scale: CGFloat, floor: CGFloat,
        figure: Bool = true, smear: Bool = true
    ) {
        c.setFillColor(CGColor(gray: 0.62, alpha: 1))
        c.fill(CGRect(x: 0, y: (floor - camera.minY) * scale - 1, width: camera.width * scale, height: 1))
        if figure,
            let body = Kinetic.shared.draw(
                sample.motion, actor: .football, pixels: Int((sample.height * scale).rounded()))
        {
            let unit = sample.height * scale
            c.draw(
                body.image,
                in: CGRect(
                    x: (sample.foot.x - camera.minX) * scale + body.rect.minX * unit,
                    y: (sample.foot.y - camera.minY) * scale + body.rect.minY * unit, width: body.rect.width * unit,
                    height: body.rect.height * unit))
        }
        guard let ball = sample.ball else { return }
        // Body lengths to points, as `FootballShot.show` has it.
        let unit = ball.radius / FootballShot.Ball.wide
        guard
            let picture = FootballShot.paint(
                angle: ball.angle, roll: -ball.roll, pixels: max(24, Int((unit * scale).rounded())))
        else { return }
        let side = CGFloat(picture.width)
        func place(_ at: CGPoint, _ opacity: CGFloat) {
            c.setAlpha(opacity * ball.opacity)
            c.draw(
                picture,
                in: CGRect(
                    x: (at.x - camera.minX) * scale - side / 2, y: (at.y - camera.minY) * scale - side / 2, width: side,
                    height: side))
            c.setAlpha(1)
        }
        if smear, let before {
            // What `FootballShot` leaves behind a fast ball: a ninetieth of
            // a second of its way, in two fainter pictures.
            let step = CGFloat(PlaySimulation.step)
            let trail = CGPoint(x: (ball.center.x - before.x) / step / 90, y: (ball.center.y - before.y) / step / 90)
            let long = hypot(trail.x, trail.y)
            if long > 0.6 * FootballShot.Ball.half * unit, long < 4 * unit {
                place(CGPoint(x: ball.center.x - trail.x, y: ball.center.y - trail.y), 0.17)
                place(CGPoint(x: ball.center.x - trail.x / 2, y: ball.center.y - trail.y / 2), 0.36)
            }
        }
        place(ball.center, 1)
    }

    private static func run(_ arguments: [String]) -> Int32 {
        guard Kinetic.shared.available else {
            print("No Metal device to draw with.")
            return 1
        }
        var folder = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent(".build/Review/ThrowSheet")
        if let at = arguments.firstIndex(of: "--out"), at + 1 < arguments.count {
            folder = URL(fileURLWithPath: arguments[at + 1])
        }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let left = arguments.contains("--left")
        let yard = Playground(visible: CGRect(x: 0, y: 0, width: 2400, height: 760), height: height)
        let floor = yard.limits.minY
        let step = PlaySimulation.step
        // Three passes: a long high one, a flat hard one, and a short lob.
        let passes: [(name: String, to: CGPoint)] = [
            ("high", CGPoint(x: 560, y: 330)), ("flat", CGPoint(x: 620, y: 110)), ("lob", CGPoint(x: 210, y: 250)),
        ]
        var written = [String]()
        for pass in passes {
            var sim = PlaySimulation(
                in: Terrain(yard: yard, maps: []), from: CGPoint(x: left ? 1950 : 450, y: floor), actor: .football,
                right: !left, seed: 11)
            for _ in 0..<90 { sim.advance(by: step) }
            guard sim.takeAim() else {
                print("\(pass.name): it would not take aim")
                return 1
            }
            let stood = sim.sample.foot
            sim.aimPass(at: CGPoint(x: stood.x + (left ? -1 : 1) * pass.to.x, y: stood.y + pass.to.y))

            // The throw itself, large: from the ball coming up to the arm
            // having followed through.
            var frames = [CGImage]()
            let close = CGRect(x: stood.x - 170, y: floor - 14, width: 340, height: 250)
            func shoot(_ sample: LiveSample, before: CGPoint?) {
                guard let c = canvas(Int(close.width * 2), Int(close.height * 2)) else { return }
                draw(sample, before: before, on: c, camera: close, scale: 2, floor: floor)
                if let image = c.makeImage() { frames.append(image) }
            }
            for n in 0..<84 {
                sim.advance(by: step)
                if n % 12 == 11 { shoot(sim.sample, before: nil) }
            }
            guard sim.letFly() else {
                print("\(pass.name): it would not throw")
                return 1
            }
            // The same throw, once for these pictures and once more to
            // find where it comes down.
            var near = sim
            for n in 0..<96 {
                let before = near.sample.ball?.center
                near.advance(by: step)
                if n % 6 == 5 { shoot(near.sample, before: before) }
            }
            if save(strip(frames, columns: 6), folder.appendingPathComponent("\(pass.name)-1-throw.png")) {
                written.append("\(pass.name)-1-throw")
            }
            var probe = sim, down = stood.x
            for _ in 0..<600 {
                probe.advance(by: step)
                if let ball = probe.sample.ball, ball.grounded {
                    down = ball.center.x
                    break
                }
            }

            // The whole flight and what the ball does when it comes down,
            // thirty times a second on one picture, until he has it. And
            // the ground where it lands, large, sixty times a second.
            let wide = CGRect(x: 0, y: floor - 20, width: yard.visible.width, height: 600)
            let spot = CGRect(x: down - (left ? 480 : 220), y: floor - 14, width: 700, height: 290)
            guard let all = canvas(Int(wide.width * 1.5), Int(wide.height * 1.5)),
                let landing = canvas(Int(spot.width * 4), Int(spot.height * 4))
            else { return 1 }
            var n = 0
            draw(sim.sample, before: nil, on: all, camera: wide, scale: 1.5, floor: floor, smear: false)
            var had = false
            // And his picking it up, from when he is nearly on it.
            frames = []
            var gone = 0
            func pick() {
                let foot = sim.sample.foot
                let camera = CGRect(x: foot.x - 110, y: floor - 12, width: 220, height: 190)
                guard let c = canvas(Int(camera.width * 2.5), Int(camera.height * 2.5)) else { return }
                draw(sim.sample, before: nil, on: c, camera: camera, scale: 2.5, floor: floor, smear: false)
                if let image = c.makeImage() { frames.append(image) }
            }
            while n < 1500, !had || sim.sample.ball != nil || gone < 40 {
                if had, let ball = sim.sample.ball {
                    if abs(ball.center.x - sim.sample.foot.x) < 0.75 * height, n % 5 == 0, frames.count < 30 { pick() }
                } else if had {
                    if gone % 8 == 0 { pick() }
                    gone += 1
                }
                if sim.sample.ball != nil {
                    had = true
                    if n % 4 == 0 {
                        draw(sim.sample, before: nil, on: all, camera: wide, scale: 1.5, floor: floor, figure: false, smear: false)
                    }
                    if n % 2 == 0 {
                        draw(sim.sample, before: nil, on: landing, camera: spot, scale: 4, floor: floor, figure: false, smear: false)
                    }
                }
                sim.advance(by: step)
                n += 1
            }
            draw(sim.sample, before: nil, on: all, camera: wide, scale: 1.5, floor: floor, smear: false)
            draw(sim.sample, before: nil, on: landing, camera: spot, scale: 4, floor: floor, smear: false)
            if save(all.makeImage(), folder.appendingPathComponent("\(pass.name)-2-flight.png")) {
                written.append("\(pass.name)-2-flight")
            }
            if save(landing.makeImage(), folder.appendingPathComponent("\(pass.name)-3-landing.png")) {
                written.append("\(pass.name)-3-landing")
            }
            if save(strip(frames, columns: 7), folder.appendingPathComponent("\(pass.name)-4-pickup.png")) {
                written.append("\(pass.name)-4-pickup")
            }
            print(String(format: "%@: the ball was loose for %.2f s", pass.name, Double(n) * step))
        }
        print("Pictures:", folder.path, written)
        return 0
    }

    private static func strip(_ frames: [CGImage], columns: Int) -> CGImage? {
        guard let first = frames.first else { return nil }
        let columns = min(columns, frames.count), rows = (frames.count + columns - 1) / columns
        let w = first.width, h = first.height
        guard let sheet = canvas(w * columns, h * rows, paper: 0.5) else { return nil }
        for (i, frame) in frames.enumerated() {
            sheet.draw(
                frame, in: CGRect(x: (i % columns) * w + 1, y: (rows - 1 - i / columns) * h + 1, width: w - 2, height: h - 2))
        }
        return sheet.makeImage()
    }
}
#endif
