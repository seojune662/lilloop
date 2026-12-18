import Foundation
import Accelerate
import CoreGraphics
import Metal
import simd
import LoopCore

protocol Rigging {
    func build(_ mesh: inout Skin)
    func pose(_ m: LiveMotion, view: SurfaceView) -> Skeleton
}

/// Static measured geometry on the GPU. At display time the only input is
/// one joint palette, together with the current orthographic camera.
package final class Kinetic: @unchecked Sendable {
    package static let shared = Kinetic()
    private let lock = NSLock()
    private let baking = NSCondition()
    private var building = Set<String>()
    private lazy var renderer = SkinRenderer()
    private let cache = NSCache<NSString, Body>()
    private init() { cache.totalCostLimit = 32 * 1024 * 1024; cache.countLimit = 7 }
    package var available: Bool { lock.withLock { renderer != nil } }
    package func prepare(_ actor: DesktopActor, stage: Stage = .adult, look: Look = .first) {
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            _ = body(actor, stage: stage, look: look)
        }
    }
    private func body(_ actor: DesktopActor, stage: Stage, look: Look) -> Body? {
        let name = (actor == .original ? "\(actor.rawValue)\(look.id).\(stage.id)" : actor.rawValue) as NSString
        if let loaded = cache.object(forKey: name) { return loaded }
        // Preparation runs on a worker. A concurrent first display should
        // reuse that upload, not manufacture a second copy on the main thread.
        let key = name as String
        baking.lock()
        while building.contains(key) { baking.wait() }
        if let loaded = cache.object(forKey: name) { baking.unlock(); return loaded }
        building.insert(key)
        baking.unlock()
        defer {
            baking.lock()
            building.remove(key)
            baking.broadcast()
            baking.unlock()
        }
        guard let resources = lock.withLock({ renderer.map { ($0.device, $0.queue) } }) else { return nil }
        let (device, queue) = resources
        let costume: any Rigging
        let pages: [CGImage]
        if actor == .original {
            let age: Stage = stage
            let photo: (Int) -> CGImage? = { step in
                Art.photo(PortraitPose(age, .wall, .travel, tick: step), look: look)?.image
            }
            guard let side = photo(6), let front = Art.photo(PortraitPose(age, .wall, .still), look: look)?.image else {
                return nil
            }
            pages = [side, front, photo(0) ?? side, photo(12) ?? side]
            costume = age == .baby ? Crawler(side: side, look: look) : Biped(age: age, look: look, side: side)
        } else {
            let photos = ActionPhotos.shared
            guard let side = photos.shot(actor.rawValue, 11)?.image,
                let front = photos.shot(actor.rawValue, 12)?.image
            else { return nil }
            let study = [0, 8, 9, 1].map { photos.shot(actor.rawValue, $0)?.image ?? side }
            pages = [side, front] + study
            if actor.wearsGear {
                costume = Biped(actor)
            } else if actor.isBird {
                costume = Avian(actor)
            } else {
                costume = Quadruped(actor)
            }
        }
        guard let textile = Textiles(pages) else { return nil }
        var mesh = Skin(textile)
        costume.build(&mesh)
        guard let result = Body(device, queue: queue, mesh: mesh, rig: costume) else { return nil }
        cache.setObject(result, forKey: name, cost: result.cost)
        return result
    }
    package func draw(
        _ motion: LiveMotion, actor: DesktopActor, stage: Stage = .adult, look: Look = .first,
        view: SurfaceView = .wall, pixels: Int = 224
    ) -> RenderedFigure? {
        guard let body = body(actor, stage: stage, look: look) else { return nil }
        let joints = body.rig.pose(motion, view: view).joints
        return lock.withLock { renderer?.draw(body, joints: joints, pixels: max(80, min(800, pixels))) }
    }
}

private final class Body {
    let rig: any Rigging
    let vertices, indices: MTLBuffer
    let cloth: MTLTexture
    let n, cost: Int
    let boxes: [(id: Int, p: V, r: V)]
    init?(_ gpu: MTLDevice, queue: MTLCommandQueue, mesh: Skin, rig: any Rigging) {
        let fabric = mesh.textile
        let texture = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm,
            width: fabric.width, height: fabric.height, mipmapped: true)
        texture.mipmapLevelCount = min(4, texture.mipmapLevelCount)
        texture.storageMode = .shared
        texture.usage = .shaderRead
        guard !mesh.vertices.isEmpty, !mesh.indices.isEmpty,
            let v = gpu.makeBuffer(bytes: mesh.vertices, length: mesh.vertices.count * MemoryLayout<MeshPoint>.stride),
            let i = gpu.makeBuffer(bytes: mesh.indices, length: mesh.indices.count * 4),
            let t = gpu.makeTexture(descriptor: texture)
        else { return nil }
        fabric.pixels.withUnsafeBytes {
            t.replace(
                region: MTLRegionMake2D(0, 0, fabric.width, fabric.height), mipmapLevel: 0,
                withBytes: $0.baseAddress!, bytesPerRow: fabric.width * 4)
        }
        // Prefilter high-frequency fur and cloth once. Subpixel movement
        // should not resample a different unfiltered stripe every refresh.
        guard let upload = queue.makeCommandBuffer(), let filter = upload.makeBlitCommandEncoder() else { return nil }
        filter.generateMipmaps(for: t)
        filter.endEncoding()
        upload.commit()
        self.rig = rig; vertices = v; indices = i; cloth = t; n = mesh.indices.count
        cost = v.length + i.length + t.allocatedSize
        boxes = mesh.regions.enumerated().compactMap { (index, box) in
            guard box.min.x.isFinite else { return nil }
            return (index, (box.max + box.min) * 0.5, (box.max - box.min) * 0.5)
        }
    }
}

private final class SkinRenderer {
    let device: MTLDevice
    let pipeline: MTLRenderPipelineState
    let depth: MTLDepthStencilState
    let queue: MTLCommandQueue
    let samples: Int
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    private var surface: Canvas?
    struct Canvas {
        let paint, depth: MTLTexture
        let msaa: MTLTexture?
        init?(_ device: MTLDevice, _ samples: Int, _ width: Int, _ height: Int) {
            let desc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba8Unorm, width: width, height: height, mipmapped: false)
            desc.storageMode = .shared; desc.usage = .renderTarget
            guard let paint = device.makeTexture(descriptor: desc) else { return nil }
            self.paint = paint
            desc.storageMode = .private
            desc.sampleCount = samples
            if samples > 1 { desc.textureType = .type2DMultisample }
            msaa = samples > 1 ? device.makeTexture(descriptor: desc) : nil
            if samples > 1 && msaa == nil { return nil }
            desc.pixelFormat = .depth32Float
            guard let depth = device.makeTexture(descriptor: desc) else { return nil }
            self.depth = depth
        }
    }
    init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { return nil }
        self.device = device; self.queue = queue
        let assets =
            Bundle.main.url(forResource: "LilLoop_LoopArt", withExtension: "bundle").flatMap(Bundle.init(url:))
            ?? Bundle.module
        guard let source = assets.url(forResource: "Kinetic", withExtension: "metal"),
            let code = try? String(contentsOf: source, encoding: .utf8)
        else { return nil }
        let samples = device.supportsTextureSampleCount(4) ? 4 : 1
        self.samples = samples
        do {
            let library = try device.makeLibrary(source: code, options: nil)
            let config = MTLRenderPipelineDescriptor()
            config.vertexFunction = library.makeFunction(name: "jointVertex")
            config.fragmentFunction = library.makeFunction(name: "jointFragment")
            config.rasterSampleCount = samples
            config.colorAttachments[0].pixelFormat = .rgba8Unorm
            config.depthAttachmentPixelFormat = .depth32Float
            pipeline = try device.makeRenderPipelineState(descriptor: config)
        } catch { print("Kinetic pipeline", error); return nil }
        let stencil = MTLDepthStencilDescriptor()
        stencil.depthCompareFunction = .less; stencil.isDepthWriteEnabled = true
        guard let state = device.makeDepthStencilState(descriptor: stencil) else { return nil }
        depth = state
    }
    func draw(_ body: Body, joints: [JointTransform], pixels n: Int) -> RenderedFigure? {
        var bounds = Region()
        for box in body.boxes {
            let bone = joints[box.id], r = bone.rotation
            let p = bone.position + r * box.p
            let e = abs3(r.columns.0) * box.r.x + abs3(r.columns.1) * box.r.y + abs3(r.columns.2) * box.r.z
            bounds.add(p - e); bounds.add(p + e)
        }
        let k = Float(n)
        guard bounds.min.x.isFinite, bounds.max.x.isFinite, bounds.min.y.isFinite, bounds.max.y.isFinite else {
            return nil
        }
        let a = floor(bounds.min.x * k) - 2, b = ceil(bounds.max.x * k) + 2
        let c = floor(bounds.min.y * k) - 2, d = ceil(bounds.max.y * k) + 2
        guard b > a, d > c, b - a < 3600, d - c < 3600 else { return nil }
        let w = Int(b - a), h = Int(d - c)
        if surface == nil || w > surface!.paint.width || h > surface!.paint.height
            || surface!.paint.width * surface!.paint.height > max(750000, w * h * 7)
        {
            let nx = max(w + 64, min(2 * n, surface?.paint.width ?? 0))
            let ny = max(h + 64, min(2 * n, surface?.paint.height ?? 0))
            surface = Canvas(device, samples, (nx + 63) / 64 * 64, (ny + 63) / 64 * 64)
        }
        guard let s = surface, let commands = queue.makeCommandBuffer() else { return nil }
        let pass = MTLRenderPassDescriptor()
        let paint = pass.colorAttachments[0]!
        paint.clearColor = MTLClearColorMake(0, 0, 0, 0)
        paint.texture = s.msaa ?? s.paint; paint.loadAction = .clear
        if samples > 1 {
            paint.resolveTexture = s.paint; paint.storeAction = .multisampleResolve
        } else {
            paint.storeAction = .store
        }
        pass.depthAttachment.texture = s.depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        pass.depthAttachment.clearDepth = 1
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        encoder.setViewport(MTLViewport(originX: 0, originY: 0, width: Double(w), height: Double(h), znear: 0, zfar: 1))
        encoder.setRenderPipelineState(pipeline)
        encoder.setDepthStencilState(depth)
        encoder.setVertexBuffer(body.vertices, offset: 0, index: 0)
        encoder.setVertexBytes(joints, length: joints.count * MemoryLayout<JointTransform>.stride, index: 1)
        var lens = V4((a + b) / (2 * k), (c + d) / (2 * k), 2 * k / Float(w), 2 * k / Float(h))
        encoder.setVertexBytes(&lens, length: MemoryLayout<V4>.stride, index: 2)
        encoder.setFragmentTexture(body.cloth, index: 0)
        encoder.drawIndexedPrimitives(
            type: .triangle, indexCount: body.n, indexType: .uint32, indexBuffer: body.indices, indexBufferOffset: 0)
        encoder.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        guard commands.status == .completed else { return nil }
        var color = Data(count: w * h * 4), mask = Data(count: w * h)
        color.withUnsafeMutableBytes { src in
            s.paint.getBytes(src.baseAddress!, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
            mask.withUnsafeMutableBytes { dst in
                var rgba = vImage_Buffer(data: src.baseAddress!, height: UInt(h), width: UInt(w), rowBytes: w * 4)
                var alpha = vImage_Buffer(data: dst.baseAddress!, height: UInt(h), width: UInt(w), rowBytes: w)
                _ = vImageExtractChannel_ARGB8888(&rgba, &alpha, 3, vImage_Flags(kvImageNoFlags))
            }
        }
        guard let provider = CGDataProvider(data: color as CFData),
            let frame = CGImage(
                width: w, height: h,
                bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: space,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider,
                decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        let rect = CGRect(
            x: CGFloat(a / k), y: CGFloat(c / k), width: CGFloat(w) / CGFloat(n), height: CGFloat(h) / CGFloat(n))
        return RenderedFigure(image: frame, rect: rect, alpha: mask)
    }
    private func abs3(_ p: V) -> V { V(abs(p.x), abs(p.y), abs(p.z)) }
}
