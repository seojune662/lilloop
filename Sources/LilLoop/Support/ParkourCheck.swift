#if DEBUG
import AppKit
import LoopCore
import LoopArt

extension Coordinator {
    /// Exercise the real Director and NSPanel against an in-memory window.
    /// No user profile, screen contents or system input are used.
    func checkParkour(_ d: Director, model: Model) {
        for course in Course.allCases {
            guard let run = course.run() else { preconditionFailure("Unplayable course \(course)") }
            precondition(run.jump.route.end.x > course.low.maxX)
            precondition(run.climb.route.end.y == course.high.maxY)
        }
        var clashes = 0
        let arcs = CommandLine.arguments.contains("--check-arcs")
        for actor in DesktopActor.allCases {
            for course in Course.allCases {
                guard let run = course.run() else { preconditionFailure() }
                let depth = checkClearance(of: actor, over: course, move: run.jump)
                if depth > 0 {
                    print("Intersection in", course, actor, "depth", depth)
                    clashes += 1
                }
                if arcs { continue }
                for tick in 0...Int(ceil((run.end + 0.42) * 120)) {
                    let t = Double(tick) / 120
                    let camera = run.camera(at: t, actor: actor, close: true)
                    let state = run.frame(t, actor: actor)
                    guard let figure = CourseSprite(state, actor: actor, look: .first), let shadow = figure.shadow
                    else {
                        preconditionFailure("Missing pose or lighting \(actor) \(course) at \(t)")
                    }
                    precondition(Course.viewport.insetBy(dx: -0.01, dy: -0.01).contains(camera))
                    precondition(
                        camera.insetBy(dx: -0.01, dy: -0.01).contains(figure.rect),
                        "Camera crops \(actor) \(course) at \(t), \(figure.rect) in \(camera)")
                    if let rim = state.rim {
                        precondition(abs(shadow.contact.rect.midY - rim.maxY) < 0.01)
                        precondition(rim.minX...rim.maxX ~= shadow.contact.rect.midX)
                    }
                }
            }
        }
        precondition(clashes == 0, "\(clashes) intersections")
        if arcs { print("All swept silhouettes clear"); return }
        print(
            "Parkour OK", DesktopActor.allCases.count, "characters in", Course.allCases.count, "tracking shots each"
        )
        let prior = model.ownMap
        defer { model.ownMap = prior }
        model.set(\Preferences.size, 100)
        let screen = d.field!.visible
        let saved = SavedPlace(x: 0.1, y: 0, display: d.lastDisplay)
        model.remember(saved, display: d.lastDisplay)
        for (actor, view, sign) in [
            (DesktopActor.tabby, SurfaceView.wall, 1.0), (.football, .floor, -1.0), (.owl, .wall, -1.0),
        ] {
            model.space(\.view, view)
            model.space(\.character, actor)
            model.remember(saved, display: d.lastDisplay)
            guard let yard = d.field else { preconditionFailure("Missing display") }
            let start = yard.ground(at: screen.midX - 280 * sign)
            let box = CGRect(x: start.x + 150 * sign - (sign < 0 ? 68 : 0), y: start.y, width: 68, height: 49)
            let wall = CGRect(x: start.x + 464 * sign - (sign < 0 ? 118 : 0), y: start.y, width: 118, height: 122)
            var map = Landmarks(window: screen, boxes: [box, wall])
            model.ownMap = { map }
            d.foot = start
            d.landing = nil
            d.settling = nil
            d.glance = 0
            d.parkour = nil
            d.flight = nil
            var clock = CACurrentMediaTime()
            for vault in [true, false] {
                let p = d.panel.screenPoint()
                d.press(p)
                d.release(p, clicks: 2)
                guard let move = d.parkour else { preconditionFailure("Double-click missed \(actor) \(vault)") }
                precondition(move.route.vault == vault && move.route.direction == sign)
                for n in 0...48 {
                    clock = move.start + Double(n) / 48 * move.duration
                    _ = d.draw(at: clock)
                    precondition(!d.panel.characterBounds.isEmpty && d.panel.actor == actor)
                }
                _ = d.draw(at: clock + 0.01)
                precondition(d.foot.distance(to: move.route.end) < 0.1)
                precondition(d.parkour == nil && d.flight == nil && model.space.position == saved)
            }
            precondition(d.landing?.frame == wall)
            model.hold()
            d.landing = nil
            d.foot = yard.ground(at: start.x + 308 * sign)
            d.hop(in: yard)
            guard let move = d.parkour else { preconditionFailure("Missing repeat climb") }
            clock = move.start + move.duration - 0.75
            _ = d.draw(at: clock)
            map = Landmarks(window: screen)
            _ = d.draw(at: clock + 0.05)
            precondition(d.parkour == nil && d.flight != nil)
            _ = d.draw(at: clock + 1)
            precondition(d.foot.y == yard.limits.minY && d.landing == nil && model.space.position == saved)
            let before = d.foot
            d.runCourse(.track, as: actor)
            guard let demo = d.course else { preconditionFailure("No desktop preview") }
            _ = d.draw(at: demo.start + 1)
            precondition(d.panel.ignoresMouseEvents && d.panel.frame.contains(demo.bounds))
            let onRim = demo.start + demo.run.end - 0.65
            _ = d.draw(at: onRim)
            guard let climbing = demo.frame(at: onRim, stage: .adult), let rim = climbing.rim else {
                preconditionFailure("Missing desktop rim")
            }
            precondition(demo.bounds.contains(rim) && d.panel.ignoresMouseEvents)
            precondition(abs(climbing.foot.y - rim.maxY) < 0.01)
            _ = d.draw(at: demo.start + 6)
            precondition(d.course == nil && d.foot == before)
            print("Parkour OK", actor, view, "vault, climb, lost grip, preview and return")
        }
        model.set(\Preferences.reduceMotion, true)
        d.hop(in: d.field!)
        precondition(d.parkour == nil && d.flight == nil)
    }

    /// Sweep the real joint-driven silhouette at twice the simulation rate.
    /// Check the swept horizontal support of each pixel over one interval,
    /// with the lowest point of the quadratic at either endpoint.
    private func checkClearance(of actor: DesktopActor, over course: Course, move: ParkourMove) -> CGFloat {
        var depth: CGFloat = 0, worst: CGFloat = 0
        let route = move.route
        let h = move.height
        let dx = route.end.x - route.takeoff.x
        let box = course.low
        let samples = Int(ceil(240 * move.flight))
        for phase in 0...samples {
            let t = CGFloat(phase) / CGFloat(samples)
            let frame = move.frame(at: move.start + move.approach + t * move.flight, stage: .adult, actor: actor)
            guard let m = frame.live, let figure = Kinetic.shared.draw(m, actor: actor, pixels: 248) else {
                preconditionFailure()
            }
            let size = figure.image
            let t0 = max(0, (CGFloat(phase) - 0.5) / CGFloat(samples))
            let t1 = min(1, (CGFloat(phase) + 0.5) / CGFloat(samples))
            let w = figure.rect.width * h / CGFloat(size.width)
            let pitch = figure.rect.height * h / CGFloat(size.height)
            for i in 0..<size.width {
                let start = route.takeoff.x + h * figure.rect.minX + w * CGFloat(i)
                let enter = max(t0, (box.minX - start - w) / dx)
                let leave = min(t1, (box.maxX - start) / dx)
                guard enter <= leave else { continue }
                // A downward-opening parabola has its minimum at an endpoint.
                let low = min(route.point(enter).y, route.point(leave).y) + h * figure.rect.minY
                guard low < box.maxY else { continue }
                let u = (CGFloat(i) + 0.5) / CGFloat(size.width)
                let count = min(size.height, Int(ceil((box.maxY - low) / pitch)))
                for j in 0..<count {
                    if figure.opaque(u: u, v: (CGFloat(j) + 0.5) / CGFloat(size.height)) {
                        let over = box.maxY - low - CGFloat(j) * pitch
                        if over > depth { depth = over; worst = t }
                        break
                    }
                }
            }
        }
        if depth > 0 { print("Maximum clipping at", worst) }
        return depth
    }
}

/// Two real window numbers from this process, without reading other
/// applications' pixels or sending input to the window server.
@available(macOS 15.2, *)
extension GravityCheck {
    static func windowParkour() async throws {
        for (actor, sign) in [(DesktopActor.tabby, 1.0), (.football, -1.0)] {
            var game = Game(now: Date())
            game.companion.identity = CharacterIdentity(look: .first, features: .preset(.first))
            game.preferences.size = 100
            var options = DesktopOptions(view: .wall)
            options.character = actor
            options.sounds = false
            game.preferences.desktop = options
            let model = Model(game: game)
            let d = Director(model: model)
            d.windows.enabled = true
            d.windows.onlyOwners = [getpid()]
            d.update()
            defer { d.suspend(true) }
            guard let yard = d.field, let view = d.panel.contentView as? HandleView else {
                throw Failed(description: "No test field")
            }
            let origin = yard.ground(at: yard.visible.midX - sign * 280)
            func fixture(_ offset: CGFloat, _ width: CGFloat, _ height: CGFloat, _ index: Int) -> NSPanel {
                let x = origin.x + sign * offset - (sign < 0 ? width : 0)
                let frame = CGRect(x: x, y: origin.y, width: width, height: height)
                let panel = NSPanel(
                    contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                    backing: .buffered, defer: false)
                panel.isReleasedWhenClosed = false
                panel.isOpaque = false
                panel.hasShadow = false
                panel.animationBehavior = .none
                panel.level = .normal
                panel.hidesOnDeactivate = false
                panel.ignoresMouseEvents = true
                panel.backgroundColor = .clear
                let picture = NSImageView(frame: CGRect(origin: .zero, size: frame.size))
                picture.image = NSImage(cgImage: ActionPhotos.shared.prop(index)!, size: frame.size)
                panel.contentView = picture
                panel.orderFrontRegardless()
                return panel
            }
            let box = fixture(150, 68, 50, 1), wall = fixture(464, 118, 122, 5)
            defer { box.orderOut(nil); wall.orderOut(nil) }
            try await Task.sleep(for: .milliseconds(120))
            let world = d.terrain(in: yard, force: true)
            let numbers = Set(world.maps.compactMap(\.number))
            try check(
                numbers == [CGWindowID(box.windowNumber), CGWindowID(wall.windowNumber)],
                "\(actor) sees exactly the two test windows")
            func jump() throws -> ParkourMove {
                let p = d.panel.convertPoint(fromScreen: d.panel.screenPoint())
                func click(_ type: NSEvent.EventType) -> NSEvent {
                    NSEvent.mouseEvent(
                        with: type, location: p, modifierFlags: [], timestamp: CACurrentMediaTime(),
                        windowNumber: d.panel.windowNumber, context: nil, eventNumber: 0, clickCount: 2, pressure: 1)!
                }
                view.mouseDown(with: click(.leftMouseDown))
                view.mouseUp(with: click(.leftMouseUp))
                guard let move = d.parkour else { throw Failed(description: "No route for \(actor)") }
                return move
            }
            d.foot = origin
            d.headingRight = sign > 0
            d.nextAction = CACurrentMediaTime() + 10
            _ = d.draw(at: CACurrentMediaTime())
            let vault = try jump()
            _ = d.draw(at: vault.start + vault.duration + 0.01)
            try check(
                vault.route.vault && vault.route.obstacle.number == CGWindowID(box.windowNumber)
                    && vault.route.direction == sign && d.foot == vault.route.end && d.landing == nil,
                "\(actor) clears the short window in direction \(sign)")
            let ascent = try jump()
            _ = d.draw(at: ascent.start + ascent.approach + ascent.flight + 0.26)
            let grip = ascent.route.corner
            let touches = (0...8).contains { y in
                let p = CGPoint(x: grip.x + sign * 0.04 * ascent.goalHeight, y: grip.y + CGFloat(y) * 0.5)
                return d.panel.hitCharacter(d.panel.convertPoint(fromScreen: p))
            }
            try check(
                touches && abs(grip.y - wall.frame.maxY) < 0.01,
                "\(actor) has a visible paw or glove directly on the window rim")
            _ = d.draw(at: ascent.start + ascent.duration + 0.01)
            try check(
                d.landing?.number == CGWindowID(wall.windowNumber) && d.foot == ascent.route.end,
                "\(actor) climbs onto the tall window")
            model.hold()
            d.landing = nil
            d.settling = nil
            d.foot = vault.route.end
            let repeatClimb = try jump()
            // This part yields to AppKit. Stay on the wall clock while
            // the real director and window server are both advancing.
            try await Task.sleep(for: .seconds(repeatClimb.approach + repeatClimb.flight + 0.19))
            _ = d.draw(at: CACurrentMediaTime())
            try check(
                d.parkour?.route == ascent.route && d.foot.y > origin.y,
                "\(actor) reaches the wall in real time")
            wall.orderOut(nil)
            for _ in 0..<65 {
                if !d.terrain(in: yard, force: true).maps.contains(where: {
                    $0.number == repeatClimb.route.obstacle.number
                }) {
                    break
                }
                try await Task.sleep(for: .milliseconds(3))
            }
            _ = d.draw(at: CACurrentMediaTime())
            try check(d.parkour == nil && d.flight != nil, "\(actor) releases the missing wall")
            try await Task.sleep(for: .milliseconds(650))
            _ = d.draw(at: CACurrentMediaTime())
            try check(d.landing == nil && d.flight == nil && d.foot.y == origin.y, "\(actor) lands back on the floor")
        }
    }
}
#endif
