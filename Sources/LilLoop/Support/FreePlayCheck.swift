#if DEBUG
import AppKit
import LoopArt
import LoopCore
@preconcurrency import ScreenCaptureKit

@available(macOS 15.2, *)
@MainActor extension GravityCheck {
    /// Only the process's own non-activating fixture is visible to this
    /// experiment. Neither user data nor a screen-wide capture is involved.
    static func playground() async throws {
        guard let screen = NSScreen.screens.first else { throw Failed(description: "Missing display") }
        let area = screen.visibleFrame
        let rect = CGRect(x: area.minX + 78, y: area.minY + 9, width: 518, height: 551)
        let scene = NSPanel(
            contentRect: rect, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        scene.isReleasedWhenClosed = false; scene.hidesOnDeactivate = false; scene.animationBehavior = .none
        let contents = Boxes(frame: CGRect(origin: .zero, size: rect.size))
        scene.contentView = contents
        scene.orderFrontRegardless()
        defer { scene.orderOut(nil) }
        var game = Game(now: Date())
        game.companion.identity = CharacterIdentity(look: .first, features: .preset(.first))
        game.preferences.desktop = DesktopOptions(view: .wall)
        game.preferences.desktop.character = .tabby
        game.preferences.roaming = .wander
        game.preferences.size = 145
        let model = Model(game: game)
        let d = Director(model: model)
        model.onPreferencesChanged = { [weak d] in d?.update() }
        d.playSeed = 937
        // Focus inside this fixture. A real mouse move during the test
        // must not send the actor to an unrelated part of the display.
        var pointerReads = 0
        d.interest.pointer = {
            pointerReads += 1
            return CGPoint(x: rect.minX + 269, y: rect.minY + 383)
        }
        d.windows.enabled = true
        d.windows.onlyOwners = [getpid()]
        d.update()
        defer { d.suspend(true) }
        let session = BoxSession(d)
        let number = CGWindowID(scene.windowNumber)
        try await Task.sleep(for: .milliseconds(190))
        let shares = try await SCShareableContent.currentProcess
        guard
            let own = shares.windows.first(where: {
                $0.windowID == number && $0.owningApplication?.processID == getpid()
            }),
            let field = d.field
        else { throw Failed(description: "Own window not exposed") }
        session.attachOwnWindow(SCContentFilter(desktopIndependentWindow: own))
        d.foot = field.ground(at: rect.minX + 130)
        var stamps = [Double](), positions = [CGPoint]()
        let original = d.panel.life.drive
        d.panel.life.drive = { [weak d] stamp in
            let busy = original?(stamp) ?? false
            if let d, d.free != nil {
                stamps.append(CACurrentMediaTime()); positions.append(d.foot)
            }
            return busy
        }
        let saved = model.space.position
        model.onFreePlay?(.tabby)
        try check(d.free != nil && model.playsFreely, "new free play control starts the physics world")
        let started = CACurrentMediaTime()
        let startCount = d.panel.life.refreshes
        var interior: Perch?
        var count = 0, height: CGFloat = 0
        var gotMoving = false, lost = false
        var actions = Set<String>()
        while CACurrentMediaTime() - started < 12.5 {
            try await Task.sleep(for: .milliseconds(20))
            if stamps.isEmpty && CACurrentMediaTime() - started > 1 {
                print(
                    "display link", startCount, d.panel.life.refreshes, "paused", d.panel.life.paused,
                    "alpha", d.panel.alphaValue, "visible", d.panel.isVisible, "occlusion",
                    d.panel.occlusionState.rawValue,
                    "stage", area, "frame", d.panel.frame)
                break
            }
            guard let body = d.free?.body else { throw Failed(description: "Play session disappeared") }
            count = max(count, body.world.rails.count)
            height = max(height, body.foot.y - area.minY)
            actions.insert(body.intent.rawValue)
            if let seat = d.landing, seat.number == number, !seat.isWindow, interior == nil {
                interior = seat
                let foot = body.foot
                scene.setFrameOrigin(CGPoint(x: rect.minX + 28, y: rect.minY + 13))
                try await Task.sleep(for: .milliseconds(189))
                gotMoving = abs(d.foot.x - foot.x - 28) < 3 && abs(d.foot.y - foot.y - 13) < 3
                let n = d.free?.body.releases ?? 0
                scene.orderOut(nil)
                for _ in 0..<35 {
                    try await Task.sleep(for: .milliseconds(15))
                    if (d.free?.body.releases ?? 0) > n { lost = d.landing == nil; break }
                }
            }
            if interior != nil && CACurrentMediaTime() - started > 5.3 && d.free?.body.support != nil { break }
        }
        print(
            "free play", stamps.count, "frames", count, "supports", actions.sorted(), "highest", height, "px",
            "samples", session.reads)
        let gaps = zip(stamps, stamps.dropFirst()).map { ($1 - $0) * 1000 }.sorted()
        if gaps.count > 3 {
            print(
                String(
                    format: "fps %.2f, median %.2f ms, p95 %.2f ms, p99 %.2f ms, peak %.2f ms",
                    Double(gaps.count) * 1000 / gaps.reduce(0, +), gaps[gaps.count / 2],
                    gaps[gaps.count * 95 / 100], gaps[gaps.count * 99 / 100], gaps.last!))
        }
        try check(stamps.count > 90 && height > 115 && actions.count >= 3, "actual display-linked multi-axis travel")
        try check(count >= 5 && session.reads > 0, "authorized cards and text survive between grips")
        try check(interior != nil, "autonomous landing on a pixel-detected interior element")
        try check(gotMoving, "keeps local contact as the real window moves")
        try check(lost, "physical release on occlusion or disappearance")
        try check(
            saved == model.space.position && !model.privacy.recordTime && !model.privacy.readGeometry,
            "no detected coordinate persisted")
        let live = d.free, stamp = live?.body.time ?? 0
        try check(pointerReads > 0 && live?.body.lure != nil, "normal play visits the focus point")
        model.space(\.followsCursor, false)
        let prior = pointerReads
        try await Task.sleep(for: .milliseconds(292))
        try check(
            live === d.free && live?.body.lure == nil && pointerReads == prior && (live?.body.time ?? 0) > stamp,
            "independent exploration keeps momentum and stops polling for a target")
        model.space(\.followsCursor, true)
        try await Task.sleep(for: .milliseconds(145))
        try check(
            live === d.free && live?.body.lure != nil && pointerReads > prior,
            "resume interest without resetting the body")
        model.pausePlay()
        try check(
            d.free == nil && model.playStatus == nil && model.prefs.roaming == .still,
            "stop control tears down autonomous movement")
        model.onFreePlay?(.football)
        try await Task.sleep(for: .milliseconds(420))
        try check(
            d.free?.body.actor == .football && d.panel.actor == .football, "continuous viewport can change characters")
        d.press(d.panel.screenPoint())
        d.carry(CGPoint(x: area.midX, y: area.midY), force: true)
        try check(d.grip?.lifted == true && d.free == nil, "drag has priority over planning")
        d.release(CGPoint(x: area.midX, y: area.midY))
        try await Task.sleep(for: .milliseconds(900))
        model.set(\Preferences.reduceMotion, true)
        try check(d.free == nil && !model.playsFreely, "reduced motion suppresses replay")
        session.stop()
        d.suspend(true)
        try await checkStage(scene, area: area)
    }

    static func checkStage(_ scene: NSPanel, area: CGRect) async throws {
        let course = Course.track
        guard let run = course.run() else { throw Failed(description: "Missing training area") }
        let panel = PracticeStage(frame: CGRect(origin: .zero, size: Course.viewport.size))
        scene.setFrame(CGRect(x: area.midX - 380, y: area.midY - 146, width: 760, height: 292), display: false)
        scene.contentView = panel
        scene.orderFrontRegardless()
        defer { panel.stop() }
        var time = 0.0
        var config = PracticeView(
            course: course, run: run, actor: .tabby, stage: .adult, look: .first, live: true, close: false,
            playing: true, time: 0, reset: 0
        ) { _, _ in }
        panel.update(config)
        try await Task.sleep(for: .milliseconds(750))
        if scene.occlusionState.contains(.visible) {
            try check(panel.elapsed > 0.38, "native live preview advances on the display clock")
        } else {
            let paused = panel.elapsed
            try await Task.sleep(for: .milliseconds(90))
            try check(panel.elapsed == paused, "occluded live preview stays asleep")
            panel.exerciseHiddenPreview()
            try check(panel.elapsed > paused + 0.70, "live preview handles 90 Hz timestamps offscreen")
        }
        let p = CGPoint(x: course.low.midX, y: course.low.midY - Course.viewport.minY)
        func event(_ type: NSEvent.EventType, _ p: CGPoint, clicks: Int = 1) -> NSEvent {
            NSEvent.mouseEvent(
                with: type, location: p, modifierFlags: [], timestamp: CACurrentMediaTime(),
                windowNumber: scene.windowNumber,
                context: nil, eventNumber: 0, clickCount: clicks, pressure: 1)!
        }
        let spot = CGPoint(x: 417, y: 192), moved = CGPoint(x: 626, y: 221)
        panel.mouseDown(with: event(.leftMouseDown, spot))
        try check(
            panel.destination == CGPoint(x: 417, y: 192 + Course.viewport.minY), "click creates a temporary destination"
        )
        panel.mouseDragged(with: event(.leftMouseDragged, moved))
        panel.mouseUp(with: event(.leftMouseUp, moved))
        try check(
            panel.destination == CGPoint(x: 626, y: 221 + Course.viewport.minY),
            "dragging a call redirects the next choice")
        panel.showForInspection(at: 0)
        panel.mouseDown(with: event(.leftMouseDown, spot, clicks: 2))
        panel.mouseUp(with: event(.leftMouseUp, spot, clicks: 2))
        try check(
            panel.jumping && panel.destination == nil, "double click adds an impulse instead of following a point")
        panel.mouseDown(with: event(.leftMouseDown, p))
        let q = CGPoint(x: p.x + 88, y: p.y + 47)
        panel.mouseDragged(with: event(.leftMouseDragged, q)); panel.mouseUp(with: event(.leftMouseUp, q))
        try check(panel.low == course.low.offsetBy(dx: 88, dy: 47), "preview drag changes the collision geometry")
        config = PracticeView(
            course: course, run: run, actor: .tabby, stage: .adult, look: .first, live: true, close: true,
            playing: false, time: 0, reset: 1
        ) { _, _ in }
        panel.update(config)
        let camera = panel.cameraRect, scale = panel.bounds.width / camera.width
        let a = CGPoint(x: (course.low.midX - camera.minX) * scale, y: (course.low.midY - camera.minY) * scale)
        let b = CGPoint(x: a.x + 34, y: a.y + 17)
        try check(abs(scale - 1.7) < 0.001 && panel.bounds.contains(a), "zoom keeps the nearby prop on screen")
        panel.mouseDown(with: event(.leftMouseDown, a))
        panel.mouseDragged(with: event(.leftMouseDragged, b))
        try check(camera == panel.cameraRect, "camera freezes while dragging")
        panel.mouseUp(with: event(.leftMouseUp, b))
        try check(
            (panel.low?.origin.distance(to: course.low.offsetBy(dx: 20, dy: 10).origin) ?? 1) < 0.01,
            "zoom and collision geometry share one coordinate system")
        config = PracticeView(
            course: course, run: run, actor: .football, stage: .adult, look: .first, live: false, close: true,
            playing: true, time: 0, reset: 0
        ) { t, _ in time = t }
        panel.update(config)
        try await Task.sleep(for: .milliseconds(780))
        if scene.occlusionState.contains(.visible) {
            try check(time > 0.37, "scrubbable course also uses the display clock")
        } else {
            let paused = time
            panel.exerciseHiddenPreview()
            try check(time > paused + 0.60, "scrubbable course handles 90 Hz timestamps offscreen")
        }
    }
}
#endif
