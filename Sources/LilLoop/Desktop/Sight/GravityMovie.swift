#if DEBUG
import AppKit
import LoopCore
import LoopArt

/// Replay an explicit file and two pointer positions with an empty, unsaved
/// profile. Use the production support resolver, fall, stride and panel.
@MainActor enum GravityMovie {
    static func record(
        bitmap: CGImage, world: Terrain, from: CGPoint, pointer: CGPoint, look: Look, scale: CGFloat,
        actor: DesktopActor = .original, aim: Bool = false, at url: URL
    ) throws {
        let yard = world.field, size = yard.height, screen = yard.visible
        let target: Perch? =
            aim
            ? world.direct(pointer: pointer, grip: yard.grip(pointer))
            : world.below(CGPoint(x: pointer.x, y: yard.grip(pointer).y - size * 1.19 * 0.123))
        guard !FileManager.default.fileExists(atPath: url.path), url.pathExtension.lowercased() == "mp4",
            let seat = world.direct(pointer: from, grip: yard.grip(from)),
            let end = target,
            end.frame != seat.frame
        else { throw SurfaceDetector.Failure.size }
        let left = min(seat.frame.minX, end.frame.minX) - 30
        let right = max(seat.frame.maxX, end.frame.maxX) + 54
        let bottom = min(seat.foot.y, end.foot.y) - size * 0.52
        let top = max(seat.foot.y + size * 1.95, end.foot.y + size * 2, pointer.y + size * 0.58)
        let region = world.maps.first?.window ?? screen
        let area = screen.intersection(region).intersection(
            CGRect(x: left, y: bottom, width: right - left, height: top - bottom)
        ).integral
        let w = Int(area.width * scale) / 2 * 2, h = Int(area.height * scale) / 2 * 2
        guard w >= 100, h >= 100, w <= 4096, h <= 4096,
            let ctx = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
            let data = ctx.data
        else { throw SurfaceDetector.Failure.size }
        NSApplication.shared.setActivationPolicy(.prohibited)
        var game = Game(now: Date())
        game.preferences.desktop = DesktopOptions(view: .wall)
        game.preferences.size = size
        game.preferences.desktop.character = actor
        game.companion.identity = CharacterIdentity(look: look, features: .preset(look))
        let model = Model(game: game), d = Director(model: model)
        model.ownMap = { world.maps.first }
        var presentationTime = 0.0
        d.panel.life.clock = { presentationTime }
        defer { d.panel.life.clock = nil }
        d.panel.alphaValue = 0
        d.panel.look = look
        d.panel.actor = actor
        d.field = yard
        d.scale = scale
        d.foot = seat.foot
        d.landing = seat
        d.nextAction = Double.greatestFiniteMagnitude
        guard let layer = d.panel.contentView?.layer else { throw SurfaceDetector.Failure.size }
        let ffmpeg = Process(), pipe = Pipe()
        ffmpeg.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        ffmpeg.arguments = [
            "ffmpeg", "-n", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgba", "-s", "\(w)x\(h)", "-framerate",
            "60", "-i", "pipe:0", "-an", "-c:v", "libx264", "-crf", "16", "-preset", "fast", "-movflags", "+faststart",
            "-pix_fmt", "yuv420p", url.path,
        ]
        ffmpeg.standardInput = pipe
        try ffmpeg.run()
        defer { if ffmpeg.isRunning { ffmpeg.terminate() } }
        ctx.saveGState()
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: -area.minX, y: -area.minY)
        ctx.draw(bitmap, in: screen)
        ctx.restoreGState()
        guard let base = ctx.makeImage() else { throw SurfaceDetector.Failure.size }
        let first = seat.foot.applying(CGAffineTransform(translationX: 0, y: size * 0.36))
        let start = CACurrentMediaTime()
        var cursor = first
        var zero = start
        var prior = first
        var second = first
        let other = aim ? from : CGPoint(x: seat.foot.x, y: min(area.maxY - size * 0.96, seat.foot.y + size * 2.95))
        func smooth(_ a: CGFloat) -> CGFloat { let t = min(1, max(0, a)); return t * t * (3 - 2 * t) }
        for i in 0..<510 {
            try autoreleasepool {
                let time = Double(i) / 60.0
                presentationTime = time
                let held = (30..<115).contains(i) || (354..<426).contains(i)
                var clock = start + time
                if i < 30 {
                    cursor = CGPoint(x: first.x + size * 0.56, y: first.y + size * 0.68).interpolate(
                        to: first, amount: smooth(time * 2))
                } else if held {
                    let a = i < 115
                    let p = a ? first : second
                    let goal = a ? pointer : other
                    let fraction = smooth((time - (a ? 0.5 : 5.9)) / (a ? 1.13 : 0.97))
                    cursor = p.interpolate(to: goal, amount: fraction)
                    cursor.y += size * (a ? 0.28 : 0.32) * sin(fraction * .pi)
                    if i == 30 || i == 354 {
                        d.press(p)
                        d.landing = nil; d.strideOnEdge = nil
                        prior = p
                    }
                    d.foot = yard.grip(cursor)
                    d.grip = Director.Grip(
                        down: cursor, pointer: cursor, since: start + (a ? 0.5 : 5.9), moved: clock,
                        angle: -(cursor.x - prior.x) * 0.031, lifted: true)
                } else {
                    let a = i < 354
                    let drop = a ? 115 : 426
                    let p = a ? pointer : other
                    if i == drop {
                        d.release(p)
                        if let fall = d.flight {
                            zero = fall.start
                        } else if aim && d.landing?.frame == (a ? end.frame : seat.frame) {
                            zero = d.placed
                        } else {
                            throw SurfaceDetector.Failure.size
                        }
                        d.lastMapCheck = -100
                    }
                    clock = zero + Double(i - drop) / 60
                    let away = CGPoint(x: min(area.maxX - 36, p.x + size * 0.73), y: p.y + size * 0.25)
                    cursor = p.interpolate(to: away, amount: smooth(Double(i - drop) / 35))
                    if i == 326 {
                        second = d.panel.screenPoint(u: 0.52, v: 0.63)
                    }
                    if i >= 326 && i < 354 {
                        cursor = away.interpolate(to: second, amount: smooth(Double(i - 326) / 25))
                        d.glance = 1
                    }
                }
                _ = d.draw(at: clock)
                d.panel.life.step()
                if i == 185 && d.landing?.frame != end.frame { throw SurfaceDetector.Failure.size }
                if i == 490 && d.landing?.frame != seat.frame { throw SurfaceDetector.Failure.size }
                d.panel.contentView?.layoutSubtreeIfNeeded()
                ctx.draw(base, in: CGRect(x: 0, y: 0, width: w, height: h))
                ctx.saveGState()
                ctx.scaleBy(x: scale, y: scale)
                if aim && time < 2.85 {
                    ctx.saveGState()
                    ctx.setAlpha(min(1, min(time * 6, (2.85 - time) * 4)))
                    ElementInk.draw(world.maps, in: area, context: ctx)
                    ctx.restoreGState()
                }
                ctx.translateBy(x: -area.minX, y: -area.minY)
                ctx.saveGState()
                ctx.translateBy(x: d.panel.frame.minX, y: d.panel.frame.minY)
                layer.render(in: ctx)
                ctx.restoreGState()
                let hand =
                    held
                    ? NSCursor.closedHand : (i < 30 || (345..<354).contains(i) ? NSCursor.openHand : NSCursor.arrow)
                let image = hand.image
                if let arrow = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                    let scale = 1.18
                    let hotspot = hand.hotSpot
                    ctx.draw(
                        arrow,
                        in: CGRect(
                            x: cursor.x - hotspot.x * scale, y: cursor.y - (image.size.height - hotspot.y) * scale,
                            width: image.size.width * scale, height: image.size.height * scale))
                }
                ctx.restoreGState()
                prior = cursor
                try pipe.fileHandleForWriting.write(
                    contentsOf: Data(bytesNoCopy: data, count: w * h * 4, deallocator: .none))
            }
        }
        try pipe.fileHandleForWriting.close()
        ffmpeg.waitUntilExit()
        guard ffmpeg.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
    }
}
#endif
