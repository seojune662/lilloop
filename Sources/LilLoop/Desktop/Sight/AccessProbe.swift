#if DEBUG
import AppKit
import CensusKit
import LoopCensus
import LoopCore

/// `LilLoop --inspect-access [--most 8] [--wake]`: read the windows in front
/// the way automatic platforms do by default (Accessibility, no capture)
/// and print what each gave, per kind, with the time it took.
///
/// Nothing shows on screen and nothing is captured. No title, value or
/// text of any window is asked for or printed: app names, sizes and counts
/// only. Without `--wake` no app is asked to build its tree, so a Chromium
/// or Electron app that nobody woke reads as nearly empty.
@MainActor enum AccessProbe {
    static func handles(_ arguments: [String]) -> Bool {
        guard arguments.dropFirst().first == "--inspect-access" else { return false }
        func flag(_ key: String) -> String? {
            guard let index = arguments.firstIndex(of: key), arguments.indices.contains(index + 1) else { return nil }
            return arguments[index + 1]
        }
        let most = max(1, min(12, Int(flag("--most") ?? "8") ?? 8))
        let wake = arguments.contains("--wake")
        guard AXIsProcessTrusted() else {
            print("손쉬운 사용 권한이 없습니다.")
            exit(1)
        }
        AccessCensus.bePatient()
        let top = CGDisplayBounds(CGMainDisplayID()).height
        var covers = [CGRect]()
        var shown = 0
        for window in ScreenCensus.windows(minimum: CGSize(width: 100, height: 90)) {
            let frame = CGRect(
                x: window.frame.minX, y: top - window.frame.maxY, width: window.frame.width,
                height: window.frame.height)
            defer { covers.append(frame) }
            guard shown < most, window.pid != getpid() else { continue }
            let display = CGRect(x: -100_000, y: -100_000, width: 200_000, height: 200_000)
            guard let exposure = WindowExposure(frame: frame, display: display, covers: covers) else { continue }
            shown += 1
            let app = NSRunningApplication(processIdentifier: window.pid)
            let name = app?.localizedName ?? "?"
            let toolkit = Toolkit.of(window.pid).rawValue
            let began = ProcessInfo.processInfo.systemUptime
            var line = "\(name) [\(toolkit)] \(Int(frame.width))×\(Int(frame.height))"
            do {
                let map = try AccessCensus.read(
                    pid: window.pid, number: window.number, frame: frame, exposure: exposure, top: top, wake: wake)
                let ms = (ProcessInfo.processInfo.systemUptime - began) * 1000
                var kinds = [String: Int]()
                for element in map.elements { kinds[element.kind.rawValue, default: 0] += 1 }
                let tally = kinds.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")
                line += String(format: " %.0fms", ms) + " · " + (tally.isEmpty ? "nothing" : tally)
                if !map.boxes.isEmpty { line += ", shelf \(map.boxes.count)" }
            } catch {
                let ms = (ProcessInfo.processInfo.systemUptime - began) * 1000
                line += String(format: " %.0fms", ms) + " · \(error)"
            }
            print(line)
        }
        exit(0)
    }
}
#endif
