#if DEBUG
import AppKit
import LoopCore
@preconcurrency import ScreenCaptureKit

/// Exercise both screen readers against a second, disposable AppKit app.
/// Requires preexisting capture permission for the test process. Never ask
/// for permission, load a profile, or accept an arbitrary target app/PID.
@available(macOS 15.2, *)
@MainActor extension GravityCheck {
    static func externalBoxes() async throws {
        guard CGPreflightScreenCaptureAccess() else {
            print("skipped: the test process has no screen recording permission")
            exit(77)
        }
        guard let area = NSScreen.screens.first?.visibleFrame, area.height >= 770, area.width >= 940,
            let binary = Bundle.main.executableURL
        else { exit(77) }
        let fm = FileManager.default
        let id = "studio.lilloop.gravity-fixture"
        let bundle = fm.temporaryDirectory.appendingPathComponent("LilLoopBoxes-\(UUID().uuidString).app")
        let folder = bundle.appendingPathComponent("Contents/MacOS")
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: bundle) }
        let plist: [String: Any] = [
            "CFBundleIdentifier": id, "CFBundleName": "Box fixture",
            "CFBundleExecutable": "Fixture", "CFBundlePackageType": "APPL", "LSUIElement": true,
        ]
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            .write(to: bundle.appendingPathComponent("Contents/Info.plist"))
        let child = Process(), input = Pipe()
        let executable = folder.appendingPathComponent("Fixture")
        try fm.copyItem(at: binary, to: executable)
        child.executableURL = executable
        // Reuse the same two windows as the Accessibility integration test,
        // without enabling accessibility or reading its element tree.
        child.arguments = [
            "--access-fixture", String(Double(area.minX + 60)), String(Double(area.minY + 285)), "--elements",
        ]
        child.standardInput = input
        try child.run()
        defer {
            try? input.fileHandleForWriting.close()
            if child.isRunning { child.terminate() }
            child.waitUntilExit()
        }
        let pid = child.processIdentifier
        var game = Game(now: Date())
        game.preferences.desktop = DesktopOptions(view: .wall)
        game.preferences.size = 110
        game.preferences.roaming = .still
        game.companion.identity = CharacterIdentity(look: .first, features: .preset(.first))
        let model = Model(game: game), d = Director(model: model)
        d.windows.enabled = true
        d.windows.onlyOwners = [pid]
        d.panel.alphaValue = 0
        d.update()
        let session = BoxSession(d)
        defer { session.stop(); d.suspend(true) }
        func wait(_ ms: Int) async throws { try await Task.sleep(for: .milliseconds(ms)) }
        func until(_ seconds: Double, _ good: () -> Bool) async throws -> Bool {
            let deadline = CACurrentMediaTime() + seconds
            while CACurrentMediaTime() < deadline {
                if good() { return true }
                try await wait(35)
            }
            return good()
        }
        // The compositor scales newly opened windows for their first few
        // frames. Wait for actual content width before taking ground truth.
        let ready = try await until(4) {
            let shown = d.visibleWindows().filter(\.usable)
            return shown.count == 2 && shown.allSatisfy { abs($0.frame.width - 480) < 0.5 }
        }
        let panels = d.visibleWindows().filter(\.usable).sorted { $0.frame.minX < $1.frame.minX }
        guard ready, child.isRunning, panels.count == 2, panels.allSatisfy({ $0.owner == pid }),
            NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == id
        else { throw Failed(description: "missing isolated fixture") }
        let first = panels[0], second = panels[1]
        func place(_ p: CGPoint, over box: WindowStack.Box, waitForImage: Bool = true) async throws {
            guard child.isRunning, box.owner == pid else { throw Failed(description: "fixture exited") }
            let point = CGPoint(x: box.frame.minX + p.x, y: box.frame.minY + p.y)
            d.press(d.panel.screenPoint())
            d.carry(point, force: true)
            if waitForImage {
                try await wait(165)
                await session.waitForSample()
            }
            d.release(point)
            guard
                try await until(1.7, { d.grip == nil && d.pendingDrop == nil && d.settling == nil && d.flight == nil })
            else {
                throw Failed(description: "drop did not finish")
            }
        }
        func on(_ box: WindowStack.Box, _ y: CGFloat) -> Bool {
            return d.landing?.source == pid && d.landing?.number == box.number && d.landing?.isWindow == false
                && abs(d.foot.y - box.frame.minY - y) <= 1.1
        }
        try check(!model.privacy.wantsGeometry && !model.privacy.wantsTime, "no app usage or accessibility tracking")
        // These positions are fixture assertions. The reader receives only
        // a filter (first mode) or a cursor and the window stack (second).
        let upper = CGPoint(x: 191, y: 390), lower = CGPoint(x: 194, y: 130)
        try await place(upper, over: first)
        try check(session.count == 0 && d.landing == nil, "internal objects unavailable before opt-in")
        let available = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        guard
            let chosen = available.windows.first(where: {
                $0.windowID == first.number && $0.owningApplication?.processID == pid
                    && $0.owningApplication?.bundleIdentifier == id
            })
        else {
            throw Failed(description: "test window not available")
        }
        session.connect(SCContentFilter(desktopIndependentWindow: chosen))
        try await place(upper, over: first)
        try check(
            on(first, 290) && session.count >= 2, "isolated second process, first window, upper lip within one point")
        try await place(lower, over: first)
        try check(on(first, 170), "repeated drag in the selected window")
        try await place(lower, over: second)
        try check(d.landing == nil && session.count == 0, "same app's second window stays private")
        session.stop()
        // This check is about captured windows; Accessibility is the default.
        model.set(\Monitoring.platformReader, .screen)
        model.set(\Monitoring.automaticPlatforms, true)
        // Restore only persisted profile data, with a brand-new owner of
        // an empty cache. No live filter is transferred to this session.
        do {
            let data = try JSONEncoder().encode(model.game)
            let restored = Model(game: try JSONDecoder().decode(Game.self, from: data))
            let next = Director(model: restored)
            next.windows.enabled = true
            next.windows.onlyOwners = [pid]
            next.panel.alphaValue = 0
            next.update()
            let reader = BoxSession(next)
            defer { reader.stop(); next.suspend(true) }
            try check(
                restored.privacy.automaticPlatforms == true && !restored.privacy.wantsGeometry,
                "automatic choice survives profile restoration without AX")
            next.pollPlatforms?()
            let ids: Set<CGWindowID> = [first.number, second.number]
            try check(
                try await until(3.6) { Set(reader.cached.keys) == ids }
                    && !restored.linkedWindow && next.grip == nil && restored.detectedElements > 5,
                "a clean session loads both windows without a picker, cached map or first drag")
        }
        let initialReads = session.reads
        session.simulateDeniedAccess = true
        d.pollPlatforms?()
        try check(
            model.needsRecording && session.reads == initialReads && session.count == 0,
            "no permission prompt, image or fallback picker from the automatic timer")
        session.simulateDeniedAccess = false
        session.poll(force: true)
        try check(try await until(3) { session.cached.count == 2 }, "both visible windows detected before first drag")
        try check(
            model.detectedWindows == 2 && model.detectedElements == session.count && !model.linkedWindow,
            "automatic mode requires no picker")
        func detected(_ kind: VisibleObject.Kind, in box: WindowStack.Box, at point: CGPoint) -> ScreenElement? {
            let p = CGPoint(x: box.frame.minX + point.x, y: box.frame.minY + point.y)
            return session.cached[box.number]?.elements.first { $0.kind == kind && $0.rect.contains(p) }
        }
        let label = CGPoint(x: 70, y: 337), button = CGPoint(x: 401, y: 260)
        let entry = CGPoint(x: 200, y: 40), icon = CGPoint(x: 403, y: 324)
        for box in [first, second] {
            try check(
                detected(.text, in: box, at: label) != nil && detected(.button, in: box, at: button) != nil,
                "Korean line and native button localized together")
            try check(
                detected(.icon, in: box, at: icon) != nil && detected(.field, in: box, at: entry) != nil,
                "icon and real text field detected in screen coordinates")
        }
        let before = session.reads
        for _ in 0..<40 { d.pollPlatforms?() }
        try check(session.reads == before, "frame ticks cannot start a burst of reads")
        for (kind, box, point) in [
            (VisibleObject.Kind.text, first, label), (.button, second, button),
            (.field, first, entry), (.icon, second, icon),
        ] {
            let edge = detected(kind, in: box, at: point)?.rect.maxY
            try await place(point, over: box, waitForImage: false)
            try check(
                d.landing?.detail == kind && d.landing?.number == box.number && abs((edge ?? -1) - d.foot.y) < 0.5,
                "direct placement on \(kind.rawValue) reaches its measured top edge")
        }
        session.reveal()
        try check(try await until(1.2) { session.showingPreview }, "live marks use a click-through panel")
        session.simulateDeniedAccess = true
        session.poll(force: true)
        try check(
            session.count == 0 && model.detectedWindows == 0 && model.needsRecording,
            "lost permission clears all geometry immediately")
        try check(try await until(0.7) { !session.showingPreview }, "permission loss also dismisses the marks")
        session.simulateDeniedAccess = false
        session.stop()
        try await place(lower, over: second, waitForImage: false)
        try check(on(second, 170), "automatic reader resolves a fast cold drop on the second window")
        try await place(upper, over: first)
        try check(on(first, 290), "automatic reader switches back to the first window")
        let old = d.foot
        try input.fileHandleForWriting.write(contentsOf: Data("move 0 28 12\n".utf8))
        try check(
            try await until(1.4) { abs(d.foot.x - old.x - 28) < 1 && abs(d.foot.y - old.y - 12) < 1 },
            "follow external window translation")
        try input.fileHandleForWriting.write(contentsOf: Data("hide 0 upper\n".utf8))
        try check(
            try await until(3.2) { d.landing?.number == first.number && abs(d.foot.y - first.frame.minY - 182) <= 1.1 },
            "a changed external window drops the actor to the lower card")
        model.set(\Monitoring.rules, [AppRule(id: id, name: "Box fixture", excluded: true)])
        d.windows.clear()
        try await place(lower, over: second)
        try check(d.landing == nil && session.count == 0, "excluded app cannot supply pixels or a platform")
        model.set(\Monitoring.rules, [])
        model.set(\Monitoring.paused, true)
        try await place(upper, over: first)
        try check(d.landing == nil && session.count == 0, "pause clears all external supports")
    }
}
#endif
