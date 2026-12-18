import AppKit
import ApplicationServices
import LoopCore

/// The insertion point in the focused text of one app. It asks which range
/// is selected and where that range is drawn, and never asks for the text.
private enum CaretReader {
    private static func bounds(_ element: AXUIElement, _ location: Int, _ length: Int) -> CGRect? {
        var range = CFRange(location: location, length: length)
        guard let parameter = AXValueCreate(.cfRange, &range) else { return nil }
        var out: CFTypeRef?
        guard
            AXUIElementCopyParameterizedAttributeValue(
                element, kAXBoundsForRangeParameterizedAttribute as CFString, parameter, &out) == .success,
            let out, CFGetTypeID(out) == AXValueGetTypeID()
        else { return nil }
        var rect = CGRect.zero
        // An app that cannot answer often returns an empty box at the origin.
        guard AXValueGetValue(out as! AXValue, .cgRect, &rect), rect.origin.x.isFinite, rect.origin.y.isFinite,
            rect.width.isFinite, rect.height.isFinite, rect.height > 1, rect.height < 400, rect.width >= 0,
            rect.origin != .zero
        else { return nil }
        return rect
    }

    /// In the accessibility API's coordinates: the origin is the top left
    /// of the main display and y grows downwards.
    static func rect(pid: pid_t) -> CGRect? {
        guard AXIsProcessTrusted() else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.06)
        var focus: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focus) == .success,
            let focus, CFGetTypeID(focus) == AXUIElementGetTypeID()
        else { return nil }
        let field = focus as! AXUIElement
        AXUIElementSetMessagingTimeout(field, 0.06)
        var selection: CFTypeRef?
        guard AXUIElementCopyAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, &selection) == .success,
            let selection, CFGetTypeID(selection) == AXValueGetTypeID()
        else { return nil }
        var range = CFRange()
        guard AXValueGetValue(selection as! AXValue, .cfRange, &range), range.location >= 0, range.length >= 0
        else { return nil }
        let end = range.location + range.length
        if let caret = bounds(field, end, 0) { return caret }
        // Some apps have no box for an empty range. The character before
        // the caret has one, and the caret is at its trailing side.
        guard end > 0, let before = bounds(field, end - 1, 1) else { return nil }
        return CGRect(x: before.maxX, y: before.minY, width: 0, height: before.height)
    }
}

/// Where the user is working right now, for the character to come to: the
/// pointer, or the text caret while they type and the pointer is hidden.
/// A point stays here until the next one replaces it. Nothing in this file
/// is logged, saved or sent anywhere.
@MainActor final class Interest {
    private var caret: CGPoint?
    private var reading: Task<CGRect?, Never>?
    private var lastRead = -Double.infinity
    private var ticket = 0
    /// A check substitutes a scripted point, so it never needs the real pointer.
    var pointer: @MainActor () -> CGPoint = { NSEvent.mouseLocation }

    /// Only how long ago an event of these kinds was: no key and no path.
    private func since(_ types: [CGEventType]) -> Double {
        types.map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min() ?? .infinity
    }

    func forget() {
        reading?.cancel()
        reading = nil
        ticket += 1
        caret = nil
    }

    /// `permitted` answers with the app in front only when the player has
    /// allowed reading positions inside it. It is asked again after the
    /// other app answers, in case that was withdrawn meanwhile.
    func point(on visible: CGRect, at time: Double, permitted: @escaping @MainActor () -> pid_t?) -> CGPoint {
        func inside(_ p: CGPoint) -> CGPoint {
            CGPoint(x: min(visible.maxX, max(visible.minX, p.x)), y: min(visible.maxY, max(visible.minY, p.y)))
        }
        let key = since([.keyDown])
        let typing = key < since([.mouseMoved, .leftMouseDown, .rightMouseDown, .leftMouseDragged, .scrollWheel])
        guard typing else {
            if caret != nil || reading != nil { forget() }
            return inside(pointer())
        }
        // Read again only after another key, a few times a second at most.
        if reading == nil, time - lastRead > 0.3, key < time - lastRead {
            lastRead = time
            if let pid = permitted(), let top = NSScreen.screens.first?.frame.maxY {
                let now = ticket
                let worker = Task.detached(priority: .utility) { CaretReader.rect(pid: pid) }
                reading = worker
                Task { [weak self] in
                    let rect = await worker.value
                    guard let self, now == self.ticket else { return }
                    self.reading = nil
                    guard permitted() == pid, NSScreen.screens.first?.frame.maxY == top else { self.caret = nil; return }
                    self.caret = rect.map { CGPoint(x: $0.midX, y: top - $0.midY) }
                }
            } else {
                caret = nil
            }
        }
        // A caret on another display leaves the pointer as the place to go.
        if let caret, visible.insetBy(dx: -40, dy: -40).contains(caret) { return inside(caret) }
        return inside(pointer())
    }
}

extension Director {
    /// The app in front, if the player allowed reading positions inside it.
    private var caretSource: pid_t? {
        let policy = model.privacy
        guard !policy.paused, policy.wantsGeometry, model.trusted,
            let app = NSWorkspace.shared.frontmostApplication,
            app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
            let id = app.bundleIdentifier,
            policy.permission(for: id, trusted: true, visible: true)?.geometry == true
        else { return nil }
        return app.processIdentifier
    }

    /// The pointer needs no permission. The caret is read only in an app
    /// from the player's own list, under the same switch as its buttons.
    func attention(on visible: CGRect, at time: Double) -> CGPoint {
        interest.point(on: visible, at: time) { [weak self] in self?.caretSource }
    }
}
