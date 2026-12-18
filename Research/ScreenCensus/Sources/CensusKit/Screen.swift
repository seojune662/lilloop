import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

/// One window as the window server lists it. Its title is never requested.
public struct WindowInfo: Sendable, Equatable {
    public let number: CGWindowID
    public let pid: pid_t
    /// Global points, origin at the top-left of the primary display.
    public let frame: CGRect
    public let layer: Int
    public init(number: CGWindowID, pid: pid_t, frame: CGRect, layer: Int) {
        self.number = number
        self.pid = pid
        self.frame = frame
        self.layer = layer
    }
}

public enum Toolkit: String, Sendable {
    case native = "AppKit", electron = "Electron", chromium = "Chromium", flutter = "Flutter", qt = "Qt"

    /// Decided by what is inside the app bundle, without running anything.
    public static func of(_ pid: pid_t) -> Toolkit {
        guard let url = NSRunningApplication(processIdentifier: pid)?.bundleURL else { return .native }
        let folder = url.appendingPathComponent("Contents/Frameworks").path
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
        if names.contains(where: { $0.hasPrefix("Electron Framework") }) { return .electron }
        if names.contains(where: {
            $0.hasPrefix("Chromium Embedded") || $0.hasSuffix("Chrome Framework.framework")
                || $0.hasPrefix("Microsoft Edge Framework") || $0.hasPrefix("Brave Browser Framework")
        }) {
            return .chromium
        }
        if names.contains(where: { $0.hasPrefix("FlutterMacOS") }) { return .flutter }
        if names.contains(where: { $0.hasPrefix("QtCore") }) { return .qt }
        return .native
    }
}

public enum ScreenCensus {
    public struct Reading: Sendable {
        public let window: WindowInfo
        public let app: String
        public let toolkit: Toolkit
        /// Nil when the app listed no window with this frame.
        public var census: Census?
        /// Frames of the windows in front of this one.
        public let covers: [CGRect]
    }

    /// Ordinary windows on screen, front to back.
    public static func windows(minimum: CGSize = CGSize(width: 60, height: 38)) -> [WindowInfo] {
        let rows =
            CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        return rows.compactMap { row in
            guard let pid = row[kCGWindowOwnerPID as String] as? Int32, pid > 0,
                let number = row[kCGWindowNumber as String] as? UInt32,
                let layer = row[kCGWindowLayer as String] as? Int, layer == 0,
                (row[kCGWindowAlpha as String] as? Double ?? 1) > 0.1,
                let bounds = row[kCGWindowBounds as String] as? [String: Any],
                let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                frame.width >= minimum.width, frame.height >= minimum.height
            else { return nil }
            return WindowInfo(number: number, pid: pid, frame: frame, layer: layer)
        }
    }

    static func close(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 3 && abs(a.minY - b.minY) < 3 && abs(a.width - b.width) < 4
            && abs(a.height - b.height) < 4
    }

    /// The parts of `rect` that none of `covers` hides.
    public static func exposed(_ rect: CGRect, under covers: [CGRect]) -> [CGRect] {
        var pieces = [rect]
        for cover in covers where cover.intersects(rect) {
            var next = [CGRect]()
            for piece in pieces {
                let cut = piece.intersection(cover)
                if cut.isNull || cut.isEmpty {
                    next.append(piece)
                    continue
                }
                if cut.minY > piece.minY {
                    next.append(CGRect(x: piece.minX, y: piece.minY, width: piece.width, height: cut.minY - piece.minY))
                }
                if cut.maxY < piece.maxY {
                    next.append(CGRect(x: piece.minX, y: cut.maxY, width: piece.width, height: piece.maxY - cut.maxY))
                }
                if cut.minX > piece.minX {
                    next.append(CGRect(x: piece.minX, y: cut.minY, width: cut.minX - piece.minX, height: cut.height))
                }
                if cut.maxX < piece.maxX {
                    next.append(CGRect(x: cut.maxX, y: cut.minY, width: piece.maxX - cut.maxX, height: cut.height))
                }
            }
            pieces = next
            if pieces.isEmpty { break }
        }
        return pieces
    }

    /// Mark what a window in front hides. An element counts as covered when
    /// less than a third of it can be seen.
    public static func markCovered(_ census: inout Census, covers: [CGRect]) {
        let covers = covers.filter { $0.intersects(census.window) }
        census.covers = covers
        guard !covers.isEmpty else { return }
        func hidden(_ rect: CGRect) -> Bool {
            guard covers.contains(where: { $0.intersects(rect) }) else { return false }
            return exposed(rect, under: covers).reduce(0) { $0 + $1.area } < rect.area * 0.34
        }
        for index in census.items.indices where hidden(census.items[index].shown) {
            census.items[index].flags.insert(.covered)
        }
        // A line of writing nobody can see is not there to stand on.
        census.lines.removeAll { hidden($0.rect) }
    }

    /// Every ordinary window on screen. Each app is asked once for its window
    /// list; a window it does not list stays unread.
    ///
    /// `hidden` reads windows that lie entirely behind another, and then
    /// nothing is marked as covered: the reading is of the window alone.
    public static func survey(
        options: AXCensus.Options = .init(), most: Int = 12, only: Set<pid_t>? = nil, hidden: Bool = false
    ) -> [Reading] {
        let order = windows()
        var listed = [pid_t: [AXCensus.Pane]]()
        var names = [pid_t: (String, Toolkit)]()
        var result = [Reading]()
        var covers = [CGRect]()
        for window in order {
            defer { covers.append(window.frame) }
            if let only, !only.contains(window.pid) { continue }
            guard result.count < most, window.pid != getpid() else { continue }
            // Entirely behind one other window: nothing of it can be seen.
            if !hidden, covers.contains(where: { $0.contains(window.frame) }) { continue }
            if names[window.pid] == nil {
                let app = NSRunningApplication(processIdentifier: window.pid)
                names[window.pid] = (app?.localizedName ?? "?", Toolkit.of(window.pid))
            }
            if listed[window.pid] == nil { listed[window.pid] = AXCensus.panes(of: window.pid) }
            var census: Census?
            if let index = listed[window.pid]?.firstIndex(where: { !$0.minimized && close($0.frame, window.frame) }),
                let pane = listed[window.pid]?.remove(at: index)
            {
                var read = AXCensus.scan(pane.element, frame: pane.frame, options: options)
                if !hidden { markCovered(&read, covers: covers) }
                census = read
            }
            let (name, toolkit) = names[window.pid]!
            result.append(Reading(window: window, app: name, toolkit: toolkit, census: census, covers: covers))
        }
        return result
    }

    /// The menu bar titles of the app in front, and the icons in the Dock.
    /// Both are drawn outside any window.
    public static func fixtures(options: AXCensus.Options = .init()) -> [(String, Census)] {
        var result = [(String, Census)]()
        let screen = CGDisplayBounds(CGMainDisplayID())
        if let front = NSWorkspace.shared.frontmostApplication?.processIdentifier {
            let app = AXUIElementCreateApplication(front)
            var bar: CFTypeRef?
            if AXUIElementCopyAttributeValue(app, kAXMenuBarAttribute as CFString, &bar) == .success, let bar,
                CFGetTypeID(bar) == AXUIElementGetTypeID()
            {
                result.append(("menu bar", AXCensus.scan(bar as! AXUIElement, frame: screen, options: options)))
            }
        }
        if let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first {
            let app = AXUIElementCreateApplication(dock.processIdentifier)
            result.append(("Dock", AXCensus.scan(app, frame: screen, options: options)))
        }
        return result
    }
}
