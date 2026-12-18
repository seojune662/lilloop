import CoreGraphics
import Foundation
import simd

/// Cast and folded housings for this robot. Everything is built once in
/// its existing joint frames; the original hands, soles and servo poses
/// remain the mechanical datum.
enum RobotHardware {
    private static let sheet:CGImage? = {
        let n=256
        var rgba=[UInt8](repeating:255,count:n*n*4)
        let colours=[V(0.77,0.75,0.70),V(0.46,0.49,0.52),V(0.105,0.12,0.13),V(0.79,0.36,0.075)]
        for y in 0..<n {for x in 0..<n {
            let cell=(y/128)*2+x/128
            let u=Float(x%128)/127,v=Float(y%128)/127
            let grain=sin(Float(y)*2.37+sin(Float(x)*0.13))*0.005
            let seed=UInt32(truncatingIfNeeded:x*73856093 ^ y*19349663)
            let dust=(Float((seed &* 1664525 &+ 1013904223) & 255)/255-0.5)*0.010
            let edge=pow(max(abs(u-0.5),abs(v-0.5))*2,12)*0.018
            let c=simd_clamp(colours[cell]*V(repeating:1+grain+dust-edge),.zero,V(repeating:1))
            let i=(y*n+x)*4
            rgba[i]=UInt8(c.x*255);rgba[i+1]=UInt8(c.y*255);rgba[i+2]=UInt8(c.z*255)
        }}
        guard let source=CGDataProvider(data:Data(rgba) as CFData) else{return nil}
        return CGImage(width:n,height:n,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:n*4,
                       space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider:source,decode:nil,shouldInterpolate:true,intent:.defaultIntent)
    }()
    static func pages()->[CGImage] { [sheet].compactMap{$0} }
    static func enamel(_ page:Int)->Paint {Paint(page,0.25,0.25,gloss:0.38).finished(.enamel)}
    static func steel(_ page:Int)->Paint {Paint(page,0.75,0.25,gloss:0.56).finished(.metal)}

    /// Broad manufactured faces, narrow chamfers and a rolled return.
    /// Rounded caps alone look inflatable when the light moves around them.
    static func casing(_ mesh:inout Skin,_ bone:Bone,_ paint:Paint,at:V,radii:V,rot:Rotation=eye3) {
        let sections:[(Float,Float)] = [(-1,0.76),(-0.91,0.94),(-0.77,1),(0.78,1),(0.94,0.94),(1,0.78)]
        let outline:[UV]=[UV(-0.76,-1),UV(0.76,-1),UV(1,-0.76),UV(1,0.76),UV(0.76,1),UV(-0.76,1),UV(-1,0.76),UV(-1,-0.76)]
        var points=[(p:V,n:V,uv:UV?)](),triangles=[UInt32]()
        for (j,s) in sections.enumerated() {for k in 0..<8 {
            let q=outline[k],p=V(s.0*radii.x,q.x*radii.y*s.1,q.y*radii.z*s.1)
            let end:Float = j<2 ? -0.65:j>3 ? 0.65:0
            let n=simd_normalize(V(end/radii.x,q.x/radii.y,q.y/radii.z))
            let uv=UV(0.035+0.43*(q.y*0.5+0.5),0.035+0.43*(q.x*0.5+0.5))
            points.append((at+rot*p,rot*n,uv))
            if j<sections.count-1 {
                let a=UInt32(j*8+k),b=UInt32(j*8+(k+1)%8)
                triangles += [a,b,a+8,b,b+8,a+8]
            }
        }}
        for (j,direction) in [(0,Float(-1)),(sections.count-1,Float(1))] {
            let center=UInt32(points.count)
            points.append((at+rot*V(sections[j].0*radii.x,0,0),rot*V(direction,0,0),UV(0.25,0.25)))
            let rim=UInt32(points.count)
            // The broad lid has its own normals; sharing the chamfer's
            // normals makes a machined panel shade like an inflated pad.
            for q in outline {
                let p=V(sections[j].0*radii.x,q.x*radii.y*sections[j].1,q.y*radii.z*sections[j].1)
                let uv=UV(0.035+0.43*(q.y*0.5+0.5),0.035+0.43*(q.x*0.5+0.5))
                points.append((at+rot*p,rot*V(direction,0,0),uv))
            }
            for k in 0..<8 {
                let a=rim+UInt32(k),b=rim+UInt32((k+1)%8)
                triangles += direction>0 ? [center,a,b]:[center,b,a]
            }
        }
        mesh.add(bone,paint,points:points,triangles:triangles)
    }

    static func screw(_ mesh:inout Skin,_ bone:Bone,metal:Paint,black:Paint,at:V,out:V,radius:Float=0.0031) {
        let frame=Skeleton.swing(from:up3,to:simd_normalize(out))
        mesh.drum(bone,metal,at:at,rot:frame,radius:radius,length:0.0017,sides:12)
        mesh.drum(bone,black,at:at+out*0.00175,rot:frame,radius:radius*0.46,length:0.00035,sides:6)
    }
    static func cable(_ mesh:inout Skin,_ bone:Bone,_ ink:Paint,_ points:[V],radius:Float=0.002) {
        guard points.count>1 else{return}
        for i in 1..<points.count {
            mesh.rod(bone,ink,from:points[i-1],to:points[i],radius:radius,sides:7)
        }
    }

    static func fittings(_ mesh:inout Skin,page:Int,dark:Paint,orange:Paint) {
        let metal=steel(page)
        for side:Float in [-1,1] {
            // Removable cheek shell: a gasket, three countersunk screws
            // and rear ventilation slots surround a real ear bearing.
            for (x,y) in [(Float(-0.072),Float(0.112)),(-0.070,0.025),(0.032,0.127)] {
                screw(&mesh,.head,metal:metal,black:dark,at:V(x,y,side*0.077),out:V(0,0,side),radius:0.0026)
            }
            for k in 0..<4 {
                let y=0.043+Float(k)*0.011
                cable(&mesh,.head,dark,[V(-0.094,y,side*0.032),V(-0.095,y,side*0.056)],radius:0.0017)
            }
            let arm:Bone=side>0 ? .armL:.armR,fore:Bone=side>0 ? .elbowL:.elbowR
            let thigh:Bone=side>0 ? .thighL:.thighR,shin:Bone=side>0 ? .calfL:.calfR
            for (bone,y,z) in [(arm,Float(-0.059),Float(0.029)),(arm,-0.124,0.026),(fore,-0.055,0.029),(fore,-0.110,0.035),
                               (thigh,-0.080,0.042),(thigh,-0.164,0.035),(shin,-0.065,0.034),(shin,-0.170,0.040)] {
                screw(&mesh,bone,metal:metal,black:dark,at:V(0.012,y,side*z),out:V(0,0,side),radius:0.0025)
            }
            // The seam belongs to each rotating housing, not to a flat
            // decoration hovering between two independently moving joints.
            for (bone,from,to,radius) in [(arm,Float(-0.050),Float(-0.134),Float(0.028)),(fore,-0.042,-0.115,0.031),
                                         (thigh,-0.053,-0.185,0.039),(shin,-0.049,-0.181,0.039)] {
                cable(&mesh,bone,dark,[V(-radius*0.72,from,side*radius*0.70),V(-radius*0.72,to,side*radius*0.70)],radius:0.0011)
            }
            cable(&mesh,fore,orange,[V(-0.020,-0.032,side*0.010),V(-0.031,-0.060,side*0.019),V(-0.033,-0.106,side*0.017)],radius:0.0019)
            cable(&mesh,.neck,dark,[V(-0.024,-0.010,side*0.018),V(-0.031,-0.040,side*0.023),V(-0.031,-0.080,side*0.018)],radius:0.0025)
            // A small connector bank behind each rib cage, with strain relief.
            for k in 0..<3 {
                let y=0.156+Float(k)*0.021
                mesh.drum(.trunk,metal,at:V(-0.061,y,side*0.076),rot:rx(side * .pi/2),radius:0.006,length:0.004,sides:12)
                cable(&mesh,.trunk,dark,[V(-0.061,y,side*0.081),V(-0.078,y-0.012,side*0.086),V(-0.086,0.137,side*0.070)],radius:0.0024)
            }
        }
    }
}
