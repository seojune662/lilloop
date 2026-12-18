#if DEBUG
import AppKit
import LoopArt
import LoopCore

/// Replay the production visit against an explicitly supplied image. The
/// pointer follows a test path in the renderer. No system events are posted.
@MainActor enum ContactMovie {
    static func record(
        bitmap: CGImage, screen: CGRect, panel: CompanionPanel, choice: ScreenLayout.Visit, stage: Stage,
        field: Playground, area: CGRect, scale: CGFloat, url: URL
    ) throws {
        let w = Int(area.width * scale) / 2 * 2, h = Int(area.height * scale) / 2 * 2
        guard let contact = choice.contact, let layer = panel.contentView?.layer, w >= 60, h >= 60,
            let ctx = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
            let data = ctx.data
        else { throw SurfaceDetector.Failure.size }
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = [
            "ffmpeg", "-n", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgba", "-s", "\(w)x\(h)",
            "-framerate", "30", "-i", "pipe:0", "-an", "-c:v", "libx264", "-crf", "15", "-movflags", "+faststart",
            "-pix_fmt", "yuv420p", url.path,
        ]
        process.standardInput = pipe
        try process.run()
        defer { if process.isRunning { process.terminate() } }
        let cursor = NSCursor.arrow, icon = cursor.image, tip = cursor.hotSpot
        let arrow = icon.cgImage(forProposedRect: nil, context: nil, hints: nil)
        func path(_ age: Double) -> CGPoint {
            let d: CGFloat = choice.flip ? 1 : -1
            let away = CGPoint(x: contact.x + 0.41 * d * choice.height, y: area.maxY + 45)
            let hover = CGPoint(x: contact.x - 0.24 * d * choice.height, y: contact.y + 0.12 * choice.height)
            let t = min(1, max(0, min((age - 1.92) / 1.11, (5.12 - age) / 1.13)))
            return away.interpolate(to: hover, amount: t * t * (3 - 2 * t))
        }
        var visit = WindowVisit(
            choice: choice, started: 0, stage: stage, screen: screen, scale: scale, owner: 0, number: 0, window: screen)
        let canvas = CGRect(x: 0, y: 0, width: w, height: h)
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: -area.minX, y: -area.minY)
        ctx.draw(bitmap, in: screen)
        guard let backdrop = ctx.makeImage() else { throw SurfaceDetector.Failure.size }
        ctx.concatenate(ctx.ctm.inverted())
        var priorPose: Motion?, prior: CGImage?, fading: CGImage?, changed = 0.0
        for i in 0..<Int(30 * WindowVisit.duration) {
            try autoreleasepool {
                let age = Double(i) / 30, point = path(age)
                let state = visit.frame(at: age, pointer: point, reduced: false)
                panel.present(state, in: field, scale: scale)
                panel.contentView?.layoutSubtreeIfNeeded()
                ctx.draw(backdrop, in: canvas)
                ctx.saveGState()
                ctx.scaleBy(x: scale, y: scale)
                ctx.translateBy(x: panel.frame.minX - area.minX, y: panel.frame.minY - area.minY)
                layer.render(in: ctx)
                ctx.restoreGState()
                // render(in:) returns model layers. Reproduce the 140 ms
                // transition between the two app poses in the exported clip.
                if priorPose != state.figure?.motion {
                    fading = prior; changed = age; priorPose = state.figure?.motion
                }
                prior = ctx.makeImage()
                if let fading, age - changed < 0.14 {
                    ctx.saveGState()
                    ctx.setAlpha(1 - (age - changed) / 0.14)
                    ctx.draw(fading, in: canvas)
                    ctx.restoreGState()
                }
                if let arrow {
                    let size = icon.size
                    ctx.draw(
                        arrow,
                        in: CGRect(
                            x: (point.x - area.minX - tip.x) * scale,
                            y: (point.y - area.minY - size.height + tip.y) * scale, width: size.width * scale,
                            height: size.height * scale))
                }
                try pipe.fileHandleForWriting.write(
                    contentsOf: Data(bytesNoCopy: data, count: w * h * 4, deallocator: .none))
            }
        }
        try pipe.fileHandleForWriting.close()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
    }
}
#endif
