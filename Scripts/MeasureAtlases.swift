import Foundation
import CoreGraphics
import ImageIO

// Record sprite coordinates only. The transparent source PNGs stay intact.
// To rebuild after changing art, run Scripts/measure.sh from the package root.
struct Region {
    var left = Int.max, top = Int.max, right = 0, bottom = 0
    var area = 0
    var height: Int { bottom - top + 1 }
    var width: Int { right - left + 1 }
    mutating func append(x: Int, y: Int) {
        left = min(left, x)
        top = min(top, y)
        right = max(right, x)
        bottom = max(bottom, y)
        area += 1
    }
}

struct Atlas {
    let width: Int
    let height: Int
    let mask: [UInt8]
    init(_ url: URL) {
        let source = CGImageSourceCreateWithURL(url as CFURL, nil)!
        let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
        width = image.width
        height = image.height
        let surface = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
            space: nil, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.alphaOnly.rawValue))!
        surface.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let pixels = surface.data!.bindMemory(to: UInt8.self, capacity: width * height)
        mask = Array(UnsafeBufferPointer(start: pixels, count: width * height))
    }

    func regions(_ minimum: UInt8) -> [Region] {
        var pixels = mask
        var found: [Region] = []
        var queue: [Int] = []
        for p in 0..<pixels.count where pixels[p] >= minimum {
            var r = Region()
            pixels[p] = 0
            queue.append(p)
            while let i = queue.popLast() {
                let x = i % width, y = i / width
                r.append(x: x, y: y)
                for j in [i - width, i - 1, i + 1, i + width] where j >= 0 && j < pixels.count && pixels[j] >= minimum {
                    if abs(x - j % width) > 1 { continue }
                    pixels[j] = 0
                    queue.append(j)
                }
            }
            if r.area > 700 { found.append(r) }
        }
        return found
    }

    func measure(_ name: String, cols: Int, rows: Int) -> [[Int]] {
        let count = cols * rows
        guard mask.lazy.filter({ $0 < 24 }).count > width * height / 7 else {
            print("CHECK", name, "background is not transparent")
            return []
        }
        var cells: [Region] = []
        for threshold: UInt8 in [42, 75, 120, 168, 210, 236] {
            let options = regions(threshold).sorted { $0.area > $1.area }
            cells = Array(options.prefix(count))
            if cells.count == count { break }
        }
        guard cells.count == count else {
            print("CHECK", name, "got", cells.count, "expected", count)
            return []
        }
        cells.sort { $0.top + $0.bottom < $1.top + $1.bottom }
        var list: [[Int]] = []
        for row in 0..<rows {
            let band = Array(cells[(row * cols)..<((row + 1) * cols)]).sorted {
                $0.left + $0.right < $1.left + $1.right
            }
            for (col, r) in band.enumerated() {
                let left = max(0, r.left - 2), top = max(0, r.top - 2)
                let w = min(width, r.right + 3) - left, h = min(height, r.bottom + 3) - top
                let long = name.hasPrefix("Journey")
                let standing =
                    long || name.hasPrefix("Quiet") || name.hasPrefix("Banter") || name == "Evening"
                    || name.hasPrefix("Sundays")
                let report =
                    standing
                    ? !(0.20...0.92).contains(Double(w) / Double(h)) : !(0.46...1.88).contains(Double(w) / Double(h))
                let play = name.hasPrefix("Play") || name.hasPrefix("Indoor"), upper = name.hasPrefix("Above")
                let moving =
                    play || upper || name.hasPrefix("Swing") || name.hasPrefix("Peek") || name == "Glimpse"
                    || name == "Sunny"
                if moving
                    && (h * 100 < (height / rows) * 44 || w * 100 < (width / cols) * 24 || h > height / rows * 148 / 100
                        || w > width / cols * 135 / 100)
                {
                    print("CHECK CELL", name, row, col, [left, top, w, h])
                    return []
                }
                if !moving && (report || h < (height / rows) * 58 / 100) {
                    print("VERIFY", name, row, col, [left, top, w, h])
                    return []
                }
                var anchor = 500
                if (long && (1...3).contains(row)) || (name.hasPrefix("Moments") && row > 0) || (play && row == 2) {
                    // Keep the weight-bearing part of the torso centered even if the hand extends.
                    var sum = 0, n = 0
                    for y in (top + h * 38 / 100)..<(top + h * 58 / 100) {
                        for x in left..<(left + w) where mask[y * width + x] > 120 {
                            sum += x - left; n += 1
                        }
                    }
                    if n > 0 { anchor = max(390, min(560, 1000 * sum / (n * w))) }
                }
                list.append([left, top, w, h, anchor])
            }
        }
        return list
    }
}
let root = URL(fileURLWithPath: "Artwork/Media", isDirectory: true)
let files = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.fileSizeKey])
var results: [String: [[Int]]] = [:]
for file in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) where file.pathExtension == "png" {
    let key = file.deletingPathExtension().lastPathComponent
    let layout: (Int, Int)
    if key.hasPrefix("Journey") {
        layout = (6, 5)
    } else if key.hasPrefix("Moments") {
        layout = (4, 3)
    } else if ["FirstLight", "WindowLight", "MorningA", "MorningB"].contains(key) {
        layout = (3, 2)
    } else if key.hasPrefix("Play") || key.hasPrefix("Indoor") {
        layout = (4, 4)
    } else if key.hasPrefix("Peek") {
        layout = (6, 4)
    } else if key == "Sunny" {
        layout = (4, 2)
    } else if key == "Glimpse" {
        layout = (4, 3)
    } else if key.hasPrefix("Above") || key.hasPrefix("Swing") {
        layout = (6, 4)
    } else if key.hasPrefix("BanterAge") {
        layout = (4, 3)
    } else if key == "Evening" || key.hasPrefix("Sundays") {
        layout = (6, 2)
    } else if key.hasPrefix("Quiet") {
        layout = (6, 3)
    } else {
        continue
    }
    guard (try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) > 0 else {
        print("Empty asset", key)
        exit(1)
    }
    let atlas = Atlas(file)
    let measurements = atlas.measure(key, cols: layout.0, rows: layout.1)
    if CommandLine.arguments.contains("--progress") && measurements.isEmpty { continue }
    guard !measurements.isEmpty else { exit(1) }
    results[key] = measurements
}
let progress = CommandLine.arguments.contains("--progress")
let expected = 40 + 2 + 12 + 12 + 6 + 3 + 2
guard progress || results.count == expected else {
    print("Expected", expected, "calibrated sprite sheets, found", results.count)
    exit(1)
}
let content = try JSONSerialization.data(withJSONObject: results, options: [.sortedKeys])
let file = progress ? URL(fileURLWithPath: ".build/Measures.json") : root.appendingPathComponent("Frames.json")
if (try? Data(contentsOf: file)) != content {
    try content.write(to: file, options: .atomic)
}
print(results.count, "atlases,", results.values.map(\.count).reduce(0, +), "frames")
