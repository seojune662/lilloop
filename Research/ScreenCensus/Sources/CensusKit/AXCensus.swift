import ApplicationServices
import CoreGraphics
import Foundation

/// Reads every element an app offers for one window: what kind of thing it
/// is and where it is. Titles, values, labels, help text, URLs and document
/// contents are never requested, and nothing is ever sent to the other app
/// except these questions.
public enum AXCensus {
    public enum Strategy: String, Sendable, CaseIterable {
        /// One request per attribute and every child followed.
        case naive
        /// One request per element, every child followed.
        case batched
        /// One request per element, and nothing that is scrolled out of view.
        case pruned
    }

    public struct Options: Sendable {
        public var strategy = Strategy.pruned
        /// Seconds allowed for one window.
        public var deadline = 0.5
        public var maxItems = 12_000
        public var maxDepth = 80
        /// Only follow branches that touch this rectangle.
        public var region: CGRect?
        /// Split writing into visual lines by asking for bounds of ranges.
        public var lines = true
        public var maxLines = 600
        /// Rows of a table that is not virtualized are read in pages.
        public var rowPage = 400
        /// Ask small plain containers in web content whether they can be
        /// pressed. One more question each.
        public var pressable = true
        /// Keep notes on how each piece of writing was measured.
        public var trace = false
        public init() {}
    }

    /// One app window as Accessibility lists it.
    public struct Pane {
        public let element: AXUIElement
        public let frame: CGRect
        public let minimized: Bool
    }

    // MARK: Requests

    nonisolated(unsafe) private static let full =
        [
            kAXRoleAttribute, kAXSubroleAttribute, kAXPositionAttribute, kAXSizeAttribute, kAXEnabledAttribute,
            kAXChildrenAttribute,
        ] as CFArray
    /// For an element that may own thousands of rows: ask what is visible
    /// first, and only then, if the app has no such notion, for everything.
    nonisolated(unsafe) private static let careful =
        [
            kAXRoleAttribute, kAXSubroleAttribute, kAXPositionAttribute, kAXSizeAttribute, kAXEnabledAttribute,
            kAXVisibleRowsAttribute, kAXVisibleChildrenAttribute, kAXHeaderAttribute,
        ] as CFArray
    nonisolated(unsafe) private static let pane =
        [kAXPositionAttribute, kAXSizeAttribute, kAXMinimizedAttribute, kAXRoleAttribute] as CFArray

    private struct Reading {
        var role = ""
        var subrole: String?
        var frame: CGRect?
        var enabled = true
        var children: [AXUIElement] = []
    }

    static func point(_ value: AnyObject) -> CGPoint? {
        guard CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var p = CGPoint.zero
        return AXValueGetValue(value as! AXValue, .cgPoint, &p) ? p : nil
    }
    static func size(_ value: AnyObject) -> CGSize? {
        guard CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var s = CGSize.zero
        return AXValueGetValue(value as! AXValue, .cgSize, &s) ? s : nil
    }
    static func rect(_ position: AnyObject, _ extent: AnyObject) -> CGRect? {
        guard let p = point(position), let s = size(extent) else { return nil }
        let r = CGRect(origin: p, size: s)
        return r.isSolid ? r : nil
    }
    static func elements(_ value: AnyObject?) -> [AXUIElement]? {
        guard let value, CFGetTypeID(value) == CFArrayGetTypeID() else { return nil }
        return value as? [AXUIElement]
    }

    /// The process-wide patience for one question. A busy app is skipped
    /// rather than waited for.
    public static func setPatience(_ seconds: Float) {
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), seconds)
    }

    public static func panes(of pid: pid_t) -> [Pane] {
        let app = AXUIElementCreateApplication(pid)
        var raw: CFArray?
        guard AXUIElementCopyAttributeValues(app, kAXWindowsAttribute as CFString, 0, 64, &raw) == .success,
            let windows = raw as? [AXUIElement]
        else { return [] }
        return windows.compactMap { window in
            var values: CFArray?
            guard AXUIElementCopyMultipleAttributeValues(window, pane, [], &values) == .success,
                let fields = values as? [AnyObject], fields.count == 4, let frame = rect(fields[0], fields[1])
            else { return nil }
            return Pane(element: window, frame: frame, minimized: fields[2] as? Bool ?? false)
        }
    }

    /// Chromium reports a row that is scrolled out of its list as a sliver
    /// one point thick, lying on the edge it disappeared behind.
    static func flattened(_ frame: CGRect, against clip: CGRect) -> Bool {
        if frame.height < 3, frame.minY >= clip.maxY - 3 || frame.maxY <= clip.minY + 3 { return true }
        if frame.width < 3, frame.minX >= clip.maxX - 3 || frame.maxX <= clip.minX + 3 { return true }
        return false
    }

    /// Chromium and Electron build their tree only after an assistive app
    /// shows up, and they take one particular question as that sign: the
    /// role of the application element itself. Asking it is a read, but the
    /// app keeps its accessibility support on afterwards. Returns whether
    /// the app answered.
    @discardableResult
    public static func wake(_ pid: pid_t) -> Bool {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(AXUIElementCreateApplication(pid), kAXRoleAttribute as CFString, &value)
            == .success
    }

    // MARK: One window

    public static func scan(_ root: AXUIElement, frame: CGRect, options: Options = Options()) -> Census {
        var census = Census(window: frame)
        var extra = [(AXUIElement, String, Int, CGRect)]()
        let began = ProcessInfo.processInfo.systemUptime
        let limit = began + options.deadline
        var stats = Census.Stats()

        func single(_ element: AXUIElement, _ name: String) -> AnyObject? {
            var value: CFTypeRef?
            stats.calls += 1
            let result = AXUIElementCopyAttributeValue(element, name as CFString, &value)
            if result != .success, result != .noValue, result != .attributeUnsupported { stats.failures += 1 }
            return result == .success ? value : nil
        }

        func rows(_ element: AXUIElement, clip: CGRect) -> [AXUIElement] {
            // No notion of visible rows. Read a page at a time and stop at
            // the first page that lies below the visible part.
            var result = [AXUIElement]()
            var index = 0
            while ProcessInfo.processInfo.systemUptime < limit {
                var raw: CFArray?
                stats.calls += 1
                guard
                    AXUIElementCopyAttributeValues(
                        element, kAXChildrenAttribute as CFString, index, options.rowPage, &raw) == .success,
                    let page = raw as? [AXUIElement], !page.isEmpty
                else { break }
                result += page
                index += page.count
                if page.count < options.rowPage { break }
                // Where the last one of this page is tells whether to go on.
                if let last = page.last, let p = single(last, kAXPositionAttribute).flatMap(point), p.y > clip.maxY {
                    break
                }
                if result.count >= options.maxItems { break }
            }
            return result
        }

        func read(_ element: AXUIElement, carefully: Bool, clip: CGRect) -> Reading? {
            var reading = Reading()
            switch options.strategy {
            case .naive:
                guard let role = single(element, kAXRoleAttribute) as? String else { return nil }
                reading.role = role
                reading.subrole = single(element, kAXSubroleAttribute) as? String
                if let p = single(element, kAXPositionAttribute), let s = single(element, kAXSizeAttribute) {
                    reading.frame = rect(p, s)
                }
                reading.enabled = single(element, kAXEnabledAttribute) as? Bool ?? true
                reading.children = elements(single(element, kAXChildrenAttribute)) ?? []
            case .batched, .pruned:
                let wary = carefully && options.strategy == .pruned
                var values: CFArray?
                stats.calls += 1
                guard AXUIElementCopyMultipleAttributeValues(element, wary ? careful : full, [], &values) == .success,
                    let fields = values as? [AnyObject], fields.count >= 6, let role = fields[0] as? String
                else {
                    stats.failures += 1
                    return nil
                }
                reading.role = role
                reading.subrole = fields[1] as? String
                reading.frame = rect(fields[2], fields[3])
                reading.enabled = fields[4] as? Bool ?? true
                // An empty answer is not trusted: newer Chromium says a web
                // area has no visible children while it has a page full.
                if !wary {
                    reading.children = elements(fields[5]) ?? []
                } else if let visible = elements(fields[5]), !visible.isEmpty {
                    reading.children = visible
                    // The header is not a row, but it is drawn.
                    if fields.count > 7, CFGetTypeID(fields[7]) == AXUIElementGetTypeID() {
                        reading.children.append(fields[7] as! AXUIElement)
                    }
                } else if fields.count > 6, let visible = elements(fields[6]), !visible.isEmpty {
                    reading.children = visible
                } else if RoleRule.of(role, reading.subrole).sparse {
                    reading.children = rows(element, clip: clip)
                } else {
                    reading.children = elements(single(element, kAXChildrenAttribute)) ?? []
                }
            }
            return reading
        }

        struct Visit {
            let element: AXUIElement
            let depth: Int
            let parent: Int
            let clip: CGRect
            /// The nearest enclosing frame, which may scroll without saying so.
            let within: CGRect
            let flags: Flags
            let carefully: Bool
        }
        var stack = [
            Visit(element: root, depth: 0, parent: -1, clip: frame, within: frame, flags: [], carefully: false)
        ]
        while let visit = stack.popLast() {
            if census.items.count >= options.maxItems || ProcessInfo.processInfo.systemUptime >= limit {
                stats.truncated = true
                break
            }
            guard let reading = read(visit.element, carefully: visit.carefully, clip: visit.clip) else { continue }
            stats.nodes += 1
            var rule = RoleRule.of(reading.role, reading.subrole)
            // A web page's button is often a plain box with a click handler.
            // The app still lists pressing among the things it can do.
            if options.pressable, reading.role == "AXGroup", visit.flags.contains(.web), let frame = reading.frame,
                frame.width >= 12, frame.width <= 420, frame.height >= 12, frame.height <= 72
            {
                var names: CFArray?
                stats.calls += 1
                if AXUIElementCopyActionNames(visit.element, &names) == .success,
                    (names as? [String] ?? []).contains(kAXPressAction)
                {
                    rule = RoleRule(kind: .button, flags: .roleless, descend: false)
                }
            }
            var clip = visit.clip
            var within = visit.within
            var index = visit.parent
            let flags = visit.flags.union(rule.flags)
            if let frame = reading.frame {
                let shown = frame.intersection(visit.clip)
                if options.strategy == .pruned {
                    // Scrolled out of view, or outside the part being asked about.
                    if shown.isNull || shown.width < 1 || shown.height < 1 || flattened(frame, against: visit.clip)
                        || flattened(frame, against: visit.within)
                    {
                        stats.pruned += 1
                        continue
                    }
                    if let region = options.region, !region.intersects(shown) {
                        stats.pruned += 1
                        continue
                    }
                }
                let thin = min(shown.width, shown.height) < 3
                if var kind = rule.kind, !shown.isNull, shown.width >= 1, shown.height >= 1,
                    !thin || (kind == .separator && max(shown.width, shown.height) >= 8)
                {
                    // A text view that cannot be typed into is writing to
                    // read, not a field.
                    if reading.role == "AXTextArea", !flags.contains(.secure) {
                        var settable = DarwinBoolean(false)
                        stats.calls += 1
                        if AXUIElementIsAttributeSettable(visit.element, kAXValueAttribute as CFString, &settable)
                            == .success, !settable.boolValue
                        {
                            kind = .text
                        }
                    }
                    var own = flags
                    if !reading.enabled { own.insert(.disabled) }
                    if shown != frame { own.insert(.clipped) }
                    // The web marker is inherited, not a property of one node.
                    census.items.append(
                        Item(kind, frame: frame, shown: shown, depth: visit.depth, parent: visit.parent, flags: own))
                    index = census.items.count - 1
                    if options.lines, !own.contains(.secure), kind == .text || reading.role == "AXTextArea" {
                        extra.append((visit.element, reading.role, index, shown))
                    }
                }
                if rule.clips, !shown.isNull { clip = shown }
                if !shown.isNull { within = shown }
            }
            guard rule.descend, visit.depth < options.maxDepth else { continue }
            let inherited = flags.intersection(.web)
            // The stack is last in, first out. Push in reverse to keep the
            // order the app lists, which is usually back to front.
            for child in reading.children.reversed() {
                stack.append(
                    Visit(
                        element: child, depth: visit.depth + 1, parent: index, clip: clip, within: within,
                        flags: inherited,
                        carefully: reading.role == "AXScrollArea"))
            }
        }

        if options.lines {
            var probe = TextProbe(limit: limit, budget: options.maxLines)
            if options.trace { probe.trace = [] }
            for (element, role, index, shown) in extra {
                guard ProcessInfo.processInfo.systemUptime < limit, probe.budget > 0 else {
                    stats.truncated = true
                    break
                }
                let found = probe.lines(of: element, role: role, shown: shown)
                if options.trace, let last = probe.trace?.indices.last {
                    probe.trace?[last] += " → " + found.map {
                        String(format: "(%.0f,%.0f %.0f×%.0f)", $0.minX, $0.minY, $0.width, $0.height)
                    }.joined(separator: " ")
                }
                for rect in found {
                    census.lines.append(TextLine(owner: index, rect: rect))
                }
            }
            census.notes = probe.trace ?? []
            census.lines = TextLine.joined(census.lines)
            stats.textCalls = probe.calls
            stats.calls += probe.calls
        }
        stats.seconds = ProcessInfo.processInfo.systemUptime - began
        census.stats = stats
        return census
    }
}
