#if DEBUG
import AppKit
import LoopCore
import LoopArt

/// Render the playground on a fixed clock, without capturing a window.
@MainActor enum ParkourFilm {
    /// A contact sheet of the actual picker portraits, for inspecting
    /// alpha edges and equipment details at their native resolution.
    static func portraits(to url: URL) throws {
        let actors = DesktopActor.allCases.filter { $0 != .original }
        let cols = 5, rows = (actors.count + cols - 1) / cols
        let width = cols * 280 + 80, height = rows * 315 + 110
        guard
            let c = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw CocoaError(.fileWriteUnknown) }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        c.interpolationQuality = .high
        c.setFillColor(CGColor(srgbRed: 0.962, green: 0.956, blue: 0.937, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: width, height: height))
        func title(_ name: String, x: CGFloat, y: CGFloat, size: CGFloat, alignment: CGFloat, bold: Bool = false) {
            let line = NSAttributedString(
                string: name,
                attributes: [
                    .font: NSFont.systemFont(ofSize: size, weight: bold ? .heavy : .medium),
                    .foregroundColor: NSColor(srgbRed: 0.16, green: 0.16, blue: 0.17, alpha: 1),
                ])
            line.draw(at: CGPoint(x: x - line.size().width * alignment, y: y))
        }
        title("LIL LOOP", x: 64, y: CGFloat(height - 69), size: 32, alignment: 0, bold: true)
        title(
            "놀이터   /   캐릭터 \(actors.count)종", x: CGFloat(width - 64), y: CGFloat(height - 66),
            size: 21, alignment: 1)
        for (index, actor) in actors.enumerated() {
            let x = CGFloat(180 + 280 * (index % cols)), y = CGFloat(height - 339 - 315 * (index / cols))
            var frame = CompanionPanel.Frame(
                picture: .portrait(Stage.adult.id),
                foot: CGPoint(x: x, y: y), height: actor.wearsGear ? 239 : 259)
            frame.figure = PortraitPose(.adult, .wall, .still)
            guard let sprite = CourseSprite(frame, actor: actor, look: .first) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            let w = min(245, sprite.rect.width)
            let h = sprite.rect.height * w / sprite.rect.width
            let box = CGRect(x: x - w / 2, y: y, width: w, height: h)
            c.saveGState()
            c.setAlpha(0.20)
            c.draw(FootShadow.falloff, in: CGRect(x: x - w * 0.75, y: y - 14, width: w * 1.65, height: 30))
            c.setAlpha(0.35)
            c.draw(FootShadow.falloff, in: CGRect(x: x - w * 0.49, y: y - 6, width: w, height: 13))
            c.restoreGState()
            c.draw(sprite.image, in: box)
            title(actor.title, x: x, y: y - 46, size: 20, alignment: 0.5)
        }
        guard let image = c.makeImage(),
            let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: url, options: .atomic)
    }

    static func record(to url: URL) throws {
        let bounds = Course.viewport
        let w = Int(bounds.width * 2), h = Int(bounds.height * 2)
        guard
            let ctx = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
            let buffer = ctx.data
        else { throw CocoaError(.fileWriteUnknown) }
        ctx.scaleBy(x: 2, y: 2)
        ctx.translateBy(x: -bounds.minX, y: -bounds.minY)
        ctx.interpolationQuality = .high
        let encoder = Process(), input = Pipe()
        encoder.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        encoder.arguments = [
            "ffmpeg", "-n", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgba", "-s", "\(w)x\(h)",
            "-framerate", "60", "-i", "pipe:0", "-an", "-c:v", "libx264", "-crf", "16", "-preset", "fast",
            "-pix_fmt", "yuv420p", "-movflags", "+faststart", url.path,
        ]
        encoder.standardInput = input
        try encoder.run()
        defer { if encoder.isRunning { encoder.terminate() } }
        let clips: [(Course, DesktopActor)] = [
            (.track, .tabby), (.harbor, .football), (.woods, .fox), (.desk, .tuxedo), (.snow, .owl),
        ]
        for (course, actor) in clips {
            guard let run = course.run(), let scenery = course.backdrop() else { throw CocoaError(.fileWriteUnknown) }
            for i in 0..<(60 * 4) {
                try autoreleasepool {
                    let time = Double(i) / 60
                    let frame = run.frame(time, actor: actor)
                    let camera = run.camera(at: time, actor: actor, close: course != .woods && course != .snow)
                    guard let sprite = CourseSprite(frame, actor: actor, look: .first) else {
                        throw CocoaError(.fileWriteUnknown)
                    }
                    ctx.saveGState()
                    ctx.translateBy(x: bounds.minX, y: bounds.minY)
                    ctx.scaleBy(x: bounds.width / camera.width, y: bounds.height / camera.height)
                    ctx.translateBy(x: -camera.minX, y: -camera.minY)
                    ctx.draw(scenery, in: bounds)
                    ctx.saveGState()
                    if let shade = sprite.shadow {
                        for patch in [shade.cast, shade.contact] {
                            ctx.setAlpha(patch.opacity)
                            ctx.draw(FootShadow.falloff, in: patch.rect)
                        }
                    }
                    ctx.restoreGState()
                    ctx.draw(sprite.image, in: sprite.rect)
                    ctx.restoreGState()
                    try input.fileHandleForWriting.write(
                        contentsOf: Data(bytesNoCopy: buffer, count: w * h * 4, deallocator: .none))
                }
            }
        }
        try input.fileHandleForWriting.close()
        encoder.waitUntilExit()
        guard encoder.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
    }
}
#endif
