import CoreGraphics
import Foundation

/// Accessibility says what a thing is and roughly where. The pixels say
/// exactly where its edge is drawn. Because the first answer tells the second
/// where to look, nothing has to be detected, only measured.
public enum Fusion {
    public struct Options: Sendable {
        /// How far a drawn edge may lie inside the reported frame, in points.
        public var inward: CGFloat = 7
        /// And how far outside it.
        public var outward: CGFloat = 3
        /// How much a pixel must differ from its background to be ink.
        public var ink = 26
        /// A gap between words, as a share of the height of the line box.
        public var space: CGFloat = 0.16
        /// The same, when only the height of the ink is known.
        public var inkSpace: CGFloat = 0.2
        /// Shapes inside a picture smaller than this are part of the picture.
        public var picture: CGFloat = 40
        /// A drawn line shorter than this may be the stroke of a letter.
        public var stroke: CGFloat = 24
        /// The tallest box that still looks like a control with a label.
        public var control: CGFloat = 64
        public init() {}
    }

    public struct Report: Sendable {
        public var snapped = 0
        public var inked = 0
        public var lines = 0
        public var boxes = 0
        public var rules = 0
        public var marks = 0
        /// Straight steps left once writing and labels were set aside.
        public var kept = 0
        public var shapes = Shapes()
    }

    private struct Index {
        let lines: [Segment]

        /// The edge near `at` that runs along at least `share` percent of the
        /// span. `direction` is +1 when the inside of the box lies at larger
        /// coordinates, as it does for a top or a left side.
        func nearest(at: Int, inward: Int, outward: Int, from: Int, to: Int, direction: Int, share: Int) -> Segment? {
            let low = direction > 0 ? at - outward : at - inward
            let high = direction > 0 ? at + inward : at + outward
            var a = 0, b = lines.count
            while a < b {
                let mid = (a + b) / 2
                if lines[mid].at < low { a = mid + 1 } else { b = mid }
            }
            let need = max(4, (to - from) * share / 100)
            // Closest first. An outline has two faces a pixel or two apart,
            // and a frame rounded to whole points lies between them: of two
            // equally close, the box ends at the outer one.
            var best: Segment?
            var least = Int.max
            var index = a
            while index < lines.count, lines[index].at <= high {
                let line = lines[index]
                index += 1
                guard min(line.to, to) - max(line.from, from) >= need else { continue }
                let cost = abs(line.at - at) * 2 + ((line.at - at) * direction > 0 ? 1 : 0)
                if cost < least {
                    least = cost
                    best = line
                }
            }
            return best
        }
    }

    /// The brightness most of a region's rim has. Writing sits on it.
    static func background(_ raster: Raster, _ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int) -> Int {
        var counts = [Int](repeating: 0, count: 64)
        raster.luma.withUnsafeBufferPointer { luma in
            let stepX = max(1, (x1 - x0) / 96), stepY = max(1, (y1 - y0) / 48)
            for x in stride(from: x0, to: x1, by: stepX) {
                counts[Int(luma[y0 * raster.width + x]) >> 2] += 1
                counts[Int(luma[(y1 - 1) * raster.width + x]) >> 2] += 1
            }
            for y in stride(from: y0, to: y1, by: stepY) {
                counts[Int(luma[y * raster.width + x0]) >> 2] += 1
                counts[Int(luma[y * raster.width + x1 - 1]) >> 2] += 1
            }
        }
        let bucket = counts.indices.max { counts[$0] < counts[$1] } ?? 0
        return bucket * 4 + 2
    }

    /// Rows and columns of a region that hold ink, as counts.
    static func profile(_ raster: Raster, _ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, ground: Int, ink: Int) -> (
        rows: [Int], columns: [Int]
    ) {
        var rows = [Int](repeating: 0, count: y1 - y0)
        var columns = [Int](repeating: 0, count: x1 - x0)
        raster.luma.withUnsafeBufferPointer { luma in
            for y in y0..<y1 {
                let row = y * raster.width
                var count = 0
                for x in x0..<x1 where abs(Int(luma[row + x]) - ground) >= ink {
                    count += 1
                    columns[x - x0] += 1
                }
                rows[y - y0] = count
            }
        }
        return (rows, columns)
    }

    /// What stands out from a plain ground inside a region, if the region's
    /// rim is plain: nine tenths of it one brightness.
    static func extent(_ raster: Raster, _ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, options: Options) -> CGRect? {
        let ground = background(raster, x0, y0, x1, y1)
        var near = 0, all = 0
        raster.luma.withUnsafeBufferPointer { luma in
            func sample(_ x: Int, _ y: Int) {
                all += 1
                if abs(Int(luma[y * raster.width + x]) - ground) < 8 { near += 1 }
            }
            for x in x0..<x1 {
                sample(x, y0)
                sample(x, y1 - 1)
            }
            for y in y0..<y1 {
                sample(x0, y)
                sample(x1 - 1, y)
            }
        }
        guard all > 0, near * 10 >= all * 9 else { return nil }
        let (rows, columns) = profile(raster, x0, y0, x1, y1, ground: ground, ink: options.ink)
        guard let top = rows.firstIndex(where: { $0 > 0 }), let bottom = rows.lastIndex(where: { $0 > 0 }),
            let left = columns.firstIndex(where: { $0 > 0 }), let right = columns.lastIndex(where: { $0 > 0 }),
            right - left >= 4, bottom - top >= 4
        else { return nil }
        return raster.points(x0: x0 + left, y0: y0 + top, x1: x0 + right + 1, y1: y0 + bottom + 1)
    }

    /// Runs of non-empty entries, joined across gaps no longer than `gap`.
    static func runs(_ counts: [Int], gap: Int, least: Int = 1) -> [Range<Int>] {
        var result = [Range<Int>]()
        var start = -1
        var last = -1
        for (index, count) in counts.enumerated() where count >= least {
            if start < 0 {
                start = index
            } else if index - last - 1 > gap {
                result.append(start..<(last + 1))
                start = index
            }
            last = index
        }
        if start >= 0 { result.append(start..<(last + 1)) }
        return result
    }

    /// The ink of one region of writing: its lines, each cut into words.
    /// Only the positions of dark and light are used. No glyph is recognised.
    ///
    /// `split` looks for several lines in the region. Otherwise the region
    /// is one line whose box is already known, and its height sets how wide
    /// a gap between words must be.
    ///
    /// `core` is the part of the region the line is known to occupy. Ink that
    /// lies wholly outside it, beyond a gap, belongs to something else: the
    /// border of the box the writing sits in, or its neighbour.
    static func writing(
        _ raster: Raster, in rect: CGRect, core: CGRect? = nil, options: Options, split: Bool
    ) -> [(CGRect, [CGRect])] {
        guard let (x0, y0, x1, y1) = raster.pixels(rect), x1 - x0 >= 3, y1 - y0 >= 3 else { return [] }
        let middle = core.flatMap { raster.pixels($0) }.map { ($0.x0 - x0)..<($0.x1 - x0) }
        let ground = background(raster, x0, y0, x1, y1)
        let (rows, _) = profile(raster, x0, y0, x1, y1, ground: ground, ink: options.ink)
        // Lines of one paragraph leave at least a blank row between them.
        let bands = runs(rows, gap: split ? 0 : y1 - y0)
        var result = [(CGRect, [CGRect])]()
        for band in bands where band.count >= max(3, Int(3 * raster.scale)) {
            let top = y0 + band.lowerBound, bottom = y0 + band.upperBound
            var (_, columns) = profile(raster, x0, top, x1, bottom, ground: ground, ink: options.ink)
            // An underline or a strike-through joins the words it runs
            // under. No letter has a flat stroke twice as long as the line
            // is tall, so such a run is left out when gaps are looked for.
            let long = max(12, (bottom - top) * 2)
            raster.luma.withUnsafeBufferPointer { luma in
                for y in top..<bottom where rows[y - y0] >= long {
                    let row = y * raster.width
                    var start = -1
                    for x in x0...x1 {
                        let dark = x < x1 && abs(Int(luma[row + x]) - ground) >= options.ink
                        if dark {
                            if start < 0 { start = x }
                        } else if start >= 0 {
                            if x - start >= long { for column in start..<x { columns[column - x0] -= 1 } }
                            start = -1
                        }
                    }
                }
            }
            let space = max(
                2,
                Int(
                    (split ? CGFloat(bottom - top) * options.inkSpace : CGFloat(y1 - y0) * options.space).rounded()))
            var words = runs(columns, gap: space - 1)
            if let middle { words.removeAll { !$0.overlaps(middle) } }
            guard let first = words.first, let last = words.last else { continue }
            let line = raster.points(x0: x0 + first.lowerBound, y0: top, x1: x0 + last.upperBound, y1: bottom)
            result.append(
                (line, words.map { raster.points(x0: x0 + $0.lowerBound, y0: top, x1: x0 + $0.upperBound, y1: bottom) }))
        }
        return result
    }

    /// Brings one reading of a window together with one picture of it.
    ///
    /// With `activity`, what is drawn but still unexplained afterwards is
    /// added as marks.
    @discardableResult
    public static func fuse(
        _ census: inout Census, raster: Raster, segments: [Segment], activity: Activity? = nil,
        options: Options = Options()
    ) -> Report {
        var report = Report()
        let scale = raster.scale
        // The picture may be of the whole screen. Only what lies in this
        // window is this window's, and what a window in front hides is
        // left exactly as the app described it.
        let segments = within(census.window, segments, in: raster)
        let covers = census.covers.map { $0.insetBy(dx: -2, dy: -2) }
        func hidden(_ rect: CGRect) -> Bool { covers.contains { $0.intersects(rect) } }
        let horizontal = Index(lines: segments.filter { $0.axis == .horizontal }.sorted { $0.at < $1.at })
        let vertical = Index(lines: segments.filter { $0.axis == .vertical }.sorted { $0.at < $1.at })
        let inward = Int((options.inward * scale).rounded()), outward = Int((options.outward * scale).rounded())
        let close = Int((2 * scale).rounded())

        // 1. Move frames onto the edges that are drawn.
        for index in census.items.indices {
            let item = census.items[index]
            guard item.kind != .text, item.kind != .heading, item.kind != .window, !item.flags.contains(.secure),
                !item.flags.contains(.covered), !hidden(item.shown.insetBy(dx: -options.outward, dy: -options.outward)),
                let (x0, y0, x1, y1) = raster.pixels(item.shown), x1 - x0 >= 6, y1 - y0 >= 6
            else { continue }
            func side(_ lines: Index, _ at: Int, _ from: Int, _ to: Int, _ direction: Int, _ share: Int) -> Segment? {
                lines.nearest(
                    at: at, inward: inward, outward: outward, from: from, to: to, direction: direction, share: share)
            }
            var top = side(horizontal, y0, x0, x1, 1, 55), bottom = side(horizontal, y1, x0, x1, -1, 55)
            var left = side(vertical, x0, y0, y1, 1, 55), right = side(vertical, x1, y0, y1, -1, 55)
            // Rounded ends leave only a short straight part. Two short
            // sides that face each other over the same stretch still count.
            func pair(_ a: Segment?, _ b: Segment?) -> Bool {
                guard let a, let b else { return false }
                return abs(a.from - b.from) <= close && abs(a.to - b.to) <= close
            }
            if top == nil || bottom == nil {
                let a = side(horizontal, y0, x0, x1, 1, 28), b = side(horizontal, y1, x0, x1, -1, 28)
                if pair(a, b) { (top, bottom) = (a, b) }
            }
            if left == nil || right == nil {
                let a = side(vertical, x0, y0, y1, 1, 28), b = side(vertical, x1, y0, y1, -1, 28)
                if pair(a, b) { (left, right) = (a, b) }
            }
            let found = [top, bottom, left, right].compactMap { $0 }.count
            // A picture is often smaller than the frame that holds it, or
            // not a rectangle at all. On a plain ground its extent is where
            // the ground stops.
            if item.kind == .image, found < 4, let ink = extent(raster, x0, y0, x1, y1, options: options) {
                census.items[index].drawn = ink
                census.items[index].flags.insert(.snapped)
                report.snapped += 1
                continue
            }
            // Three sides, or a matching pair, make a drawn box.
            guard found >= 3 || (top != nil && bottom != nil) || (left != nil && right != nil) else { continue }
            let rect = raster.points(x0: left?.at ?? x0, y0: top?.at ?? y0, x1: right?.at ?? x1, y1: bottom?.at ?? y1)
            guard rect.width >= 3, rect.height >= 3 else { continue }
            census.items[index].drawn = rect
            census.items[index].flags.insert(.snapped)
            report.snapped += 1
        }

        // 2. Writing: tighten each known line to its ink, and find the lines
        //    of writing whose app could not say where they are.
        var boxes = census.lines.map(\.rect)
        // A scroll bar that floats over the writing is not part of it.
        let bars = census.items.filter { $0.kind == .scrollbar }.map(\.shown)
        for number in census.lines.indices {
            let told = census.lines[number]
            var reach = told.rect.insetBy(dx: -1, dy: 0)
            guard !hidden(reach.insetBy(dx: -told.rect.height, dy: 0)) else { continue }
            // WebKit reports the last character before a line wraps as a
            // sliver, which cuts a glyph off the end of the line. Look one
            // glyph further on each side, inside the frame of the writing.
            if census.items.indices.contains(told.owner) {
                let room = census.items[told.owner].shown.insetBy(dx: -1, dy: 0)
                let left = max(room.minX, reach.minX - told.rect.height)
                let right = min(room.maxX, reach.maxX + told.rect.height)
                reach = CGRect(
                    x: min(left, reach.minX), y: reach.minY, width: max(right, reach.maxX) - min(left, reach.minX),
                    height: reach.height)
            }
            for bar in bars where bar.intersects(reach) && bar.height > bar.width {
                if bar.midX > reach.midX {
                    reach.size.width = max(0, bar.minX - reach.minX)
                } else {
                    reach = CGRect(x: bar.maxX, y: reach.minY, width: max(0, reach.maxX - bar.maxX), height: reach.height)
                }
            }
            guard
                let (line, words) = writing(
                    raster, in: reach, core: told.rect.insetBy(dx: -1, dy: 0), options: options, split: false
                ).first
            else { continue }
            census.lines[number].rect = line
            census.lines[number].words = words
            report.lines += 1
        }
        // The parts of a rectangle that no window in front hides, where
        // they are big enough to hold a line.
        func seen(_ rect: CGRect) -> [CGRect] {
            guard hidden(rect) else { return [rect] }
            return ScreenCensus.exposed(rect, under: covers).filter { $0.width >= 12 && $0.height >= 8 }
        }
        var added = [TextLine]()
        for index in census.items.indices {
            let item = census.items[index]
            guard item.kind == .text || item.kind == .heading, !item.flags.contains(.covered) else { continue }
            let room = item.shown.insetBy(dx: -2, dy: -2)
            var ink: CGRect?
            // How much of its height the known lines account for. A link
            // in the middle of a paragraph has a line of its own, and that
            // says nothing of the rest of the paragraph.
            var told = [ClosedRange<CGFloat>]()
            for (number, box) in boxes.enumerated() {
                let shared = box.intersection(item.shown)
                guard !shared.isNull, shared.width * shared.height >= min(box.area, item.shown.area) * 0.3 else {
                    continue
                }
                told.append(shared.minY...shared.maxY)
                let part = census.lines[number].rect.intersection(room)
                if !part.isNull, part.width > 0, part.height > 0 { ink = ink.map { $0.union(part) } ?? part }
            }
            var covered: CGFloat = 0
            var reached = -CGFloat.infinity
            for span in told.sorted(by: { $0.lowerBound < $1.lowerBound }) {
                covered += max(0, span.upperBound - max(span.lowerBound, reached))
                reached = max(reached, span.upperBound)
            }
            if covered < item.shown.height * 0.7, !census.lines.contains(where: { $0.owner == index }) {
                // The app said that there is writing here and not where
                // its lines are. Look, wherever it can be seen, and not
                // under a scroll bar that floats over it.
                var area = item.shown
                for bar in bars where bar.intersects(area) && bar.height > bar.width {
                    if bar.midX > area.midX {
                        area.size.width = max(0, bar.minX - area.minX)
                    } else {
                        area = CGRect(x: bar.maxX, y: area.minY, width: max(0, area.maxX - bar.maxX), height: area.height)
                    }
                }
                for part in seen(area) {
                    for (line, words) in writing(raster, in: part, options: options, split: true) {
                        added.append(TextLine(owner: index, rect: line, words: words))
                        ink = ink.map { $0.union(line) } ?? line
                        report.lines += 1
                    }
                }
            }
            if let ink {
                census.items[index].drawn = ink
                report.inked += 1
            }
        }
        // A field tall enough for several lines, likewise. Its frame stays
        // where its border is.
        for index in census.items.indices {
            let item = census.items[index]
            guard item.kind == .field, item.shown.height > 40, !item.flags.contains(.covered),
                !item.flags.contains(.secure), !census.lines.contains(where: { $0.owner == index })
            else { continue }
            for part in seen(item.contact.insetBy(dx: 3, dy: 3)) {
                for (line, words) in writing(raster, in: part, options: options, split: true)
                where line.height >= 5 && line.height <= 40 {
                    added.append(TextLine(owner: index, rect: line, words: words))
                    report.lines += 1
                }
            }
        }
        boxes += added.map(\.rect)
        census.lines += added
        // Runs of one paragraph are each given the box of all their lines,
        // so the same line is found once for every run that touches it.
        if !added.isEmpty { census.lines = TextLine.joined(census.lines) }

        // 3. What only the pixels show. Strokes of letters are straight
        //    lines too, so everything inside writing, and inside a control
        //    that carries its own label, is set aside first.
        var quiet = boxes.map { $0.insetBy(dx: -1, dy: -1) } + census.lines.map { $0.rect.insetBy(dx: -1, dy: -1) }
        for item in census.items {
            if item.kind.isControl || item.kind == .scrollbar || item.kind == .progress {
                let inside = item.contact.insetBy(dx: 2, dy: 2)
                if inside.width > 0, inside.height > 0 { quiet.append(inside) }
            } else if item.kind == .text || item.kind == .heading {
                // Writing, whether or not its lines could be found.
                quiet.append(item.shown.insetBy(dx: -1, dy: -1))
            }
        }
        let kept = segments.filter { segment in
            let rect =
                segment.axis == .horizontal
                ? raster.points(x0: segment.from, y0: segment.at, x1: segment.to, y1: segment.at)
                : raster.points(x0: segment.at, y0: segment.from, x1: segment.at, y1: segment.to)
            return !quiet.contains { $0.minX <= rect.minX && $0.maxX >= rect.maxX && $0.minY <= rect.minY && $0.maxY >= rect.maxY }
        }
        report.kept = kept.count
        let shapes = Shapes.find(kept, in: raster)
        report.shapes = shapes

        let window = census.window
        let known = census.items.count
        func explained(_ rect: CGRect) -> Bool {
            census.items[..<known].contains {
                $0.contact.similarity(to: rect) > 0.6 || $0.shown.similarity(to: rect) > 0.6
            }
        }
        let pictures = census.items.filter { $0.kind == .image }.map(\.shown)
        func pictured(_ rect: CGRect) -> CGRect? {
            pictures.first { $0.insetBy(dx: -1, dy: -1).contains(rect) && $0.similarity(to: rect) <= 0.6 }
        }
        let labelled = census.items[..<known].filter {
            $0.kind.isControl || $0.kind == .scrollbar || $0.kind == .progress
        }.map { $0.contact.insetBy(dx: -1, dy: -1) }
        for box in shapes.boxes {
            guard box.width < window.width * 0.98 || box.height < window.height * 0.98, !explained(box),
                !labelled.contains(where: { $0.contains(box) }), !hidden(box)
            else { continue }
            var flags: Flags = .visual
            if let picture = pictured(box) {
                guard min(picture.width, picture.height) >= options.picture else { continue }
                flags.insert(.pictured)
            }
            census.items.append(Item(.box, frame: box, drawn: box, flags: flags))
            report.boxes += 1
        }
        let sides = census.items.map(\.contact)
        let controls = census.items[..<known].filter {
            $0.kind.isControl || $0.kind == .scrollbar || $0.kind == .progress
        }.map { $0.contact.insetBy(dx: -1, dy: -1) }
        for rule in shapes.rules {
            let r = rule.rect
            // Not one side of something already known, nor the track or
            // the tick inside a control.
            guard !side(rule, of: sides), !controls.contains(where: { $0.contains(r) }), !hidden(r) else { continue }
            var flags: Flags = .visual
            if let picture = pictured(r) {
                guard min(picture.width, picture.height) >= options.picture else { continue }
                flags.insert(.pictured)
            }
            census.items.append(Item(.rule, frame: r, drawn: r, flags: flags))
            report.rules += 1
        }

        // 4. What is drawn and still unexplained.
        if let activity {
            var settled = boxes + census.lines.map(\.rect)
            for item in census.items[..<known] {
                switch item.kind {
                case .text, .heading: settled.append(item.shown)
                case .image, .separator, .scrollbar, .progress, .knob: settled.append(item.contact.union(item.shown))
                default: if item.kind.isControl { settled.append(item.contact.union(item.shown)) }
                }
            }
            let drawn = census.items[..<known].compactMap { $0.flags.contains(.snapped) ? $0.drawn : nil }
            leftovers(&census, raster: raster, activity: activity, settled: settled, outlines: drawn, from: known,
                options: options, report: &report)
        }
        return report
    }

    /// The steps that lie inside one window, when the picture is larger.
    static func within(_ window: CGRect, _ segments: [Segment], in raster: Raster) -> [Segment] {
        let whole = raster.points(x0: 0, y0: 0, x1: raster.width, y1: raster.height)
        guard whole.width > window.width + 2 || whole.height > window.height + 2,
            let (x0, y0, x1, y1) = raster.pixels(window)
        else { return segments }
        return segments.filter { segment in
            segment.axis == .horizontal
                ? segment.at >= y0 && segment.at <= y1 && segment.from >= x0 && segment.to <= x1
                : segment.at >= x0 && segment.at <= x1 && segment.from >= y0 && segment.to <= y1
        }
    }

    /// Everything outside the window and everything a window in front
    /// hides: nothing there is to be looked for.
    static func offLimits(_ census: Census, in raster: Raster) -> [CGRect] {
        let whole = raster.points(x0: 0, y0: 0, x1: raster.width, y1: raster.height)
        let window = census.window
        var areas = census.covers.map { $0.insetBy(dx: -2, dy: -2) }
        if window.minY > whole.minY {
            areas.append(CGRect(x: whole.minX, y: whole.minY, width: whole.width, height: window.minY - whole.minY))
        }
        if window.maxY < whole.maxY {
            areas.append(CGRect(x: whole.minX, y: window.maxY, width: whole.width, height: whole.maxY - window.maxY))
        }
        if window.minX > whole.minX {
            areas.append(CGRect(x: whole.minX, y: window.minY, width: window.minX - whole.minX, height: window.height))
        }
        if window.maxX < whole.maxX {
            areas.append(CGRect(x: window.maxX, y: window.minY, width: whole.maxX - window.maxX, height: window.height))
        }
        return areas
    }

    /// An outline is two steps a pixel apart, so every outlined box also
    /// reads as four hairlines. Whether this line is one of them.
    static func side(_ rule: Shapes.Rule, of boxes: [CGRect]) -> Bool {
        let r = rule.rect
        let long = max(r.width, r.height)
        return boxes.contains { box in
            rule.horizontal
                ? (abs(box.minY - r.midY) < 2 || abs(box.maxY - r.midY) < 2) && box.minX - 3 <= r.minX
                    && box.maxX + 3 >= r.maxX && box.width < long * 4
                : (abs(box.minX - r.midX) < 2 || abs(box.maxX - r.midX) < 2) && box.minY - 3 <= r.minY
                    && box.maxY + 3 >= r.maxY && box.height < long * 4
        }
    }

    /// Adds marks for the busy regions nothing accounts for, and removes
    /// the lines and boxes that turn out to be strokes of their letters.
    private static func leftovers(
        _ census: inout Census, raster: Raster, activity: Activity, settled: [CGRect], outlines: [CGRect],
        from known: Int, options: Options, report: inout Report
    ) {
        let visual = census.items[known...]
        // The straight tops of a row of letters can close a small box, so
        // only a box too tall to be a word keeps its outline to itself.
        let frames =
            outlines + [census.window]
            + visual.filter { $0.kind == .box && min($0.contact.width, $0.contact.height) >= options.stroke }.map(\.contact)
        let strokes =
            visual.filter { $0.kind == .rule && max($0.contact.width, $0.contact.height) >= options.stroke }.map(\.contact)
            + census.items[..<known].filter { $0.kind == .separator }.map(\.contact)
        var found = [(CGRect, [(CGRect, [CGRect])])]()
        let quiet = settled + offLimits(census, in: raster)
        for region in Marks.find(activity, in: raster, quiet: quiet, outlines: frames, strokes: strokes) {
            let bands = writing(raster, in: region.insetBy(dx: -1, dy: -1), options: options, split: true)
            guard let first = bands.first else { continue }
            let ink = bands.dropFirst().reduce(first.0) { $0.union($1.0) }
            // Something with no height to speak of is a line, not a mark.
            guard min(ink.width, ink.height) >= 3 else { continue }
            found.append((ink, bands))
        }
        // A letter has straight strokes, and a row of them closes a box.
        // Writing is lines no taller than a headline, however many of them
        // stand close enough together to be found as one mark.
        let letters = found.filter { mark in mark.1.allSatisfy { $0.0.height <= 48 } }
            .map { $0.0.insetBy(dx: -1.5, dy: -1.5) }
        // A small box with something written in it is found twice: as a
        // box, and as a mark the size of the box. The box is the better
        // account of it, and it is told that it holds something.
        var labelled = Set<Int>()
        found.removeAll { mark in
            let same = census.items.indices[known...].first {
                census.items[$0].kind == .box && census.items[$0].contact.similarity(to: mark.0) > 0.8
            }
            guard let same else { return false }
            // An empty box is found twice as well: its outline is busy too.
            let inside = census.items[same].contact.insetBy(dx: 2, dy: 2)
            if let (x0, y0, x1, y1) = raster.pixels(inside), extent(raster, x0, y0, x1, y1, options: options) != nil {
                census.items[same].flags.insert(.inscribed)
            }
            labelled.insert(same)
            return true
        }
        var index = census.items.count - 1
        while index >= known {
            let item = census.items[index]
            if item.kind == .rule || item.kind == .box, !labelled.contains(index),
                letters.contains(where: { $0.contains(item.contact) })
            {
                census.items.remove(at: index)
                if item.kind == .rule { report.rules -= 1 } else { report.boxes -= 1 }
            }
            index -= 1
        }
        let boxes = census.items.indices[known...].filter { census.items[$0].kind == .box }
        for (ink, bands) in found {
            // Large, and not made of lines: a picture nobody declared.
            let picture = ink.height > 48 && ink.width > 48 && bands.count <= 1
            census.items.append(Item(picture ? .image : .mark, frame: ink, drawn: ink, flags: .visual))
            report.marks += 1
            guard !picture else { continue }
            let owner = census.items.count - 1
            for (rect, words) in bands where rect.width >= rect.height * 1.5 && rect.height >= 5 && rect.height <= 40 {
                census.lines.append(TextLine(owner: owner, rect: rect, words: words))
            }
        }
        // A box no taller than a control, with a label or an icon in it and
        // no box of its own inside, is what a button looks like. Nothing
        // says that it is one.
        // The same goes for a plain container the app lists without a role
        // of its own, when its edge is drawn: a web page's button, often.
        let plain = census.items.indices[..<known].filter {
            census.items[$0].kind == .group && census.items[$0].flags.contains(.snapped)
                && !census.items[$0].flags.contains(.covered)
        }
        for index in boxes + plain
        where census.items[index].contact.height <= options.control && !census.items[index].flags.contains(.pictured) {
            let box = census.items[index].contact.insetBy(dx: -1, dy: -1)
            // The label may be writing the app did list.
            let told = census.lines.filter { $0.owner < known && box.contains($0.rect) }.count
            let held = found.filter { box.contains($0.0) }.count + told
            guard held >= 1, held <= 3 else { continue }
            guard !(boxes + plain).contains(where: { $0 != index && box.contains(census.items[$0].contact) }),
                !census.items[..<known].contains(where: {
                    ($0.kind.isControl || $0.kind == .image || $0.kind == .progress) && box.contains($0.contact)
                })
            else { continue }
            census.items[index].flags.insert(.inscribed)
        }
    }

    /// With no app to ask: the straight lines, the closed boxes and the
    /// leftover marks of a picture. Nothing says what any of them is.
    public static func visualOnly(
        _ census: inout Census, raster: Raster, segments: [Segment], activity: Activity? = nil,
        options: Options = Options()
    ) -> Report {
        var report = Report()
        let segments = within(census.window, segments, in: raster)
        let covers = census.covers.map { $0.insetBy(dx: -2, dy: -2) }
        func hidden(_ rect: CGRect) -> Bool { covers.contains { $0.intersects(rect) } }
        let shapes = Shapes.find(segments, in: raster)
        report.kept = segments.count
        report.shapes = shapes
        let known = census.items.count
        for box in shapes.boxes
        where (box.width < census.window.width * 0.98 || box.height < census.window.height * 0.98) && !hidden(box) {
            census.items.append(Item(.box, frame: box, drawn: box, flags: .visual))
            report.boxes += 1
        }
        let sides = census.items[known...].map(\.contact)
        for rule in shapes.rules where !side(rule, of: sides) && !hidden(rule.rect) {
            census.items.append(Item(.rule, frame: rule.rect, drawn: rule.rect, flags: .visual))
            report.rules += 1
        }
        if let activity {
            leftovers(&census, raster: raster, activity: activity, settled: [], outlines: [], from: known,
                options: options, report: &report)
        }
        return report
    }
}
