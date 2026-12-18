import Foundation
import CoreGraphics
import ImageIO

// Measure connected silhouettes, never a nominal grid. Tails, fingers
// and raised wings can all cross nominal cell boundaries on a photo sheet.
// This script only writes a coordinate index. It does not edit any photos.
struct Subject {
    var left = Int.max, top = Int.max, right = 0, bottom = 0
    var weight = 0, sx = 0, sy = 0
    var spans: [Int: (lo: Int, hi: Int)] = [:]

    mutating func add(x: Int, y: Int) {
        left = min(x, left)
        right = max(x, right)
        top = min(y, top)
        bottom = max(y, bottom)
        weight += 1
        sx += x
        sy += y
        let row = spans[y] ?? (lo: x, hi: x)
        spans[y] = (min(row.lo, x), max(row.hi, x))
    }

    func box(among subjects: [Subject]) -> [Int] {
        var result = [left, top, right + 1 - left, bottom + 1 - top, weight, sx / weight - left, sy / weight - top]
        // Vertically adjacent poses sometimes interlock. Their bounding
        // boxes share a thin strip of space. Exclude the other actor's
        // side of the gutter without trimming this one's ears or toes.
        for neighbor in subjects where neighbor.top != top || neighbor.left != left {
            let y0 = max(top, neighbor.top), y1 = min(bottom, neighbor.bottom)
            guard y0 <= y1, max(left, neighbor.left) <= min(right, neighbor.right) else { continue }
            var lo = Int.max, hi = 0, otherLo = Int.max, otherHi = 0
            for y in y0...y1 {
                if let a = spans[y], let b = neighbor.spans[y] {
                    lo = min(lo, a.lo)
                    hi = max(hi, a.hi)
                    otherLo = min(otherLo, b.lo)
                    otherHi = max(otherHi, b.hi)
                }
            }
            let x0: Int, x1: Int
            if hi < otherLo {
                x0 = (hi + otherLo + 1) / 2
                x1 = right + 1
            } else if otherHi < lo {
                x0 = left
                x1 = (otherHi + lo + 1) / 2
            } else {
                preconditionFailure("No clear gutter between photos at y = \(y0)...\(y1)")
            }
            if x0 < x1 { result += [x0 - left, y0 - top, x1 - x0, y1 - y0 + 1] }
        }
        return result
    }
}

struct Sheet {
    let w: Int
    let h: Int
    let mask: [UInt8]

    init(_ url: URL) throws {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
            let context = CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: image.width, space: nil,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.alphaOnly.rawValue)),
            let data = context.data
        else { throw CocoaError(.fileReadCorruptFile) }
        w = image.width
        h = image.height
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        mask = Array(UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: w * h))
    }

    func subjects(_ threshold: UInt8) -> [Subject] {
        var alpha = mask
        var regions: [Subject] = []
        var queue: [Int] = []
        for i in alpha.indices where alpha[i] > threshold {
            var subject = Subject()
            queue.append(i)
            alpha[i] = 0
            while let n = queue.popLast() {
                let x = n % w
                subject.add(x: x, y: n / w)
                for j in [n + 1, n - 1, n + w, n - w] where alpha.indices.contains(j) && alpha[j] > threshold {
                    guard abs(x - j % w) <= 1 else { continue }
                    queue.append(j)
                    alpha[j] = 0
                }
            }
            if subject.weight > 1100 { regions.append(subject) }
        }
        return regions.sorted { $0.weight > $1.weight }
    }

    func cells(_ name: String, cols: Int, rows: Int) -> [[Int]]? {
        let transparent = mask.lazy.filter { $0 < 16 }.count
        guard transparent > w * h / 6 else {
            print("Opaque matte", name, transparent)
            return nil
        }
        let expected = cols * rows
        for threshold: UInt8 in [25, 48, 88, 120, 165, 210] {
            let regions = subjects(threshold)
            if threshold == 25 && regions.count != expected {
                print(name, "found", regions.count, "expected", expected, regions.map(\.weight))
            }
            guard regions.count >= expected else { continue }
            let ordered = regions.prefix(expected).sorted { $0.top + $0.bottom < $1.top + $1.bottom }
            var cells: [[Int]] = []
            for row in 0..<rows {
                let band = ordered[(row * cols)..<((row + 1) * cols)]
                    .sorted { $0.left + $0.right < $1.left + $1.right }
                cells += band.map { $0.box(among: ordered) }
            }
            if !cells.allSatisfy({ $0[2] > 28 && $0[3] > 34 }) { continue }
            if threshold != 25 { print("Separation", name, threshold) }
            return cells
        }
        return nil
    }
}

let root = URL(fileURLWithPath: "Artwork/Media/Action", isDirectory: true)
let files = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
let arguments = Set(CommandLine.arguments.dropFirst())
let inspect = arguments.contains("--inspect")
var index: [String: [[Int]]] = [:]
var failures = 0
for file in files.sorted(by: { $0.path < $1.path }) where file.pathExtension == "png" {
    let key = file.deletingPathExtension().lastPathComponent
    if ["track", "harbor", "woods", "desk", "snow"].contains(key) { continue }
    if inspect && arguments.count > 1 && !arguments.contains(key) { continue }
    let grid: (Int, Int)
    switch key {
    case "props": grid = (5, 2)
    case "pullup", "agility": grid = (2, 4)
    case "players", "rescue", "waterbirds", "tropical", "clamber", "mantle", "flap", "flight": grid = (3, 4)
    default: grid = (4, 4)
    }
    let sheet = try Sheet(file)
    if let cells = sheet.cells(key, cols: grid.0, rows: grid.1) {
        index[key] = cells
        if inspect { print(key, sheet.w, sheet.h, cells) }
    } else {
        print("Check sheet", key)
        failures += 1
    }
}
if failures != 0 { exit(1) }
if !inspect {
    // Do not replace the working index after a partial copy of the assets.
    let expected = 20 + 5 + 6 + 6 + 1  // base, extended movement, portraits, climbs/flight, props
    guard index.count == expected else {
        print("Expected", expected, "action sheets, found", index.count)
        exit(1)
    }
    let url = root.appendingPathComponent("Atlas.json")
    let data = try JSONSerialization.data(withJSONObject: index, options: [.sortedKeys])
    if (try? Data(contentsOf: url)) != data {
        try data.write(to: url, options: .atomic)
    }
}
print(index.count, "action sheets,", index.values.map(\.count).reduce(0, +), "subjects")
