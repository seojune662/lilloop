import CoreGraphics
import Foundation
import LoopCore
import Testing
import simd

@testable import LoopArt

@Suite(.serialized) struct PortraitMaterialTests {
    @Test func pairedViewsRetainEyesAndSkinAcrossBothCheeks() throws {
        let subjects: [(PortraitMaterial.Subject, Int)] = [
            (.silk, 0xAF7959), (.jet, 0xC69A7B), (.firefighter, 0xCF9377), (.soccer, 0xAF7956),
        ]
        try #require(PortraitMaterial.available)
        for (person, tone) in subjects {
            let page = try #require(PortraitMaterial.page(person, tone: tone))
            let data = try #require(page.dataProvider?.data)
            let bytes = try #require(CFDataGetBytePtr(data))
            let m = person.landmarks
            // The eyes and nose are higher on the page than the mouth.
            // A vertically flipped bitmap or an atlas indexed at the wrong
            // origin would put hair, clothing or a blank area at eye level.
            let row = Int(m.eyeFraction * Float(page.height - 1))
            let half = person == .firefighter ? 42 : 52
            for side in [-1, 1] {
                let eye = page.width / 2 + side * half
                func limits(_ x: Int, _ y: Int) -> (low: Int, high: Int) {
                    var low = 255, high = 0
                    for j in (y - 6)...(y + 6) {
                        for i in (x - 7)...(x + 7) {
                            let at = j * page.bytesPerRow + i * 4
                            let v = Int(bytes[at])
                            low = min(low, v)
                            high = max(high, v)
                        }
                    }
                    return (low, high)
                }
                let iris = limits(eye, row)
                let cheek = limits(eye, row + 42)
                #expect(iris.low + 45 < cheek.high, "No visible eye on \(person) side \(side)")
                #expect(iris.high - iris.low > 35)
                #expect(cheek.low > 35)
            }
            for y in stride(from: 0, to: page.height, by: 5) {
                let base = y * page.bytesPerRow
                let end = base + (page.width - 1) * 4
                #expect(bytes[base] == bytes[end] && bytes[base + 3] == 255)
            }
        }
    }

    @Test func eachComplexionCarriesThroughToTheMappedCheek() throws {
        var cheek = [Int]()
        for tone in PlayerTone.allCases {
            let page = try #require(PortraitMaterial.page(.soccer, tone: tone.rgb))
            let data = try #require(page.dataProvider?.data)
            let bytes = try #require(CFDataGetBytePtr(data))
            let y = Int(0.59 * Double(page.height)), x = Int(0.59 * Double(page.width))
            cheek.append(Int(bytes[y * page.bytesPerRow + 4 * x]))
        }
        #expect(cheek.count == 6)
        #expect(zip(cheek, cheek.dropFirst()).allSatisfy { $0 > $1 })
    }

    @Test(arguments: [DesktopActor.silk, .jet, .soccer, .ninja])
    func movingHeadAndCollarStayConnected(actor: DesktopActor) {
        let cast = Cast.member(actor, stage: .adult, look: .first)
        let rig = Performer(base: Biped(actor), member: cast, paint: 0)
        let collar: V =
            switch actor {
            case .ninja: V(0.005, 0.267, 0)
            case .soccer: V(0.008, 0.29, 0)
            default: V(0, 0.254, 0)
            }
        var largest: Float = 0
        for view in SurfaceView.allCases {
            for frame in 0..<36 {
                let part = CGFloat(frame) / 36
                var m = LiveMotion()
                m.heading = part * 2 * .pi
                m.gaze = sin(m.heading)
                m.stride = 2 * part
                m.pace = part
                m.seconds = Double(part) * 5
                m.air = max(0, cos(m.heading))
                let pose = rig.pose(m, view: view)
                let neck = pose.origin(.neck)
                let end = neck + pose.basis(.neck) * V(0, -0.10, 0)
                largest = max(
                    largest, simd_distance(neck, pose.point(.head, V(0.012, 0.015, 0))),
                    simd_distance(end, pose.point(.trunk, collar)))
            }
        }
        #expect(largest < 0.0001)
    }
}
