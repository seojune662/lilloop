import AppKit
import QuartzCore
import LoopArt
import LoopCore

/// Where the body's parts sit inside one photograph. Distances are points
/// in the layer that shows it, measured from its lower left corner.
struct Anatomy: Equatable {
    /// The point that stays put: feet, seat, or the hand that holds it.
    var pin = CGPoint.zero
    var neck: CGFloat = 0
    var chest: CGFloat = 0
    /// The person's standing height, the unit every `Posture` value uses.
    var unit: CGFloat = 1
    /// How much the chest widens with a full breath.
    var lungs: CGFloat = 0.020
    /// How far an impact compresses the body. An infant is mostly padding.
    var give: CGFloat = 1
    var overhead = false

    /// The measured photographs put the contact point at the origin of
    /// `box`. Proportions change with age: an infant is half head.
    init(_ pose: PortraitPose, box: CGRect, height: CGFloat) {
        unit = max(1, height)
        let baby = pose.stage == .baby
        give = [1, 0.85, 0.7, 0.55, 0.5, 0.5, 0.45][pose.stage.rawValue]
        overhead = pose.view == .floor && pose.motion != .lift
        let h = box.height
        if overhead {
            pin = CGPoint(x: box.width / 2, y: h / 2)
            neck = h; chest = h / 2
            return
        }
        let axis = pose.motion == .lift ? height * 0.49 : 0
        pin = CGPoint(x: -box.minX, y: min(h, max(0, -box.minY + axis)))
        // Fractions of the picture from its lower edge.
        let (throat, ribs): (CGFloat, CGFloat)
        switch pose.motion {
        case .lift, .climb: (throat, ribs) = baby ? (0.62, 0.50) : (0.80, 0.66)
        case .sit: (throat, ribs) = baby ? (0.58, 0.45) : (0.78, 0.62)
        case .travel where baby: (throat, ribs) = (1, 0.52)
        default:
            let standing: [(CGFloat, CGFloat)] = [
                (0.52, 0.36), (0.72, 0.58), (0.78, 0.64), (0.83, 0.69), (0.85, 0.71), (0.85, 0.71), (0.84, 0.70),
            ]
            (throat, ribs) = standing[pose.stage.rawValue]
        }
        neck = throat * h; chest = ribs * h
        lungs = baby ? 0.036 : 0.028
    }
    init() {}
}

/// One photograph cut into horizontal bands. Each band keeps its piece of
/// the picture and is sheared to follow a spine that bends, a chest that
/// fills, and legs that swing. Adjacent bands share an edge exactly, so the
/// picture stays whole. No pixel is invented and no face is redrawn.
@MainActor
final class Puppet {
    let root = CALayer()
    private var bands = [CALayer]()
    private(set) var image: CGImage?
    private(set) var size = CGSize.zero
    private(set) var anatomy = Anatomy()
    private var edges = [CGFloat]()
    private var last: (Posture, Bool)?
    static let count = 30

    init() {
        root.anchorPoint = .zero
        root.actions = Self.inert
    }
    private static let inert: [String: CAAction] = [
        "position": NSNull(), "bounds": NSNull(), "transform": NSNull(), "contents": NSNull(),
        "opacity": NSNull(), "contentsRect": NSNull(), "anchorPoint": NSNull(), "hidden": NSNull(),
    ]

    var isEmpty: Bool { image == nil }

    func clear() {
        image = nil
        size = .zero
        for band in bands { band.contents = nil }
        last = nil
    }

    /// Returns true when the picture itself changed.
    @discardableResult
    func show(_ picture: CGImage, size: CGSize, anatomy: Anatomy) -> Bool {
        let changed = image !== picture
        guard changed || size != self.size || anatomy != self.anatomy else { return false }
        if bands.isEmpty {
            for _ in 0..<Self.count {
                let band = CALayer()
                band.anchorPoint = .zero
                band.contentsGravity = .resize
                band.minificationFilter = .trilinear
                band.actions = Self.inert
                root.addSublayer(band)
                bands.append(band)
            }
        }
        image = picture
        self.size = size
        self.anatomy = anatomy
        root.bounds = CGRect(origin: .zero, size: size)
        let n = Self.count, h = size.height
        edges = (0...n).map { h * CGFloat($0) / CGFloat(n) }
        // A sliver of overlap hides the hairline a rounding error could open.
        let lap = min(1, h / CGFloat(n) * 0.4)
        for (i, band) in bands.enumerated() {
            let low = edges[i], high = min(h, edges[i + 1] + (i == n - 1 ? 0 : lap))
            if changed { band.contents = picture }
            band.bounds = CGRect(x: 0, y: 0, width: size.width, height: high - low)
            band.contentsRect = CGRect(x: 0, y: low / h, width: 1, height: (high - low) / h)
        }
        last = nil
        return changed
    }

    /// Sideways travel, lift and widening of one row of the picture.
    private func row(_ y: CGFloat, _ p: Posture, _ side: CGFloat) -> (dx: CGFloat, y: CGFloat, wide: CGFloat) {
        let a = anatomy, h = a.unit
        guard !a.overhead else { return (0, y, 1) }
        var dx: CGFloat = 0, lifted = y, wide: CGFloat = 1
        let above = y - a.pin.y
        if above >= 0 {
            let top = max(1, size.height - a.pin.y), u = above / top
            dx += h * side * (p.lean * (0.35 * u + 0.65 * u * u) + p.curl * sin(.pi * u) * 0.5)
        } else {
            // Whatever is under the support hangs and swings from the hip.
            let d = -above
            let free = min(1, d / max(1, h * 0.12))
            let weight = free * free * (3 - 2 * free)
            let angle = p.dangle * side * weight
            dx += sin(angle) * d
            lifted += d * (1 - cos(angle))
        }
        if y > a.neck { dx += p.nod * side * (y - a.neck) }
        // Ribs widen, and everything resting on them rides up.
        let spread = max(1, h * 0.15)
        let t = (y - a.chest) / spread
        wide += p.breath * a.lungs * exp(-t * t)
        let ride = min(1, max(0, (t + 1.2) / 2.4))
        lifted += p.breath * h * 0.014 * ride * ride * (3 - 2 * ride)
        return (dx, lifted, wide)
    }

    /// `mirrored` when the layer above draws this picture flipped.
    func bend(_ p: Posture, mirrored: Bool) {
        guard image != nil, !bands.isEmpty else { return }
        if let last, last.0 == p, last.1 == mirrored { return }
        last = (p, mirrored)
        let side: CGFloat = mirrored ? -1 : 1
        let a = anatomy
        // The whole figure turns and compresses about the point of support.
        var whole = CGAffineTransform(translationX: a.pin.x, y: a.pin.y + p.rise * a.unit)
        let squash = p.squash * a.give
        if a.overhead {
            let scale = 1 + 0.013 * (p.breath - 0.5) + squash * 0.5
            whole = whole.rotated(by: p.turn * side).scaledBy(x: scale, y: scale)
        } else {
            whole = whole.rotated(by: p.turn * side).scaledBy(x: 1 - squash * 0.5, y: 1 + squash)
        }
        whole = whole.translatedBy(x: -a.pin.x, y: -a.pin.y)
        root.setAffineTransform(whole)
        var low = row(edges[0], p, side)
        for (i, band) in bands.enumerated() {
            let high = row(edges[i + 1], p, side)
            let span = max(0.001, edges[i + 1] - edges[i])
            let wide = (low.wide + high.wide) / 2
            band.position = CGPoint(x: a.pin.x * (1 - wide) + low.dx, y: low.y)
            band.setAffineTransform(
                CGAffineTransform(a: wide, b: 0, c: (high.dx - low.dx) / span, d: (high.y - low.y) / span, tx: 0, ty: 0))
            low = high
        }
    }
}
