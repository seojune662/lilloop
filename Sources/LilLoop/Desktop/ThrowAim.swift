import AppKit
import LoopCore

// 사용자 결정(2026-12-18): 미식축구 선수 위에 포인터를 올려 두면 점선 궤적이 켜진다. 끌어서
// 궤적을 조정하고, 놓으면 그 궤적대로 던진 뒤 스스로 주우러 간다. 실제 투구 동작과 스파이럴로.
//
// 아래는 구현하면서 정한 규칙이다(사용자가 정한 것은 아니다). 올려 두기 전에 바로 누르면 예전처럼
// 집어 든다. ⌘를 누른 채 누르면 궤적이 켜져 있어도 집어 든다. ⌥ + 드래그 조준(HandleView)은
// 따로 있는 기능이고, ⌥나 ⌘를 누르고 있는 동안에는 이 궤적이 켜지지 않는다.
//
// The simulation works out the pass and owns the ball (LoopCore/AimedThrow.swift).
// This file is the hand: where the pointer is, when it has rested long
// enough, and the dotted line that is drawn for it.

/// What the desktop remembers of the pointer between one look and the next.
/// None of it is saved.
@MainActor final class ThrowAim {
    /// How long the pointer rests on the passer before the ball comes up,
    /// how long after it has gone the ball is lowered again, and how long
    /// an aim nobody takes up is kept.
    static let dwell = 0.42, grace = 0.35, patience = 7.0
    /// A gap between an arm and the body can pass under a pointer that
    /// has not gone anywhere. Shorter than this is not leaving.
    static let slip = 0.12

    /// Since when the pointer has rested on the character.
    var rested: Double?
    /// The pointer came onto the character itself, or moved while on it.
    /// One that lies still while the character walks under it asks nothing.
    var invited = false
    /// Since when it has been off it again.
    var strayed: Double?
    /// Since when the ball has been up.
    var raised: Double?
    /// Where the button went down on an aim, in desktop points.
    var pressed: CGPoint?
    /// The pointer has left that place by more than a slip of the hand.
    var dragged = false
    /// This visit has had its aim. The pointer goes away and comes back
    /// for another, so that one left lying on him does not hold him there.
    var spent = false
    /// When the hand was last heard of: the panel saying where the pointer
    /// is, or a button seen to be down.
    var heard = -Double.infinity
    /// Whether the button is down. A check substitutes a scripted one.
    var buttonDown: @MainActor () -> Bool = { NSEvent.pressedMouseButtons & 1 != 0 }
    /// Where the pointer last was and when it last moved.
    private var seen = CGPoint.zero
    private var moved = -Double.infinity

    /// Whether the pointer moved a moment ago.
    func arrived(_ pointer: CGPoint, at now: Double) -> Bool {
        if pointer.distance(to: seen) > 1.5 {
            seen = pointer
            moved = now
        }
        return now - moved < 0.9
    }

    func forget() {
        rested = nil; strayed = nil; raised = nil; pressed = nil
        dragged = false; invited = false
    }
}

extension Director {
    /// The passer in play, when there is one to aim with.
    private var passer: FreePlay? {
        guard let free, free.body.aimsPasses, model.setup == nil, options.draggable, grip == nil else { return nil }
        return free
    }

    /// From the panel, many times a second: whether the pointer is on the
    /// character with no button down.
    func hover(_ over: Bool) {
        let aim = throwAim
        guard aim.pressed == nil else { return }
        guard let free = passer else {
            aim.forget()
            panel.holdsPointer = false
            self.free?.body.lowerAim()
            return
        }
        // Only a passer needs pointer samples in independent roaming.
        let now = CACurrentMediaTime()
        aim.heard = now
        let came = aim.arrived(interest.pointer(), at: now)
        if !free.body.isAiming {
            // Thrown, lowered by something else, or never raised.
            aim.raised = nil
            panel.holdsPointer = false
        }
        guard over else {
            let since = aim.strayed ?? now
            aim.strayed = since
            guard now - since > ThrowAim.slip else { return }
            aim.rested = nil
            aim.invited = false
            aim.spent = false
            if free.body.isAiming, !free.body.isThrowing, now - since > ThrowAim.grace { lower(free) }
            return
        }
        aim.strayed = nil
        if free.body.isAiming {
            // Nobody took it up.
            if let raised = aim.raised, now - raised > ThrowAim.patience, !free.body.isThrowing {
                lower(free)
                aim.spent = true
            }
            return
        }
        if came { aim.invited = true }
        guard aim.invited, !aim.spent else { return }
        // It waits where it is while the pointer stays. In the middle of
        // something else, the ball comes up as soon as that is over.
        let since = aim.rested ?? now
        aim.rested = since
        free.body.linger()
        // A modifier held means something else is wanted: ⌥ aims the other
        // way (HandleView), ⌘ picks him up.
        guard now - since >= ThrowAim.dwell, NSEvent.modifierFlags.isDisjoint(with: [.option, .command]),
            free.body.takeAim()
        else { return }
        aim.raised = now
        panel.holdsPointer = true
        animate()
    }

    private func lower(_ free: FreePlay) {
        free.body.lowerAim()
        throwAim.raised = nil; throwAim.strayed = nil; throwAim.rested = nil
        panel.holdsPointer = false
    }

    /// The button went down on the character. True when that takes hold of
    /// an aim, and is not for picking the character up.
    func beginThrow(at point: CGPoint) -> Bool {
        guard let free = passer, free.body.isAiming, !free.body.isThrowing else { return false }
        if NSEvent.modifierFlags.contains(.command) {
            lower(free)
            return false
        }
        throwAim.pressed = point
        throwAim.dragged = false
        throwAim.heard = CACurrentMediaTime()
        animate()
        return true
    }

    /// The pointer moved with the button down. True while it is aiming.
    func aimThrow(to point: CGPoint) -> Bool {
        let aim = throwAim
        guard let down = aim.pressed else { return false }
        guard let free = passer, free.body.isAiming else {
            aim.forget()
            panel.holdsPointer = false
            return true
        }
        if point.distance(to: down) >= 3.5 { aim.dragged = true }
        // Until it has gone somewhere the line stays as it was offered.
        free.body.aimPass(at: aim.dragged ? point : nil)
        return true
    }

    /// The button came up. True when that was an aim: the ball is thrown
    /// along the line as it stands.
    func endThrow(at point: CGPoint) -> Bool {
        let aim = throwAim
        guard aim.pressed != nil else { return false }
        _ = aimThrow(to: point)
        let thrown = passer?.body.letFly() ?? false
        aim.forget()
        aim.spent = true
        panel.holdsPointer = false
        if thrown { model.update { $0.interact(model.today) } }
        animate()
        return true
    }

    /// Every frame an aim is up. The hand that raised it can go without
    /// saying so: the panel stops looking when the character is hidden or
    /// may no longer be moved, and a button can come up unheard.
    private func tend(_ free: FreePlay) {
        let aim = throwAim
        guard free.body.isAiming, !free.body.isThrowing else { return }
        let now = CACurrentMediaTime()
        if aim.pressed != nil {
            if aim.buttonDown() {
                aim.heard = now
            } else if now - aim.heard > 0.4 {
                _ = endThrow(at: interest.pointer())
            }
        } else if now - aim.heard > 0.6 {
            lower(free)
        }
    }

    /// The dotted line for this frame. Its dots run slowly toward where
    /// the ball is going.
    func aimLine(for free: FreePlay, at time: Double, height: CGFloat) -> AimedThrow.Trajectory? {
        tend(free)
        guard free.body.isAiming else { return nil }
        let run = (time * 1.15).truncatingRemainder(dividingBy: 1)
        return free.body.passPreview(gap: max(11, height * 0.115), phase: CGFloat(run))
    }
}

/// The dotted line itself and the ring where the ball comes down. White
/// with a soft dark edge, so that it shows on any window.
@MainActor final class AimTrace {
    let layer = CALayer()
    private let dots = CAShapeLayer()
    private let ring = CAShapeLayer()
    private(set) var showing = false

    init() {
        layer.isHidden = true
        layer.opacity = 0
        for shape in [dots, ring] {
            shape.shadowColor = NSColor.black.cgColor
            shape.shadowOpacity = 0.55
            shape.shadowRadius = 1.6
            shape.shadowOffset = .zero
            layer.addSublayer(shape)
        }
        dots.fillColor = NSColor.white.withAlphaComponent(0.96).cgColor
        // A thin dark edge keeps a white dot on a white window.
        dots.strokeColor = NSColor.black.withAlphaComponent(0.42).cgColor
        dots.lineWidth = 0.75
        ring.fillColor = nil
        ring.strokeColor = NSColor.white.withAlphaComponent(0.96).cgColor
        ring.lineWidth = 1.5
    }

    /// `camera`: the panel's frame on the desktop. `height`: the character's.
    func show(_ line: AimedThrow.Trajectory?, in camera: CGRect, height: CGFloat) {
        guard let line, !line.dots.isEmpty else {
            if showing {
                showing = false
                fade(to: 0)
            }
            return
        }
        let size = min(3.1, max(1.9, height * 0.017))
        let path = CGMutablePath()
        let last = CGFloat(max(1, line.dots.count - 1))
        for (i, dot) in line.dots.enumerated() {
            // Smaller with distance, as a line going away from the hand.
            let r = size * (1 - 0.38 * CGFloat(i) / last)
            path.addEllipse(in: CGRect(x: dot.x - camera.minX - r, y: dot.y - camera.minY - r, width: 2 * r, height: 2 * r))
        }
        dots.path = path
        if let end = line.landing {
            let r = size * 2.3
            ring.path = CGPath(
                ellipseIn: CGRect(x: end.x - camera.minX - r, y: end.y - camera.minY - r * 0.55, width: 2 * r, height: r * 1.1),
                transform: nil)
        } else {
            ring.path = nil
        }
        if !showing {
            showing = true
            layer.isHidden = false
            fade(to: 1)
        }
    }

    private func fade(to value: Float) {
        let from = layer.presentation()?.opacity ?? layer.opacity
        let change = CABasicAnimation(keyPath: "opacity")
        change.fromValue = from
        change.toValue = value
        change.duration = value > 0 ? 0.16 : 0.22
        change.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.opacity = value
        layer.add(change, forKey: "fade")
    }
}
