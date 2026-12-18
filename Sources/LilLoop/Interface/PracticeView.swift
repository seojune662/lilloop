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
    var progress: (Double, Bool) -> Void
    func makeNSView(context: Context) -> PracticeStage { PracticeStage(frame: .zero) }
    func updateNSView(_ view: PracticeStage, context: Context) { view.update(self) }
    static func dismantleNSView(_ view: PracticeStage, coordinator: ()) { view.stop() }
}

@MainActor final class PracticeStage: NSView {
    private var link: CADisplayLink?
    private let background = CALayer()
    private let cast = CALayer(), contact = CALayer()
    private let small = CALayer(), large = CALayer()
    private let player = CALayer()
    private let marker = CALayer()
    private var calling = false
    private var calledAt = 0.0
    private var leaveAt = 0.0
    private var config: PracticeView?
    private var last = 0.0, position = 0.0, report = 0.0
    private var finished = false
    private var body: PlaySimulation?
    #if DEBUG
    /// The documentation window is deliberately non-key and occluded.
    /// Advance this real stage on the same physics clock for a repeatable shot.
    func showForInspection(at t: Double) {
        guard let config else { return }
        link?.isPaused = true
        if config.live {
            var simulation = PlaySimulation(
                in: scene, from: Course.start, actor: config.actor, stage: config.stage, seed: 1)
            simulation.isCurious = true
            for _ in 0..<Int((t * 120).rounded()) { simulation.advance(by: PlaySimulation.step) }
            body = simulation
        } else {
            position = t; config.progress(t, false)
        }
        displayScene()
    }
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
    private func camera(following sample: LiveSample) -> CGRect {
        let w = viewport.width / 1.7, h = viewport.height / 1.7
        let p = sample.foot, m = sample.motion, scale = sample.height
        let ahead = cos(m.heading) * min(0.55, m.speed * 0.21)
        let ideal = CGPoint(x: p.x + ahead * scale, y: p.y + (0.48 + min(0.119, max(-0.1, m.vertical * 0.052))) * scale)
        var point = ideal
        if let last = trackingCamera {
            if grab != nil { return last }
            let elapsed = max(0, min(0.1, m.seconds - lastCameraTime))
            point = CGPoint(x: last.midX, y: last.midY).interpolate(to: ideal, amount: 1 - exp(-10 * elapsed))
        }
        lastCameraTime = m.seconds
        // Soft camera lag stops at the envelope of the actor so feet and
        // ears do not get cropped on take-off or a sudden long fall.
        point.x = min(p.x + w * 0.26, max(p.x - w * 0.26, point.x))
        point.y = min(p.y + h * 0.399, max(p.y + 1.077 * scale - h / 2, point.y))
        let rect = CGRect(
            x: min(viewport.maxX - w, max(viewport.minX, point.x - w / 2)),
            y: min(viewport.maxY - h, max(viewport.minY, point.y - h / 2)), width: w, height: h)
        trackingCamera = rect
        return rect
    }
    private var grab: (Int, CGPoint)?
    private var viewport: CGRect { Course.viewport }
    private let yard = Playground(visible: CGRect(x: 0, y: 0, width: 760, height: 265), height: 90)
    private var scene: Terrain { Terrain(yard: yard, maps: [Landmarks(window: yard.visible, boxes: obstacles)]) }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        for l in [background, small, large, cast, contact, marker, player] {
            layer?.addSublayer(l)
            l.minificationFilter = .trilinear
            l.magnificationFilter = .linear
        }
        cast.contents = FootShadow.falloff
        contact.contents = FootShadow.falloff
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
        let link = displayLink(target: self, selector: #selector(frame(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 48, maximum: 120, preferred: 120)
        link.isPaused = true
        link.add(to: .main, forMode: .common)
        self.link = link
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func stop() { link?.invalidate(); link = nil; config = nil }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        link?.isPaused = window == nil || config?.playing != true
        last = 0
    }
    override func layout() { super.layout(); displayScene() }

    func update(_ state: PracticeView) {
        let old = config
        config = state
        let replace =
            old?.actor != state.actor || old?.course != state.course || old?.live != state.live
            || old?.reset != state.reset || old?.stage != state.stage || old?.look != state.look
        if replace || old?.close != state.close { trackingCamera = nil; cursorOrigin = nil }
        if replace {
            Kinetic.shared.prepare(state.actor, stage: state.stage, look: state.look)
            obstacles = [state.course.low, state.course.high]
            grab = nil; calling = false
            body =
                state.live
                ? PlaySimulation(
                    in: scene, from: Course.start, actor: state.actor, stage: state.stage,
                    seed: UInt64.random(in: .min ... .max)) : nil
            body?.isCurious = true
            CATransaction.begin(); CATransaction.setDisableActions(true)
            if state.live {
                let art = state.course.artwork()
                background.contents = art.0; small.contents = art.1; large.contents = art.2
            } else {
                background.contents = state.course.backdrop()
            }
            small.isHidden = !state.live; large.isHidden = !state.live
            CATransaction.commit()
            window?.invalidateCursorRects(for: self)
        }
        if replace || state.playing != old?.playing || !state.playing
            || (!state.live && abs(position - state.time) > 0.12)
        {
            last = 0; position = state.time; finished = false
        }
        link?.isPaused = !state.playing || window == nil
        if replace || !state.playing || old?.close != state.close { displayScene() }
    }
    @objc private func frame(_ link: CADisplayLink) {
        guard let window, window.occlusionState.contains(.visible) else {
            last = 0; return
        }
        render(at: link.targetTimestamp)
    }
    private func render(at now: Double) {
        guard let state = config, state.playing, !finished else { last = 0; return }
        let dt = last == 0 ? 0 : min(0.1, max(0, now - last))
        last = now
        if state.live {
            body?.advance(by: dt)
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
            camera = config.close ? self.camera(following: frame) : viewport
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
        guard let figure = CourseSprite(state, actor: config.actor, look: config.look, pixels: resolution) else {
            return
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        background.frame = project(viewport)
        marker.isHidden = body?.lure == nil
        if let sim = body, let p = sim.lure {
            marker.position = project(CGRect(origin: p, size: .zero)).origin
            let scale = 1 + 0.78 * exp(-9 * max(0, sim.time - calledAt))
            marker.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
            marker.opacity = calling ? 1 : Float(max(0, min(1, (leaveAt - sim.time) * 3)))
        }
        if config.live {
            small.frame = project(obstacles[0])
            large.frame = project(obstacles[1])
        }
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
            contact.frame = project(patch.contact.rect); contact.opacity = Float(patch.contact.opacity)
        }
        CATransaction.commit()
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
        }
    }
    override func mouseDown(with event: NSEvent) {
        guard config?.live == true else { return }
        let p = location(event)
        if let i = obstacles.indices.reversed().first(where: { obstacles[$0].insetBy(dx: -5, dy: -5).contains(p) }) {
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
        guard grab != nil else { return }
        grab = nil
        window?.invalidateCursorRects(for: self)
        NSCursor.arrow.set()
    }
}
