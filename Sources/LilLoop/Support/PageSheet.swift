#if DEBUG
import AppKit
import SwiftUI
import LoopCore
import LoopArt

/// `LilLoop --page-sheet [--out <folder>]`: pictures of the window's pages,
/// drawn straight into files.
///
/// Nothing here shows on the desktop. There is no character panel, no menu
/// bar item, no Dock icon and no save, and the window the pages are laid out
/// in is never ordered in, so it can run while someone is using the Mac.
/// `--inspect-ui` is the one that goes through the real coordinator. This
/// one only shows how 홈 and 설정 look, with a cat in use and a baby growing
/// up in the collection.
@MainActor enum PageSheet {
    static func handles(_ arguments: [String]) -> Bool {
        guard arguments.dropFirst().first == "--page-sheet" else { return false }
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        Task { @MainActor in exit(await run(arguments)) }
        app.run()
        return true
    }

    private static func run(_ arguments: [String]) async -> Int32 {
        let named = arguments.firstIndex(of: "--out").flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
        let folder = URL(fileURLWithPath: named ?? ".build/Review/Pages")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let now = Date()
        let model = Model(game: Game(now: now), now: now, setup: .firstMeeting)
        let content = Root().environment(model).environment(\.locale, Locale(identifier: "ko_KR"))
            .frame(minWidth: 800, minHeight: 536)
        let host = NSHostingView(rootView: content)
        host.sizingOptions = [.minSize]
        host.sceneBridgingOptions = [.toolbars, .title]
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 920, height: 640),
            styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
            backing: .buffered, defer: true)
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        window.contentView = host
        let normal = NSSize(width: 920, height: 640), small = NSSize(width: 800, height: 560)
        window.setContentSize(normal)

        var failed = false
        func save(_ name: String, wait: Double = 0.7) async {
            model.message = nil
            try? await Task.sleep(for: .seconds(wait))
            guard let view = window.contentView,
                let data = window.renderContents(view).representation(using: .png, properties: [:]),
                (try? data.write(to: folder.appendingPathComponent(name + ".png"))) != nil
            else {
                failed = true
                return print("Could not draw", name)
            }
            print("Drew", name, view.bounds.size)
        }

        /// The menu bar panel's content, in a window of its own.
        func panel(_ name: String) async {
            let content = StatusPanel(open: { _ in }, settings: {}, quit: {})
                .environment(model).environment(\.locale, Locale(identifier: "ko_KR"))
            let controller = NSHostingController(rootView: content)
            controller.sizingOptions = [.preferredContentSize]
            let sample = NSWindow(contentViewController: controller)
            sample.styleMask = [.borderless]
            try? await Task.sleep(for: .seconds(0.6))
            sample.setContentSize(controller.view.fittingSize)
            guard let view = sample.contentView,
                let data = sample.renderContents(view).representation(using: .png, properties: [:]),
                (try? data.write(to: folder.appendingPathComponent(name + ".png"))) != nil
            else {
                failed = true
                return print("Could not draw", name)
            }
            print("Drew", name, view.bounds.size)
        }

        await save("welcome", wait: 1.2)
        model.begin(name: "솔", with: .tabby, look: .first, at: now)
        await save("home-first", wait: 1.4)
        model.showTip = false
        // The rows that need a live desktop are shown with nothing behind them.
        model.onBoxes = {}

        // A cat in use, with nothing else: no word of the baby anywhere.
        await save("home-cat", wait: 1.0)
        await panel("panel-cat")
        model.page = .store
        await save("store", wait: 2.0)
        model.page = .home
        model.page = .settings
        await save("settings-general-cat")

        // The baby is taken, set growing, and left for the cat again.
        model.acquire(.original)
        model.use(.original)
        model.setGrowing(true, at: now)
        model.page = .home
        await save("home-baby-growing", wait: 1.0)
        model.use(.tabby)
        guard model.actor == .tabby, model.grows, model.game.offersGrowth else {
            print("The baby should still be growing behind the cat")
            return 1
        }
        await save("home-cat-baby-growing", wait: 1.0)
        for pane in SettingsPane.shown {
            model.settingsPane = pane
            model.page = .settings
            await save("settings-\(pane.title)")
        }
        window.setContentSize(small)
        for pane in SettingsPane.shown {
            model.settingsPane = pane
            await save("settings-\(pane.title)-small")
        }
        window.setContentSize(NSSize(width: 1280, height: 760))
        model.settingsPane = .desktop
        await save("settings-wide")
        window.setContentSize(normal)
        // 창 안의 글자와 버튼도 밟기, read through Accessibility and then by capture.
        model.set(\Monitoring.automaticPlatforms, true)
        model.settingsPane = .privacy
        await save("settings-privacy-access")
        model.set(\Monitoring.platformReader, .screen)
        await save("settings-privacy-screen")
        model.set(\Monitoring.platformReader, nil)
        model.set(\Monitoring.automaticPlatforms, nil)
        model.acquire(.football)
        model.use(.football)
        model.page = .home
        await save("home-football", wait: 1.2)
        window.setContentSize(small)
        await save("home-football-small")
        model.page = .store
        await save("store-small", wait: 2.0)
        window.setContentSize(normal)
        model.use(.original)
        model.editIdentity()
        await save("look-editor", wait: 1.2)
        model.cancelEditing()
        model.use(.tabby)
        window.appearance = NSAppearance(named: .darkAqua)
        await save("settings-dark")
        model.page = .home
        await save("home-dark")
        return failed ? 1 : 0
    }
}
#endif
