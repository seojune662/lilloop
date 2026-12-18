import AppKit
import LoopArt
import LoopCore

/// The cast's checks, from the command line.
///
///     LilLoop --cast-sheet <character> …    pictures and measurements. See CastSheet.
///     LilLoop --cast-live <character>… | all --profile-sandbox [--out <folder>]
///     LilLoop --cast-guide                  where the landing line is drawn. See GuideCheck.
///
/// `--cast-live` is the application itself, started with a profile kept in
/// memory, with the character on the desktop. For each character named it
/// right-clicks the character, reads the menu that opens, chooses the first
/// thing on it that touches the character, and watches the desktop for a
/// turn in answer; then it waits for a turn the character does by itself,
/// and clicks it once. Debug builds only: it never opens a save.
enum CastCheck {
    @MainActor static func handles(_ arguments: [String]) -> Bool {
        switch arguments.dropFirst().first {
        case "--cast-sheet":
            exit(CastSheet.run(Array(arguments.dropFirst(2))))
        case "--cast-guide":
            exit(GuideCheck.run())
        case "--cast-live":
            #if DEBUG
            guard arguments.contains("--profile-sandbox") else {
                print("--cast-live needs --profile-sandbox: it must not run on a real save.")
                exit(2)
            }
            CastLive.begin(arguments)
            return false
            #else
            print("--cast-live is for debug builds.")
            exit(2)
            #endif
        default:
            return false
        }
    }
}

#if DEBUG
@MainActor enum CastLive {
    /// Watches for the menu to open, and closes it again a moment later.
    /// The menu runs a loop of its own while it is up, so this is how the
    /// check gets a word in.
    @MainActor private final class Seen: NSObject {
        var menu: NSMenu?
        var picture = false
        let file: URL
        init(_ file: URL) { self.file = file }
        @objc func began(_ note: Notification) {
            guard menu == nil, let opened = note.object as? NSMenu else { return }
            menu = opened
            let timer = Timer(timeInterval: 0.25, target: self, selector: #selector(close), userInfo: nil, repeats: false)
            RunLoop.main.add(timer, forMode: .common)
        }
        @objc func close() {
            picture = CastLive.picture(ofMenuTo: file)
            menu?.cancelTrackingWithoutAnimation()
        }
    }

    private struct Finding {
        var lines = [String]()
        var failed = [String]()
    }

    static func begin(_ arguments: [String]) {
        // Whoever is at the keyboard gets it back as soon as this is up.
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        _ = NotificationCenter.default.addObserver(
            forName: NSApplication.didFinishLaunchingNotification, object: nil, queue: .main
        ) { _ in
            Task { @MainActor in exit(await run(arguments, front: front)) }
        }
    }

    private static func wait(_ seconds: Double, until done: () -> Bool) async -> Bool {
        let end = CACurrentMediaTime() + seconds
        while CACurrentMediaTime() < end {
            if done() { return true }
            try? await Task.sleep(for: .milliseconds(33))
        }
        return done()
    }

    private static func run(_ arguments: [String], front: pid_t?) async -> Int32 {
        guard let coordinator = NSApp.delegate as? Coordinator, let model = coordinator.model,
            let director = coordinator.director
        else {
            print("The application did not come up.")
            return 1
        }
        coordinator.home?.orderOut(nil)
        NSApp.setActivationPolicy(.accessory)
        if let front, let app = NSRunningApplication(processIdentifier: front) { app.activate() }
        if (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool == true {
            print("The screen is locked, and nothing on it moves. Not checked.")
            return 3
        }
        var names = [String](), folder = ".build/cast-live"
        var i = 2
        while i < arguments.count {
            let a = arguments[i]
            if a == "--out", i + 1 < arguments.count {
                folder = arguments[i + 1]
                i += 2
            } else {
                if !a.hasPrefix("--") { names.append(a) }
                i += 1
            }
        }
        let actors = names.contains("all") ? DesktopActor.allCases : names.compactMap(DesktopActor.init(rawValue:))
        guard !actors.isEmpty, actors.count == names.count || names.contains("all") else {
            print("Which characters? all, or some of: " + DesktopActor.allCases.map(\.rawValue).joined(separator: " "))
            return 2
        }
        let out = URL(fileURLWithPath: folder)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        guard model.setup == .firstMeeting else {
            print("This is not a fresh profile.")
            return 1
        }
        model.begin(name: "Sol", with: .tabby, look: .first, at: model.now)
        guard model.setup == nil else {
            print("The first run did not finish.")
            return 1
        }
        var failed = 0
        for actor in actors {
            let found = await check(actor, model, director, out)
            for line in found.lines { print("  " + line) }
            for fault in found.failed { print("  FAILED: " + fault) }
            print("\(actor.rawValue): \(found.failed.isEmpty ? "passed" : "\(found.failed.count) failed")")
            if !found.failed.isEmpty { failed += 1 }
        }
        // The rude ones follow the switch in Settings, both ways.
        model.set(\Preferences.cheeky, true)
        let on = await wait(2) { director.free?.body.isCheeky == true }
        model.set(\Preferences.cheeky, false)
        let off = await wait(2) { director.free?.body.isCheeky == false }
        print("rude turns follow the setting: \(on && off ? "yes" : "NO (on \(on), off \(off))")")
        if !(on && off) { failed += 1 }
        print(failed == 0 ? "cast-live: all \(actors.count) passed" : "cast-live: \(failed) of \(actors.count) failed")
        return failed == 0 ? 0 : 1
    }

    private static func save(_ director: Director, _ file: URL) {
        guard let view = director.panel.contentView else { return }
        let picture = director.panel.renderContents(view)
        try? picture.representation(using: .png, properties: [:])?.write(to: file)
    }

    /// A point of the character itself, on the screen.
    private static func spot(_ panel: CompanionPanel) -> CGPoint? {
        for v in [0.6, 0.5, 0.42, 0.7, 0.32, 0.8] as [CGFloat] {
            for u in [0.5, 0.42, 0.58, 0.34, 0.66] as [CGFloat] {
                let point = panel.screenPoint(u: u, v: v)
                if panel.hitCharacter(panel.convertPoint(fromScreen: point)) { return point }
            }
        }
        return nil
    }

    private static func event(_ type: NSEvent.EventType, _ point: CGPoint, in panel: CompanionPanel) -> NSEvent? {
        NSEvent.mouseEvent(
            with: type, location: panel.convertPoint(fromScreen: point), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil,
            eventNumber: 0, clickCount: 1, pressure: 1)
    }

    /// A picture of the menu as the window server shows it, when pictures
    /// of the screen are already allowed. It never asks for that.
    private static func picture(ofMenuTo file: URL) -> Bool {
        guard CGPreflightScreenCaptureAccess(),
            let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]]
        else { return false }
        let own = windows.first {
            ($0[kCGWindowOwnerPID as String] as? pid_t) == getpid()
                && ($0[kCGWindowLayer as String] as? Int) == Int(CGWindowLevelForKey(.popUpMenuWindow))
        }
        guard let number = own?[kCGWindowNumber as String] as? Int else { return false }
        let capture = Process()
        capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        capture.arguments = ["-x", "-o", "-l", String(number), file.path]
        do { try capture.run() } catch { return false }
        capture.waitUntilExit()
        return capture.terminationStatus == 0 && FileManager.default.fileExists(atPath: file.path)
    }

    /// The right mouse button on the character: the view's own handler, the
    /// director's own menu, shown by AppKit and closed again a moment later.
    private static func rightClick(_ director: Director, at point: CGPoint, picture file: URL) -> Seen {
        let seen = Seen(file)
        let panel = director.panel
        guard let handle = panel.contentView as? HandleView, let down = event(.rightMouseDown, point, in: panel)
        else { return seen }
        NotificationCenter.default.addObserver(
            seen, selector: #selector(Seen.began(_:)), name: NSMenu.didBeginTrackingNotification, object: nil)
        // Returns when the menu has closed.
        handle.rightMouseDown(with: down)
        NotificationCenter.default.removeObserver(seen)
        return seen
    }

    private static func choose(_ title: String, in menu: NSMenu) -> Bool {
        guard let index = menu.items.firstIndex(where: { $0.title == title && $0.action != nil && $0.isEnabled })
        else { return false }
        menu.performActionForItem(at: index)
        return true
    }

    /// Waits for a turn of this occasion to begin, takes a picture of the
    /// desktop panel part way through it, and says which it was.
    private static func turn(
        _ occasion: Antic.Occasion, within seconds: Double, _ model: Model, _ director: Director, picture: (String) -> URL
    ) async -> (name: String, title: String, status: String)? {
        guard await wait(seconds, until: { director.free?.body.antic?.occasion == occasion }),
            let antic = director.free?.body.antic
        else { return nil }
        _ = await wait(4) {
            guard let act = director.free?.body.motion.act, act.name == antic.name else { return true }
            return act.time >= 0.42 * act.length
        }
        save(director, picture(antic.name))
        _ = await wait(1) { model.playStatus?.contains(antic.title) == true }
        return (antic.name, antic.title, model.playStatus ?? "")
    }

    private static func check(_ actor: DesktopActor, _ model: Model, _ director: Director, _ out: URL) async -> Finding {
        var found = Finding()
        if !model.owned.contains(actor) { model.acquire(actor) }
        model.use(actor)
        if !model.roams { model.setRoaming(true) }
        let repertoire = Repertoire.of(actor, stage: model.stage)
        let names = repertoire.antics.map(\.name)
        let ready = await wait(10) {
            guard model.actor == actor, let free = director.free else { return false }
            return free.body.support != nil && free.body.repertoire.antics.map(\.name) == names && free.body.isPlayful
        }
        guard ready else {
            found.failed.append(
                "it is not on the desktop moving about (\(model.roamingNote ?? "no reason given"), "
                    + "free play \(director.free == nil ? "off" : "on"))")
            return found
        }
        found.lines.append("on the desktop as \(model.kind), with \(names.count) turns")
        func file(_ kind: String) -> (String) -> URL {
            { out.appendingPathComponent("\(actor.rawValue)-\(kind)-\($0).png") }
        }

        // The right mouse button.
        guard let point = spot(director.panel) else {
            found.failed.append("no part of the character could be found under the pointer")
            return found
        }
        let seen = rightClick(director, at: point, picture: out.appendingPathComponent("\(actor.rawValue)-menu.png"))
        let actions = model.actions
        var menu = seen.menu
        if let shown = seen.menu {
            let titles = shown.items.map { $0.isSeparatorItem ? "—" : $0.title }
            found.lines.append("right click opened: " + titles.joined(separator: " | "))
            if seen.picture { found.lines.append("picture of the menu: \(actor.rawValue)-menu.png") }
            let offered = shown.items.dropFirst().prefix(actions.count).map(\.title)
            if shown.items.first?.title != "\(model.name) · \(model.kind)" || offered != actions.map(\.title) {
                found.failed.append("the menu does not begin with the name and \(actions.map(\.title))")
            }
        } else {
            found.failed.append("the right mouse button opened no menu")
            let made = NSMenu()
            director.populate(made)
            menu = made
        }
        // The first thing on it that lays a hand on the character.
        let touching = actions.first { $0.effect == .pat || $0.effect == .nudge } ?? actions.first
        let expectsAnswer = repertoire.antics.contains { $0.occasion == .poked && !$0.cheeky }
        if let touching, let menu {
            var answer: (name: String, title: String, status: String)?
            var tries = 0
            while answer == nil, tries < 5 {
                tries += 1
                var from = menu
                if tries > 1 {
                    // Again, from a menu made the same way but not shown.
                    _ = await wait(8) { director.free?.body.antic == nil }
                    from = NSMenu()
                    director.populate(from)
                }
                guard choose(touching.title, in: from) else {
                    found.failed.append("\"\(touching.title)\" could not be chosen from the menu")
                    break
                }
                answer = await turn(.poked, within: 5, model, director, picture: file("poked"))
            }
            if let answer {
                found.lines.append(
                    "\"\(touching.title)\" was answered with \(answer.name) (\(answer.title)), try \(tries); status: \(answer.status)")
                if !answer.status.contains(answer.title) { found.failed.append("the status line did not name the turn") }
            } else if expectsAnswer {
                found.failed.append("\"\(touching.title)\" was not answered with a turn in \(tries) tries")
            } else {
                found.lines.append("\"\(touching.title)\" chosen; this character has no turn that answers a poke")
            }
        }

        // By itself.
        _ = await wait(12) { director.free?.body.antic == nil }
        let began = CACurrentMediaTime()
        if let idle = await turn(.idle, within: 60, model, director, picture: file("idle")) {
            found.lines.append(
                String(format: "by itself after %.0f s: ", CACurrentMediaTime() - began) + "\(idle.name) (\(idle.title))")
        } else if repertoire.antics.contains(where: { $0.occasion == .idle }) {
            found.failed.append("no turn of its own in a minute")
        }

        // One click of the left button.
        _ = await wait(12) { director.free?.body.antic == nil }
        if let handle = director.panel.contentView as? HandleView, let point = spot(director.panel),
            let down = event(.leftMouseDown, point, in: director.panel),
            let up = event(.leftMouseUp, point, in: director.panel)
        {
            handle.mouseDown(with: down)
            handle.mouseUp(with: up)
            if let answer = await turn(.poked, within: 5, model, director, picture: file("click")) {
                found.lines.append("a click was answered with \(answer.name) (\(answer.title))")
            } else {
                found.lines.append("a click was not answered with a turn this time")
            }
        }
        return found
    }
}
#endif

/// Where the landing line ends up on the screen, measured from the panel's
/// own layers. The panel is made and placed but never shown, so nothing
/// appears and nothing takes the keyboard.
///
/// A rigged character's panel is a wide runway that stays put while the
/// character moves inside it; a photographed one's follows the feet. The
/// line has to be right in both, wherever the foothold is.
@MainActor enum GuideCheck {
    private struct Case {
        let name: String
        let live: Bool
        /// The foothold's top edge and the landing's x, from the soles.
        let rim: CGPoint
        /// Moves of the soles after the panel was first placed.
        var walk = [CGPoint]()
        var visible = true
    }

    static func run() -> Int32 {
        _ = NSApplication.shared
        guard let screen = NSScreen.main else { print("no screen"); return 2 }
        let height: CGFloat = 82
        let field = Playground(visible: screen.visibleFrame, height: height, view: .wall)
        let start = CGPoint(x: field.visible.midX, y: field.visible.midY + 60)
        let cases = [
            Case(name: "rigged, foothold at the hand", live: true, rim: CGPoint(x: 0, y: 41)),
            Case(name: "rigged, foothold 150 below", live: true, rim: CGPoint(x: 10, y: -150)),
            Case(name: "rigged, foothold 260 below", live: true, rim: CGPoint(x: -12, y: -260)),
            Case(
                name: "rigged, carried about first", live: true, rim: CGPoint(x: 6, y: -120),
                walk: [CGPoint(x: 70, y: 30), CGPoint(x: -110, y: -45), CGPoint(x: 25, y: 80)]),
            Case(name: "rigged, foothold 420 below (out of the panel's reach)", live: true, rim: CGPoint(x: 0, y: -420), visible: false),
            Case(name: "photographed, foothold 150 below", live: false, rim: CGPoint(x: 10, y: -150)),
        ]
        var failed = 0
        for item in cases {
            let panel = CompanionPanel()
            var foot = start
            for step in [CGPoint.zero] + item.walk {
                foot = CGPoint(x: foot.x + step.x, y: foot.y + step.y)
                var state = CompanionPanel.Frame(picture: .portrait(Stage.adult.id), foot: foot, height: height)
                state.figure = PortraitPose(.adult, .wall, .lift, tick: 0)
                state.airborne = true
                if item.live { state.live = LiveMotion() }
                state.rim = CGRect(x: foot.x - 300, y: foot.y + item.rim.y - 40, width: 600, height: 40)
                state.rimX = foot.x + item.rim.x
                panel.present(state, in: field, scale: 2)
            }
            let want = CGRect(x: foot.x + item.rim.x - 40, y: foot.y + item.rim.y - 2, width: 80, height: 4)
            let found = line(in: panel)
            var ok: Bool
            if let found {
                ok = item.visible && abs(found.midY - want.midY) <= 1.5 && abs(found.minX - want.minX) <= 3
                    && abs(found.maxX - want.maxX) <= 3
            } else {
                ok = !item.visible
            }
            if !ok { failed += 1 }
            func text(_ r: CGRect) -> String { String(format: "x %.1f…%.1f y %.1f", r.minX, r.maxX, r.midY) }
            print("\(ok ? "ok  " : "FAIL") \(item.name): wanted \(item.visible ? text(want) : "nothing"), drawn \(found.map(text) ?? "nothing")")
        }
        print(failed == 0 ? "The landing line is where the foothold is." : "\(failed) wrong.")
        return failed == 0 ? 0 : 1
    }

    /// The line as the panel has drawn it, in screen points.
    private static func line(in panel: CompanionPanel) -> CGRect? {
        guard let layer = panel.contentView?.layer else { return nil }
        let w = Int(panel.frame.width), h = Int(panel.frame.height)
        guard w > 0, h > 0,
            let c = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
            let data = c.data
        else { return nil }
        layer.render(in: c)
        let pixels = data.bindMemory(to: UInt8.self, capacity: w * h * 4)
        var box: CGRect?
        for y in 0..<h {
            // Only a long level run is the line; the figure's own marks are short.
            let solid = (0..<w).filter { pixels[(y * w + $0) * 4 + 3] > 150 }
            guard solid.count >= 50, let first = solid.first, let last = solid.last else { continue }
            // Row 0 of the bitmap's memory is the top of the panel.
            let row = CGRect(x: CGFloat(first), y: CGFloat(h - 1 - y), width: CGFloat(last - first + 1), height: 1)
            box = box.map { $0.union(row) } ?? row
        }
        return box.map { $0.offsetBy(dx: panel.frame.minX, dy: panel.frame.minY) }
    }
}
