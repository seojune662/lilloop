import AppKit
import QuartzCore
import LoopArt
import LoopCore

/// Only a point on the current character silhouette accepts mouse-down.
/// Guests, shadows and transparent margins are click-through.
@MainActor
final class CompanionPanel: NSPanel {
    var look: Look = .classic
    var wardrobe = Preferences()
    var actor: DesktopActor = .original { didSet {if oldValue != actor {poseInFlight=nil}} }
    /// Which character received with a code has that body, if one has.
    var guest: String? { didSet { if oldValue != guest { poseInFlight = nil } } }
    private(set) var poseInFlight: LiveMotion?
    private(set) var miniature: RenderedFigure?
    private var visibleModel: Kinetic.Prepared?
    var photo: CGImage?
    var permitsDrag = true { didSet { if oldValue != permitsDrag { refreshInput() } } }
    var canAim: (() -> Bool)?
    var throwPath: ((CGPoint) -> [CGPoint])?
    var onToss: ((CGPoint?) -> Void)?
    var isAiming: Bool { canvas.aimFrom != nil }
    var onGrab: ((CGPoint) -> Void)?
    var onCarry: ((CGPoint) -> Void)?
    var onRelease: ((CGPoint, Int) -> Void)?
    var onMenu: ((NSEvent, NSView) -> Void)?
    var onMagnify: ((CGFloat, NSEvent.Phase) -> Void)?
    var onNear: ((Int) -> Void)?
    /// Whether the pointer is on the character with no button down, said
    /// again at every look. See ThrowAim.swift.
    var onHover: ((Bool) -> Void)?
    /// An aim is up: the pointer keeps hold of the character anywhere on
    /// its picture, while the pose under it changes.
    var holdsPointer = false
    var tracking: Bool { canvas.down }
    private var pointerTimer: Timer?
    private var lastGlance = 0
    private var current: Photograph?
    private var personalMask: ImageMask?
    private var previousPersonal: CGImage?
    private var masks = [String: ImageMask]()
    private var shown = false
    private(set) var characterBounds = CGRect.zero
    private var isPreview = false
    private let lip = CAShapeLayer()
    private let guide = CAShapeLayer()
    func clearPortrait() {
        photo = nil
        poseInFlight = nil
        miniature = nil
        scenery.contents = nil
        sprite.contents = nil
        toy.layer.isHidden = true
        life.clear()
        previousPersonal = nil; personalMask = nil; current = nil
        canvas.cancelAim()
        canvas.down = false
        stopListening()
    }
    private let canvas = HandleView()
    private let scenery = CALayer()
    private let sprite = CALayer()
    private let toy = PlayObjectLayer()
    private let trajectory = ThrowGuide()
    private let trace = AimTrace()
    private let contact = CAGradientLayer()
    private let cast = CALayer()
    private let occlusion = CALayer()
    private let companion = CALayer()
    private let companionContact = CAGradientLayer()
    private let ripple = CAShapeLayer()
    /// The simulated body that bends and breathes inside `sprite`.
    let life = Liveliness()

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 280, height: 200),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        title = "LIL LOOP · 데스크톱 캐릭터"
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isMovable = false
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [
            .canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .stationary, .ignoresCycle,
        ]
        animationBehavior = .none
        isExcludedFromWindowsMenu = true
        canvas.wantsLayer = true
        canvas.surface = self
        canvas.layer?.backgroundColor = NSColor.clear.cgColor
        contentView = canvas
        for layer in [scenery, cast, occlusion, guide, lip, contact, companionContact, companion, sprite, toy.layer, trajectory.layer, trace.layer, ripple] {
            canvas.layer?.addSublayer(layer)
        }
        for layer in [cast, occlusion] {
            layer.contents = FootShadow.falloff
            layer.isHidden = true
        }
        for layer in [contact, companionContact] {
            layer.type = .radial
            layer.startPoint = CGPoint(x: 0.5, y: 0.5)
            layer.endPoint = CGPoint(x: 1, y: 1)
            layer.colors = [NSColor.black.withAlphaComponent(0.32).cgColor, NSColor.clear.cgColor]
        }
        for layer in [sprite, companion] {
            layer.contentsGravity = .resizeAspect
            layer.minificationFilter = .trilinear
            layer.shadowColor = NSColor.black.cgColor
            layer.shadowOpacity = 0.18
            layer.shadowRadius = 2.5
            layer.shadowOffset = CGSize(width: 0, height: -1)
        }
        tint()
        ripple.lineWidth = 1.5
        for line in [guide, lip] {
            line.isHidden = true
            line.fillColor = nil
            line.lineCap = .round
            line.shadowRadius = 3
            line.shadowColor = NSColor.black.cgColor
            line.shadowOpacity = 0.24
            line.shadowOffset = CGSize(width: 0, height: -1)
        }
        guide.strokeColor = NSColor.white.withAlphaComponent(0.92).cgColor
        guide.lineWidth = 3
        lip.lineWidth = 1.5
        life.adopt(actor: sprite, guest: companion, in: canvas)
    }

    private func tint() {
        let accent = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? .systemBlue
        ripple.strokeColor = accent.cgColor
        ripple.fillColor = accent.withAlphaComponent(0.16).cgColor
        lip.strokeColor = accent.cgColor
    }

    struct Visitor {
        let picture: ArtFrame
        let x: CGFloat
        let height: CGFloat
        let flip: Bool
        let lift: CGFloat
        let visibility: Float
        var pose: PortraitPose? = nil
        var turn: CGFloat = 0
    }

    struct Frame {
        let picture: ArtFrame
        let foot: CGPoint
        let height: CGFloat
        var flip = false
        var lift: CGFloat = 0
        var phase: Double = 0
        var target: CGPoint?
        var visibility: Float = 1
        var guest: Visitor?
        var figure: PortraitPose?
        var rotation: CGFloat = 0
        var rim: CGRect?
        var rimX: CGFloat?
        var rimFade: CGFloat = 0
        var airborne = false
        var shadowFloor: CGFloat?
        var jump = false
        var preview = false
        var blendPose = false
        var course: DesktopCourse?
        var live: LiveMotion?
        var ball: LooseBall?
        /// The dotted line of a pass being aimed. See ThrowAim.swift.
        var aim: AimedThrow.Trajectory?
        var liveOffset = CGPoint.zero
        /// The footing is a mark on an upright page, as on the desktop, and
        /// not ground with depth.
        var page = false
        var visualFoot: CGPoint { CGPoint(x:foot.x+liveOffset.x,y:foot.y+liveOffset.y) }
    }

    func listen() {
        #if DEBUG
        if alphaValue == 0 { stopListening(); return }
        #endif
        shown = true
        life.run()
        if permitsDrag && pointerTimer == nil {
            let clock = Timer(
                timeInterval: 1 / 60.0, target: self, selector: #selector(checkPointer), userInfo: nil, repeats: true)
            clock.tolerance = 0.003
            RunLoop.main.add(clock, forMode: .common)
            pointerTimer = clock
        }
        refreshInput()
    }
    private func stopListening() {
        canvas.cancelAim()
        trajectory.layer.isHidden = true
        shown = false
        visibleModel = nil
        life.pause()
        pointerTimer?.invalidate()
        pointerTimer = nil
        ignoresMouseEvents = true
        lastGlance = 0
    }

    @objc private func checkPointer() {
        life.checkDisplayClock()
        refreshInput()
    }
    func refreshInput() {
        guard shown, permitsDrag, !isPreview, let host = canvas.layer, host.opacity > 0.44 else {
            if !ignoresMouseEvents { ignoresMouseEvents = true }
            if !permitsDrag { pointerTimer?.invalidate(); pointerTimer = nil }
            return
        }
        if tracking { if ignoresMouseEvents { ignoresMouseEvents = false }; return }
        let p = mouseLocationOutsideOfEventStream
        // Never redirect a drag that was started in the underlying application.
        let over = holds(p) && (NSEvent.pressedMouseButtons == 0 || !ignoresMouseEvents)
        if ignoresMouseEvents == over { ignoresMouseEvents = !over }
        onHover?(over && NSEvent.pressedMouseButtons == 0)
        let near = characterBounds.insetBy(dx: -25, dy: -24).contains(p)
        let glance = !near ? 0 : (p.x < characterBounds.midX ? -2 : 2)
        if glance != lastGlance {
            lastGlance = glance
            onNear?(glance)
        }
    }

    /// Whether a pointer here, in the panel's own points, is on the character.
    func holds(_ p: CGPoint) -> Bool {
        hitCharacter(p) || (holdsPointer && characterBounds.insetBy(dx: -4, dy: -4).contains(p))
    }
    /// The dotted line of an aimed pass is up.
    var showsAim: Bool { trace.showing }

    func hitCharacter(_ p: CGPoint) -> Bool {
        guard let host = canvas.layer, sprite.bounds.width > 0, sprite.bounds.height > 0,
            characterBounds.contains(p)
        else { return false }
        let local = sprite.convert(p, from: host)
        let u = local.x / sprite.bounds.width, v = local.y / sprite.bounds.height
        if let miniature { return miniature.opaque(u: u, v: v) }
        if let current, let mask = masks[current.key] { return mask.opaque(u, v) }
        if let personalMask { return personalMask.opaque(u, v) }
        return false
    }
    func screenPoint(u: CGFloat = 0.5, v: CGFloat = 0.6) -> CGPoint {
        let p = sprite.convert(CGPoint(x: sprite.bounds.width * u, y: sprite.bounds.height * v), to: canvas.layer)
        return CGPoint(x: frame.minX + p.x, y: frame.minY + p.y)
    }

    private func place(
        _ layer: CALayer, contact: CAGradientLayer, image picture: ArtFrame,
        foot: CGPoint, height: CGFloat, flip: Bool, lift: CGFloat,
        pose: PortraitPose, rotation angle: CGFloat = 0, jump: Bool = false, courseActor: DesktopActor? = nil,
        live: LiveMotion? = nil, scale: CGFloat = 2
    ) {
        let top = pose.view == .floor && pose.motion != .lift
        // A family guest and the photographic timeline keep their own identity.
        let role = courseActor ?? (isPreview ? .original : actor)
        let body = live.flatMap { _ in
            Kinetic.shared.load(
                role, stage: pose.stage, look: look, kit: wardrobe.attire(for: role),
                reusing: layer === sprite ? visibleModel : nil)
        }
        if layer === sprite { visibleModel = body }
        let dynamic = live.flatMap { m in
            body?.draw(m, view: pose.view, pixels: min(568, max(160, Int(ceil(height * scale)))))
        }
        let rig = dynamic ?? (layer === sprite && role != .original
            ? Studio.shared.draw(pose, actor: role, jump: jump, kit: wardrobe.attire(for: role)) : nil)
        let custom = layer === sprite && !top && rig == nil ? photo : nil
        let drawing = custom == nil && rig == nil ? Art.photo(life.paced(pose, on: layer), look: look) : nil
        let image = rig?.image ?? custom ?? drawing?.image ?? Images.get(picture, look: look)
        var box: CGRect
        if let r = rig?.rect ?? drawing?.rect {
            box = CGRect(x: r.minX * height, y: r.minY * height, width: r.width * height, height: r.height * height)
        } else {
            let ratio = CGFloat(image.width) / CGFloat(image.height)
            let h = height / max(1, ratio)
            box = CGRect(x: -h * ratio / 2, y: 0, width: h * ratio, height: h)
        }
        let reflect: CGFloat = !top && custom == nil && flip && dynamic == nil ? -1 : 1
        // Before the layer moves: the outgoing picture fades where it was.
        life.dress(
            layer, in: image, box: box, pose: pose, height: height, foot: foot, mirrored: reflect < 0,
            personal: custom != nil || rig != nil)
        layer.bounds = CGRect(origin: .zero, size: box.size)
        let axis = pose.motion == .lift ? height * 0.49 : 0
        // A simulated body swings by itself; it needs no scripted wobble.
        let angle = life.swings(layer, pose) ? 0 : angle
        let transform = CGAffineTransform(rotationAngle: angle).scaledBy(x: reflect, y: 1)
        let offset = CGPoint(x: box.midX, y: box.midY - axis).applying(transform)
        layer.position = CGPoint(x: foot.x + offset.x, y: foot.y + offset.y + axis + lift)
        layer.setAffineTransform(transform)
        layer.shadowOffset = top ? CGSize(width: 3, height: -4) : CGSize(width: 0, height: -1)
        layer.shadowOpacity = top ? 0.35 : (rig == nil ? 0.20 : 0.07)
        layer.shadowRadius = top ? 4 : 2.5
        contact.isHidden = top
        let radius = min(box.width * 0.47, height * 0.46)
        contact.opacity = pose.motion == .lift ? 0.32 : 1
        let low = pose.motion == .lift ? max(5, foot.y - height * 0.39) : foot.y
        contact.frame = CGRect(x: foot.x - radius, y: low - 5, width: radius * 2, height: 12)
        if layer === sprite {
            characterBounds = layer.frame
            current = drawing
            miniature = rig
            if rig != nil {
                previousPersonal = nil; personalMask = nil
            } else if drawing == nil {
                if previousPersonal !== image {
                    previousPersonal = image
                    personalMask = ImageMask(image)
                }
            } else if let drawing {
                if masks[drawing.key] == nil {
                    if masks.count > 110 { masks.removeAll(keepingCapacity: true) }
                    masks[drawing.key] = ImageMask(drawing.image)
                }
                previousPersonal = nil; personalMask = nil
            }
        }
    }

    private func outline(_ layer: CALayer, height: CGFloat, lifted: Bool) {
        let shade = FootShadow.Outline(height: height, lifted: lifted)
        layer.shadowOffset = CGSize(width: 0, height: -shade.drop)
        layer.shadowRadius = shade.blur
        layer.shadowOpacity = Float(shade.opacity)
    }

    func present(_ state: Frame, in field: Playground, scale: CGFloat) {
        let visible = field.visible
        let pose = state.figure ?? state.picture.pose
        poseInFlight = state.course == nil ? state.live:nil
        let top = pose.view == .floor && pose.motion != .lift
        let below: CGFloat = pose.motion == .climb ? 1 : (top ? 0.77 : (pose.motion == .lift || pose.motion == .sit ? 0.52 : 0.13))
        let drop = state.rim.map { max(0, state.foot.y - $0.maxY + 6) } ?? 0
        let ground = state.shadowFloor.map { state.foot.y - $0 + field.height * 0.2 } ?? 0
        let offset = max(field.height * below + 5, drop, ground)
        let space = state.rim != nil ? 1.5 : 0
        let size = CGSize(
            width: min(visible.width, ceil(max(282, field.height * (state.guest == nil ? 2.02 : 3.38)))),
            height: min(visible.height, ceil(field.height * (1.14 + space) + offset + 76)))
        let origin = CGPoint(
            x: round(max(visible.minX, min(state.foot.x - size.width / 2, visible.maxX - size.width))),
            y: round(max(visible.minY, min(state.foot.y - offset, visible.maxY - size.height))))
        var new = state.course?.bounds.integral ?? CGRect(origin: origin, size: size)
        if state.live != nil, state.course == nil {
            // Leave a runway around the actor. Updating the CALayer at subpixel
            // precision avoids WindowServer rounding at every footfall.
            var w = min(visible.width, ceil(max(440, field.height * 4.85)))
            var h = min(visible.height, ceil(max(390, field.height * 4.17)))
            let body = CGRect(
                x: state.foot.x - field.height * 1.14, y: state.foot.y - field.height * 1.41,
                width: field.height * 2.28, height: field.height * 2.84
            ).intersection(visible)
            // The landing line is drawn in this same panel, so the panel has to
            // take it in as well, as far as the actor's own room allows.
            var reach = body
            if let r = state.rim {
                let mark = CGRect(x: (state.rimX ?? state.foot.x) - 4, y: r.maxY - 4, width: 8, height: 8)
                let both = body.union(mark.intersection(visible))
                if both.width <= w && both.height <= h { reach = both }
            }
            // Keep the flight and its whole preview in the same coordinate
            // system. Grow in chunks during a throw and shrink once at rest.
            var props = CGRect.null
            func include(_ p: CGPoint, margin: CGFloat) {
                props = props.union(CGRect(origin: p, size: .zero).insetBy(dx: -margin, dy: -margin))
            }
            if let ball = state.ball, ball.opacity > 0 {
                include(ball.center, margin: 2 * ball.radius + 4)
            }
            if let anchor = state.live?.tether {
                include(CGPoint(x: state.foot.x + anchor.x * state.height,
                                y: state.foot.y + anchor.y * state.height), margin: 6)
            }
            if let target = canvas.aimTarget {
                include(target, margin: 10)
                for p in canvas.trajectory { include(p, margin: 6) }
            }
            if let aim = state.aim {
                // The line of a pass aimed by resting the pointer. See ThrowAim.swift.
                for p in aim.dots { include(p, margin: 6) }
                if let end = aim.landing { include(end, margin: 12) }
            }
            if !props.isNull {
                reach = reach.union(props.intersection(visible))
                let step = ceil(max(144, field.height * 1.5))
                func span(_ standard: CGFloat, _ needed: CGFloat, _ current: CGFloat, _ available: CGFloat) -> CGFloat {
                    let extra = ceil(max(0, needed - standard) / step) * step
                    return min(available, max(standard + extra, current))
                }
                w = span(w, reach.width, frame.width, visible.width)
                h = span(h, reach.height, frame.height, visible.height)
            }
            if frame.width == w && frame.height == h && visible.contains(frame) && frame.contains(reach) {
                new = frame
            } else {
                let x = max(reach.maxX - w, min(state.foot.x - w / 2, reach.minX))
                let y = max(reach.maxY - h, min(state.foot.y - h / 2, reach.minY))
                new = CGRect(
                    x: round(max(visible.minX, min(x, visible.maxX - w))),
                    y: round(max(visible.minY, min(y, visible.maxY - h))), width: w, height: h)
            }
        }
        if new != frame { setFrame(new, display: false) }
        let foot = CGPoint(x: state.visualFoot.x - new.minX, y: state.visualFoot.y - new.minY)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit(); refreshInput() }
        let blend = state.blendPose && isPreview
        let oldKey = current?.key
        isPreview = state.preview
        canvas.layer?.opacity = state.visibility
        toy.show(state.ball, in: new, pixels: scale)
        trajectory.show(canvas.trajectory, toward: canvas.aimTarget, in: new)
        trace.show(state.aim, in: new, height: state.height)
        if let course = state.course {
            scenery.contents = course.props
            scenery.frame = course.bounds.offsetBy(dx: -new.minX, dy: -new.minY)
        } else if scenery.contents != nil {
            scenery.contents = nil
        }
        place(
            sprite, contact: contact, image: state.picture, foot: foot, height: state.height, flip: state.flip,
            lift: state.lift, pose: pose, rotation: state.rotation, jump: state.jump, courseActor: state.course?.actor,
            live: state.live, scale:scale)
        if state.airborne { contact.isHidden = true }
        let shadowActor = state.course?.actor ?? actor
        // Only a course brings ground of its own. Everything else a side-on
        // figure stands on here is a mark on a window. See FootShadow.
        let onPage = state.course == nil && pose.view == .wall
        if onPage {
            contact.isHidden = true
            cast.isHidden = true
            occlusion.isHidden = true
            outline(sprite, height: state.height, lifted: pose.motion == .lift)
        } else if (state.live != nil || state.course != nil || state.jump || pose.motion == .climb || (miniature != nil && pose.motion != .lift)),
            let shade = FootShadow(state, actor: shadowActor, width: sprite.bounds.width, figure: miniature)
        {
            contact.isHidden = true
            cast.isHidden = false
            occlusion.isHidden = false
            cast.frame = shade.cast.rect.offsetBy(dx: -new.minX, dy: -new.minY)
            cast.opacity = Float(shade.cast.opacity)
            occlusion.contents = shade.contact.image
            occlusion.frame = shade.contact.rect.offsetBy(dx: -new.minX, dy: -new.minY)
            occlusion.opacity = Float(shade.contact.opacity)
        } else {
            cast.isHidden = true
            occlusion.isHidden = true
        }
        if blend && oldKey != current?.key {
            let fade = CATransition()
            fade.type = .fade
            fade.duration = 0.14
            sprite.add(fade, forKey: "visit")
        } else if !state.preview {
            sprite.removeAnimation(forKey: "visit")
        }
        guide.isHidden = state.rim == nil || state.course != nil
        lip.isHidden = guide.isHidden
        if let r = state.rim, !guide.isHidden {
            // `new` is the panel as placed; a rigged actor's is not at `origin`.
            let y = r.maxY - new.minY
            let half = min(77, state.height * 0.49)
            let x = state.rimX.map { $0 - new.minX } ?? foot.x
            let path = CGMutablePath()
            path.move(to: CGPoint(x: max(x - half, r.minX - new.minX), y: y))
            path.addLine(to: CGPoint(x: min(x + half, r.maxX - new.minX), y: y))
            guide.path = path; lip.path = path
            guide.opacity = state.preview ? Float((1 - state.phase) * 0.78) : Float(1 - state.rimFade)
            lip.opacity = state.preview ? Float((1 - state.phase) * 0.84) : Float(1 - state.rimFade)
        }
        companion.isHidden = state.guest == nil
        companionContact.isHidden = state.guest == nil
        if let guest = state.guest {
            companion.opacity = guest.visibility
            companionContact.opacity = guest.visibility
            let anchor = CGPoint(x: foot.x + guest.x, y: foot.y)
            place(
                companion, contact: companionContact, image: guest.picture, foot: anchor, height: guest.height,
                flip: guest.flip, lift: guest.lift, pose: guest.pose ?? guest.picture.pose, rotation: guest.turn)
            if onPage {
                companionContact.isHidden = true
                outline(companion, height: guest.height, lifted: (guest.pose ?? guest.picture.pose).motion == .lift)
            }
        }
        life.follow(
            foot: state.foot, pose: pose, height: state.height, visibility: state.visibility,
            airborne: state.airborne,
            guest: state.guest.map {
                (CGPoint(x: state.foot.x + $0.x, y: state.foot.y), $0.pose ?? $0.picture.pose, $0.height)
            })
        ripple.isHidden = state.target == nil
        if let target = state.target {
            let radius = 2 + state.phase * 7
            ripple.path = CGPath(
                ellipseIn: CGRect(
                    x: target.x - new.minX - radius, y: target.y - new.minY - radius,
                    width: 2 * radius, height: 2 * radius), transform: nil)
            ripple.opacity = Float(1 - state.phase)
        }
    }
}
