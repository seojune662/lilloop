import AppKit
import LoopCore
import LoopArt

/// A camera on local terrain. Hurdles, grips and feet use the same AppKit
/// coordinates and collision checks as real cards on the desktop.
enum Course: String, CaseIterable {
    case track = "운동장", harbor = "항구", woods = "숲길", desk = "책상", snow = "설원"

    static let viewport = CGRect(x: 0, y: -27, width: 760, height: 292)
    static let start = CGPoint(x: 96, y: 6)
    var low: CGRect {
        let h: CGFloat =
            switch self {
            case .track: 43
            case .harbor: 59
            case .woods: 40
            case .desk: 45
            case .snow: 63
            }
        return CGRect(x: 246, y: 6, width: 68, height: h)
    }
    var high: CGRect {
        let h: CGFloat =
            switch self {
            case .track: 120
            case .harbor: 142
            case .woods: 100
            case .desk: 134
            case .snow: 113
            }
        return CGRect(x: 560, y: 6, width: 118, height: h)
    }

    struct Run {
        let jump: ParkourMove
        let climb: ParkourMove
        var end: Double { climb.start + climb.duration }

        /// Smoothly follow the body through the change from feet to a
        /// hand anchor. Sample the path, so scrubbing backwards gives
        /// exactly the same framing as playback at any refresh rate.
        func camera(at time: Double, actor: DesktopActor, close: Bool) -> CGRect {
            let v = Course.viewport
            guard close else { return v }
            let w = v.width / 1.7, h = v.height / 1.7
            var focus = CGPoint.zero
            for i in -4...4 {
                let state = frame(time + Double(i) * 0.06, actor: actor)
                let p = state.visualFoot
                let weight = CGFloat(5 - abs(i)) / 25
                focus.x += (p.x + w * 0.095) * weight
                focus.y += (p.y + 48) * weight
            }
            let current = frame(time, actor: actor).visualFoot
            // Keep the tail and the downsweep of a wing in frame when
            // the camera looks ahead to a high wall.
            focus.y = max(current.y + 36, min(focus.y, current.y + (actor.isBird ? 53 : 64)))
            return CGRect(
                x: min(v.maxX - w, max(v.minX, focus.x - w / 2)),
                y: min(v.maxY - h, max(v.minY, focus.y - h / 2)), width: w, height: h)
        }

        func frame(_ time: Double, actor: DesktopActor, stage: Stage = .adult) -> CompanionPanel.Frame {
            let move = time < climb.start ? jump : climb
            var state = move.frame(at: time, stage: stage, actor: actor)
            if time < jump.start || time >= end {
                let motion: Motion
                if time < jump.start {
                    motion = time < jump.start - 0.13 ? .still : .balance
                } else {
                    motion = time < end + 0.9 ? .delighted : .still
                }
                state.figure = PortraitPose(stage, .wall, motion, tick: Int(time * 18))
                state.jump = false
            }
            return state
        }
    }

    func run() -> Run? {
        let yard = Playground(visible: CGRect(x: 0, y: 0, width: 760, height: 330), height: 100)
        let world = Terrain(yard: yard, maps: [Landmarks(window: yard.visible, boxes: [low, high])])
        // The shared scrubber time line must accommodate the longest tail.
        guard
            let first = world.obstacle(
                from: Self.start, support: nil, direction: 1, range: 320, extraLandingRoom: true),
            first.vault, first.landing == nil,
            let second = world.obstacle(from: first.end, support: nil, direction: 1, range: 320),
            !second.vault, second.obstacle.frame == high
        else { return nil }
        let jump = ParkourMove(first, from: Self.start, on: nil, in: yard, at: 0.36)
        let climb = ParkourMove(second, from: first.end, on: nil, in: yard, at: jump.start + jump.duration + 0.18)
        return Run(jump: jump, climb: climb)
    }

    private var plate: (String, Int) {
        switch self {
        case .track: ("track", 0)
        case .harbor: ("harbor", 1)
        case .woods: ("woods", 2)
        case .desk: ("desk", 3)
        case .snow: ("snow", 4)
        }
    }
    func artwork() -> (CGImage?, CGImage?, CGImage?) {
        let (name, index) = plate, art = ActionPhotos.shared
        return (art.sheet(name), art.prop(index), art.prop(index + 5))
    }

    /// The two cameras use the exact same props, at the collision rectangles.
    /// For desktop playback keep all surrounding pixels transparent.
    func backdrop(propsOnly: Bool = false) -> CGImage? {
        let v = Self.viewport, (file, index) = plate
        let library = ActionPhotos.shared
        guard let hurdle = library.prop(index), let wall = library.prop(index + 5),
            let c = CGContext(
                data: nil, width: Int(2 * v.width), height: Int(2 * v.height), bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        c.scaleBy(x: 2, y: 2)
        c.translateBy(x: 0, y: -v.minY)
        c.interpolationQuality = .high
        if !propsOnly {
            guard let image = library.sheet(file) else { return nil }
            c.draw(image, in: v)
        }
        // Broad oblique penumbra from the left-hand key light, plus tight
        // occlusion immediately underneath each object. No baked ground.
        func shade(_ rect: CGRect, blur: CGFloat, opacity: CGFloat) {
            c.saveGState()
            c.setShadow(
                offset: CGSize(width: v.width * 2, height: 0), blur: blur,
                color: CGColor(srgbRed: 0.08, green: 0.057, blue: 0.044, alpha: opacity))
            c.fillEllipse(in: rect.offsetBy(dx: -v.width, dy: 0))
            c.restoreGState()
        }
        for (prop, frame) in [(hurdle, low), (wall, high)] {
            let length = frame.height * 0.32
            shade(
                CGRect(x: frame.minX, y: 1, width: frame.width + length, height: 9),
                blur: 11, opacity: 0.32)
            if self == .track && frame == low {
                for x in [frame.minX + 4, frame.maxX - 4] {
                    shade(CGRect(x: x - 5, y: 4, width: 12, height: 4), blur: 2, opacity: 0.59)
                }
            } else {
                shade(
                    frame.insetBy(dx: -2, dy: 0).intersection(
                        CGRect(x: 0, y: 6, width: 760, height: 5)
                    ).offsetBy(dx: 0, dy: -2), blur: 4, opacity: 0.65)
            }
            c.draw(prop, in: frame)
        }
        return c.makeImage()
    }
}
