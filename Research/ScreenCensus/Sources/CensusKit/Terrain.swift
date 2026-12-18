import CoreGraphics
import Foundation

/// A flat top something could stand, sit or run on.
public struct Ledge: Sendable, Equatable {
    /// The surface, in global points. Smaller is higher on the screen.
    public var y: CGFloat
    public var from: CGFloat
    public var to: CGFloat
    public var kind: Kind
    /// The element it is the top of, if any.
    public var item: Int?
    /// The line of writing it is the top of, if any.
    public var line: Int?
    /// How tall the thing under the surface is. A hairline is a beam to
    /// balance on; a button is a bench.
    public var body: CGFloat
    /// Clear space above before something else is drawn.
    public var headroom: CGFloat
    /// The bottom of a box, stood on from inside the box.
    public var inside = false
    public var length: CGFloat { to - from }
}

/// Something that stands on a ledge and is in the way of whoever runs
/// along it.
public struct Obstacle: Sendable, Equatable {
    /// Index of the ledge it stands on.
    public var floor: Int
    public var rect: CGRect
    public var kind: Kind
    public var item: Int?
    public var line: Int?
    /// How far its top is above the floor.
    public var rise: CGFloat
    /// Clear space between the floor and its underside. Small for a thing
    /// that stands on the floor; large for one to pass under.
    public var gap: CGFloat
    /// Clear floor before and after it, along the run.
    public var before: CGFloat
    public var after: CGFloat
}

/// The screen as a place: where one can stand, and what is in the way.
public struct Terrain: Sendable {
    public var ledges: [Ledge] = []
    public var obstacles: [Obstacle] = []

    public struct Options: Sendable {
        /// The shortest top that counts as a ledge.
        public var shortest: CGFloat = 10
        /// A floor must be at least this long to run along.
        public var track: CGFloat = 60
        /// How high above a floor things are still in the way of a runner.
        public var lane: CGFloat = 120
        /// A drawn box at least this tall is a place to stand in. A lower
        /// one is a solid thing, like the button it probably is.
        public var room: CGFloat = 48
        public init() {}
    }

    /// Whether the edge of this kind of thing is something one can see.
    static func solid(_ item: Item) -> Bool {
        if item.flags.contains(.covered) || item.flags.contains(.secure) || item.flags.contains(.windowControl) {
            return false
        }
        switch item.kind {
        case .button, .toggle, .link, .menu, .tab, .field, .slider, .knob, .progress, .image, .box, .mark, .separator,
            .rule, .window:
            return true
        case .table, .row, .cell, .group, .toolbar, .scrollbar:
            // A container counts only when its edge was found drawn.
            return item.flags.contains(.snapped)
        case .text, .heading, .other:
            return false
        }
    }

    public static func survey(_ census: Census, options: Options = Options()) -> Terrain {
        var terrain = Terrain()
        // A box found in the pixels that is too low or too narrow to stand
        // in is one solid thing, label and all.
        func block(_ item: Item) -> Bool {
            item.flags.contains(.inscribed)
                || item.kind == .box && (item.contact.height < options.room || item.contact.width < options.track)
        }
        let blocks = census.items.filter { solid($0) && block($0) }.map { $0.contact.insetBy(dx: -1, dy: -1) }
        // Things that take up room: leaves, and lines of writing.
        var masses = [(CGRect, Kind, Int?, Int?)]()
        for (index, item) in census.items.enumerated() where solid(item) {
            let rect = item.contact
            // What is drawn on a solid thing is part of it.
            if item.flags.contains(.visual), blocks.contains(where: { $0.contains(rect) && $0.area > rect.area * 1.2 }) {
                continue
            }
            let flat = rect.width >= rect.height
            if rect.width >= options.shortest, item.kind != .rule && item.kind != .separator || flat {
                let inset = min(4, rect.width * 0.1)
                terrain.ledges.append(
                    Ledge(
                        y: rect.minY, from: rect.minX + inset, to: rect.maxX - inset, kind: item.kind, item: index,
                        line: nil, body: rect.height, headroom: 0))
            }
            // A box can also be stood in, on its bottom edge.
            if item.kind == .box || item.kind == .window || item.kind.isContainer, !block(item),
                rect.width >= options.track, rect.height >= 24
            {
                terrain.ledges.append(
                    Ledge(
                        y: rect.maxY, from: rect.minX + 1, to: rect.maxX - 1, kind: item.kind, item: index, line: nil,
                        body: 0, headroom: rect.height, inside: true))
            }
            if block(item) || !item.kind.isContainer && item.kind != .window && item.kind != .box {
                masses.append((rect, item.kind, index, nil))
            }
        }
        for (index, line) in census.lines.enumerated()
        where !(census.items.indices.contains(line.owner) && census.items[line.owner].flags.contains(.covered)) {
            if blocks.contains(where: { $0.contains(line.rect) }) { continue }
            if line.rect.width >= options.shortest {
                terrain.ledges.append(
                    Ledge(
                        y: line.rect.minY, from: line.rect.minX, to: line.rect.maxX, kind: .text, item: line.owner,
                        line: index, body: line.rect.height, headroom: 0))
            }
            masses.append((line.rect, .text, line.owner, index))
        }

        // A top that runs under a window in front stops where that window
        // begins, and may go on at its far side.
        if !census.covers.isEmpty {
            var seen = [Ledge]()
            for ledge in terrain.ledges {
                var spans = [(ledge.from, ledge.to)]
                for cover in census.covers where cover.minY <= ledge.y && cover.maxY >= ledge.y {
                    spans = spans.flatMap { span -> [(CGFloat, CGFloat)] in
                        guard cover.maxX > span.0, cover.minX < span.1 else { return [span] }
                        var parts = [(CGFloat, CGFloat)]()
                        if cover.minX > span.0 { parts.append((span.0, cover.minX)) }
                        if cover.maxX < span.1 { parts.append((cover.maxX, span.1)) }
                        return parts
                    }
                }
                for span in spans where span.1 - span.0 >= options.shortest {
                    var piece = ledge
                    (piece.from, piece.to) = span
                    seen.append(piece)
                }
            }
            terrain.ledges = seen
        }

        // Room above each ledge.
        let top = census.window.minY
        for index in terrain.ledges.indices where !terrain.ledges[index].inside {
            let ledge = terrain.ledges[index]
            var room = ledge.y - top
            for (rect, _, item, line) in masses {
                guard rect.maxY <= ledge.y + 0.5, min(rect.maxX, ledge.to) - max(rect.minX, ledge.from) >= 4 else {
                    continue
                }
                if item == ledge.item && line == ledge.line { continue }
                room = min(room, ledge.y - rect.maxY)
            }
            terrain.ledges[index].headroom = max(0, room)
        }

        // What is in the way on each floor. A thing belongs to the nearest
        // floor under it that it mostly lies over.
        var standing = [Int: [Obstacle]]()
        for (rect, kind, item, line) in masses {
            var best: (CGFloat, Int)?
            for (index, floor) in terrain.ledges.enumerated() where floor.length >= options.track {
                if floor.item == item && floor.line == line && !floor.inside { continue }
                let gap = floor.y - rect.maxY
                let over = min(rect.maxX, floor.to) - max(rect.minX, floor.from)
                guard gap >= -1, floor.y - rect.minY <= options.lane, over >= min(rect.width * 0.5, 20) else { continue }
                if gap < (best?.0 ?? .infinity) { best = (gap, index) }
            }
            guard let (gap, floor) = best else { continue }
            let rise = terrain.ledges[floor].y - rect.minY
            guard rise >= 4 else { continue }
            // Held up with something else standing under it: nobody passes
            // beneath, and whoever goes over meets the lower thing first.
            let level = terrain.ledges[floor].y
            if gap > 4,
                masses.contains(where: { other in
                    // Something with height of its own, not the floor.
                    other.0.minY >= rect.maxY - 1 && other.0.maxY <= level + 1 && other.0.minY <= level - 4
                        && min(other.0.maxX, rect.maxX) - max(other.0.minX, rect.minX) >= 4
                })
            {
                continue
            }
            standing[floor, default: []].append(
                Obstacle(
                    floor: floor, rect: rect, kind: kind, item: item, line: line, rise: rise, gap: max(0, gap),
                    before: 0, after: 0))
        }
        for (floor, var row) in standing.sorted(by: { $0.key < $1.key }) {
            row.sort { $0.rect.minX < $1.rect.minX }
            let ledge = terrain.ledges[floor]
            for index in row.indices {
                let start = index == 0 ? ledge.from : row[index - 1].rect.maxX
                let end = index == row.count - 1 ? ledge.to : row[index + 1].rect.minX
                row[index].before = max(0, row[index].rect.minX - start)
                row[index].after = max(0, end - row[index].rect.maxX)
            }
            terrain.obstacles += row
        }
        return terrain
    }
}

/// What a character is built like, in points on the screen. Numbers here
/// are a starting point for tuning, not measurements.
public struct Body: Sendable {
    public var name: String
    public var height: CGFloat
    /// How far above its feet a hand or a paw gets.
    public var reach: CGFloat
    /// The highest thing it gets on top of.
    public var climb: CGFloat
    /// The tallest thing it clears at a run, and the longest.
    public var hurdle: CGFloat
    public var leap: CGFloat
    /// The run-up it needs.
    public var runway: CGFloat
    /// The shortest top it settles on.
    public var seat: CGFloat
    /// How tall a thing must be to sit on with the legs over its edge.
    public var bench: CGFloat
    /// The thinnest thing it can stand on at all.
    public var grip: CGFloat
    /// What draws its eye.
    public var curious: Set<Kind>
    /// What it cannot leave alone.
    public var playful: Set<Kind>
    /// It swats at small things instead of pressing them.
    public var swats = false

    public static let baby = Body(
        name: "baby", height: 40, reach: 34, climb: 12, hurdle: 0, leap: 0, runway: 0, seat: 44, bench: 8, grip: 8,
        curious: [.button, .toggle, .link, .image, .mark, .heading, .text, .slider, .menu, .tab],
        playful: [.button, .toggle, .knob])
    public static let cat = Body(
        name: "cat", height: 30, reach: 26, climb: 140, hurdle: 24, leap: 90, runway: 20, seat: 22, bench: 8, grip: 1,
        curious: [.knob, .scrollbar, .toggle, .link, .mark, .text, .progress],
        playful: [.knob, .scrollbar, .toggle, .mark], swats: true)
    public static let athlete = Body(
        name: "athlete", height: 56, reach: 60, climb: 60, hurdle: 30, leap: 80, runway: 40, seat: 28, bench: 16,
        grip: 1, curious: [.button, .heading], playful: [])
    public static let bird = Body(
        name: "bird", height: 18, reach: 8, climb: 2000, hurdle: 0, leap: 0, runway: 0, seat: 8, bench: 0.5,
        grip: 0.5, curious: [.mark, .image], playful: [])
    public static let all = [baby, cat, athlete, bird]
}

public enum Act: String, Sendable, CaseIterable {
    /// Turn the head towards it.
    case look
    /// Put a hand or a paw on it.
    case touch
    /// Swat at it, the way a cat does with something small.
    case bat
    /// Get up onto it.
    case climb
    /// Settle on top of it with the legs over the edge.
    case sit
    /// Stand on something too thin to sit on.
    case balance
    /// Walk over it without breaking stride.
    case step
    /// Clear it at a run.
    case hurdle
    /// Go over it with a hand on top.
    case vault
    /// Go under it.
    case duck
}

/// One thing one character could do at one place.
public struct Offer: Sendable, Equatable {
    public var act: Act
    /// Where on the screen it happens.
    public var place: CGRect
    public var kind: Kind
    public var item: Int?
    public var line: Int?
}

extension Terrain {
    /// Everything this body could do with what is on the screen. Choosing
    /// among them, and getting there, is the game's business.
    public func offers(for body: Body, in census: Census) -> [Offer] {
        var offers = [Offer]()
        // Tops to settle on: a bench to sit on, or something thin to
        // balance along.
        for ledge in ledges where ledge.kind != .window && !ledge.inside && ledge.length >= body.seat {
            let place = CGRect(x: ledge.from, y: ledge.y, width: ledge.length, height: 0)
            if ledge.body >= body.bench {
                offers.append(Offer(act: .sit, place: place, kind: ledge.kind, item: ledge.item, line: ledge.line))
            } else if ledge.body >= body.grip {
                offers.append(Offer(act: .balance, place: place, kind: ledge.kind, item: ledge.item, line: ledge.line))
            }
        }
        // Things in the way of a run along a floor.
        for obstacle in obstacles {
            let act: Act?
            if obstacle.gap >= body.height {
                act = nil
            } else if obstacle.gap >= body.height * 0.45 {
                act = body.hurdle > 0 ? .duck : nil
            } else if obstacle.rise <= body.height * 0.15 {
                act = .step
            } else if body.hurdle > 0, obstacle.rise <= body.hurdle, obstacle.rect.width <= body.leap,
                obstacle.before >= body.runway
            {
                act = .hurdle
            } else if body.hurdle > 0, obstacle.rise <= body.climb, obstacle.rect.width <= body.leap {
                act = .vault
            } else if obstacle.rise <= body.climb {
                act = .climb
            } else {
                act = nil
            }
            if let act {
                offers.append(
                    Offer(act: act, place: obstacle.rect, kind: obstacle.kind, item: obstacle.item, line: obstacle.line))
            }
        }
        // Things to look at and to handle.
        for (index, item) in census.items.enumerated()
        where !item.flags.contains(.covered) && !item.flags.contains(.windowControl) && !item.flags.contains(.secure) {
            // With no app to say so, a box with a label in it is the
            // nearest thing to a button.
            let like = item.flags.contains(.inscribed) ? Kind.button : item.kind
            if body.curious.contains(like), item.kind != .text {
                offers.append(Offer(act: .look, place: item.contact, kind: item.kind, item: index, line: nil))
            }
            if body.playful.contains(like), !item.flags.contains(.disabled) {
                let small = max(item.contact.width, item.contact.height) <= body.height
                offers.append(
                    Offer(
                        act: small && body.swats ? .bat : .touch, place: item.contact, kind: item.kind,
                        item: index, line: nil))
            }
        }
        if body.curious.contains(.text) {
            for (index, line) in census.lines.enumerated() {
                offers.append(Offer(act: .look, place: line.rect, kind: .text, item: line.owner, line: index))
            }
        }
        return offers
    }
}
