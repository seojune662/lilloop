import Foundation
import ImageIO
import CoreGraphics
import LoopCore

package enum Felt: Int, CaseIterable, Sendable {
    case heart, sprout, star, book, shoe, tomato, bunny, ball, chat
}

package enum ArtFrame: Sendable, Hashable {
    case meadow, baby
    case portrait(Int), rest(Int), point(Int)
    case feeling(Int)
    case crawling(Int), idle(Int)
    case step(age: Int, frame: Int)
    case tease(Int)
    case felt(Felt)
    case family(Int)

    /// The body, rather than a reaching hand, stays centered during a stride.
    package var anchorX: CGFloat {
        switch self {
        case .crawling(let i):
            return [0.485, 0.468, 0.435, 0.462, 0.462, 0.463, 0.411, 0.448][i]
        case .step(let age, let frame):
            return age < 4 ? [0.46, 0.51, 0.46, 0.51][frame] : [0.47, 0.52, 0.47, 0.52][frame]
        default: return 0.5
        }
    }
}

/// Coordinates in the original photographic sprite sheets, measured from
/// the upper left. Cells have slightly different gutters and baselines.
package enum Art {
    // ImageIO decodes a sheet once, even when several different frames are
    // requested in one walk. NSCache handles concurrent lookups and eviction.
    private final class Sheets: @unchecked Sendable {
        private let cache = NSCache<NSString, CGImage>()
        let cuts = NSCache<NSString, CGImage>()
        private let collection =
            Bundle.main.url(forResource: "LilLoop_LoopArt", withExtension: "bundle")
            .flatMap(Bundle.init(url:)) ?? Bundle.module

        let rectangles: [String: [[Int]]]

        init() {
            cache.totalCostLimit = 65 * 1024 * 1024
            cuts.countLimit = 72
            cuts.totalCostLimit = 24 * 1024 * 1024
            let url = collection.url(forResource: "Frames", withExtension: "json", subdirectory: "Media")
            let data = url.flatMap { try? Data(contentsOf: $0) }
            rectangles = data.flatMap { try? JSONDecoder().decode([String: [[Int]]].self, from: $0) } ?? [:]
        }

        func image(_ name: String) -> CGImage? {
            if let image = cache.object(forKey: name as NSString) { return image }
            let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
            guard let url = collection.url(forResource: name, withExtension: "png", subdirectory: "Media"),
                let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                let image = CGImageSourceCreateImageAtIndex(source, 0, options)
            else { return nil }
            cache.setObject(image, forKey: name as NSString, cost: image.height * image.bytesPerRow)
            return image
        }
    }
    private static let sheets = Sheets()

    static func castPortraits() -> CGImage? { sheets.image("CastPortraits") }
    static func wildPortraits() -> CGImage? { sheets.image("WildPortraits") }
    static func coats(house: Bool) -> CGImage? { sheets.image(house ? "HouseCoats" : "ForestCoats") }
    static func coverts() -> CGImage? { sheets.image("Coverts") }
    static func fieldFabrics() -> CGImage? { sheets.image("FieldFabrics") }
    static func fieldPortraits() -> CGImage? { sheets.image("FieldPortraits") }
    static func workshopPortraits() -> CGImage? { sheets.image("WorkshopPortraits") }

    private static func slice(_ picture: ArtFrame) -> (String, CGRect?) {
        func grid(_ name: String, _ index: Int, _ xs: [Int], _ ys: [Int]) -> (String, CGRect) {
            let col = index % (xs.count - 1), row = index / (xs.count - 1)
            return (
                name,
                CGRect(
                    x: xs[col], y: ys[row], width: xs[col + 1] - xs[col],
                    height: ys[row + 1] - ys[row])
            )
        }
        switch picture {
        case .meadow: return ("Meadow", nil)
        case .baby, .portrait(0): return ("Baby", nil)
        case .portrait(let i): return grid("Ages", i - 1, [0, 350, 731, 1086], [0, 686, 1448])
        case .rest(let i): return grid("Rest", i - 1, [0, 350, 731, 1086], [0, 705, 1448])
        case .point(let i): return grid("Pointing", i - 1, [0, 365, 730, 1086], [0, 708, 1448])
        case .feeling(let i): return grid("Feelings", i, [0, 627, 1254], [0, 625, 1254])
        case .crawling(let i):
            let left = [8, 466, 910, 1344, 13, 454, 895, 1365][i]
            let right = [435, 876, 1339, 1768, 437, 878, 1365, 1763][i]
            let ground = [410, 406, 403, 409, 851, 851, 844, 852][i]
            return ("Crawling", CGRect(x: left, y: ground - 390, width: right - left, height: 396))
        case .idle(let i): return grid("Idle", i, [0, 444, 887, 1331, 1774], [0, 444, 887])
        case let .step(age, frame):
            let row = age - 1
            let ground = [
                [445, 441, 440, 439], [922, 921, 923, 923], [1421, 1419, 1422, 1420],
                [473, 475, 472, 471], [960, 959, 957, 957], [1441, 1439, 1439, 1438],
            ][row][frame]
            let span = [423, 436, 460, 466, 479, 478][row]
            let xs = age <= 3 ? [0, 315, 517, 862, 1086] : [0, 327, 535, 877, 1086]
            return (
                age <= 3 ? "Steps" : "Strides",
                CGRect(x: xs[frame], y: ground + 5 - span, width: xs[frame + 1] - xs[frame], height: span)
            )
        case .tease(let i): return grid("Tease", i - 4, [0, 532, 990, 1536], [0, 1024])
        case .felt(let felt):
            let xCuts = [[0, 424, 822, 1254], [0, 403, 836, 1254], [0, 436, 826, 1254]]
            return grid("Keepsakes", felt.rawValue, xCuts[felt.rawValue / 3], [0, 410, 822, 1254])
        case .family(let i): return grid("Family", i, [0, 627, 1254], [0, 627, 1254])
        }
    }

    private struct Cell {
        let file: String
        let index: Int
        init(_ file: String, _ index: Int) { self.file = file; self.index = index }
        var coordinates: [Int]? {
            guard let list = Art.sheets.rectangles[file], list.indices.contains(index),
                list[index].count == 5
            else { return nil }
            return list[index]
        }
    }

    private static func cell(_ picture: ArtFrame, look: Look) -> Cell? {
        guard look != .classic else { return nil }
        let id = look.id, number = String(format: "%02d", look.id + 1)
        let baby = Cell(id < 6 ? "MorningA" : "MorningB", id % 6)
        let moment = (look.prefersPlaySuit ? "Indoor" : "Play") + number, journey = "Journey" + number
        switch picture {
        case .felt, .meadow, .family: return nil
        case .baby, .portrait(0): return baby
        case .idle(let i):
            if look.prefersPlaySuit { return baby }
            if i == 1 || i == 2 { return Cell(moment, 2) }
            return i >= 5 ? Cell(moment, 0) : baby
        case .feeling(let i): return Cell(moment, [0, 1, 2, 3][i])
        case .crawling(let i): return Cell(moment, 8 + (i / 2) % 4)
        case .portrait(let i): return Cell("Sundays\(1+id/2)", (id % 2) * 6 + i - 1)
        case .step(let i, let frame): return Cell(journey, [6, 12, 18, 12][frame] + i - 1)
        case .point(let i): return Cell(journey, 24 + i - 1)
        case .rest(let i):
            if id == 8 || id == 11 { return Cell("Evening", (id == 8 ? 0 : 6) + i - 1) }
            return Cell("Quiet\(1+id/3)", (id % 3) * 6 + i - 1)
        case .tease(let i): return Cell("BanterAge\(i)", id)
        }
    }

    package static func anchorX(_ picture: ArtFrame, look: Look) -> CGFloat {
        guard let coords = cell(picture, look: look)?.coordinates else { return picture.anchorX }
        return CGFloat(coords[4]) / 1000
    }

    package static func image(_ picture: ArtFrame, look: Look = .classic) -> CGImage? {
        if let cell = cell(picture, look: look) {
            return cutout(cell)
        }
        if look != .classic {
            if picture == .meadow { return sheets.image("ReadingNook") }
            if case .family(let i) = picture {
                guard let full = sheets.image("Snapshots\(look.id/2+1)") else { return nil }
                let w = full.width / 4, h = full.height / 2
                return full.cropping(to: CGRect(x: w * i, y: h * (look.id % 2), width: w, height: h))
            }
        }
        let (file, crop) = slice(picture)
        guard let full = sheets.image(file) else { return nil }
        if let crop { return full.cropping(to: crop) }
        return full
    }
}

// A photographic pose combines the actual view (above, side or lifted)
// with a measured contact point. The camera never stretches a face or
// deforms a limb. Each gait phase is an independent photograph.
package struct Photograph: Sendable {
    package let image: CGImage
    package let rect: CGRect
    package let key: String
}

extension Art {
    private static func cutout(_ cell: Cell) -> CGImage? {
        guard let coords = cell.coordinates, let full = sheets.image(cell.file) else { return nil }
        let key = (cell.file + "#" + String(cell.index)) as NSString
        if let cached = sheets.cuts.object(forKey: key) { return cached }
        guard let image = full.cropping(to: CGRect(x: coords[0], y: coords[1], width: coords[2], height: coords[3]))
        else { return nil }
        sheets.cuts.setObject(image, forKey: key, cost: image.width * image.height * 4)
        return image
    }

    /// Fixed scale for an entire motion and registration at the torso/head
    /// keep a forward-reaching arm or foot from changing the person's size.
    package static func photo(_ pose: PortraitPose, look input: Look) -> Photograph? {
        let look: Look = input == .classic ? .first : input
        let id = look.id
        let suffix = String(format: "%02d", id + 1)
        let stage = pose.stage.id
        let phase = pose.tick / 6
        let baby = pose.stage == .baby
        func shot(_ base: ArtFrame) -> Cell? { cell(base, look: look) }
        func moment(_ i: Int) -> Cell { Cell((look.prefersPlaySuit ? "Indoor" : "Play") + suffix, i) }
        func grown(_ row: Int) -> Cell { Cell("Swing" + String(1 + id / 2), (id % 2 * 2 + row) * 6 + stage - 1) }
        func peek() -> Cell {
            if !baby { return Cell("Peek" + String(1 + id / 4), (id % 4) * 6 + stage - 1) }
            return look.prefersPlaySuit ? Cell("Glimpse", id) : Cell("Sunny", id == 6 && pose.glance != 0 ? 7 : id)
        }
        func build(_ c: Cell?, _ box: (CGFloat, CGFloat, CGFloat) -> CGRect) -> Photograph? {
            guard let c, let r = c.coordinates, let img = cutout(c) else { return nil }
            return Photograph(
                image: img, rect: box(CGFloat(r[2]), CGFloat(r[3]), CGFloat(r[4]) / 1000),
                key: c.file + "#" + String(c.index))
        }
        func standing(_ c: Cell?, size: CGFloat = 1, contact: CGFloat = 0, anchor: CGFloat? = nil) -> Photograph? {
            build(c) { w, h, a in
                let d = min(size, 1.11 * h / w)
                return CGRect(x: -(anchor ?? a) * d * w / h, y: -contact * d, width: d * w / h, height: d)
            }
        }
        if pose.view == .floor && pose.motion != .lift {
            let side = CGFloat(baby ? 1.06 : 0.74)
            let t = pose.motion == .travel ? phase : 1
            if pose.motion == .lookUp || pose.motion == .delighted || pose.motion == .smile {
                if let face = build(
                    peek(),
                    { w, h, _ in
                        let scale = side * (baby ? 0.94 : 0.98) / max(w, h)
                        return CGRect(x: -scale * w / 2, y: -scale * h / 2, width: scale * w, height: scale * h)
                    })
                {
                    return face
                }
            }
            func step(_ n: Int) -> Cell {
                baby ? moment(12 + n) : Cell("Above" + suffix, n * 6 + stage - 1)
            }
            let reference = (0..<4).compactMap { step($0).coordinates }
            let extent = CGFloat(reference.map { max($0[2], $0[3]) }.max() ?? 1)
            return build(step(t)) { w, h, _ in
                let scale = side / extent
                let dy = baby ? h * 0.5 : min(h * 0.55, extent * 0.39)
                return CGRect(x: -w * scale * 0.5, y: (dy - h) * scale, width: w * scale, height: h * scale)
            }
        }
        if pose.motion == .lift || pose.motion == .climb {
            if baby {
                let order = [4, 5, 4, 6, 4, 5, 4, 6]
                return standing(moment(order[pose.tick / 3]), size: 1.19, contact: 0.123)
            }
            return standing(grown(0), size: 1.03, contact: 0.03)
        }
        if pose.motion == .sit {
            return standing(baby ? moment(7) : grown(1), size: baby ? 1.06 : 0.80, contact: baby ? 0.316 : 0.36)
        }
        if pose.motion == .travel {
            if baby {
                return standing(moment(8 + phase), size: 0.74)
            }
            return standing(shot(.step(age: stage, frame: phase)))
        }
        if baby {
            switch pose.motion {
            case .reach: return standing(moment(3), anchor: 0.41)
            case .smile, .delighted, .balance: return standing(moment(1))
            case .sleepy: return standing(moment(2))
            case .still:
                if look.prefersPlaySuit { return standing(moment(pose.tick == 18 ? 2 : 0)) }
                if pose.tick == 18 { return standing(moment(2)) }
                return standing(pose.glance != 0 || pose.tick >= 12 ? moment(0) : shot(.baby))
            default: return standing(shot(.baby))
            }
        }
        switch pose.motion {
        case .reach: return standing(shot(.point(stage)))
        case .sleepy: return standing(shot(.rest(stage)))
        case .tease where pose.stage.isAdult: return standing(shot(.tease(stage)))
        case .still where pose.glance == 0 && pose.tick < 12: return standing(Cell("Journey" + suffix, stage - 1))
        default: return standing(shot(.portrait(stage)))
        }
    }
}
