import AppKit
import LoopCore
import LoopArt

extension ArtFrame {
    var pose: PortraitPose {
        func age(_ id: Int) -> Stage { Stage(rawValue: id) ?? .baby }
        return switch self {
        case .portrait(let id): PortraitPose(age(id))
        case .tease(let id): PortraitPose(age(id), .wall, .tease)
        case .point(let id): PortraitPose(age(id), .wall, .reach)
        case .rest(let id): PortraitPose(age(id), .wall, .sleepy)
        case .step(let id, let frame): PortraitPose(age(id), .wall, .travel, tick: frame * 6)
        case .feeling(let id): PortraitPose(.baby, .wall, [.smile, .delighted, .sleepy, .reach][id])
        case .crawling(let id): PortraitPose(.baby, .wall, .travel, tick: id * 3)
        case .idle(let id):
            PortraitPose(.baby, .wall, .still, tick: (1...2).contains(id) ? 18 : id, glance: id > 2 ? 3 : 0)
        default: PortraitPose()
        }
    }
}

@MainActor
enum Images {
    private static let cached: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.countLimit = 86
        cache.totalCostLimit = 36 * 1024 * 1024
        return cache
    }()

    static func get(_ picture: ArtFrame, look: Look = .classic) -> CGImage {
        let key = "\(look.id)-\(picture)" as NSString
        if let hit = cached.object(forKey: key) { return hit }
        guard let image = Art.image(picture, look: look) else {
            preconditionFailure("Missing bundled illustration: \(picture)")
        }
        cached.setObject(image, forKey: key, cost: image.height * image.bytesPerRow)
        return image
    }

    static func pose(stage: Stage, mood: Disposition, reaction: Reaction?) -> ArtFrame {
        if stage.isAdult && reaction?.mature == true { return .tease(stage.rawValue) }
        if stage != .baby && mood.isTired && reaction == nil { return .rest(stage.rawValue) }
        if stage != .baby { return .portrait(stage.rawValue) }
        switch reaction?.action {
        case .cuddle: return .feeling(0)
        case .goal, .pep, .hello, .play: return .feeling(1)
        case .tease: return .feeling(2)
        case nil: return mood.isTired ? .feeling(2) : .baby
        }
    }
}

extension NSScreen {
    var loopDisplayID: UInt32? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
