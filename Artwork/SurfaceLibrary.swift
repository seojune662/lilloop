import Accelerate
import CoreGraphics
import Foundation
import ImageIO
import LoopCore
import Metal

/// One set of materials for every actor. Each image stores relief separately
/// from colour so that markings, skin tones and kit printing keep their hue.
struct SurfaceLibrary {
    enum Tile: Int, CaseIterable {
        case jersey, twill, stretch, ripstop, shortFur, longFur, down, contour, flight, hair
    }

    let relief: MTLTexture
    let room: MTLTexture

    static let side = 512
    static func source(_ name: String, in bundle: Bundle) -> CGImage? {
        guard let url = bundle.url(forResource: name, withExtension: "png", subdirectory: "Media"),
            let source = CGImageSourceCreateWithURL(url as CFURL, nil)
        else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// Trim the join between reference panels before filtering. Normalizing
    /// the average to half grey keeps a fine coat neutral as it recedes.
    static func heights(_ tile: Tile, from image: CGImage) -> [UInt8]? {
        let cloth = tile.rawValue < Tile.shortFur.rawValue
        let columns = cloth ? 2 : 3
        let slot = tile.rawValue - (cloth ? 0 : Tile.shortFur.rawValue)
        let w = image.width / columns, h = image.height / 2
        let patch = CGRect(x: w * (slot % columns), y: h * (slot / columns), width: w, height: h)
        let n = side * side
        guard let crop = image.cropping(to: patch.insetBy(dx: 7, dy: 7)),
            let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
                                space: CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)!,
                                bitmapInfo: CGImageAlphaInfo.none.rawValue),
            let src = ctx.data?.assumingMemoryBound(to: UInt8.self)
        else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(crop, in: CGRect(x: 0, y: 0, width: side, height: side))
        ctx.flush()
        let count = vDSP_Length(n)
        var values = [Float](repeating: 0, count: n)
        vDSP_vfltu8(src, 1, &values, 1, count)
        var mean: Float = 0, sigma: Float = 0
        vDSP_normalize(values, 1, nil, 1, &mean, &sigma, count)
        guard sigma.isFinite && sigma > 1 else { return nil }
        var gain: Float = 36 / sigma, bias: Float = 128 - mean * gain
        values.withUnsafeMutableBufferPointer { b in
            vDSP_vsmsa(b.baseAddress!, 1, &gain, &bias, b.baseAddress!, 1, count)
        }
        var bytes = [UInt8](repeating: 0, count: n)
        vDSP_vfixru8(values, 1, &bytes, 1, count)
        return bytes
    }

    init?(_ device: MTLDevice, queue: MTLCommandQueue, assets: Bundle) {
        let side = Self.side
        let spec = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .r8Unorm, width: side, height: side, mipmapped: true)
        spec.textureType = .type2DArray
        spec.arrayLength = Tile.allCases.count
        spec.storageMode = .shared
        spec.usage = .shaderRead
        guard let t = device.makeTexture(descriptor: spec),
            let fabric = Self.source("Tailoring", in: assets), let coat = Self.source("Filaments", in: assets),
            let panorama = Self.source("HangarLight", in: assets)
        else { return nil }
        for tile in Tile.allCases {
            let image = tile.rawValue < Tile.shortFur.rawValue ? fabric : coat
            guard let data = Self.heights(tile, from: image) else { return nil }
            data.withUnsafeBytes { bytes in
                t.replace(region: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0, slice: tile.rawValue,
                          withBytes: bytes.baseAddress!, bytesPerRow: side, bytesPerImage: side * side)
            }
        }
        // Specular reflections only need low frequencies. A 1k panorama
        // covers even the largest polished visor without a large GPU upload.
        guard let ctx = CGContext(data: nil, width: 1024, height: 512, bitsPerComponent: 8, bytesPerRow: 4096,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(panorama, in: CGRect(x: 0, y: 0, width: 1024, height: 512))
        let radiance = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm_srgb, width: 1024, height: 512, mipmapped: true)
        radiance.storageMode = .shared
        radiance.usage = .shaderRead
        guard let env = device.makeTexture(descriptor: radiance), let pixels = ctx.data,
            let commands = queue.makeCommandBuffer(), let b = commands.makeBlitCommandEncoder()
        else { return nil }
        env.replace(region: MTLRegionMake2D(0, 0, 1024, 512), mipmapLevel: 0, withBytes: pixels, bytesPerRow: 4096)
        b.generateMipmaps(for: t)
        b.generateMipmaps(for: env)
        b.endEncoding()
        commands.commit()
        relief = t
        room = env
    }
}

/// Inverse patch size, offset, local nap direction and influence per joint.
/// Shared sections of a flexing spine use one continuous reference frame.
struct SurfaceProjection {
    var placement = V4.zero
    var fabric = V4.zero

    init() {}
    init(_ tile: SurfaceLibrary.Tile, _ strength: Float, width: Float, height: Float,
         top: Float = 0.5, lean: Float = 0, hem: Float = -4) {
        placement = V4(1 / width, 1 / height, top, lean)
        fabric = V4(Float(tile.rawValue), strength, hem, 0)
    }

    static func layout(_ actor: DesktopActor, stage: Stage) -> [Self] {
        var result = [Self](repeating: Self(), count: Bone.allCases.count)
        func use(_ surface: Self, _ bones: [Bone]) {
            for bone in bones { result[bone.rawValue] = surface }
        }
        let legs: [Bone] = [.thighL, .thighR, .calfL, .calfR, .shinL, .shinR]
        let arms: [Bone] = [.armL, .armR, .elbowL, .elbowR, .wristL, .wristR]
        let paws: [Bone] = [.handL, .handR, .footL, .footR]
        switch actor {
        case .tabby, .tuxedo, .siamese, .corgi, .rabbit, .fox, .panda, .raccoon:
            let long = actor == .fox || actor == .raccoon || actor == .panda || actor == .corgi
            let hair: SurfaceLibrary.Tile = long ? .longFur : .shortFur
            use(Self(hair, 0.70, width: 0.32, height: 0.36, lean: 0.60), Bone.cloth + [.trunk, .pelvis])
            use(Self(hair, 0.58, width: 0.22, height: 0.25, lean: 0.28), arms + legs + [.neck])
            use(Self(.shortFur, 0.43, width: 0.19, height: 0.22, lean: 0.35), paws + [.head, .earL, .earR])
            use(Self(hair, 0.59, width: 0.25, height: 0.26, lean: 0.36), Bone.tail)
        case .chick, .penguin, .owl, .parrot, .puffin, .mallard:
            let body: SurfaceLibrary.Tile = actor == .chick ? .down : .contour
            let (w, strength): (Float, Float) = switch actor {
            case .penguin: (0.085, 0.39)
            case .parrot: (0.215, 0.78)
            case .chick: (0.205, 0.81)
            case .owl: (0.34, 0.91)
            default: (0.24, 0.84)
            }
            // Waterproof contour feathers overlap densely on the white
            // breast. Flight feathers stay full-size on the folded wing.
            let chest: Float = actor == .puffin ? 0.095 : w
            use(Self(body, actor == .puffin ? 0.39 : strength, width: chest, height: chest, lean: actor == .mallard ? 0.68 : 0.18),
                [.trunk, .pelvis, .neck] + Bone.cloth)
            use(Self(.down, 0.62, width: 0.19, height: 0.25), [.head, .earL, .earR])
            use(Self(actor == .chick || actor == .penguin ? body : .flight, strength, width: w, height: w, lean: 0.51),
                [.wingL, .wingR, .tipL, .tipR] + Bone.tail)
            if actor == .owl || actor == .puffin || actor == .parrot {
                use(Self(.flight, 1.02, width: w, height: w, lean: 0.64), [.armL, .armR])
            }
        case .soccer, .football:
            let soccer = actor == .soccer
            use(Self(.jersey, 1.05, width: soccer ? 0.20 : 0.26, height: soccer ? 0.35 : 0.37, top: 0.90),
                [.trunk] + Array(Bone.cloth.prefix(9)))
            // Football trousers are a fine, tight knit: a small weave, not
            // the photographed folds of a loose pair of shorts.
            use(soccer ? Self(.stretch, 0.78, width: 0.19, height: 0.17) : Self(.stretch, 0.42, width: 0.05, height: 0.07),
                [.pelvis])
            use(Self(.stretch, soccer ? 0.82 : 0.42, width: soccer ? 0.128 : 0.05, height: soccer ? 0.18 : 0.07, top: 0.14,
                     hem: soccer ? -0.14 : -0.24), [.thighL, .thighR] + Array(Bone.cloth[9...16]))
            use(Self(.jersey, 0.58, width: 0.14, height: 0.16, top: 0.23, hem: soccer ? -0.075 : -0.098),
                [.armL, .armR])
        case .silk, .jet, .ninja, .astronaut, .firefighter:
            let surface: SurfaceLibrary.Tile = actor == .silk ? .stretch : actor == .astronaut ? .ripstop : .twill
            let strength: Float = actor == .astronaut ? 0.57 : actor == .ninja ? 0.68 : 1
            use(Self(surface, strength, width: 0.24, height: 0.35, top: 0.87), [.trunk])
            use(Self(surface, strength * 0.76, width: 0.18, height: 0.22, top: 0.31), [.pelvis] + legs + arms)
            if actor == .firefighter {
                for joint in FireGear.hem { result[joint.rawValue] = result[Bone.trunk.rawValue] }
            }
            if actor == .ninja {
                use(Self(.twill, 0.61, width: 0.21, height: 0.16), [.gear] + Bone.cloth)
            }
        case .original:
            use(Self(.stretch, 0.76, width: 0.30, height: 0.38, top: 0.76), [.trunk] + Bone.cloth)
            if stage != .baby {
                use(Self(.twill, 0.52, width: 0.14, height: 0.23, top: 0.1), [.thighL, .thighR, .pelvis])
            }
        case .robot, .knight, .gamst:
            // Gamst is one bound model whose texture already has its weave
            // (Kinetic.metal draws no fibre on bound points).
            break
        }
        return result
    }
}
