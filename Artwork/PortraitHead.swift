import CoreGraphics
import Foundation
import Vision
import LoopCore
import simd

/// The walking Original portraits share one anatomical coordinate system.
/// The frontal photograph sets feature spacing and the face texture. The
/// profile photograph, stood upright again when it was taken looking up,
/// dresses the ear, the hair and the back of the head.
struct PortraitHead {
    struct Guide {
        var left=UV(0.40,0.070),right=UV(0.60,0.070)
        var nose=UV(0.50,0.100),mouth=UV(0.50,0.128)
        var chin:Float=0.153
        var axis:Float {(left.x+right.x)*0.5}
        var skin:UV {UV(left.x*0.76+nose.x*0.24,nose.y+0.002)}
        var eyes:Float {(left.y+right.y)*0.5}
    }
    /// Upright head coordinates (x forward from the study's head pivot, in
    /// heights, and a row of the front study) to a place on the profile.
    struct Profile {
        var eye:UV
        var row:Float
        var turn:Float
        let pivot,ratio:Float
        func photo(_ x:Float,_ v:Float)->UV {
            let dx=x-(eye.x-pivot)*ratio,dv=v-row
            let c=cos(turn),s=sin(turn)
            return UV(eye.x+(dx*c+dv*s)/ratio,eye.y+dv*c-dx*s)
        }
    }
    let age:Stage
    let study:Biped.Study
    let front,side:Swatch
    let guide:Guide
    let profile:Profile

    static func pigment(_ page:Swatch,_ uv:UV)->V {
        let x=min(Int(page.size.x)-1,max(0,Int(uv.x*page.size.x)))
        let y=min(Int(page.size.y)-1,max(0,Int(uv.y*page.size.y)))
        let i=page.offset+y*page.rowBytes+x*4
        return page.data.withUnsafeBytes {p in
            let bytes=p.bindMemory(to:UInt8.self)
            return V(Float(bytes[i]),Float(bytes[i+1]),Float(bytes[i+2]))/255
        }
    }

    static func sameSkin(_ page:Swatch,_ a:UV,_ b:UV)->Bool {
        let x=pigment(page,a),y=pigment(page,b)
        guard simd_length_squared(x)>0.002,simd_length_squared(y)>0.002 else{return false}
        return simd_distance(simd_normalize(x),simd_normalize(y))<0.16
    }

    init(age:Stage,study:Biped.Study,front:Swatch,side:Swatch) {
        self.age=age;self.study=study;self.front=front;self.side=side
        let guide=Self.measure(front) ?? {
            var g=Guide()
            if age == .toddler {
                g.left.y=0.092;g.right.y=0.092;g.nose.y=0.130;g.mouth.y=0.162;g.chin=0.194
            }
            return g
        }()
        self.guide=guide
        var profile=Profile(eye:UV(study.head.x,guide.eyes),row:guide.eyes,turn:0,pivot:study.head.x,ratio:side.ratio)
        if let marks=Self.landmarks(side,scale:4) {
            let eye=(marks.left+marks.right)*0.5
            // Upright adults measure about 15 degrees from the eye forward to
            // the lips. A larger angle is a head tipped back in the stride.
            let angle=atan2((marks.mouth.x-eye.x)*side.ratio,marks.mouth.y-eye.y)-15 * Float.pi/180
            let dead:Float=3 * Float.pi/180
            let turn=abs(angle)<dead ? 0:angle-(angle>0 ? dead:-dead)
            profile.eye=eye
            profile.turn=min(24 * Float.pi/180,max(-8 * Float.pi/180,turn))
        }
        self.profile=profile
    }

    /// Measured once while a model is built, on the existing small head
    /// crop. No image analysis or mesh work runs during animation.
    private static func measure(_ page:Swatch)->Guide? {
        guard let marks=landmarks(page,scale:1),(0.10...0.27).contains(marks.chin) else{return nil}
        return Guide(left:marks.left,right:marks.right,nose:marks.nose,mouth:marks.mouth,chin:marks.chin)
    }

    struct Marks:Sendable {
        var left,right,nose,mouth:UV
        var chin:Float
    }

    /// The head band of a study, as its survey key. The scale of the
    /// measurement is part of the key: a page is surveyed as a front or a
    /// profile.
    static func surveyKey(_ page:Swatch,scale:Int)->UInt64 {
        let width=Int(page.size.x),height=max(1,Int(page.size.y*(scale==1 ? 0.28:0.30)))
        var hash:UInt64=0xcbf29ce484222325 &+ UInt64(scale)
        page.data.withUnsafeBytes {p in
            let bytes=p.bindMemory(to:UInt8.self)
            for y in 0..<height {
                let row=page.offset+y*page.rowBytes
                guard row+width*4<=bytes.count else{break}
                for i in row..<(row+width*4) {hash=(hash^UInt64(bytes[i]))&*0x100000001b3}
            }
        }
        return hash
    }

    /// Landmarks from the survey of the bundled studies, or measured by
    /// Vision for a study the survey does not know.
    static func landmarks(_ page:Swatch,scale:Int)->Marks? {
        if let known=PortraitSurvey.marks[surveyKey(page,scale:scale)] {return known}
        return vision(page,scale:scale)
    }

    static func vision(_ page:Swatch,scale:Int)->Marks? {
        let width=Int(page.size.x),height=max(1,Int(page.size.y*(scale==1 ? 0.28:0.30)))
        let end=page.offset+(height-1)*page.rowBytes+width*4
        guard end<=page.data.count,
              let provider=CGDataProvider(data:page.data.subdata(in:page.offset..<end) as CFData),
              var image=CGImage(width:width,height:height,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:page.rowBytes,
                                space:CGColorSpace(name:CGColorSpace.sRGB)!,
                                bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),
                                provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent) else{return nil}
        if scale>1 {
            // A profile is only a few dozen pixels high. Enlarged on a
            // neutral ground, Vision finds every one of the walking studies.
            guard let c=CGContext(data:nil,width:width*scale,height:height*scale,bitsPerComponent:8,bytesPerRow:0,
                                  space:CGColorSpace(name:CGColorSpace.sRGB)!,
                                  bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{return nil}
            c.setFillColor(CGColor(srgbRed:0.88,green:0.90,blue:0.91,alpha:1))
            c.fill(CGRect(x:0,y:0,width:width*scale,height:height*scale))
            c.interpolationQuality = .high
            c.draw(image,in:CGRect(x:0,y:0,width:width*scale,height:height*scale))
            guard let enlarged=c.makeImage() else{return nil}
            image=enlarged
        }
        let request=VNDetectFaceLandmarksRequest()
        guard (try? VNImageRequestHandler(cgImage:image).perform([request])) != nil,
              let face=request.results?.max(by:{$0.boundingBox.width<$1.boundingBox.width}),
              let landmarks=face.landmarks else{return nil}
        func convert(_ p:CGPoint)->UV {
            UV(Float(face.boundingBox.minX+p.x*face.boundingBox.width),
               Float(1-face.boundingBox.minY-p.y*face.boundingBox.height)*Float(height)/page.size.y)
        }
        func average(_ region:VNFaceLandmarkRegion2D?)->UV? {
            guard let region,region.pointCount>0 else{return nil}
            return region.normalizedPoints.map{convert($0)}.reduce(.zero,+)/Float(region.pointCount)
        }
        guard let left=average(landmarks.leftEye),let right=average(landmarks.rightEye),
              let nose=average(landmarks.nose),let mouth=average(landmarks.outerLips),
              let chin=landmarks.faceContour?.normalizedPoints.map({convert($0).y}).max() else{return nil}
        return Marks(left:left,right:right,nose:nose,mouth:mouth,chin:chin)
    }

    /// Back and front of the upright profile on one row, in heights from
    /// the study's head pivot.
    private func span(_ v:Float)->UV? {
        let step=1/side.size.y
        var a:Float = -0.15,b:Float=0.15
        while a<b && side.alpha(profile.photo(a,v))<105 {a+=step}
        while b>a && side.alpha(profile.photo(b,v))<105 {b-=step}
        guard b-a>2*step else{return nil}
        return UV(a+0.75*step,b-0.75*step)
    }

    func build(_ mesh:inout Skin) {
        let rows=84
        // Start at the top of the hair. Rows above it would only carry a
        // needle of stray strands up to the edge of the photograph.
        let eyeWidth=front.across(guide.eyes,around:guide.axis,width:0.99).map{$0.y-$0.x} ?? 0.2
        var top:Float=0.002
        while top<guide.eyes-0.02,
              (front.across(top,around:guide.axis,width:0.99).map{$0.y-$0.x} ?? 0)<eyeWidth*0.25 {top+=0.001}
        top=max(0.002,top-0.002)
        let end=max(study.hat,guide.chin+0.016)
        func rowV(_ row:Int)->Float {mixf(top,end,Float(min(rows,max(0,row)))/Float(rows))}
        func smooth(_ values:[UV],_ reach:Int)->[UV] {
            let total=Float((reach+1)*(reach+1))
            return values.indices.map {row in
                var sum=UV.zero
                for k in -reach...reach {
                    let weight=Float(reach+1-abs(k))/total
                    sum+=values[min(rows,max(0,row+k))]*weight
                }
                return sum
            }
        }
        var bands=[UV](),spans=[UV?]()
        for row in 0...rows {
            let v=rowV(row)
            let width=front.across(v,around:guide.axis,width:0.99) ?? UV(guide.axis-0.002,guide.axis+0.002)
            bands.append(UV(max(0.001,guide.axis-width.x),max(0.001,width.y-guide.axis)))
            spans.append(span(min(v,guide.chin-0.008)))
        }
        // Rows above the crown or past the photograph borrow the nearest
        // measured cut, so the hair is never sampled from the background.
        var profiles=[UV](),last=spans.first{$0 != nil}.flatMap{$0} ?? UV(-0.07,0.07)
        for value in spans {last=value ?? last;profiles.append(last)}
        let measured=bands
        bands=smooth(bands,3);profiles=smooth(profiles,3)
        // A tuft or a stray lock at the top of a thirty-pixel photograph
        // reads as a point on the skull. Keep the crown inside a dome that
        // stands on the breadth at the eyes.
        let base=min(rows,max(1,Int((guide.eyes-top)/(end-top)*Float(rows))))
        let summit=measured.firstIndex{max($0.x,$0.y)>0.003} ?? 0
        if base>summit+2 {
            let temple=bands[base]
            for row in 0..<base {
                let f=Float(base-row)/Float(base-summit),dome=f>=1 ? 0:sqrt(1-f*f)
                bands[row].x=min(max(bands[row].x,temple.x*dome*0.80),temple.x*dome*1.04+0.001)
                bands[row].y=min(max(bands[row].y,temple.y*dome*0.80),temple.y*dome*1.04+0.001)
            }
        }
        // The outline in profile is the photograph's, stood upright. Nose,
        // lips and chin stand out of a face plane as narrow ridges; the
        // plane itself carries the brow, cheeks and jaw.
        let outline=profiles.map{$0.y}
        var plane=outline
        for row in 0...rows where rowV(row)>guide.eyes+0.006 {
            plane[row]=(-6...6).map{outline[min(rows,max(0,row+$0))]}.min()!
        }
        plane=smooth(plane.map{UV($0,0)},4).map{$0.x}
        let ridge=(0...rows).map{max(0,outline[$0]-plane[$0])}
        let noseWidth=max(0.025,abs(guide.right.x-guide.left.x)*0.18)
        // The jaw closes under the chin; behind it the head rounds off into
        // the nape higher up, level with the mouth, as the mandible rises
        // towards the ear.
        let nape=min(guide.chin-0.012,guide.mouth.y+0.004)
        func shape(_ index:Int,_ c:Float)->(cap:Float,dome:Float,middle:Float,ahead:Float,behind:Float,under:Float) {
            let v=rowV(index)
            let close=mixf(nape,guide.chin,ease((c+1)*0.5))
            let under=ease((v-close)/max(0.008,end-close))
            let cap=(index==0 || index==rows) ? Float(0):1-under*0.985
            let back=max(profiles[index].x,plane[index]-0.19)
            let middle=(back+plane[index])*0.5
            // Above the eyes the depth follows the same dome as the breadth,
            // so the crown is round from behind and in profile alike.
            let dome=index<base ? pow(min(1,max(bands[index].x,bands[index].y)/max(0.001,max(bands[base].x,bands[base].y))),0.5):1
            return (cap,dome,middle,max(0.012,plane[index]-middle),max(0.012,middle-back),under)
        }
        func point(_ row:Int,_ turn:Float)->V {
            let index=min(rows,max(0,row)),v=rowV(index)
            let c=cos(turn),s=sin(turn),width=s>0 ? bands[index].x:bands[index].y
            let (cap,dome,middle,ahead,behind,under)=shape(index,c)
            let z=s*width*front.ratio*cap
            var x=middle+(c>=0 ? ahead*c+0.014*s*s*c:behind*c)*cap*dome
            if c>0 {
                let u=guide.axis-z/front.ratio
                func bump(_ center:UV,_ sx:Float,_ sy:Float)->Float {
                    let dx=(u-center.x)/sx,dy=(v-center.y)/sy
                    return exp(-0.5*(dx*dx+dy*dy))
                }
                let lateral=mixf(noseWidth,0.055,sat((v-guide.nose.y-0.004)/0.010))
                let across=(u-guide.axis)/lateral
                var relief=ridge[index]*exp(-0.5*across*across)
                let soft:Float=age == .toddler ? 0.76:1
                for eye in [guide.left,guide.right] {
                    relief-=0.0024*soft*bump(eye,0.048,0.007)
                    relief+=0.0020*soft*bump(eye-UV(0,0.010),0.065,0.008)
                    relief+=0.0032*soft*bump(eye+UV(0,0.024),0.073,0.016)
                }
                x+=relief*c*c*(1-under)
            }
            return V(x,study.head.y-v,z)
        }
        // Both photographs are straight projections onto the head. The
        // profile dresses every side; the shader fades the front study in
        // over it while the face turns towards the camera.
        // One ring of points per row, evaluated once; normals and the row's
        // extent come from neighbouring points of the same grid.
        let ring=128,inset=1.2/side.size.y
        var grid=[V](repeating:.zero,count:(rows+1)*ring)
        for row in 0...rows {for j in 0..<ring {grid[row*ring+j]=point(row,Float(j)/Float(ring)*2 * Float.pi)}}
        func at(_ row:Int,_ j:Int)->V {grid[min(rows,max(0,row))*ring+((j%ring)+ring)%ring]}
        // The furthest point of each row, so the cheek's relief is never
        // pinned to a single column of edge pixels at the face outline.
        let extent=(0...rows).map {row in
            let xs=(0..<ring).map{at(row,$0).x}
            return UV(xs.min()!,max(xs.min()!+0.0005,xs.max()!))
        }
        let centre=(0...rows).map{shape($0,1).middle}
        for frontal in [true,false] {
            var points=[(p:V,n:V,side:UV,front:UV)](),triangles=[UInt32]()
            let start=frontal ? -ring/4:ring/4,columns=ring/2
            for row in 0...rows {for column in 0...columns {
                let j=start+column,turn=Float(j)/Float(ring)*2 * Float.pi
                let p=at(row,j)
                var n=simd_cross(at(row,j+1)-at(row,j-1),at(row+1,j)-at(row-1,j))
                let out=V(cos(turn),0,sin(turn))
                if simd_dot(n,out)<0 {n = -n}
                if simd_length_squared(n)<1e-12 {n=out}
                // Behind the middle of the skull this is a straight projection,
                // so where the jaw rounds off into the nape the photograph is
                // not squeezed onto it. In front, the furthest point of the
                // row meets the photograph's outline.
                let v=rowV(row),fit=profiles[row],range=extent[row],middle=centre[row]
                let face=max(middle+0.0005,fit.y-inset)
                let x=p.x<=middle ? max(fit.x+inset,p.x):middle+(p.x-middle)*(face-middle)/max(0.0005,range.y-middle)
                let profileUV=side.tex(side.fabric(profile.photo(x,min(v,guide.chin-0.004))))
                var projected=front.tex(front.fabric(UV(guide.axis-p.z/front.ratio,min(v,guide.chin+0.002))))
                projected.x+=2
                points.append((p,simd_normalize(n),profileUV,projected))
                if row<rows && column<columns {
                    let a=UInt32(row*(columns+1)+column),b=a+1,d=a+UInt32(columns+1)
                    triangles += [a,b,d,b,d+1,d]
                }
            }}
            mesh.portrait(.head,points:points,triangles:triangles)
        }
    }

    func neck(_ mesh:inout Skin) {
        let small=age == .toddler,k:Float=small ? 1.16:1
        // Rows of bare throat between the jaw and the collar of the front
        // study keep its own shading under the chin.
        let first=guide.chin+0.003
        var last=first
        while last<guide.chin+0.034 && Self.sameSkin(front,UV(guide.axis,last+0.002),guide.skin) {last+=0.002}
        let spread=max(0.03,abs(guide.right.x-guide.left.x)*0.40)
        // The profile shows the nape and the side of the throat under the
        // jaw; the front study fades in over the throat facing the camera.
        let rows=32,sides=40
        var points=[(p:V,n:V,side:UV,front:UV)](),triangles=[UInt32]()
        func place(_ v:Float,_ turn:Float)->V {
            let t=sat((v-0.12)/0.76),end=(v-min(0.88,max(0.12,v)))/0.12
            let cap=end * Float.pi/2,r=mixf(0.025,0.034,t)*k
            return V(cos(turn)*r*cos(cap),-0.119*t-r*sin(cap)*0.56,sin(turn)*r*cos(cap)*0.93)
        }
        for i in 0...rows {
            let v=Float(i)/Float(rows),t=sat((v-0.12)/0.76)
            let row=study.head.y+0.119*t
            let cut=side.across(row,around:study.head.x,width:0.30) ?? UV(study.head.x-0.06,study.head.x+0.06)
            let middle=(cut.x+cut.y)*0.5,half=max(0.004,(cut.y-cut.x)*0.5-1.2/side.size.x)
            for j in 0...sides {
                let turn=Float(j)/Float(sides)*2 * Float.pi
                let p=place(v,turn)
                let around=place(v,turn+0.002)-place(v,turn-0.002)
                let along=place(min(1,v+0.01),turn)-place(max(0,v-0.01),turn)
                var n=simd_cross(around,along)
                let out=V(cos(turn),0,sin(turn))
                if simd_dot(n,out)<0 {n = -n}
                if simd_length_squared(n)<1e-12 {n=out}
                let profileUV=side.tex(side.fabric(UV(middle+half*0.85*cos(turn),row)))
                var source=UV(guide.axis+spread*sin(turn),min(last,max(first,row)))
                if !Self.sameSkin(front,source,guide.skin) {
                    source=guide.skin+UV(0.014*sin(turn),0.003*(t-0.5))
                }
                var face=front.tex(front.fabric(source))
                face.x+=2
                points.append((p,simd_normalize(n),profileUV,face))
                if i<rows && j<sides {
                    let a=UInt32(i*(sides+1)+j),b=a+1,d=a+UInt32(sides+1)
                    triangles += [a,b,d,b,d+1,d]
                }
            }
        }
        mesh.portrait(.neck,points:points,triangles:triangles)
    }
}

extension Skin {
    /// A head carrying two photographs: the profile on every side, and the
    /// front study as the shader's forward projection.
    fileprivate mutating func portrait(_ bone:Bone,points:[(p:V,n:V,side:UV,front:UV)],triangles:[UInt32]) {
        let base=UInt32(vertices.count)
        var bounds=regions[bone.rawValue]
        for point in points {
            bounds.add(point.p)
            vertices.append(MeshPoint(point:V4(point.p,Float(bone.rawValue)),normal:V4(point.n,1),
                                      uv:V4(point.side.x,point.side.y,point.front.x,point.front.y)))
        }
        regions[bone.rawValue]=bounds
        indices.append(contentsOf:triangles.map{base+$0})
    }
}
