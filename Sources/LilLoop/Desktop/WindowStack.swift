import AppKit
import LoopCore

/// Only the outer geometry of individual windows, ordered front to back.
/// Read on a carry/fall or while following an actual support, and about
/// once a second while the player has window positions switched on. No
/// titles, pixel data, application history or accessibility attributes.
@MainActor final class WindowStack {
    struct Box: Equatable, Sendable {
        let number: CGWindowID
        let owner: pid_t
        let frame: CGRect
        let usable: Bool
    }
    static let excluded: Set<String> = [
        "com.apple.loginwindow", "com.apple.SecurityAgent", "com.apple.Passwords",
        "com.apple.keychainaccess", "com.apple.systempreferences", "com.apple.ScreenSaver.Engine",
        "com.apple.dock", "com.apple.controlcenter", "com.apple.notificationcenterui",
    ]
    private var stack: [Box] = []
    private var sampled: Double = -100
    private var region = CGRect.zero
    var enabled = false
    // On a locked Mac WindowServer may still report the user's windows
    // as onscreen even though AppKit cannot hit-test them. This optional
    // session flag supplements the workspace's sleep and login notices.
    static var screenLocked: Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return session?["CGSSessionScreenIsLocked"] as? Bool == true
    }
    #if DEBUG
    var onlyOwners: Set<pid_t>?
    #endif
    /// This app's own drawing surfaces besides the character's panel (the
    /// teammates' panel over the whole display): never a window to stand on
    /// or behind. See PitchPlay.swift.
    var overlays: Set<CGWindowID> = [] {
        didSet { if overlays != oldValue { clear() } }
    }

    func clear() {
        sampled = -100
        stack = []
    }

    static func allowed(_ pid: pid_t, policy: Monitoring) -> Bool {
        guard !policy.paused, let app = NSRunningApplication(processIdentifier: pid),
            let name = app.bundleIdentifier, !name.isEmpty, !app.isTerminated,
            !excluded.contains(name),
            !policy.rules.contains(where: { $0.id == name && $0.excluded })
        else { return false }
        return true
    }

    private func windows(in screen: CGRect, policy: Monitoring, ignoring panel: Int) -> [Box] {
        #if DEBUG
        // Offscreen tests can only use their own explicitly isolated panels.
        if onlyOwners != [getpid()] && Self.screenLocked { return [] }
        #else
        guard !Self.screenLocked else { return [] }
        #endif
        guard !policy.paused, enabled, let top = NSScreen.screens.first?.frame.maxY,
            let rows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]]
        else { return [] }
        var seen = [pid_t: Bool]()
        var result = [Box]()
        for row in rows {
            guard let pid = row[kCGWindowOwnerPID as String] as? Int32, pid > 0,
                let number = row[kCGWindowNumber as String] as? UInt32, number != UInt32(exactly: panel),
                !overlays.contains(number),
                let level = row[kCGWindowLayer as String] as? Int, (0...5).contains(level),
                (row[kCGWindowAlpha as String] as? Double ?? 1) > 0.10,
                let bounds = row[kCGWindowBounds as String] as? [String: Any],
                let raw = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                raw.width >= 16, raw.height >= 14
            else { continue }
            #if DEBUG
            if let onlyOwners, !onlyOwners.contains(pid) { continue }
            #endif
            let frame = CGRect(x: raw.minX, y: top - raw.maxY, width: raw.width, height: raw.height)
            guard screen.intersects(frame) else { continue }
            if seen[pid] == nil {
                seen[pid] = pid == getpid() || Self.allowed(pid, policy: policy)
            }
            let eligible = seen[pid] == true && level == 0 && raw.width >= 60 && raw.height >= 38
            result.append(Box(number: number, owner: pid, frame: frame, usable: eligible))
            if result.count == 96 { break }
        }
        return result
    }

    /// A private, paused or otherwise ineligible window can occlude an
    /// eligible one. It can never contribute a platform behind that cover.
    func read(in area: CGRect, policy: Monitoring, ignoring panel: Int, force: Bool = false) -> [Box] {
        guard enabled, !policy.paused else { clear(); return [] }
        let t = CACurrentMediaTime()
        if force || region != area || t - sampled > 1.0 / 26 {
            region = area
            stack = windows(in: area, policy: policy, ignoring: panel)
            sampled = t
        }
        return stack
    }

    static func under(_ pointer: CGPoint, in list: [Box]) -> Box? {
        guard let first = list.first(where: { $0.frame.contains(pointer) }), first.usable else { return nil }
        return first
    }

    /// `access` holds what was read inside permitted windows, by window
    /// number. A map is used only while its window keeps the size it was
    /// read at, moved to wherever that window is now.
    static func combine(
        _ order: [Box], own: Landmarks?, access: [CGWindowID: Landmarks], visual: [CGWindowID: Landmarks]
    )
        -> [Landmarks]
    {
        var maps = [Landmarks]()
        var covers = [CGRect]()
        func matches(_ map: Landmarks?, _ box: Box) -> Landmarks? {
            guard let map, map.source == box.owner else { return nil }
            if let n = map.number { return n == box.number ? map : nil }
            let r = map.window
            guard abs(r.minX - box.frame.minX) < 3, abs(r.maxY - box.frame.maxY) < 3,
                abs(r.width - box.frame.width) < 4, abs(r.height - box.frame.height) < 4
            else { return nil }
            return map
        }
        for item in order {
            defer { covers.append(item.frame) }
            guard item.usable else { continue }
            let read = access[item.number].flatMap { $0.source == item.owner ? $0.aligned(to: item.frame) : nil }
            let native = matches(own, item) ?? read
            // A fall can outlive the last drag sample. Carry the pixels'
            // geometry with their window and discard a resized layout.
            let pixel = matches(visual[item.number], item)?.aligned(to: item.frame)
            var inside = native?.boxes ?? []
            var elements = native?.elements ?? []
            if let pixel {
                if inside.isEmpty {
                    inside = pixel.boxes
                } else {
                    inside += pixel.boxes.filter { !inside.contains($0) }
                }
                if elements.isEmpty {
                    elements = pixel.elements
                } else {
                    // Exact AX controls and their visual twins share one ledge.
                    elements += pixel.elements.filter { p in
                        !elements.contains { a in
                            abs(a.rect.midX - p.rect.midX) < 4 && abs(a.rect.maxY - p.rect.maxY) < 3
                                && abs(a.rect.width - p.rect.width) < 18
                        }
                    }
                }
            }
            maps.append(
                Landmarks(
                    window: item.frame, buttons: native?.buttons ?? [], boxes: inside,
                    blocked: native?.blocked ?? [], source: item.owner, number: item.number, covers: covers,
                    elements: elements, uprights: (native?.uprights ?? []) + (pixel?.uprights ?? [])))
        }
        return maps
    }
}
