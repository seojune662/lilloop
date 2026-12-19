import AppKit
import QuartzCore
import LoopArt
import LoopCore

/// Keeps the figure on the desktop moving between the director's decisions.
/// The director says where the support is and which photograph applies; this
/// simulates the body on that support at display rate and bends the picture
/// to match. A new photograph is dissolved in over the old one while the
/// motion underneath carries straight on.
@MainActor
final class Liveliness: NSObject {
    /// What the director knows that a single frame does not show.
    struct Context {
        /// A hand is carrying the figure, from this panel or the main window.
        var held = false
        /// Drowsy, or the player is concentrating.
        var calm = false
        /// Reduced motion, or a personal photograph that must not be altered.
        var still = false
        /// Changes each time the player gets a response.
        var reactedAt = 0.0
        var response: Conversation?
    }
    var context: (() -> Context)?
    /// Films supply their own time so a rendered frame is repeatable.
    var clock: (() -> Double)?
    /// Share the panel's refresh clock with its position and physics.
    var drive: ((Double) -> Bool)?
    /// The body in flight after a throw.
    var toss: Toss?
    var flick = Flick()

    @MainActor private final class Role {
        let puppet = Puppet()
        var body: Physique
        var posture = Posture.still
        var mirrored = false
        var pose = PortraitPose()
        var height: CGFloat = 1
        var foot = CGPoint.zero
        var swapped = -100.0
        init(seed: UInt64) { body = Physique(seed: seed) }
    }
    private let lead = Role(seed: 0x51A7_E001)
    private let visitor = Role(seed: 0x51A7_E002)
    private weak var actor: CALayer?
    private weak var guest: CALayer?
    private weak var host: NSView?
    private var link: CADisplayLink?
    private var refreshedAt = 0.0

    // The outgoing photograph, kept where it was drawn until it has faded.
    private let ghost = CALayer()
    private let ghostPuppet = Puppet()
    private var ghostOffset = CGPoint.zero
    private var ghostMirrored = false
    private var fade: (start: Double, length: Double)?

    private var active = false
    private var stance = Stance.standing
    private var calm = false
    private var hidden = false
    private var cue: Physique.Cue?
    private var nextFidget = 0.0
    private var reacted = 0.0
    private var pending = [(at: Double, nudge: Physique.Nudge)]()
    private var eager = false
    /// Low Power Mode was on at the last frame.
    private var thrifty = false
    private var pointerWas: (point: CGPoint, time: Double)?
    private var brushed = 0.0

    var now: Double { clock?() ?? CACurrentMediaTime() }
    /// True while a simulated body is on screen.
    var isLively: Bool { active }
    #if DEBUG
    var changingPose: Bool { fade != nil && !ghost.isHidden }
    var refreshes = 0
    var paused: Bool { link?.isPaused ?? true }
    #endif

    func adopt(actor: CALayer, guest: CALayer, in host: NSView) {
        self.actor = actor
        self.guest = guest
        self.host = host
        ghost.isHidden = true
        ghost.actions = [
            "position": NSNull(), "bounds": NSNull(), "transform": NSNull(), "opacity": NSNull(), "hidden": NSNull(),
        ]
        ghost.addSublayer(ghostPuppet.root)
        host.layer?.insertSublayer(ghost, below: actor)
        let link = host.displayLink(target: self, selector: #selector(frame(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 60, preferred: 30)
        link.isPaused = true
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func run() {
        // An input event can ask an already running link to wake up.
        // Only a real display callback resets its watchdog in that case.
        if link?.isPaused == true { refreshedAt = CACurrentMediaTime() }
        link?.isPaused = false
    }
    func pause() { link?.isPaused = true }
    /// AppKit can suspend a view-backed link while an entirely transparent
    /// panel is ordered in or changes screens. Use the existing input pulse
    /// only while callbacks are missing. No second clock runs alongside it.
    func checkDisplayClock() {
        let t=CACurrentMediaTime()
        guard t-refreshedAt>(eager && !thrifty ? 0.042:0.083),link?.isPaused==false,
              let window=host?.window,window.isVisible,!window.isMiniaturized,
              window.alphaValue>0,window.isOnActiveSpace else {return}
        _=drive?(t)
    }

    func clear() {
        for role in [lead, visitor] {
            role.puppet.clear()
            role.puppet.root.removeFromSuperlayer()
        }
        ghostPuppet.clear()
        ghost.isHidden = true
        fade = nil; cue = nil; toss = nil
        pending.removeAll()
    }

    /// A carried infant is photographed in three attitudes. Flipping through
    /// them several times a second reads as a slideshow, so each is held
    /// for about half a second and the swing comes from the simulation.
    ///
    /// At rest the director flashes a second photograph for a sixth of a
    /// second. With a body that already moves, that reads as a glitch.
    func paced(_ pose: PortraitPose, on layer: CALayer) -> PortraitPose {
        guard layer === actor, active else { return pose }
        if pose.motion == .still, pose.tick == 18 {
            return PortraitPose(pose.stage, pose.view, .still, tick: 9, glance: pose.glance, yaw: pose.yaw)
        }
        guard pose.motion == .lift, pose.stage == .baby else { return pose }
        return PortraitPose(
            pose.stage, pose.view, .lift, tick: (Int(now / 0.52) % 8) * 3, glance: pose.glance, yaw: pose.yaw)
    }

    /// The director's own wobble is replaced by the simulated swing.
    func swings(_ layer: CALayer, _ pose: PortraitPose) -> Bool {
        layer === actor && active && pose.motion == .lift
    }

    /// Show `image` on `layer`. Call before the layer is moved, so the
    /// picture being replaced can stay where it is while it fades.
    func dress(
        _ layer: CALayer, in image: CGImage, box: CGRect, pose: PortraitPose, height: CGFloat, foot: CGPoint,
        mirrored: Bool, personal: Bool
    ) {
        let main = layer === actor
        let role = main ? lead : visitor
        if main { active = !(context?().still ?? false) && !personal }
        guard active else {
            if !role.puppet.isEmpty || role.puppet.root.superlayer != nil {
                role.puppet.clear()
                role.puppet.root.removeFromSuperlayer()
            }
            if main { ghost.isHidden = true; ghostPuppet.clear(); fade = nil }
            if layer.contents as AnyObject? !== image { layer.contents = image }
            return
        }
        if layer.contents != nil { layer.contents = nil }
        if role.puppet.root.superlayer !== layer { layer.addSublayer(role.puppet.root) }
        let time = now
        if main, let old = role.puppet.image, old !== image, !hidden {
            // Hand the picture being replaced to the ghost, as drawn.
            ghost.bounds = layer.bounds
            ghost.position = layer.position
            ghost.setAffineTransform(layer.affineTransform())
            ghost.shadowColor = layer.shadowColor
            ghost.shadowOpacity = layer.shadowOpacity
            ghost.shadowRadius = layer.shadowRadius
            ghost.shadowOffset = layer.shadowOffset
            ghostPuppet.show(old, size: role.puppet.size, anatomy: role.puppet.anatomy)
            ghostMirrored = role.mirrored
            ghostPuppet.bend(role.posture, mirrored: ghostMirrored)
            ghostOffset = CGPoint(x: layer.position.x - role.foot.x, y: layer.position.y - role.foot.y)
            if role.pose.motion == .sit || pose.motion == .sit {
                // A seated shot is anchored at the hips. Other shots are
                // anchored at the soles or grip. Keep the two silhouettes
                // in the same vertical span during the handover.
                let fit = min(1, box.height / max(1, layer.bounds.height))
                ghost.setAffineTransform(layer.affineTransform().scaledBy(x: fit, y: fit))
                ghostOffset = CGPoint(x: box.midX, y: box.maxY - layer.bounds.height * fit / 2)
            } else if role.pose.motion == .lift && pose.motion != .lift {
                // A lifted pose has a higher origin than a grounded one.
                // Keep its feet above the new contact during the dissolve.
                ghostOffset.y = max(ghostOffset.y, layer.bounds.height / 2)
            }
            ghost.opacity = 1
            ghost.isHidden = false
            fade = (time, dissolve(from: role.pose, to: pose, since: time - role.swapped))
            role.puppet.root.opacity = 0
            role.swapped = time
            shift(from: role.pose, to: pose)
        }
        role.puppet.show(image, size: box.size, anatomy: Anatomy(pose, box: box, height: height))
        role.mirrored = mirrored
        role.pose = pose
        role.height = height
        role.foot = foot
        if main, !ghost.isHidden {
            ghost.position = CGPoint(x: foot.x + ghostOffset.x, y: foot.y + ghostOffset.y)
        }
    }

    /// A stride is replaced within a few frames, so two sets of legs are
    /// never on screen long enough to be seen. An expression may arrive.
    private func dissolve(from old: PortraitPose, to new: PortraitPose, since last: Double) -> Double {
        if old.motion == .travel && new.motion == .travel { return max(0.035, min(0.07, last * 0.3)) }
        if old.motion == .lift || new.motion == .lift { return 0.09 }
        if (old.view == .floor) != (new.view == .floor) { return 0.12 }
        if old.motion == .travel || new.motion == .travel { return 0.11 }
        return max(0.08, min(0.20, last * 0.5))
    }

    /// Moving into another attitude takes a shift of weight. The body dips
    /// and sways through the change instead of being swapped where it stands.
    private func shift(from old: PortraitPose, to new: PortraitPose) {
        guard old.motion != new.motion || old.tick / 12 != new.tick / 12 || old.glance != new.glance,
            old.motion != .lift, new.motion != .lift, old.view == new.view, new.view != .floor
        else { return }
        let strides = old.motion == .travel && new.motion == .travel
        guard !strides, stance == .standing || stance == .seated else { return }
        let edge = old.motion == .travel || new.motion == .travel
        lead.body.nudge(.press(edge ? 0.30 : 0.16))
        lead.body.nudge(.sway((lead.mirrored ? -1 : 1) * (edge ? 0.22 : 0.12)))
    }

    /// The director drew a frame: the support is now at `foot`, in desktop points.
    func follow(
        foot: CGPoint, pose: PortraitPose, height: CGFloat, visibility: Float, airborne: Bool,
        guest visit: (foot: CGPoint, pose: PortraitPose, height: CGFloat)?
    ) {
        guard active else { return }
        let info = context?() ?? Context()
        let time = now
        let overhead = pose.view == .floor && pose.motion != .lift
        if overhead {
            stance = .overhead
        } else if pose.motion == .lift || (pose.motion == .sit && airborne) {
            stance = info.held ? .held : .airborne
        } else if pose.motion == .sit || pose.motion == .climb {
            stance = .seated
        } else {
            stance = .standing
        }
        calm = info.calm
        hidden = visibility < 0.5
        let next = Physique.Cue(
            anchor: foot, height: height, stance: stance, breaths: Physique.breaths(pose.stage),
            gait: pose.motion == .travel ? pose.tick : nil,
            attention: attention(to: foot, height: height, held: info.held || airborne), calm: calm, hidden: hidden)
        cue = next
        respond(to: info, at: time)
        lead.posture = lead.body.observe(next, at: time)
        if let visit {
            visitor.posture = visitor.body.observe(
                .init(
                    anchor: visit.foot, height: visit.height,
                    stance: visit.pose.view == .floor ? .overhead : .standing,
                    breaths: Physique.breaths(visit.pose.stage),
                    gait: visit.pose.motion == .travel ? visit.pose.tick : nil, hidden: hidden),
                at: time)
        }
        apply(at: time)
    }

    @objc private func frame(_ link: CADisplayLink) {
        #if DEBUG
        refreshes+=1
        #endif
        // Nothing is simulated or drawn while the panel cannot be seen.
        guard let window = host?.window, window.isVisible, window.occlusionState.contains(.visible) else { return }
        refreshedAt = CACurrentMediaTime()
        let rendering = drive?(clock?() ?? link.targetTimestamp) ?? false
        step()
        let busy = rendering || (active && lead.body.activity > 0.35) || fade != nil || toss != nil
        // 사용자 요청(2026-12-20, 배터리): 움직일 때도 초당 60장까지만 그린다.
        // Bodies, balls and games advance in fixed steps and are interpolated,
        // so 60 pictures a second move exactly like 120; every picture of a
        // photographed model is a GPU render, a read-back and an upload, so
        // half the pictures is about half the drawing energy. Low Power Mode
        // halves it once more.
        let saving = ProcessInfo.processInfo.isLowPowerModeEnabled
        if busy != eager || saving != thrifty {
            eager = busy
            thrifty = saving
            link.preferredFrameRateRange =
                switch (busy, saving) {
                case (true, false): CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
                case (true, true): CAFrameRateRange(minimum: 24, maximum: 30, preferred: 30)
                case (false, false): CAFrameRateRange(minimum: 20, maximum: 60, preferred: 30)
                case (false, true): CAFrameRateRange(minimum: 15, maximum: 30, preferred: 20)
                }
        }
    }

    /// One display frame: let the body carry on from where it was.
    func step() {
        guard active, cue != nil else { return }
        let time = now
        if let cue {
            // Attention keeps tracking the pointer while the director rests.
            lead.body.notice(
                attention(to: cue.anchor, height: cue.height, held: stance == .held || stance == .airborne))
            lead.posture = lead.body.settle(at: time)
        }
        if !visitor.puppet.isEmpty, guest?.isHidden == false { visitor.posture = visitor.body.settle(at: time) }
        brush(at: time)
        fidget(at: time)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        apply(at: time)
        CATransaction.commit()
    }

    private func apply(at time: Double) {
        lead.puppet.bend(lead.posture, mirrored: lead.mirrored)
        if !visitor.puppet.isEmpty { visitor.puppet.bend(visitor.posture, mirrored: visitor.mirrored) }
        guard let current = fade else {
            if lead.puppet.root.opacity != 1 { lead.puppet.root.opacity = 1 }
            return
        }
        let k = max(0, (time - current.start) / current.length)
        func ease(_ x: Double) -> Float { let t = min(1, max(0, x)); return Float(t * t * (3 - 2 * t)) }
        // The new picture is opaque before the old one starts to leave,
        // so the desktop never shows through the middle of the body.
        lead.puppet.root.opacity = ease(k / 0.62)
        ghost.opacity = 1 - ease((k - 0.42) / 0.58)
        ghostPuppet.bend(lead.posture, mirrored: ghostMirrored)
        if k >= 1 {
            fade = nil
            ghost.isHidden = true
            ghostPuppet.clear()
            lead.puppet.root.opacity = 1
        }
    }

    /// -1...1 toward a nearby pointer. A person notices what moves close by.
    private func attention(to foot: CGPoint, height: CGFloat, held: Bool) -> CGFloat {
        guard !held, clock == nil else { return 0 }
        let pointer = NSEvent.mouseLocation
        let dx = pointer.x - foot.x, dy = pointer.y - (foot.y + height * 0.6)
        let reach = height * 4
        let distance = hypot(dx, dy)
        guard distance < reach else { return 0 }
        let near = 1 - distance / reach
        return max(-1, min(1, dx / (height * 1.5))) * near * (2 - near)
    }

    func poke() {
        guard active else { return }
        lead.body.nudge(.press(0.55))
    }

    /// A pointer sweeping through the body pushes it aside, as a hand would.
    private func brush(at time: Double) {
        guard clock == nil, let cue, !hidden, stance == .standing || stance == .seated else {
            pointerWas = nil
            return
        }
        let pointer = NSEvent.mouseLocation
        defer { pointerWas = (pointer, time) }
        guard let was = pointerWas, time - was.time > 0.001, time - was.time < 0.1, time - brushed > 0.3
        else { return }
        let h = cue.height
        let body = CGRect(x: cue.anchor.x - h * 0.22, y: cue.anchor.y + h * 0.12, width: h * 0.44, height: h * 0.9)
        guard body.contains(pointer) else { return }
        let speed = (pointer.x - was.point.x) / CGFloat(time - was.time)
        guard abs(speed) > h * 4 else { return }
        brushed = time
        lead.body.nudge(.sway(max(-1.1, min(1.1, speed / (h * 14)))))
    }

    /// A response is acted out with the body, not only a different picture.
    private func respond(to info: Context, at time: Double) {
        guard info.reactedAt != reacted else { return }
        reacted = info.reactedAt
        guard let response = info.response, stance == .standing || stance == .seated else { return }
        switch response {
        case .play, .goal, .pep, .hello:
            for (i, speed) in [1.5, 1.25, 1.0].enumerated() {
                pending.append((time + 0.08 + Double(i) * 0.46, .hop(CGFloat(speed))))
            }
        case .cuddle:
            pending.append((time, .press(0.4)))
            pending.append((time + 0.35, .sway(0.45)))
            pending.append((time + 0.95, .sway(-0.35)))
        case .tease:
            pending.append((time, .sway(0.9)))
            pending.append((time + 0.28, .sway(-1.1)))
            pending.append((time + 0.56, .sway(0.7)))
        }
        nextFidget = time + 3.5
    }

    /// Nobody holds a pose for long. The intervals and kinds are irregular.
    private func fidget(at time: Double) {
        if !pending.isEmpty {
            let due = pending.filter { $0.at <= time }
            pending.removeAll { $0.at <= time }
            for item in due { lead.body.nudge(item.nudge) }
        }
        guard time >= nextFidget else { return }
        nextFidget = time + Double.random(in: 1.7...4.4) * (calm ? 2.6 : 1)
        guard !hidden, cue?.gait == nil, lead.body.activity < 0.6, toss == nil else { return }
        let stage = lead.pose.stage
        let side: CGFloat = Bool.random() ? 1 : -1
        switch stance {
        case .seated:
            lead.body.nudge(.kick(side * .random(in: 1.2...2.6)))
            if Bool.random() { lead.body.nudge(.sway(side * .random(in: 0.15...0.4))) }
        case .standing:
            let roll = Double.random(in: 0...1)
            let young = stage.rawValue <= Stage.child.rawValue
            if !calm && roll < (young ? 0.26 : 0.05) {
                lead.body.nudge(.hop(.random(in: young ? 0.9...1.35 : 0.5...0.8)))
            } else if roll < 0.7 {
                lead.body.nudge(.sway(side * .random(in: 0.3...0.75)))
            } else {
                lead.body.nudge(.press(.random(in: 0.18...0.34)))
            }
        case .overhead:
            lead.body.nudge(.press(.random(in: 0.05...0.12)))
        default: break
        }
    }
}
