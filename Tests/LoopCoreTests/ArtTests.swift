import Testing
import Foundation
import CoreGraphics
import LoopCore
import LoopArt

@Suite struct ArtTests {
    @Test func eachLookHasRealCutoutsForItsEntireLifetime() throws {
        #expect(Look.natural.count == 12 && Look.allCases.count == 13)
        var frames = Stage.allCases.map { ArtFrame.portrait($0.id) }
        for age in 1...6 {
            frames += [.point(age), .rest(age)]
            for index in 0..<4 { frames.append(.step(age: age, frame: index)) }
        }
        for index in 0..<8 { frames += [.idle(index), .crawling(index)] }
        for index in 0..<4 { frames.append(.feeling(index)) }
        for age in 4...6 { frames.append(.tease(age)) }
        let context = try #require(
            CGContext(
                data: nil, width: 48, height: 48, bitsPerComponent: 8, bytesPerRow: 48, space: nil,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.alphaOnly.rawValue)))
        let bytes = try #require(context.data?.assumingMemoryBound(to: UInt8.self))
        let bounds = CGRect(x: 0, y: 0, width: 48, height: 48)
        var uniqueInfants = Set<Data>()
        var events = [Set<Data>](repeating: [], count: 4)
        for look in Look.natural {
            #expect(Art.image(.meadow, look: look) != nil)
            for event in 0..<4 {
                let family = try #require(Art.image(.family(event), look: look))
                #expect(abs(family.width - family.height) < 4 && family.width > 300)
                let rgb = try #require(
                    CGContext(
                        data: nil, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 128,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                rgb.draw(family, in: CGRect(x: 0, y: 0, width: 32, height: 32))
                events[event].insert(Data(bytes: rgb.data!, count: 4096))
            }
            for frame in frames {
                let label = "\(look) \(frame)"
                let image = try #require(Art.image(frame, look: look), "\(label)")
                if case .portrait = frame {
                    #expect(image.height >= 350, "Portrait \(label) \(image.height)")
                }
                #expect(image.height >= 210 && image.width >= 70, "Resolution \(label) \(image.width)×\(image.height)")
                #expect((0.35...0.65).contains(Art.anchorX(frame, look: look)))
                context.clear(bounds)
                context.draw(image, in: bounds)
                let occupied = (0..<2304).filter { bytes[$0] > 40 }.count
                #expect((455...2180).contains(occupied), "Alpha \(label) \(occupied)")
                let corners = [0, 47, 2256, 2303].filter { bytes[$0] < 60 }
                #expect(corners.count >= 2, "Corners \(label)")
                if frame == .portrait(0) { uniqueInfants.insert(Data(bytes: bytes, count: 2304)) }
            }
        }
        #expect(uniqueInfants.count == Look.natural.count)
        #expect(events.allSatisfy { $0.count == Look.natural.count })
    }
}
