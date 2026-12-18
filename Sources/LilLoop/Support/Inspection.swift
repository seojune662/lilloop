#if DEBUG
import AppKit
import SwiftUI
import LoopCore
import LoopArt

extension Coordinator {
    /// UI review uses an isolated, in-memory game. Only this application's
    /// own views are rendered. The monitor is never started during this run.
    func inspectUI() {
        Task { @MainActor in
            await runInspection()
            NSApp.terminate(nil)
        }
    }

    private func runInspection() async {
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(
            ".build/Review")
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        func save(_ window: NSWindow, _ name: String, wait: Double = 0.35) async {
            try? await Task.sleep(for: .seconds(wait))
            guard let view = window.contentView else { return }
            view.layoutSubtreeIfNeeded()
            let rect = view.bounds
            let rep = window.renderContents(view)
            let url = root.appendingPathComponent(name + ".png")
            try? rep.representation(using: .png, properties: [:])?.write(to: url)
            print("Rendered", name, rect.size)
        }
        guard let window = home,
            let model, let director
        else { preconditionFailure("Missing game window") }
        func sheet(_ value: Sheet, _ name: String) async {
            model.sheet = value
            try? await Task.sleep(for: .milliseconds(380))
            guard let modal = window.attachedSheet else { preconditionFailure("Missing sheet \(name)") }
            await save(modal, name, wait: 0.08)
            model.sheet = nil
            try? await Task.sleep(for: .milliseconds(350))
        }

        let panel = director.panel
        let args = ProcessInfo.processInfo.arguments
        if let at = args.firstIndex(of: "--motion") {
            try! MotionSheet.render(to: root.appendingPathComponent("MotionSheets"), names: Array(args[(at + 1)...]))
            return
        }
        if args.contains("--free-play") {
            let file=root.appendingPathComponent("FreePlay-\(UUID().uuidString).mp4")
            try! FreePlayFilm.record(to:file,probe:args.contains("--probe"))
            return
        }
        let initial = model.game
        precondition(model.setup == .firstMeeting && !panel.isVisible && !model.privacy.recordTime)
        model.tick(at: model.now.addingTimeInterval(20 * 86400), force: true)
        precondition(model.game == initial)
        if args.contains("--setup")
            || !(args.contains("--clip") || args.contains("--story") || args.contains("--quick")
                || args.contains("--interaction") || args.contains("--play") || args.contains("--life") || args.contains("--parkour"))
        {
            await save(window, "first-meeting")
            let normal = window.frame.size
            print("Current window size", normal, "minimum", window.contentMinSize)
            window.setContentSize(window.contentMinSize)
            await save(window, "first-small", wait: 0.17)
            window.setContentSize(normal)
            for item in [1, 2, 3, 4] {
                let step = min(2, item)
                var game = initial
                game.companion.name = "Sol"
                game.preferences.desktop.view = item == 4 ? .wall : .floor
                if item == 2 { game.preferences.desktop.floorEdgeOnly = false }
                let look: Look = .fifth
                game.companion.identity = CharacterIdentity(
                    look: look, roots: ["라틴아메리카계", "유럽계", "브라질계"], features: .preset(look))
                let content = FirstMeeting(
                    mode: .firstMeeting, game: game, now: model.now, step: step, preview: step == 2 ? .adult : .baby,
                    family: item == 3 ? .birth : nil
                )
                .environment(model).environment(\.locale, Locale(identifier: "ko_KR")).preferredColorScheme(.light)
                let surface = NSHostingView(rootView: content)
                surface.safeAreaRegions = []
                surface.sizingOptions = []
                let sample = NSWindow(
                    contentRect: NSRect(origin: window.frame.origin, size: normal),
                    styleMask: [.borderless], backing: .buffered, defer: false)
                sample.contentView = surface
                sample.showForInspection()
                let name = ["appearance", "paces", "family-preview", "wall"][item - 1]
                await save(sample, name)
                sample.setContentSize(window.contentMinSize)
                await save(sample, name + "-small", wait: 0.16)
                sample.orderOut(nil)
            }
            precondition(model.game == initial && !panel.isVisible)
            for snapshots in [false, true] {
                let photoSheet = NSWindow(
                    contentViewController: NSHostingController(
                        rootView: PhotoSetup(
                            look: .first, stage: .baby, album: PersonalAlbum(), showingFamily: snapshots
                        ) { _, _ in }
                        .environment(\.locale, Locale(identifier: "ko_KR"))))
                photoSheet.center()
                photoSheet.showForInspection()
                await save(photoSheet, snapshots ? "photo-family" : "photos")
                photoSheet.orderOut(nil)
            }
        }
        let chosen =
            args.first(where: { $0.hasPrefix("--look=") }).flatMap { Int($0.dropFirst(7)) }.flatMap {
                Look(rawValue: $0)
            } ?? .first
        model.finishSetup(
            identity: CharacterIdentity(look: chosen, roots: ["예시"], features: .preset(chosen)), name: "Sol",
            pace: .seasons, at: model.now, desktop: DesktopOptions(view: args.contains("--floor") ? .floor : .wall))
        precondition(model.look == chosen && panel.look == chosen && model.setup == nil)
        if args.contains("--setup") {
            let entered = model.game
            model.editIdentity()
            precondition(!panel.isVisible && model.privacy.recordTime == false)
            await save(window, "profile-editor")
            model.cancelEditing()
            precondition(model.game == entered && panel.isVisible && model.setup == nil)
        }
        precondition(panel.isVisible && !panel.isKeyWindow && !panel.canBecomeMain && !panel.canBecomeKey)
        precondition(!panel.hitCharacter(.zero) && !panel.isOpaque && panel.level == .floating)
        precondition(panel.styleMask.contains(.nonactivatingPanel))
        precondition(panel.collectionBehavior.contains([.canJoinAllSpaces, .fullScreenAuxiliary]))
        precondition(!model.privacy.recordTime && !model.privacy.readGeometry)
        if args.contains("--parkour") {
            model.page = .playground
            model.space(\.character, .football)
            await save(panel, "football")
            model.space(\.character, .tabby)
            await save(panel, "tabby")
            checkParkour(director, model: model)
            if args.contains("--film") {
                try! ParkourFilm.portraits(to: root.appendingPathComponent("PlaygroundCast.png"))
                let file = root.appendingPathComponent("Parkour-\(UUID().uuidString).mp4")
                try! ParkourFilm.record(to: file)
                print("Rendered", file.path)
            }
            return
        }
        await save(window, "home")
        await save(panel, "friend")
        if args.contains("--interaction") {
            await inspectInteraction(window, root: root, model: model, director: director)
            return
        }
        if args.contains("--play") {
            await playFilm(window: window, model: model, director: director, root: root)
            return
        }
        if args.contains("--life") {
            await lifeFilm(model: model, director: director, root: root)
            return
        }
        if args.contains("--setup") {
            let origin = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("Artwork/Media/Baby.png")
            let testPortrait = try! PersonalPortrait.read(origin)
            var photos = PersonalAlbum()
            photos.set(testPortrait, at: .baby)
            let scene = try! PersonalPortrait.read(
                origin.deletingLastPathComponent().appendingPathComponent("ReadingNook.png"), removeBackground: false)
            photos.setSnapshot(scene, for: .birth)
            try! checkProfileStorage(photos)
            let copy = model.game
            model.editIdentity()
            model.finishSetup(
                identity: model.person.identity!, name: model.name, pace: .seasons, at: model.now, pictures: photos)
            precondition(panel.photo == nil && model.photos.pictures[.baby]?.id == testPortrait.id)
            await save(window, "photo-home")
            await sheet(.family(.birth), "photo-family-applied")
            photos.selection.desktop = true
            model.editIdentity()
            model.finishSetup(
                identity: model.person.identity!, name: model.name, pace: .seasons, at: model.now, pictures: photos)
            precondition(panel.photo === testPortrait.image)
            await save(panel, "photo-friend")
            precondition(director.previewFrame(elapsed: 1.62)?.frame.visibility == 0)
            model.editIdentity()
            model.finishSetup(
                identity: model.person.identity!, name: model.name, pace: .seasons, at: model.now,
                pictures: PersonalAlbum())
            precondition(panel.photo == nil && copy == model.game)
            return
        }
        guard let touch = director.previewFrame(elapsed: 4.4), let gear = model.previewAnchor?() else {
            fatalError("Settings-button geometry unavailable")
        }
        precondition(touch.frame.target != nil && gear.insetBy(dx: -1, dy: -1).contains(touch.frame.target!))
        let initialGame = model.game
        for stage in Stage.allCases {
            guard let steps = director.previewFrame(elapsed: 1.26, as: stage),
                let point = director.previewFrame(elapsed: 4.5, as: stage)
            else {
                fatalError("Missing stage animation \(stage)")
            }
            precondition(steps.field.visible.contains(steps.frame.foot))
            precondition(point.frame.picture == (stage == .baby ? .feeling(3) : .point(stage.rawValue)))
            precondition(model.game == initialGame && model.sheet == nil)
        }
        print("Preview target", gear, "panel anchor", touch.frame.foot)
        if ProcessInfo.processInfo.arguments.contains("--clip") {
            model.page = .goals
            await save(window, "preview-host")
            await exportMotion(window: window, director: director, root: root)
            return
        }
        if ProcessInfo.processInfo.arguments.contains("--story") {
            model.page = .album
            model.update { $0.saveGoal(Goal(title: "책 한 장 읽기", habit: .study, created: model.today)) }
            await exportMotion(window: window, director: director, root: root, story: true)
            return
        }
        if ProcessInfo.processInfo.arguments.contains("--quick") { return }
        model.set(\Preferences.showCompanion, false)
        precondition(!panel.isVisible)
        model.set(\Preferences.showCompanion, true)
        model.react(.play)
        await save(panel, "play")
        await save(window, "happy")
        let initialSize = window.frame.size
        print("Size", initialSize, "minimum", window.contentMinSize)
        if window.contentMinSize.width < 798 {
            fatalError("Minimum: \(window.contentMinSize) window min \(window.minSize)")
        }
        window.setContentSize(window.contentMinSize)
        await save(window, "compact")
        window.setContentSize(initialSize)
        model.update {
            $0.saveGoal(Goal(title: "작업 시작 전 책 한 장 읽기", habit: .study, minutes: 10, created: model.today))
            $0.saveGoal(Goal(title: "점심 먹고 산책하기", habit: .exercise, minutes: 20, created: model.today))
            $0.saveGoal(Goal(title: "앱 한 화면 완성하기", habit: .work, repeats: false, minutes: 25, created: model.today))
        }
        let goal = model.goals[0]
        model.toggle(goal)
        model.message = nil
        precondition(model.goals[0].isDone(model.today))
        await save(window, "with-goals")
        model.start(model.goals[2])
        model.message = nil
        await save(window, "timer")
        model.page = .goals
        await save(window, "goals")
        model.page = .album
        await save(window, "album")
        model.page = .activity
        await save(window, "activity")
        let entertainment = Activity(day: model.today, label: "동영상 보기", seconds: 7200, category: .leisure)
        model.update {
            $0.record(entertainment)
            $0.record(Activity(day: model.today, label: "도서관 공부", seconds: 3440, category: .focus))
            $0.record(Activity(day: model.today, label: "음악 듣기", seconds: 800, category: .rest))
        }
        await save(window, "history")
        await sheet(.entry(entertainment), "edit")
        showSettings(.privacy)
        await save(preferences!, "permissions")
        preferences?.orderOut(nil)
        var browser = AppRule(id: "com.apple.Safari", name: "Safari")
        browser.sites = [
            SiteRule("youtube.com", category: .leisure)!,
            SiteRule("music.youtube.com", category: nil)!,
            SiteRule("example.org", category: .focus)!,
        ]
        let testRule = NSWindow(
            contentViewController: NSHostingController(rootView: RuleEditor(draft: browser, save: { _ in })))
        testRule.center()
        testRule.showForInspection()
        await save(testRule, "browser-rule")
        testRule.orderOut(nil)
        precondition(!model.privacy.recordTime && model.privacy.rules.isEmpty)
        showSettings(.general)
        await save(preferences!, "settings")
        showSettings(.desktop)
        await save(preferences!, "desktop-settings")
        preferences?.orderOut(nil)
        model.page = .home
        await sheet(.goal(goal), "edit-goal")
        await sheet(.growth, "traits")
        await sheet(.talk, "talk")
        await sheet(.rename, "rename")
        await sheet(.family(.birth), "family")
        model.changePace(.quick)
        model.tick(at: model.now.addingTimeInterval(70 * 3600), force: true)
        model.message = nil
        precondition(model.stage == .senior)
        await save(window, "elder")
        model.page = .album
        await save(window, "grandchild")
        window.setContentSize(window.contentMinSize)
        await save(window, "album-small")
        model.page = .activity
        await save(window, "activity-small")
        model.page = .goals
        await save(window, "goals-small")
        model.page = .home
        await save(window, "home-small")
        precondition(model.family.count == 2)
        model.speak("손주 불러 줘")
        precondition(model.reaction?.visitor?.id == .grandchild)
        await save(window, "visiting", wait: 1.8)
        await save(panel, "visiting-panel")
        model.invite(model.family[0])
        await save(window, "daughter", wait: 1.8)
        await save(panel, "daughter-panel")
    }

    /// Exercise the production model with a new temporary directory, never
    /// the player's existing file or the global application support folder.
    private func checkProfileStorage(_ photos: PersonalAlbum) throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("LilLoop-check-\(UUID())")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = LocalStore(directory: dir)
        let before = Date(timeIntervalSince1970: 1_700_000_000)
        let instant = before.addingTimeInterval(86_400)
        let fresh = Model(game: Game(now: before), now: before, store: store, setup: .firstMeeting)
        fresh.tick(at: instant, force: true)
        fresh.save()
        precondition(!FileManager.default.fileExists(atPath: store.file.path))
        let profile = CharacterIdentity(look: .seventh, roots: ["뉴질랜드계", "한국계"], features: .preset(.seventh))
        fresh.finishSetup(
            identity: CharacterIdentity(look: .first, features: .preset(.first)), name: "Sol", pace: .seasons,
            at: instant)
        precondition(!FileManager.default.fileExists(atPath: store.file.path) && fresh.setup == .firstMeeting)
        fresh.finishSetup(identity: profile, name: "  ", pace: .seasons, at: instant, pictures: photos)
        precondition(!FileManager.default.fileExists(atPath: store.file.path))
        fresh.finishSetup(identity: profile, name: "다래", pace: .chapter, at: instant, pictures: photos)
        let saved = try store.load(now: instant)
        precondition(saved == fresh.game && fresh.setup == nil)
        precondition(saved.companion.identity == profile && saved.companion.metAt == instant)
        let reopened = Model(game: saved, now: instant, store: store)
        precondition(reopened.photos.pictures[.baby]?.id == photos.pictures[.baby]?.id)
        precondition(reopened.photos.snapshots[.birth]?.id == photos.snapshots[.birth]?.id)
        reopened.editIdentity()
        reopened.cancelEditing()
        let afterCancel = try store.load(now: instant)
        precondition(saved == afterCancel && reopened.setup == nil)
        reopened.editIdentity()
        reopened.finishSetup(identity: profile, name: "다래", pace: .seasons, at: instant, pictures: PersonalAlbum())
        let empty = try store.load(now: instant)
        precondition(empty.portraits == nil)
        for id in photos.selection.fileIDs { precondition((try? store.portraitData(id)) == nil) }
        var previous = Game(now: before)
        previous.companion.changePace(.standard, at: before)
        previous.saveGoal(Goal(title: "마음 챙기기", habit: .rest, created: Day(before)))
        previous.companion.advance(to: instant)
        try store.save(previous)
        let migrated = Model(game: try store.load(now: instant), now: instant, store: store, setup: .previousVersion)
        let migratedID = CharacterIdentity(look: migrated.look, roots: ["직접 입력"], features: .preset(migrated.look))
        migrated.finishSetup(
            identity: migratedID, name: migrated.name, pace: migrated.person.clock.pace,
            at: instant)
        previous.companion.identity = migratedID
        let verified = try store.load(now: instant)
        precondition(verified == previous && migrated.setup == nil)
        print("Verified setup, profile storage, photo restoration, cancellation and upgrade")
    }

    /// Export the built-in preview without recording any other app. The game
    /// window itself and the non-activating CALayers share desktop coordinates.
    private func exportMotion(window: NSWindow, director: Director, root: URL, story: Bool = false) async {
        guard let view = window.contentView, let model else { fatalError() }
        func background() -> CGImage {
            view.layoutSubtreeIfNeeded()
            return window.renderContents(view).cgImage!
        }
        let first = background()
        let panel = CompanionPanel()
        panel.look = model.look
        let output = root.appendingPathComponent("MotionSheets")
        try! FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let scale = CGFloat(first.width) / view.bounds.width
        // The floating panel extends beyond the app window. Draw a neutral
        // backdrop around our own content so no real desktop is captured.
        let inset = CGPoint(x: 54, y: 42)
        let width = first.width + Int(108 * scale), height = first.height + Int(140 * scale)
        let canvas = CGRect(x: 0, y: 0, width: CGFloat(width) / scale, height: CGFloat(height) / scale)
        func framed(_ image: CGImage) -> CGImage {
            let space = CGColorSpace(name: CGColorSpace.sRGB)!
            let desk = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            desk.scaleBy(x: scale, y: scale)
            let colors =
                [
                    CGColor(red: 0.83, green: 0.81, blue: 0.72, alpha: 1),
                    CGColor(red: 0.73, green: 0.77, blue: 0.70, alpha: 1),
                    CGColor(red: 0.57, green: 0.67, blue: 0.62, alpha: 1),
                ] as CFArray
            let gradient = CGGradient(colorsSpace: space, colors: colors, locations: nil)!
            desk.drawLinearGradient(
                gradient, start: CGPoint(x: 0, y: canvas.maxY),
                end: CGPoint(x: canvas.maxX, y: 0), options: [])
            let placement = CGRect(origin: inset, size: view.bounds.size)
            let windowPath = CGPath(roundedRect: placement, cornerWidth: 16, cornerHeight: 16, transform: nil)
            desk.saveGState()
            desk.setShadow(
                offset: CGSize(width: 0, height: -8), blur: 25,
                color: CGColor(red: 0.12, green: 0.08, blue: 0.03, alpha: 0.26))
            desk.setFillColor(CGColor(gray: 1, alpha: 1))
            desk.addPath(windowPath)
            desk.fillPath()
            desk.restoreGState()
            desk.addPath(windowPath)
            desk.clip()
            desk.draw(image, in: placement)
            return desk.makeImage()!
        }
        let c = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.scaleBy(x: scale, y: scale)
        let pipe = Process()
        pipe.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        pipe.arguments = [
            "ffmpeg", "-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgba",
            "-s", "\(width)x\(height)", "-framerate", "30", "-i", "pipe:0", "-c:v", "libx264",
            "-crf", "16", "-preset", "fast", "-pix_fmt", "yuv420p", "-movflags", "+faststart",
            output.appendingPathComponent(story ? "Growing-up.mp4" : "Window-play.mp4").path,
        ]
        let frames = Pipe()
        pipe.standardInput = frames
        try! pipe.run()
        let base = window.convertToScreen(view.convert(view.bounds, to: nil))
        func write() {
            let frame = Data(bytesNoCopy: c.data!, count: width * height * 4, deallocator: .none)
            try! frames.fileHandleForWriting.write(contentsOf: frame)
        }
        for stage in story ? Stage.allCases : [Stage.baby] {
            if story {
                let year = [0, 3, 8, 16, 31, 45, 70][stage.rawValue]
                let date = stage == .baby ? model.now : model.person.clock.date(at: year)
                model.tick(at: date, force: true)
                let goal = model.goals[0]
                model.update { $0.toggleGoal(goal.id, day: Day(date)) }
                model.message = nil
                try? await Task.sleep(for: .milliseconds(460))
                precondition(model.stage == stage)
            }
            let image = framed(story ? background() : first)
            let count = story ? 108 : 180
            for i in 0..<count {
                autoreleasepool {
                    let time = Double(i) * 6 / Double(count)
                    guard let sample = director.previewFrame(elapsed: time) else { fatalError() }
                    panel.present(sample.frame, in: sample.field, scale: scale)
                    c.draw(image, in: canvas)
                    c.saveGState()
                    c.translateBy(x: inset.x + panel.frame.minX - base.minX, y: inset.y + panel.frame.minY - base.minY)
                    panel.contentView!.layer!.render(in: c)
                    c.restoreGState()
                    write()
                }
            }
        }
        if story {
            model.page = .home
            model.invite(model.family.last!)
            try? await Task.sleep(for: .milliseconds(1900))
            c.draw(framed(background()), in: canvas)
            for _ in 0..<90 { write() }
        }
        try! frames.fileHandleForWriting.close()
        pipe.waitUntilExit()
        precondition(pipe.terminationStatus == 0 && window.attachedSheet == nil)
    }
}
#endif
