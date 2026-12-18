#if DEBUG
import AppKit
import LoopCore
import LoopArt
@preconcurrency import ScreenCaptureKit

/// A self-contained, genuinely visible AppKit window. No input is posted
/// outside the panel and no other window is captured or passed to a filter.
@available(macOS 15.2, *)
@MainActor enum GravityCheck {
    struct Failed: Error, CustomStringConvertible { let description: String }
    static func check(_ condition: Bool, _ description: String) throws {
        guard condition else { throw Failed(description: description) }
        print("ok", description)
    }
    final class Boxes: NSView {
        let upper = CGRect(x: 62, y: 289, width: 319, height: 64)
        let lower = CGRect(x: 109, y: 133, width: 342, height: 87)
        var showsUpper = true
        override func draw(_ dirtyRect: NSRect) {
            NSColor.white.setFill()
            bounds.fill()
            if showsUpper {
                NSColor(white: 0.87, alpha: 1).setFill()
                NSBezierPath(roundedRect: upper, xRadius: 12, yRadius: 12).fill()
            }
            NSColor(white: 0.35, alpha: 1).setStroke()
            let outline = NSBezierPath(roundedRect: lower.insetBy(dx: 1, dy: 1), xRadius: 12, yRadius: 12)
            outline.lineWidth = 2; outline.stroke()
            let font = NSFont.systemFont(ofSize: 15, weight: .medium)
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.darkGray]
            if showsUpper {
                ("LIL LOOP" as NSString).draw(
                    at: NSPoint(x: upper.minX + 20, y: upper.midY - 9), withAttributes: attributes)
            }
            ("AppKit" as NSString).draw(at: NSPoint(x: lower.minX + 20, y: lower.midY - 9), withAttributes: attributes)
        }
    }

    static func run() async throws {
        if CommandLine.arguments.contains("--line-play") { return try await divider() }
        if CommandLine.arguments.contains("--free-play") { return try await playground() }
        if CommandLine.arguments.contains("--pursuit") { return try await pursuit() }
        if CommandLine.arguments.contains("--parkour") { return try await windowParkour() }
        if CommandLine.arguments.contains("--surfaces") { return try surfaceChecks() }
        if CommandLine.arguments.contains("--external-boxes") { return try await externalBoxes() }
        guard let display = NSScreen.screens.first else { throw Failed(description: "Screen unavailable") }
        let area = display.visibleFrame
        let origin = CGPoint(x: area.minX + 66, y: area.minY + 64)
        let size = CGSize(width: 518, height: 551)
        let rect = CGRect(origin: origin, size: size)
        let scene = NSPanel(
            contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        scene.isReleasedWhenClosed = false
        scene.hidesOnDeactivate = false
        scene.level = .normal
        // Keep the test ledge fixed until it disappears. A real animated
        // window follows its shrinking frame until the server drops it.
        scene.animationBehavior = .none
        scene.hasShadow = false
        scene.backgroundColor = .white
        let view = Boxes(frame: CGRect(origin: .zero, size: size))
        scene.contentView = view
        scene.orderFrontRegardless()
        defer { scene.orderOut(nil) }
        var game = Game(now: Date())
        // This fixture checks the short walk along one particular support,
        // including the position directly under it. Multi-platform behavior
        // has its own moving-window fixture in FreePlayCheck.
        game.preferences.roaming = .corner
        var space = DesktopOptions(view: .wall)
        game.preferences.desktop = space
        game.preferences.size = 120
        game.companion.identity = CharacterIdentity(look: .first, features: .preset(.first))
        let m = Model(game: game)
        let d = Director(model: m)
        d.windows.enabled = true
        d.windows.onlyOwners = [getpid()]
        d.update()
        defer { d.suspend(true) }
        let session = BoxSession(d)
        let handle = d.panel.contentView as! HandleView
        func event(_ type: NSEvent.EventType, _ p: CGPoint, _ clicks: Int = 1) -> NSEvent {
            NSEvent.mouseEvent(
                with: type, location: d.panel.convertPoint(fromScreen: p), modifierFlags: [],
                timestamp: CACurrentMediaTime(), windowNumber: d.panel.windowNumber, context: nil, eventNumber: 0,
                clickCount: clicks, pressure: 1)!
        }
        func carry(_ p: CGPoint) {
            handle.mouseDown(with: event(.leftMouseDown, d.panel.screenPoint()))
            handle.mouseDragged(with: event(.leftMouseDragged, p))
        }
        func release(_ p: CGPoint) {
            handle.mouseUp(with: event(.leftMouseUp, p))
        }
        func wait(_ milliseconds: Int) async throws {
            try await Task.sleep(for: .milliseconds(milliseconds))
        }
        func screen(_ r: CGRect) -> CGRect { r.offsetBy(dx: scene.frame.minX, dy: scene.frame.minY) }
        try await wait(120)
        let number = CGWindowID(scene.windowNumber)
        guard let yard = d.field else { throw Failed(description: "missing field") }
        let initial = d.terrain(in: yard, force: true)
        try check(
            initial.maps.count == 1 && initial.maps[0].number == number && initial.maps[0].boxes.isEmpty,
            "only physical outside edge before opting in")
        let roof = CGPoint(x: rect.midX, y: rect.maxY - 2)
        if CommandLine.arguments.contains("--window-order") {
            d.windows.onlyOwners = nil
            let desktop = d.terrain(in: yard, pointer: roof, force: true)
            if WindowStack.screenLocked {
                try check(desktop.maps.isEmpty, "lock removes the entire desktop from play")
            }
            let picked = desktop.direct(pointer: roof, grip: yard.grip(roof))?.number == number
            // Other windows can cover a non-activating fixture. Ask AppKit
            // independently which window owns the point, with no captures.
            let exposed = NSWindow.windowNumber(at: roof, belowWindowWithWindowNumber: 0) == scene.windowNumber
            try check(
                picked == exposed,
                exposed
                    ? "physical rim in the unfiltered desktop window order"
                    : "a covered fixture is not a target in the unfiltered desktop window order")
            d.windows.onlyOwners = [getpid()]
            d.windows.clear()
        }
        carry(roof)
        try check(d.grip?.candidate?.isWindow == true, "pointer can place the player directly on the window rim")
        release(roof)
        try await wait(570)
        try check(d.landing?.number == number && abs(d.foot.y - rect.maxY) < 1, "latched onto real window number")
        let contents = try await SCShareableContent.currentProcess
        guard
            let own = contents.windows.first(where: {
                $0.windowID == number && $0.owningApplication?.processID == getpid()
            })
        else { throw Failed(description: "missing own window") }
        session.attachOwnWindow(SCContentFilter(desktopIndependentWindow: own))
        try check(m.linkedWindow, "single window connection")
        let above = CGPoint(x: screen(view.upper).midX, y: rect.maxY - 42)
        carry(above)
        try await wait(125)
        await session.waitForSample()
        try await wait(60)
        guard let seat = d.grip?.candidate else {
            throw Failed(description: "missing grip preview: \(m.boxStatus ?? "nil") / \(session.count)")
        }
        print(
            "count", session.count, "boxes", d.terrain(in: yard, pointer: above).maps.first?.boxes ?? [], "measured",
            seat.frame, "upper", screen(view.upper), "lower", screen(view.lower))
        try check(
            session.cached[number]?.boxes.count == 2 && !seat.isWindow
                && abs(seat.foot.y - screen(view.upper).maxY) <= 1,
            "filled and hollow boxes from pixels and correct prediction")
        let words = session.cached[number]?.elements.filter { $0.kind == .text } ?? []
        try check(
            words.contains(where: { screen(view.upper).contains($0.rect) })
                && words.contains(where: { screen(view.lower).contains($0.rect) }),
            "text runs inside both cards are mapped without reading strings")
        release(above)
        guard let flight = d.flight else { throw Failed(description: "did not start falling") }
        try await wait(44)
        try check(d.foot.y < flight.origin.y && d.foot.y > seat.foot.y, "visible intermediate free fall")
        try await wait(365)
        try check(d.landing?.number == number && abs(d.foot.y - seat.foot.y) <= 1, "first downward contact")
        let old = d.foot
        scene.setFrameOrigin(CGPoint(x: origin.x + 34, y: origin.y + 15))
        try await wait(210)
        try check(abs(d.foot.x - old.x - 34) < 1 && abs(d.foot.y - old.y - 15) < 1, "support follows window movement")
        let low = CGPoint(x: d.foot.x, y: screen(view.lower).midY)
        carry(low)
        try check(
            abs((d.grip?.candidate?.frame.maxY ?? 0) - screen(view.lower).maxY) <= 1, "second drag in same session")
        release(low)
        try await wait(590)
        try check(abs(d.foot.y - screen(view.lower).maxY) <= 1, "direct placement on outline")
        handle.mouseDown(with: event(.leftMouseDown, d.panel.screenPoint(), 2))
        handle.mouseUp(with: event(.leftMouseUp, d.panel.screenPoint(), 2))
        try check((d.flight?.launch ?? 0) > 0, "double click launches the character")
        try await wait(780)
        try check(
            abs(d.foot.y - screen(view.upper).maxY) <= 1 && d.landing != nil, "jump through to next higher platform")
        m.hold()
        d.glance = 0
        d.nextAction = CACurrentMediaTime()
        let before = d.foot
        try await wait(490)
        try check(abs(d.foot.x - before.x) > 6 && d.foot.y == before.y, "self-propelled travel along a platform")
        view.showsUpper = false
        view.needsDisplay = true
        view.display()
        // A frame already in progress when AppKit repaints may still show
        // the previous card. Allow the next two regular samples to arrive.
        for _ in 0..<84 {
            if session.cached[number]?.boxes.count == 1 && d.landing != nil
                && abs(d.foot.y - screen(view.lower).maxY) <= 1
            {
                break
            }
            try await wait(50)
        }
        try check(
            abs(d.foot.y - screen(view.lower).maxY) <= 1 && session.cached[number]?.boxes.count == 1,
            "missing box causes a fall onto the remaining outline")
        let cover = NSPanel(
            contentRect: CGRect(x: d.foot.x - 67, y: d.foot.y - 12, width: 134, height: 85),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        cover.isReleasedWhenClosed = false
        cover.level = .normal
        cover.hidesOnDeactivate = false
        cover.orderFrontRegardless()
        defer { cover.orderOut(nil) }
        try await wait(690)
        try check(
            d.landing == nil && d.flight == nil && d.foot.y == yard.limits.minY,
            "a real foreground panel blocks the old support")
        cover.orderOut(nil)
        carry(low)
        try await wait(180)
        await session.waitForSample()
        release(low)
        try await wait(590)
        try check(abs(d.foot.y - screen(view.lower).maxY) <= 1, "exposed box becomes usable again")
        scene.orderOut(nil)
        try await wait(780)
        try check(
            d.landing == nil && d.flight == nil && d.foot.y == yard.limits.minY,
            "window disappears and gravity returns to ground")
        session.stop()
        try check(!m.linkedWindow && session.count == 0, "discarded window connection")
        space.view = .floor
        m.update { $0.preferences.desktop = space }
        d.update()
        scene.orderFrontRegardless()
        try await wait(95)
        let last = CGPoint(x: scene.frame.midX, y: scene.frame.maxY)
        carry(last)
        release(last)
        try await wait(590)
        try check(
            d.landing?.isWindow == true && d.top,
            "default overhead camera automatically uses the side view on platforms")
        // A window can disappear between frames. Its seated occupant must
        // start at the same visible position, without an extra head or a
        // jump up into the held pose. Use a fixed instant for both draws.
        func silhouette() -> CGRect {
            d.panel.characterBounds.offsetBy(dx: d.panel.frame.minX, dy: d.panel.frame.minY)
        }
        let beforeClose = silhouette()
        scene.orderOut(nil)
        // AppKit returns from orderOut before the window server has
        // necessarily published the new stack.
        for _ in 0..<65 {
            d.follow(force: true)
            if d.flight != nil { break }
            try await wait(3)
        }
        guard let closed = d.flight?.start else { throw Failed(description: "missing seated fall") }
        _ = d.draw(at: closed)
        let first = silhouette()
        try check(
            d.fallingSeat != nil && !d.panel.life.changingPose && abs(first.midY - beforeClose.midY) < 0.51
                && abs(first.height - beforeClose.height) < 0.51,
            "window loss keeps a single silhouette at its original height")
        _ = d.draw(at: closed + 0.08)
        try check(
            silhouette().midY < first.midY - 4 && !d.panel.life.changingPose,
            "seated fall goes down immediately without a phantom lift")
        try await wait(810)
        try check(d.flight == nil && d.fallingSeat == nil && d.landing == nil, "seated fall ends on the floor")
    }
}
#endif
