#if DEBUG
import AppKit
import LoopCore

/// Sends events directly to this process's inactive AppKit views. The
/// fixture never reads other windows or posts an event to the system.
@MainActor enum LinePlayCheck {
    private static func event(
        _ type: NSEvent.EventType, _ point: CGPoint, in window: NSWindow,
        option: Bool = false
    ) -> NSEvent {
        NSEvent.mouseEvent(
            with: type, location: point, modifierFlags: option ? .option : [],
            timestamp: CACurrentMediaTime(), windowNumber: window.windowNumber,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    static func run(model: Model, director: Director) async {
        checkTrickMenus()
        await checkCostumeChanges()
        checkObjectLayer()
        checkPreview()
        model.begin(name: "솔", with: .tabby, look: .first, at: model.now)
        model.acquire(.football)
        model.use(.football)
        model.showTip = false
        guard model.playAvailable else {
            precondition(!model.roams)
            print("Desktop play disabled by Reduce Motion")
            return
        }
        director.startFreePlay(.football)
        guard let yard = director.field, let handle = director.panel.contentView as? HandleView else {
            preconditionFailure("No desktop fixture")
        }
        let h = yard.height, panel = director.panel, now = CACurrentMediaTime()
        let home = yard.ground(at: yard.visible.midX - 1.5 * h)
        let divider = CGRect(x: home.x + 3.2 * h, y: home.y, width: 1, height: 2.6 * h)
        let terrain = Terrain(yard: yard, maps: [Landmarks(window: yard.visible, uprights: [divider])])
        let player = FreePlay(
            terrain, from: home, on: nil, actor: .football, stage: model.stage,
            right: true, at: now, seed: 3, continuing: nil)
        director.foot = home
        director.free = player
        func present() {
            let state = FreePlay.frame(player.body.sample, stage: model.stage, page: true)
            panel.present(state, in: yard, scale: 2)
        }
        present()
        precondition(panel.alphaValue == 0 && !panel.canBecomeKey)
        let start = panel.convertPoint(fromScreen: panel.screenPoint())
        let destination = CGPoint(x: home.x + 2.7 * h, y: home.y + h)
        handle.mouseDown(with: event(.leftMouseDown, start, in: panel, option: true))
        precondition(panel.isAiming && director.grip == nil && panel.tracking)
        handle.mouseDragged(with: event(.leftMouseDragged, panel.convertPoint(fromScreen: destination), in: panel))
        precondition(handle.trajectory.count > 5)
        present()
        precondition(handle.trajectory.allSatisfy { panel.frame.insetBy(dx: -1, dy: -1).contains($0) })
        handle.mouseUp(with: event(.leftMouseUp, panel.convertPoint(fromScreen: destination), in: panel))
        precondition(!panel.isAiming && !panel.tracking && director.grip == nil)
        var freeBall = false
        for _ in 0..<300 {
            player.body.advance(by: 1 / 30)
            if let ball = player.body.sample.ball, !freeBall, abs(ball.center.x - player.body.foot.x) > h {
                present()
                let local = panel.convertPoint(fromScreen: ball.center)
                precondition(panel.frame.contains(ball.center) && !panel.hitCharacter(local))
                checkLargeDisplay(panel, frame: FreePlay.frame(player.body.sample, stage: model.stage, page: true))
                present()
                freeBall = true
            }
            if player.body.returns > 0 { break }
        }
        precondition(freeBall && player.body.returns == 1)
        let point = CGPoint(x: divider.midX, y: divider.maxY - h * 0.14)
        precondition(director.grabDivider(point, in: terrain, now: now))
        precondition(director.free?.body.isOnPole == true)
        director.free?.body.observe(Terrain(yard: yard, maps: []))
        precondition(director.free?.body.isOnPole == false)
        handle.mouseDown(with: event(.leftMouseDown, start, in: panel))
        precondition(!panel.isAiming && director.grip != nil)
        handle.mouseUp(with: event(.leftMouseUp, start, in: panel))
        precondition(!panel.tracking && director.grip == nil)
        print("Desktop option drag, free ball hit testing, high grip, release and ordinary click passed")
    }

    // A 5K display at 2×. The app's invisible test panel should contain
    // both the character and the ball without filling the entire screen.
    private static func checkLargeDisplay(_ panel: CompanionPanel, frame: CompanionPanel.Frame) {
        let screen = CGRect(x: -2560, y: 120, width: 2560, height: 1440)
        let yard = Playground(visible: screen, height: 120)
        var state = CompanionPanel.Frame(
            picture: frame.picture, foot: yard.ground(at: screen.minX + 335),
            height: yard.height, figure: frame.figure, live: frame.live, ball: frame.ball, page: true)
        state.shadowFloor = state.foot.y
        var sizes = Set<String>()
        var largest: CGFloat = 0
        for i in 0...64 {
            let t = CGFloat(i) / 64
            let p = CGPoint(x: state.foot.x + 1360 * t, y: state.foot.y + 80 + sin(.pi * t) * 595)
            state.ball?.center = p
            panel.present(state, in: yard, scale: 2)
            precondition(panel.frame.contains(p) && panel.frame.contains(state.foot))
            precondition(panel.frame.width < screen.width && panel.frame.height < screen.height)
            sizes.insert(NSStringFromSize(panel.frame.size))
            largest = max(largest, panel.frame.width * panel.frame.height / (screen.width * screen.height))
        }
        state.ball = nil
        panel.present(state, in: yard, scale: 2)
        precondition(sizes.count < 12 && panel.frame.width < 600 && panel.frame.height < 510)
        print("Large display flight passed", sizes.count, "panel sizes, peak area", Int(ceil(largest * 100)), "percent")
    }

    /// Exercise the *same* layer through successive changes of toy and
    /// backing scale. This catches stale textures, spins and football trails.
    private static func checkTrickMenus() {
        var count = 0
        for actor in DesktopActor.allCases {
            for stage in (actor == .original ? Stage.allCases : [.adult]) {
                let acts = Repertoire.of(actor, stage: stage).antics
                for cheeky in [false, true] {
                    let menu = TrickChoice.choices(for: actor, stage: stage, cheeky: cheeky)
                    precondition(Set(menu.map(\.id)).count == menu.count)
                    precondition(menu.contains { $0.action == .toss } == !actor.onWheels)
                    precondition(menu.contains { $0.action == .bank } == (actor.bankTitle != nil))
                    precondition(menu.contains { $0.action == .pole } == actor.canRide(stage: stage))
                    for act in acts {
                        let shown = !act.cheeky || (cheeky && (actor != .original || stage.isAdult))
                        let choice = menu.first { $0.action == .turn(act.name) }
                        precondition((choice != nil) == shown)
                        if let choice {
                            precondition(!choice.title.isEmpty && !choice.title.hasSuffix("는 중"))
                            precondition(choice.title == TrickLabels.title(actor, name: act.name))
                        }
                    }
                    count += 1
                }
            }
        }
        print("Korean action menus passed for", count, "cast, age and preference combinations")
    }

    private static func checkObjectLayer() {
        let screen = CGRect(x: -640, y: 55, width: 1300, height: 640)
        let yard = Playground(visible: screen, height: 148)
        let land = Terrain(yard: yard, maps: [])
        let display = PlayObjectLayer()
        let host = CALayer()
        host.addSublayer(display.layer)
        var used = Set<PlayToy>()
        // A rider on a scooter throws nothing (DesktopActor.onWheels).
        for actor in DesktopActor.allCases.filter({ !$0.onWheels }) + [.soccer, .football, .corgi, .football, .panda] {
            var s = PlaySimulation(in: land, from: yard.ground(at: -310), actor: actor, stage: .adult, seed: 7)
            s.isPlayful = true
            s.isCurious = true
            precondition(s.play(.toss))
            for _ in 0..<70 where s.looseBall == nil { s.advance(by: 1.0 / 60) }
            guard var ball = s.looseBall else { preconditionFailure("No object released by \(actor)") }
            precondition(ball.toy == actor.toy)
            used.insert(ball.toy)
            ball.opacity = 0.56
            ball.angle = 0.41
            for scale: CGFloat in [1.3, 0.83] {
                display.show(ball, in: screen, scale: scale, pixels: scale == 1.3 ? 2 : 1)
                let layer = display.layer
                precondition(!layer.isHidden && layer.contents != nil && abs(layer.opacity - 0.56) < 0.001)
                precondition(abs(layer.position.x - (ball.center.x - screen.minX) * scale) < 0.01)
                precondition(abs(layer.position.y - (ball.center.y - screen.minY) * scale) < 0.01)
                precondition(layer.bounds.height >= ball.radius * 2 * scale)
                if ball.toy == .soccer || ball.toy == .tennis {
                    precondition(layer.affineTransform().isIdentity)
                    let first = layer.contents as AnyObject?
                    ball.angle += 0.82
                    display.show(ball, in: screen, scale: scale, pixels: scale == 1.3 ? 2 : 1)
                    precondition(first !== layer.contents as AnyObject?)
                }
                if ball.toy != .football {
                    precondition(host.sublayers?.allSatisfy({ $0 == layer || $0.isHidden }) == true)
                }
            }
        }
        precondition(used == Set(PlayToy.allCases))
        display.show(nil, in: screen)
        precondition(host.sublayers?.allSatisfy(\.isHidden) == true)
        print("Desktop transitions passed for", used.count, "props at two backing scales")
    }

    // Rapid changes on a paused preview must still repaint. Queue work
    // over several run-loop turns and compare the final layer to a fresh
    // rendering of the configuration currently on screen.
    private static func checkCostumeChanges() async {
        let rect = CGRect(origin: .zero, size: Course.viewport.size)
        let stage = PracticeStage(frame: rect)
        defer { stage.stop() }
        let course = Course.track
        let run = course.run()!
        func view(_ actor: DesktopActor, number: Int) -> PracticeView {
            var kit = SportsKit()
            kit.teamID = actor == .football ? "nfl-lv" : "soccer-kor"
            kit.away = number.isMultiple(of: 2)
            kit.number = number
            return PracticeView(
                course: course, run: run, actor: actor, stage: .adult, look: .first,
                live: true, close: false, playing: false, time: 0, reset: 0, kit: kit
            ) { _, _ in }
        }
        let start = CACurrentMediaTime()
        stage.update(view(.football, number: 19))
        await Task.yield()
        for i in 1...24 {
            stage.update(view(.football, number: i))
            if i.isMultiple(of: 6) { await Task.yield() }
        }
        stage.update(view(.soccer, number: 7))
        let elapsed = CACurrentMediaTime() - start
        await stage.waitForArtwork()
        precondition(stage.artworkMatchesSelection)
        stage.update(view(.football, number: 85))
        await stage.waitForArtwork()
        precondition(stage.artworkMatchesSelection)
        stage.update(view(.soccer, number: 7))
        await stage.waitForArtwork()
        precondition(stage.artworkMatchesSelection)
        print("Kit changes matched paused stage. Queued 26 changes in", Int(1000 * elapsed), "ms")
    }

    private static func checkPreview() {
        let rect = CGRect(origin: .zero, size: Course.viewport.size)
        let panel = NSPanel(
            contentRect: rect, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        let stage = PracticeStage(frame: rect)
        panel.contentView = stage
        panel.showForInspection()
        defer { stage.stop(); panel.orderOut(nil) }
        let course = Course.track
        func preview(_ reset: Int, close: Bool = false) -> PracticeView {
            PracticeView(
                course: course, run: course.run()!, actor: .soccer, stage: .adult, look: .first,
                live: true, close: close, playing: true, time: 0, reset: reset
            ) { _, _ in }
        }
        stage.update(preview(0))
        stage.showForInspection(at: 0)
        let goal = CGPoint(x: 319, y: 149)
        stage.rightMouseDown(with: event(.rightMouseDown, CGPoint(x: 200, y: 80), in: panel))
        stage.rightMouseDragged(with: event(.rightMouseDragged, goal, in: panel))
        stage.rightMouseUp(with: event(.rightMouseUp, goal, in: panel))
        var gap = CGFloat.infinity
        for _ in 0..<60 {
            stage.inspectStep(1 / 30)
            if let ball = stage.inspectionState?.looseBall {
                gap = min(gap, hypot(goal.x - ball.center.x, goal.y + Course.viewport.minY - ball.center.y))
            }
        }
        precondition(gap < 12)
        stage.showForInspection(at: 0)
        let pole = CGPoint(x: 444, y: 133), moved = CGPoint(x: 381, y: 133)
        stage.mouseDown(with: event(.leftMouseDown, pole, in: panel))
        stage.mouseDragged(with: event(.leftMouseDragged, moved, in: panel))
        stage.mouseUp(with: event(.leftMouseUp, moved, in: panel))
        precondition(stage.inspectionState?.world.poles.first?.rect.minX == 377)
        stage.mouseDown(with: event(.leftMouseDown, moved, in: panel))
        stage.mouseUp(with: event(.leftMouseUp, moved, in: panel))
        for _ in 0..<116 {
            stage.inspectStep(0.08)
            if stage.inspectionState?.isOnPole == true { break }
        }
        precondition(stage.inspectionState?.isOnPole == true)
        var view = preview(1)
        view.cue += 1
        view.trick = .turn("keepups")
        stage.update(view)
        stage.inspectStep(0.075)
        precondition(stage.inspectionState?.antic?.name == "keepups")
        print("Store shot, drag, climb, reset and trick controls passed")
        stage.update(preview(2, close: true))
        stage.showForInspection(at: 0)
        let start = stage.cameraRect
        let drag = CGPoint(x: 580, y: 260)
        stage.rightMouseDown(with: event(.rightMouseDown, CGPoint(x: 200, y: 100), in: panel))
        stage.rightMouseDragged(with: event(.rightMouseDragged, drag, in: panel))
        precondition(start == stage.cameraRect)
        stage.rightMouseUp(with: event(.rightMouseUp, drag, in: panel))
        var peak = start.width
        var tracked = 0
        // A high lob can be outside the initial 1.7x crop. Check both
        // subjects using the *interpolated* positions sent to the renderer.
        for _ in 0..<320 {
            stage.inspectStep(1 / 60)
            guard let sim = stage.inspectionState else { preconditionFailure() }
            let sample = sim.sample, frame = stage.cameraRect
            peak = max(frame.width, peak)
            precondition(frame.insetBy(dx: -1, dy: -1).contains(sample.foot))
            precondition(Course.viewport.insetBy(dx: -0.01, dy: -0.01).contains(frame))
            if var object = sample.ball {
                let disc = CGRect(origin: object.center, size: .zero).insetBy(dx: -object.radius, dy: -object.radius)
                precondition(frame.insetBy(dx: -1, dy: -1).contains(disc))
                if tracked == 0, let rail = sim.world.rails.dropFirst().first {
                    object.center = CGPoint(x: (rail.low + rail.high) * 0.5, y: rail.y + object.radius)
                    let near = PracticeStage.patch(under: object, in: sim.world)!
                    object.center.y += 2 * object.radius
                    let medium = PracticeStage.patch(under: object, in: sim.world)!
                    precondition(abs(near.rect.midY - rail.y) < 0.01 && medium.opacity < near.opacity)
                    object.center.y += 9 * object.radius
                    precondition(PracticeStage.patch(under: object, in: sim.world) == nil)
                }
                tracked += 1
            }
            if sim.returns > 0 && frame.width <= start.width + 0.1 { break }
        }
        print("Close-up followed", tracked, "frames with ball, widths", start.width, peak, stage.cameraRect.width)
        precondition(tracked > 20 && peak > start.width + 20 && stage.cameraRect.width <= start.width + 0.2)

        let aerial = PracticeView(
            course: course, run: course.run()!, actor: .silk, stage: .adult, look: .first,
            live: true, close: true, playing: true, time: 0, reset: 3
        ) { _, _ in }
        stage.update(aerial)
        stage.showForInspection(at: 0)
        var attached = 0
        for frame in 0..<150 {
            stage.inspectStep(1 / 60, command: frame == 3 ? .swing : nil)
            guard let sample = stage.inspectionState?.sample, let tether = sample.motion.tether else { continue }
            let anchor = CGPoint(
                x: sample.foot.x + tether.x * sample.height,
                y: sample.foot.y + tether.y * sample.height)
            let crop = stage.cameraRect.insetBy(dx: -0.1, dy: -0.1)
            precondition(crop.contains(sample.foot) && crop.contains(anchor))
            attached += 1
        }
        precondition(attached > 45)
        print("Close-up followed rope mount and feet together in", attached, "frames")
    }
}
#endif
