#if DEBUG
import AppKit
import LoopCore
import LoopArt
import QuartzCore

/// A deterministic replay of the actual photo compositor and drag controller.
/// Isolated from the user's save. It never reads the desktop or posts events.
@MainActor
private final class DemoMovie {
    let canvas = CGRect(x: 0, y: 0, width: 1080, height: 824)
    let cg: CGContext
    let pipe = Pipe()
    let encoder = Process()
    let output: URL
    let width = 2160, height = 1648
    var count = 0
    let backdrop: CGImage
    private var cues = [(Int, Bool)]()

    init(root: URL) throws {
        output = root.appendingPathComponent("Motion")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        cg = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        cg.scaleBy(x: 2, y: 2)
        cg.interpolationQuality = .high
        let stops =
            [
                CGColor(red: 0.86, green: 0.9, blue: 0.89, alpha: 1),
                CGColor(red: 0.77, green: 0.83, blue: 0.83, alpha: 1),
                CGColor(red: 0.61, green: 0.74, blue: 0.73, alpha: 1),
            ] as CFArray
        let gradient = CGGradient(colorsSpace: space, colors: stops, locations: nil)!
        cg.drawLinearGradient(
            gradient, start: CGPoint(x: 0, y: canvas.height), end: CGPoint(x: canvas.maxX, y: 0), options: [])
        backdrop = cg.makeImage()!
        encoder.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        encoder.arguments = [
            "ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgba", "-s", "\(width)x\(height)",
            "-framerate", "30", "-i", "pipe:0", "-an", "-c:v", "libx264", "-crf", "16", "-preset", "fast",
            "-threads", "6", "-pix_fmt", "yuv420p", output.appendingPathComponent("Desktop-visual.mp4").path,
        ]
        encoder.standardInput = pipe
        try encoder.run()
    }
    func cue(pickUp: Bool) { cues.append((count, pickUp)) }

    func draw(
        _ background: CGImage, window: NSWindow, panel: CompanionPanel, title: String,
        offset: CGPoint, pointer: CGPoint?, held: Bool, opacity: CGFloat
    ) {
        let box = window.frame
        let placement = CGRect(origin: offset, size: box.size)
        let c = cg
        c.draw(backdrop, in: canvas)
        c.saveGState()
        c.setShadow(offset: CGSize(width: 0, height: -8), blur: 26, color: CGColor(gray: 0.11, alpha: 0.23))
        let path = CGPath(roundedRect: placement, cornerWidth: 18, cornerHeight: 18, transform: nil)
        c.addPath(path)
        c.setFillColor(CGColor(gray: 0.97, alpha: 1))
        c.fillPath()
        c.restoreGState()
        c.saveGState()
        c.addPath(path)
        c.clip()
        c.draw(background, in: placement)
        c.restoreGState()
        c.saveGState()
        c.translateBy(x: offset.x - box.minX, y: offset.y - box.minY)
        c.saveGState()
        c.translateBy(x: panel.frame.minX, y: panel.frame.minY)
        panel.contentView!.layer!.render(in: c)
        c.restoreGState()
        if let p = pointer {
            let cursor = held ? NSCursor.closedHand : NSCursor.openHand
            let image = cursor.image
            let size = image.size, k: CGFloat = 1.28
            if let bitmap = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                let x = p.x - k * cursor.hotSpot.x, y = p.y - k * (size.height - cursor.hotSpot.y)
                c.draw(bitmap, in: CGRect(x: x, y: y, width: k * size.width, height: k * size.height))
            }
        }
        c.restoreGState()
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        let ink = NSColor(srgbRed: 0.12, green: 0.24, blue: 0.24, alpha: 1)
        let brand: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 15, weight: .heavy), .foregroundColor: ink, .kern: 1.15,
        ]
        let note: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 16, weight: .semibold), .foregroundColor: ink,
        ]
        ("LIL LOOP" as NSString).draw(at: CGPoint(x: 80, y: 774), withAttributes: brand)
        let caption = title as NSString
        caption.draw(at: CGPoint(x: 1000 - caption.size(withAttributes: note).width, y: 773), withAttributes: note)
        NSGraphicsContext.restoreGraphicsState()
        if opacity < 1 {
            c.saveGState()
            c.setAlpha(max(0, 1 - opacity))
            c.draw(backdrop, in: canvas)
            c.restoreGState()
        }
        let bytes = Data(bytesNoCopy: c.data!, count: width * height * 4, deallocator: .none)
        try! pipe.fileHandleForWriting.write(contentsOf: bytes)
        count += 1
    }
    func close() throws {
        try pipe.fileHandleForWriting.close()
        encoder.waitUntilExit()
        precondition(encoder.terminationStatus == 0)
        // Mix just the two in-game local effects, with no system audio.
        let rate = 32000
        var audio = Data(count: (count * rate / 30) * 2)
        for (frame, rising) in cues {
            let wave = Chirp.wave(rising: rising).dropFirst(44)
            let start = frame * rate / 30 * 2
            audio.replaceSubrange(start..<(start + wave.count), with: wave)
        }
        let file = output.appendingPathComponent("demo.s16")
        try audio.write(to: file)
        let mix = Process()
        mix.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        mix.arguments = [
            "ffmpeg", "-y", "-loglevel", "error", "-i", output.appendingPathComponent("Desktop-visual.mp4").path,
            "-f", "s16le", "-ac", "1", "-ar", "32000", "-i", file.path, "-c:v", "copy", "-c:a", "aac",
            "-filter:a", "volume=0.38", "-b:a", "96k", "-movflags", "+faststart",
            output.appendingPathComponent("Desktop-play.mp4").path,
        ]
        try mix.run()
        mix.waitUntilExit()
        precondition(mix.terminationStatus == 0)
        print("Desktop replay", count, "frames,", cues.count, "sound cues")
    }
}

extension Coordinator {
    func playFilm(window: NSWindow, model: Model, director d: Director, root: URL) async {
        let movie = try! DemoMovie(root: root)
        let panel = d.panel
        guard let area = d.field?.visible else { fatalError("No visible desktop") }
        let original = window.frame.origin
        let origin = CGPoint(x: round(area.midX - window.frame.width / 2), y: area.minY + 64)
        window.setFrameOrigin(origin)
        model.page = .goals
        model.update {
            $0.preferences.size = 156
            $0.preferences.desktop.view = .floor
            $0.preferences.desktop.floorEdgeOnly = false
            $0.saveGoal(Goal(title: "책 한 장 읽기", habit: .study, minutes: 10, created: model.today))
            $0.saveGoal(Goal(title: "점심 먹고 산책하기", habit: .exercise, minutes: 20, created: model.today))
            $0.saveGoal(Goal(title: "앱 한 화면 완성하기", habit: .work, minutes: 25, created: model.today))
        }
        model.message = nil
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: origin.x + x, y: origin.y + y) }
        func smooth(_ f: CGFloat) -> CGFloat { let t = max(0, min(f, 1)); return t * t * (3 - 2 * t) }
        func walk(_ start: CGPoint, _ end: CGPoint, _ length: Double, _ t: Double, in field: Playground) {
            let path = Journey(from: start, to: Destination(end), start: 0, speed: start.distance(to: end) / length)
            d.foot = path.point(t)
            let rotation = d.top ? start.heading(to: end) : 0
            d.direction = rotation
            var frame = d.walking(
                stage: model.stage, foot: d.foot, height: field.height, right: end.x > start.x,
                distance: path.length * path.fraction(t), view: field.view)
            frame.rotation = rotation
            panel.present(frame, in: field, scale: 2)
        }
        for chapter in 0...2 {
            if chapter == 1 { model.space(\.view, .wall) }
            if chapter == 2 {
                window.setFrameOrigin(origin)
                model.space(\.view, .floor)
                model.tick(at: model.person.clock.date(at: 24), force: true)
                model.message = nil
            }
            try? await Task.sleep(for: .milliseconds(560))
            guard let field = d.field else { fatalError() }
            let image = window.renderContents(window.contentView!).cgImage!
            precondition(abs(window.frame.minY - origin.y) < 2)
            let wall = chapter == 1
            let grown = chapter == 2
            let row = d.activeMap?.boxes.filter { $0.width > 300 && (34...72).contains($0.height) }.max {
                $0.maxY < $1.maxY
            }
            if wall { precondition(row != nil) }
            let aim: CGPoint
            if let row {
                aim = CGPoint(x: row.maxX - 104, y: row.maxY - 3)
            } else {
                aim = point(735, 236)
            }
            let start = wall ? field.ground(at: origin.x + 165) : point(315, 287)
            let end = wall ? field.ground(at: origin.x + 425) : point(grown ? 721 : 527, 127)
            let chapterLength = wall ? 225 : (grown ? 127 : 174)
            let until = wall ? 2.6 : (grown ? 2.75 : 2.65)
            let pick = 3.35, drop = wall ? 4.89 : 4.53
            let fade = 0.18
            let rest = CACurrentMediaTime()
            d.grip = nil; d.landing = nil; d.journey = nil; d.resting = nil; d.glance = 0
            d.placed = -100; d.landed = -100; d.settling = nil
            d.restBegan = rest; d.nextAction = rest + 200
            var releaseTime = rest
            var handStart = end
            var picked = false, released = false
            var previous = aim
            for frame in 0..<chapterLength {
                autoreleasepool {
                    let t = Double(frame) / 30
                    var pointer: CGPoint?
                    var held = false
                    if t < until {
                        walk(start, end, until, t, in: field)
                    } else if t < pick || grown {
                        d.foot = end
                        d.glance = t > until + 0.12 ? 1 : 0
                        _ = d.atRest(in: field, at: rest + t - until)
                        handStart = panel.screenPoint(u: 0.52, v: wall ? 0.47 : 0.55)
                        if !grown {
                            pointer = point(680, 40).interpolate(to: handStart, amount: smooth((t - until) / 0.55))
                        }
                    } else if t < drop {
                        if !picked {
                            d.press(handStart)
                            previous = handStart
                            picked = true
                            movie.cue(pickUp: true)
                        }
                        let fraction = smooth((t - pick) / (drop - pick - 0.27))
                        var hand = handStart.interpolate(to: aim, amount: fraction)
                        hand.x += (wall ? 114 : 11) * sin(fraction * .pi)
                        hand.y += (wall ? 40 : 96) * sin(fraction * .pi)
                        d.carry(hand, force: true)
                        guard var current = d.grip else { fatalError("Lost hand") }
                        current.since = rest + pick; current.moved = rest + t
                        current.angle = current.angle * 0.28 - (hand.x - previous.x) * 0.015
                        d.grip = current
                        d.displayGrip(current, at: rest + t, in: field)
                        pointer = hand; held = true
                        previous = hand
                    } else {
                        if !released {
                            d.release(aim)
                            precondition((d.landing != nil) == wall)
                            if !wall { precondition(d.foot == aim) }
                            if let row { precondition(d.landing?.frame == row) }
                            releaseTime = d.settling!.starts; released = true
                            movie.cue(pickUp: false)
                        }
                        d.glance = 0
                        let elapsed = t - drop
                        if elapsed < 0.5 {
                            pointer = aim.interpolate(to: point(822, 80), amount: smooth(elapsed / 0.5))
                        }
                        if wall && elapsed > 0.8 {
                            let u = smooth((elapsed - 0.8) / 1.1)
                            window.setFrameOrigin(CGPoint(x: origin.x - round(57 * u), y: origin.y + round(28 * u)))
                            d.follow(force: true)
                            if elapsed > 1.95 {
                                precondition(abs(d.foot.x - aim.x + 57) < 1)
                            }
                        }
                        _ = d.draw(at: releaseTime + elapsed)
                    }
                    let label = grown ? "바닥  ·  어른이 된 뒤의 걸음" : (wall ? "벽면  ·  끌어다가 창 위에 앉히기" : "바닥  ·  위에서 내려다보기")
                    let offset = CGPoint(x: 80 + window.frame.minX - origin.x, y: 90 + window.frame.minY - origin.y)
                    movie.draw(
                        image, window: window, panel: panel, title: label, offset: offset,
                        pointer: pointer, held: held,
                        opacity: min(1, t / fade, Double(chapterLength - frame - 1) / 30 / fade))
                }
            }
            print("Completed chapter", chapter)
        }
        window.setFrameOrigin(original)
        try! movie.close()
    }
}
#endif
