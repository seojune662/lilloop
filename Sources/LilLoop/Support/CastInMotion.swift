#if DEBUG
import AppKit
import LoopArt
import LoopCore

extension CastGallery {
    /// Two live performances share the stage at their own speed. Frame
    /// the whole excerpt once so a raised prop cannot resize the actor.
    private struct Performance {
        let selection: LinePlayFilm.Selection
        let model: Kinetic.Prepared
        let motion: [LiveMotion]
        let envelope: CGRect

        @MainActor init(_ pick: LinePlayFilm.Selection, right: Bool, fps: Int) throws {
            selection = pick
            let yard = Playground(visible: CGRect(x: 0, y: 0, width: 1700, height: 960), height: 120)
            let age: Stage = pick.actor == .original ? .baby : .adult
            let kit = CastGallery.outfit(pick.actor)
            guard let actor = Kinetic.shared.load(pick.actor, stage: age, look: .tenth, kit: kit)
            else { throw CocoaError(.coderInvalidValue) }
            model = actor
            var sim = PlaySimulation(
                in: Terrain(yard: yard, maps: []), from: yard.ground(at: 850), actor: pick.actor, stage: age,
                right: right, seed: 13)
            sim.isPlayful = true
            sim.isCurious = true
            guard sim.play(.turn(pick.action)) else { throw CocoaError(.coderInvalidValue) }
            var poses = [LiveMotion]()
            var area = CGRect.null
            for frame in 0..<(16 * fps) {
                sim.advance(by: 1 / Double(fps))
                var m = sim.sample.motion
                guard let take = m.act, take.name == pick.action else {
                    if !poses.isEmpty { break }
                    continue
                }
                // A slow camera arc shows the depth of each pose without
                // flipping the active hand or changing the simulation.
                let arc = 0.5 - 0.5 * cos(.pi * take.progress)
                let angle: CGFloat = pick.actor.wearsGear ? 0.37 : 0.26
                let turn = angle + 0.15 * (right ? arc : 1 - arc)
                m.heading += (.pi / 2 - m.heading) * turn
                poses.append(m)
                if frame.isMultiple(of: 4) {
                    guard let f = actor.draw(m, pixels: 140) else { throw CocoaError(.coderInvalidValue) }
                    let mask = try CastGallery.silhouette(f)
                    let x = f.rect.width / CGFloat(f.image.width)
                    let y = f.rect.height / CGFloat(f.image.height)
                    area = area.union(
                        CGRect(
                            x: f.rect.minX + x * mask.minX, y: f.rect.minY + y * mask.minY,
                            width: mask.width * x, height: mask.height * y))
                }
            }
            guard poses.count > fps, !area.isNull, area.maxY > 0.1 else { throw CocoaError(.coderInvalidValue) }
            motion = poses
            envelope = area
        }

        func pose(_ frame: Int, count: Int) -> LiveMotion {
            let centre = Int(CGFloat(motion.count) * selection.progress)
            let offset = min(motion.count - count, max(0, centre - count / 2))
            return motion[frame + offset]
        }

        @MainActor func draw(in c: CGContext, centre: CGFloat, frame: Int, count: Int) throws {
            let m = pose(frame, count: count)
            let scale = min(724 / envelope.width, 625 / envelope.maxY)
            guard let f = model.draw(m, pixels: Int(min(850, ceil(scale * 1.18)))) else {
                throw CocoaError(.coderInvalidValue)
            }
            let floor: CGFloat = 162
            let x = centre - scale * envelope.midX
            let box = CGRect(
                x: x + scale * f.rect.minX, y: floor + scale * f.rect.minY,
                width: scale * f.rect.width, height: scale * f.rect.height)
            c.saveGState()
            c.clip(to: CGRect(x: centre - 406, y: 127, width: 812, height: 699))
            // Soft ambient shadow, then small contact shadows sampled at
            // the actual soles, paws and any props resting on the stage.
            let spread = min(552, scale * envelope.width * 0.74)
            c.setAlpha(0.20)
            c.draw(
                FootShadow.falloff,
                in: CGRect(x: centre - spread / 2 - 44, y: floor - 31, width: spread + 164, height: 62))
            if let mark = f.groundContact(in: box, floor: floor, height: scale) {
                c.setAlpha(1)
                c.draw(mark.image, in: mark.rect)
            }
            c.setAlpha(1)
            c.draw(f.image, in: box)
            c.restoreGState()
            FreePlayFilm.label(selection.actor.title, centre, 92, 39, .bold, 0x142d38, align: 0.5)
            FreePlayFilm.label(selection.caption, centre, 44, 29, .medium, 0x426267, align: 0.5)
        }
    }

    static func record(to url: URL) throws {
        let picks = LinePlayFilm.selections
        precondition(picks.count == 24 && Set(picks.map(\.actor)) == Set(DesktopActor.allCases))
        let rate = 30, w = 1664, h = 936
        let movie = try ReviewMovie(url: url, width: w, height: h, rate: rate)
        let c = movie.context
        c.interpolationQuality = .high
        let sky = CGGradient(
            colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            colors: [
                CGColor(srgbRed: 0.86, green: 0.904, blue: 0.898, alpha: 1),
                CGColor(srgbRed: 0.985, green: 0.986, blue: 0.976, alpha: 1),
                CGColor(srgbRed: 0.929, green: 0.94, blue: 0.928, alpha: 1),
            ] as CFArray,
            locations: [0, 0.78, 1])!
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        var total = 0
        for i in stride(from: 0, to: picks.count, by: 2) {
            let a = try Performance(picks[i], right: true, fps: rate)
            let b = try Performance(picks[i + 1], right: false, fps: rate)
            let length = min(a.motion.count, b.motion.count, 6 * rate)
            print("Performing", a.selection.actor, b.selection.actor, total, length)
            for frame in 0..<length {
                try autoreleasepool {
                    c.setFillColor(CGColor(srgbRed: 0.976, green: 0.972, blue: 0.956, alpha: 1))
                    c.fill(CGRect(x: 0, y: 0, width: w, height: h))
                    c.drawLinearGradient(sky, start: CGPoint(x: 0, y: 828), end: CGPoint(x: 0, y: 128), options: [])
                    FreePlayFilm.label("LIL LOOP", 50, 882, 40, .heavy, 0x0d6c62)
                    FreePlayFilm.label("개인기 도감", 287, 882, 38, .bold, 0x142d38)
                    FreePlayFilm.label(
                        String(format: "%02d  /  12", i / 2 + 1), 1614, 882, 30, .semibold, 0x426267, align: 1)
                    try a.draw(in: c, centre: 416, frame: frame, count: length)
                    try b.draw(in: c, centre: 1248, frame: frame, count: length)
                    c.setFillColor(CGColor(srgbRed: 0.056, green: 0.422, blue: 0.388, alpha: 1))
                    c.fill(CGRect(x: 0, y: 0, width: w * (frame + 1) / length, height: 5))
                    try movie.writeFrame()
                }
            }
            total += length
        }
        try movie.finish()
    }
}
#endif
