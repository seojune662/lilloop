import AppKit
import ApplicationServices
import CensusKit
import Foundation

enum Scan {
    static func options(_ arguments: Arguments) -> AXCensus.Options {
        var options = AXCensus.Options()
        if let name = arguments.string("strategy"), let strategy = AXCensus.Strategy(rawValue: name) {
            options.strategy = strategy
        }
        options.lines = !arguments.has("no-lines")
        options.deadline = arguments.double("deadline", 2.0)
        return options
    }

    static func summary(_ census: Census) -> String {
        census.histogram.map { "\($0.0.rawValue) \($0.1)" }.joined(separator: " · ")
    }

    static func run(_ arguments: Arguments) {
        requireTrust()
        let readings = ScreenCensus.survey(
            options: options(arguments), most: arguments.int("windows", 12), hidden: arguments.has("hidden"))
        print(pad("앱", 16), pad("종류", 9), pad("요소", 6), pad("보임", 6), pad("글줄", 6), pad("요청", 7), pad("ms", 8), "생략")
        var total = 0, visible = 0, lines = 0
        for reading in readings {
            guard let census = reading.census else {
                print(pad(reading.app, 16), pad(reading.toolkit.rawValue, 9), "창을 내주지 않음")
                continue
            }
            let seen = census.items.filter { !$0.flags.contains(.covered) }.count
            total += census.items.count
            visible += seen
            lines += census.lines.count
            print(
                pad(reading.app, 16), pad(reading.toolkit.rawValue, 9), pad("\(census.items.count)", 6),
                pad("\(seen)", 6), pad("\(census.lines.count)", 6), pad("\(census.stats.calls)", 7),
                pad(milliseconds(census.stats.seconds), 8),
                "\(census.stats.pruned)" + (census.stats.truncated ? " (시간 초과)" : ""))
            print("   ", summary(census))
        }
        for (name, census) in ScreenCensus.fixtures(options: options(arguments)) {
            total += census.items.count
            visible += census.items.count
            print(
                pad(name, 16), pad("system", 9), pad("\(census.items.count)", 6), pad("\(census.items.count)", 6),
                pad("0", 6), pad("\(census.stats.calls)", 7), milliseconds(census.stats.seconds))
            print("   ", summary(census))
        }
        print("합계: 요소 \(total)개 · 가려지지 않은 요소 \(visible)개 · 글줄 \(lines)개")
    }

    /// The same windows read three ways. A tree can change between two
    /// passes, so each way is repeated and the median is reported.
    static func bench(_ arguments: Arguments) {
        requireTrust()
        let runs = arguments.int("runs", 5)
        let order = ScreenCensus.windows()
        var seen = Set<pid_t>()
        print(
            pad("앱", 16), pad("방식", 9), pad("요소", 7), pad("요청", 7), pad("ms(중앙값)", 11), pad("ms(최소)", 9),
            "요청당 µs")
        for window in order.prefix(arguments.int("windows", 12)) where window.pid != getpid() {
            guard seen.insert(window.pid).inserted else { continue }
            let name = NSRunningApplication(processIdentifier: window.pid)?.localizedName ?? "?"
            for strategy in AXCensus.Strategy.allCases {
                var options = AXCensus.Options()
                options.strategy = strategy
                options.lines = false
                options.deadline = 6
                var times = [Double](), items = 0, calls = 0
                for _ in 0..<runs {
                    guard
                        let reading = ScreenCensus.survey(options: options, most: 1, only: [window.pid], hidden: true)
                            .first,
                        let census = reading.census
                    else { continue }
                    times.append(census.stats.seconds)
                    items = census.items.count
                    calls = census.stats.calls
                }
                guard !times.isEmpty else {
                    print(pad(name, 16), "창을 내주지 않음")
                    break
                }
                let mid = median(times)
                print(
                    pad(name, 16), pad(strategy.rawValue, 9), pad("\(items)", 7), pad("\(calls)", 7),
                    pad(milliseconds(mid), 11), pad(milliseconds(times.min() ?? 0), 9),
                    String(format: "%.0f", calls > 0 ? mid * 1_000_000 / Double(calls) : 0))
            }
        }
    }
}

/// Roles and frames of one app's tree, for finding out how a toolkit
/// describes itself. Nothing else is requested.
enum Tree {
    static func run(_ arguments: Arguments) {
        requireTrust()
        let depth = arguments.int("depth", 6)
        let names = [kAXRoleAttribute, kAXSubroleAttribute, kAXPositionAttribute, kAXSizeAttribute, kAXChildrenAttribute] as CFArray
        var printed = 0
        func show(_ element: AXUIElement, _ level: Int) {
            guard printed < arguments.int("max", 400) else { return }
            var values: CFArray?
            guard AXUIElementCopyMultipleAttributeValues(element, names, [], &values) == .success,
                let fields = values as? [AnyObject], fields.count == 5
            else {
                print(String(repeating: "  ", count: level) + "(읽을 수 없음)")
                return
            }
            var frame = "-"
            if CFGetTypeID(fields[2]) == AXValueGetTypeID(), CFGetTypeID(fields[3]) == AXValueGetTypeID() {
                var p = CGPoint.zero, s = CGSize.zero
                AXValueGetValue(fields[2] as! AXValue, .cgPoint, &p)
                AXValueGetValue(fields[3] as! AXValue, .cgSize, &s)
                frame = String(format: "(%.0f, %.0f, %.0f×%.0f)", p.x, p.y, s.width, s.height)
            }
            let kids = (fields[4] as? [AXUIElement]) ?? []
            printed += 1
            print(
                String(repeating: "  ", count: level) + (fields[0] as? String ?? "?")
                    + ((fields[1] as? String).map { " [\($0)]" } ?? "") + " \(frame) · 자식 \(kids.count)")
            if level < depth { for kid in kids { show(kid, level + 1) } }
        }
        let pid: pid_t
        if let bundle = arguments.string("bundle"),
            let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first
        {
            pid = app.processIdentifier
        } else if let number = arguments.string("pid").flatMap(Int32.init) {
            pid = number
        } else {
            print("--bundle 또는 --pid 가 필요합니다.")
            return
        }
        // Starting from the windows leaves the application element alone.
        // Chromium takes a question about that element's role as the sign
        // that an assistive app has arrived.
        if arguments.has("from-windows") {
            for pane in AXCensus.panes(of: pid) { show(pane.element, 0) }
        } else {
            show(AXUIElementCreateApplication(pid), 0)
        }
    }
}

/// Chromium builds its accessibility tree only when asked. Assistive apps
/// ask by setting one attribute on the application element. This is the
/// one place the lab writes to another process, and it only accepts a
/// process the lab started itself.
enum Switch {
    static func set(_ pid: pid_t, _ name: String, _ value: Bool) -> AXError {
        let app = AXUIElementCreateApplication(pid)
        return AXUIElementSetAttributeValue(app, name as CFString, value ? kCFBooleanTrue : kCFBooleanFalse)
    }
    static func state(_ pid: pid_t, _ name: String) -> Bool? {
        let app = AXUIElementCreateApplication(pid)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, name as CFString, &value) == .success else { return nil }
        return value as? Bool
    }
    static func run(_ arguments: Arguments) {
        requireTrust()
        guard let pid = arguments.string("pid").flatMap(Int32.init) else { return }
        let name = arguments.string("attribute") ?? "AXManualAccessibility"
        let before = state(pid, name)
        let result = set(pid, name, !arguments.has("off"))
        print("\(name): \(String(describing: before)) → \(String(describing: state(pid, name))) (결과 \(result.rawValue))")
    }
}

/// Which single question makes Chromium start building its tree? Each step
/// asks one thing, then reads what the fixture says about itself.
enum Trigger {
    static func run(_ arguments: Arguments) {
        requireTrust()
        guard let pid = arguments.string("pid").flatMap(Int32.init), let path = arguments.string("truth") else { return }
        func inside() -> String {
            Thread.sleep(forTimeInterval: 0.5)
            guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
                let truth = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            else { return "?" }
            return "\(truth["features"] ?? "nil")".replacingOccurrences(of: "\n", with: " ")
        }
        func value(_ element: AXUIElement, _ name: String) -> AnyObject? {
            var value: CFTypeRef?
            return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
        }
        let app = AXUIElementCreateApplication(pid)
        print("처음:", inside())
        let windows = value(app, kAXWindowsAttribute) as? [AXUIElement] ?? []
        print("앱의 AXWindows 조회 후 (창 \(windows.count)개):", inside())
        guard let window = windows.first else { return }
        _ = value(window, kAXPositionAttribute)
        print("창의 AXPosition 조회 후:", inside())
        _ = value(window, kAXRoleAttribute)
        print("창의 AXRole 조회 후:", inside())
        var cursor = window
        var level = 0
        while let kids = value(cursor, kAXChildrenAttribute) as? [AXUIElement], let first = kids.first, level < 9 {
            level += 1
            cursor = first
            print("깊이 \(level)의 AXChildren 조회 후 (자식 \(kids.count)개):", inside())
            _ = value(cursor, kAXRoleAttribute)
            print("깊이 \(level) 요소의 AXRole 조회 후:", inside())
        }
        _ = value(app, kAXRoleAttribute)
        print("앱의 AXRole 조회 후:", inside())
    }
}
