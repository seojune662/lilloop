import CoreGraphics
import Foundation
import LoopCore
import simd

/// Diffuse colour fields for the closed feather volumes. Small texture
/// detail is supplied by the renderer; these maps describe plumage tracts,
/// rather than carrying a second baked studio light around the body.
enum BirdMantle {
    private struct Study {
        let width:Int,height:Int,columns:Int,bytes:[UInt8]
        init(width:Int,height:Int,bytes:[UInt8],columns:Int=2) {
            self.width=width;self.height=height;self.bytes=bytes;self.columns=columns
        }
        func sample(_ column:Int,_ uv:UV)->V {
            let cw=width/columns
            let x=min(Float(cw-2),max(1,uv.x*Float(cw)))
            let y=min(Float(height-2),max(1,uv.y*Float(height)))
            let ix=Int(x),iy=Int(y),fx=x-Float(ix),fy=y-Float(iy)
            func at(_ x:Int,_ y:Int)->V {
                let i=(y*width+column*cw+x)*4
                return V(Float(bytes[i]),Float(bytes[i+1]),Float(bytes[i+2]))/255
            }
            return mix3(mix3(at(ix,iy),at(ix+1,iy),fx),mix3(at(ix,iy+1),at(ix+1,iy+1),fx),fy)
        }
    }
    private static let study:Study? = {
        guard let image=Art.coverts() else{return nil}
        let w=768,h=512
        var bytes=[UInt8](repeating:0,count:w*h*4)
        let okay=bytes.withUnsafeMutableBytes { b->Bool in
            guard let c=CGContext(data:b.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                                  space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{return false}
            c.interpolationQuality = .high;c.draw(image,in:CGRect(x:0,y:0,width:w,height:h));return true
        }
        return okay ? Study(width:w,height:h,bytes:bytes):nil
    }()
    private static let drakeStudy:Study? = {
        guard let image=Plumage.solidPhoto(.mallard,11) else{return nil}
        let w=image.width,h=image.height
        var bytes=[UInt8](repeating:0,count:w*h*4)
        let okay=bytes.withUnsafeMutableBytes { b->Bool in
            guard let c=CGContext(data:b.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                                  space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{return false}
            c.draw(image,in:CGRect(x:0,y:0,width:w,height:h));return true
        }
        return okay ? Study(width:w,height:h,bytes:bytes,columns:1):nil
    }()
    private static func noise(_ p: V) -> Float {
        let q = V(floor(p.x), floor(p.y), floor(p.z)), f = p - q
        let t = f * f * (V(repeating: 3) - 2 * f)
        func h(_ x: Int, _ y: Int, _ z: Int) -> Float {
            Plumage.chance((Int(q.x) + x) &* 73856093 ^ (Int(q.y) + y) &* 19349663 ^ (Int(q.z) + z) &* 83492791, 317)
        }
        let a = mixf(mixf(h(0,0,0), h(1,0,0), t.x), mixf(h(0,1,0), h(1,1,0), t.x), t.y)
        let b = mixf(mixf(h(0,0,1), h(1,0,1), t.x), mixf(h(0,1,1), h(1,1,1), t.x), t.y)
        return mixf(a, b, t.z)
    }

    private static func colour(_ actor: DesktopActor, _ d: V) -> V {
        let variation = noise(d * 24) - 0.5
        let fine = noise(d * 93) - 0.5
        let front = ease((d.x + 0.38) / 0.20)
        switch actor {
        case .penguin:
            let mantle = mix3(tint(0x242A2C), tint(0x363E40), 0.36 + 0.24 * d.y)
            let warm = exp(-pow((d.y - 0.73) / 0.24, 2)) * 0.46
            let breast = mix3(tint(0xE8E5DA), tint(0xD6AE64), warm)
            let apron = ease((d.x + 0.10 - 0.13 * d.y) / 0.31)
            let shoulder = ease((abs(d.z) - 0.44) / 0.28) * ease((d.y - 0.37) / 0.35)
            return mix3(mantle, breast, apron * (1 - shoulder * 0.72))
                * (1 + variation * 0.045 + fine * 0.025)
        case .puffin:
            let top = ease((d.y - 0.45) / 0.28)
            let pale = front * (1 - top)
            let back = tint(0x272C2E) * (1 + variation * 0.13)
            let breast = tint(0xEBE9DE) * (1 + variation * 0.035)
            return mix3(back, breast, pale) * (1 + fine * 0.035)
        case .parrot:
            let red = mix3(tint(0xAD211D), tint(0xCB3025), ease((d.y + 0.7) / 1.5))
            var photo=study?.sample(1,UV(0.15+0.70*(0.5+0.5*d.z),0.035+0.29*(0.5-0.5*d.y))) ?? red
            if photo.x<photo.y*1.6 {photo=red}
            return mix3(red,photo,0.62) * (1 + variation * 0.055 + fine * 0.025)
        default:
            let breast = ease((d.x - 0.10) / 0.65)
            let buff = mix3(tint(0x9A8061), tint(0xD6C39D), breast)
            let row = floor((d.y + 1) * 14)
            let lateral = atan2(d.z, max(0.05, d.x)) * 7.5 + row * 0.47
            let cell = floor(lateral), u = lateral - cell - 0.5
            let v = (d.y + 1) * 14 - row
            let seed = Int(row) * 127 + Int(cell)
            let width = 0.055 + 0.045 * Plumage.chance(seed, 322)
            let shaft = exp(-pow((u + 0.08 * sin(v * 5 + Float(seed))) / width, 2))
            let taper = ease(v / 0.20) * (1 - ease((v - 0.64) / 0.30))
            let branches = 0.42 * exp(-pow((abs(u) - (0.025 + (1 - v) * 0.19)) / 0.035, 2))
                * exp(-pow((v - 0.42) / 0.27, 2))
            let streak = sat((shaft * taper + branches) * breast * 0.73)
            let mottled = mix3(buff * (1 + variation * 0.30), tint(0x544638), streak)
            let photo=study?.sample(0,UV(0.15+abs(d.z)*0.67,0.06+(1-d.y)*0.42)) ?? mottled
            return mix3(mottled,photo,0.78*(1-breast)) * (1 + fine * 0.045)
        }
    }

    private static func field(_ actor: DesktopActor) -> CGImage? {
        let w = 512, h = 384
        var bytes = [UInt8](repeating: 255, count: w * h * 4)
        for y in 0..<h { for x in 0..<w {
            let a = (Float(x) / Float(w - 1) - 0.5) * 2 * Float.pi
            let b = (0.5 - Float(y) / Float(h - 1)) * Float.pi
            let d = V(cos(b) * cos(a), sin(b), cos(b) * sin(a))
            let c = simd_clamp(colour(actor, d), .zero, V(repeating: 1))
            let i = (y * w + x) * 4
            bytes[i] = UInt8(c.x * 255); bytes[i+1] = UInt8(c.y * 255); bytes[i+2] = UInt8(c.z * 255)
        } }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:w*4,
                       space:CGColorSpace(name:CGColorSpace.sRGB)!,
                       bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent)
    }

    /// Retain the supplied wing colour tracts without magnifying the
    /// reference's coarse, already lit contour edges into raised scales.
    private static func wing(_ actor: DesktopActor) -> CGImage? {
        guard let source = Plumage.solidPhoto(actor, 11) else { return nil }
        let w = max(1, source.width / 3), h = max(1, source.height / 3)
        guard let c = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                                space:CGColorSpace(name:CGColorSpace.sRGB)!,
                                bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.interpolationQuality = .high
        c.draw(source,in:CGRect(x:0,y:0,width:w,height:h))
        if actor == .parrot,let raw=c.data?.assumingMemoryBound(to:UInt8.self) {
            let original=Array(UnsafeBufferPointer(start:raw,count:w*h*4))
            for y in Int(Float(h)*0.55)..<h {for x in 0..<w/2 {
                let i=(y*w+x)*4
                let low=min(original[i],min(original[i+1],original[i+2]))
                let high=max(original[i],max(original[i+1],original[i+2]))
                guard low>145 && Int(high)-Int(low)<68 else{continue}
                var found=false
                for r in 1...10 where !found {
                    for (dx,dy) in [(r,0),(-r,0),(0,r),(0,-r),(r,r),(-r,-r)] {
                        let a=min(w-1,max(0,x+dx)),b=min(h-1,max(0,y+dy)),j=(b*w+a)*4
                        let rr=Int(original[j]),gg=Int(original[j+1]),bb=Int(original[j+2])
                        if rr>gg*2 || bb>rr+24 {
                            raw[i]=original[j];raw[i+1]=original[j+1];raw[i+2]=original[j+2];found=true;break
                        }
                    }
                }
                if !found {raw[i]=49;raw[i+1]=82;raw[i+2]=137}
            }}
        }
        return c.makeImage()
    }
    private static func coverts(_ column:Int)->CGImage? {
        guard let image=Art.coverts(),let crop=image.cropping(to:CGRect(x:column*image.width/2,y:0,width:image.width/2,height:image.height)),
              let c=CGContext(data:nil,width:384,height:512,bitsPerComponent:8,bytesPerRow:384*4,
                              space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{return nil}
        c.interpolationQuality = .high
        c.draw(crop,in:CGRect(x:0,y:0,width:384,height:512))
        return c.makeImage()
    }
    private static let owl = [field(.owl), wing(.owl),coverts(0)].compactMap { $0 }
    private static let puffin = [field(.puffin), wing(.puffin)].compactMap { $0 }
    private static let penguin = [field(.penguin), wing(.penguin)].compactMap { $0 }
    private static let parrot = [field(.parrot), wing(.parrot),coverts(1)].compactMap { $0 }
    static func pages(_ actor: DesktopActor) -> [CGImage] {
        switch actor { case .owl: owl; case .puffin: puffin; case .penguin: penguin; default: parrot }
    }

    private static let drake:CGImage? = {
        let w=256,h=256
        var bytes=[UInt8](repeating:255,count:w*h*4)
        for y in 0..<h {for x in 0..<w {
            let t=Float(y)/Float(h-1),a=Float(x)/Float(w-1)*2 * Float.pi
            var c=mix3(tint(0x183F35),tint(0x386344),0.5+0.5*cos(a-0.45))
            c=mix3(c,tint(0x22535C),0.16*pow(max(0,sin(a+0.4)),2))
            let base=MallardCast.Plan.head(541,246)-UV(0,0.008),top=MallardCast.Plan.head(550,126)
            let spot=mix2(base,top,t)+UV(cos(a)*0.034,0)
            let photo=drakeStudy?.sample(0,MallardCast.Plan.page(head:spot)) ?? c
            if photo.y>photo.x*1.12 && photo.y>photo.z*0.82 {c=mix3(c,photo,0.78)}
            let white=ease((t-0.17)/0.035)*(1-ease((t-0.29)/0.045))
            c=mix3(c,tint(0xDFDFCC),white*0.96)
            c=mix3(tint(0x645044),c,ease(t/0.033))
            c *= 1 + 0.035*(noise(V(cos(a)*51,sin(a)*51,t*85))-0.5)
            let i=(y*w+x)*4
            bytes[i]=UInt8(sat(c.x)*255);bytes[i+1]=UInt8(sat(c.y)*255);bytes[i+2]=UInt8(sat(c.z)*255)
        }}
        guard let source=CGDataProvider(data:Data(bytes) as CFData) else{return nil}
        return CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:w*4,
                       space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider:source,decode:nil,shouldInterpolate:true,intent:.defaultIntent)
    }()
    static func drakeNeck()->[CGImage] { [drake].compactMap{$0} }

    static func dress(_ mesh: inout Skin, actor: DesktopActor, center: V, radii: V) {
        let page = mesh.textile.swatches.count - pages(actor).count, swatch = mesh[page]
        for i in mesh.vertices.indices where Int(mesh.vertices[i].point.w) == Bone.trunk.rawValue {
            var v = mesh.vertices[i]
            let p = V(v.point.x,v.point.y,v.point.z)
            let d = simd_normalize((p - center) / radii)
            // Bilateral tracts meet at the spine without a UV wrap cutting
            // through an interior triangle and interpolating over the breast.
            let uv = swatch.tex(UV(0.5 + atan2(abs(d.z),d.x)/(2 * .pi), 0.5 - asin(max(-1,min(1,d.y)))/Float.pi))
            v.uv = V4(uv.x,uv.y,Paint.Material.photograph.rawValue,-1)
            mesh.vertices[i] = v
        }
        if actor == .owl || actor == .puffin || actor == .parrot {
            Plumage.seal(&mesh,bones:[.wingL,.wingR],source:0,filled:page+1)
        }
        if actor == .parrot && pages(actor).count == 3 {
            let coverts=mesh[mesh.textile.swatches.count-1]
            for wing in [Bone.wingL,.wingR] {
                let box=mesh.regions[wing.rawValue]
                let span=max(0.001,box.max.x-box.min.x),chord=max(0.001,box.max.y-box.min.y)
                for i in mesh.vertices.indices where Int(mesh.vertices[i].point.w)==wing.rawValue {
                    var v=mesh.vertices[i]
                    let reach=sat((box.max.x-v.point.x)/span)
                    let across=sat((v.point.y-box.min.y)/chord)
                    let uv=coverts.tex(UV(0.04+0.92*across,0.02+0.96*reach))
                    v.uv=V4(uv.x,uv.y,Paint.Material.photograph.rawValue,-1)
                    mesh.vertices[i]=v
                }
            }
        }
    }

    /// A continuous, cambered swimming foil. Its root and tip stay in the
    /// existing animated wing's axes; no additional joint is evaluated.
    static func flipper(_ mesh: inout Skin, bone: Bone, page: Int) {
        let sections:[(Float,Float,Float)] = [(0.025,0.004,0.004),(0,0.035,0.022),
            (-0.08,0.046,0.020),(-0.21,0.043,0.014),(-0.34,0.026,0.009),(-0.43,0.001,0.001)]
        let sides = 28, rows = 36
        func section(_ t:Float)->V {
            let u = min(Float(sections.count-1)-0.0001,max(0,t*Float(sections.count-1)))
            let i = Int(u), f = u-Float(i)
            func at(_ j:Int)->V { let s=sections[min(sections.count-1,max(0,j))];return V(s.0,s.1,s.2) }
            let a=at(i-1),b=at(i),c=at(i+1),d=at(i+2)
            let q0=2*b,q1=c-a,q2=2*a-5*b+4*c-d,q3 = -a+3*b-3*c+d
            let s=(q0+q1*f+q2*f*f+q3*f*f*f)*0.5
            return V(s.x,max(0.0006,s.y),max(0.0006,s.z))
        }
        var pts = [(p:V,n:V,uv:UV?)](), tris = [UInt32]()
        for j in 0...rows { for k in 0...sides {
            let t=Float(j)/Float(rows),s=section(t)
            let a = Float(k)/Float(sides)*2 * .pi
            let p = V(s.x, -0.006 + 0.020 * sin(t * .pi) + cos(a)*s.y,sin(a)*s.z)
            let n = simd_normalize(V(-0.04,cos(a)/max(0.001,s.y),sin(a)/max(0.001,s.z)))
            pts.append((p,n,UV(0.015 + Float(k)/Float(sides)*0.055,0.18+t*0.50)))
            if j<rows && k<sides {
                let q = UInt32(j*(sides+1)+k), r = UInt32(sides+1)
                tris += [q,q+1,q+r,q+1,q+r+1,q+r]
            }
        } }
        mesh.add(bone,Paint(page,0,0,gloss:0.055),points:pts,triangles:tris)
    }

    private static func fold(_ actor:DesktopActor,_ side:Float)->(V,V,Float,Float,UV,Float,Float) {
        switch actor {
        case .owl:return (V(0.10,0.31,side*0.12),V(-0.37,-0.06,side*0.085),0.105,0.040,UV(0.54,0.715),0.733,1.189)
        case .puffin:return (V(0.11,0.26,side*0.12),V(-0.27,-0.035,side*0.090),0.093,0.034,UV(0.456,0.697),0.688,1.06)
        default:return (V(0.09,0.29,side*0.115),V(-0.20,0.008,side*0.100),0.090,0.034,UV(0.63,0.739),0.625,1.679)
        }
    }
    private struct Section {
        let center:V,width:Float,depth:Float
    }
    private static func sections(_ actor:DesktopActor)->[Section] {
        let (root,tip,wide,thick,_,_,_)=fold(actor,1)
        return (0...8).map { j in
            let t=Float(j)/8,sine=sin(Float.pi*t),swell=pow(max(0.0001,sine),0.72)
            return Section(center:(tip-root)*t+V(0,0,sine*0.067),width:wide*swell,depth:thick*swell)
        }
    }
    private static let owlSections=sections(.owl),puffinSections=sections(.puffin),parrotSections=sections(.parrot)
    private static func profile(_ actor:DesktopActor)->[Section] {
        switch actor {case .owl:owlSections;case .puffin:puffinSections;default:parrotSections}
    }
    /// Closed folded wings carry the same scapular, covert and primary
    /// tracts as the flight study. They retract at the shoulder as that
    /// wing unfolds, rather than leaving a painted wing on the rib cage.
    static func foldedWings(_ mesh:inout Skin,actor:DesktopActor) {
        let rows=34,sides=28,page=mesh.textile.swatches.count-1
        for side:Float in [-1,1] {
            let bone:Bone = side > 0 ? .armL:.armR
            let (root,tip,wide,thick,hip,height,aspect)=fold(actor,side)
            let axis=simd_normalize(tip-root),across=simd_normalize(V(-axis.y,axis.x,0))
            var pts=[(p:V,n:V,uv:UV?)](),tri=[UInt32]()
            for j in 0...rows {for k in 0...sides {
                let t=Float(j)/Float(rows),a=Float(k)/Float(sides)*2 * .pi
                let swell=pow(max(0.0001,sin(.pi*t)),0.72)
                let ridge=sin(.pi*t)*0.067
                let p=mix3(root,tip,t)+across*(cos(a)*wide*swell)+V(0,0,side*(ridge+sin(a)*thick*swell))
                let n=simd_normalize(across*cos(a)+V(0,0,side*sin(a))*1.5)
                let uv:UV
                if actor == .owl || actor == .parrot {
                    uv=UV(0.5+cos(a)*0.46,t*0.96+0.02)
                } else {
                    uv=hip+UV(p.x/(height*aspect),-p.y/height)
                }
                pts.append((p-root,n,uv))
                if j<rows && k<sides {
                    let q=UInt32(j*(sides+1)+k),s=UInt32(sides+1)
                    tri += [q,q+1,q+s,q+1,q+s+1,q+s]
                }
            }}
            mesh.add(bone,Paint(page,0,0).finished(.photograph),points:pts,triangles:tri)
        }
        Plumage.contour(&mesh,bones:[.armL,.armR],density:3100,length:0.027,width:0.008,lift:0.0009,
                        flow:V(-0.9,-0.7,0),salt:449) { _,_ in true }
    }
    static func settleWings(_ sk:inout Skeleton,actor:DesktopActor) {
        for side:Float in [-1,1] {
            let folded:Bone = side > 0 ? .armL:.armR,flight:Bone = side > 0 ? .wingL:.wingR
            let (root,tip,_,_,_,_,_)=fold(actor,side)
            let extent=simd_length(sk.basis(flight).columns.0)
            // Keep the scapular mass until the primary wing has emerged;
            // an early crossfade would make the shoulder briefly vanish.
            let tucked=1-ease((extent-0.18)/0.56)
            if tucked<0.001 {sk.hide(folded);continue}
            let r=sk.basis(.trunk)
            let scale=V(simd_length(r.columns.0),simd_length(r.columns.1),simd_length(r.columns.2))*tucked
            let at=sk.point(.trunk,root),trunk=sk.turn(.trunk)
            let axis=simd_normalize(tip-root),across=simd_normalize(V(-axis.y,axis.x,0))
            let sections=profile(actor),mirror=V(1,1,side)
            func clearance(_ angle:Float)->Float {
                let turn=trunk*rz(-angle)
                let edge=(turn*(across*scale)).y
                let deep=(turn*(V(0,0,side)*scale)).y
                var floor=Float.infinity
                // Analytic lower edge of nine elliptical sections. This
                // is only an art-wing tuck; no foot or body contact moves.
                for section in sections {
                    let a=edge*section.width,b=deep*section.depth
                    let y=at.y+(turn*(section.center*mirror*scale)).y-sqrt(a*a+b*b)-0.005
                    floor=min(floor,y)
                }
                return floor
            }
            var angle:Float=0
            if clearance(0)<0.009 {
                var low:Float=0,high:Float=0.70
                for _ in 0..<7 {
                    let middle=(low+high)*0.5
                    if clearance(middle)<0.009 {low=middle}else{high=middle}
                }
                angle=high
            }
            sk.put(folded,at:at,rot:trunk*rz(-angle),scale:scale)
        }
    }
}
