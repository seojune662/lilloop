import CoreGraphics
import LoopArt
import LoopCore

/// The preview, movie and desktop use the same light and contact points.
/// Coordinates are in the frame's world, with positive Y pointing up.
struct FootShadow {
    struct Patch {
        let rect: CGRect
        let opacity: CGFloat
        let image: CGImage

        init(_ contact: GroundContact) {
            rect = contact.rect
            opacity = 1
            image = contact.image
        }

        init(_ x: CGFloat, _ y: CGFloat, width: CGFloat, depth: CGFloat, opacity: CGFloat) {
            rect = CGRect(x: x - width / 2, y: y - depth / 2, width: width, height: depth)
            self.opacity = opacity
            image = FootShadow.falloff
        }
    }

    /// The figure's own outline on the surface right behind it: how far
    /// below the figure it falls, how soft it is and how dark.
    struct Outline {
        let drop: CGFloat
        let blur: CGFloat
        let opacity: CGFloat

        /// A body held up by the pointer is nearer the viewer than one on
        /// its feet, so its shadow falls lower and spreads.
        init(height h: CGFloat, lifted: Bool = false) {
            drop = (lifted ? 0.09 : 0.034) * h
            blur = (lifted ? 0.08 : 0.043) * h
            opacity = lifted ? 0.22 : 0.3
        }
    }

    let cast: Patch
    let contact: Patch
    let outline: Outline?

    /// A reusable falloff avoids blurring a whole view or layer on every step.
    static let falloff: CGImage = {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(
            data: nil, width: 160, height: 160, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let colors = [1, 0.69, 0.18, 0].map {
            CGColor(srgbRed: 0.052, green: 0.035, blue: 0.03, alpha: $0)
        }
        let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: [0, 0.35, 0.73, 1])!
        let center = CGPoint(x: 80, y: 80)
        context.drawRadialGradient(
            gradient, startCenter: center, startRadius: 0,
            endCenter: center, endRadius: 80, options: [])
        return context.makeImage()!
    }()

    init?(_ frame: CompanionPanel.Frame, actor: DesktopActor, width: CGFloat, figure: RenderedFigure? = nil) {
        guard let pose = frame.figure, pose.view == .wall, frame.height > 0 else { return nil }
        let p = frame.foot, h = frame.height, sign: CGFloat = frame.flip ? -1 : 1
        let span = min(1.15, max(0.39, width / h * 0.88))
        if frame.page {
            // 사용자 피드백(2026-12-18): "그림자 때문에 입체감이 이상하다." 아래는 그에 대한 해석이다.
            // The desktop is seen from the side, and every window on it is
            // one upright sheet. A line of text or the edge of a button has
            // no depth for a shadow to lie across, and a patch on a line far
            // below a body in the air belongs to nothing. What holds anywhere
            // on that sheet is the shadow macOS gives its own windows: the
            // outline, a little lower, on the surface just behind. Under
            // each foot that same outline is the contact shadow.
            outline = Outline(height: h, lifted: pose.motion == .lift)
            cast = Patch(p.x, p.y, width: 0, depth: 0, opacity: 0)
            contact = cast
            return
        }
        outline = nil
        if let live = frame.live, live.grip > 0.37, frame.rim == nil {
            let x = p.x + live.hand.x * h, y = p.y + live.hand.y * h
            contact = Patch(x, y, width: 0.168 * h, depth: 0.053 * h, opacity: 0.42 * live.grip)
            cast = Patch(x, y, width: 0.24 * h, depth: 0.09 * h, opacity: 0.19 * live.grip)
        } else if pose.motion == .climb, let ledge = frame.rim {
            // First the tips of the paws, then the weight of the torso, then the feet.
            let phase = min(1, max(0, (frame.rimFade - 0.34) / 0.48))
            let t = phase * phase * (3 - 2 * phase)
            let x = p.x + sign * h * (0.04 + 0.28 * t)
            let space = max(0.10 * h, 2 * min(ledge.maxX - x, x - ledge.minX))
            let w = min(space, h * (0.14 + span * t))
            contact = Patch(x, ledge.maxY, width: w, depth: 0.067 * h, opacity: 0.57)
            cast = Patch(
                x + 0.07 * h, ledge.maxY, width: w + 0.14 * h,
                depth: (0.075 + 0.085 * t) * h, opacity: 0.26)
        } else {
            guard !frame.airborne || frame.shadowFloor != nil else { return nil }
            let floor = frame.shadowFloor ?? p.y
            let air = min(1.5, max(0, (p.y - floor) / h))
            let fade: CGFloat = frame.live != nil ? min(1, max(0, (1.34 - air) * 2.3)) : 1
            // Air increases the light source's apparent footprint. Lose
            // the dense, narrow occlusion as soon as the feet leave.
            let w = frame.airborne ? (actor.wearsGear || actor.isBird ? 0.55 : 1.0) : span
            if let figure, frame.live != nil, frame.rotation == 0 {
                let r = figure.rect
                let at = frame.visualFoot
                let box = CGRect(x: at.x + r.minX * h, y: at.y + r.minY * h + frame.lift,
                                 width: r.width * h, height: r.height * h)
                if let strip = figure.groundContact(in: box, floor: floor, height: h) {
                    contact = Patch(strip)
                } else {
                    contact = Patch(p.x, floor, width: 0, depth: 0, opacity: 0)
                }
            } else {
                contact = Patch(p.x, floor, width: w * h, depth: 0.075 * h, opacity: 0.55 * max(0, 1 - 6 * air))
            }
            cast = Patch(
                p.x + h * (0.115 + 0.19 * air), floor - 0.012 * h,
                width: (w + 0.35 + 0.28 * air) * h, depth: (0.165 + 0.16 * air) * h,
                opacity: 0.36 * fade / (1 + air * 1.65))
        }
    }
}
