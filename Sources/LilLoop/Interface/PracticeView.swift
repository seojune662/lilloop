import AppKit
import SwiftUI
import LoopCore
import LoopArt

/// A native refresh clock keeps the sprite independent of SwiftUI layout,
/// slider updates and the panel used by the live desktop companion.
struct PracticeView: NSViewRepresentable {
    let course: Course
    let run: Course.Run
    let actor: DesktopActor
    let stage: Stage
    let look: Look
    let live: Bool
    let close: Bool
    let playing: Bool
    let time: Double
    let reset: Int
    var kit = SportsKit()
    var trick: PlayRequest?
    var cue = 0
    var cheeky = false
    var progress: (Double, Bool) -> Void
    func makeNSView(context: Context) -> PracticeStage { PracticeStage(frame: .zero) }
    func updateNSView(_ view: PracticeStage, context: Context) { view.update(self) }
    static func dismantleNSView(_ view: PracticeStage, coordinator: ()) { view.stop() }
}

/// Only the newest queued selection needs a mesh. Building one character
/// at a time also bounds temporary memory when scrolling the store.
private actor PracticeLoader {
    static let shared = PracticeLoader()
    func load(_ actor: DesktopActor, stage: Stage, look: Look, kit: SportsKit) -> Kinetic.Prepared? {
        guard !Task.isCancelled else { return nil }
        return Kinetic.shared.load(actor, stage: stage, look: look, kit: kit)
    }
}

@MainActor final class PracticeStage: NSView {
    private var link: CADisplayLink?
    private var prepared: Kinetic.Prepared?
    private var loading: Task<Void, Never>?
    private let spinner = NSProgressIndicator()
    private let background = CALayer()
    private let cast = CALayer(), contact = CALayer()
    private let small = CALayer(), large = CALayer()
    private let player = CALayer()
    private let toy = PlayObjectLayer()
    private let toyContact = CALayer()
    private let trajectory = ThrowGuide()
    private var aimingAt: CGPoint?
    private var arc: [CGPoint] = []
    private let pole = CAGradientLayer()
    private var divider = PracticeStage.initialPole
    private static let initialPole = CGRect(x: 440, y: 6, width: 7, height: 227)
    private var poleDrag: CGFloat?
    private var movedPole = false
    private let marker = CALayer()
    private var calling = false
    private var calledAt = 0.0
    private var leaveAt = 0.0
    private var config: PracticeView?
    private var last = 0.0, position = 0.0, report = 0.0
    private var finished = false
    private var body: PlaySimulation?
    #if DEBUG
    /// A frame-by-frame movie or scripted fixture has no display clock.
    /// Use the same prepared geometry even when it requests frame zero
    /// immediately, without waiting for a main-actor task to be scheduled.
    private func resolveForInspection() {
        guard let config, loading != nil else { return }
        loading?.cancel()
        loading = nil
        spinner.stopAnimation(nil)
        prepared = Kinetic.shared.load(config.actor, stage: config.stage, look: config.look, kit: config.kit)
        precondition(prepared != nil)
    }
    func waitForArtwork() async { await loading?.value }
    var artReady: Bool { loading == nil && prepared != nil && player.contents != nil }
    var artworkMatchesSelection: Bool {
        guard let config, let body, artReady, let output = player.contents else { return false }
        let shown = output as! CGImage
        let frame = FreePlay.frame(body.sample, stage: config.stage)
        let k = bounds.width / cameraRect.width
        let pixels = max(140, min(480, Int(ceil(frame.height * k * (window?.backingScaleFactor ?? 2)))))
        guard let reference = CourseSprite(
            frame, actor: config.actor, look: config.look, pixels: pixels, kit: config.kit)
        else { return false }
        return shown.width == reference.image.width && shown.height == reference.image.height
            && CFEqual(shown.dataProvider?.data, reference.image.dataProvider?.data)
    }
    /// The documentation window is deliberately non-key and occluded.
    /// Advance this real stage on the same physics clock for a repeatable shot.
    func showForInspection(at t: Double, from start: CGPoint = Course.start, right: Bool = true) {
        guard let config else { return }
        resolveForInspection()
        link?.isPaused = true
        if config.live {
            var simulation = PlaySimulation(
                in: scene, from: start, actor: config.actor, stage: config.stage, right: right, seed: 1)
            simulation.isCurious = true
            simulation.isPlayful = true
            for _ in 0..<Int((t * 120).rounded()) { simulation.advance(by: PlaySimulation.step) }
            body = simulation
        } else {
            position = t; config.progress(t, false)
        }
        displayScene()
    }
    /// Render the same layers, physics and meshes that a store visitor sees.
    func inspectStep(_ dt: Double, command: PlayRequest? = nil) {
        resolveForInspection()
        link?.isPaused = true
        if let command { precondition(body?.play(command) == true) }
        body?.advance(by: dt)
        displayScene()
    }
    var inspectionState: PlaySimulation? { body }
    var cameraRect: CGRect { trackingCamera ?? viewport }
    var destination: CGPoint? { body?.lure }
    var jumping: Bool { body?.intent == .jump && body?.support == nil }
    /// A hidden test panel receives no refresh callbacks under the lock
    /// screen. Feed the same display handler a 90 Hz sequence offscreen.
    func exerciseHiddenPreview() {
        guard let window, !window.occlusionState.contains(.visible) else { return }
        last = 0
        let start = CACurrentMediaTime()
        for i in 0...66 { render(at: start + Double(i) / 90) }
        last = 0
    }
    var elapsed: Double { body?.time ?? 0 }
    var low: CGRect? { body?.world.rails.dropFirst().first?.perch?.frame }
    #endif
    private var obstacles = [CGRect]()
    private var trackingCamera: CGRect?
    private var cursorOrigin: CGPoint?
    private var lastCameraTime = 0.0
    /// Keep the normal close-up until a shot separates the two subjects.
    /// Soft framing leads the ball. The smaller inner envelope is a hard
    /// stop, so even a fast kick stays in view through the first bounce.
    private func camera(following sample: LiveSample, turn: Antic?) -> CGRect {
        if let last = trackingCamera, grab != nil || poleDrag != nil || aimingAt != nil { return last }
        let base = viewport.width / 1.7
        let aspect = viewport.width / viewport.height
        let p = sample.foot, m = sample.motion, scale = sample.height
        let ahead = cos(m.heading) * min(0.55, m.speed * 0.21)
        var ideal = CGPoint(x: p.x + ahead * scale, y: p.y + (0.48 + min(0.119, max(-0.1, m.vertical * 0.052))) * scale)
        let actor = CGRect(x: p.x - 0.83 * scale, y: p.y - 0.13 * scale, width: 1.66 * scale, height: 1.23 * scale)
        var safe = actor.intersection(viewport)
        var width = base
        func fit(_ rect: CGRect) -> CGFloat {
            min(viewport.width, max(base, rect.width, rect.height * aspect))
        }
        func confine(_ center: CGPoint, to rect: CGRect, width: CGFloat) -> CGPoint {
            guard !rect.isNull else { return center }
            let rx = width / 2, ry = rx / aspect
            return CGPoint(
                x: max(rect.maxX - rx, min(rect.minX + rx, center.x)),
                y: max(rect.maxY - ry, min(rect.minY + ry, center.y)))
        }
        if let grip = m.tether {
            let anchor = CGPoint(x: p.x + grip.x * scale, y: p.y + grip.y * scale)
            let mount = CGRect(origin: anchor, size: .zero).insetBy(dx: -0.06 * scale, dy: -0.05 * scale)
            safe = safe.union(mount).intersection(viewport)
        } else if let turn, let act = m.act, turn.name == act.name {
            // Reserve the room declared by the performer, including a high
            // throw, crest, pole fixture or lifted prop. Ease in with the act.
            let span = max(1.1, 1.1 + (turn.headroom - 1.1) * act.presence)
            let wide = max(0.83, 0.5 * turn.room) * scale
            let stage = CGRect(x: p.x - wide, y: p.y, width: wide * 2, height: span * scale)
            safe = safe.union(stage).intersection(viewport)
        }
        if let ball = sample.ball, ball.opacity > 0 {
            let pad = ball.radius * (ball.toy == .football ? 1.7 : 1.12) + 4
            let object = CGRect(origin: ball.center, size: .zero).insetBy(dx: -pad, dy: -pad)
            safe = safe.union(object).intersection(viewport)
        }
        if sample.ball != nil || m.tether != nil || (turn?.headroom ?? 0) > 1.4 {
            let outer = safe.insetBy(dx: -0.49 * scale, dy: -0.26 * scale).intersection(viewport)
            width = fit(outer)
            ideal = confine(ideal, to: outer, width: width)
        }
        var point = ideal
        var w = width
        if let last = trackingCamera {
            let dt = max(0, min(0.1, m.seconds - lastCameraTime))
            let rate = width > last.width ? 13.0 : 5.0
            w = max(fit(safe), width + (last.width - width) * exp(-rate * dt))
            if abs(w - width) < 0.08 { w = width }
            point = CGPoint(x: last.midX, y: last.midY).interpolate(to: ideal, amount: 1 - exp(-10 * dt))
        }
        lastCameraTime = m.seconds
        let h = w / aspect
        point = confine(point, to: safe, width: w)
        let rect = CGRect(
            x: min(viewport.maxX - w, max(viewport.minX, point.x - w / 2)),
            y: min(viewport.maxY - h, max(viewport.minY, point.y - h / 2)), width: w, height: h)
        trackingCamera = rect
        return rect
    }
    private var grab: (Int, CGPoint)?
    private var viewport: CGRect { Course.viewport }
    private let yard = Playground(visible: CGRect(x: 0, y: 0, width: 760, height: 265), height: 90)
    private var scene: Terrain { Terrain(yard: yard, maps: [Landmarks(window: yard.visible, boxes: obstacles, uprights: [divider])]) }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        for l in [background, small, large, pole, cast, contact, toyContact, marker, player, toy.layer, trajectory.layer] {
            layer?.addSublayer(l)
            l.minificationFilter = .trilinear
            l.magnificationFilter = .linear
        }
        pole.startPoint = CGPoint(x: 0, y: 0.5)
        pole.endPoint = CGPoint(x: 1, y: 0.5)
        let stripes: [Int] = [0x633224, 0xEB651B, 0xFFDB96, 0xEB6914, 0x8A300F]
        pole.colors = stripes.map { value -> CGColor in
            let red = CGFloat(value >> 16) / 255, green = CGFloat((value >> 8) & 255) / 255
            return CGColor(srgbRed: red, green: green, blue: CGFloat(value & 255) / 255, alpha: 1)
        }
        pole.shadowColor = NSColor.black.cgColor
        pole.shadowRadius = 2
        pole.shadowOpacity = 0.4
        pole.shadowOffset = CGSize(width: 1, height: -1)
        toolTip = "폴이나 장애물을 끌어 옮기세요. 빈 곳을 클릭하면 부르고, 두 번 클릭하면 뜁니다. 우클릭으로 목표 지점을 정하세요."
        cast.contents = FootShadow.falloff
        contact.contents = FootShadow.falloff
        toyContact.contents = FootShadow.falloff
        toyContact.isHidden = true
        marker.isHidden = true
        marker.bounds = CGRect(x: 0, y: 0, width: 13, height: 13)
        marker.cornerRadius = 6.5
        marker.backgroundColor = NSColor.systemBlue.cgColor
        marker.borderWidth = 2
        marker.borderColor = NSColor.white.cgColor
        marker.shadowOpacity = 0.48
        marker.shadowRadius = 4
        marker.shadowOffset = CGSize(width: 0, height: -1)
        for prop in [small, large] {
            prop.shadowColor = NSColor.black.cgColor
            prop.shadowOpacity = 0.31
            prop.shadowOffset = CGSize(width: 4, height: -2)
            prop.shadowRadius = 3.2
        }
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        spinner.sizeToFit()
        spinner.setAccessibilityLabel("캐릭터 준비 중")
        addSubview(spinner)
        let link = displayLink(target: self, selector: #selector(frame(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 48, maximum: 120, preferred: 120)
        link.isPaused = true
        link.add(to: .main, forMode: .common)
        self.link = link
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func stop() {
        link?.invalidate()
        link = nil
        config = nil
        loading?.cancel()
        loading = nil
        prepared = nil
        spinner.stopAnimation(nil)
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        link?.isPaused = window == nil || config?.playing != true
        last = 0
    }
    override func layout() {
        super.layout()
        spinner.setFrameOrigin(CGPoint(x: bounds.midX - spinner.bounds.midX, y: bounds.midY - spinner.bounds.midY))
        displayScene()
    }

    private func select(_ state: PracticeView) {
        loading?.cancel()
        loading = nil
        spinner.stopAnimation(nil)
        prepared = nil
        let actor = state.actor, stage = state.stage, look = state.look, kit = state.kit
        guard state.live || actor.modeled || actor.playsBall else { return }
        prepared = Kinetic.shared.cached(actor, stage: stage, look: look, kit: kit)
        guard prepared == nil else { return }

        // Never leave an old uniform, a ball or its contact shadow behind
        // while the next selection is on its way.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        player.contents = nil
        cast.isHidden = true
        contact.isHidden = true
        toyContact.isHidden = true
        toy.show(nil, in: viewport)
        trajectory.show([], toward: nil, in: viewport)
        marker.isHidden = true
        CATransaction.commit()
        spinner.startAnimation(nil)
        loading = Task { [weak self] in
            let result = await PracticeLoader.shared.load(actor, stage: stage, look: look, kit: kit)
            guard !Task.isCancelled, let self else { return }
            self.prepared = result
            self.loading = nil
            self.spinner.stopAnimation(nil)
            self.last = 0
            self.displayScene()
        }
    }

    func update(_ state: PracticeView) {
        let old = config
        config = state
        let replace =
            old?.actor != state.actor || old?.course != state.course || old?.live != state.live
            || old?.reset != state.reset || old?.stage != state.stage || old?.look != state.look
        if replace || old?.close != state.close { trackingCamera = nil; cursorOrigin = nil }
        if replace || old?.kit.appearanceID != state.kit.appearanceID {
            select(state)
        }
        if replace {
            PlayToyArt.prepare(state.actor.toy)
            obstacles = [state.course.low, state.course.high]
            grab = nil; calling = false
            aimingAt = nil; arc = []
            divider = Self.initialPole; poleDrag = nil
            body =
                state.live
                ? PlaySimulation(
                    in: scene, from: Course.start, actor: state.actor, stage: state.stage,
                    seed: UInt64.random(in: .min ... .max)) : nil
            body?.isCurious = true
            body?.isPlayful = true
            CATransaction.begin(); CATransaction.setDisableActions(true)
            if state.live {
                let art = state.course.artwork()
                background.contents = art.0; small.contents = art.1; large.contents = art.2
            } else {
                background.contents = state.course.backdrop()
            }
            small.isHidden = !state.live; large.isHidden = !state.live; pole.isHidden = !state.live
            CATransaction.commit()
            window?.invalidateCursorRects(for: self)
        }
        if !state.playing { aimingAt = nil; arc = [] }
        body?.isCheeky = state.cheeky
        if let order = state.trick, old?.cue != state.cue, state.cue > 0, state.live {
            calling = false; body?.lure = nil
            body?.play(order)
        }
        if replace || state.playing != old?.playing || !state.playing
            || (!state.live && abs(position - state.time) > 0.12)
        {
            last = 0; position = state.time; finished = false
        }
        link?.isPaused = !state.playing || window == nil
        if replace || !state.playing || old?.close != state.close || old?.kit != state.kit { displayScene() }
    }
    @objc private func frame(_ link: CADisplayLink) {
        guard let window, window.occlusionState.contains(.visible) else {
            last = 0; return
        }
        render(at: link.targetTimestamp)
    }
    private func render(at now: Double) {
        guard let state = config, state.playing, !finished, loading == nil else { last = 0; return }
        let dt = last == 0 ? 0 : min(0.1, max(0, now - last))
        last = now
        if state.live {
            if aimingAt == nil { body?.advance(by: dt) }
            if let sim = body, sim.lure != nil && !calling {
                if !sim.isPursuing { leaveAt = min(leaveAt, sim.time + 0.86) }
                if sim.time >= leaveAt { body?.lure = nil }
            }
        } else {
            position = min(state.run.end + 1, position + dt)
            finished = position >= state.run.end + 1
            if finished || now - report > 1 / 18.0 {
                report = now; state.progress(position, finished)
            }
        }
        displayScene()
    }
    private func displayScene() {
        guard let config, bounds.width > 0, bounds.height > 0 else { return }
        let camera: CGRect, state: CompanionPanel.Frame
        if let body, config.live {
            let frame = body.sample
            camera = config.close ? self.camera(following: frame, turn: body.antic) : viewport
            state = FreePlay.frame(frame, stage: config.stage)
        } else {
            camera = config.run.camera(at: position, actor: config.actor, close: config.close)
            state = config.run.frame(position, actor: config.actor, stage: config.stage)
        }
        let k = bounds.width / camera.width
        func project(_ r: CGRect) -> CGRect {
            CGRect(
                x: (r.minX - camera.minX) * k, y: (r.minY - camera.minY) * k, width: r.width * k, height: r.height * k)
        }
        let resolution = max(140, min(480, Int(ceil(state.height * k * (window?.backingScaleFactor ?? 2)))))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        background.frame = project(viewport)
        if config.live {
            small.frame = project(obstacles[0])
            large.frame = project(obstacles[1])
            pole.frame = project(divider)
            pole.cornerRadius = pole.bounds.width / 2
        }
        guard loading == nil,
            let figure = CourseSprite(
                state, actor: config.actor, look: config.look, pixels: resolution, kit: config.kit, prepared: prepared)
        else { return }
        marker.isHidden = body?.lure == nil
        if let sim = body, let p = sim.lure {
            marker.position = project(CGRect(origin: p, size: .zero)).origin
            let scale = 1 + 0.78 * exp(-9 * max(0, sim.time - calledAt))
            marker.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
            marker.opacity = calling ? 1 : Float(max(0, min(1, (leaveAt - sim.time) * 3)))
        }
        toy.show(state.ball, in: camera, scale: k, pixels: window?.backingScaleFactor ?? 2)
        toyContact.isHidden = true
        if let ball = state.ball, let world = body?.world, let shade = Self.patch(under: ball, in: world) {
            toyContact.frame = project(shade.rect)
            toyContact.opacity = Float(shade.opacity)
            toyContact.isHidden = false
        }
        trajectory.show(arc, toward: aimingAt, in: camera, scale: k)
        player.frame = project(figure.rect)
        player.contents = figure.image
        if config.live && grab == nil,
            cursorOrigin.map({ $0.distance(to: small.frame.origin) > 1 }) ?? true
        {
            cursorOrigin = small.frame.origin
            window?.invalidateCursorRects(for: self)
        }
        cast.isHidden = figure.shadow == nil; contact.isHidden = cast.isHidden
        if let patch = figure.shadow {
            cast.frame = project(patch.cast.rect); cast.opacity = Float(patch.cast.opacity)
            contact.contents = patch.contact.image
            contact.frame = project(patch.contact.rect); contact.opacity = Float(patch.contact.opacity)
        }
    }
    // The course has a floor with depth. The desktop uses its own, flat
    // window shadow and never draws this patch over another app's content.
    static func patch(under ball: LooseBall, in world: Playfield) -> FootShadow.Patch? {
        let p = ball.center, r = ball.radius
        guard r > 0, ball.opacity > 0 else { return nil }
        let bottom = ball.floored ?? (p.y - r)
        var support = world.ground
        for rail in world.rails where rail.y > support.y && rail.y <= bottom + 0.5 && p.x >= rail.low && p.x <= rail.high {
            support = rail
        }
        let lift = max(0, (bottom - support.y) / r)
        guard lift < 8 else { return nil }
        let size = ball.toy == .football ? 3.9 : 3.05
        let spread = r * (size + 0.24 * lift)
        let x = p.x + (0.20 + 0.08 * lift) * r
        let left = support.isFloor ? x - spread / 2 : max(support.low, x - spread / 2)
        let right = support.isFloor ? x + spread / 2 : min(support.high, x + spread / 2)
        guard right > left else { return nil }
        let opacity = ball.opacity * (1 - lift / 8) * 0.48 / (1 + 0.42 * lift)
        return FootShadow.Patch(
            (left + right) * 0.5, support.y, width: right - left,
            depth: r * (0.7 + 0.145 * lift), opacity: opacity)
    }
    private func location(_ event: NSEvent) -> CGPoint {
        let p = convert(event.locationInWindow, from: nil)
        let sceneRect = trackingCamera ?? viewport
        let k = sceneRect.width / max(1, bounds.width)
        return CGPoint(x: sceneRect.minX + p.x * k, y: sceneRect.minY + p.y * k)
    }
    override func resetCursorRects() {
        super.resetCursorRects()
        if config?.live == true {
            for prop in [small, large] { addCursorRect(prop.frame, cursor: .openHand) }
            addCursorRect(pole.frame.insetBy(dx: -5, dy: 0), cursor: .openHand)
        }
    }
    override func rightMouseDown(with event: NSEvent) {
        guard config?.live == true, config?.playing == true else { return }
        calling = false; body?.lure = nil
        aim(at: location(event))
    }
    private func aim(at point: CGPoint) {
        aimingAt = point
        arc = body?.previewToss(to: point) ?? []
        displayScene()
    }
    override func rightMouseDragged(with event: NSEvent) {
        guard aimingAt != nil else { return }
        aim(at: location(event))
    }
    override func rightMouseUp(with event: NSEvent) {
        guard aimingAt != nil else { return }
        aimingAt = nil; arc = []
        body?.play(.toss, at: location(event))
        displayScene()
    }
    override func mouseDown(with event: NSEvent) {
        guard config?.live == true else { return }
        let p = location(event)
        if divider.insetBy(dx: -7, dy: -3).contains(p) {
            poleDrag = p.x - divider.minX
            movedPole = false
            NSCursor.closedHand.set()
        } else if let i = obstacles.indices.reversed().first(where: { obstacles[$0].insetBy(dx: -5, dy: -5).contains(p) }) {
            grab = (i, CGPoint(x: p.x - obstacles[i].minX, y: p.y - obstacles[i].minY))
            NSCursor.closedHand.set()
        } else if config?.playing == true {
            if event.clickCount >= 2 {
                calling = false; body?.lure = nil
                _ = body?.jump()
            } else {
                calling = true
                calledAt = body?.time ?? 0
                call(at: p)
            }
        }
    }
    /// A click attracts the actor temporarily. The player can lead it
    /// over several props and let go without writing a new resting place.
    private func call(at p: CGPoint) {
        body?.lure = CGPoint(
            x: max(viewport.minX, min(viewport.maxX, p.x)),
            y: max(yard.limits.minY, min(viewport.maxY, p.y)))
        leaveAt = (body?.time ?? 0) + 8
    }
    override func mouseDragged(with event: NSEvent) {
        if let offset = poleDrag {
            let x = max(40, min(viewport.maxX - 47, location(event).x - offset))
            movedPole = movedPole || abs(x - divider.minX) > 0.2
            divider.origin.x = x
            body?.observe(scene)
            displayScene()
            return
        }
        if calling { call(at: location(event)); return }
        guard let (i, offset) = grab else { return }
        let p = location(event), original = obstacles[i]
        let x = max(12, min(viewport.maxX - original.width - 12, p.x - offset.x))
        let y = max(6, min(viewport.maxY - 0.72 * yard.height - original.height, p.y - offset.y))
        obstacles[i].origin = CGPoint(x: x, y: y)
        body?.observe(scene)
        displayScene()
    }
    override func mouseUp(with event: NSEvent) {
        if calling { calling = false; leaveAt = (body?.time ?? 0) + 8 }
        if poleDrag != nil && !movedPole && config?.playing == true {
            if body?.play(.pole, at: location(event)) == false {
                body?.play(.toss, at: location(event))
            }
        }
        guard grab != nil || poleDrag != nil else { return }
        poleDrag = nil
        grab = nil
        window?.invalidateCursorRects(for: self)
        NSCursor.arrow.set()
    }
}
