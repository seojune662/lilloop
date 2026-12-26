import Foundation
import CoreGraphics
import simd
import Metal
import LoopCore

typealias V = SIMD3<Float>
typealias V4 = SIMD4<Float>
typealias Rotation = simd_float3x3
let eye3 = matrix_identity_float3x3
let right3 = V(1,0,0), up3 = V(0,1,0), front3 = V(0,0,1)

func rot(_ axis: V, _ angle: Float) -> Rotation {
    Rotation(simd_quatf(angle: angle, axis: axis))
}
func rx(_ radians: Float) -> Rotation { rot(right3,radians) }
func ry(_ radians: Float) -> Rotation { rot(up3,radians) }
func rz(_ radians: Float) -> Rotation { rot(front3,radians) }
func tint(_ color: Int) -> V {
    V(Float(color >> 16 & 255),Float(color >> 8 & 255),Float(color & 255))/255
}
func blend(_ a: V, _ b: V, _ w: Float) -> V { a+(b-a)*w }
func axes(along axis: V, facing: V = front3) -> Rotation {
    let y = simd_normalize(axis)
    let x = simd_normalize(simd_cross(y,abs(simd_dot(y,facing)) > 0.998 ? (abs(y.x)<0.95 ? right3 : up3) : facing))
    return Rotation(columns:(x,y,simd_cross(x,y)))
}

struct Frame3 {
    var p = V.zero
    var r = eye3
    var scale: Float = 1
    init(_ origin: V = .zero,_ basis: Rotation = eye3,_ scale: Float = 1) { p=origin; r=basis; self.scale=scale }
    func at(_ d: V) -> V { p + r * (d * scale) }
    func child(_ d: V, _ basis: Rotation = eye3,_ size: Float = 1) -> Self {
        Self(at(d),r*basis,scale*size)
    }
}

enum Finish: Int { case matte, skin, face, enamel, iris, hair, cloth, lips, gloss, glint, scalp }

private struct Brush {
    var center,x,y,z,paint,form,accent: V4
}

struct Sculpture {
    var focus = SIMD2<Float>(0,42)
    var field: Float = 118
    var unit: Float = 84
    var centerAnchor = false
    fileprivate var shapes = [[Brush](),[Brush](),[Brush]()]
    fileprivate var shade = [V4]()

    mutating func occluder(_ f: Frame3, _ p: V, _ radius: Float) {
        guard shade.count<52 else {return}
        shade.append(V4(f.at(p),radius*f.scale))
    }
    mutating func orb(_ f: Frame3, _ at: V, _ radii: V, _ color: V, _ material: Finish = .matte,
                      rotation: Rotation = eye3, round: Float = 1, taper: Float = 0, arc: Float = 0,
                      shadow: Float = 0, accent: V = .zero) {
        let center = f.at(at)
        let r = f.r*rotation
        let span = simd_max(radii * f.scale,V(repeating: 0.005))
        let idx = shadow>0 && shade.count<52 ? shade.count : -1
        if idx >= 0 { shade.append(V4(center, shadow*f.scale)) }
        let size = max(span.x,span.y,span.z)
        let detail = size >= 11 ? 0 : (size>=3.9 ? 1 : 2)
        let a = V4(center,Float(idx))
        func col(_ axis:V,_ length:Float) -> V4 { V4(axis*length,1/(length*length)) }
        shapes[detail].append(Brush(center:a,x:col(r.columns.0,span.x),y:col(r.columns.1,span.y),z:col(r.columns.2,span.z),
                                    paint:V4(color,Float(material.rawValue)),form:V4(round,taper,arc,0),accent:V4(accent,0)))
    }

    mutating func span(_ f: Frame3,_ a: V,_ b: V,_ r: Float,_ color: V,_ finish:Finish,
                       to r2: Float? = nil,depth: Float = 1, arc: Float = 0, round: Float = 0.46, shadow: Bool = false,
                       facing:V=front3) {
        let d=b-a,len=simd_length(d)
        guard len>0.001 else { return }
        let top=r2 ?? r
        let radius=(r+top)*0.5
        let taper=min(0.95,max(-0.95,(top-r)/(top+r)))
        orb(f, (a+b)*0.5, V(radius,len*0.5+radius*0.72,radius*depth),color,finish,
            rotation: axes(along:d,facing:facing),round:round,taper:taper,arc:arc,shadow:shadow ? radius*0.91 : 0)
    }
    mutating func stroke(_ f:Frame3,_ a:V,_ b:V,_ c:V,_ radius:Float,_ color:V,_ finish:Finish,
                         end:Float = 0.8, segments:Int=7, depth:Float=1) {
        var pt=a, w=radius
        for i in 1...segments {
            let t=Float(i)/Float(segments), u=1-t
            let next=a*(u*u)+b*(2*t*u)+c*(t*t)
            let nextW=radius*(1+(end-1)*t)
            span(f,pt,next,w,color,finish,to:nextW,depth:depth,round:0.63)
            pt=next;w=nextW
        }
    }
}

package enum Motion:Int,Hashable,Sendable {
    case still, travel, lift, reach, delighted, sleepy, sit, balance, climb, lookUp, tease, smile
}
package struct PortraitPose: Hashable, Sendable {
    package var stage: Stage
    package var view: SurfaceView
    package var motion: Motion
    /// A loop is twenty-four phases. Walk distance and footfall use one clock.
    package var tick: Int
    package var glance: Int
    package var yaw: Int
    package init(_ stage:Stage = .baby,_ view:SurfaceView = .wall,_ motion:Motion = .still,
                 tick:Int=0,glance:Int=0,yaw:Int=0) {
        self.stage=stage
        self.view=view
        self.motion=motion
        self.tick=(tick % 24 + 24) % 24
        self.glance=max(-3,min(3,glance))
        self.yaw=yaw
    }
    var t:Float { Float(tick)*Float.pi/12 }
}

/// Normalized offsets are measured from the pivot on the floor, or from a
/// wall-view foot contact. The alpha mask and the visible sprite always match.
package struct RenderedFigure: Sendable {
    package let image:CGImage
    package let rect:CGRect
    let alpha:Data
    package func opaque(u:Double,v:Double) -> Bool {
        guard u>=0,u<1,v>=0,v<1 else {return false}
        let x=Int(u*Double(image.width)), y=image.height-1-Int(v*Double(image.height))
        return alpha[y*image.width+x]>42
    }
}

private struct Lens {
    var projection:V4
    var info:SIMD4<UInt32>
}

/// Renders offscreen only when a previously unseen pose is needed. Once a
/// cycle is warm the desktop compositor just swaps small transparent images.
package final class Studio: @unchecked Sendable {
    package static let shared = Studio()
    // Photo playback needs no Metal pipeline. All engine access is
    // protected by renderLock, including lazy initialization.
    private lazy var engine = Illustrator()
    private final class Tile:NSObject {
        let frame: RenderedFigure
        init(_ frame: RenderedFigure) {self.frame=frame}
    }
    private let frames = NSCache<NSString,Tile>()
    private let renderLock = NSLock()
    private init() {
        frames.totalCostLimit=88*1024*1024
        frames.countLimit=260
    }
    package var available:Bool {renderLock.withLock { engine != nil }}
    package func draw(_ pose:PortraitPose, features: Features, pixels: Int = 384) -> RenderedFigure? {
        let key="\(features.skin.rawValue).\(features.hair.rawValue).\(features.pigment.rawValue).\(features.iris.rawValue)/\(pose.stage.id).\(pose.view.rawValue).\(pose.motion.rawValue).\(pose.tick).\(pose.glance).\(pose.yaw).\(pixels)" as NSString
        return render(key, pixels: pixels) { Sculpture.actor(features, pose) }
    }

    package func draw(_ pose: PortraitPose, actor: DesktopActor, jump: Bool = false, pixels: Int = 384,
        kit: SportsKit? = nil)
        -> RenderedFigure?
    {
        guard actor != .original else { return nil }
        // A character received with a code is drawn from its model alone:
        // the photographs are of the one whose body it has.
        let worn = kit.flatMap { GuestFigure.worn($0, by: actor) }
        if actor.modeled || (actor.playsBall && kit != nil) || worn != nil {
            let kit = kit ?? SportsKit()
            let key = "rig/\(GuestFigure.mark(actor, in: kit))/\(kit.appearanceID)/\(pose.view.rawValue)/\(pose.motion.rawValue)/\(pose.tick)/\(pose.glance)/\(jump)/\(pixels)" as NSString
            if let cached = frames.object(forKey: key) { return cached.frame }
            if let frame = Kinetic.shared.portrait(pose, actor: actor, jump: jump, pixels: pixels, kit: kit) {
                frames.setObject(Tile(frame), forKey: key, cost: frame.image.width * frame.image.height * 5)
                return frame
            }
        }
        guard worn == nil else { return nil }
        if !actor.modeled, let photo = ActionPhotos.shared.frame(actor, pose, jump: jump) { return photo }
        // An unpackaged developer build may be missing a photo sheet.
        // Retain its articulated fallback. A release must pass checkPhotos().
        let key = "\(actor.rawValue)/\(pose.view.rawValue).\(pose.motion.rawValue).\(pose.tick).\(pose.glance).\(pose.yaw).\(jump).\(pixels)" as NSString
        return render(key, pixels: pixels) {
            var model = Sculpture()
            switch actor {
            case .tabby, .tuxedo, .siamese, .corgi, .fox, .rabbit, .panda, .raccoon:
                model.animal(actor, pose, jump: jump)
            case .penguin, .chick, .mallard, .owl, .parrot, .puffin:
                model.bird(actor, pose, jump: jump)
            default:
                model.athlete(actor, pose, jump: jump)
            }
            return model
        }
    }

    private func render(_ key: NSString, pixels: Int, make: () -> Sculpture) -> RenderedFigure? {
        if let cached=frames.object(forKey:key) {return cached.frame}
        let frame:RenderedFigure? = renderLock.withLock {
            if let cached=frames.object(forKey:key) {return cached.frame}
            guard let engine else {return nil}
            let model = make()
            guard let result=engine.draw(model,pixels:max(96,min(1600,pixels))) else {return nil}
            frames.setObject(Tile(result),forKey:key,cost:result.image.width*result.image.height*5)
            return result
        }
        return frame
    }
}

private final class Illustrator {
    private let device:MTLDevice
    private let queue:MTLCommandQueue
    private let pipeline:MTLRenderPipelineState
    private let depth:MTLDepthStencilState
    private let samples:Int
    private var buffers=[Int:Surface]()
    private let grids:[Grid]

    private struct Grid {
        let locations: MTLBuffer
        let indices: MTLBuffer
        let length:Int
        init(_ n:Int,_ m:Int,_ device:MTLDevice) {
            var points=[V4](), triangles=[UInt16]()
            for y in 0...m {
                let yAngle=Float.pi*(Float(y)/Float(m)-0.5)
                for x in 0...n {
                    let xAngle=Float(x)*2*Float.pi/Float(n)
                    points.append(V4(sin(xAngle),sin(yAngle),cos(xAngle),0))
                    if x<n && y<m {
                        let a=UInt16(y*(n+1)+x),c=a+UInt16(n+1)
                        triangles.append(contentsOf:[a,a+1,c,c,a+1,c+1])
                    }
                }
            }
            length=triangles.count
            locations = device.makeBuffer(bytes:points,length:points.count*MemoryLayout<V4>.stride)!
            indices = device.makeBuffer(bytes:triangles,length:length*2)!
        }
    }
    private struct Surface {
        let tex:MTLTexture
        let msaa:MTLTexture?
        let z:MTLTexture
        init?(_ n:Int,_ device:MTLDevice,_ samples:Int) {
            let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:n,height:n,mipmapped:false)
            desc.storageMode = .shared
            desc.usage = .renderTarget
            guard let target=device.makeTexture(descriptor:desc) else{return nil}
            tex=target
            desc.storageMode = .private
            desc.sampleCount=samples
            if samples>1 {desc.textureType = .type2DMultisample}
            msaa=samples>1 ? device.makeTexture(descriptor:desc) : nil
            desc.pixelFormat = .depth32Float
            guard let plane=device.makeTexture(descriptor:desc) else{return nil}
            z=plane
        }
    }

    init?() {
        guard let chip=MTLCreateSystemDefaultDevice(),let queue=chip.makeCommandQueue() else { return nil }
        self.device=chip
        self.queue=queue
        let assets=Bundle.main.url(forResource:"LilLoop_LoopArt",withExtension:"bundle").flatMap(Bundle.init(url:)) ?? Bundle.module
        guard let source=assets.url(forResource:"Studio",withExtension:"metal"),
              let code=try? String(contentsOf:source,encoding:.utf8) else { return nil }
        samples=chip.supportsTextureSampleCount(4) ? 4 : 1
        let config=MTLRenderPipelineDescriptor()
        do {
            let shader=try chip.makeLibrary(source:code,options:nil)
            config.vertexFunction=shader.makeFunction(name:"figureVertex")
            config.fragmentFunction=shader.makeFunction(name:"figureFragment")
            config.rasterSampleCount=samples
            config.colorAttachments[0].pixelFormat = .rgba8Unorm
            config.depthAttachmentPixelFormat = .depth32Float
            pipeline=try chip.makeRenderPipelineState(descriptor:config)
        } catch { print("Studio pipeline:",error); return nil }
        let stencil=MTLDepthStencilDescriptor()
        stencil.depthCompareFunction = .less
        stencil.isDepthWriteEnabled = true
        guard let state=chip.makeDepthStencilState(descriptor:stencil) else {return nil}
        depth=state
        grids=[Grid(62,40,chip),Grid(32,22,chip),Grid(16,12,chip)]
    }

    func draw(_ figure:Sculpture,pixels n:Int) -> RenderedFigure? {
        if buffers[n]==nil {
            if buffers.count>2 { buffers.removeAll() }
            buffers[n]=Surface(n,device,samples)
        }
        guard let s=buffers[n], let commands=queue.makeCommandBuffer() else {return nil}
        let pass=MTLRenderPassDescriptor()
        let paint=pass.colorAttachments[0]!
        paint.clearColor=MTLClearColorMake(0,0,0,0)
        paint.texture=s.msaa ?? s.tex
        paint.loadAction = .clear
        if samples>1 { paint.resolveTexture=s.tex; paint.storeAction = .multisampleResolve }
        else {paint.storeAction = .store}
        pass.depthAttachment.texture=s.z
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        pass.depthAttachment.clearDepth=1
        guard let draw=commands.makeRenderCommandEncoder(descriptor:pass) else{return nil}
        draw.setRenderPipelineState(pipeline)
        draw.setDepthStencilState(depth)
        var lens=Lens(projection:V4(figure.focus.x,figure.focus.y,2/figure.field,2/figure.field),
                      info:SIMD4<UInt32>(UInt32(figure.shade.count),0,0,0))
        draw.setVertexBytes(&lens,length:MemoryLayout<Lens>.stride,index:1)
        draw.setFragmentBytes(&lens,length:MemoryLayout<Lens>.stride,index:1)
        let shade=figure.shade.isEmpty ? [V4.zero] : figure.shade
        draw.setFragmentBytes(shade,length:shade.count*MemoryLayout<V4>.stride,index:2)
        for (grid,shapes) in zip(grids,figure.shapes) where !shapes.isEmpty {
            let chunk=device.makeBuffer(bytes:shapes,length:shapes.count*MemoryLayout<Brush>.stride)
            draw.setVertexBuffer(chunk,offset:0,index:0)
            draw.setFragmentBuffer(chunk,offset:0,index:0)
            draw.setVertexBuffer(grid.locations,offset:0,index:2)
            draw.drawIndexedPrimitives(type:.triangle,indexCount:grid.length,indexType:.uint16,indexBuffer:grid.indices,indexBufferOffset:0,instanceCount:shapes.count)
        }
        draw.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        guard commands.status == .completed else {return nil}
        var pixels=[UInt8](repeating:0,count:n*n*4)
        s.tex.getBytes(&pixels,bytesPerRow:n*4,from:MTLRegionMake2D(0,0,n,n),mipmapLevel:0)
        var x0=n,x1=0,y0=n,y1=0
        for y in 0..<n {
            for x in 0..<n where pixels[(y*n+x)*4+3]>20 {
                x0=min(x0,x);x1=max(x1,x);y0=min(y0,y);y1=max(y1,y)
            }
        }
        guard x1>x0,y1>y0 else{return nil}
        x0=max(0,x0-1);x1=min(n-1,x1+1);y0=max(0,y0-1);y1=min(n-1,y1+1)
        let w=x1-x0+1,h=y1-y0+1
        var crop=Data(capacity:w*h*4), mask=Data(capacity:w*h)
        for y in y0...y1 {
            let start=(y*n+x0)*4
            crop.append(contentsOf:pixels[start..<(start+4*w)])
            for x in 0..<w { mask.append(pixels[start+x*4+3]) }
        }
        guard let provider=CGDataProvider(data:crop as CFData),let image=CGImage(
            width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:w*4,
            space:CGColorSpace(name:CGColorSpace.sRGB)!,
            bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),
            provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent) else {return nil}
        let k=Double(figure.field)/Double(figure.unit)/Double(n)
        let cx=Double(figure.focus.x/figure.unit), cy=Double(figure.focus.y/figure.unit)
        var rect=CGRect(x:(Double(x0)-Double(n)*0.5)*k+cx, y:(Double(n)*0.5-Double(y1+1))*k+cy,
                        width:Double(w)*k,height:Double(h)*k)
        if !figure.centerAnchor { rect.origin.y=0 }
        return RenderedFigure(image:image,rect:rect,alpha:mask)
    }
}

