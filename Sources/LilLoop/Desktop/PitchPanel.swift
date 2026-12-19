import AppKit
import LoopArt
import LoopCore

/// 사용자 요청(2026-12-19): 미식축구·축구 선수의 동료들과 공, 조준선을 그리는 화면.
///
/// One transparent panel over the whole visible frame of the display. It
/// draws the teammates, the free ball and the dotted line of a pass
/// being aimed; the player's own character stays in CompanionPanel. It
/// takes the mouse only while the pointer is on a teammate's picture or on
/// the ball, never becomes key, and never takes over a drag that began in
/// another application.
@MainActor final class PitchPanel: NSPanel {
    struct Mate {
        let index: Int
        let foot: CGPoint
        /// What it stands on, or is over: the floor or the top of a window.
        let ground: CGFloat
        let height: CGFloat
        let figure: RenderedFigure?
        let lifted: Bool
        let opacity: Float
    }

    private let canvas = PitchView()
    private var bodies: [Int: (sprite: CALayer, contact: CAGradientLayer)] = [:]
    /// What each teammate looks like on screen now, for the mouse.
    private var hits: [Int: (frame: CGRect, figure: RenderedFigure)] = [:]
    private let toy = PlayObjectLayer()
    private let trace = AimTrace()
    private var ball: (center: CGPoint, radius: CGFloat)?

    /// The button went down here on teammate `Int?` (nil: on the ball).
    /// False: nothing to take hold of, the press is left alone.
    var onDown: ((CGPoint, Int?) -> Bool)?
    var onDrag: ((CGPoint) -> Void)?
    var onUp: ((CGPoint, Int) -> Void)?
    var onMenu: ((NSEvent, NSView) -> Void)?
    var tracking: Bool { canvas.down }
    /// The character menu's 끌어서 옮기기: off, the pointer passes through.
    var permitsDrag = true

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        title = "LIL LOOP · 동료"
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isMovable = false
        isFloatingPanel = true
        // One step above the character's own panel (.floating): a ball in
        // flight goes in front of it, not behind. Clicks are unaffected
        // wherever this panel lets the mouse through, which is everywhere
        // but on a teammate or the ball.
        level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        collectionBehavior = [
            .canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .stationary, .ignoresCycle,
        ]
        animationBehavior = .none
        isExcludedFromWindowsMenu = true
        canvas.wantsLayer = true
        canvas.surface = self
        canvas.layer?.backgroundColor = NSColor.clear.cgColor
        contentView = canvas
        canvas.layer?.addSublayer(toy.layer)
        canvas.layer?.addSublayer(trace.layer)
    }

    /// Over the display's visible frame, in front of other windows and of
    /// the character's own panel.
    func cover(_ visible: CGRect) {
        if frame != visible { setFrame(visible, display: false) }
        if !isVisible { orderFrontRegardless() }
    }

    func show(_ mates: [Mate], ball loose: LooseBall?, aim: AimedThrow.Trajectory?, height: CGFloat, scale: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let camera = frame
        var seen = Set<Int>()
        for mate in mates {
            seen.insert(mate.index)
            let parts = body(mate.index)
            guard let figure = mate.figure else {
                parts.sprite.isHidden = true
                parts.contact.isHidden = true
                hits[mate.index] = nil
                continue
            }
            let r = figure.rect
            let box = CGRect(x: r.minX * mate.height, y: r.minY * mate.height, width: r.width * mate.height, height: r.height * mate.height)
            parts.sprite.isHidden = false
            parts.sprite.contents = figure.image
            parts.sprite.contentsScale = scale
            parts.sprite.bounds = CGRect(origin: .zero, size: box.size)
            parts.sprite.position = CGPoint(x: mate.foot.x - camera.minX + box.midX, y: mate.foot.y - camera.minY + box.midY)
            parts.sprite.opacity = mate.opacity
            let shade = FootShadow.Outline(height: mate.height, lifted: mate.lifted)
            parts.sprite.shadowOffset = CGSize(width: 0, height: -shade.drop)
            parts.sprite.shadowRadius = shade.blur
            parts.sprite.shadowOpacity = Float(shade.opacity)
            // A soft patch where the feet are, on the floor or the window
            // top under them, fading as they leave it.
            let floor = mate.ground
            let up = max(0, mate.foot.y - floor)
            let radius = mate.height * 0.3 * max(0.4, 1 - up / (mate.height * 1.4))
            parts.contact.isHidden = mate.lifted && up > mate.height * 1.2
            parts.contact.opacity = mate.opacity * Float(max(0.25, 1 - up / (mate.height * 1.2)))
            parts.contact.frame = CGRect(x: mate.foot.x - camera.minX - radius, y: floor - camera.minY - 5, width: radius * 2, height: 12)
            hits[mate.index] = (parts.sprite.frame.offsetBy(dx: camera.minX, dy: camera.minY), figure)
        }
        for (i, parts) in bodies where !seen.contains(i) {
            parts.sprite.isHidden = true
            parts.contact.isHidden = true
            hits[i] = nil
        }
        toy.show(loose, in: camera, pixels: scale)
        ball = loose.map { ($0.center, $0.radius * ($0.toy == .football ? 1.3 : 1)) }
        trace.show(aim, in: camera, height: height)
    }

    func clear() {
        show([], ball: nil, aim: nil, height: 100, scale: backingScaleFactor)
    }

    private func body(_ i: Int) -> (sprite: CALayer, contact: CAGradientLayer) {
        if let made = bodies[i] { return made }
        let sprite = CALayer()
        sprite.contentsGravity = .resizeAspect
        sprite.minificationFilter = .trilinear
        sprite.shadowColor = NSColor.black.cgColor
        let contact = CAGradientLayer()
        contact.type = .radial
        contact.startPoint = CGPoint(x: 0.5, y: 0.5)
        contact.endPoint = CGPoint(x: 1, y: 1)
        contact.colors = [NSColor.black.withAlphaComponent(0.28).cgColor, NSColor.clear.cgColor]
        // Behind the ball and the aim line.
        canvas.layer?.insertSublayer(contact, at: 0)
        canvas.layer?.insertSublayer(sprite, below: toy.layer)
        bodies[i] = (sprite, contact)
        return (sprite, contact)
    }

    /// Which teammate's picture is under `p` (desktop points), if any.
    func mate(at p: CGPoint) -> Int? {
        for (i, hit) in hits where hit.frame.contains(p) {
            let u = Double((p.x - hit.frame.minX) / max(1, hit.frame.width))
            let v = Double((p.y - hit.frame.minY) / max(1, hit.frame.height))
            if hit.figure.opaque(u: u, v: v) { return i }
        }
        return nil
    }

    func onBall(_ p: CGPoint) -> Bool {
        guard let ball else { return false }
        // A little more than the ball: it is small and often moving.
        return p.distance(to: ball.center) <= ball.radius + 9
    }

    /// Take the mouse only over a teammate or the ball; called at every tick.
    func refreshInput() {
        guard isVisible, permitsDrag else {
            if !ignoresMouseEvents { ignoresMouseEvents = true }
            return
        }
        if tracking { if ignoresMouseEvents { ignoresMouseEvents = false }; return }
        let p = NSEvent.mouseLocation
        // Never redirect a drag that was started in the underlying application.
        let over = (mate(at: p) != nil || onBall(p)) && (NSEvent.pressedMouseButtons == 0 || !ignoresMouseEvents)
        if ignoresMouseEvents == over { ignoresMouseEvents = !over }
    }
}

/// The panel's content: the mouse on a teammate or the ball.
@MainActor final class PitchView: NSView {
    weak var surface: PitchPanel?
    var down = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        guard let surface else { return }
        let p = event.loopScreenPoint
        let who = surface.mate(at: p)
        guard who != nil || surface.onBall(p) else { return }
        down = surface.onDown?(p, who) ?? false
    }
    override func mouseDragged(with event: NSEvent) {
        guard down else { return }
        surface?.onDrag?(event.loopScreenPoint)
    }
    override func mouseUp(with event: NSEvent) {
        guard down else { return }
        down = false
        surface?.onUp?(event.loopScreenPoint, event.clickCount)
        surface?.refreshInput()
    }
    override func rightMouseDown(with event: NSEvent) {
        surface?.onMenu?(event, self)
    }
}
