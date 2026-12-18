import CoreGraphics
import Foundation
import Testing
@testable import LoopCore

/// 사용자 요청(2026-12-18): 캐릭터 크기를 조절할 수 있어야 한다.
/// The body's reach is a multiple of its own height, so the same scene,
/// scaled with the body, has to be crossed the same way at either end of
/// the range.
@Suite struct SizeTests {
    @Test func theRangeHoldsTheDefaultInWholeSteps() {
        let range = Preferences.sizes, step = Preferences.sizeStep
        #expect(range.contains(Preferences().size))
        for value in [range.lowerBound, Preferences().size, range.upperBound] {
            #expect((value / step).rounded() * step == value)
        }
    }

    @Test func theSmallestAndTheLargestBodyBothGoUpTheSameSteps() {
        for size in [Preferences.sizes.lowerBound, Preferences().size, Preferences.sizes.upperBound] {
            let h = CGFloat(size), k = h / 100
            let screen = CGRect(x: 0, y: 0, width: 1280 * k, height: 800 * k)
            let yard = Playground(visible: screen, height: h)
            let floor = yard.ground(at: 120 * k).y
            let tops = [84, 168, 252].map { floor + $0 * k }
            let stairs = Terrain(yard: yard, maps: [Landmarks(window: screen, boxes: [
                CGRect(x: 300 * k, y: floor, width: 170 * k, height: 84 * k),
                CGRect(x: 500 * k, y: floor, width: 170 * k, height: 168 * k),
                CGRect(x: 700 * k, y: floor, width: 220 * k, height: 252 * k),
            ])])
            var s = PlaySimulation(in: stairs, from: yard.ground(at: 120 * k), actor: .tabby, seed: 11)
            s.lure = CGPoint(x: 820 * k, y: tops[2] + 1.5 * h)
            var worst: CGFloat = 0, last = s.foot, arrival: CGPoint?
            for _ in 0..<(12 * 120) where arrival == nil {
                s.advance(by: 1.0 / 120)
                worst = max(worst, last.distance(to: s.foot)); last = s.foot
                if !s.isPursuing { arrival = s.foot }
            }
            #expect(arrival.map { abs($0.y - tops[2]) < 0.5 && abs($0.x - 820 * k) < 0.12 * h } == true,
                    "at \(size) it stopped at \(String(describing: arrival)), top \(tops[2])")
            // A step is a small part of a body, whatever the body's size.
            #expect(worst < 0.09 * h, "at \(size) it moved \(worst) in one step")
        }
    }
}
