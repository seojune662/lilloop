import ApplicationServices
import CoreGraphics
import Foundation
import PlayKit

/// One actor per short-lived opt-in. Handles never cross to the renderer.
/// It cannot enumerate windows or read labels, document URLs or values.
actor GeometryReader {
    enum Request: Sendable {
        case hit(CGPoint, Action)
        case follow(Int)
    }
    private struct Node {
        let element: AXUIElement
        let rect: CGRect
        let surface: Surface?
        let web: Bool
        let parent: AXUIElement?
    }
    private let pid: pid_t
    private var anchor: AXUIElement?
    private var token = 0
    private var budget = 0.0
    private var available: Bool {
        !Task.isCancelled && ProcessInfo.processInfo.systemUptime < budget
    }

    init(pid: pid_t) { self.pid = pid }

    private func owns(_ e: AXUIElement) -> Bool {
        var owner: pid_t = 0
        return AXUIElementGetPid(e, &owner) == .success && owner == pid
    }

    private func read(_ e: AXUIElement, _ key: String) -> AXUIElement? {
        guard available else { return nil }
        AXUIElementSetMessagingTimeout(e, 0.035)
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, key as CFString, &raw) == .success,
            let raw, CFGetTypeID(raw) == AXUIElementGetTypeID()
        else { return nil }
        return (raw as! AXUIElement)
    }

    private func node(_ e: AXUIElement, space: DesktopSpace) -> Node? {
        guard available, owns(e) else { return nil }
        AXUIElementSetMessagingTimeout(e, 0.035)
        let names =
            [
                kAXRoleAttribute, kAXSubroleAttribute, kAXPositionAttribute,
                kAXSizeAttribute, kAXParentAttribute, kAXEnabledAttribute,
            ] as CFArray
        var raw: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(e, names, [], &raw) == .success,
            let fields = raw as? [AnyObject], fields.count == 6,
            let role = fields[0] as? String, (fields[5] as? Bool) != false
        else { return nil }
        let surface: Surface?
        switch RoleDecision(role, subrole: fields[1] as? String) {
        case .use(let kind): surface = kind
        case .skip: surface = nil
        case .stop: return nil
        }
        var rect = CGRect.null
        var origin = CGPoint.zero, size = CGSize.zero
        if CFGetTypeID(fields[2]) == AXValueGetTypeID(), CFGetTypeID(fields[3]) == AXValueGetTypeID(),
            AXValueGetValue(fields[2] as! AXValue, .cgPoint, &origin),
            AXValueGetValue(fields[3] as! AXValue, .cgSize, &size)
        {
            let r = CGRect(origin: origin, size: size)
            if r.validBox { rect = space.reflect(r) }
        }
        let web: Bool
        let parent: AXUIElement? = CFGetTypeID(fields[4]) == AXUIElementGetTypeID() ? (fields[4] as! AXUIElement) : nil
        return Node(element: e, rect: rect, surface: surface, web: role == "AXWebArea", parent: parent)
    }

    private func element(in app: AXUIElement, at p: CGPoint, space: DesktopSpace) -> AXUIElement? {
        guard available, p.x.isFinite, p.y.isFinite else { return nil }
        let q = space.reflect(p)
        var element: AXUIElement?
        AXUIElementSetMessagingTimeout(app, 0.035)
        guard AXUIElementCopyElementAtPosition(app, Float(q.x), Float(q.y), &element) == .success else { return nil }
        return element
    }

    private func chain(from first: AXUIElement, to focus: AXUIElement, space: DesktopSpace) -> [Node]? {
        var list = [Node]()
        var cursor = first
        for _ in 0..<16 {
            guard let next = node(cursor, space: space) else { return nil }
            list.append(next)
            if CFEqual(cursor, focus) {
                guard next.surface == .window, next.rect.validBox else { return nil }
                return list
            }
            guard next.surface != .window, let parent = next.parent, !CFEqual(parent, cursor) else { return nil }
            cursor = parent
        }
        return nil
    }

    /// Read at most four children of an opted-in slider. Some applications
    /// expose the actual thumb; the track alone is never called a thumb.
    private func thumb(of track: Node, space: DesktopSpace) -> Node? {
        guard available else { return nil }
        var raw: CFArray?
        AXUIElementSetMessagingTimeout(track.element, 0.035)
        guard AXUIElementCopyAttributeValues(track.element, kAXChildrenAttribute as CFString, 0, 4, &raw) == .success,
            let items = raw as? [AXUIElement]
        else { return nil }
        let knobs = items.compactMap { node($0, space: space) }.filter {
            $0.surface == .thumb && $0.rect.validBox && track.rect.contains($0.rect.middle)
                && $0.parent.map { CFEqual($0, track.element) } == true
        }
        return knobs.count == 1 ? knobs[0] : nil
    }

    func measure(_ request: Request, space: DesktopSpace) -> Mark? {
        budget = ProcessInfo.processInfo.systemUptime + 0.11
        guard !Task.isCancelled, AXIsProcessTrusted() else { return nil }
        let app = AXUIElementCreateApplication(pid)
        guard let window = read(app, kAXFocusedWindowAttribute) else { return nil }
        let nodes: [Node]
        var chosen: Node
        var index: Int
        switch request {
        case .hit(let p, let action):
            guard let leaf = element(in: app, at: p, space: space),
                let path = chain(from: leaf, to: window, space: space),
                let frame = path.last?.rect, frame.contains(p)
            else { return nil }
            nodes = path
            // Ignore traffic lights even if a toolkit omits their subroles.
            guard p.y < frame.maxY - 40 || p.x > frame.minX + 88 else { return nil }
            let allowed: [Surface]
            switch action {
            case .scroll: allowed = [.row, .thumbnail, .region, .scroll]
            case .slide: allowed = [.slider]
            case .move: allowed = [.window]
            case .wave: allowed = [.window]
            default: allowed = [.check, .button, .link, .slider, .thumbnail, .row]
            }
            guard
                let i = allowed.lazy.compactMap({ kind in
                    path.firstIndex(where: { $0.surface == kind && $0.rect.validBox && $0.rect.contains(p) })
                }).first
            else { return nil }
            index = i
            chosen = nodes[index]
            // A web canvas or a tiny nested pane can otherwise match the
            // entire browser viewport. Seat on an explicit local region or
            // decline, never guess from the page's outer scroll area.
            if action == .scroll, chosen.surface == .scroll, nodes.prefix(index).contains(where: { $0.web }) {
                return nil
            }
            if action == .move
                && (p.y < frame.maxY - 36 || nodes.dropLast().contains(where: { $0.surface != nil || $0.web }))
            {
                return nil
            }
            if chosen.surface == .slider {
                guard chosen.rect.width >= chosen.rect.height else { return nil }
                if let knob = thumb(of: chosen, space: space) { chosen = knob }
            }
        case .follow(let id):
            guard id == token, let anchor, let path = chain(from: anchor, to: window, space: space),
                let first = path.first
            else { return nil }
            nodes = path
            chosen = first
            index = 0
        }
        guard let kind = chosen.surface, let win = nodes.last?.rect, chosen.rect.validBox else { return nil }
        var clip = win
        for parent in nodes.dropFirst(index + 1) where parent.surface == .scroll || parent.surface == .region {
            guard parent.rect.validBox else { return nil }
            clip = clip.intersection(parent.rect)
        }
        let shown = chosen.rect.intersection(clip)
        guard shown.validBox, shown.width >= 6, shown.height >= 5, available else { return nil }
        if case .follow = request, kind != .window {
            // Don't keep pointing into a covered, replaced or recycled view.
            guard let test = element(in: app, at: shown.middle, space: space) else { return nil }
            if !CFEqual(test, chosen.element) {
                guard let line = chain(from: test, to: window, space: space),
                    line.contains(where: { CFEqual($0.element, chosen.element) })
                else { return nil }
            }
        }
        guard available, let focused = read(app, kAXFocusedWindowAttribute), CFEqual(focused, window), available
        else { return nil }
        if anchor.map({ CFEqual($0, chosen.element) }) != true { token += 1 }
        anchor = chosen.element
        return Mark(token, kind, rect: chosen.rect, clip: clip)
    }

    func clear() {
        anchor = nil
        token += 1
    }
}
