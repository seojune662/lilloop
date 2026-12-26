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
    private lazy var renderer = SkinRenderer()

    // A cost-limited NSCache can discard the newly inserted model first.
    // That would rebuild a large mesh on every displayed frame. Keep the
    // most recently used bodies, and let the panel pin its own visible one.
    private let baking = NSCondition()
    private var recent: [Prepared] = []
    private static let budget = 32 * 1024 * 1024
    private final class Bake {
        var finished = false
        var result: Prepared?
    }
    private var building: [String: Bake] = [:]
    private init() {}
    package var available: Bool { lock.withLock { renderer != nil } }
    package func prepare(_ actor: DesktopActor, stage: Stage = .adult, look: Look = .first, kit: SportsKit = SportsKit()) {
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            _ = load(actor, stage: stage, look: look, kit: kit)
        }
    }

    /// Only immutable geometry is shared. Each call supplies its own motion.
    package struct Prepared: Sendable {
        fileprivate let key: String
        fileprivate let body: Body

        package func draw(_ motion: LiveMotion, view: SurfaceView = .wall, pixels: Int = 224) -> RenderedFigure? {
            Kinetic.shared.render(body, motion, view: view, pixels: pixels)
        }
    }

    // Called with baking locked. The last entry is the most recently displayed.
    private func take(_ key: String) -> Prepared? {
        guard let i = recent.lastIndex(where: { $0.key == key }) else { return nil }
        let hit = recent[i]
        if i != recent.count - 1 {
            recent.remove(at: i)
            recent.append(hit)
        }
        return hit
    }

    package func cached(_ actor: DesktopActor, stage: Stage, look: Look, kit: SportsKit) -> Prepared? {
        let name = key(actor, stage: stage, look: look, kit: kit)
        return baking.withLock { take(name) }
    }

    package func load(
        _ actor: DesktopActor, stage: Stage, look: Look, kit: SportsKit, reusing visible: Prepared? = nil
    ) -> Prepared? {
        let name = key(actor, stage: stage, look: look, kit: kit)
        if let visible, visible.key == name { return visible }
        baking.lock()
        if let loaded = take(name) {
            baking.unlock()
            return loaded
        }
        // Waiters retain this specific upload even if subsequent selections
        // displace it before they wake. Other characters can build in parallel.
        if let pending = building[name] {
            while !pending.finished { baking.wait() }
            baking.unlock()
            return pending.result
        }
        let pending = Bake()
        building[name] = pending
        baking.unlock()

        let prepared = build(actor, stage: stage, look: look, kit: kit).map { Prepared(key: name, body: $0) }
        baking.lock()
        if let prepared {
            var cost = recent.reduce(prepared.body.cost) { $0 + $1.body.cost }
            while !recent.isEmpty && (cost > Self.budget || recent.count >= 7) {
                cost -= recent.removeFirst().body.cost
            }
            recent.append(prepared)
        }
        pending.result = prepared
        pending.finished = true
        building.removeValue(forKey: name)
        baking.broadcast()
        baking.unlock()
        return prepared
    }

    private func key(_ actor: DesktopActor, stage: Stage, look: Look, kit: SportsKit) -> String {
        if actor.playsBall {
            // Heritage is a profile choice and has no effect on the body or athletic ability.
            return "\(actor.rawValue)/\(kit.appearanceID)"
        }
        return actor == .original ? "\(actor.rawValue)\(look.id).\(stage.id)" : GuestFigure.mark(actor, in: kit)
    }

    private func build(_ actor: DesktopActor, stage: Stage, look: Look, kit: SportsKit) -> Body? {
        guard let worn = GuestFigure.worn(kit, by: actor) else {
            return build(actor, stage: stage, look: look, kit: kit, worn: nil)
        }
        // A character received with a code: this body with its model on.
        return GuestFigure.$worn.withValue(worn) {
            GuestFigure.fits(actor) ? build(actor, stage: stage, look: look, kit: kit, worn: worn) : nil
        }
    }

    private func build(
        _ actor: DesktopActor, stage: Stage, look: Look, kit: SportsKit, worn: GuestFigure.Worn?
    ) -> Body? {
        guard let resources = lock.withLock({ renderer.map { ($0.device, $0.queue) } }) else { return nil }
        let (device, queue) = resources
        let costume: any Rigging
        let pages: [CGImage]
        if actor == .original, stage == .baby, CastFigure.uses(.original), let crawler = CastFigure.crawler(look: look) {
            // Tripo's whole baby on the crawling rig (Cast/CastFigure.swift),
            // in place of the photographed one and its loft.
            costume = crawler
            pages = []
        } else if actor == .original {
            let age: Stage = stage
            let photo: (Int) -> CGImage? = { step in
                Art.photo(PortraitPose(age, .wall, .travel, tick: step), look: look)?.image
            }
            guard let side = photo(6), let front = Art.photo(PortraitPose(age, .wall, .still), look: look)?.image else {
                return nil
            }
            pages = [side, front, photo(0) ?? side, photo(12) ?? side]
            costume = age == .baby ? Crawler(side: side, look: look) : Biped(age: age, look: look, side: side)
        } else if actor.modeled || actor == .astronaut || actor == .firefighter || actor == .robot || actor == .knight
            || (actor == .ninja && (NinjaHood.page != nil || CastFigure.uses(.ninja))) {
            // These members replace the entire photographic figure. Sharing only
            // the skeleton avoids six unused atlas pages and a discarded loft.
            costume = Biped(actor)
            pages = []
        } else if actor.isBird, let skin = BirdFigure.page(actor) {
            // Tripo's bird, whole, on the shared bird rig (Cast/BirdFigure.swift):
            // its texture is the only photograph, and no loft is made under it.
            costume = Avian(actor)
            pages = [skin]
        } else if actor == .tabby, TabbyModel.page != nil {
            // Tripo's kitten, whole, on the shared rig (Cast/TabbyModel.swift):
            // no photographed coat and no loft under it.
            costume = Quadruped(actor)
            pages = []
        } else if QuadrupedFigure.loaded(actor) != nil {
            // The other four-legged animals made in Tripo, the same way
            // (Cast/QuadrupedFigure.swift).
            costume = Quadruped(actor)
            pages = []
        } else {
            let photos = ActionPhotos.shared
            guard let side = photos.shot(actor.rawValue, 11)?.image,
                let front = photos.shot(actor.rawValue, 12)?.image
            else { return nil }
            let study = [0, 8, 9, 1].map { photos.shot(actor.rawValue, $0)?.image ?? side }
            pages = [side, front] + study
            if actor.wearsGear {
                costume = Biped(actor, kit: kit)
            } else if actor.isBird {
                costume = Avian(actor)
            } else {
                costume = Quadruped(actor)
            }
        }
        // What this one character adds to the rig it shares. See Cast/Cast.swift.
        let member = Cast.member(actor, stage: stage, look: look, kit: kit)
        let rig = Performer(base: costume, member: member, paint: pages.count)
        guard let textile = Textiles(pages + member.pages()) else { return nil }
        var mesh = Skin(textile)
        rig.build(&mesh)
        return Body(device, queue: queue, mesh: mesh, rig: rig.fitted(to: mesh), grade: member.grade,
                    projection: SurfaceProjection.layout(actor, stage: stage), worn: worn)
    }
    package func draw(
        _ motion: LiveMotion, actor: DesktopActor, stage: Stage = .adult, look: Look = .first,
        view: SurfaceView = .wall, pixels: Int = 224, kit: SportsKit = SportsKit()
    ) -> RenderedFigure? {
        load(actor, stage: stage, look: look, kit: kit)?.draw(motion, view: view, pixels: pixels)
    }
    private func render(_ body: Body, _ motion: LiveMotion, view: SurfaceView, pixels: Int) -> RenderedFigure? {
        let joints = body.pose(motion, view: view).joints
        let seconds = Float(motion.act?.time ?? motion.seconds.truncatingRemainder(dividingBy: 2048))
        return lock.withLock {
            renderer?.draw(body, joints: joints, view: view, pixels: max(80, min(800, pixels)), seconds: seconds)
        }
    }
}

// Pose evaluation reads a fixed rig. Buffer uploads finish on the same
// Metal queue as rendering, and mutable encoder state lives under the lock.
private final class Body: @unchecked Sendable {
    private let rig: any Rigging
    /// The received character whose model it has on (GuestFigure).
    private let worn: GuestFigure.Worn?
    let vertices, indices: MTLBuffer
    /// What the points of a bound model follow. A stand-in for the rest.
    let influences, binds: MTLBuffer
    let cloth: MTLTexture
    let n, cost: Int
    let volumes: [AirVolume]
    let boxes: [(id: Int, p: V, r: V)]
    let grade: Grade
    let projection: [SurfaceProjection]
    func pose(_ motion: LiveMotion, view: SurfaceView) -> Skeleton {
        guard let worn else { return rig.pose(motion, view: view) }
        return GuestFigure.$worn.withValue(worn) { rig.pose(motion, view: view) }
    }
    init?(_ gpu: MTLDevice, queue: MTLCommandQueue, mesh: Skin, rig: any Rigging, grade: Grade,
          projection: [SurfaceProjection], worn: GuestFigure.Worn? = nil) {
        self.projection = projection
        self.worn = worn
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
        let blend = mesh.influences.isEmpty ? [Influence()] : mesh.influences
        guard let f = gpu.makeBuffer(bytes: blend, length: blend.count * MemoryLayout<Influence>.stride),
            let b = gpu.makeBuffer(bytes: mesh.binds, length: mesh.binds.count * MemoryLayout<BindFrame>.stride)
        else { return nil }
        influences = f; binds = b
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
        self.rig = rig; self.grade = grade; vertices = v; indices = i; cloth = t; n = mesh.indices.count
        volumes = mesh.volumes
        cost = v.length + i.length + f.length + t.allocatedSize + volumes.count * MemoryLayout<AirVolume>.stride
        boxes = mesh.regions.enumerated().compactMap { (index, box) in
            guard box.min.x.isFinite else { return nil }
            return (index, (box.max + box.min) * 0.5, (box.max - box.min) * 0.5)
        }
    }
}

private final class SkinRenderer {
    let device: MTLDevice
    let pipeline, shadowPipeline, airPipeline: MTLRenderPipelineState
    private let shadow, cameraDepth: MTLTexture
    private let library: SurfaceLibrary
    let depth, airDepth: MTLDepthStencilState
    let queue: MTLCommandQueue
    let samples: Int
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    private var surface: Canvas?
    /// One palette of joints, used again for every draw: each draw is
    /// finished before the next begins. It is too large to pass inline.
    private let palette: MTLBuffer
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
        guard
            let palette = device.makeBuffer(
                length: Bone.allCases.count * MemoryLayout<JointTransform>.stride, options: .storageModeShared)
        else { return nil }
        self.device = device; self.queue = queue; self.palette = palette
        // The light is fixed in body-height units. Reuse one depth image
        // across figures, just like the pose palette, under Kinetic's lock.
        let map = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .depth32Float, width: 512, height: 512, mipmapped: false)
        map.storageMode = .private
        map.usage = [.renderTarget, .shaderRead]
        guard let shadow = device.makeTexture(descriptor: map) else { return nil }
        self.shadow = shadow
        map.width = 640
        map.height = 640
        guard let camera = device.makeTexture(descriptor: map) else { return nil }
        cameraDepth = camera
        let assets =
            Bundle.main.url(forResource: "LilLoop_LoopArt", withExtension: "bundle").flatMap(Bundle.init(url:))
            ?? Bundle.module
        guard let surfaces = SurfaceLibrary(device, queue: queue, assets: assets),
            let source = assets.url(forResource: "Kinetic", withExtension: "metal"),
            let code = try? String(contentsOf: source, encoding: .utf8)
        else { return nil }
        self.library = surfaces
        let samples = device.supportsTextureSampleCount(4) ? 4 : 1
        self.samples = samples
        do {
            let library = try device.makeLibrary(source: code, options: nil)
            guard let vertex = library.makeFunction(name: "jointVertex"),
                let fragment = library.makeFunction(name: "jointFragment"),
                let lightVertex = library.makeFunction(name: "lightVertex"),
                let lightFragment = library.makeFunction(name: "lightFragment"),
                let airVertex = library.makeFunction(name: "airVertex"),
                let airFragment = library.makeFunction(name: "airFragment")
            else { return nil }
            let config = MTLRenderPipelineDescriptor()
            config.vertexFunction = vertex
            config.fragmentFunction = fragment
            config.rasterSampleCount = samples
            config.colorAttachments[0].pixelFormat = .rgba8Unorm
            config.depthAttachmentPixelFormat = .depth32Float
            pipeline = try device.makeRenderPipelineState(descriptor: config)
            config.vertexFunction = airVertex
            config.fragmentFunction = airFragment
            let blend = config.colorAttachments[0]!
            blend.isBlendingEnabled = true
            blend.sourceRGBBlendFactor = .one
            blend.destinationRGBBlendFactor = .oneMinusSourceAlpha
            blend.sourceAlphaBlendFactor = .one
            blend.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            airPipeline = try device.makeRenderPipelineState(descriptor: config)
            let light = MTLRenderPipelineDescriptor()
            light.vertexFunction = lightVertex
            light.fragmentFunction = lightFragment
            light.depthAttachmentPixelFormat = .depth32Float
            shadowPipeline = try device.makeRenderPipelineState(descriptor: light)
        } catch { print("Kinetic pipeline", error); return nil }
        let stencil = MTLDepthStencilDescriptor()
        stencil.depthCompareFunction = .less; stencil.isDepthWriteEnabled = true
        guard let state = device.makeDepthStencilState(descriptor: stencil) else { return nil }
        depth = state
        stencil.isDepthWriteEnabled = false
        guard let transparent = device.makeDepthStencilState(descriptor: stencil) else { return nil }
        airDepth = transparent
    }
    func draw(_ body: Body, joints: [JointTransform], view: SurfaceView, pixels n: Int, seconds: Float) -> RenderedFigure? {
        var air: [(part: AirVolume, z: Float)] = []
        var lamps = (V4.zero, V4.zero)
        if !body.volumes.isEmpty {
            for part in body.volumes {
                let j = joints[part.joint]
                guard simd_length_squared(j.x) > 0.000001 else { continue }
                let p = j.position + j.rotation * part.point
                air.append((part, p.z))
                if part.radii.w == Float(AirVolume.Medium.ember.rawValue) {
                    lamps.0 = V4(p + j.rotation.columns.1 * 0.048, simd_length(j.y))
                } else if part.radii.w == Float(AirVolume.Medium.exhaust.rawValue) {
                    let start = j.position + (p - j.position) * 0.38
                    let lamp = V4(start, -simd_length(j.x))
                    if lamps.0.w == 0 { lamps.0 = lamp } else { lamps.1 = lamp }
                }
            }
            air.sort { $0.z < $1.z }
        }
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
        let size = min(joints.count, Bone.allCases.count) * MemoryLayout<JointTransform>.stride
        joints.withUnsafeBytes { palette.contents().copyMemory(from: $0.baseAddress!, byteCount: size) }

        // Render from the light with the very same pose and textile mask.
        // A wrist can darken the sleeve under it, but transparent margins
        // of a feather and the hidden joints of a prop cast no rectangle.
        // A second depth view from the camera gives short-range occlusion
        // in the folds under arms, collars, boots, and across moving props.
        for (pass, target) in [shadow, cameraDepth].enumerated() {
            let light = MTLRenderPassDescriptor()
            light.depthAttachment.texture = target
            light.depthAttachment.loadAction = .clear
            light.depthAttachment.storeAction = .store
            light.depthAttachment.clearDepth = 1
            guard let caster = commands.makeRenderCommandEncoder(descriptor: light) else { return nil }
            caster.setRenderPipelineState(shadowPipeline)
            caster.setDepthStencilState(depth)
            caster.setVertexBuffer(body.vertices, offset: 0, index: 0)
            caster.setVertexBuffer(palette, offset: 0, index: 1)
            var camera = UInt32(pass)
            caster.setVertexBytes(&camera, length: MemoryLayout<UInt32>.stride, index: 2)
            caster.setVertexBuffer(body.influences, offset: 0, index: 5)
            caster.setVertexBuffer(body.binds, offset: 0, index: 6)
            caster.setFragmentTexture(body.cloth, index: 0)
            caster.drawIndexedPrimitives(
                type: .triangle, indexCount: body.n, indexType: .uint32, indexBuffer: body.indices, indexBufferOffset: 0)
            caster.endEncoding()
        }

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
        encoder.setVertexBuffer(palette, offset: 0, index: 1)
        var lens = V4((a + b) / (2 * k), (c + d) / (2 * k), 2 * k / Float(w), 2 * k / Float(h))
        encoder.setVertexBytes(&lens, length: MemoryLayout<V4>.stride, index: 2)
        body.projection.withUnsafeBytes { bytes in
            encoder.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 3)
        }
        encoder.setVertexBuffer(body.influences, offset: 0, index: 5)
        encoder.setVertexBuffer(body.binds, offset: 0, index: 6)
        encoder.setFragmentTexture(body.cloth, index: 0)
        encoder.setFragmentTexture(shadow, index: 1)
        encoder.setFragmentTexture(library.relief, index: 2)
        encoder.setFragmentTexture(library.room, index: 3)
        encoder.setFragmentTexture(cameraDepth, index: 4)
        var overhead: UInt32 = view == .floor ? 1 : 0
        encoder.setFragmentBytes(&overhead, length: MemoryLayout<UInt32>.stride, index: 1)
        var grade = body.grade
        encoder.setFragmentBytes(&grade, length: MemoryLayout<Grade>.stride, index: 0)
        encoder.setFragmentBytes(&lamps, length: MemoryLayout.size(ofValue: lamps), index: 2)
        encoder.drawIndexedPrimitives(
            type: .triangle, indexCount: body.n, indexType: .uint32, indexBuffer: body.indices, indexBufferOffset: 0)
        if !air.isEmpty {
            encoder.setRenderPipelineState(airPipeline)
            encoder.setDepthStencilState(airDepth)
            var time = seconds
            encoder.setFragmentBytes(&time, length: MemoryLayout<Float>.stride, index: 2)
            // Each inline Metal argument is limited to 4 KiB. Stable order is
            // retained across batches so nested droplets composite correctly.
            let batch = 4096 / MemoryLayout<AirVolume>.stride
            let parts = air.map(\.part)
            for start in stride(from: 0, to: parts.count, by: batch) {
                let slice = parts[start..<min(start + batch, parts.count)]
                slice.withUnsafeBytes { bytes in
                    encoder.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 4)
                }
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: slice.count)
            }
        }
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
