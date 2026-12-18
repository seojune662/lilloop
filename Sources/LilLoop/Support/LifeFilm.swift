#if DEBUG
import AppKit
import LoopArt
import LoopCore
import QuartzCore

/// `--inspect-ui --life`: the real controller and panel run in real time on
/// an in-memory profile while this records the panel's own layers. Resting,
/// walking, being carried, thrown and landing are driven through the same
/// handlers a pointer uses. Nothing outside the panel is captured.
@MainActor
private final class LifeReel {
    let view: CGRect
    let scale: CGFloat = 2
    let ctx: CGContext
    let pipe = Pipe()
    let encoder = Process()
    let folder: URL
    var count = 0
    private var strips = [String: [CGImage]]()

    init(view: CGRect, folder: URL, name: String) throws {
        self.view = view
        self.folder = folder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let w = Int(view.width * scale), h = Int(view.height * scale)
        ctx = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: scale, y: scale)
        encoder.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        encoder.arguments = [
            "ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgba", "-s", "\(w)x\(h)",
            "-framerate", "30", "-i", "pipe:0", "-an", "-c:v", "libx264", "-crf", "17", "-preset",
            "fast", "-pix_fmt", "yuv420p", folder.appendingPathComponent(name + ".mp4").path,
        ]
        encoder.standardInput = pipe
        try encoder.run()
    }

    func shoot(_ panel: CompanionPanel, floor: CGFloat, pointer: CGPoint?, focus: CGPoint, keep: String?) {
        let c = ctx
        c.setFillColor(CGColor(gray: 0.93, alpha: 1))
        c.fill(CGRect(origin: .zero, size: view.size))
        c.setFillColor(CGColor(gray: 0.80, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: view.width, height: floor - view.minY))
        c.saveGState()
        c.translateBy(x: panel.frame.minX - view.minX, y: panel.frame.minY - view.minY)
        panel.contentView!.layer!.render(in: c)
        c.restoreGState()
        if let pointer {
            c.setFillColor(CGColor(red: 0.1, green: 0.4, blue: 0.9, alpha: 0.8))
            c.fillEllipse(in: CGRect(x: pointer.x - view.minX - 5, y: pointer.y - view.minY - 5, width: 10, height: 10))
        }
        let bytes = Data(bytesNoCopy: c.data!, count: c.bytesPerRow * c.height, deallocator: .none)
        try? pipe.fileHandleForWriting.write(contentsOf: bytes)
        count += 1
        if let keep, let image = c.makeImage() {
            // A close crop around the body, at full resolution.
            let size = CGSize(width: 300, height: 330)
            let x = min(view.width - size.width, max(0, focus.x - view.minX - size.width / 2))
            let y = min(view.height - size.height, max(0, focus.y - view.minY - 70))
            let crop = CGRect(
                x: x * scale, y: (view.height - y - size.height) * scale, width: size.width * scale,
                height: size.height * scale)
            if let cut = image.cropping(to: crop) { strips[keep, default: []].append(cut) }
        }
    }

    func finish() {
        try? pipe.fileHandleForWriting.close()
        encoder.waitUntilExit()
        for (name, frames) in strips {
            let columns = 6, rows = (frames.count + columns - 1) / columns
            guard let first = frames.first else { continue }
            let w = first.width / 2, h = first.height / 2
            let sheet = CGContext(
                data: nil, width: w * columns, height: h * rows, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            sheet.interpolationQuality = .high
            for (i, frame) in frames.enumerated() {
                sheet.draw(
                    frame, in: CGRect(x: (i % columns) * w, y: (rows - 1 - i / columns) * h, width: w, height: h))
            }
            if let image = sheet.makeImage() {
                let rep = NSBitmapImageRep(cgImage: image)
                try? rep.representation(using: .png, properties: [:])?.write(
                    to: folder.appendingPathComponent(name + ".png"))
            }
        }
        print("Life reel:", count, "frames,", strips.keys.sorted())
    }
}

extension Coordinator {
    func lifeFilm(model: Model, director d: Director, root: URL) async {
        let panel = d.panel
        guard let handle = panel.contentView as? HandleView else { fatalError("Missing drag view") }
        func event(_ type: NSEvent.EventType, _ point: CGPoint, clicks: Int = 1) -> NSEvent {
            NSEvent.mouseEvent(
                with: type, location: panel.convertPoint(fromScreen: point), modifierFlags: [],
                timestamp: CACurrentMediaTime(), windowNumber: panel.windowNumber, context: nil, eventNumber: 0,
                clickCount: clicks, pressure: 1)!
        }
        let folder = root.appendingPathComponent("Life")
        // The app's own window is a ledge. Keep it out of the throw.
        let own = model.ownMap
        model.ownMap = nil
        defer { model.ownMap = own }
        for grown in [false, true] {
            if grown {
                model.tick(at: model.person.clock.date(at: 24), force: true)
                model.message = nil
            }
            model.space(\.view, .wall)
            try? await Task.sleep(for: .milliseconds(300))
            guard let yard = d.field else { fatalError("No field") }
            let name = grown ? "adult" : "baby"
            let view = CGRect(x: yard.visible.minX, y: yard.limits.minY - 26, width: 1180, height: 620)
            guard let reel = try? LifeReel(view: view, folder: folder, name: name) else { fatalError("No encoder") }
            let home = yard.ground(at: view.minX + 250)
            d.grip = nil; d.landing = nil; d.journey = nil; d.flight = nil; d.settling = nil
            d.foot = home
            d.restBegan = CACurrentMediaTime()
            d.nextAction = d.restBegan + 1000
            d.animate()
            let start = CACurrentMediaTime()
            var walked = false, pressed = false, released = false, hopped = false, cuddled = false
            var pointer: CGPoint?
            var grabbedAt = CGPoint.zero
            let total = 19.0
            var frame = 0
            while true {
                let due = start + Double(frame) / 30
                let wait = due - CACurrentMediaTime()
                if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
                let t = CACurrentMediaTime() - start
                if t >= total { break }
                if t >= 2.6, !walked {
                    walked = true
                    let end = Destination(yard.ground(at: home.x + (grown ? 380 : 230)))
                    d.headingRight = true
                    d.journey = Journey(
                        from: d.foot, to: end, start: CACurrentMediaTime(),
                        speed: yard.height * (grown ? 0.86 : 0.61))
                    d.nextAction = CACurrentMediaTime() + 1000
                    d.animate()
                }
                if t >= 7.6, !cuddled {
                    cuddled = true
                    model.react(.play)
                }
                if t >= 10.2, !pressed {
                    pressed = true
                    model.hold()
                    grabbedAt = panel.screenPoint(u: 0.5, v: 0.55)
                    handle.mouseDown(with: event(.leftMouseDown, grabbedAt))
                    pointer = grabbedAt
                }
                if pressed, !released {
                    let u = t - 10.2
                    var hand = grabbedAt
                    if u < 0.35 {
                        hand.y += 210 * CGFloat(u / 0.35)
                    } else if u < 2.6 {
                        // Carried from side to side, as a person would.
                        hand.y += 210 + 26 * CGFloat(sin((u - 0.35) * 5.2))
                        hand.x += 170 * CGFloat(sin((u - 0.35) * 3.4))
                    } else {
                        // Wind up and throw up and to the right.
                        let k = CGFloat((u - 2.6) / 0.28)
                        hand.x += 170 * CGFloat(sin(2.25 * 3.4)) + 330 * k * k
                        hand.y += 210 + 26 * CGFloat(sin(2.25 * 5.2)) + 150 * k * k
                    }
                    pointer = hand
                    if u >= 2.88 {
                        released = true
                        handle.mouseUp(with: event(.leftMouseUp, hand))
                        print(
                            name, "released: toss", panel.life.toss != nil, "flight", d.flight != nil, "landing",
                            d.landing != nil)
                    } else {
                        handle.mouseDragged(with: event(.leftMouseDragged, hand))
                    }
                } else if released, t > 13.6 {
                    pointer = nil
                }
                if t >= 16.4, !hopped {
                    hopped = true
                    let p = panel.screenPoint(u: 0.5, v: 0.55)
                    handle.mouseDown(with: event(.leftMouseDown, p, clicks: 2))
                    handle.mouseUp(with: event(.leftMouseUp, p, clicks: 2))
                }
                panel.life.step()
                let section: String?
                switch t {
                case 0..<2.4: section = frame % 6 == 0 ? name + "-1-rest" : nil
                case 2.6..<4.6: section = frame % 3 == 0 ? name + "-2-walk" : nil
                case 4.6..<6.2: section = frame % 3 == 0 ? name + "-3-stop" : nil
                case 7.6..<9.4: section = frame % 3 == 0 ? name + "-4-play" : nil
                case 10.2..<13.1: section = frame % 4 == 0 ? name + "-5-carry" : nil
                case 13.1..<15.1: section = frame % 2 == 0 ? name + "-6-throw" : nil
                case 16.4..<18.0: section = frame % 3 == 0 ? name + "-7-hop" : nil
                default: section = nil
                }
                reel.shoot(panel, floor: yard.limits.minY, pointer: pointer, focus: d.foot, keep: section)
                frame += 1
            }
            reel.finish()
        }
    }
}
#endif
