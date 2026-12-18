import AppKit
import CensusKit
import Foundation

/// One pass over everything that can be seen: every window asked through
/// Accessibility, and one picture of the display shared by all of them.
/// A window whose app says nothing is read from the picture alone.
enum Whole {
    static func run(_ arguments: Arguments) async {
        requireTrust()
        var options = Scan.options(arguments)
        options.deadline = arguments.double("deadline", 1)
        options.trace = arguments.has("trace")
        let runs = max(1, arguments.int("runs", 3))
        // The character's own windows are not part of what it looks at.
        let own = Set(
            NSWorkspace.shared.runningApplications.filter {
                $0.localizedName == "LIL LOOP" || $0.localizedName == "LilLoop"
            }.map(\.processIdentifier))
        var last = [(ScreenCensus.Reading, Census, Fusion.Report, Bool)]()
        var laps = [[Double]]()
        var size = (0, 0)
        for _ in 0..<runs {
            var mark = ProcessInfo.processInfo.systemUptime
            func lap() -> Double {
                let now = ProcessInfo.processInfo.systemUptime
                defer { mark = now }
                return now - mark
            }
            // Only the window in front, and only its part of the picture:
            // what a change in one window costs.
            let front = arguments.has("front")
            let readings = ScreenCensus.survey(options: options, most: front ? 1 : arguments.int("windows", 12))
                .filter { !own.contains($0.window.pid) }
            let asking = lap()
            guard
                let (raster, timing) = try? await Capture.display(
                    excluding: own, part: front ? readings.first?.window.frame : nil)
            else {
                print("화면을 받을 수 없습니다.")
                return
            }
            size = (raster.width, raster.height)
            _ = lap()
            let segments = Edges.segments(in: raster)
            let edging = lap()
            let activity = Activity.measure(raster)
            let measuring = lap()
            var read = [(ScreenCensus.Reading, Census, Fusion.Report, Bool)]()
            let blind = arguments.has("pixels-only")
            for reading in readings {
                if !blind, var census = reading.census {
                    let report = Fusion.fuse(&census, raster: raster, segments: segments, activity: activity)
                    read.append((reading, census, report, true))
                } else {
                    // Nothing was said about this window. What is drawn in
                    // it can still be found.
                    var census = Census(window: reading.window.frame)
                    ScreenCensus.markCovered(&census, covers: reading.covers)
                    let report = Fusion.visualOnly(&census, raster: raster, segments: segments, activity: activity)
                    read.append((reading, census, report, false))
                }
            }
            let fusing = lap()
            var ledges = 0
            for (_, census, _, _) in read {
                let terrain = Terrain.survey(census)
                ledges += terrain.ledges.count
                for body in Body.all { _ = terrain.offers(for: body, in: census) }
            }
            let surveying = lap()
            laps.append([asking, timing.list, timing.shot, timing.grey, edging, measuring, fusing, surveying])
            last = read
        }
        let names = ["묻기", "창 목록", "캡처", "회색", "직선", "밀도", "결합", "지형"]
        print("화면 \(size.0)×\(size.1)px · \(runs)회 중앙값(ms)")
        var sum = 0.0
        for (index, name) in names.enumerated() {
            let mid = median(laps.map { $0[index] })
            sum += mid
            print("  \(pad(name, 9)) \(milliseconds(mid))")
        }
        print("  \(pad("합계", 9)) \(milliseconds(sum))")

        print(
            pad("앱", 16), pad("종류", 9), pad("읽은 방법", 10), pad("요소", 6), pad("글줄", 6), pad("낱말", 6), pad("변 맞춤", 8),
            pad("상자", 6), pad("선", 5), pad("표시", 6), pad("윗면", 6), "장애물")
        var totals = [Int](repeating: 0, count: 8)
        var marks = [Wireframe.Mark]()
        for (reading, census, report, told) in last.reversed() { marks += Wireframe.marks(census); _ = (reading, report, told) }
        for (reading, census, report, told) in last {
            let terrain = Terrain.survey(census)
            let seen = census.items.filter { !$0.flags.contains(.covered) }.count
            let words = census.lines.reduce(0) { $0 + $1.words.count }
            let row = [
                seen, census.lines.count, words, report.snapped, report.boxes, report.rules, report.marks,
                terrain.ledges.count,
            ]
            for index in row.indices { totals[index] += row[index] }
            print(
                pad(reading.app, 16), pad(reading.toolkit.rawValue, 9), pad(told ? "앱 + 픽셀" : "픽셀만", 10),
                pad("\(row[0])", 6), pad("\(row[1])", 6), pad("\(row[2])", 6), pad("\(row[3])", 8), pad("\(row[4])", 6),
                pad("\(row[5])", 5), pad("\(row[6])", 6), pad("\(row[7])", 6), "\(terrain.obstacles.count)")
        }
        print(
            pad("합계", 16), pad("", 9), pad("", 10), pad("\(totals[0])", 6), pad("\(totals[1])", 6),
            pad("\(totals[2])", 6), pad("\(totals[3])", 8), pad("\(totals[4])", 6), pad("\(totals[5])", 5),
            pad("\(totals[6])", 6), pad("\(totals[7])", 6))

        print(pad("몸", 10), Act.allCases.map { pad($0.rawValue, 9) }.joined())
        for body in Body.all {
            var counts = [Act: Int]()
            for (_, census, _, _) in last {
                for offer in Terrain.survey(census).offers(for: body, in: census) { counts[offer.act, default: 0] += 1 }
            }
            print(pad(body.name, 10), Act.allCases.map { pad("\(counts[$0] ?? 0)", 9) }.joined())
        }
        for (reading, census, _, _) in last { for note in census.notes { print("  ·", reading.app, note) } }
        // For looking into one part of the screen: kinds and rectangles.
        if let text = arguments.string("region") {
            let n = text.split(separator: ",").compactMap { Double($0) }
            if n.count == 4 {
                let region = CGRect(x: n[0], y: n[1], width: n[2], height: n[3])
                for (reading, census, _, _) in last {
                    for (index, item) in census.items.enumerated() where item.shown.intersects(region) {
                        let r = item.contact
                        print(
                            pad(reading.app, 12), index, item.kind.rawValue,
                            String(format: "(%.0f, %.0f, %.0f×%.0f)", r.minX, r.minY, r.width, r.height),
                            "depth \(item.depth) flags \(item.flags.rawValue)")
                    }
                    for line in census.lines where line.rect.intersects(region) {
                        let r = line.rect
                        print(
                            pad(reading.app, 12), "line of", line.owner,
                            String(format: "(%.0f, %.0f, %.0f×%.0f)", r.minX, r.minY, r.width, r.height),
                            "words \(line.words.count)")
                    }
                }
            }
        }
        if let out = arguments.string("draw") {
            let frame = CGDisplayBounds(CGMainDisplayID())
            if let image = Wireframe.draw(marks, in: frame, scale: 1) {
                Wireframe.write(image, to: URL(fileURLWithPath: out))
                print("외곽선 그림: \(out)")
            }
        }
    }
}
