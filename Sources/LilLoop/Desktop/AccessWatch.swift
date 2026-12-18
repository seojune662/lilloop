import AppKit
import ApplicationServices

/// Window notifications from apps the player opted in. A notification only
/// says that remembered rectangles may be out of date. The element it
/// carries is never read, and nothing is ever sent to the other app.
@MainActor final class AccessWatch {
    private struct Handle: @unchecked Sendable { let observer: AXObserver }
    private final class Tap {
        var observer: AXObserver?
        var joining: Task<Void, Never>?
        var retry = 0.0
    }
    private static let live = NSHashTable<AccessWatch>.weakObjects()
    nonisolated private static let names: [String] = [
        kAXWindowMovedNotification, kAXWindowResizedNotification, kAXWindowCreatedNotification,
        kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification,
        kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification,
        kAXApplicationHiddenNotification, kAXApplicationShownNotification,
    ]
    private var taps = [pid_t: Tap]()
    /// The process, and whether its window merely moved.
    var onChange: ((pid_t, Bool) -> Void)?
    var isEmpty: Bool { taps.isEmpty }
    #if DEBUG
    func listening(to pid: pid_t) -> Bool { taps[pid]?.observer != nil }
    #endif

    init() { Self.live.add(self) }

    /// Listen to exactly these processes. Registration talks to the other
    /// app, so it happens off the main thread and gives up on a slow one.
    func follow(_ wanted: Set<pid_t>) {
        for (pid, tap) in taps where !wanted.contains(pid) {
            release(tap)
            taps[pid] = nil
        }
        let now = ProcessInfo.processInfo.systemUptime
        for pid in wanted where pid > 0 {
            let tap = taps[pid] ?? Tap()
            taps[pid] = tap
            guard tap.observer == nil, tap.joining == nil, now >= tap.retry else { continue }
            let worker = Task.detached(priority: .utility) { Self.register(pid) }
            tap.joining = Task { [weak self, weak tap] in
                let handle = await worker.value
                guard let self, let tap, self.taps[pid] === tap else { return }
                tap.joining = nil
                guard let handle else {
                    tap.retry = ProcessInfo.processInfo.systemUptime + 30
                    return
                }
                tap.observer = handle.observer
                CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(handle.observer), .commonModes)
            }
        }
    }

    private func release(_ tap: Tap) {
        tap.joining?.cancel()
        tap.joining = nil
        if let observer = tap.observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        tap.observer = nil
    }

    private func received(_ pid: pid_t, moved: Bool) {
        guard taps[pid]?.observer != nil else { return }
        onChange?(pid, moved)
    }

    /// The context is the process number itself, so a late callback can
    /// never reach freed memory. Sources are only ever added to the main
    /// run loop, which is where the callback hops back onto the main actor.
    nonisolated private static func register(_ pid: pid_t) -> Handle? {
        guard AXIsProcessTrusted(), !Task.isCancelled else { return nil }
        var made: AXObserver?
        let created = AXObserverCreate(
            pid,
            { _, _, name, context in
                let pid = pid_t(truncatingIfNeeded: Int(bitPattern: context))
                let moved = (name as String) == kAXWindowMovedNotification
                MainActor.assumeIsolated {
                    for watch in AccessWatch.live.allObjects { watch.received(pid, moved: moved) }
                }
            }, &made)
        guard created == .success, let observer = made else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        let context = UnsafeMutableRawPointer(bitPattern: Int(pid))
        var added = 0
        for name in names {
            guard !Task.isCancelled else { return nil }
            switch AXObserverAddNotification(observer, app, name as CFString, context) {
            case .success, .notificationAlreadyRegistered: added += 1
            case .cannotComplete, .apiDisabled, .invalidUIElement: return added > 0 ? Handle(observer: observer) : nil
            default: continue
            }
        }
        return added > 0 ? Handle(observer: observer) : nil
    }
}
