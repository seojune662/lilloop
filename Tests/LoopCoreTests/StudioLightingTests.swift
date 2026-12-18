import CoreGraphics
import Foundation
import LoopCore
import Testing
import simd

@testable import LoopArt

struct StudioLightingTests {
    @Test func eachReliefMapHasDetailAndNeutralAverage() throws {
        let cloth = try #require(SurfaceLibrary.source("Tailoring", in: .module))
        let plumage = try #require(SurfaceLibrary.source("Filaments", in: .module))
        var seen = Set<Data>()
        for tile in SurfaceLibrary.Tile.allCases {
            let input = tile.rawValue < SurfaceLibrary.Tile.shortFur.rawValue ? cloth : plumage
            let values = try #require(SurfaceLibrary.heights(tile, from: input))
            #expect(values.count == SurfaceLibrary.side * SurfaceLibrary.side)
            var sum = 0, energy = 0
            for v in values {
                let delta = Int(v) - 128
                sum += delta
                energy += delta * delta
            }
            #expect(abs(sum) < 4 * values.count)
            #expect(energy > 600 * values.count)
            #expect(seen.insert(Data(values)).inserted)
        }
    }

    @Test func garmentAndWingSurfacesFollowTheirMovingJoints() {
        for actor in DesktopActor.allCases {
            let maps = SurfaceProjection.layout(actor, stage: .adult)
            #expect(maps.count == Bone.allCases.count)
            #expect(MemoryLayout<SurfaceProjection>.stride == MemoryLayout<V4>.stride * 2)
            if actor.playsBall {
                for b in AthleteTailoring.waist {
                    #expect(maps[b.rawValue].fabric == maps[Bone.trunk.rawValue].fabric)
                    #expect(maps[b.rawValue].placement == maps[Bone.trunk.rawValue].placement)
                }
                for b in AthleteTailoring.hipL + AthleteTailoring.hipR {
                    #expect(maps[b.rawValue].fabric == maps[Bone.thighL.rawValue].fabric)
                    #expect(maps[b.rawValue].placement == maps[Bone.thighL.rawValue].placement)
                }
            }
            if actor == .parrot || actor == .owl || actor == .puffin {
                for b in [Bone.armL, .armR] {
                    #expect(maps[b.rawValue].fabric.x == Float(SurfaceLibrary.Tile.flight.rawValue))
                    #expect(maps[b.rawValue].fabric.y > 0)
                }
            }
        }
    }

    @Test func feetAndPropCastLocalShadowsOnlyWhereTheyMeetTheStage() throws {
        let n = 160
        let context = try #require(CGContext(
            data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 4 * n,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        var alpha = Data(repeating: 0, count: n * n)
        for row in (n - 23)..<n {
            for x in Array(20...32) + Array(84...108) + Array(138...146) { alpha[row * n + x] = 255 }
        }
        // The body above the floor cannot fill in the gaps at the feet.
        for x in 10...147 { alpha[(n - 28) * n + x] = 255 }
        let rect = CGRect(x: -80, y: 40, width: 160, height: 160)
        let f = RenderedFigure(image: try #require(context.makeImage()), rect: rect, alpha: alpha)
        let p = try #require(f.groundContact(in: rect, floor: 40, height: 160))
        #expect(abs(p.rect.midY - 40) < 0.001)
        let pixels = try #require(p.image.dataProvider?.data)
        let bytes = try #require(CFDataGetBytePtr(pixels))
        func opacity(_ x: CGFloat) -> UInt8 {
            let column = Int((x - p.rect.minX) / p.rect.width * CGFloat(p.image.width))
            return bytes[p.image.bytesPerRow * (p.image.height / 2) + 4 * column + 3]
        }
        for x: CGFloat in [-54, 14, 62] { #expect(opacity(x) > 130) }
        for x: CGFloat in [-25, 43] { #expect(opacity(x) < 4) }
        #expect(f.groundContact(in: rect.offsetBy(dx: 0, dy: 18), floor: 40, height: 160) == nil)
        #expect(f.groundContact(in: rect, floor: 40, height: 0) == nil)
        let moved = try #require(f.groundContact(in: rect.offsetBy(dx: 41, dy: -8), floor: 32, height: 160))
        #expect(moved.rect.size == p.rect.size)
        #expect(abs(moved.rect.midX - p.rect.midX - 41) < 1e-8)
        #expect(abs(moved.rect.midY - p.rect.midY + 8) < 1e-8)
    }

    @Test func aRelaxedKneeStillFlexesAndTheSolesStayInPlace() {
        for actor in DesktopActor.allCases where actor.wearsGear {
            let rig = Biped(actor)
            var largest: Float = 0, smallest: Float = 1
            var reference: V?
            for step in 0...100 {
                var m = LiveMotion()
                m.seconds = CGFloat(step) / 10
                let sk = rig.pose(m, view: .wall)
                let heel = sk.origin(.footL)
                let hip = sk.origin(.thighL)
                if reference == nil { reference = heel }
                #expect(simd_distance(heel, reference!) < 0.000001)
                let axis = simd_normalize(heel - hip)
                let knee = sk.origin(.calfL) - hip
                let flex = simd_length(knee - axis * simd_dot(knee, axis))
                largest = max(largest, flex)
                smallest = min(smallest, flex)
            }
            #expect(smallest > 0.003, "\(actor) knee locked")
            #expect(largest < 0.042, "\(actor) still crouched")
        }
    }
}
