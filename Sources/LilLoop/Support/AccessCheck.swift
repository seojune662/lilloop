#if DEBUG
import AppKit
import ApplicationServices
import LoopCore
import LoopArt

/// Two real processes. This one plays the game; a copy of the same binary
/// in a throwaway bundle shows two plain AppKit windows and never comes to
/// the front. It is permitted by an ordinary app rule in an in-memory game,
/// so the real consent path is exercised. Only that copy is read, no input
/// is posted, and no profile or permission prompt is involved. Without an
/// existing Accessibility permission the check is skipped.
@MainActor enum AccessCheck {
    private struct Failed: Error, CustomStringConvertible { let description: String }
    private struct Skipped: Error { let reason: String }
    /// Content coordinates, origin at the bottom-left of each window.
    private static let upper = CGRect(x: 40, y: 230, width: 300, height: 60)
    private static let lower = CGRect(x: 90, y: 90, width: 320, height: 80)
    private static let content = CGSize(width: 480, height: 420)
    private static let offset = CGPoint(x: 360, y: -230)
    private static let identifier = "studio.lilloop.access-fixture"
    private static var stage = [NSWindow]()

    /// A plain view that reports itself as a picture, exactly at its frame.
    private final class Card: NSView {
        override func draw(_ dirtyRect: NSRect) {
            NSColor(white: 0.8, alpha: 1).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8).fill()
        }
        override func isAccessibilityElement() -> Bool { true }
        override func accessibilityRole() -> NSAccessibility.Role? { .image }
    }

    static func handles(_ arguments: [String]) -> Bool {
        switch arguments.dropFirst().first {
        case "--access-fixture": fixture(Array(arguments.dropFirst(2)))
        case "--test-access": test()
        default: return false
        }
        return true
    }

    // MARK: The other app

    private static func fixture(_ arguments: [String]) {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let values = arguments.compactMap(Double.init)
        guard values.count == 2 else { exit(2) }
        for index in 0..<2 {
            let rect = CGRect(
                x: values[0] + offset.x * CGFloat(index), y: values[1] + offset.y * CGFloat(index),
                width: content.width, height: content.height)
            let window = NSWindow(
                contentRect: rect, styleMask: [.titled, .resizable], backing: .buffered, defer: false)
            window.title = "LIL LOOP · Access fixture \(index + 1)"
            window.isReleasedWhenClosed = false
            window.hidesOnDeactivate = false
            let root = NSView(frame: CGRect(origin: .zero, size: content))
            for (name, frame) in [("upper", upper), ("lower", lower)] {
                let picture = Card(frame: frame)
                // Keep the distance from the top-left corner on a resize.
                picture.autoresizingMask = [.maxXMargin, .minYMargin]
                picture.identifier = NSUserInterfaceItemIdentifier(name)
                root.addSubview(picture)
            }
            if arguments.contains("--elements") {
                let label = NSTextField(labelWithString: "화면 속 글줄")
                label.font = .systemFont(ofSize: 16, weight: .medium)
                label.frame = CGRect(x: 30, y: 323, width: 96, height: 25)
                let button = NSButton(title: "저장하기", target: nil, action: nil)
                button.bezelStyle = .rounded
                button.frame = CGRect(x: 350, y: 245, width: 104, height: 32)
                let field = NSTextField(frame: CGRect(x: 79, y: 24, width: 240, height: 27))
                field.placeholderString = "검색"
                let symbol = NSImageView(frame: CGRect(x: 389, y: 314, width: 28, height: 28))
                symbol.image = NSImage(systemSymbolName: "bookmark.fill", accessibilityDescription: nil)
                symbol.imageScaling = .scaleProportionallyUpOrDown
                for view in [label, button, field, symbol] as [NSView] {
                    view.autoresizingMask = [.maxXMargin, .minYMargin]
                    root.addSubview(view)
                }
            }
            window.contentView = root
            window.orderFrontRegardless()
            stage.append(window)
        }
        // The parent closing the pipe ends this process as well.
        Thread.detachNewThread {
            while let line = readLine() {
                let words = line.split(separator: " ").map(String.init)
                Task { @MainActor in apply(words) }
            }
            exit(0)
        }
        app.run()
    }

    private static func apply(_ words: [String]) {
        let numbers = words.dropFirst().compactMap(Double.init)
        guard let command = words.first, let index = numbers.first.map({ Int($0) }), stage.indices.contains(index)
        else { exit(0) }
        let window = stage[index]
        switch command {
        case "move" where numbers.count == 3:
            window.setFrameOrigin(CGPoint(x: window.frame.minX + numbers[1], y: window.frame.minY + numbers[2]))
        case "size" where numbers.count == 3:
            let old = window.contentRect(forFrameRect: window.frame)
            let next = CGRect(x: old.minX, y: old.maxY - numbers[2], width: numbers[1], height: numbers[2])
            window.setFrame(window.frameRect(forContentRect: next), display: true)
        case "hide" where words.count == 3:
            window.contentView?.subviews.first { $0.identifier?.rawValue == words[2] }?.isHidden = true
        default: exit(0)
        }
    }

    // MARK: The game

    private static func test() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task { @MainActor in
            do {
                try await run()
                exit(0)
            } catch let skipped as Skipped {
                print("skipped:", skipped.reason)
                exit(77)
            } catch {
                print("Access check failed:", error)
                exit(1)
            }
        }
        app.run()
    }

    private static func check(_ condition: Bool, _ description: String) throws {
        guard condition else { throw Failed(description: description) }
        print("ok", description)
    }

    private static func near(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= 1 && abs(a.maxY - b.maxY) <= 1 && abs(a.width - b.width) <= 1
            && abs(a.height - b.height) <= 1
    }

    private static func run() async throws {
        guard AXIsProcessTrusted() else { throw Skipped(reason: "this process has no Accessibility permission") }
        guard let display = NSScreen.screens.first, let binary = Bundle.main.executableURL else {
            throw Failed(description: "no screen")
        }
        let area = display.visibleFrame
        guard area.width >= 1000, area.height >= 700 else { throw Skipped(reason: "display too small") }
        var origin = CGPoint(x: area.minX + 80, y: area.minY + 300)
        // A real scroll over a fixture window would count as input in it.
        let footprint = CGRect(
            x: origin.x - 80, y: area.minY, width: content.width + offset.x + 160, height: area.height)
        if footprint.contains(NSEvent.mouseLocation) { origin.x = area.maxX - content.width - offset.x - 60 }

        // The game only reads apps that have a bundle identifier and a rule.
        let files = FileManager.default
        let bundle = files.temporaryDirectory.appendingPathComponent("LilLoopAccessFixture-\(UUID().uuidString).app")
        let folder = bundle.appendingPathComponent("Contents/MacOS")
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: bundle) }
        let plist: [String: Any] = [
            "CFBundleIdentifier": identifier, "CFBundleName": "Access fixture", "CFBundleExecutable": "Fixture",
            "CFBundlePackageType": "APPL", "LSUIElement": true,
        ]
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            .write(to: bundle.appendingPathComponent("Contents/Info.plist"))
        try files.copyItem(at: binary, to: folder.appendingPathComponent("Fixture"))

        let child = Process()
        let pipe = Pipe()
        child.executableURL = folder.appendingPathComponent("Fixture")
        child.arguments = ["--access-fixture", "\(origin.x)", "\(origin.y)", "--elements"]
        child.standardInput = pipe
        try child.run()
        defer { child.terminate() }
        let other = child.processIdentifier
        func tell(_ line: String) { pipe.fileHandleForWriting.write(Data((line + "\n").utf8)) }
        func wait(_ milliseconds: Int) async throws { try await Task.sleep(for: .milliseconds(milliseconds)) }
        func until(_ limit: Double, _ condition: () -> Bool) async throws -> Bool {
            let end = CACurrentMediaTime() + limit
            while CACurrentMediaTime() < end {
                if condition() { return true }
                try await wait(20)
            }
            return condition()
        }

        var game = Game(now: Date())
        game.preferences.desktop = DesktopOptions(view: .wall)
        game.preferences.size = 110
        game.companion.identity = CharacterIdentity(look: .first, features: .preset(.first))
        game.monitoring.readGeometry = true
        game.monitoring.rules = [AppRule(id: identifier, name: "Fixture", useGeometry: true)]
        let m = Model(game: game)
        let d = Director(model: m)
        d.windows.enabled = true
        d.windows.onlyOwners = [other]
        let monitor = ActivityObserver(model: m)
        monitor.onLandmarks = { d.setLandmarks($0) }
        monitor.windows = { d.visibleWindows() }
        d.update()
        let pulse = Task { @MainActor in
            while !Task.isCancelled {
                monitor.poll()
                try? await Task.sleep(for: .seconds(1))
            }
        }
        defer {
            pulse.cancel()
            monitor.reset()
            d.suspend(true)
        }
        guard let yard = d.field, let handle = d.panel.contentView as? HandleView else {
            throw Failed(description: "no desktop panel")
        }

        // Window 2 is in front and overlaps the lower right of window 1.
        func frames() -> [CGRect] {
            d.visibleWindows().filter { $0.owner == other }.map(\.frame).sorted { $0.minX < $1.minX }
        }
        func number(_ index: Int) -> CGWindowID? {
            let list = d.visibleWindows().filter { $0.owner == other }.sorted { $0.frame.minX < $1.frame.minX }
            return list.indices.contains(index) ? list[index].number : nil
        }
        func screen(_ rect: CGRect, in window: CGRect, grown: CGFloat = 0) -> CGRect {
            rect.offsetBy(dx: window.minX, dy: window.minY + grown)
        }
        func read(_ index: Int) -> Landmarks? {
            guard let id = number(index) else { return nil }
            return d.accessMaps.first { $0.number == id && $0.source == other }
        }
        func live(_ index: Int) -> Landmarks? {
            guard let id = number(index) else { return nil }
            return d.terrain(in: yard, force: true).maps.first { $0.number == id }
        }
        func holds(_ map: Landmarks?, _ rects: [CGRect]) -> Bool {
            guard let map else { return false }
            return rects.allSatisfy { rect in map.boxes.contains { near($0, rect) } }
        }

        // A window reports smaller frames while its opening animation runs.
        var settled = [CGRect]()
        let opened = try await until(5) {
            let now = frames()
            defer { settled = now }
            return now.count == 2 && now == settled && now.allSatisfy { $0.width == content.width }
        }
        guard opened else { throw Failed(description: "fixture windows missing") }
        try check(
            NSRunningApplication(processIdentifier: other)?.bundleIdentifier == identifier
                && d.visibleWindows().allSatisfy(\.usable),
            "the fixture is an ordinary app, permitted by a rule")
        var first = frames()[0], second = frames()[1]
        try check(
            NSWorkspace.shared.frontmostApplication?.processIdentifier != other,
            "the fixture app is not in front")
        let both = try await until(4) {
            holds(read(0), [screen(upper, in: first), screen(lower, in: first)])
                && holds(read(1), [screen(upper, in: second), screen(lower, in: second)])
        }
        if !both {
            print("windows", frames(), "expected", screen(upper, in: first), screen(lower, in: first))
            print("reads", monitor.reads, "trusted", m.trusted, "maps", d.accessMaps)
        }
        try check(both, "both windows of a background app are read, within one point")
        let roles = Set(read(0)?.elements.map(\.kind) ?? [])
        try check(roles.isSuperset(of: [.button, .field, .text]), "AX supplies label, input and button geometry")
        try check(try await until(2) { monitor.listening(to: other) }, "listening for its window notifications")

        try await wait(700)
        var count = monitor.reads
        try await wait(3300)
        try check(monitor.reads == count, "no read at all for 3.3 s while nothing changes (\(count) so far)")

        // A move keeps the layout: rectangles ride along before any new read.
        tell("move 0 -36 22")
        let target = first.offsetBy(dx: -36, dy: 22)
        guard try await until(2, { near(frames()[0], target) }) else {
            throw Failed(description: "window did not move")
        }
        first = frames()[0]
        try check(
            monitor.reads == count && holds(live(0), [screen(upper, in: first), screen(lower, in: first)]),
            "boxes follow a moved window before it is read again")
        try check(try await until(2) { monitor.reads > count }, "the move notification asks for a read once it settles")
        try await wait(1300)
        try check(
            monitor.reads == count + 1 && holds(read(0), [screen(upper, in: first), screen(lower, in: first)]),
            "exactly one read after the move, and it agrees")

        // A resize changes the layout: old rectangles are withheld at once.
        count = monitor.reads
        tell("size 1 540 380")
        guard try await until(2, { abs(frames()[1].width - 540) <= 1 }) else {
            throw Failed(description: "window did not resize")
        }
        second = frames()[1]
        if monitor.reads == count {
            try check(live(1)?.boxes.isEmpty == true, "boxes of a resized window are withheld until it is read again")
        }
        // The cards keep their place on screen here, so only a map with
        // the new window size proves that the layout was read again.
        let relaid = try await until(2.5) {
            monitor.reads > count && abs((read(1)?.window.width ?? 0) - 540) <= 1
                && holds(read(1), [screen(upper, in: second, grown: -40), screen(lower, in: second, grown: -40)])
        }
        try check(relaid, "the resize notification brings the new layout")
        try await wait(1200)
        try check(monitor.reads == count + 1, "exactly one read after the resize")

        // Sit on a box inside the window that is not in front.
        func event(_ type: NSEvent.EventType, _ point: CGPoint) -> NSEvent {
            NSEvent.mouseEvent(
                with: type, location: d.panel.convertPoint(fromScreen: point), modifierFlags: [],
                timestamp: CACurrentMediaTime(), windowNumber: d.panel.windowNumber, context: nil, eventNumber: 0,
                clickCount: 1, pressure: 1)!
        }
        let shelf = screen(upper, in: first)
        let aim = CGPoint(x: shelf.midX, y: shelf.maxY - 4)
        count = monitor.reads
        handle.mouseDown(with: event(.leftMouseDown, d.panel.screenPoint()))
        handle.mouseDragged(with: event(.leftMouseDragged, aim))
        let previewed = try await until(1.5) { d.grip?.candidate.map { !$0.isWindow && near($0.frame, shelf) } == true }
        if !previewed { print("miss", aim, live(0) as Any, d.grip?.candidate as Any) }
        try check(previewed && monitor.reads > count, "the hand reads the window under it and previews the box")
        handle.mouseUp(with: event(.leftMouseUp, aim))
        let seated = try await until(2) {
            d.landing.map { !$0.isWindow && near($0.frame, shelf) && $0.number == number(0) } == true
                && d.settling == nil
        }
        try check(seated && abs(d.foot.y - shelf.maxY) <= 1, "seated on a box inside a window that is not in front")

        count = monitor.reads
        try await wait(2600)
        try check((2...4).contains(monitor.reads - count), "the seated window is read about once a second")

        let before = d.foot
        tell("move 0 -20 14")
        guard try await until(2, { near(frames()[0], first.offsetBy(dx: -20, dy: 14)) }) else {
            throw Failed(description: "window did not move again")
        }
        first = frames()[0]
        try await wait(150)
        try check(
            d.landing != nil && abs(d.foot.x - before.x + 20) <= 1 && abs(d.foot.y - before.y - 14) <= 1,
            "the character rides its box when that window moves")

        tell("hide 0 upper")
        let ledge = screen(lower, in: first)
        let fell = try await until(4) {
            d.landing.map { near($0.frame, ledge) } == true && d.flight == nil && d.settling == nil
        }
        try check(
            fell && abs(d.foot.y - ledge.maxY) <= 1, "a box that disappears drops the character onto the next one")

        m.set(\Monitoring.readGeometry, false)
        try check(
            d.accessMaps.isEmpty && !monitor.listening(to: other) && live(0)?.boxes.isEmpty == true,
            "switching window positions off forgets every rectangle and stops listening")
        count = monitor.reads
        try await wait(1500)
        try check(monitor.reads == count, "and nothing is read afterwards")
        print("Verified background windows, notifications, following, seating and revocation with \(count) reads")
    }
}
#endif
