import Foundation
import CoreGraphics
import LoopCore

/// Register static poses on the same pivot points as a running rig. The
/// home portrait, store tile and picked-up figure keep the selected kit.
extension Kinetic {
    func portrait(_ pose: PortraitPose, actor: DesktopActor, jump: Bool, pixels: Int, kit: SportsKit) -> RenderedFigure?
    {
        let phase = CGFloat(pose.tick) / 23
        var m = LiveMotion()
        m.seconds = phase
        m.gaze = CGFloat(pose.glance) * 0.21
        var pivot = CGPoint.zero
        let catchFrame = pose.motion == .reach && jump
        if pose.motion == .climb || catchFrame {
            let t = catchFrame ? 0 : phase
            // Reach ends on the same instant the climb starts. Secondary
            // motion such as a sash or antenna must carry through the catch.
            if !catchFrame { m.seconds = 1 + phase }
            func ease(_ progress: CGFloat) -> CGFloat {
                let x = min(1, max(0, progress))
                return x * x * (3 - 2 * x)
            }
            pivot.x = -0.30 + 0.62 * ease((t - 0.46) / 0.53)
            pivot.y = -0.72 + 0.72 * ease(t)
            m.hand = CGPoint(x: -pivot.x + 0.035, y: -pivot.y)
            m.grip = 1 - ease((t - 0.58) / 0.32)
            m.air = 1 - ease(t / 0.55)
            // One boot presses against the face at the start of the pull.
            m.stride = 0.75 + t * 1.26
            m.vertical = 1.2 * sin(t * .pi)
            m.gaze = 0.25 - 0.56 * t
            if catchFrame { pivot = .zero }
        } else {
            switch pose.motion {
            case .still: m.heading = actor.playsBall ? 1.68 : 1.22
            case .delighted, .smile:
                m.heading = 1.45; m.gaze = 0.55; m.touch = 0.85; m.touchAt = CGPoint(x: 0.25, y: 0.91)
            case .tease: m.heading = 0.8; m.lean = 0.36
            case .lookUp: m.gaze = 0.99
            case .travel:
                m.speed = jump ? 2.6 : 1.5; m.pace = 1; m.stride = phase; m.lean = jump ? 0.6 : 0.27
            case .lift:
                m.air = 1; m.vertical = jump ? 2.51 - phase * 5 : -0.12
                m.lean = jump ? 0.28 : -0.12; m.stride = phase; m.lead = cos(phase * .pi)
                m.gaze = jump ? 0.57 - phase : 0.4; m.heading = jump ? 0 : 0.48
                m.speed = jump ? 1.7 : 0.2
            case .sit: m.sit = 1
            case .sleepy: m.load = 0.41; m.tired = 1; m.gaze = -0.81
            case .balance: m.load = 0.23
            case .reach: m.touch = 1; m.touchAt = CGPoint(x: 0.37, y: 0.67)
            case .climb: break
            }
        }
        let view: SurfaceView = pose.motion == .lift ? .wall : pose.view
        guard let fig = draw(m, actor: actor, stage: .adult, view: view, pixels: pixels, kit: kit) else { return nil }
        if pose.motion == .lift && jump { pivot.y = -fig.rect.minY }
        return RenderedFigure(image: fig.image, rect: fig.rect.offsetBy(dx: pivot.x, dy: pivot.y), alpha: fig.alpha)
    }
}
