import CoreGraphics
import Foundation
import LoopArt
import LoopCore
import PlayKit
import Testing

@Suite struct ContactTests {
    @Test func measureFinger() throws {
        let area = Playground(visible: CGRect(x: 0, y: 0, width: 1600, height: 900), height: 132)
        var legacy = [CGFloat](), aligned = [CGFloat]()
        let target = CGRect(x: 490.2, y: 403.6, width: 112.3, height: 34)
        for stage in Stage.allCases {
            let old = try #require(area.reach(target, stage: stage))
            for tick in 0..<24 {
                let image = try #require(
                    Studio.shared.draw(
                        .init(stage, .wall, .reach, tick: tick),
                        features: .preset(.first), pixels: 384))
                let tip = try #require(image.indexTip, "Stage \(stage) tick \(tick)")
                let oldTip = CGPoint(x: old.foot.x - tip.x * area.height, y: old.foot.y + tip.y * area.height)
                legacy.append(oldTip.distance(to: old.target!))
                for left in [true, false] {
                    let hit = try #require(
                        Contact.place(
                            Mark(1, .button, rect: target, clip: area.visible),
                            near: CGPoint(x: 0.3, y: 0.5), in: area.visible, size: area.height, body: image.rect,
                            tip: tip, preferLeft: left))
                    #expect(hit.mirror != left)
                    #expect(area.visible.contains(hit.bounds(image.rect)))
                    let expected = target.at(left ? 0 : 1, 0.5)
                    let miss = hit.position(tip).distance(to: expected)
                    #expect(miss < 0.001)
                    aligned.append(miss)
                }
            }
            print(stage.title, "old offset at 132pt", legacy.suffix(24).reduce(0, +) / 24)
        }
        for values in [legacy, aligned] {
            print(
                "N", values.count, "mean", values.reduce(0, +) / CGFloat(values.count),
                "p95", values.sorted()[Int(CGFloat(values.count) * 0.95)], "max", values.max()!)
        }
    }
}
