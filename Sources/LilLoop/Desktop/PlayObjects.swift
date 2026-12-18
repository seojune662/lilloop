import AppKit
import LoopCore

/// Loose objects use the same world coordinates as the character. They
/// never join its mouse mask, even if they move over a button in another app.
@MainActor final class PlayObjectLayer {
    let layer = CALayer()
    private let round = RoundShot()
    private let shot = FootballShot()
    init() {
        layer.isHidden = true
        layer.minificationFilter = .trilinear
        layer.magnificationFilter = .linear
        layer.shadowColor = NSColor.black.cgColor
        layer.shadowOpacity = 0.25
        layer.shadowOffset = CGSize(width: 0, height: -1)
        layer.shadowRadius = 1.5
    }
    /// `pixels`: device pixels to a point, for a ball that is painted to size.
    func show(_ ball: LooseBall?, in camera: CGRect, scale: CGFloat = 1, pixels: CGFloat = 2) {
        guard let ball, ball.radius.isFinite, ball.radius > 0, scale.isFinite, scale > 0,
            pixels.isFinite, pixels > 0, camera.minX.isFinite, camera.minY.isFinite,
            ball.center.x.isFinite, ball.center.y.isFinite, ball.angle.isFinite, ball.roll.isFinite,
            ball.opacity.isFinite
        else {
            layer.isHidden = true
            shot.rest()
            round.rest()
            return
        }
        layer.isHidden = false
        layer.contentsScale = pixels
        // The three balls turn about their own axes. The still-life props
        // keep their own relief and rotate with the simulated object's angle.
        if ball.toy == .football {
            round.rest()
            layer.isHidden = !shot.show(ball, on: layer, in: camera, scale: scale, pixels: pixels)
            return
        }
        shot.rest()
        if ball.toy == .tennis || ball.toy == .soccer {
            layer.isHidden = !round.show(ball, on: layer, in: camera, scale: scale, pixels: pixels)
            return
        }
        round.rest()
        let diameter = 2.18 * ball.radius * scale
        layer.contents = PlayToyArt.image(ball.toy)
        layer.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        layer.position = CGPoint(x: (ball.center.x - camera.minX) * scale, y: (ball.center.y - camera.minY) * scale)
        layer.opacity = Float(min(1, max(0, ball.opacity)))
        layer.setAffineTransform(CGAffineTransform(rotationAngle: ball.angle))
    }
}

/// A temporary curve during a drag. It is part of our non-activating
/// surface, never a desktop-wide mouse tracking view.
@MainActor final class ThrowGuide {
    let layer = CAShapeLayer()
    private let target = CAShapeLayer()
    init() {
        layer.isHidden = true
        layer.fillColor = nil
        layer.strokeColor = NSColor.white.cgColor
        layer.lineWidth = 3.2
        layer.lineCap = .round
        layer.lineDashPattern = [0.2, 9]
        layer.shadowColor = NSColor.black.cgColor
        layer.shadowOpacity = 0.75
        layer.shadowOffset = CGSize(width: 0, height: -1)
        layer.shadowRadius = 1.8
        target.strokeColor = NSColor.white.cgColor
        target.fillColor = NSColor.systemOrange.withAlphaComponent(0.80).cgColor
        target.lineWidth = 1.4
        target.path = CGPath(ellipseIn: CGRect(x: -5, y: -5, width: 10, height: 10), transform: nil)
        layer.addSublayer(target)
    }

    func show(_ path: [CGPoint], toward point: CGPoint?, in camera: CGRect, scale: CGFloat = 1) {
        func project(_ p: CGPoint) -> CGPoint {
            CGPoint(x: (p.x - camera.minX) * scale, y: (p.y - camera.minY) * scale)
        }
        guard let point, !path.isEmpty else {
            if !layer.isHidden { layer.isHidden = true; layer.path = nil }
            return
        }
        let line = CGMutablePath()
        line.addLines(between: path.map(project))
        layer.isHidden = false
        layer.path = line
        target.position = project(point)
    }
}
