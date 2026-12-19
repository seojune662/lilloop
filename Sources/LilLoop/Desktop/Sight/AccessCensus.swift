import AppKit
import CensusKit
import LoopCensus
import LoopCore

/// One window, read by asking its app instead of taking a picture.
///
/// 사용자 결정(2026-12-20): 창 안의 글자와 버튼은 기본으로 손쉬운 사용으로 찾는다.
/// No capture runs, so macOS shows no screen-sharing indicator and nothing
/// is measured pixel by pixel. `AXCensus` asks only for roles, frames and the
/// bounds of lines of writing; titles, values, labels and contents are never
/// requested. What an app does not list (a card that is only drawn, a
/// photograph, the inside of a canvas) is not found this way.
enum AccessCensus {
    enum Failure: Error {
        /// LIL LOOP is not allowed under Accessibility.
        case untrusted
        /// The app lists no window with this frame.
        case unlisted
    }

    /// Seconds one window may take. A busy app is read again later.
    static let deadline = 0.35

    /// Once, before the first read: an app that does not answer holds a
    /// question for half a second instead of the system's six. Questions
    /// that set their own limit keep it.
    static func bePatient() { AXCensus.setPatience(0.5) }

    /// - Parameters:
    ///   - frame: the window in AppKit screen points.
    ///   - exposure: what no window in front and no display edge hides,
    ///     relative to the window. Elements outside it are left out.
    ///   - top: the top of the primary display, to turn AppKit points into
    ///     the global points Accessibility uses.
    ///   - wake: ask the app's own role first. Chromium and Electron build
    ///     their tree only after that question, and keep it afterwards.
    static func read(
        pid: pid_t, number: CGWindowID, frame: CGRect, exposure: WindowExposure?, top: CGFloat, wake: Bool
    ) throws -> Landmarks {
        guard AXIsProcessTrusted() else { throw Failure.untrusted }
        if wake { AXCensus.wake(pid) }
        let global = CensusReading.global(frame, top: top)
        guard
            let pane = AXCensus.panes(of: pid).first(where: {
                !$0.minimized && abs($0.frame.minX - global.minX) < 3 && abs($0.frame.minY - global.minY) < 3
                    && abs($0.frame.width - global.width) < 4 && abs($0.frame.height - global.height) < 4
            })
        else { throw Failure.unlisted }
        var options = AXCensus.Options()
        options.deadline = deadline
        if let seen = exposure?.regions.reduce(CGRect.null, { $0.union($1) }), !seen.isNull {
            // Branches that lie wholly under another window are not followed.
            options.region = CGRect(
                x: global.minX + seen.minX, y: global.maxY - seen.maxY, width: seen.width, height: seen.height)
        }
        let census = AXCensus.scan(pane.element, frame: global, options: options)
        return CensusReading.listed(census, bounds: frame, top: top, visible: exposure?.regions)
            .landmarks(source: pid, number: number)
    }
}
