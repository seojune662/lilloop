#if DEBUG
import AppKit
import LoopArt
import LoopCore
@preconcurrency import ScreenCaptureKit

/// A one-shot integration test using only a window this process creates.
/// No picker, game files, permission prompt, input injection or external app.
@available(macOS 15.2, *)
@MainActor enum SightCheck {
    private struct Failed: Error, CustomStringConvertible { let description: String }
    private static func expect(_ value: Bool, _ check: String) throws {
        guard value else { throw Failed(description: check) }
        print("ok", check)
    }

    private struct Stub: SceneSelector {
        let id: Int
        func pick(_ options: [ChoiceCard]) throws -> Int { id }
    }
    private static func checkSelection(_ choices: [ScreenLayout.Visit]) throws {
        let payload = try JSONEncoder().encode(choices.enumerated().map { ChoiceCard($0.element, id: $0.offset + 1) })
        let rows = try JSONSerialization.jsonObject(with: payload) as? [[String: Any]]
        let permitted: Set<String> = ["id", "action", "subject", "support", "nearPointer", "scale"]
        try expect(
            rows?.allSatisfy { Set($0.keys) == permitted } == true,
            "no pixels, coordinates, content or paths in model input")
        let valid = try CodexSceneSelector.parse(Data(#"{"id":1}"#.utf8), count: choices.count)
        try expect(valid == 1 && choices.choose(using: Stub(id: 0)).index == nil, "bounded choice and abstention")
        for raw in [
            #"{"id":true}"#, #"{"id":42}"#, #"{"id":-1}"#, #"{"id":"1"}"#, #"{"id":1.2}"#,
            #"{"id":1,"x":35}"#, #"{"action":"move"}"#, "no reply",
        ] {
            if (try? CodexSceneSelector.parse(Data(raw.utf8), count: choices.count)) != nil {
                throw Failed(description: "unexpected CLI response accepted")
            }
        }
        try expect(
            choices.choose(using: Stub(id: Int.min)).source == "fallback",
            "reject invalid suggestions and recover locally")
    }

    static func run() async throws {
        guard let display = NSScreen.screens.first else { throw Failed(description: "missing screen") }
        var rect = CGRect(
            x: display.visibleFrame.minX + 54, y: display.visibleFrame.minY + 108, width: 480, height: 380
        ).integral
        if rect.insetBy(dx: -24, dy: -24).contains(NSEvent.mouseLocation) {
            rect.origin.x = display.visibleFrame.maxX - rect.width - 95
        }
        let fixture = NSPanel(
            contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        fixture.isReleasedWhenClosed = false
        fixture.hidesOnDeactivate = false
        // Keep the synthetic contact visible without taking keyboard focus.
        fixture.level = .floating
        fixture.collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .stationary]
        fixture.title = "LIL LOOP · Local contact test"
        fixture.hasShadow = false
        fixture.backgroundColor = .white
        let view = Fixture(frame: CGRect(origin: .zero, size: rect.size))
        fixture.contentView = view
        fixture.orderFrontRegardless()
        defer { fixture.orderOut(nil) }
        try await Task.sleep(for: .milliseconds(160))
        let number = CGWindowID(fixture.windowNumber)
        let pid = getpid()
        guard let observed = WindowVisit.currentBounds(number: number, pid: pid) else {
            throw Failed(description: "missing test window")
        }
        try expect(WindowVisit.currentBounds(number: number, pid: pid + 1) == nil, "wrong owner rejected")
        let available = try await SCShareableContent.currentProcess
        guard
            let window = available.windows.first(where: {
                $0.windowID == number && $0.owningApplication?.processID == pid
            })
        else { throw Failed(description: "own window is not shareable") }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let f = filter.contentRect
        let sampled = CGRect(x: f.minX, y: display.frame.maxY - f.maxY, width: f.width, height: f.height)
        try expect(
            WindowVisit.matches(observed, sampled),
            "window server and capture filter agree")
        try expect(
            filter.style == .window && filter.includedWindows.count == 1
                && filter.includedWindows.first?.windowID == number, "one-window filter")
        let body = ScreenLayout.Body.portrait(.baby, look: .first)
        let layout = try await WindowStudy.scan(filter, rect: observed)
        let choices = layout.visits(body: body, size: 116, screen: display.visibleFrame, pointer: nil)
        guard let choice = choices.first(where: { $0.contact != nil }), let contact = choice.contact else {
            print("Candidates", layout.objects.map { ($0.kind, $0.rect) }, choices.count)
            throw Failed(description: "no supported reach")
        }
        let image = view.imageArea.offsetBy(dx: rect.minX, dy: rect.minY)
        let ledge = view.cardArea.offsetBy(dx: rect.minX, dy: rect.minY)
        try expect(
            abs(choice.pivot.y - ledge.maxY) <= 1 && abs(contact.x - image.maxX) <= 1,
            "foot and hand align to known edges within one point")
        try checkSelection(choices)
        let next = try await WindowStudy.scan(filter, rect: observed)
        let repeated = next.visits(body: body, size: 116, screen: display.visibleFrame, pointer: nil)
        try expect(repeated.contains { choice.corresponds(to: $0) }, "second analysis agrees")
        var visit = WindowVisit(
            choice: choice, started: CACurrentMediaTime(), stage: .baby, screen: display.visibleFrame,
            scale: display.backingScaleFactor, owner: pid, number: number, window: observed)
        try expect(visit.exposed(), "uncovered contact")
        let quiet = visit.frame(at: visit.started + 2, pointer: .zero, reduced: false)
        let hover = CGPoint(x: image.midX, y: image.midY)
        _ = visit.frame(at: visit.started + 2.3, pointer: hover, reduced: false)
        let gesture = visit.frame(at: visit.started + 2.5, pointer: hover, reduced: false)
        try expect(
            quiet.figure?.motion == .still && gesture.figure?.motion == .reach && gesture.target == contact
                && quiet.foot == gesture.foot, "pointer dwell replays reach from the same support")
        let panel = CompanionPanel()
        panel.look = .first
        panel.present(
            WindowVisit.pose(for: choice, stage: .baby, age: 0.22, reduced: false),
            in: Playground(visible: display.visibleFrame, height: choice.height, view: .wall),
            scale: display.backingScaleFactor)
        panel.orderFrontRegardless()
        panel.listen()
        defer { panel.orderOut(nil); panel.clearPortrait() }
        try await Task.sleep(for: .milliseconds(80))
        try expect(!panel.isKeyWindow && panel.ignoresMouseEvents, "overlay is click-through")
        try expect(visit.exposed(), "overlay does not block itself")
        let actual = panel.characterBounds.offsetBy(dx: panel.frame.minX, dy: panel.frame.minY)
        try expect(
            abs(actual.minX - choice.silhouette.minX) < 0.51 && abs(actual.minY - choice.silhouette.minY) < 0.51,
            "AppKit placement matches layout")
        let cover = NSPanel(
            contentRect: CGRect(x: contact.x - 12, y: contact.y - 16, width: 36, height: 32),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        cover.hidesOnDeactivate = false
        cover.level = .floating
        cover.orderFrontRegardless()
        defer { cover.orderOut(nil) }
        try await Task.sleep(for: .milliseconds(80))
        try expect(!visit.exposed(), "obscured hand rejected")
        cover.orderOut(nil)
        panel.orderOut(nil)
        panel.clearPortrait()
        let model = Model(game: Game(now: Date()))
        let director = Director(model: model)
        director.update()
        defer { director.suspend(true) }
        let usingCodex = CommandLine.arguments.contains("--codex")
        await director.study.testOwnWindow(filter, selector: usingCodex ? CodexSceneSelector() : nil)
        try await Task.sleep(for: .milliseconds(200))
        guard let live = director.windowVisit, let target = live.choice.contact else {
            throw Failed(description: "no live visit: " + (model.lastWindowStudy ?? "no decision"))
        }
        if usingCodex {
            try expect(model.lastWindowStudy?.hasPrefix("Codex CLI") == true, "live CLI selection")
        }
        let painted = director.panel.characterBounds.offsetBy(
            dx: director.panel.frame.minX, dy: director.panel.frame.minY)
        try expect(
            director.panel.ignoresMouseEvents && director.panel.isVisible
                && abs(painted.minX - live.choice.silhouette.minX) <= 0.5 && abs(target.x - image.maxX) <= 1
                && abs(live.choice.pivot.y - ledge.maxY) <= 1, "two scans and live director presentation")
        cover.orderFrontRegardless()
        try await Task.sleep(for: .milliseconds(180))
        try expect(director.windowVisit == nil, "director withdraws on occlusion")
        cover.orderOut(nil)
        view.replacement = true
        view.needsDisplay = true
        try await Task.sleep(for: .milliseconds(90))
        let changed = try await WindowStudy.scan(filter, rect: observed)
        let updated = changed.visits(body: body, size: 116, screen: display.visibleFrame, pointer: nil)
        try expect(
            updated.contains { $0.contact != nil } && !updated.contains { choice.corresponds(to: $0) },
            "replacement in same image rectangle invalidates answer")
        fixture.setFrameOrigin(CGPoint(x: rect.minX + 57, y: rect.minY + 27))
        try await Task.sleep(for: .milliseconds(80))
        guard let moved = WindowVisit.currentBounds(number: number, pid: pid) else {
            throw Failed(description: "lost test window")
        }
        try expect(
            !WindowVisit.matches(moved, observed) && abs(moved.midX - observed.midX - 57) <= 1
                && abs(moved.midY - observed.midY - 27) <= 1,
            "moved window invalidates placement")
    }

    private final class Fixture: NSView {
        var replacement = false
        let imageArea = CGRect(x: 54, y: 144, width: 190, height: 182)
        let cardArea = CGRect(x: 54, y: 42, width: 340, height: 98)
        override func draw(_ dirtyRect: NSRect) {
            NSColor.white.setFill()
            bounds.fill()
            NSColor(white: 0.84, alpha: 1).setFill()
            NSBezierPath(roundedRect: cardArea, xRadius: 14, yRadius: 14).fill()
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(roundedRect: imageArea, xRadius: 10, yRadius: 10).addClip()
            for x in stride(from: 0, to: 190, by: 4) {
                (x % 8 == 0
                    ? (replacement ? NSColor.systemOrange : NSColor.systemIndigo) : NSColor(white: 0.11, alpha: 1))
                    .setFill()
                CGRect(x: imageArea.minX + CGFloat(x), y: imageArea.minY, width: 4, height: imageArea.height).fill()
            }
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}
#endif
