import AppKit
import LoopCore

// 사용자 요청(2026-12-18): "그리고 전부 다 실사처럼 만들어". 던지기 기능 바로 뒤에 온 말이라
// 던지는 장면 전체로 읽었다. 그 범위는 내 해석이다. 여기서는 날아가는 공을 맡는다: 손에 든
// 공과 같은 입체로, 같은 쪽에서 빛을 받는다.
//
// The ball in the hand is part of the character's model, and its shading is
// made with the model: turned over in the air it would show a dark side
// coming round. This paints the same ball, point by point, with the light
// kept where it is while the ball turns under it. The measures and the
// colours are those of `ball` in Artwork/Cast/Football.swift and of the
// light in Artwork/Kinetic.metal.

/// The loose football in the round, with the smear a fast ball leaves on
/// film. `PlayObjectLayer` shows it in place of the flat toy.
@MainActor final class FootballShot {
    private struct Key: Hashable {
        let turn, roll, pixels: Int
    }
    /// How finely the two turns are told apart. What is left of the turn
    /// in the plane of the screen is given to the layer.
    private static let turns = 48, rolls = 32
    private var made = [Key: CGImage]()
    private let smear = [CALayer(), CALayer()]
    private var before: (at: CGPoint, time: Double)?

    init() {
        for ghost in smear {
            ghost.isHidden = true
            ghost.minificationFilter = .trilinear
            ghost.magnificationFilter = .linear
        }
    }

    /// Nothing is loose: the next ball starts without a smear.
    func rest() {
        before = nil
        for ghost in smear where !ghost.isHidden { ghost.isHidden = true }
    }

    /// False when the picture cannot be made.
    func show(_ ball: LooseBall, on layer: CALayer, in camera: CGRect, scale: CGFloat, pixels: CGFloat) -> Bool {
        // Body lengths to points: the ball is `Ball.wide` of one to its side.
        let unit = ball.radius / Ball.wide
        let step = 2 * CGFloat.pi / CGFloat(Self.turns)
        let turn = Int((ball.angle / step).rounded())
        // A right hand's spiral turns clockwise for the one who threw it:
        // for the eye beside its path, the near side goes down.
        let around = Int((-ball.roll / (2 * .pi) * CGFloat(Self.rolls)).rounded())
        let key = Key(
            turn: ((turn % Self.turns) + Self.turns) % Self.turns, roll: ((around % Self.rolls) + Self.rolls) % Self.rolls,
            pixels: min(800, max(96, Int((unit * scale * pixels / 16).rounded(.up)) * 16)))
        let image: CGImage
        if let ready = made[key] {
            image = ready
        } else {
            guard
                let painted = Self.paint(
                    angle: CGFloat(key.turn) * step, roll: 2 * .pi * CGFloat(key.roll) / CGFloat(Self.rolls),
                    pixels: key.pixels)
            else { return false }
            if made.count > 900 { made.removeAll(keepingCapacity: true) }
            made[key] = painted
            image = painted
        }
        let left = ball.angle - CGFloat(turn) * step
        let side = 2 * Ball.reach * unit * scale
        layer.contents = image
        layer.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        layer.position = CGPoint(x: (ball.center.x - camera.minX) * scale, y: (ball.center.y - camera.minY) * scale)
        layer.opacity = Float(ball.opacity)
        layer.setAffineTransform(CGAffineTransform(rotationAngle: left))

        // What a shutter leaves of a fast ball: it is seen along the way
        // it came during the frame, fainter the further back.
        let now = CACurrentMediaTime()
        var trail = CGPoint.zero
        if let before, now - before.time > 0.004, now - before.time < 0.05 {
            let dt = CGFloat(now - before.time)
            trail = CGPoint(
                x: (ball.center.x - before.at.x) / dt * Self.shutter * scale,
                y: (ball.center.y - before.at.y) / dt * Self.shutter * scale)
        }
        before = (ball.center, now)
        let long = hypot(trail.x, trail.y)
        let shown = long > 0.3 * 2 * Ball.half * unit * scale && long < 4 * unit * scale
        for (i, ghost) in smear.enumerated() {
            if ghost.superlayer !== layer { layer.addSublayer(ghost) }
            if ghost.isHidden == shown { ghost.isHidden = !shown }
            guard shown else { continue }
            let back = CGFloat(i + 1) / CGFloat(smear.count)
            // In the layer's own turned frame.
            let x = -trail.x * back, y = -trail.y * back
            ghost.contents = image
            ghost.bounds = layer.bounds
            ghost.position = CGPoint(
                x: side / 2 + x * cos(left) + y * sin(left), y: side / 2 - x * sin(left) + y * cos(left))
            ghost.opacity = i == 0 ? 0.36 : 0.17
        }
        return true
    }

    /// How long the shutter is open, in seconds.
    private static let shutter: CGFloat = 1 / 90

    // MARK: The ball itself

    /// In body lengths, as the model has it.
    enum Ball {
        /// Half its length and half its width. `LooseBall.slender` is the
        /// one to the other: the ball bounces as the shape that is drawn.
        static let half: CGFloat = 0.083, wide: CGFloat = 0.05
        /// Half the side of its picture.
        static let reach: CGFloat = 0.092
        /// The white bands, from where to where along it.
        static let band: ClosedRange<CGFloat> = 0.046...0.058
        /// The lace along it and each of the stitches across it.
        static let lace: (long: CGFloat, across: CGFloat) = (0.029, 0.00225)
        static let stitch: (apart: CGFloat, long: CGFloat, across: CGFloat) = (0.0082, 0.0105, 0.0017)
    }

    /// The outline along its length: an arc on each side, meeting in a
    /// point. Its radius at `x` from the middle, and the arc's own radius.
    private static let arc = (Ball.half * Ball.half + Ball.wide * Ball.wide) / (2 * Ball.wide)
    private static func girth(_ x: CGFloat) -> CGFloat {
        max(0, (arc * arc - x * x).squareRoot() - (arc - Ball.wide))
    }

    private typealias Tone = (r: CGFloat, g: CGFloat, b: CGFloat)
    private static func ramp(_ stops: [(CGFloat, Tone)], _ t: CGFloat) -> Tone {
        guard let first = stops.first, let last = stops.last else { return (0, 0, 0) }
        if t <= first.0 { return first.1 }
        for (a, b) in zip(stops, stops.dropFirst()) where t <= b.0 {
            let f = (t - a.0) / (b.0 - a.0)
            return (a.1.r + f * (b.1.r - a.1.r), a.1.g + f * (b.1.g - a.1.g), a.1.b + f * (b.1.b - a.1.b))
        }
        return last.1
    }
    /// Leather and lace from the lit side to the side away from the light,
    /// as the model's own tones come out on the screen.
    private static let leather: [(CGFloat, Tone)] = [
        (0, (182, 101, 61)), (0.3, (170, 93, 56)), (0.5, (150, 81, 47)), (0.72, (112, 58, 33)), (1, (72, 34, 18)),
    ]
    private static let white: [(CGFloat, Tone)] = [
        (0, (255, 255, 249)), (0.5, (244, 241, 230)), (0.8, (208, 204, 192)), (1, (186, 181, 168)),
    ]

    /// One picture of the ball, its length `angle` round from level in the
    /// plane of the screen and turned `roll` about that length (the laces
    /// toward the eye at none), `pixels` to a body length.
    static func paint(angle: CGFloat, roll: CGFloat, pixels: Int) -> CGImage? {
        let per = CGFloat(pixels)
        let n = Int((2 * Ball.reach * per).rounded(.up))
        guard n > 2 else { return nil }
        var bytes = [UInt8](repeating: 0, count: n * n * 4)
        let c = cos(angle), s = sin(angle)
        // Where the light is, as for the figure: high, a little to the left and toward the eye.
        let sun = unit(-0.14, 0.92, 0.36)
        let key = unit(-0.29, 0.79, 0.56)
        let glint = unit(key.0, key.1, key.2 + 1)
        // Four looks to a pixel: an edge and a stitch are finer than one.
        let looks: [(CGFloat, CGFloat)] = [(0.375, 0.125), (0.875, 0.375), (0.125, 0.625), (0.625, 0.875)]
        for row in 0..<n {
            for column in 0..<n {
                var sum: Tone = (0, 0, 0)
                var cover: CGFloat = 0
                for look in looks {
                    let x = (CGFloat(column) + look.0) / per - Ball.reach
                    let y = Ball.reach - (CGFloat(row) + look.1) / per
                    // Along the ball and across it.
                    let u = x * c + y * s, v = -x * s + y * c
                    guard abs(u) < Ball.half else { continue }
                    let g = girth(u)
                    guard abs(v) < g else { continue }
                    let z = (g * g - v * v).squareRoot()
                    // The way the surface faces: out from the arc it is turned from.
                    let lean = u / arc, flat = (1 - lean * lean).squareRoot()
                    let across = flat * v / g, toward = flat * z / g
                    let nx = lean * c - across * s, ny = lean * s + across * c, nz = toward
                    let shade = 0.5 - 0.5 * (nx * sun.0 + ny * sun.1 + nz * sun.2)
                    let lit = 0.5 + (shade - 0.5) * 0.85
                    // How far round from the laces this point is, as a length on the skin.
                    let round = (atan2(v, z) - roll).remainder(dividingBy: 2 * .pi) * g
                    var tone: Tone
                    var gloss: CGFloat = 0.3
                    let far = abs(u)
                    let onLace = far <= Ball.lace.long && abs(round) <= Ball.lace.across
                    let nearest = (u / Ball.stitch.apart).rounded()
                    let onStitch =
                        abs(nearest) <= 3 && abs(u - nearest * Ball.stitch.apart) <= Ball.stitch.across
                        && abs(round) <= Ball.stitch.long
                    if onLace || onStitch {
                        tone = ramp(white, max(0, lit - 0.08))
                        gloss = 0.15
                    } else if Ball.band.contains(far) {
                        tone = ramp(white, lit)
                        gloss = 0.2
                    } else {
                        tone = ramp(leather, lit)
                    }
                    // The same live light the figure gets: a little more on
                    // what faces it, less underneath, and the shine of a
                    // surface that is not quite matte.
                    let facing = nx * key.0 + ny * key.1 + nz * key.2
                    let under = smooth(0.12, 0.96, -ny)
                    let live = 0.952 + 0.088 * facing + 0.048 * nz - 0.085 * under
                    let shine = pow(max(0, nx * glint.0 + ny * glint.1 + nz * glint.2), 10 + 86 * gloss)
                    let extra = 255 * gloss * (0.62 * shine + 0.10 * pow(max(0, 1 - nz), 4))
                    sum.r += min(255, tone.r * live + extra)
                    sum.g += min(255, tone.g * live + extra * 0.98)
                    sum.b += min(255, tone.b * live + extra * 0.95)
                    cover += 1
                }
                guard cover > 0 else { continue }
                let at = (row * n + column) * 4
                let share = 1 / CGFloat(looks.count)
                bytes[at] = UInt8(max(0, min(255, sum.r * share)))
                bytes[at + 1] = UInt8(max(0, min(255, sum.g * share)))
                bytes[at + 2] = UInt8(max(0, min(255, sum.b * share)))
                bytes[at + 3] = UInt8(max(0, min(255, 255 * cover * share)))
            }
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(
            width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider,
            decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    private static func unit(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat) -> (CGFloat, CGFloat, CGFloat) {
        let long = (x * x + y * y + z * z).squareRoot()
        return (x / long, y / long, z / long)
    }
    private static func smooth(_ a: CGFloat, _ b: CGFloat, _ x: CGFloat) -> CGFloat {
        let t = min(1, max(0, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }
}
