import CoreGraphics
import Foundation
import ImageIO
import LoopCore

/// Each exposure has a measured silhouette and an optical centre. The atlas
/// uses pixel coordinates from the top left. A pose in the game uses body
/// lengths from a foot, a grip, or the pivot of the overhead camera.
package final class ActionPhotos: @unchecked Sendable {
    package static let shared = ActionPhotos()
    private let bundle: Bundle
    private let boxes: [String: [[Int]]]
    private let sheets = NSCache<NSString, CGImage>()
    private let cuts = NSCache<NSString, Exposure>()
    private let lock = NSLock()

    private init() {
        bundle =
            Bundle.main.url(forResource: "LilLoop_LoopArt", withExtension: "bundle")
            .flatMap(Bundle.init(url:)) ?? Bundle.module
        let url = bundle.url(forResource: "Atlas", withExtension: "json", subdirectory: "Media/Action")
        let data = url.flatMap { try? Data(contentsOf: $0) }
        boxes = data.flatMap { try? JSONDecoder().decode([String: [[Int]]].self, from: $0) } ?? [:]
        sheets.totalCostLimit = 26 * 1024 * 1024
        cuts.totalCostLimit = 30 * 1024 * 1024
    }

    package func sheet(_ key: String) -> CGImage? {
        if let cached = sheets.object(forKey: key as NSString) { return cached }
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        guard let url = bundle.url(forResource: key, withExtension: "png", subdirectory: "Media/Action"),
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, options)
        else { return nil }
        sheets.setObject(image, forKey: key as NSString, cost: image.bytesPerRow * image.height)
        return image
    }

    /// Copy only the subject into an RGBA surface. A CGImage crop on its own
    /// would retain an entire 6 MB atlas per tile in the character picker.
    final class Exposure: NSObject {
        let image: CGImage
        let alpha: Data
        let weight: CGFloat
        let center: CGPoint
        private let clearance: [CGFloat]
        var shape: CGFloat { CGFloat(image.width) / CGFloat(image.height) }

        init?(sheet: CGImage, box: [Int]) {
            guard box.count >= 7, (box.count - 7).isMultiple(of: 4), box[2] > 0, box[3] > 0, box[4] > 0
            else { return nil }
            let w = box[2], h = box[3]
            let rect = CGRect(x: box[0], y: box[1], width: w, height: h)
            guard CGRect(x: 0, y: 0, width: sheet.width, height: sheet.height).contains(rect),
                let crop = sheet.cropping(to: rect),
                let color = CGColorSpace(name: CGColorSpace.sRGB),
                let context = CGContext(
                    data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 4 * w,
                    space: color, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
                let bytes = context.data?.assumingMemoryBound(to: UInt8.self)
            else { return nil }
            let bounds = CGRect(x: 0, y: 0, width: w, height: h)
            if box.count > 7 {
                context.addRect(bounds)
                for i in stride(from: 7, to: box.count, by: 4) {
                    context.addRect(
                        CGRect(
                            x: box[i], y: h - box[i + 1] - box[i + 3],
                            width: box[i + 2], height: box[i + 3]))
                }
                context.clip(using: .evenOdd)
            }
            context.draw(crop, in: bounds)
            guard let result = context.makeImage() else { return nil }
            var mask = Data(count: w * h)
            mask.withUnsafeMutableBytes { (dest: UnsafeMutableRawBufferPointer) in
                for i in 0..<(w * h) { dest[i] = bytes[4 * i + 3] }
            }
            image = result
            alpha = mask
            // For every possible position of a left edge, cache the
            // lowest visible pixel to its right. This leaves a fox's
            // tail free to hang down while its paws rest on the wall.
            var bottom = h
            var edge = [CGFloat](repeating: 1, count: w)
            for x in (0..<w).reversed() {
                for dy in 0..<bottom where mask[(h - 1 - dy) * w + x] > 42 {
                    bottom = dy
                    break
                }
                edge[x] = CGFloat(bottom) / CGFloat(h)
            }
            clearance = edge
            weight = CGFloat(box[4])
            center = CGPoint(x: CGFloat(box[5]) / CGFloat(w), y: CGFloat(box[6]) / CGFloat(h))
        }

        func display(_ rect: CGRect) -> RenderedFigure {
            RenderedFigure(image: image, rect: rect, alpha: alpha)
        }

        func standing(_ height: CGFloat, x: CGFloat = 0, y: CGFloat = 0, axis: CGFloat? = nil) -> RenderedFigure {
            let w = height * shape
            return display(CGRect(x: x - (axis ?? center.x) * w, y: y, width: w, height: height))
        }

        func onRim(_ h: CGFloat, x: CGFloat, y: CGFloat = 0, axis: CGFloat? = nil, fromAir: Bool = false)
            -> RenderedFigure
        {
            let w = h * shape
            let left = x - (axis ?? center.x) * w
            let column = min(image.width - 1, max(0, Int(ceil(-left / w * CGFloat(image.width)))))
            let gap = min(0.15, max(0, y + h * clearance[column]))
            return display(
                CGRect(
                    x: left + (fromAir ? 0.30 : 0), y: y - gap + (fromAir ? 0.72 : 0),
                    width: w, height: h))
        }
    }

    func shot(_ base: String, _ i: Int) -> Exposure? {
        let key = "\(base)/\(i)" as NSString
        if let result = cuts.object(forKey: key) { return result }
        return lock.withLock {
            if let result = cuts.object(forKey: key) { return result }
            guard let cells = boxes[base], cells.indices.contains(i), let image = sheet(base),
                let result = Exposure(sheet: image, box: cells[i])
            else { return nil }
            cuts.setObject(result, forKey: key, cost: result.image.width * result.image.height * 5)
            return result
        }
    }

    package func prop(_ index: Int) -> CGImage? {
        shot("props", index)?.image
    }

    package func checkPhotos() -> Bool {
        for actor in DesktopActor.allCases where actor != .original && !actor.modeled {
            guard boxes[actor.rawValue]?.count == 16 else { return false }
            for index in 0..<16 where shot(actor.rawValue, index) == nil { return false }
            for row in 0..<4 where portrait(actor, row) == nil { return false }
        }
        for name in ["football-motion", "football-drive", "tabby-motion", "tuxedo-motion", "siamese-motion"] {
            for k in 0..<16 where shot(name, k) == nil { return false }
        }
        for (name, cast) in Self.studies {
            guard boxes[name]?.count == 4 * cast.count else { return false }
            for actor in cast {
                for row in 0..<4 where study(actor, row) == nil { return false }
            }
        }
        return (0..<10).allSatisfy { prop($0) != nil }
    }

    /// Prefetch once at selection. Keep PNG decoding off the first
    /// run-up and the moment a previously unseen pose catches the wall.
    package func prepare(_ actor: DesktopActor) {
        guard actor != .original && !actor.modeled else { return }
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            _ = shot(actor.rawValue, 11)
            if actor == .football || actor.isCat {
                _ = shot(actor.rawValue + "-motion", 0)
                if actor == .football { _ = shot("football-drive", 8) }
            } else {
                _ = study(actor, 0)
            }
        }
    }

    private static let portraits: [(String, [DesktopActor])] = [
        ("companions", [.tabby, .tuxedo, .siamese, .corgi]),
        ("wildlife", [.fox, .rabbit, .panda, .raccoon]),
        ("players", [.football, .astronaut, .robot]),
        ("rescue", [.knight, .ninja, .firefighter]),
        ("waterbirds", [.penguin, .chick, .mallard]),
        ("tropical", [.owl, .parrot, .puffin]),
    ]

    private func portrait(_ actor: DesktopActor, _ row: Int) -> Exposure? {
        for (name, cast) in Self.portraits {
            if let column = cast.firstIndex(of: actor) { return shot(name, row * cast.count + column) }
        }
        return nil
    }

    private static let studies: [(String, [DesktopActor])] = [
        ("agility", [.corgi, .rabbit]),
        ("clamber", [.fox, .raccoon, .panda]),
        ("mantle", [.astronaut, .robot, .firefighter]),
        ("pullup", [.knight, .ninja]),
        ("flight", [.owl, .puffin, .parrot]),
        ("flap", [.mallard, .chick, .penguin]),
    ]

    private func study(_ actor: DesktopActor, _ row: Int) -> Exposure? {
        for (name, cast) in Self.studies {
            if let column = cast.firstIndex(of: actor) { return shot(name, row * cast.count + column) }
        }
        return nil
    }
}

extension ActionPhotos {
    /// Side height, seated/portrait height and projected length from above.
    /// One unit is the height used by the jump solver. The length of a cat
    /// includes its tail. The width of a player includes shoulder padding.
    private struct Size {
        let side: CGFloat
        let portrait: CGFloat
        let overhead: CGFloat
        init(_ side: CGFloat, _ portrait: CGFloat, _ overhead: CGFloat) {
            self.side = side
            self.portrait = portrait
            self.overhead = overhead
        }
        init(_ actor: DesktopActor) {
            switch actor {
            case .tabby, .tuxedo, .siamese: self.init(0.67, 0.80, 1.36)
            case .corgi: self.init(0.70, 0.82, 1.16)
            case .raccoon, .fox: self.init(0.65, 0.81, 1.34)
            case .rabbit: self.init(0.64, 0.73, 0.92)
            case .panda: self.init(0.74, 0.82, 1.1)
            case .penguin: self.init(0.88, 0.88, 0.78)
            case .owl: self.init(0.73, 0.78, 0.88)
            case .chick: self.init(0.57, 0.57, 0.63)
            case .parrot: self.init(0.62, 0.76, 1.17)
            case .mallard: self.init(0.69, 0.73, 1.04)
            case .puffin: self.init(0.68, 0.72, 0.76)
            default: self.init(1, 1, 0.74)
            }
        }
    }

    // Locations measured inside each trimmed photograph, from top left.
    // The first pair is the palm/forepaw at first contact. The second
    // is the same part at full press. These anchors stay on the lip.
    private struct Contact {
        let catchPoint: CGPoint
        let pressPoint: CGPoint
        init(_ x: CGFloat, _ y: CGFloat, _ u: CGFloat, _ v: CGFloat) {
            catchPoint = CGPoint(x: x, y: y)
            pressPoint = CGPoint(x: u, y: v)
        }
        init(_ actor: DesktopActor) {
            switch actor {
            case .tabby: self.init(0.91, 0.176, 0.775, 0.451)
            case .tuxedo: self.init(0.93, 0.152, 0.812, 0.397)
            case .siamese: self.init(0.911, 0.149, 0.815, 0.431)
            case .corgi: self.init(0.90, 0.30, 0.745, 0.501)
            case .panda: self.init(0.888, 0.159, 0.70, 0.523)
            case .fox: self.init(0.902, 0.218, 0.73, 0.509)
            case .raccoon: self.init(0.902, 0.177, 0.719, 0.451)
            case .rabbit: self.init(0.899, 0.186, 0.82, 0.511)
            case .football: self.init(0.90, 0.139, 0.89, 0.495)
            case .astronaut: self.init(0.881, 0.043, 0.698, 0.443)
            case .robot: self.init(0.83, 0.04, 0.698, 0.456)
            case .knight: self.init(0.86, 0.057, 0.785, 0.39)
            case .ninja: self.init(0.846, 0.03, 0.674, 0.418)
            case .firefighter: self.init(0.822, 0.044, 0.657, 0.457)
            case .penguin: self.init(0.691, 0.788, 0.596, 0.934)
            case .chick: self.init(0.720, 0.867, 0.559, 0.947)
            case .mallard: self.init(0.642, 0.866, 0.477, 0.925)
            case .owl: self.init(0.847, 0.792, 0.688, 0.916)
            case .parrot: self.init(0.814, 0.654, 0.677, 0.871)
            case .puffin: self.init(0.705, 0.866, 0.541, 0.934)
            default: self.init(0.80, 0.19, 0.72, 0.45)
            }
        }
    }

    /// Individual, unwarped photographs. Keep successive strides at
    /// constant scale even when paws and elbows change the bounding box.
    func frame(_ actor: DesktopActor, _ pose: PortraitPose, jump: Bool) -> RenderedFigure? {
        guard actor != .original else { return nil }
        if actor.modeled {
            // The authored cast has no photographs. The same registered
            // pose is available to legacy course and inspection clients.
            return Studio.shared.draw(pose, actor: actor, jump: jump, pixels: 160)
        }
        let size = Size(actor)
        let name = actor.rawValue, tick = pose.tick
        let bird = actor.isBird
        let human = actor.wearsGear
        let cat = actor.isCat
        let player = actor == .football
        func photo(_ i: Int) -> Exposure? { shot(name, i) }
        func extra(_ i: Int) -> Exposure? { shot(name + "-motion", i) }
        if pose.view == .floor && pose.motion != .lift {
            let look = [.lookUp, .delighted, .smile, .tease].contains(pose.motion)
            let step = pose.motion == .travel && tick >= 12 ? 15 : 14
            guard let shot = look ? portrait(actor, 3) : photo(step) else { return nil }
            let h = size.overhead / max(1, shot.shape)
            let axis = human ? 0.5 : min(0.61, shot.center.y)
            return shot.standing(h, y: (axis - 1) * h, axis: 0.5)
        }
        if pose.motion == .travel {
            let index = tick / 6
            if player && !jump {
                return extra(index)?.standing(0.99)
            }
            if player && jump {
                // Follow the supporting leg through contact, toe-off
                // and recovery. Keep the ball tucked on the far side.
                switch tick / 3 {
                case 0: return photo(3)?.standing(0.92)
                case 1: return extra(4)?.standing(0.84)
                case 2: return photo(0)?.standing(0.91)
                case 3: return extra(7)?.standing(0.84, y: 0.065)
                case 4: return shot("football-drive", 1)?.standing(0.86, y: 0.035)
                case 5: return photo(1)?.standing(0.94)
                case 6: return shot("football-drive", 2)?.standing(0.90)
                default: return photo(2)?.standing(0.92)
                }
            }
            if cat && jump, let shot = extra(index) {
                return shot.standing([0.52, 0.63, 0.58, 0.60][index])
            }
            guard let shot = photo(index), let base = photo(11) else { return nil }
            if human { return shot.standing([0.94, 0.96, 0.94, 0.96][index]) }
            let ratio = sqrt(base.weight / shot.weight) * CGFloat(shot.image.height) / CGFloat(base.image.height)
            let h = min(1.54 / shot.shape, size.side * min(1.04, max(0.82, ratio)))
            return shot.standing(h)
        }
        if pose.motion == .lift && !jump {
            return photo(13)?.standing(human ? 0.85 : (bird ? size.portrait : 1.03))
        }
        if pose.motion == .climb || (pose.motion == .reach && jump && tick >= 15) {
            return climb(actor, tick: pose.motion == .climb ? tick : 0, fromAir: pose.motion == .reach)
        }
        if jump && (pose.motion == .lift || pose.motion == .reach) {
            let reach = pose.motion == .reach
            if reach && tick >= 8 && cat, let high = extra(4) {
                return high.standing(1.03)
            }
            if reach && tick >= 8 && player, let high = extra(8) {
                return high.standing(0.91)
            }
            if reach && tick >= 8 && !bird && !human {
                return study(actor, 0)?.standing(actor == .rabbit ? 0.98 : 1.04)
            }
            if !reach && cat {
                let n = [4, 5, 5, 6, 0, 5, 7, 7][tick / 3]
                let add = (4...6).contains(tick / 3)
                let cut = add ? extra(n) : photo(n)
                return cut?.standing([0.54, 0.88, 0.88, 0.69, 0.54, 0.62, 0.79, 0.82][tick / 3])
            }
            if !reach && player {
                switch tick {
                case 0...1: return photo(4)?.standing(0.82)
                case 2...5: return photo(5)?.standing(0.89)
                case 6...8: return shot("football-drive", 10)?.standing(0.74)
                case 9...13: return photo(6)?.standing(0.63)
                case 14...16: return shot("football-drive", 6)?.standing(0.61)
                case 17...19: return shot("football-drive", 7)?.standing(0.79)
                default: return photo(7)?.standing(0.85)
                }
            }
            if bird {
                // Keep enough room for a full downstroke and for braking
                // before extending the feet. Small birds take shorter beats.
                let i = reach ? min(5, tick * 6 / 15) : tick / 3
                let shot: Exposure?
                switch i {
                case 0: shot = photo(4)
                case 1: shot = photo(5)
                case 2: shot = study(actor, 0)
                case 3: shot = photo(6)
                case 4: shot = study(actor, 1)
                case 5: shot = study(actor, 2)
                case 6: shot = photo(7)
                default: shot = study(actor, 3)
                }
                guard let shot else { return nil }
                let h = size.side * [0.78, 1.15, 1.34, 1.11, 1.07, 0.88, 1.03, 1.15][i]
                return shot.standing(min(h, 1.09, 1.52 / shot.shape))
            }
            let phase = reach ? (tick < 3 ? 0 : 1) : (tick < 3 ? 0 : tick < 9 ? 1 : tick < 16 ? 2 : 3)
            guard let shot = photo(4 + phase) else { return nil }
            if human { return shot.standing([0.80, 0.90, 0.62, 0.87][phase]) }
            let h = size.side * [0.8, 1.27, 0.96, 1.12][phase]
            return shot.standing(min(h, 1.60 / shot.shape))
        }
        if pose.motion == .balance {
            return photo(11)?.standing(size.side)
        }
        if pose.motion == .sleepy && !human {
            guard let curled = portrait(actor, 2) else { return nil }
            return curled.standing(min(size.side * 0.85, 1.02 / curled.shape))
        }
        if pose.motion == .reach {
            return photo(8)?.standing(bird ? size.side : 0.97)
        }
        if pose.motion == .sit && human {
            // The sitting photograph is registered at the hips. Boots
            // hang below the ledge and remain part of the hit mask.
            return portrait(actor, 1)?.standing(0.82, y: -0.30)
        }
        let responding = [.delighted, .tease, .smile, .lookUp].contains(pose.motion)
        if responding { return portrait(actor, human ? 2 : 1)?.standing(size.portrait) }
        return portrait(actor, 0)?.standing(size.portrait)
    }

    private func climb(_ actor: DesktopActor, tick: Int, fromAir: Bool) -> RenderedFigure? {
        let size = Size(actor), key = actor.rawValue, mark = Contact(actor)
        func photo(_ i: Int) -> Exposure? { shot(key, i) }
        func extra(_ i: Int) -> Exposure? { shot(key + "-motion", i) }
        // Align the weight-bearing extremity rather than the centre of
        // the picture. The same exposure ends flight and starts the pull.
        func hand(_ exposure: Exposure?, _ point: CGPoint, depth: CGFloat, x: CGFloat = 0.04) -> RenderedFigure? {
            guard let exposure else { return nil }
            let h = (depth + 0.03) / (1 - point.y)
            return exposure.onRim(h, x: x, y: -depth, axis: point.x, fromAir: fromAir)
        }
        if actor.isBird {
            // The bird gains the full height during the flight. The last
            // wing stroke brakes it as the toes settle on the lip.
            if tick < 10 {
                if (3...5).contains(tick), let stop = study(actor, 3) {
                    return stop.standing(min(1.1 * size.side, 1.36 / stop.shape), x: 0.065)
                }
                let first = tick < 3
                guard let exposure = photo(first ? 8 : 9) else { return nil }
                let toes = first ? mark.catchPoint : mark.pressPoint
                let h = min(size.side * (first ? 1.1 : 0.88), 1.26 / exposure.shape)
                return exposure.onRim(h, x: 0.04, y: 0.03 - (1 - toes.y) * h, axis: toes.x)
            }
            if tick < 14 { return photo(10)?.standing(size.side * 0.72, x: 0.17) }
            if tick < 18 { return photo(4)?.standing(size.side * 0.81, x: 0.23) }
            return photo(11)?.standing(size.side, x: 0.32)
        }
        if actor.isCat {
            switch tick {
            case 0...3: return hand(extra(9), .init(x: 0.932, y: 0.28), depth: 0.72)
            case 4...5: return hand(photo(9), mark.pressPoint, depth: 0.53)
            case 6...8: return hand(extra(10), .init(x: 0.801, y: 0.438), depth: 0.455)
            case 9...11: return hand(extra(11), .init(x: 0.72, y: 0.578), depth: 0.34)
            case 12...14: return hand(extra(12), .init(x: 0.66, y: 0.62), depth: 0.292, x: 0.18)
            case 15...16: return extra(13)?.onRim(0.69, x: 0.14, y: -0.145)
            case 17...19: return extra(14)?.onRim(0.56, x: 0.26, y: -0.03)
            default: return extra(15)?.onRim(0.73, x: 0.32)
            }
        }
        if actor == .football {
            switch tick {
            case 0...3: return hand(shot("football-drive", 8), mark.catchPoint, depth: 0.72)
            case 4...5: return hand(extra(10), .init(x: 0.93, y: 0.469), depth: 0.383)
            case 6...8: return hand(photo(9), mark.pressPoint, depth: 0.374)
            case 9...10: return hand(extra(11), .init(x: 0.589, y: 0.584), depth: 0.33)
            case 11...12: return hand(extra(12), .init(x: 0.68, y: 0.675), depth: 0.22, x: 0.14)
            case 13...14: return extra(13)?.standing(0.65, x: 0.1, y: -0.025)
            case 15: return shot("football-drive", 14)?.standing(0.61, x: 0.17)
            case 16...17: return extra(14)?.standing(0.64, x: 0.21)
            case 18...20: return extra(15)?.standing(0.82, x: 0.28)
            default: return photo(11)?.standing(1, x: 0.32)
            }
        }
        if tick < 3 { return hand(photo(8), mark.catchPoint, depth: 0.72) }
        // Register these frames by the loaded joint. Height follows the
        // photographed bend in the legs rather than a vertical stretch.
        func bearing(_ row: Int, _ u: CGFloat, _ v: CGFloat, _ h: CGFloat, x: CGFloat = 0.04) -> RenderedFigure? {
            hand(study(actor, row), .init(x: u, y: v), depth: (1 - v) * h - 0.03, x: x)
        }
        if tick < 7 {
            if actor.wearsGear {
                if tick < 5 { return bearing(0, 0.84, 0.17, 0.89) }
                return bearing(1, 0.879, actor == .knight || actor == .ninja ? 0.48 : 0.41, 0.82)
            }
            switch actor {
            case .fox: return bearing(1, 0.89, 0.282, 0.92)
            case .raccoon: return bearing(1, 0.90, 0.269, 0.95)
            case .panda: return bearing(1, 0.882, 0.335, 0.90)
            default: return bearing(1, 0.844, 0.319, 0.94)
            }
        }
        if tick < 10 { return hand(photo(9), mark.pressPoint, depth: (1 - mark.pressPoint.y) * 0.85 - 0.03) }
        if tick < 13 {
            switch actor {
            case .fox: return bearing(2, 0.70, 0.527, 0.83)
            case .raccoon: return bearing(2, 0.670, 0.554, 0.81)
            case .panda: return bearing(2, 0.602, 0.570, 0.78)
            case .corgi: return bearing(2, 0.559, 0.586, 0.79)
            case .rabbit: return bearing(2, 0.631, 0.628, 0.74)
            case .ninja, .knight: return bearing(2, 0.755, 0.895, 0.61)
            case .astronaut: return bearing(2, 0.775, 0.65, 0.74)
            default: return bearing(2, 0.691, 0.647, 0.74)
            }
        }
        if tick < 16 {
            if actor.wearsGear { return bearing(3, 0.749, 0.911, 0.56, x: 0.15) }
            return study(actor, 3)?.onRim(actor == .panda ? 0.63 : 0.55, x: 0.15, y: -0.022)
        }
        if tick < 19 { return photo(10)?.onRim(actor.wearsGear ? 0.56 : 0.52, x: 0.22) }
        if tick < 21 { return photo(4)?.standing(actor.wearsGear ? 0.80 : size.side * 0.80, x: 0.28) }
        return photo(11)?.standing(size.side, x: 0.32)
    }
}
