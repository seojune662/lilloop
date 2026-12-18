import AppKit
import SwiftUI
import LoopCore
import LoopArt

@main
struct Entry {
    @MainActor static func main() {
        #if DEBUG
        if AccessCheck.handles(CommandLine.arguments) { return }
        if let test = CommandLine.arguments.dropFirst().first,
            ["--test-gravity", "--test-screen-contact"].contains(test)
        {
            guard #available(macOS 15.2, *) else { exit(77) }
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            Task { @MainActor in
                do {
                    if test == "--test-gravity" { try await GravityCheck.run() } else { try await SightCheck.run() }
                    exit(0)
                } catch { print("Interaction check failed", error); exit(1) }
            }
            app.run()
            return
        }
        #endif
        if CensusProbe.handles(CommandLine.arguments) { return }
        if CommandLine.arguments.dropFirst().first == "--inspect-surface" {
            do { try SceneProbe.run(Array(CommandLine.arguments.dropFirst(2))) } catch {
                FileHandle.standardError.write(Data("이미지 또는 화면 좌표를 확인할 수 없습니다.\n".utf8))
                exit(1)
            }
            return
        }
        if CommandLine.arguments.dropFirst().first == "--verify-resources" {
            // The release smoke test must not start the game, open a window
            // or consult the player's save, permissions or personal photos.
            guard Bundle.main.url(forResource: "LilLoop_LoopArt", withExtension: "bundle") != nil else {
                print("Missing resource bundle")
                exit(1)
            }
            var frames: [ArtFrame] = [.meadow, .baby]
            for i in 0..<8 { frames += [.idle(i), .crawling(i)] }
            for i in 0..<4 { frames += [.feeling(i), .family(i)] }
            for age in Stage.allCases {
                frames.append(.portrait(age.id))
                if age != .baby {
                    frames += [.point(age.id), .rest(age.id)]
                    for i in 0..<4 { frames.append(.step(age: age.id, frame: i)) }
                }
                if age.isAdult { frames.append(.tease(age.id)) }
            }
            frames += Felt.allCases.map(ArtFrame.felt)
            for look in Look.allCases {
                for frame in frames {
                    guard let image = Art.image(frame, look: look), image.width > 0, image.height > 0 else {
                        print("Missing frame", look, frame)
                        exit(1)
                    }
                }
            }
            guard Art.checkProjections() else { exit(1) }
            guard ActionPhotos.shared.checkPhotos(), Course.allCases.allSatisfy({ $0.backdrop() != nil }) else {
                print("Missing playground photo, obstacle or landscape")
                exit(1)
            }
            for actor in DesktopActor.allCases where actor != .original {
                guard Studio.shared.draw(.init(.adult, .wall, .climb, tick: 7), actor: actor, pixels: 144) != nil
                else {
                    print("Missing playground pose", actor)
                    exit(1)
                }
            }
            var rigs=0
            for actor in DesktopActor.allCases {
                let stages:[Stage]=actor == .original ? Stage.allCases:[.adult]
                for stage in stages {
                    let looks:[Look]=actor == .original ? Look.allCases:[.first]
                    for look in looks {
                        var movement=LiveMotion()
                        movement.speed=1.4;movement.pace=0.8;movement.stride=0.34;movement.heading=0.388
                        guard let figure=Kinetic.shared.draw(movement,actor:actor,stage:stage,look:look,pixels:142),
                              figure.rect.width>0.1,figure.rect.height>0.25 else {
                            print("Missing articulated character",actor,stage,look)
                            exit(1)
                        }
                        rigs+=1
                    }
                }
            }
            print("Verified",rigs,"Metal rigs from the installed bundle")
            print("Verified", DesktopActor.allCases.count - 1, "photographic characters and", Course.allCases.count, "courses")
            print("Verified", frames.count, "frame references per look,", Look.allCases.count, "looks")
            return
        }
        let app = NSApplication.shared
        let coordinator = Coordinator()
        // Start without a Dock icon. The window, when wanted, brings it back.
        app.setActivationPolicy(.accessory)
        app.delegate = coordinator
        withExtendedLifetime(coordinator) { app.run() }
    }
}

/// The application lives in the menu bar. The window is for the first setup
/// and for browsing; closing it leaves the companion and the menu running.
@MainActor
final class Coordinator: NSObject, NSApplicationDelegate, NSWindowDelegate, NSPopoverDelegate {
    private(set) var model: Model!
    private(set) var director: Director!
    private(set) var monitor: ActivityObserver!
    private(set) var home: NSWindow!
    private(set) var preferences: NSWindow?
    private var tabs: NSTabViewController?
    private var item: NSStatusItem?
    private var talkCommand: NSMenuItem?
    private var studyCommand: NSMenuItem?
    private var boxesCommand: NSMenuItem?
    private var detailsCommand: NSMenuItem?
    private var detectionLabel: NSMenuItem?
    let popover = NSPopover()
    private var before: NSRunningApplication?
    private var pulse: Timer?
    private var sleepReasons = Set<String>()
    private var diagnostic = false
    private var renderingOnly = false
    private let korean = Locale(identifier: "ko_KR")

    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = ProcessInfo.processInfo.arguments
        #if DEBUG
        let sandbox = args.contains("--profile-sandbox") || Bundle.main.bundleIdentifier == "studio.lilloop.preview"
        let live = args.contains("--live-check"), background = args.contains("--background-check")
        renderingOnly = args.contains("--inspect-ui") || live
        diagnostic = renderingOnly || sandbox || background
        #endif
        if !diagnostic, let identifier = Bundle.main.bundleIdentifier,
            let previous = NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
                .first(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier })
        {
            previous.activate()
            NSApplication.shared.terminate(nil)
            return
        }
        let now = Date()
        let store: LocalStore? = diagnostic ? nil : .live
        do {
            let existing = store.map { FileManager.default.fileExists(atPath: $0.file.path) } ?? false
            let game = try store?.load(now: now) ?? Game(now: now)
            let mode: SetupMode? =
                game.companion.identity?.features != nil
                ? nil : (existing && game.hasPlayHistory ? .previousVersion : .firstMeeting)
            model = Model(game: game, now: now, store: store, setup: mode)
        } catch {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
            let warning = NSAlert()
            warning.messageText = "저장된 기록을 열 수 없습니다."
            warning.informativeText = "\(error.localizedDescription)\n기존 파일은 그대로 두었습니다.\n\(LocalStore.live.file.path)"
            warning.addButton(withTitle: "폴더 열기")
            warning.addButton(withTitle: "종료")
            if warning.runModal() == .alertFirstButtonReturn {
                NSWorkspace.shared.open(LocalStore.live.directory)
            }
            NSApp.terminate(nil)
            return
        }
        director = Director(model: model)
        director.windows.enabled = !diagnostic
        monitor = ActivityObserver(model: model)
        if diagnostic {
            model.requestTrust = nil
            model.refreshTrust = nil
            model.probeAt = nil
            if renderingOnly { director.panel.alphaValue = 0 }
        }
        model.onPreferencesChanged = { [weak self] in
            self?.director.update()
            self?.monitor.preferencesChanged()
        }
        monitor.onLandmarks = { [weak self] in self?.director.setLandmarks($0) }
        monitor.windows = { [weak self] in self?.director.visibleWindows() ?? [] }
        if #available(macOS 15.2, *), !renderingOnly {
            model.onStudy = { [weak self] in self?.requestStudy() }
            model.onCancelStudy = { [weak self] in
                self?.director.stopStudy()
                self?.director.stopPlatforms?()
                self?.director.windows.clear()
            }
            if !diagnostic { enableBoxControls() }
        }
        model.showWindow = { [weak self] in self?.showHome() }
        model.openSettings = { [weak self] in self?.showSettings($0) }
        model.onAnnounce = { [weak self] title, body in self?.announce(title, body) }
        model.onPreview = { [weak self] in
            self?.showHome()
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(350))
                self?.director.preview()
            }
        }
        buildMenus()
        if !renderingOnly { buildStatusItem() }
        createHome()
        model.ownMap = { [weak self] in
            guard let self, let home = self.home, self.model.setup == nil,
                self.model.sheet == nil
            else { return nil }
            return LedgeMark.map(window: home, gear: self.model.previewAnchor?())
        }
        // Only the first setup, or a profile left unfinished, opens the window.
        // A profile from before the menu bar item gets one introduction.
        let introduced = diagnostic || UserDefaults.standard.bool(forKey: "menuBarIntroduced")
        if !introduced {
            UserDefaults.standard.set(true, forKey: "menuBarIntroduced")
            if model.setup == nil { model.showTip = true }
        }
        if diagnostic || model.setup != nil || !introduced { showHome() }
        if !diagnostic && WindowStack.screenLocked {
            sleepReasons.insert("lock")
            monitor.suspend(true)
            director.suspend(true)
        } else {
            director.update()
        }
        #if DEBUG
        if diagnostic {
            if background { backgroundCheck() } else if live { liveCheck() } else if !sandbox { inspectUI() }
            return
        }
        #endif
        if sleepReasons.isEmpty { director.pollPlatforms?() }
        let notifications = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
            NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.didWakeNotification,
            NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification,
        ] {
            notifications.addObserver(self, selector: #selector(powerChanged(_:)), name: name, object: nil)
        }
        notifications.addObserver(
            self, selector: #selector(displaysChanged),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(displaysChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let timer = Timer(timeInterval: 1, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        timer.tolerance = 0.12
        RunLoop.main.add(timer, forMode: .common)
        pulse = timer
    }

    @objc private func tick() {
        // Locking without display sleep may leave the login session
        // active. Reuse the existing timer, including on unlock.
        let locked = WindowStack.screenLocked
        if locked != sleepReasons.contains("lock") {
            if locked { sleepReasons.insert("lock") } else { sleepReasons.remove("lock") }
            updateSuspension()
        }
        guard sleepReasons.isEmpty else { return }
        model.tick()
        monitor.poll()
        director.pollPlatforms?()
        refreshStatus()
    }

    @objc private func powerChanged(_ note: Notification) {
        switch note.name {
        case NSWorkspace.willSleepNotification: sleepReasons.insert("system")
        case NSWorkspace.screensDidSleepNotification: sleepReasons.insert("screen")
        case NSWorkspace.sessionDidResignActiveNotification: sleepReasons.insert("session")
        case NSWorkspace.didWakeNotification: sleepReasons.remove("system")
        case NSWorkspace.screensDidWakeNotification: sleepReasons.remove("screen")
        case NSWorkspace.sessionDidBecomeActiveNotification: sleepReasons.remove("session")
        default: break
        }
        if WindowStack.screenLocked { sleepReasons.insert("lock") } else { sleepReasons.remove("lock") }
        updateSuspension()
    }

    private func updateSuspension() {
        let asleep = !sleepReasons.isEmpty
        if asleep { model.save() } else { model.tick(force: true) }
        monitor.suspend(asleep)
        director.suspend(asleep)
    }

    @objc private func displaysChanged() { monitor.reset(); director.update() }

    // MARK: Windows

    private func createHome() {
        let content = Root().environment(model).environment(\.locale, korean)
            .frame(minWidth: 800, minHeight: 536)
        let host = NSHostingView(rootView: content)
        host.sizingOptions = [.minSize]
        host.sceneBridgingOptions = [.toolbars, .title]
        home = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 920, height: 640),
            styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        home.title = "LIL LOOP"
        home.identifier = NSUserInterfaceItemIdentifier("browser")
        home.toolbarStyle = .unified
        home.isReleasedWhenClosed = false
        home.contentView = host
        home.contentMinSize = NSSize(width: 800, height: 560)
        home.setContentSize(NSSize(width: 920, height: 640))
        home.center()
        home.delegate = self
        if !diagnostic { home.setFrameAutosaveName("LilLoopBrowser") }
    }

    func showHome(page: Page? = nil) {
        guard let home else { return }
        if let page, model.sheet == nil, model.setup == nil { model.page = page }
        present(home)
    }

    func showSettings(_ pane: SettingsPane = .general) {
        guard model.setup == nil else { return showHome() }
        if preferences == nil {
            let controller = NSTabViewController()
            controller.tabStyle = .toolbar
            for pane in SettingsPane.allCases {
                let host = NSHostingController(
                    rootView: SettingsPaneView(pane: pane).environment(model).environment(\.locale, korean)
                        .environment(\.loopLook, model.look))
                host.title = pane.title
                host.sizingOptions = [.preferredContentSize]
                let tab = NSTabViewItem(viewController: host)
                tab.label = pane.title
                tab.image = NSImage(systemSymbolName: pane.symbol, accessibilityDescription: pane.title)
                controller.addTabViewItem(tab)
            }
            let window = NSWindow(contentViewController: controller)
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.toolbarStyle = .preference
            window.identifier = NSUserInterfaceItemIdentifier("settings")
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            preferences = window
            tabs = controller
        }
        tabs?.selectedTabViewItemIndex = pane.rawValue
        if let preferences { present(preferences) }
    }

    /// A window needs the Dock icon and the application menus.
    private func present(_ window: NSWindow) {
        if renderingOnly {
            window.alphaValue = 0
            window.ignoresMouseEvents = true
            window.orderBack(nil)
            return
        }
        if popover.isShown { before = nil; popover.performClose(nil) }
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        let closing = notification.object as? NSWindow
        Task { @MainActor [weak self] in self?.settle(without: closing) }
    }

    /// With no window left, leave the Dock. The menu bar item and the
    /// companion keep running until the player chooses Quit.
    private func settle(without closing: NSWindow?) {
        guard !renderingOnly else { return }
        let open = [home, preferences].compactMap { $0 }.contains {
            $0 !== closing && ($0.isVisible || $0.isMiniaturized)
        }
        if !open && NSApp.activationPolicy() != .accessory { NSApp.setActivationPolicy(.accessory) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showHome()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationDidResignActive(_ notification: Notification) { director?.endPreview() }
    func applicationWillTerminate(_ notification: Notification) {
        director?.stopStudy()
        director?.stopPlatforms?()
        pulse?.invalidate()
        monitor?.reset()
        model?.save()
    }

    private func announce(_ title: String, _ body: String) {
        guard !diagnostic, model.prefs.alerts == true, !(NSApp.isActive && home.isKeyWindow) else { return }
        Background.post(title: title, body: body)
    }

    // MARK: Menu bar

    private func buildStatusItem() {
        let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let image = NSImage(systemSymbolName: "infinity", accessibilityDescription: "LIL LOOP")
        image?.isTemplate = true
        status.button?.image = image
        status.button?.imagePosition = .imageLeading
        status.button?.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        status.button?.toolTip = "LIL LOOP"
        status.button?.target = self
        status.button?.action = #selector(togglePanel)
        item = status
        let content = StatusPanel(
            open: { [weak self] page in self?.showHome(page: page) },
            settings: { [weak self] in self?.showSettings() },
            quit: { NSApp.terminate(nil) }
        )
        .environment(model).environment(\.locale, korean)
        let host = NSHostingController(rootView: content)
        host.sizingOptions = [.preferredContentSize]
        popover.contentViewController = host
        popover.behavior = .transient
        popover.delegate = self
    }

    func closeForBoxPicker() {
        if popover.isShown { popover.performClose(nil) }
    }

    @objc func togglePanel() {
        guard let button = item?.button else { return }
        if popover.isShown { return popover.performClose(nil) }
        model.tick(force: true)
        let front = NSWorkspace.shared.frontmostApplication
        before = front?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : front
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        // Typing a new goal needs key status, also when another app is in front.
        NSApp.activate(ignoringOtherApps: true)
        popover.contentViewController?.view.window?.makeKey()
    }

    /// Hand the keyboard back when the panel was opened over another app
    /// and closed without opening one of our own windows.
    func popoverDidClose(_ notification: Notification) {
        let previous = before
        before = nil
        guard let previous, NSApp.isActive, NSApp.keyWindow == nil else { return }
        previous.activate()
    }

    /// A running focus timer is readable without opening anything.
    private func refreshStatus() {
        talkCommand?.title = model.stage == .baby ? "부르기" : "말 걸기…"
        boxesCommand?.title = model.boxAction
        detailsCommand?.title = model.boxDetails
        detailsCommand?.isHidden = !model.hasBoxes || model.privacy.paused || !model.prefs.showCompanion
        detectionLabel?.title = model.detectionStatus ?? ""
        detectionLabel?.isHidden = model.detectionStatus == nil
        studyCommand?.title = model.windowStudyStatus == nil ? "창에서 자리 찾기…" : "창 분석 중지"
        guard let button = item?.button else { return }
        button.toolTip = model.windowStudyStatus ?? model.detectionStatus ?? model.lastWindowStudy ?? "LIL LOOP"
        if model.windowStudyStatus != nil {
            if button.title != " ···" { button.title = " ···" }
            return
        }
        let permission = model.needsRecording && model.hasBoxes && !model.privacy.paused && model.space.usesPlatforms
            && model.prefs.showCompanion ? " 권한" : ""
        let text = model.setup == nil
            ? (model.game.timer.map { " " + Format.countdown($0.remaining(Date())) } ?? "") + permission : ""
        if button.title != text { button.title = text }
    }

    // MARK: Menus

    private func buildMenus() {
        let main = NSMenu()
        let appMenu = NSMenu(title: "LIL LOOP")
        appMenu.addItem(
            withTitle: "LIL LOOP에 관하여", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
            keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(command("설정…", key: ",") { [weak self] in self?.showSettings() })
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "LIL LOOP 가리기", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let others = appMenu.addItem(
            withTitle: "기타 가리기", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        others.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(
            withTitle: "모두 보기", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "LIL LOOP 종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let file = NSMenu(title: "파일")
        file.addItem(
            command("새 목표…", key: "n") { [weak self] in
                guard let self, self.model.setup == nil, self.model.sheet == nil else { return }
                self.model.addGoal()
            })
        file.addItem(
            command("활동 직접 기록…", key: "N") { [weak self] in
                guard let self, self.model.setup == nil, self.model.sheet == nil else { return }
                self.showHome(page: .activity)
                self.model.sheet = .entry(Activity(day: self.model.today, label: "", seconds: 900, category: .focus))
            })
        file.addItem(.separator())
        file.addItem(withTitle: "닫기", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")

        let edit = NSMenu(title: "편집")
        edit.addItem(withTitle: "실행 취소", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "실행 복귀", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "오려두기", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "복사하기", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "붙여넣기", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "모두 선택", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        let view = NSMenu(title: "보기")
        for (i, page) in Page.allCases.enumerated() {
            view.addItem(command(page.rawValue, key: String(i + 1)) { [weak self] in self?.showHome(page: page) })
        }
        view.addItem(.separator())
        let sidebar = view.addItem(
            withTitle: "사이드바 보기/가리기", action: #selector(NSSplitViewController.toggleSidebar(_:)), keyEquivalent: "s")
        sidebar.keyEquivalentModifierMask = [.command, .control]

        let friend = NSMenu(title: "캐릭터")
        friend.addItem(command("쓰다듬기") { [weak self] in self?.interact(.cuddle) })
        friend.addItem(command("놀기") { [weak self] in self?.interact(.play) })
        friend.addItem(command("장난치기") { [weak self] in self?.interact(.tease) })
        let talk = command(model.stage == .baby ? "부르기" : "말 걸기…", key: "t") { [weak self] in
            guard let self, self.model.setup == nil, self.model.sheet == nil else { return }
            if self.model.stage == .baby { self.interact(.hello); return }
            self.showHome()
            self.model.sheet = .talk
        }
        talkCommand = talk
        friend.addItem(talk)
        if model.onBoxes != nil {
            let boxes = command(model.boxAction) { [weak self] in self?.model.onBoxes?() }
            boxesCommand = boxes
            friend.addItem(boxes)
            let details = command(model.boxDetails) { [weak self] in self?.model.onBoxDetails?() }
            detailsCommand = details
            details.isHidden = !model.hasBoxes
            friend.addItem(details)
            let status = NSMenuItem(title: model.detectionStatus ?? "", action: nil, keyEquivalent: "")
            status.isEnabled = false
            status.isHidden = model.detectionStatus == nil
            detectionLabel = status
            friend.addItem(status)
        }
        if model.onStudy != nil {
            let study = command("창에서 자리 찾기…") { [weak self] in self?.model.onStudy?() }
            studyCommand = study
            friend.addItem(study)
        }
        friend.addItem(.separator())
        friend.addItem(
            command("바닥/벽면 시점 전환", key: "5") { [weak self] in
                guard let self, self.model.setup == nil else { return }
                self.model.space(\.view, self.model.space.view == .wall ? .floor : .wall)
            })
        friend.addItem(
            command("현재 자리에 고정/해제") { [weak self] in
                guard let self, self.model.setup == nil else { return }
                self.model.onPin?()
            })
        friend.addItem(
            command("데스크톱에 표시/가리기") { [weak self] in
                guard let self, self.model.setup == nil else { return }
                self.model.set(\Preferences.showCompanion, !self.model.prefs.showCompanion)
            })
        friend.addItem(
            command("화면으로 부르기") { [weak self] in
                guard let self, self.model.setup == nil else { return }
                self.director.recall()
            })

        let window = NSMenu(title: "윈도우")
        window.addItem(withTitle: "최소화", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: "확대/축소", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        window.addItem(.separator())
        window.addItem(command("LIL LOOP", key: "0") { [weak self] in self?.showHome() })

        for menu in [appMenu, file, edit, view, friend, window] {
            let root = NSMenuItem()
            root.submenu = menu
            main.addItem(root)
        }
        NSApp.mainMenu = main
        NSApp.windowsMenu = window
    }

    private func interact(_ action: Conversation) {
        guard model.setup == nil else { return }
        model.react(action)
    }

    private func command(_ title: String, key: String = "", action: @escaping () -> Void) -> NSMenuItem {
        let item = Command(title: title, action: #selector(Command.invoke), keyEquivalent: key)
        item.target = item
        item.handler = action
        return item
    }
}

@MainActor
final class Command: NSMenuItem {
    var handler: (() -> Void)?
    @objc func invoke() { handler?() }
}
