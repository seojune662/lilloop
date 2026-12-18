#if DEBUG
import AppKit
import SwiftUI
import LoopCore

extension Coordinator {
    /// `--live-check`: composited pictures of this app's own windows, taken
    /// with `screencapture -l`. A cached view cannot draw the sidebar, toolbar
    /// or title bar materials. Same in-memory profile as `--inspect-ui`; the
    /// windows stay behind everything else and never take the keyboard.
    func liveCheck() {
        Task { @MainActor in
            await runLiveCheck()
            NSApp.terminate(nil)
        }
    }

    private func runLiveCheck() async {
        guard let window = home, let model else { preconditionFailure("Missing game window") }
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent(".build/Review/Live")
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let light = NSAppearance(named: .aqua), dark = NSAppearance(named: .darkAqua)
        func shot(_ target: NSWindow, _ name: String, wait: Double = 0.7) async {
            target.alphaValue = 1
            try? await Task.sleep(for: .seconds(wait))
            if name.hasPrefix("playground"),let content=target.contentView {
                func preview(_ view:NSView) -> PracticeStage? {
                    if let stage=view as? PracticeStage {return stage}
                    for subview in view.subviews { if let stage=preview(subview) {return stage} }
                    return nil
                }
                if let stage=preview(content) {
                    stage.showForInspection(at:name == "playground" ? 1.102:2.73)
                    CATransaction.flush()
                    try? await Task.sleep(for:.milliseconds(72))
                }
            }
            let file = root.appendingPathComponent(name + ".png")
            let capture = Process()
            capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            capture.arguments = ["-x", "-o", "-l", String(target.windowNumber), file.path]
            try? capture.run()
            capture.waitUntilExit()
            print("Captured", name, target.frame.size, "status", capture.terminationStatus)
        }
        precondition(model.setup == .firstMeeting && !model.privacy.recordTime)
        window.appearance = light
        await shot(window, "setup")
        window.appearance = dark
        await shot(window, "setup-dark")
        window.appearance = light
        model.begin(name: "Sol", with: .tabby, look: .first, at: model.now)
        precondition(model.setup == nil)
        if CommandLine.arguments.contains("--parkour") {
            model.page = .store
            await shot(window, "playground", wait: 1.55)
            model.page = .home
            model.space(\.character, .football)
            model.practiceCourse = .harbor
            model.followRunner = true
            window.appearance = dark
            try? await Task.sleep(for: .milliseconds(220))
            model.page = .store
            await shot(window, "playground-dark", wait: 2.89)
            window.setContentSize(window.contentMinSize)
            await shot(window, "playground-small")
            return
        }
        if CommandLine.arguments.contains("--quick-play") {
            model.showTip = false
            // Show permission controls here without a real handler or
            // any request for access to the desktop.
            if #available(macOS 15.2, *) {
                model.onBoxes = {}
                model.onStudy = {}
            }
            model.update {
                $0.saveGoal(Goal(title: "작업 시작 전 책 한 장 읽기", habit: .study, minutes: 10, created: model.today))
                $0.saveGoal(Goal(title: "점심 먹고 산책하기", habit: .exercise, minutes: 20, created: model.today))
            }
            model.toggle(model.goals[0])
            model.message = nil
            model.space(\.character, .tabby)
            model.pausePlay()
            model.space(\.followsCursor, true)
            await showPanel(false, "before-play")
            model.onFreePlay?(.tabby)
            precondition(model.playsFreely && director?.free != nil)
            let live = director?.free
            await showPanel(true, "following")
            model.space(\.followsCursor, false)
            precondition(director?.free === live && !model.space.followsCursor)
            await showPanel(false, "exploring")
            return
        }
        await shot(window, "home-first")
        model.showTip = false
        guard Feature.journal else {
            // The app as it ships now: home, the store, and settings in three parts.
            precondition(model.actor == .tabby && model.owned == [.tabby] && !model.grows)
            await shot(window, "home")
            model.page = .store
            await shot(window, "store", wait: 1.5)
            window.appearance = dark
            await shot(window, "store-dark")
            model.acquire(.football)
            model.use(.football)
            model.message = nil
            precondition(model.actor == .football && model.owned.count == 2)
            model.page = .home
            await shot(window, "home-dark")
            window.appearance = light
            model.acquire(.original)
            model.use(.original)
            model.message = nil
            await shot(window, "home-baby")
            window.setContentSize(window.contentMinSize)
            await shot(window, "home-min")
            model.page = .store
            await shot(window, "store-min", wait: 1.5)
            // 설정 is a page of this window; the smallest window is the tight case.
            for pane in SettingsPane.shown {
                showSettings(pane)
                precondition(model.page == .settings && model.settingsPane == pane)
                await shot(window, "settings-\(pane.rawValue)")
            }
            await showPanel(false, "panel")
            await showPanel(true, "panel-dark")
            precondition(!model.privacy.recordTime && model.privacy.rules.isEmpty)
            return
        }
        model.update {
            $0.saveGoal(Goal(title: "작업 시작 전 책 한 장 읽기", habit: .study, minutes: 10, created: model.today))
            $0.saveGoal(Goal(title: "점심 먹고 산책하기", habit: .exercise, minutes: 20, created: model.today))
            $0.saveGoal(Goal(title: "앱 한 화면 완성하기", habit: .work, repeats: false, minutes: 25, created: model.today))
        }
        model.toggle(model.goals[0])
        model.start(model.goals[2])
        model.message = nil
        await shot(window, "home")
        window.appearance = dark
        await shot(window, "home-dark")
        model.page = .goals
        await shot(window, "goals-dark")
        window.appearance = light
        await shot(window, "goals")
        model.page = .album
        await shot(window, "timeline")
        let normal = window.frame.size
        window.setContentSize(window.contentMinSize)
        await shot(window, "timeline-min")
        model.page = .home
        await shot(window, "home-min")
        model.page = .activity
        await shot(window, "activity-min")
        window.setFrame(NSRect(origin: window.frame.origin, size: normal), display: true)
        model.update {
            $0.record(Activity(day: model.today, label: "도서관 공부", seconds: 3440, category: .focus))
            $0.record(Activity(day: model.today, label: "동영상 보기", seconds: 7200, category: .leisure))
        }
        await shot(window, "activity")
        window.appearance = dark
        model.page = .album
        await shot(window, "timeline-dark")
        window.appearance = light

        for pane in SettingsPane.shown {
            showSettings(pane)
            precondition(model.page == .settings && model.settingsPane == pane)
            await shot(window, "settings-\(pane.rawValue)")
        }
        window.appearance = dark
        await shot(window, "settings-dark")
        window.appearance = light

        // The menu bar panel's content, outside its popover.
        func showPanel(_ night: Bool, _ name: String) async {
            let content = StatusPanel(open: { _ in }, settings: {}, quit: {})
                .environment(model).environment(\.locale, Locale(identifier: "ko_KR"))
            let sample = NSWindow(contentViewController: NSHostingController(rootView: content))
            sample.styleMask = [.titled, .fullSizeContentView]
            sample.titlebarAppearsTransparent = true
            sample.titleVisibility = .hidden
            sample.appearance = night ? dark : light
            sample.setFrameOrigin(window.frame.origin)
            sample.showForInspection()
            await shot(sample, name)
            sample.orderOut(nil)
        }
        await showPanel(false, "panel")
        await showPanel(true, "panel-dark")
        precondition(!model.privacy.recordTime && model.privacy.rules.isEmpty)
    }

    /// `--background-check`: the real windows, menu bar item and Dock policy
    /// with an in-memory profile. Nothing is saved, no login item or alert is
    /// requested. It takes the keyboard for a few seconds.
    func backgroundCheck() {
        Task { @MainActor in
            await runBackgroundCheck()
            NSApp.terminate(nil)
        }
    }

    private func runBackgroundCheck() async {
        guard let window = home, let model, let director else { preconditionFailure("Missing game window") }
        func pause(_ seconds: Double = 0.5) async { try? await Task.sleep(for: .seconds(seconds)) }
        // What this process asked for must be what the system shows.
        func policy() -> NSApplication.ActivationPolicy {
            let seen = NSRunningApplication.current.activationPolicy
            precondition(seen == NSApp.activationPolicy(), "The system still shows policy \(seen.rawValue)")
            return seen
        }
        print(
            "Bundle", Bundle.main.bundleIdentifier ?? "none", "agent",
            Bundle.main.infoDictionary?["LSUIElement"] ?? "unset")
        await pause()
        // First launch: the setup window is open and the app is in the Dock.
        precondition(model.setup == .firstMeeting && window.isVisible && policy() == .regular)
        precondition(!director.panel.isVisible && !Background.packaged && !Background.opensAtLogin)
        model.begin(name: "Sol", with: .tabby, look: .first, at: model.now)
        await pause()
        precondition(model.setup == nil && model.showTip && director.panel.isVisible)
        // Closing the window leaves the Dock. The companion and the menu stay.
        window.performClose(nil)
        await pause()
        precondition(!window.isVisible && policy() == .accessory, "Closing the window must leave the Dock")
        precondition(director.panel.isVisible, "The companion stays on the desktop")
        // Everyday use from the menu bar, with the window closed.
        togglePanel()
        await pause(0.8)
        guard popover.isShown, let surface = popover.contentViewController?.view.window else {
            preconditionFailure("The menu bar panel did not open")
        }
        print("Panel", surface.frame.size, "key", surface.isKeyWindow, "active", NSApp.isActive)
        precondition(policy() == .accessory && abs(surface.frame.width - 312) < 40 && surface.frame.height > 200)
        if Feature.journal {
            precondition(model.quickAdd(title: "물 한 잔 마시기", habit: .rest) && model.goals.count == 1)
            model.toggle(model.goals[0])
            precondition(model.goals[0].isDone(model.today) && !window.isVisible)
        } else {
            // A second character is taken and worn without the window.
            model.acquire(.football)
            model.use(.football)
            precondition(model.actor == .football && model.owned.count == 2 && !window.isVisible)
        }
        togglePanel()
        await pause(0.7)
        precondition(!popover.isShown && policy() == .accessory && !window.isVisible)
        // “LIL LOOP 열기” and Settings bring the Dock icon back while open.
        let page: Page = Feature.journal ? .goals : .store
        showHome(page: page)
        await pause()
        precondition(window.isVisible && policy() == .regular && model.page == page)
        // 설정 is a page of the same window, and opens it when it was closed.
        window.performClose(nil)
        await pause()
        precondition(!window.isVisible && policy() == .accessory)
        showSettings(.desktop)
        await pause()
        precondition(window.isVisible && policy() == .regular, "Settings must bring the window back")
        precondition(model.page == .settings && model.settingsPane == .desktop)
        window.performClose(nil)
        await pause()
        precondition(!window.isVisible && policy() == .accessory)
        // Opening the app again from Finder or the Dock shows the window.
        _ = applicationShouldHandleReopen(NSApp, hasVisibleWindows: false)
        await pause()
        precondition(window.isVisible && policy() == .regular)
        print("Verified first-launch window, closing to the menu bar, panel use, settings and reopen")
        // Optionally wait for a real reopen from LaunchServices (`open` on
        // the running bundle), which a delegate call above only imitates.
        guard ProcessInfo.processInfo.arguments.contains("--await-reopen") else { return }
        window.performClose(nil)
        await pause()
        precondition(!window.isVisible && policy() == .accessory)
        FileHandle.standardError.write(Data("READY\n".utf8))
        var shown = false
        for _ in 0..<48 where !shown {
            await pause(0.25)
            shown = window.isVisible
        }
        await pause()
        let regular = NSRunningApplication.current.activationPolicy == .regular
        FileHandle.standardError.write(Data("Reopen shown=\(shown) dock=\(regular)\n".utf8))
    }
}
#endif
