import AppKit
import CensusKit
import Foundation

/// What a fixture says about itself: every element it drew, and where.
struct Truth: Decodable {
    struct Entry: Decodable {
        let kind: String
        let name: String
        let rect: [Double]
        let visible: Bool
        let clip: [Double]?
        let lines: [[Double]]?
        let words: [[Double]]?
        let pixelOnly: Bool?
        /// The box the app reports, when less than that is painted.
        let frame: [Double]?
        /// `rect` is exactly what is painted.
        let painted: Bool?
        /// `lines` hug the ink instead of the line box.
        let ink: Bool?
    }
    let origin: [Double]
    let items: [Entry]
    let pid: Int32

    static func load(_ path: String) -> Truth? {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else { return nil }
        return try? JSONDecoder().decode(Truth.self, from: data)
    }
    func global(_ r: [Double]) -> CGRect {
        CGRect(x: origin[0] + r[0], y: origin[1] + r[1], width: r[2], height: r[3])
    }
}

struct Expected {
    let kind: String
    let name: String
    /// The visible part of the box the app stands behind, in global points.
    let frame: CGRect
    /// The visible part of what is painted.
    let rect: CGRect
    let painted: Bool
    let lines: [CGRect]
    let ink: Bool
    let words: [CGRect]
    let pixelOnly: Bool
}

enum Accuracy {
    /// Kinds that count as recognising the thing for what it is.
    static let accepted: [String: Set<Kind>] = [
        "button": [.button], "link": [.link], "field": [.field], "menu": [.menu], "toggle": [.toggle],
        "slider": [.slider], "progress": [.progress], "heading": [.heading], "text": [.text], "image": [.image],
        "box": [.group, .table, .cell, .row, .box], "rule": [.separator, .rule], "row": [.row, .group, .cell],
    ]

    static func expected(_ truth: Truth) -> [Expected] {
        truth.items.filter(\.visible).compactMap { entry in
            let clip = entry.clip.map(truth.global)
            func seen(_ rect: CGRect) -> CGRect? {
                let part = clip.map { rect.intersection($0) } ?? rect
                return part.isNull || part.width < 1 || part.height < 1 ? nil : part
            }
            guard var rect = seen(truth.global(entry.rect)) else { return nil }
            var frame = entry.frame.flatMap { seen(truth.global($0)) } ?? rect
            let lines = (entry.lines ?? []).compactMap { seen(truth.global($0)) }
            // Writing is where its lines are, not the block that holds them.
            if entry.kind == "text" || entry.kind == "heading", let first = lines.first {
                rect = lines.dropFirst().reduce(first) { $0.union($1) }
                if entry.frame == nil { frame = rect }
            }
            return Expected(
                kind: entry.kind, name: entry.name, frame: frame, rect: rect, painted: entry.painted ?? false,
                lines: lines, ink: entry.ink ?? false, words: (entry.words ?? []).compactMap { seen(truth.global($0)) },
                pixelOnly: entry.pixelOnly ?? false)
        }
    }

    static func edge(_ a: CGRect, _ b: CGRect) -> CGFloat {
        max(abs(a.minX - b.minX), abs(a.maxX - b.maxX), abs(a.minY - b.minY), abs(a.maxY - b.maxY))
    }

    static func text(_ r: CGRect) -> String {
        String(format: "(%.1f, %.1f, %.1f×%.1f)", r.minX, r.minY, r.width, r.height)
    }

    struct Row {
        var total = 0, right = 0, any = 0
        var errors = [CGFloat]()
        var missed = [String]()
    }

    /// Compare what was read with what the fixture drew.
    ///
    /// With `drawn` false the box each app reports is judged against the box
    /// the fixture stands behind. With `drawn` true the edge found in the
    /// pixels is judged against what was painted, for the entries whose
    /// painted extent the fixture knows.
    static func report(
        _ title: String, expected all: [Expected], items: [Item], lines: [TextLine], drawn: Bool, detail: Bool = false
    ) {
        let expected = drawn ? all.filter { $0.painted || $0.pixelOnly || $0.ink } : all
        let rect: (Item) -> CGRect = drawn ? { $0.contact } : { $0.shown }
        var table = [String: Row]()
        var order = [String]()
        for want in expected {
            let target = drawn ? want.rect : want.frame
            if table[want.kind] == nil { order.append(want.kind) }
            var row = table[want.kind] ?? Row()
            row.total += 1
            let kinds = accepted[want.kind] ?? []
            var best: (CGFloat, Item)?
            var loose: CGFloat = 0
            for item in items {
                var score = rect(item).similarity(to: target)
                // A hairline has almost no area to overlap. Judge it as a line.
                if want.kind == "rule", abs(rect(item).midY - target.midY) <= 2, rect(item).height <= 4 {
                    let shared = min(rect(item).maxX, target.maxX) - max(rect(item).minX, target.minX)
                    score = max(score, shared / max(rect(item).width, target.width))
                }
                loose = max(loose, score)
                if kinds.contains(item.kind), score > (best?.0 ?? 0) { best = (score, item) }
            }
            if loose >= 0.5 { row.any += 1 }
            if let best, best.0 >= 0.5 {
                row.right += 1
                // A paragraph is several runs; its lines are judged below.
                if drawn || !(want.kind == "text" && want.lines.count > 1) {
                    row.errors.append(edge(rect(best.1), target))
                }
                if detail {
                    let got = rect(best.1)
                    print(
                        "   ", pad(want.name, 14), pad(text(target), 34), "→", pad(text(got), 34),
                        String(
                            format: "좌 %+.1f 위 %+.1f 우 %+.1f 아래 %+.1f", got.minX - target.minX,
                            got.minY - target.minY, got.maxX - target.maxX, got.maxY - target.maxY))
                }
            } else {
                row.missed.append(want.name)
                if detail { print("   ", pad(want.name, 14), pad(text(target), 34), "→ 없음") }
            }
            table[want.kind] = row
        }
        print("── \(title)")
        if drawn, expected.count < all.count {
            print("   칠해진 범위를 아는 \(expected.count)개만 봅니다. (기본 모양 체크 상자·슬라이더 등 \(all.count - expected.count)개 제외)")
        }
        print(pad("종류", 10), pad("정답", 6), pad("종류까지 맞음", 14), pad("위치만 맞음", 12), pad("변 오차 평균", 13), "최대 · 놓친 것")
        var total = 0, right = 0, any = 0
        for kind in order {
            let row = table[kind]!
            total += row.total
            right += row.right
            any += row.any
            let mean = row.errors.isEmpty ? "-" : String(format: "%.2fpt", row.errors.reduce(0, +) / CGFloat(row.errors.count))
            let most = row.errors.max().map { String(format: "%.1fpt", $0) } ?? "-"
            print(
                pad(kind, 10), pad("\(row.total)", 6), pad("\(row.right)", 14), pad("\(row.any)", 12), pad(mean, 13),
                most, row.missed.isEmpty ? "" : "· " + row.missed.joined(separator: ", "))
        }
        print(pad("합계", 10), pad("\(total)", 6), pad("\(right)", 14), pad("\(any)", 12))
        writing(all, lines: lines, drawn: drawn, detail: detail)
    }

    /// Lines and words. A line box is taller than its ink, so after the ink
    /// has been measured only the left and right ends can be compared with
    /// a line box; the ink must then lie inside the box top to bottom.
    static func writing(_ expected: [Expected], lines: [TextLine], drawn: Bool, detail: Bool = false) {
        func summary(_ errors: [CGFloat]) -> String {
            errors.isEmpty
                ? "-"
                : String(format: "평균 %.2fpt · 최대 %.1fpt", errors.reduce(0, +) / CGFloat(errors.count), errors.max()!)
        }
        let boxes = expected.filter { !$0.ink }.flatMap(\.lines)
        let inks = expected.filter(\.ink).flatMap(\.lines)
        if !boxes.isEmpty {
            var found = 0, inside = 0
            var errors = [CGFloat]()
            for line in boxes {
                guard let best = lines.max(by: { $0.rect.similarity(to: line) < $1.rect.similarity(to: line) }),
                    best.rect.similarity(to: line) >= (drawn ? 0.25 : 0.5)
                else {
                    if detail { print("    못 찾은 줄", text(line)) }
                    continue
                }
                found += 1
                if drawn {
                    errors.append(max(abs(best.rect.minX - line.minX), abs(best.rect.maxX - line.maxX)))
                    if detail, errors.last! > 2 { print("    어긋난 줄", text(line), "→", text(best.rect)) }
                    if best.rect.minY >= line.minY - 1.5, best.rect.maxY <= line.maxY + 1.5 { inside += 1 }
                } else {
                    errors.append(edge(best.rect, line))
                }
            }
            print(
                "글줄(줄 상자 정답 \(boxes.count)줄): \(found)줄 찾음 · \(drawn ? "좌우 끝" : "네 변") 오차 \(summary(errors))"
                    + (drawn ? " · 잉크가 줄 상자 안에 든 줄 \(inside)" : ""))
        }
        if !inks.isEmpty {
            var found = 0
            var errors = [CGFloat]()
            for line in inks {
                guard let best = lines.max(by: { $0.rect.similarity(to: line) < $1.rect.similarity(to: line) }),
                    best.rect.similarity(to: line) >= 0.5
                else { continue }
                found += 1
                errors.append(edge(best.rect, line))
            }
            print("글줄(잉크 정답 \(inks.count)줄): \(found)줄 찾음 · 네 변 오차 \(summary(errors))")
        }
        let words = expected.flatMap(\.words)
        guard drawn, !words.isEmpty else { return }
        let read = lines.flatMap(\.words)
        var found = 0
        var errors = [CGFloat]()
        for word in words {
            var best: (CGFloat, CGRect)?
            for candidate in read {
                let tall = min(candidate.maxY, word.maxY) - max(candidate.minY, word.minY)
                guard tall >= min(candidate.height, word.height) * 0.5 else { continue }
                let shared = min(candidate.maxX, word.maxX) - max(candidate.minX, word.minX)
                let score = shared / (max(candidate.maxX, word.maxX) - min(candidate.minX, word.minX))
                if score > (best?.0 ?? 0) { best = (score, candidate) }
            }
            guard let best, best.0 >= 0.6 else {
                if detail {
                    print("    못 찾은 낱말", text(word), best.map { "가장 가까운 것 " + text($0.1) } ?? "")
                }
                continue
            }
            found += 1
            errors.append(max(abs(best.1.minX - word.minX), abs(best.1.maxX - word.maxX)))
        }
        print("낱말(정답 \(words.count)개): \(found)개 찾음 · 읽은 낱말 \(read.count)개 · 좌우 끝 오차 \(summary(errors))")
    }

    /// Score what another program read from a picture of the fixture's
    /// window: `LilLoop --inspect-census` prints three sets of kinds and
    /// rectangles, in points from the top-left corner of the picture.
    static func external(_ path: String, truth: Truth, detail: Bool, frame given: CGRect? = nil) {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            print("결과 파일을 읽을 수 없습니다.")
            return
        }
        // With the fixture closed, `--frame x,y,w,h` says where its window was.
        guard let frame = given ?? ScreenCensus.windows().first(where: { $0.pid == truth.pid })?.frame else {
            print("시험 창이 보이지 않습니다.")
            return
        }
        let wanted = expected(truth)
        if let times = root["milliseconds"] as? [String: Double] {
            print(times.sorted { $0.key < $1.key }.map { "\($0.key) \(String(format: "%.1f", $0.value))ms" }.joined(separator: " · "))
        }
        for name in ["surface", "census", "joined"] {
            guard let set = root[name] as? [String: Any], let rows = set["elements"] as? [[String: Any]] else { continue }
            var items = [Item](), lines = [TextLine]()
            for row in rows {
                guard let kind = row["kind"] as? String, let v = row["rect"] as? [Double], v.count == 4 else { continue }
                let rect = CGRect(x: frame.minX + v[0], y: frame.minY + v[1], width: v[2], height: v[3])
                let mapped: Kind
                switch kind {
                case "text": mapped = .text
                case "button": mapped = .button
                case "field": mapped = .field
                case "slider": mapped = .slider
                case "icon": mapped = .mark
                case "separator": mapped = .rule
                case "image": mapped = .image
                default: mapped = .box
                }
                items.append(Item(mapped, frame: rect, drawn: rect, flags: .visual))
                if mapped == .text { lines.append(TextLine(owner: items.count - 1, rect: rect)) }
            }
            report("\(name): 요소 \(items.count)개 · 글줄 \(lines.count)개", expected: wanted, items: items, lines: lines, drawn: true, detail: detail)
        }
    }

    static func run(_ arguments: Arguments) async {
        requireTrust()
        guard let path = arguments.string("truth"), let truth = Truth.load(path) else {
            print("--truth <truth.json> 이 필요합니다.")
            return
        }
        if arguments.has("wake") {
            AXCensus.wake(truth.pid)
            try? await Task.sleep(for: .milliseconds(600))
        }
        let detail = arguments.has("detail")
        if let other = arguments.string("external") {
            let v = (arguments.string("frame") ?? "").split(separator: ",").compactMap { Double($0) }
            external(
                other, truth: truth, detail: detail,
                frame: v.count == 4 ? CGRect(x: v[0], y: v[1], width: v[2], height: v[3]) : nil)
            return
        }
        var options = Scan.options(arguments)
        options.deadline = 3
        options.trace = arguments.has("trace")
        guard let reading = ScreenCensus.survey(options: options, most: 1, only: [truth.pid], hidden: true).first,
            var census = reading.census
        else {
            print("창을 읽을 수 없습니다.")
            return
        }
        // The window is captured on its own, so what covers it on screen
        // does not matter here.
        for index in census.items.indices { census.items[index].flags.remove(.covered) }
        let wanted = expected(truth)
        for note in census.notes { print("  ·", note) }
        print("읽은 요소 \(census.items.count)개 · 글줄 \(census.lines.count)개 · 요청 \(census.stats.calls)회 · \(milliseconds(census.stats.seconds))ms · 생략 \(census.stats.pruned)")
        report("손쉬운 사용만 (앱이 알려 준 틀)", expected: wanted, items: census.items, lines: census.lines, drawn: false, detail: detail)
        guard !arguments.has("no-pixels") else { return }
        do {
            let (raster, timing) = try await Capture.window(reading.window.number, frame: reading.window.frame)
            var mark = ProcessInfo.processInfo.systemUptime
            let segments = Edges.segments(in: raster)
            let edging = ProcessInfo.processInfo.systemUptime - mark
            mark = ProcessInfo.processInfo.systemUptime
            let activity = arguments.has("no-marks") ? nil : Activity.measure(raster)
            let measuring = ProcessInfo.processInfo.systemUptime - mark
            mark = ProcessInfo.processInfo.systemUptime
            var fused = census
            let result = Fusion.fuse(&fused, raster: raster, segments: segments, activity: activity)
            let fusing = ProcessInfo.processInfo.systemUptime - mark
            print(
                "화면 \(raster.width)×\(raster.height)px · 목록 \(milliseconds(timing.list))ms · 캡처 \(milliseconds(timing.shot))ms · 회색 \(milliseconds(timing.grey))ms · 직선 \(segments.count)개 \(milliseconds(edging))ms · 밀도 \(milliseconds(measuring))ms · 결합 \(milliseconds(fusing))ms"
            )
            print(
                "글과 표지를 뺀 직선 \(result.kept)개 → 선 \(result.shapes.rules.count)개 · 상자 \(result.shapes.boxes.count)개 → 변에 맞춘 요소 \(result.snapped) · 잉크로 맞춘 글 \(result.inked) · 글줄 \(result.lines) · 픽셀에만 있는 상자 \(result.boxes)(무언가 든 상자 \(fused.items.filter { $0.flags.contains(.inscribed) }.count)) · 선 \(result.rules) · 남은 표시 \(result.marks)"
            )
            report("손쉬운 사용 + 픽셀 (그려진 변)", expected: wanted, items: fused.items, lines: fused.lines, drawn: true, detail: detail)
            var shown = fused
            if arguments.has("pixels-only") {
                var bare = Census(window: census.window)
                mark = ProcessInfo.processInfo.systemUptime
                let alone = Fusion.visualOnly(&bare, raster: raster, segments: segments, activity: activity)
                let finding = ProcessInfo.processInfo.systemUptime - mark
                print(
                    "픽셀만: 상자 \(alone.boxes)개(무언가 든 상자 \(bare.items.filter { $0.flags.contains(.inscribed) }.count)개) · 선 \(alone.rules)개 · 표시 \(alone.marks)개 · 글줄 \(bare.lines.count)개 · \(milliseconds(finding))ms"
                )
                report("픽셀만", expected: wanted, items: bare.items, lines: bare.lines, drawn: true, detail: detail)
                shown = bare
            }
            if let out = arguments.string("draw") {
                var marks = Wireframe.marks(shown)
                if arguments.has("truth-marks") {
                    for want in wanted {
                        marks.append(Wireframe.Mark(want.rect, red: 0, green: 0.7, blue: 0.9, width: 0.5, dashed: true))
                    }
                }
                if let image = Wireframe.draw(marks, in: census.window, scale: 2) {
                    Wireframe.write(image, to: URL(fileURLWithPath: out))
                    print("외곽선 그림: \(out)")
                }
            }
        } catch {
            print("화면을 받을 수 없습니다: \(error)")
        }
    }
}
