import AppKit
import CensusKit
import Foundation

/// What the characters could do with a screen: ledges, things in the way,
/// and what each kind of body is offered.
enum Ground {
    static let kinds: [String: Kind] = [
        "button": .button, "link": .link, "field": .field, "menu": .menu, "toggle": .toggle, "slider": .slider,
        "progress": .progress, "heading": .heading, "text": .text, "image": .image, "box": .box, "rule": .rule,
        "row": .row,
    ]

    /// A reading rebuilt from what a fixture says about itself, for working
    /// on the terrain with no screen to look at.
    static func census(from truth: Truth) -> Census {
        let wanted = Accuracy.expected(truth)
        let all = wanted.reduce(CGRect.null) { $0.union($1.rect) }
        var census = Census(window: all.insetBy(dx: -22, dy: -40))
        for want in wanted {
            guard let kind = kinds[want.kind] else { continue }
            var flags: Flags = want.painted || want.pixelOnly ? .snapped : []
            if want.pixelOnly { flags.insert(.visual) }
            census.items.append(Item(kind, frame: want.frame, drawn: want.painted ? want.rect : nil, flags: flags))
            let owner = census.items.count - 1
            for line in want.lines {
                let words = want.words.filter { abs($0.midY - line.midY) < line.height * 0.5 }.sorted { $0.minX < $1.minX }
                census.lines.append(TextLine(owner: owner, rect: line, words: words))
            }
        }
        return census
    }

    static func colour(_ act: Act) -> (CGFloat, CGFloat, CGFloat) {
        switch act {
        case .sit: (0.10, 0.62, 0.30)
        case .balance: (0.10, 0.45, 0.90)
        case .hurdle: (0.95, 0.50, 0.05)
        case .vault: (0.55, 0.30, 0.85)
        case .climb: (0.55, 0.38, 0.20)
        case .step: (0.55, 0.57, 0.62)
        case .duck: (0.20, 0.70, 0.85)
        case .touch, .bat: (0.86, 0.20, 0.45)
        case .look: (0.00, 0.60, 0.62)
        }
    }

    static func report(_ census: Census, title: String, draw: String?, body chosen: String?) {
        let terrain = Terrain.survey(census)
        var byKind = [Kind: Int]()
        for ledge in terrain.ledges { byKind[ledge.kind, default: 0] += 1 }
        print("── \(title)")
        print(
            "요소 \(census.items.count)개 · 글줄 \(census.lines.count)개 · 낱말 \(census.lines.reduce(0) { $0 + $1.words.count })개")
        print(
            "올라설 수 있는 윗면 \(terrain.ledges.count)개:",
            Kind.allCases.compactMap { kind in byKind[kind].map { "\(kind.rawValue) \($0)" } }.joined(separator: " · "))
        print("윗면 위에 서 있는 것(달리는 길의 장애물) \(terrain.obstacles.count)개")
        print(pad("몸", 10), Act.allCases.map { pad($0.rawValue, 9) }.joined())
        for body in Body.all {
            let offers = terrain.offers(for: body, in: census)
            var counts = [Act: Int]()
            for offer in offers { counts[offer.act, default: 0] += 1 }
            print(pad(body.name, 10), Act.allCases.map { pad("\(counts[$0] ?? 0)", 9) }.joined())
        }
        guard let draw else { return }
        let body = Body.all.first { $0.name == chosen } ?? .athlete
        var marks = Wireframe.marks(census).map { mark -> Wireframe.Mark in
            var faint = mark
            (faint.red, faint.green, faint.blue) = (0.80, 0.81, 0.84)
            faint.fill = min(mark.fill, 0.08)
            faint.width = min(mark.width, 0.5)
            return faint
        }
        for offer in terrain.offers(for: body, in: census) where offer.act != .look {
            let (r, g, b) = colour(offer.act)
            if offer.place.height == 0 {
                marks.append(
                    Wireframe.Mark(
                        CGRect(x: offer.place.minX, y: offer.place.minY - 1.5, width: offer.place.width, height: 3),
                        red: r, green: g, blue: b, width: 0, fill: 0.95))
            } else {
                marks.append(Wireframe.Mark(offer.place, red: r, green: g, blue: b, width: 1.5, fill: 0.30))
            }
        }
        if let image = Wireframe.draw(marks, in: census.window, scale: 2) {
            Wireframe.write(image, to: URL(fileURLWithPath: draw))
            print("그림(\(body.name) 기준): \(draw)")
        }
    }

    static func run(_ arguments: Arguments) async {
        if let path = arguments.string("truth") {
            guard let truth = Truth.load(path) else {
                print("정답 파일을 읽을 수 없습니다.")
                return
            }
            report(
                census(from: truth), title: "시험 창의 정답으로 만든 지형", draw: arguments.string("draw"),
                body: arguments.string("body"))
            return
        }
        // The windows that can be seen right now.
        requireTrust()
        var options = Scan.options(arguments)
        options.deadline = 1
        for (index, reading) in ScreenCensus.survey(options: options, most: arguments.int("windows", 4)).enumerated() {
            guard var census = reading.census else { continue }
            if !arguments.has("no-pixels"),
                let (raster, _) = try? await Capture.window(reading.window.number, frame: reading.window.frame)
            {
                let segments = Edges.segments(in: raster)
                Fusion.fuse(&census, raster: raster, segments: segments, activity: Activity.measure(raster))
            }
            report(
                census, title: "\(reading.app) (\(reading.toolkit.rawValue))",
                draw: arguments.string("draw").map { "\($0)-\(index).png" }, body: arguments.string("body"))
        }
    }
}
