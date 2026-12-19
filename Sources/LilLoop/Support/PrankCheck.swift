#if DEBUG
import AppKit
import ApplicationServices
import LoopCore
import LoopArt

/// 장난 모드 on a real scroll bar of another process.
///
///     LilLoop --test-prank [--drawn [--stuck]] [--overlay] [--show] [--hold 6]
///     LilLoop --test-prank --electron <Electron binary> <fixture app folder>
///
/// A copy of this binary in a throwaway bundle shows one plain window and
/// never comes to the front. The game runs beside it with an in-memory
/// profile. Only that copy is read and scrolled, and the pointer is not
/// touched. Without an existing Accessibility permission the check is
/// skipped (exit 77).
///
/// Plain: a scroll view, which reports its bars; they are set through
/// Accessibility and no input is posted. `--drawn`: a pane that paints its
/// own scroll bar, as a web page does, and reports none; the knob is found
/// in a picture and scroll steps are posted to that one window.
/// `--stuck`: the drawn knob is only a picture of one and does not move
/// when pulled; the hand has to let go and leave that place alone.
/// `--electron`: the same against a real Electron window, whose page has a
/// styled scroll bar and writes how far it is scrolled to `state.json`.
@MainActor enum PrankCheck {
    private struct Failed: Error, CustomStringConvertible { let description: String }
    private struct Skipped: Error { let reason: String }
    private static let identifier = "studio.lilloop.prank-fixture"
    private static let content = CGSize(width: 300, height: 190)
    private static let document = CGSize(width: 1200, height: 560)
    private static var stage: NSWindow?
    private static var pane: NSScrollView?
    private static var drawn: DrawnPane?

    /// A side pane as a web app draws one. Accessibility sees no scroll
    /// bar in it; it scrolls when a scroll step arrives over it.
    private final class DrawnPane: NSView {
        static let size = CGSize(width: 420, height: 260)
        static let side: CGFloat = 200
        static let page: CGFloat = 1000
        static var most: CGFloat { page - size.height }
        static var knobLength: CGFloat { (size.height - 4) * size.height / page }
        /// The knob's top edge, down from the top of the pane.
        static func knobTop(scrolled: CGFloat) -> CGFloat { 2 + scrolled / most * (size.height - 4 - knobLength) }
        var top: CGFloat = 0 { didSet { needsDisplay = true } }
        /// Looks like a knob and is not one.
        var stuck = false
        /// Scroll steps that arrived over the side pane.
        var steps = 0
        override var isFlipped: Bool { true }
        override func draw(_ dirty: CGRect) {
            func grey(_ v: CGFloat) -> NSColor { NSColor(srgbRed: v / 255, green: v / 255, blue: v / 255, alpha: 1) }
            NSColor.white.setFill()
            bounds.fill()
            grey(245).setFill()
            CGRect(x: 0, y: 0, width: Self.side, height: bounds.height).fill()
            grey(229).setFill()
            CGRect(x: Self.side, y: 0, width: 1.5, height: bounds.height).fill()
            for row in 0..<25 {
                grey(row % 3 == 0 ? 60 : 150).setFill()
                let line = CGRect(x: 14, y: CGFloat(row) * 40 + 14 - top, width: 90 + CGFloat(row * 37 % 70), height: 9)
                NSBezierPath(roundedRect: line, xRadius: 3, yRadius: 3).fill()
            }
            grey(200).setFill()
            let knob = CGRect(x: Self.side - 7, y: Self.knobTop(scrolled: top), width: 5, height: Self.knobLength)
            NSBezierPath(roundedRect: knob, xRadius: 2.5, yRadius: 2.5).fill()
            for row in 0..<6 {
                grey(row == 0 ? 40 : 170).setFill()
                CGRect(x: Self.side + 20, y: 20 + CGFloat(row) * 26, width: row == 0 ? 120 : 170, height: 8).fill()
            }
        }
        override func scrollWheel(with event: NSEvent) {
            // As a page does: only what lies under the step scrolls.
            guard convert(event.locationInWindow, from: nil).x < Self.side else { return }
            steps += 1
            if !stuck { top = min(Self.most, max(0, top - event.scrollingDeltaY)) }
        }
    }

    static func handles(_ arguments: [String]) -> Bool {
        switch arguments.dropFirst().first {
        case "--prank-fixture": fixture(Array(arguments.dropFirst(2)))
        case "--test-prank": test(Array(arguments.dropFirst(2)))
        default: return false
        }
        return true
    }

    // MARK: The other app

    private static func fixture(_ arguments: [String]) {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        guard arguments.count >= 3, let x = Double(arguments[0]), let y = Double(arguments[1]) else { exit(2) }
        let report = URL(fileURLWithPath: arguments[2])
        let paints = arguments.contains("--drawn")
        let window = NSWindow(
            contentRect: CGRect(origin: CGPoint(x: x, y: y), size: paints ? DrawnPane.size : content),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.title = "LIL LOOP · Prank fixture"
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        if paints {
            let view = DrawnPane(frame: CGRect(origin: .zero, size: DrawnPane.size))
            view.stuck = arguments.contains("--stuck")
            window.contentView = view
            drawn = view
        }
        let scroll = NSScrollView(frame: CGRect(origin: .zero, size: content))
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = false
        scroll.scrollerStyle = arguments.contains("--overlay") ? .overlay : .legacy
        let page = NSView(frame: CGRect(origin: .zero, size: document))
        for index in 0..<14 {
            let line = NSTextField(labelWithString: "줄 \(index + 1) · 스크롤되는 내용입니다. 옆으로도 길게 이어집니다.")
            line.frame = CGRect(x: 14, y: document.height - CGFloat(index + 1) * 38, width: 900, height: 20)
            page.addSubview(line)
        }
        scroll.documentView = page
        if !paints {
            window.contentView = scroll
            pane = scroll
        }
        window.orderFrontRegardless()
        stage = window
        Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { _ in
            MainActor.assumeIsolated {
                if let drawn {
                    try? Data("\(drawn.stuck ? drawn.steps : 0) \(drawn.top)\n".utf8).write(to: report, options: .atomic)
                    return
                }
                guard let pane else { return }
                let seen = pane.documentVisibleRect
                // From the top of the page, as a reader would count it.
                let line = "\(seen.minX) \(document.height - seen.maxY)\n"
                try? Data(line.utf8).write(to: report, options: .atomic)
            }
        }
        // The parent closing the pipe ends this process as well.
        Thread.detachNewThread {
            while let line = readLine() {
                let words = line.split(separator: " ").map(String.init)
                Task { @MainActor in
                    if words.first == "front" {
                        stage?.orderFrontRegardless()
                        return
                    }
                    if words.first == "scroll", words.count == 2, let down = Double(words[1]), let drawn {
                        drawn.top = down
                        return
                    }
                    guard words.first == "scroll", words.count == 2, let down = Double(words[1]), let pane else { exit(0) }
                    let y = document.height - pane.contentSize.height - down
                    pane.contentView.scroll(to: CGPoint(x: 0, y: max(0, y)))
                    pane.reflectScrolledClipView(pane.contentView)
                }
            }
            exit(0)
        }
        app.run()
    }

    // MARK: The game

    private static func test(_ arguments: [String]) {
        // Each line as it happens, also into a file.
        setvbuf(stdout, nil, _IOLBF, 0)
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task { @MainActor in
            do {
                try await run(arguments)
                exit(0)
            } catch let skipped as Skipped {
                print("skipped:", skipped.reason)
                exit(77)
            } catch {
                print("Prank check failed:", error)
                exit(1)
            }
        }
        app.run()
    }

    private static func check(_ condition: Bool, _ description: String) throws {
        guard condition else { throw Failed(description: description) }
        print("ok", description)
    }

    private static func run(_ arguments: [String]) async throws {
        guard AXIsProcessTrusted() else { throw Skipped(reason: "this process has no Accessibility permission") }
        guard !WindowStack.screenLocked else { throw Skipped(reason: "the screen is locked") }
        guard let display = NSScreen.screens.first, let binary = Bundle.main.executableURL else {
            throw Failed(description: "no screen")
        }
        let area = display.visibleFrame
        guard area.width >= 900, area.height >= 500 else { throw Skipped(reason: "display too small") }
        let paints = arguments.contains("--drawn")
        let electron = arguments.firstIndex(of: "--electron").flatMap {
            arguments.indices.contains($0 + 2) ? (binary: arguments[$0 + 1], folder: arguments[$0 + 2]) : nil
        }
        /// The knob has to be found in a picture.
        let sight = paints || electron != nil
        if sight, !CGPreflightScreenCaptureAccess() || !CGPreflightPostEventAccess() {
            throw Skipped(reason: "this process may not take pictures of windows or post scroll steps")
        }
        // Away from the player's pointer: a real scroll would stop the pull.
        var origin = CGPoint(x: area.minX + 260, y: area.minY + 4)
        if CGRect(x: origin.x - 260, y: area.minY, width: 700, height: 320).contains(NSEvent.mouseLocation) {
            origin.x = area.maxX - content.width - 120
        }

        let files = FileManager.default
        let bundle = files.temporaryDirectory.appendingPathComponent("LilLoopPrankFixture-\(UUID().uuidString).app")
        let folder = bundle.appendingPathComponent("Contents/MacOS")
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: bundle) }
        let plist: [String: Any] = [
            "CFBundleIdentifier": identifier, "CFBundleName": "Prank fixture", "CFBundleExecutable": "Fixture",
            "CFBundlePackageType": "APPL", "LSUIElement": true,
        ]
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            .write(to: bundle.appendingPathComponent("Contents/Info.plist"))
        try files.copyItem(at: binary, to: folder.appendingPathComponent("Fixture"))
        var report = bundle.appendingPathComponent("scrolled.txt")

        let child = Process()
        let pipe = Pipe()
        child.executableURL = folder.appendingPathComponent("Fixture")
        child.arguments = ["--prank-fixture", "\(origin.x)", "\(origin.y)", report.path]
        if arguments.contains("--overlay") { child.arguments?.append("--overlay") }
        if paints { child.arguments?.append("--drawn") }
        let stuck = paints && arguments.contains("--stuck")
        if stuck { child.arguments?.append("--stuck") }
        if let electron {
            let out = bundle.appendingPathComponent("out")
            try files.createDirectory(at: out, withIntermediateDirectories: true)
            report = out.appendingPathComponent("state.json")
            child.executableURL = URL(fileURLWithPath: electron.binary)
            child.arguments = [electron.folder, "--user-data-dir=" + bundle.appendingPathComponent("profile").path, out.path]
            var environment = ProcessInfo.processInfo.environment
            environment["LIFE"] = "240"
            environment["X"] = "\(Int(origin.x))"
            environment["Y"] = "\(Int(display.frame.maxY - origin.y - 420))"
            environment["SIDE"] = "2000"
            child.environment = environment
            child.standardOutput = FileHandle.nullDevice
            child.standardError = FileHandle.nullDevice
        }
        child.standardInput = pipe
        try child.run()
        defer { child.terminate() }
        let other = child.processIdentifier
        func tell(_ line: String) {
            if electron != nil {
                // The Electron fixture looks for this file and comes forward, without focus.
                if line == "front" { try? Data().write(to: report.deletingLastPathComponent().appendingPathComponent("front")) }
                return
            }
            pipe.fileHandleForWriting.write(Data((line + "\n").utf8))
        }
        func wait(_ milliseconds: Int) async throws { try await Task.sleep(for: .milliseconds(milliseconds)) }
        func until(_ limit: Double, _ condition: () -> Bool) async throws -> Bool {
            let end = CACurrentMediaTime() + limit
            while CACurrentMediaTime() < end {
                if condition() { return true }
                try await wait(20)
            }
            return condition()
        }
        /// How far the fixture says it is scrolled: right, and down from the top.
        func state() -> [String: Any]? {
            (try? Data(contentsOf: report)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        }
        func scrolled() -> CGPoint? {
            if electron != nil { return (state()?["side"] as? Double).map { CGPoint(x: 0, y: $0) } }
            guard let text = try? String(contentsOf: report, encoding: .utf8) else { return nil }
            let numbers = text.split(separator: " ").compactMap { Double($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            return numbers.count == 2 ? CGPoint(x: numbers[0], y: numbers[1]) : nil
        }

        var game = Game(now: Date())
        game.preferences.desktop = DesktopOptions(view: .wall)
        game.preferences.desktop.character = .football
        game.preferences.desktop.followsCursor = false
        game.preferences.roaming = .wander
        game.preferences.size = 120
        // A drawn knob is only looked for by a player who lets the app look at windows.
        if sight {
            game.monitoring.automaticPlatforms = true
            game.monitoring.platformReader = .screen
        }
        game.companion.identity = CharacterIdentity(look: .first, features: .preset(.first))
        let m = Model(game: game)
        let d = Director(model: m)
        m.onPreferencesChanged = { [weak d] in d?.update() }
        d.windows.enabled = true
        d.windows.onlyOwners = [other]
        let monitor = ActivityObserver(model: m)
        d.update()
        defer {
            monitor.reset()
            d.suspend(true)
        }
        guard let yard = d.field else { throw Failed(description: "no desktop panel") }
        // Whenever another app comes to the front: who, and whether the
        // player had just pressed the mouse there.
        let watcher = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { note in
            let who = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
            let pressed = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .leftMouseDown)
            let key = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown)
            print(
                "came to the front:", who == other ? "the fixture" : who == getpid() ? "this check" : "another app",
                String(format: "at %.2f, a real press %.2f s and a real key %.2f s before, pointer", Date().timeIntervalSince1970, pressed, key),
                NSEvent.mouseLocation)
        }
        defer { NSWorkspace.shared.notificationCenter.removeObserver(watcher) }
        let h = yard.height

        var settled = [CGRect]()
        let opened = try await until(electron == nil ? 5 : 20) {
            let now = d.visibleWindows().filter { $0.owner == other }.map(\.frame)
            defer { settled = now }
            return now.count == 1 && now == settled && scrolled() != nil
        }
        guard opened, let window = d.visibleWindows().first(where: { $0.owner == other }) else {
            throw Failed(description: "fixture window missing")
        }
        try check(
            (electron != nil || NSRunningApplication(processIdentifier: other)?.bundleIdentifier == identifier) && window.usable
                && NSWorkspace.shared.frontmostApplication?.processIdentifier != other,
            "the fixture is an ordinary app in the background")
        // Part of the way down, so that the knob is where a hand gets to.
        let first: CGFloat = electron != nil ? 2000 : paints ? 620 : 190
        tell("scroll \(first)")
        guard try await until(3, { abs((scrolled()?.y ?? 0) - first) < 1 }) else {
            throw Failed(description: "fixture did not scroll to its starting place")
        }
        let start = try scrolled() ?? { throw Failed(description: "no report") }()
        /// Where the drawn pane's knob really is on the desktop: its lower edge.
        func drawnKnob() -> CGFloat? {
            guard paints, let top = scrolled()?.y else { return nil }
            return window.frame.minY + DrawnPane.size.height - DrawnPane.knobTop(scrolled: top) - DrawnPane.knobLength
        }

        /// Beside the upright bar, on the floor: at the window's right
        /// edge, or at the edge of the drawn side pane.
        func begin(seed: UInt64) {
            d.resetPlay()
            d.playSeed = seed
            d.landing = nil
            d.foot = yard.ground(
                at: electron != nil ? window.frame.minX + 240 + 0.3 * h
                    : paints ? window.frame.minX + DrawnPane.side + 0.3 * h : window.frame.maxX - 16 - 0.27 * h)
            m.onFreePlay?(.football)
            if arguments.contains("--show") { tell("front") }
        }

        // 1. Off: nothing is looked for and nothing moves.
        begin(seed: 11)
        try check(d.free != nil && !m.space.meddles, "free play runs with the switch off")
        try await wait(3500)
        try check(
            d.free?.prank.searches == 0 && d.free?.prank.writes == 0 && d.free?.prank.steps == 0 && scrolled() == start,
            "off: no scroll bar is looked for and nothing scrolls")

        // 2. On: it takes hold of the knob and the other app really scrolls.
        m.space(\.meddles, true)
        try check(try await until(4) { m.trusted }, "the switch finds the Accessibility permission")
        var farthest: CGFloat = 0, slip: CGFloat = 0, held = 0, pulls = 0
        var drift: CGFloat = 0, apart: CGFloat = 0
        var pointer: (at: CGPoint, since: Double)?
        var jumped = false
        var seen = [Handle]()
        var attempt: UInt64 = 0
        let deadline = CACurrentMediaTime() + 150
        var started = CACurrentMediaTime()
        let switched = started
        var ended: Double?
        var gone: Double?
        var announced = false
        while CACurrentMediaTime() < deadline {
            try await wait(8)
            let now = CACurrentMediaTime()
            guard let free = d.free else {
                // Between one session and the next for a frame or two.
                if gone == nil { gone = now }
                if let was = gone, now - was > 1 {
                    attempt += 1
                    begin(seed: 11 + attempt)
                    started = now
                    gone = now
                }
                continue
            }
            gone = nil
            if seen.isEmpty, !free.body.handles.isEmpty {
                seen = free.body.handles
                print("knobs in sight:", seen.map { "\($0.axis) knob \($0.knob) track \($0.track)" })
            }
            if free.body.hauls > pulls, arguments.contains("--show") {
                // For a picture of it: the player's own windows may lie over the fixture.
                tell("front")
                print("fixture window", window.frame)
            }
            pulls = max(pulls, free.body.hauls)
            if let tug = free.body.tug, let knob = free.body.handles.first(where: { $0.id == tug.handle }) {
                let motion = free.body.sample.motion, height = free.body.sample.height
                let hand = CGPoint(
                    x: free.body.foot.x + motion.touchAt.x * height, y: free.body.foot.y + motion.touchAt.y * height)
                if motion.touch > 0.95 {
                    held += 1
                    let gap = max(0, max(knob.knob.minX - hand.x, hand.x - knob.knob.maxX))
                        + max(0, max(knob.knob.minY - hand.y, hand.y - knob.knob.maxY))
                    slip = max(slip, gap)
                }
                farthest = max(farthest, abs(tug.travel))
                ended = nil
                if let real = drawnKnob() {
                    // The knob the hand is on against the one on the screen.
                    apart = abs(real - knob.knob.minY)
                    drift = max(drift, apart)
                }
                // The pointer only ever moves when the player moves it.
                let mouse = NSEvent.mouseLocation
                if let was = pointer, was.at != mouse,
                    CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .mouseMoved) > now - was.since + 0.5
                {
                    jumped = true
                }
                if pointer?.at != mouse { pointer = (mouse, now) }
                if !announced {
                    announced = true
                    print(
                        "pull began", String(format: "%.2f", Date().timeIntervalSince1970),
                        String(format: "%.1f s after the switch", now - switched), "foot", free.body.foot, "knob", knob.knob)
                }
            } else if announced, free.body.engagement?.act != .pull {
                // A reach that the player's own click or scroll called off
                // is not a pull. The next one is waited for.
                if ended == nil {
                    ended = now
                    print("pull ended", String(format: "%.2f", Date().timeIntervalSince1970))
                }
                if let ended, now - ended > 0.6 { break }
            }
            // It wandered off without touching it. Put it back beside the bar.
            if pulls == 0, now - started > 14 {
                attempt += 1
                begin(seed: 11 + attempt)
                started = now
            }
        }
        try check(!seen.isEmpty, "the scroll bars of the window beside it are found")
        if sight {
            print(
                "in sight at first", seen.count, "now", d.free?.body.handles.map { "\($0.id) \($0.knob) in \($0.track)" } ?? [],
                "kinds", d.free?.prank.kinds ?? ["no session"], "duds", d.free?.prank.dudCount ?? -1)
            try check(
                seen.count == 1 && seen[0].axis == .vertical && d.free?.prank.kinds == (stuck ? [] : ["wheel"]),
                stuck ? "the drawn shape was taken for a knob, and is no longer" : "the drawn knob, from a picture, and nothing else")
        } else {
            try check(seen.contains { $0.axis == .vertical } && seen.contains { $0.axis == .horizontal },
                "both the upright bar and the one lying down")
        }
        try check(pulls > 0, "it takes hold of a knob (after \(attempt) restarts)")
        try await wait(250)
        let end = try scrolled() ?? { throw Failed(description: "no report") }()
        if stuck {
            print(
                "asked for", farthest, "pt; scroll steps that arrived", end.x, "posted", d.free?.prank.steps ?? -1,
                "duds", d.free?.prank.dudCount ?? -1, "kinds", d.free?.prank.kinds ?? ["no session"])
            try check(end.x > 0 && end.y == start.y, "it pulled, and the thing that only looks like a knob did not move")
            try check(farthest < 40, "the hand let go early")
            try check(d.free?.prank.dudCount == 1 && d.free?.prank.kinds == [], "that place is given up")
            let posted = d.free?.prank.steps ?? 0
            try await wait(4000)
            try check(
                d.free?.body.handles.isEmpty != false && d.free?.prank.steps ?? posted == posted,
                "and is not offered or pulled again")
            try check(!jumped, "the pointer did not move by itself")
            print("Prank check passed")
            return
        }
        print(
            "pulled", farthest, "pt in", held, "frames; hand off the knob by at most", slip, "pt; page went from",
            start, "to", end, "searches", d.free?.prank.searches ?? -1, "writes", d.free?.prank.writes ?? -1,
            "pictures", d.free?.prank.pictures ?? -1, "steps", d.free?.prank.steps ?? -1, "gains", d.free?.prank.gains ?? [],
            "duds", d.free?.prank.dudCount ?? -1)
        try check(farthest >= 8, "the hand takes the knob at least 8 pt")
        try check(abs(end.y - start.y) > 12 || abs(end.x - start.x) > 12, "the other app's page really scrolled")
        try check(slip < 16, "the hand stays on the knob while it pulls")
        if sight {
            try check(d.free?.prank.writes == 0 && d.free?.prank.steps ?? 0 > 0, "scrolled by steps to that window alone")
            if paints {
                print("drawn knob and the one in the hand: apart by at most", drift, "pt, at the end by", apart, "pt")
                try check(apart < 5 && drift < 24, "the hand is where the drawn knob really is")
            }
            try check(d.free?.prank.dudCount == 0, "the knob was not given up as something else")
            if electron != nil {
                print("the Electron app says: accessibility", state()?["ax"] ?? "?", "focus", state()?["focus"] ?? "?")
                try check(state()?["ax"] as? Bool == false, "the Electron app's accessibility was not woken")
            }
        } else {
            try check(d.free?.prank.steps == 0, "a bar that reports itself is set directly: no input is posted")
        }
        try check(!jumped, "the pointer did not move by itself")
        // The player may have changed apps meanwhile. Ours never does it.
        let ahead = NSWorkspace.shared.frontmostApplication?.processIdentifier
        if ahead == other || ahead == getpid() {
            print("in front:", ahead == other ? "the fixture" : "this check", "pointer", NSEvent.mouseLocation, "fixture", window.frame)
        }
        try check(ahead != other && ahead != getpid(), "neither the fixture nor this check came to the front")

        // 3. Off again: it lets go of everything.
        let rest = scrolled()
        m.space(\.meddles, false)
        let writes = d.free?.prank.writes ?? 0, steps = d.free?.prank.steps ?? 0
        let pictures = d.free?.prank.pictures ?? 0
        try await wait(2500)
        try check(
            d.free?.body.handles.isEmpty != false && d.free?.prank.writes ?? writes == writes
                && d.free?.prank.steps ?? steps == steps && d.free?.prank.pictures ?? pictures == pictures
                && scrolled() == rest,
            "off again: no knob is offered, no picture is taken and nothing more scrolls")
        if let hold = arguments.firstIndex(of: "--hold").flatMap({ arguments.indices.contains($0 + 1) ? Double(arguments[$0 + 1]) : nil }) {
            try await wait(Int(hold * 1000))
        }
        print("Prank check passed")
    }
}
#endif
