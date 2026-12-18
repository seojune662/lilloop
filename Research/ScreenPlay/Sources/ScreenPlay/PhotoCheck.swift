#if DEBUG
import AppKit
import LoopArt
import LoopCore
import PlayKit

@MainActor extension Controller {
    private struct Sample {
        let picture: Photograph
        let stage: Stage
        let look: Look
        let tip: CGPoint?
    }

    /// A second experiment using exactly the renderer chosen by CompanionPanel
    /// for built-in photographs. No player uploads or live desktop involved.
    func photoCheck(in out: URL) throws {
        var samples = [Sample]()
        for look in Look.natural {
            for stage in Stage.allCases {
                let pose = PortraitPose(stage, .wall, .reach)
                guard let picture = Art.photo(pose, look: look) else {
                    print("No atlas coordinates", look.id + 1, stage.title)
                    continue
                }
                let tip = picture.pointingTip(for: pose)
                if tip == nil { print("Rejected pose", picture.key) }
                samples.append(Sample(picture: picture, stage: stage, look: look, tip: tip))
            }
        }
        guard !samples.isEmpty else { throw CocoaError(.fileNoSuchFile) }
        let count = samples.filter { $0.tip != nil }.count
        print("Poses", samples.count, "detected", count, "of", Stage.allCases.count * Look.natural.count)
        let chart = bitmap(CGSize(width: 7 * 180, height: 12 * 192), scale: 1) {
            NSColor.paper.setFill()
            Ink.cg.fill(CGRect(x: 0, y: 0, width: 7 * 180, height: 12 * 192))
            for item in samples {
                let x = CGFloat(item.stage.id * 180), y = CGFloat((11 - item.look.id) * 192)
                Ink.group(at: CGPoint(x: x + 86, y: y + 26), scale: 148) {
                    Ink.cg.draw(item.picture.image, in: item.picture.rect)
                }
                if let tip = item.tip {
                    let end = CGPoint(x: x + 86 + 148 * tip.x, y: y + 26 + 148 * tip.y)
                    Ink.box(CGRect(x: end.x - 6, y: end.y - 6, width: 12, height: 12), 6, .orange, line: 1.5)
                }
                Ink.text(item.picture.key, x + 86, y + 13, 11, .ink, center: true)
            }
        }
        try chart.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent("atlas.png"))
        guard count == Look.natural.count * Stage.allCases.count else { throw CocoaError(.fileReadCorruptFile) }
        try comparison(samples, in: out)
        var csv = "look,stage,key,tip_x,tip_y,scale,side,height,baseline_pt,measured_pt,nearest_ink_pt\n"
        let screen = CGRect(x: 0, y: 0, width: 390, height: 312)
        for scale in [1, 2] {
            var before = [CGFloat](), after = [CGFloat](), gaps = [CGFloat]()
            for item in samples {
                guard let tip = item.tip else { continue }
                for left in [false, true] {
                    let phase = Double(item.look.id % 4) / 4.0
                    let rect = CGRect(
                        x: (left ? 192 : 148) + phase, y: 164 + Double(item.stage.id % 4) / 4.0,
                        width: 50, height: 38)
                    let target = rect.at(left ? 0 : 1, 0.5)
                    let mark = Mark(1, .button, rect: rect, clip: screen)
                    let picture = item.picture
                    for height: CGFloat in [80, 132, 183] {
                        autoreleasepool {
                            guard
                                let hit = Contact.place(
                                    mark, near: .zero, in: screen, size: height, body: picture.rect,
                                    tip: tip, preferLeft: left),
                                let old = Playground(visible: screen, height: height).reach(rect, stage: item.stage)
                            else { fatalError("Bad setup") }
                            precondition(old.faceRight == left && old.target == target)
                            precondition(hit.mirror != left && hit.size == height)
                            @MainActor func error(_ pivot: CGPoint) -> (offset: CGFloat, gap: CGFloat) {
                                let rep = bitmap(screen.size, scale: CGFloat(scale)) {
                                    Ink.cg.translateBy(x: pivot.x, y: pivot.y)
                                    Ink.cg.scaleBy(x: left ? height : -height, y: height)
                                    Ink.cg.interpolationQuality = .high
                                    Ink.cg.draw(picture.image, in: picture.rect)
                                }
                                let box = hit.bounds(picture.rect).offsetBy(
                                    dx: pivot.x - hit.pivot.x, dy: pivot.y - hit.pivot.y)
                                let band: ClosedRange<CGFloat> = (item.stage == .baby ? 0.4 : 0.58)...0.985
                                guard
                                    let point = visibleTip(rep, mirror: !left, scale: scale, body: box, interval: band)
                                else { fatalError("No contact") }
                                let gap = pivot == hit.pivot ? nearestInk(to: target, in: rep, scale: scale) : 0
                                return (point.distance(to: target), gap)
                            }
                            let legacy = error(old.foot), current = error(hit.pivot)
                            csv +=
                                "\(item.look.id+1),\(item.stage.id),\(picture.key),\(tip.x),\(tip.y),\(scale),\(left ? "L":"R"),\(Int(height)),\(legacy.offset),\(current.offset),\(current.gap)\n"
                            before.append(legacy.offset)
                            after.append(current.offset)
                            gaps.append(current.gap)
                        }
                    }
                }
            }
            for a in [before, after, gaps] {
                let b = a.sorted()
                print(
                    "Scale", scale, "count", b.count, "mean", b.reduce(0, +) / CGFloat(b.count),
                    "P95", b[Int(Double(b.count) * 0.95)], "max", b.last!)
            }
            precondition(after.reduce(0, +) < before.reduce(0, +) / 8 && gaps.max()! < 2.1)
        }
        try csv.write(to: out.appendingPathComponent("photographs.csv"), atomically: true, encoding: .utf8)
    }
    /// The outermost column can switch fingers during resampling. Report
    /// distance to the nearest painted pixel separately. Keep both metrics.
    private func nearestInk(to point: CGPoint, in image: NSBitmapImageRep, scale: Int) -> CGFloat {
        let pixels = image.bitmapData!, k = CGFloat(scale)
        let x = Int(point.x * k), y = Int(point.y * k)
        var best = CGFloat.infinity
        for dy in -8...8 {
            for dx in -8...8 {
                let u = x + dx, v = y + dy
                guard u >= 0, v >= 0, u < image.pixelsWide, v < image.pixelsHigh else { continue }
                if pixels[(image.pixelsHigh - 1 - v) * image.bytesPerRow + u * 4 + 3] > 42 {
                    best = min(best, CGPoint(x: (CGFloat(u) + 0.5) / k, y: (CGFloat(v) + 0.5) / k).distance(to: point))
                }
            }
        }
        return best
    }

    private func comparison(_ samples: [Sample], in out: URL) throws {
        let chart = bitmap(CGSize(width: 904, height: 610), scale: 2) {
            let frame = CGRect(x: 0, y: 0, width: 904, height: 610)
            NSColor.paper.setFill()
            Ink.cg.fill(frame)
            Ink.text("사진에 맞춘 손끝 좌표", 32, 566, 26, .ink, weight: .heavy)
            Ink.text("내장 사진  ·  같은 키와 같은 버튼으로 비교", 32, 533, 14, .faded)
            let examples: [(Look, Stage)] = [(.third, .baby), (.first, .child), (.fifth, .senior)]
            for row in 0...1 {
                let calibrated = row == 0
                let y = CGFloat(row) * 241 + 25
                Ink.text(
                    calibrated ? "사진별 손끝 기준" : "나이별 고정 비율", 34, y + 216, 16, calibrated ? NSColor(0x16796B) : .faded,
                    weight: .bold)
                Ink.text("아기   /   어린이   /   노년", 791, y + 216, 12, .faded, center: true)
                for (i, pair) in examples.enumerated() {
                    guard let s = samples.first(where: { $0.look == pair.0 && $0.stage == pair.1 }), let tip = s.tip
                    else { continue }
                    let bx = 30 + 285 * CGFloat(i)
                    let card = CGRect(x: bx, y: y, width: 272, height: 192)
                    Ink.box(card, 20, .white)
                    Ink.box(card, 20, NSColor(0xDFE2E7), line: 1)
                    let button = CGRect(x: bx + 155, y: y + 121, width: 97, height: 36)
                    let target = button.at(0, 0.5)
                    Ink.box(button, 18, NSColor(0x306DB0))
                    Ink.text("계속", button.midX, button.midY, 14, .white, weight: .bold, center: true)
                    let height: CGFloat = 124
                    let room = CGRect(x: bx - 500, y: y - 250, width: 800, height: 600)
                    let old = Playground(visible: room, height: height).reach(button, stage: s.stage)!
                    let corrected = Contact.place(
                        Mark(0, .button, rect: button, clip: room), near: .zero, in: room,
                        size: height, body: s.picture.rect, tip: tip, preferLeft: true)!
                    let p = calibrated ? corrected.pivot : old.foot
                    Ink.oval(p.x, p.y, 35, 4, NSColor(0x252740, 0.12))
                    Ink.group(at: p, scale: height) { Ink.cg.draw(s.picture.image, in: s.picture.rect) }
                    let end = CGPoint(x: p.x + tip.x * height, y: p.y + tip.y * height)
                    if !calibrated {
                        Ink.path([end, target], NSColor(0xB24144), width: 1.3)
                    }
                    Ink.box(
                        CGRect(x: end.x - 5, y: end.y - 5, width: 10, height: 10), 5,
                        calibrated ? NSColor(0x139981) : NSColor(0xB24144), line: 1.8)
                }
            }
        }
        try chart.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent("comparison.png"))
    }
}
#endif
