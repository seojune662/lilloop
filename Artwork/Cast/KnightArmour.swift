import CoreGraphics
import Foundation
import LoopCore
import simd

/// Small construction details shared by this knight's original plate work.
/// Nothing here changes a joint, a pose, or the photographic reference pages.
enum KnightArmour {
    private static func textile(_ base:V,_ rectangle:CGRect)->CGImage? {
        guard let image=Art.fieldFabrics(),let crop=image.cropping(to:rectangle),
              let c=CGContext(data:nil,width:128,height:128,bitsPerComponent:8,bytesPerRow:512,
                              space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue),
              let p=c.data?.assumingMemoryBound(to:UInt8.self) else{return nil}
        c.interpolationQuality = .high;c.draw(crop,in:CGRect(x:0,y:0,width:128,height:128))
        var mean:Float=0
        for i in 0..<16384 {mean+=(Float(p[i*4])+Float(p[i*4+1])+Float(p[i*4+2]))/(3*255)}
        mean=max(0.01,mean/16384)
        for i in 0..<16384 {
            let value=(Float(p[i*4])+Float(p[i*4+1])+Float(p[i*4+2]))/(3*255)
            let gain=min(1.20,max(0.68,pow(value/mean,0.58)))
            let colour=simd_min(V(repeating:1),base*gain)
            p[i*4]=UInt8(colour.x*255);p[i*4+1]=UInt8(colour.y*255);p[i*4+2]=UInt8(colour.z*255);p[i*4+3]=255
        }
        return c.makeImage()
    }
    private static let red=textile(V(0.60,0.105,0.17),CGRect(x:710,y:75,width:455,height:455))
    private static let lining=textile(V(0.28,0.046,0.085),CGRect(x:725,y:95,width:420,height:420))
    private static let leather=textile(V(0.30,0.22,0.16),CGRect(x:715,y:715,width:455,height:455))

    static func forge(_ c: CGContext) {
        // The new common light supplies reflections. A diffuse metal
        // colour must not carry a second painted horizon around the helm.
        c.setFillColor(CGColor(srgbRed:0.56,green:0.585,blue:0.60,alpha:1))
        c.fill(CGRect(x:0,y:0,width:256,height:256))
        if let red {c.draw(red,in:CGRect(x:256,y:128,width:128,height:128))}
        if let lining {c.draw(lining,in:CGRect(x:448,y:256,width:64,height:64))}
        if let leather {c.draw(leather,in:CGRect(x:256,y:256,width:64,height:64))}
        // A shaded, non-emissive sclera. The iris and pupil are curved
        // pieces on the gaze bone, rather than dots painted on the helm.
        c.setFillColor(CGColor(srgbRed:0.58,green:0.55,blue:0.49,alpha:1))
        c.fill(CGRect(x:384,y:256,width:64,height:64))
        // Restrained polishing grain, hammer marks and leather pores. The
        // heraldic device and the red/blue/gold crest colours stay untouched.
        c.saveGState()
        c.clip(to: CGRect(x: 2, y: 2, width: 252, height: 252))
        for i in 0..<420 {
            let x = CGFloat((i * 73 + 19) % 252) + 2
            let y = CGFloat((i * 113 + 7) % 252) + 2
            c.setStrokeColor(CGColor(gray: i % 3 == 0 ? 0.92 : 0.18, alpha: i % 3 == 0 ? 0.055 : 0.035))
            c.setLineWidth(i % 7 == 0 ? 0.7 : 0.35)
            c.move(to: CGPoint(x: x, y: y))
            c.addLine(to: CGPoint(x: x + CGFloat(i % 19 + 3), y: y + CGFloat(i % 3 - 1) * 0.5))
            c.strokePath()
        }
        c.restoreGState()
        c.saveGState()
        c.clip(to: CGRect(x: 386, y: 2, width: 124, height: 124))
        c.setLineWidth(0.65)
        for row in 0..<18 { for column in 0..<18 {
            let x = 384 + CGFloat(column) * 7 + CGFloat(row % 2) * 3.5
            let y = CGFloat(row) * 7
            c.setStrokeColor(CGColor(gray: row % 2 == 0 ? 0.60 : 0.42, alpha: 0.25))
            c.strokeEllipse(in: CGRect(x: x, y: y, width: 6, height: 4.3))
        } }
        c.restoreGState()
        c.saveGState()
        c.clip(to: CGRect(x: 258, y: 258, width: 60, height: 60))
        for i in 0..<140 {
            let x = CGFloat((i * 29) % 60) + 258, y = CGFloat((i * 43) % 60) + 258
            c.setFillColor(CGColor(gray: i % 4 == 0 ? 0.8 : 0.1, alpha: 0.09))
            c.fillEllipse(in: CGRect(x: x, y: y, width: 0.7, height: 1.1))
        }
        c.restoreGState()
    }

    static func edge(_ mesh: inout Skin, _ bone: Bone, _ tile: KnightTile, _ path: [V], radius: Float = 0.0013) {
        guard path.count > 1 else { return }
        for i in 1..<path.count {
            let a = path[i - 1], b = path[i], length = simd_length(b - a)
            guard length > 1e-7 else { continue }
            mesh.tube(bone, tile, at: a, rot: Skeleton.swing(from: up3, to: (b - a) / length),
                      [(0, 0, radius, radius), (length, 0, radius, radius)], sides: 6, fine: 1)
        }
    }

    static func rivet(_ mesh: inout Skin, _ bone: Bone, _ tile: KnightTile, at point: V, normal: V, radius: Float = 0.0026) {
        mesh.orb(bone, tile, at: point, radii: V(radius, radius, radius * 0.42),
                 rot: Skeleton.swing(from: front3, to: simd_normalize(normal)), rows: 5, sides: 8)
    }

    /// The outer rim of a joint is carried by each of its actual limb bones.
    /// Connected mail triangles span the moving crook without rigid end caps
    /// or extra pose frames. At a bend they read as a flexible dark gusset.
    static func joint(_ mesh: inout Skin, upper: Bone, lower: Bone, length: Float,
                      radius: Float, tile: KnightTile, span: Float = 0.030) {
        let sides = 32, first = UInt32(mesh.vertices.count)
        let frames: [(Bone, Float, Float)] = [
            (upper, -length + span, radius), (upper, -length, radius * 0.94),
            (lower, 0, radius * 0.94), (lower, -span, radius * 0.91),
        ]
        for (row, frame) in frames.enumerated() {
            var points = [(p: V, n: V, uv: UV?)]()
            for i in 0..<sides {
                let a = Float(i) / Float(sides) * 2 * Float.pi
                let n = V(cos(a), 0, sin(a))
                let flute = 1 + 0.025 * cos(a * 16 + Float(row) * .pi)
                let point = V(frame.2 * flute * n.x, frame.1, frame.2 * flute * n.z)
                points.append((point, n, tile.facing(n)))
            }
            var paint = Paint(tile.page, 0.5, 0.5, gloss: tile.gloss).finished(.metal)
            paint.light = 0.85
            mesh.add(frame.0, paint, points: points, triangles: [])
        }
        for row in 0..<3 { for i in 0..<sides {
            let a = first + UInt32(row * sides + i), b = first + UInt32(row * sides + (i + 1) % sides)
            let c = a + UInt32(sides), d = b + UInt32(sides)
            mesh.indices += [a, b, c, b, d, c]
        } }
    }

    /// Riveted mail visible in the flexible gaps. The rings are closed
    /// wire geometry, alternating their lean as in an interlinked weave.
    static func mail(_ mesh:inout Skin,_ bone:Bone,_ tile:KnightTile,radius:Float,from:Float,rows:Int) {
        let center=tile.at(0.54,0.43)
        let paint=Paint(tile.page,center.x,center.y,gloss:0.34).finished(.metal)
        let columns=max(10,Int(2 * Float.pi * radius/0.0085))
        for row in 0..<rows {for column in 0..<columns {
            let a=(Float(column)+Float(row%2)*0.5)/Float(columns)*2 * Float.pi
            let outward=V(cos(a),0,sin(a)),around=V(-sin(a),0,cos(a))
            let at=outward*radius+V(0,from-Float(row)*0.0066,0)
            let tilted=simd_normalize(outward+around*(row%2==0 ? 0.38:-0.38))
            let frame=Skeleton.swing(from:front3,to:tilted)
            var points=[(p:V,n:V,uv:UV?)](),triangles=[UInt32]()
            for j in 0...8 {for k in 0...4 {
                let u=Float(j)/8*2 * .pi,v=Float(k)/4*2 * .pi
                let radial=V(cos(u),sin(u)*0.72,0)
                let p=radial*(0.0037+0.00065*cos(v))+V(0,0,0.00065*sin(v))
                let n=simd_normalize(radial*cos(v)+V(0,0,sin(v)))
                points.append((at+frame*p,frame*n,nil))
                if j<8 && k<4 {let q=UInt32(j*5+k);triangles += [q,q+1,q+5,q+1,q+6,q+5]}
            }}
            mesh.add(bone,paint,points:points,triangles:triangles)
        }}
    }

}
