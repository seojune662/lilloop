import Foundation
import CoreGraphics

/// One on-screen window as the window server reports it, front to back.
package struct Pane: Equatable, Sendable {
    package let number: UInt32
    package let source: Int32
    package let frame: CGRect
    package init(number: UInt32, source: Int32, frame: CGRect) {
        self.number = number
        self.source = source
        self.frame = frame
    }
}

package extension Landmarks {
    /// Rectangles inside a window are global points. A window that only
    /// moved carries them along. One that changed size has a new layout.
    func aligned(to frame: CGRect) -> Landmarks? {
        guard abs(frame.width - window.width) <= 1.5, abs(frame.height - window.height) <= 1.5 else { return nil }
        let dx = frame.minX - window.minX, dy = frame.maxY - window.maxY
        if window == frame { return self }
        func move(_ r: CGRect) -> CGRect { dx == 0 && dy == 0 ? r : r.offsetBy(dx: dx, dy: dy) }
        return Landmarks(
            window: frame, buttons: buttons.map(move), boxes: boxes.map(move), blocked: blocked.map(move),
            source: source, number: number, covers: covers,
            elements: elements.map { ScreenElement($0.kind, move($0.rect)) }, uprights: uprights.map(move))
    }
}

/// What was last read inside each permitted window, and when to look again.
/// A read is asked for by a change, not by a clock: a window notification,
/// input in that window, or a seat on it. Rectangles only live in memory.
package struct AccessAtlas: Sendable {
    package struct Job: Equatable, Sendable {
        package let source: Int32
        package let panes: [Pane]
        package init(source: Int32, panes: [Pane]) {
            self.source = source
            self.panes = panes
        }
    }
    private struct Entry: Sendable {
        let source: Int32
        /// Nil when the app offered nothing for this window.
        var map: Landmarks?
        let size: CGSize
        let read: Double
        var due: Double
        var touched = -Double.infinity
        var misses = 0
    }
    /// With nothing happening, a window is read again after this long.
    package static let keep = 30.0
    /// A window that is being typed, clicked or scrolled in.
    package static let active = 3.0
    /// The window the character sits on.
    package static let seated = 0.8
    /// Shortest pause between two reads of one app.
    package static let gap = 0.5
    /// Windows of one app read in a single pass.
    package static let batch = 3
    /// A window that could not be read is tried again this soon, then
    /// after twice as long each time. It may have been caught opening or
    /// being dragged, or its app was busy for a moment.
    package static let retry = 1.5

    private var entries = [UInt32: Entry]()
    private var quiet = [Int32: Double]()
    private var noted = [Int32: Double]()
    private var began = [Int32: Double]()
    private var paced = [Int32: Double]()

    package init() {}
    package var isEmpty: Bool { entries.isEmpty && quiet.isEmpty && began.isEmpty }

    /// Forget windows that left the screen. A window with a new size is
    /// due at once; its old rectangles are already withheld by `aligned`.
    package mutating func sync(_ panes: [Pane], now: Double) {
        var present = [UInt32: Pane]()
        for pane in panes { present[pane.number] = pane }
        for (number, entry) in entries {
            guard let pane = present[number], pane.source == entry.source else {
                entries[number] = nil
                continue
            }
            if abs(pane.frame.width - entry.size.width) > 1.5 || abs(pane.frame.height - entry.size.height) > 1.5 {
                entries[number]?.due = min(entry.due, now)
            }
        }
        let owners = Set(panes.map(\.source))
        quiet = quiet.filter { owners.contains($0.key) }
        noted = noted.filter { owners.contains($0.key) }
        began = began.filter { owners.contains($0.key) }
        paced = paced.filter { owners.contains($0.key) }
    }

    /// An app said one of its windows changed. Wait until it has been
    /// still for `settle`, so a drag or a resize is read once at its end.
    package mutating func note(_ source: Int32, now: Double, settle: Double) {
        let time = now + max(0, settle)
        quiet[source] = time
        noted[source] = now
        for (number, entry) in entries where entry.source == source { entries[number]?.due = time }
    }

    /// Bring one window's next read forward to `within` seconds of its last.
    package mutating func hasten(_ number: UInt32, within: Double, now: Double) {
        guard let entry = entries[number] else { return }
        entries[number]?.due = min(entry.due, max(now, entry.read + within))
    }

    /// Someone typed, clicked or scrolled in this window. Read it at the
    /// active pace, and once more after the last input so that a view
    /// caught halfway through a change is not kept.
    package mutating func touch(_ number: UInt32, now: Double) {
        hasten(number, within: Self.active, now: now)
        entries[number]?.touched = now
    }

    /// The character was just picked up and can be dropped anywhere.
    package mutating func expedite(_ panes: [Pane], now: Double) {
        for pane in panes { hasten(pane.number, within: 1, now: now) }
    }

    private func wants(_ pane: Pane, at time: Double) -> Bool {
        guard let entry = entries[pane.number], entry.source == pane.source else { return true }
        return entry.due <= time
    }
    private func ready(_ source: Int32) -> Double {
        max(quiet[source] ?? -.infinity, (paced[source] ?? -.infinity) + Self.gap)
    }

    /// The frontmost window that is due, with the same app's other due windows.
    package func next(_ targets: [Pane], now: Double) -> Job? {
        for pane in targets where wants(pane, at: now) && ready(pane.source) <= now {
            let group = targets.filter { $0.source == pane.source && wants($0, at: now + 0.25) }
            return Job(source: pane.source, panes: Array(group.prefix(Self.batch)))
        }
        return nil
    }

    /// When `next` can first return a job, if nothing else changes.
    package func soonest(_ targets: [Pane], now: Double) -> Double? {
        targets.map { pane -> Double in
            let due = entries[pane.number].flatMap { $0.source == pane.source ? $0.due : nil } ?? now
            return max(due, ready(pane.source), now)
        }.min()
    }

    /// A read under the player's hand is not paced, and does not delay
    /// the regular reads of the same app.
    package mutating func begin(_ job: Job, now: Double, paced counts: Bool = true) {
        began[job.source] = now
        if counts { paced[job.source] = now }
    }

    /// Maps are in AppKit points and carry the window number they were
    /// asked for. A pane with no map is remembered too, so an app that
    /// offers nothing is asked less and less often.
    package mutating func store(_ maps: [Landmarks], for job: Job, now: Double) {
        let changed = (noted[job.source] ?? -.infinity) > (began[job.source] ?? now)
        for pane in job.panes {
            let old = entries[pane.number].flatMap { $0.source == pane.source ? $0 : nil }
            let touched = old?.touched ?? -.infinity
            let found = maps.first { $0.number == pane.number && $0.source == pane.source }
            // The position comes from the read itself, which is newer than
            // the window list. The size is the one later lists are compared to.
            let map = found.map {
                Landmarks(
                    window: CGRect(
                        x: $0.window.minX, y: $0.window.maxY - pane.frame.height,
                        width: pane.frame.width, height: pane.frame.height),
                    buttons: $0.buttons, boxes: $0.boxes, blocked: $0.blocked,
                    source: pane.source, number: pane.number, elements: $0.elements, uprights: $0.uprights)
            }
            let misses = map == nil ? (old?.misses ?? 0) + 1 : 0
            var wait = now - touched < Self.active ? Self.active : Self.keep
            if misses > 0 { wait = min(wait, Self.retry * pow(2, Double(min(misses, 8) - 1))) }
            let due = changed ? max(now, quiet[job.source] ?? now) : now + wait
            entries[pane.number] = Entry(
                source: pane.source, map: map, size: pane.frame.size, read: now, due: due, touched: touched,
                misses: misses)
        }
    }

    /// As read. The caller aligns each map with the live window frame.
    package func maps(for targets: [Pane]) -> [Landmarks] {
        targets.compactMap { pane in
            entries[pane.number].flatMap { $0.source == pane.source ? $0.map : nil }
        }
    }
}
