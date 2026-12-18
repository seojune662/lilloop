#if DEBUG
import AppKit
import LoopArt
import LoopCore
import QuartzCore

/// `LilLoop --check-throw [--out <folder>]`: the pass aimed by hand, on the
/// real controller and panel. See ThrowAim.swift.
///
/// The panel is kept invisible and takes no clicks, on a profile held in
/// memory. A scripted pointer rests on the football player, drags the
/// dotted line and lets go, through the controller's own handlers, in real
/// time. Nothing is read from the screen and no event is posted. Pictures
/// of the panel's own layers go to the folder, `.build/Review/Throw` when
/// none is named.
@MainActor enum ThrowCheck {
    static func handles(_ arguments: [String]) -> Bool {
        guard arguments.dropFirst().first == "--check-throw" else { return false }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task { @MainActor in exit(await run(arguments)) }
        app.run()
        return true
    }

    private static func run(_ arguments: [String]) async -> Int32 {
        guard let screen = NSScreen.screens.first else {
            print("No display")
            return 2
        }
        var folder = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent(".build/Review/Throw")
        if let at = arguments.firstIndex(of: "--out"), at + 1 < arguments.count {
            folder = URL(fileURLWithPath: arguments[at + 1])
        }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        var game = Game(now: Date())
        game.companion.identity = CharacterIdentity(look: .first, features: .preset(.first))
        game.preferences.desktop = DesktopOptions(view: .wall)
        game.preferences.desktop.character = .football
        game.preferences.desktop.sounds = false
        game.preferences.roaming = .wander
        game.preferences.size = 145
        let model = Model(game: game)
        let d = Director(model: model)
        let panel = d.panel
        panel.alphaValue = 0
        d.windows.enabled = false
        model.onPreferencesChanged = { [weak d] in d?.update() }
        d.playSeed = 11
        let area = screen.visibleFrame
        var pointer = CGPoint(x: area.maxX - 40, y: area.maxY - 40)
        var down = false
        d.interest.pointer = { pointer }
        d.throwAim.buttonDown = { down }
        d.update()
        model.space(\.followsCursor, false)
        model.onFreePlay?(.football)
        defer { d.suspend(true) }

        var failures = [String]()
        func expect(_ ok: Bool, _ what: String) {
            print(ok ? "ok  " : "FAIL", what)
            if !ok { failures.append(what) }
        }
        var body: PlaySimulation? { d.free?.body }
        var over: Bool { panel.holds(panel.convertPoint(fromScreen: pointer)) }
        /// A place on his body, as near the middle of the chest as the
        /// picture is solid.
        var chest: CGPoint {
            let box = panel.characterBounds
            let middle = CGPoint(x: box.midX, y: box.minY + 0.62 * box.height)
            var best = middle, least = CGFloat.infinity
            for i in 0...16 {
                for j in 0...24 {
                    let p = CGPoint(x: box.minX + box.width * CGFloat(i) / 16, y: box.minY + box.height * CGFloat(j) / 24)
                    let away = p.distance(to: middle)
                    if away < least, panel.hitCharacter(p) { best = p; least = away }
                }
            }
            return CGPoint(x: panel.frame.minX + best.x, y: panel.frame.minY + best.y)
        }

        // Pictures: what the panel draws, over a plain ground.
        var view = CGRect(x: area.minX, y: area.minY, width: 900, height: 520)
        var ground: CGFloat = 0.9
        var shots = [String: [CGImage]]()
        let colors = CGColorSpace(name: CGColorSpace.sRGB)!
        func shoot(_ name: String) {
            let scale: CGFloat = 1
            let w = Int(view.width * scale), h = Int(view.height * scale)
            guard
                let c = CGContext(
                    data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: colors,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let layer = panel.contentView?.layer
            else { return }
            c.scaleBy(x: scale, y: scale)
            c.setFillColor(CGColor(gray: ground, alpha: 1))
            c.fill(CGRect(origin: .zero, size: view.size))
            c.setFillColor(CGColor(gray: ground > 0.5 ? ground - 0.12 : ground + 0.1, alpha: 1))
            c.fill(CGRect(x: 0, y: 0, width: view.width, height: area.minY - view.minY))
            c.saveGState()
            c.translateBy(x: panel.frame.minX - view.minX, y: panel.frame.minY - view.minY)
            layer.render(in: c)
            c.restoreGState()
            // The scripted pointer: filled while its button is down.
            let mark = CGRect(x: pointer.x - view.minX - 5, y: pointer.y - view.minY - 5, width: 10, height: 10)
            c.setStrokeColor(CGColor(red: 0.1, green: 0.4, blue: 0.95, alpha: 1))
            c.setFillColor(CGColor(red: 0.1, green: 0.4, blue: 0.95, alpha: 0.85))
            c.setLineWidth(2)
            if down { c.fillEllipse(in: mark) } else { c.strokeEllipse(in: mark) }
            if let image = c.makeImage() { shots[name, default: []].append(image) }
        }

        /// Real time, sixty looks a second, as the panel's own timer does.
        var quiet = false
        @discardableResult func run(
            _ seconds: Double, keep: String? = nil, every: Int = 1, move: ((Double) -> CGPoint)? = nil,
            until done: (() -> Bool)? = nil
        ) async -> Bool {
            let start = CACurrentMediaTime()
            var n = 0
            while CACurrentMediaTime() - start < seconds {
                if done?() == true { return true }
                // The invisible panel must never take a real click.
                panel.permitsDrag = false
                if let move { pointer = move(min(1, (CACurrentMediaTime() - start) / seconds)) }
                if down { d.carry(pointer) } else if !quiet { d.hover(over) }
                if let keep, n % every == 0 { shoot(keep) }
                n += 1
                try? await Task.sleep(for: .milliseconds(16))
            }
            return done?() ?? true
        }
        func ease(_ t: Double) -> CGFloat { CGFloat(t * t * (3 - 2 * t)) }
        func path(from a: CGPoint, to b: CGPoint) -> (Double) -> CGPoint {
            { t in a.interpolate(to: b, amount: ease(t)) }
        }
        func inside(_ p: CGPoint) -> CGPoint {
            CGPoint(x: min(area.maxX - 30, max(area.minX + 30, p.x)), y: min(area.maxY - 30, max(area.minY + 12, p.y)))
        }
        let away = pointer
        /// The pointer comes to him and stays until the ball is up.
        func raise(_ label: String, keep: String? = nil) async -> Bool {
            let ready = await run(14, until: { body?.canTakeAim == true && body?.isAiming == false })
            guard ready else {
                expect(false, "\(label): free to take aim within 14 s")
                return false
            }
            // As a hand does, it goes after him while he is still pulling
            // up, and lies still once he stands under it.
            pointer = chest
            let began = CACurrentMediaTime()
            let up = await run(5, keep: keep, every: 3, until: {
                if body?.isAiming == true { return true }
                if !over { pointer = chest }
                return false
            })
            let took = CACurrentMediaTime() - began
            expect(up && took > 0.38 && took < 2.4, "\(label): ball comes up after the pointer rests (\(String(format: "%.2f", took)) s)")
            if !up {
                let aim = d.throwAim
                print(
                    "    over", over, "invited", aim.invited, "spent", aim.spent, "rested", aim.rested != nil, "pressed",
                    aim.pressed != nil, "can", body?.canTakeAim as Any, "grip", d.grip != nil, "doing",
                    body?.trickTitle ?? d.free?.activity ?? "no free play", "bounds", panel.characterBounds, "pointer",
                    panel.convertPoint(fromScreen: pointer))
            }
            return up
        }
        /// Lets go, then follows the ball until he has it again.
        func follow(_ label: String, target: CGPoint?, keep: String) async {
            guard let h = body?.sample.height else { return }
            let released = CACurrentMediaTime()
            var appeared: Double?
            var nearest = CGFloat.infinity, turned: CGFloat = 0, last: CGFloat?
            var nose: CGFloat = 0, looks = 0, farthest: CGFloat = 0
            var spiral = (from: 0.0, to: 0.0)
            var before: CGPoint?
            let home = d.foot
            await run(1.5, keep: keep, every: 2, until: {
                guard let ball = body?.sample.ball else { return false }
                let now = CACurrentMediaTime()
                if appeared == nil {
                    appeared = now - released
                    spiral = (now, now)
                }
                if let target { nearest = min(nearest, ball.center.distance(to: target)) }
                farthest = max(farthest, abs(ball.center.x - home.x))
                defer { before = ball.center; last = ball.roll }
                // Until it meets something: turning about its length, point first.
                guard ball.spirals else { return false }
                spiral.to = now
                if let last { turned += abs(ball.roll - last) }
                if let before, before.distance(to: ball.center) > 2 {
                    let along = atan2(ball.center.y - before.y, ball.center.x - before.x)
                    nose = max(nose, abs((ball.angle - along).remainder(dividingBy: 2 * .pi)))
                    looks += 1
                }
                return false
            })
            expect(
                appeared.map { $0 > 0.12 && $0 < 0.42 } ?? false,
                "\(label): the ball leaves the hand a moment after letting go (\(appeared.map { String(format: "%.2f", $0) } ?? "never") s)")
            if target != nil {
                expect(nearest < 0.3 * h, "\(label): it flies through where the pointer was (\(Int(nearest)) pt off, body \(Int(h)) pt)")
                expect(turned > 2 * 2 * .pi, "\(label): it turns right round more than twice on the way")
            }
            let air = spiral.to - spiral.from
            expect(
                air > 0.05 && turned / CGFloat(air) > 20,
                "\(label): it turns about its length in the air (\(String(format: "%.1f", turned / (2 * .pi))) turns in \(String(format: "%.2f", air)) s)")
            expect(looks >= 3 && nose < 0.2, "\(label): point first along its path (\(String(format: "%.2f", nose)) rad off over \(looks) looks)")
            expect(farthest > 0.8 * h, "\(label): it goes somewhere (\(Int(farthest)) pt)")
            let fetched = await run(16, keep: keep + "-fetch", every: 20, until: {
                body?.sample.ball == nil && body?.isPlayingCatch == false
            })
            expect(fetched, "\(label): he goes after it and has it again (\(String(format: "%.1f", CACurrentMediaTime() - released)) s)")
        }

        // 0. Free play is up and he is on his feet.
        let started = await run(10, until: { body?.canTakeAim == true })
        expect(started && body?.actor == .football && panel.actor == .football, "free play runs with the football player")
        guard started, let height = body?.sample.height else {
            print("FAILED before the first aim")
            return 1
        }
        await run(0.6)

        // 1. A pointer that lies still while he comes under it asks nothing.
        pointer = chest
        for _ in 0..<70 {
            d.hover(false)
            try? await Task.sleep(for: .milliseconds(16))
        }
        quiet = true
        for _ in 0..<50 {
            d.hover(true)
            try? await Task.sleep(for: .milliseconds(16))
        }
        quiet = false
        expect(body?.isAiming == false, "a pointer lying still under him raises nothing")
        pointer = away
        await run(0.3)

        // 2. Resting on him: the ball comes up, the line shows, he stays.
        view = CGRect(x: max(area.minX, d.foot.x - 260), y: area.minY - 14, width: 900, height: 520)
        view.origin.x = min(view.minX, area.maxX - view.width)
        let stood = d.foot
        if await raise("first", keep: "1-raise") {
            await run(0.5, keep: "1-raise", every: 3)
            expect(panel.showsAim && panel.holdsPointer, "the dotted line is drawn and the pointer keeps hold of him")
            expect(d.foot.distance(to: stood) < 0.25 * height, "he stays where he was (\(Int(d.foot.distance(to: stood))) pt)")
            let offered = body?.passPreview(gap: 12)
            let room = panel.frame.insetBy(dx: -1, dy: -1)
            expect(offered?.dots.allSatisfy(room.contains) == true, "the panel has grown to hold the whole line")
            expect((offered?.dots.count ?? 0) > 8 && offered?.landing != nil, "a line is offered before any drag (\(offered?.dots.count ?? 0) dots)")

            // 3. Press and drag: the line follows the pointer.
            d.press(pointer)
            down = true
            expect(d.grip == nil && d.throwAim.pressed != nil, "the button takes hold of the aim, not of him")
            // To the side with more room, so that it has a flight to be measured.
            let side: CGFloat = d.foot.x < area.midX ? 1 : -1
            let target = inside(CGPoint(x: d.foot.x + side * 3.3 * height, y: d.foot.y + 1.9 * height))
            await run(0.9, keep: "2-aim", every: 5, move: path(from: pointer, to: target))
            await run(0.5, keep: "2-aim", every: 6)
            let line = body?.passPreview(gap: 6)
            let miss = line?.dots.map { $0.distance(to: target) }.min() ?? .infinity
            expect(miss < 9, "the line passes through the pointer (\(String(format: "%.1f", miss)) pt off)")
            expect(body?.sample.motion.facesRight == (side > 0), "he faces the side he aims to")
            expect(body?.sample.motion.pass.map { $0.presence > 0.9 } ?? false, "the throwing pose is fully up")

            // 4. Let go.
            d.release(pointer)
            down = false
            expect(body?.isThrowing == true && d.grip == nil, "letting go throws")
            await follow("first", target: target, keep: "3-throw")
        }

        // 5. The other way, far and low, on a dark ground.
        ground = 0.2
        if await raise("second") {
            view = CGRect(x: d.foot.x - 640, y: area.minY - 14, width: 900, height: 520)
            view.origin.x = max(area.minX, min(view.minX, area.maxX - view.width))
            d.press(pointer)
            down = true
            // Against the way he faces.
            let side: CGFloat = body?.sample.motion.facesRight == true ? -1 : 1
            let target = inside(CGPoint(x: d.foot.x + side * 5.2 * height, y: d.foot.y + 0.55 * height))
            await run(0.8, keep: "4-left", every: 5, move: path(from: pointer, to: target))
            await run(0.5, keep: "4-left", every: 6)
            expect(body?.sample.motion.facesRight == (side > 0), "he turns to throw the other way")
            d.release(pointer)
            down = false
            expect(body?.isThrowing == true, "second: letting go throws")
            await follow("second", target: nil, keep: "5-throw-left")
        }

        // 6. A click with the ball up throws the line as offered.
        pointer = away
        await run(0.3)
        if await raise("click") {
            await run(0.3)
            d.press(pointer)
            down = true
            await run(0.08)
            d.release(pointer)
            down = false
            expect(body?.isThrowing == true, "a click throws the offered line")
            await follow("click", target: nil, keep: "6-click")
        }

        // 7. Leaving lowers it again.
        pointer = away
        await run(0.3)
        if await raise("leave") {
            pointer = away
            await run(0.2)
            expect(body?.isAiming == true, "a moment off him keeps the ball up")
            await run(0.45)
            expect(body?.isAiming == false && !panel.holdsPointer, "leaving lowers the ball")
            await run(0.4)
            expect(!panel.showsAim, "and takes the line away")
        }

        // 8. Pressed at once, he is picked up as before.
        let free = await run(14, until: { body?.canTakeAim == true })
        if free {
            pointer = chest
            d.hover(over)
            d.press(pointer)
            down = true
            let lifted = CGPoint(x: pointer.x + 30, y: pointer.y + 140)
            await run(0.5, move: path(from: pointer, to: lifted))
            expect(d.grip?.lifted == true && d.throwAim.pressed == nil, "pressed before the ball is up, he is picked up as before")
            d.release(pointer)
            down = false
            expect(d.grip == nil, "and put down")
            pointer = away
            await run(2.5)
        }

        // 9. The hand goes quiet (the panel stops looking): the ball comes down.
        if await raise("quiet") {
            quiet = true
            await run(1.0)
            quiet = false
            expect(body?.isAiming == false, "an aim nobody tends is lowered")
            pointer = away
            await run(0.4)
        }

        // 10. Nobody takes it up: lowered after a while, and not raised again at once.
        if await raise("patience") {
            let lowered = await run(ThrowAim.patience + 1.2, until: { body?.isAiming == false })
            expect(lowered, "an aim nobody takes up is lowered")
            await run(1.2)
            expect(body?.isAiming == false, "and stays down while the pointer lies there")
        }

        // The ball by itself, as it is painted in the air: level, nose up and
        // coming down the other way, an eighth of a turn about its length
        // at a time. The light stays where it is while the ball turns.
        var turn = [CGImage]()
        for angle: CGFloat in [0, 0.75, -2.5, .pi / 2] {
            for i in 0..<8 {
                guard
                    let tile = CGContext(
                        data: nil, width: 220, height: 170, bitsPerComponent: 8, bytesPerRow: 220 * 4, space: colors,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                else { continue }
                tile.setFillColor(CGColor(gray: 0.92, alpha: 1))
                tile.fill(CGRect(x: 0, y: 0, width: 220, height: 170))
                if let ball = FootballShot.paint(angle: angle, roll: CGFloat(i) * .pi / 4, pixels: 800) {
                    let side = CGFloat(ball.width)
                    tile.draw(ball, in: CGRect(x: 110 - side / 2, y: 85 - side / 2, width: side, height: side))
                } else {
                    expect(false, "the ball can be painted by itself")
                }
                if let image = tile.makeImage() { turn.append(image) }
            }
        }
        // And at the size it has on the desktop, twice over.
        for i in 0..<8 {
            guard
                let tile = CGContext(
                    data: nil, width: 220, height: 170, bitsPerComponent: 8, bytesPerRow: 220 * 4, space: colors,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { continue }
            tile.setFillColor(CGColor(gray: i < 4 ? 0.92 : 0.2, alpha: 1))
            tile.fill(CGRect(x: 0, y: 0, width: 220, height: 170))
            if let ball = FootballShot.paint(angle: 0.35, roll: CGFloat(i) * .pi / 4, pixels: 288) {
                let side = CGFloat(ball.width)
                tile.interpolationQuality = .none
                tile.draw(ball, in: CGRect(x: 110 - side, y: 85 - side, width: side * 2, height: side * 2))
            }
            if let image = tile.makeImage() { turn.append(image) }
        }
        shots["0-ball"] = turn

        for (name, frames) in shots {
            guard let first = frames.first else { continue }
            let columns = min(frames.count, name == "0-ball" ? 8 : 4), rows = (frames.count + columns - 1) / columns
            let w = first.width, h = first.height
            guard
                let sheet = CGContext(
                    data: nil, width: w * columns, height: h * rows, bitsPerComponent: 8, bytesPerRow: 0, space: colors,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { continue }
            sheet.setFillColor(CGColor(gray: 0.5, alpha: 1))
            sheet.fill(CGRect(x: 0, y: 0, width: w * columns, height: h * rows))
            for (i, frame) in frames.enumerated() {
                sheet.draw(frame, in: CGRect(x: (i % columns) * w, y: (rows - 1 - i / columns) * h, width: w, height: h))
            }
            if let image = sheet.makeImage() {
                try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?
                    .write(to: folder.appendingPathComponent(name + ".png"))
            }
        }
        print("Pictures:", folder.path, shots.keys.sorted())
        print(failures.isEmpty ? "Throw check OK" : "Throw check FAILED: \(failures.count)")
        return failures.isEmpty ? 0 : 1
    }
}
#endif
