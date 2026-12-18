import AppKit
import CoreGraphics
import ImageIO
import LoopCensus
import LoopCore

/// Offline replay of the window reading on a picture the operator supplies.
///
///     LilLoop --inspect-census <png> [--scale 2] [--marks out.png]
///
/// It opens no window, captures nothing and loads no profile. For each of
/// the contrast detector, the census and the two joined it prints the kinds
/// and rectangles that were found, in points from the top-left corner of
/// the picture, so the three can be scored against a fixture that knows
/// where it drew everything.
enum CensusProbe {
    @MainActor static func handles(_ arguments: [String]) -> Bool {
        #if DEBUG
        if arguments.dropFirst().first == "--check-census" {
            do { try CensusCheck.run() } catch {
                print("Census check failed:", error)
                exit(1)
            }
            return true
        }
        if arguments.dropFirst().first == "--inspect-manners" {
            do { try MannersSheet.run(Array(arguments.dropFirst(2))) } catch {
                FileHandle.standardError.write(Data("그림을 만들 수 없습니다.\n".utf8))
                exit(1)
            }
            return true
        }
        #endif
        guard arguments.dropFirst().first == "--inspect-census" else { return false }
        do { try run(Array(arguments.dropFirst(2))) } catch {
            FileHandle.standardError.write(Data("이미지를 읽을 수 없습니다.\n".utf8))
            exit(1)
        }
        return true
    }

    private static func run(_ args: [String]) throws {
        guard let path = args.first, let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
            let bitmap = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { throw CocoaError(.fileReadCorruptFile) }
        func flag(_ key: String) -> String? {
            guard let index = args.firstIndex(of: key), args.indices.contains(index + 1) else { return nil }
            return args[index + 1]
        }
        let scale = Double(flag("--scale") ?? "1") ?? 1
        guard (0.5...4).contains(scale) else { throw CocoaError(.fileReadCorruptFile) }
        let frame = CGRect(x: 0, y: 0, width: CGFloat(bitmap.width) / scale, height: CGFloat(bitmap.height) / scale)
        let runs = max(1, min(50, Int(flag("--runs") ?? "1") ?? 1))

        func rows(_ map: Landmarks) -> [[String: Any]] {
            func row(_ kind: String, _ r: CGRect) -> [String: Any] {
                ["kind": kind, "rect": [r.minX, frame.maxY - r.maxY, r.width, r.height]]
            }
            return map.elements.map { row($0.kind.rawValue, $0.rect) } + map.boxes.map { row("card", $0) }
        }
        func counts(_ map: Landmarks) -> [String: Int] {
            var table = [String: Int]()
            for element in map.elements { table[element.kind.rawValue, default: 0] += 1 }
            if !map.boxes.isEmpty { table["card"] = map.boxes.count }
            return table
        }
        func time(_ body: () throws -> Void) rethrows -> Double {
            var all = [Double]()
            for _ in 0..<runs {
                let began = ProcessInfo.processInfo.systemUptime
                try body()
                all.append(ProcessInfo.processInfo.systemUptime - began)
            }
            return all.sorted()[all.count / 2] * 1000
        }

        var layout: ScreenLayout?
        let surfaceTime = try time { layout = try SurfaceDetector.read(bitmap, bounds: frame, platforms: true) }
        var reading: CensusReading?
        let censusTime = time { reading = CensusReading.pixels(bitmap, bounds: frame) }
        guard let layout, let reading else { throw CocoaError(.fileReadCorruptFile) }
        let surface = layout.landmarks(), census = reading.landmarks()
        let joined = reading.landmarks(joining: layout)
        #if DEBUG
        if let out = flag("--marks") {
            let which = flag("--show") ?? "joined"
            try ElementInk.inspect(
                bitmap, map: which == "surface" ? surface : (which == "census" ? census : joined),
                at: URL(fileURLWithPath: out))
        }
        #endif
        let tally = reading.tally
        let report: [String: Any] = [
            "units": "points", "points": [frame.width, frame.height],
            "milliseconds": ["surface": surfaceTime, "census": censusTime],
            "tally": [
                "boxes": tally.boxes, "rules": tally.rules, "lines": tally.lines, "words": tally.words,
                "marks": tally.marks, "uprights": reading.uprights.count,
            ],
            "surface": ["counts": counts(surface), "elements": rows(surface)],
            "census": ["counts": counts(census), "elements": rows(census)],
            "joined": ["counts": counts(joined), "elements": rows(joined)],
        ]
        print(String(decoding: try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys]), as: UTF8.self))
    }
}
