import simd
import Foundation
import LoopCore

extension Sculpture {
    mutating func hair(_ head:Frame3,_ c:Palette,_ pose:PortraitPose,size:V) {
        let style=c.style.hair, baby=pose.stage == .baby
        let w=size.x,h=size.y,d=size.z
        let base=c.hair
        let high=blend(c.hair,tint(0xFED09B),0.14),low=c.hair*0.79
        let wavy=style == .ringlets || style == .curls || style == .puffs
        let untied=pose.stage == .teen || pose.stage == .child
        let bun=pose.stage == .senior || pose.stage == .midlife
        let veryShort=baby && (style == .wisps || style == .sprout)
        // The cap is tipped back to expose the forehead. Concentric locks
        // follow the curvature of the scalp so the crown reads from above.
        let f=head.child(V(0,0,0),rx(wavy ? -0.86 : -0.68))
        if veryShort {
            let twig=head.child(V(-0.4,h-0.9,1.1),ry(0.09))
            let small=style == .wisps
            for i: Float in [-1,0,1] {
                let z=i*1.86
                stroke(twig,V(-5,0,z-2),V(0,small ? 3.12 : 6.54,z),V(5.6+i*2,small ? 1.88 : 3.91,z+1),
                       small ? 0.69 : 1.28, i == 0 ? base : c.hair*1.1,.hair,end:0.065,segments:9)
            }
            if small {return}
            for i:Float in [-1,0,1] {
                let q=twig.child(V(i*2,0,-3.23),rz(0.32*i-0.34))
                stroke(q,V(5,-1,-3),V(-5,3,8),V(-1.5,0.14,13+i*1.6),
                       2.74,base*(1.0+i*0.13),.hair,end:0.14,segments:8)
            }
            return
        }
        let volume:Float=wavy ? 1.07 : 1
        let offset:Float=veryShort ? 6.13 : (baby ? 5.3 : 3.69)
        let scalp=f.child(V(0,offset,0))
        let cap=V(w+0.56,h-offset+1.88,d+0.12)*volume
        let taper:Float = baby ? -0.037 : (pose.stage.isAdult ? 0.106 : 0.027)
        orb(head,.zero,V(w+1.05,h+1.27,d+1.21),low,.scalp,round:0.90,taper:taper)
        if !baby {
            if untied {
                orb(head,V(0,-10,-11.1),V(w*1.12,h*1.22,11.4),low,.hair,round:0.63,taper:-0.12)
            }
            if bun || !untied && style != .puffs {
                let pad = head.child(V(0,(bun ? 10.2 : 16),-d*0.87),rx(-0.51))
                for j in 0..<11 {
                    let theta=Float(j)*2*Float.pi/11
                    orb(pad,V(cos(theta)*5,0,sin(theta)*5),V(5.5,8.6,5.44),j%2==0 ? base : base*1.07,.hair,
                        rotation:ry(theta)*rx(0.44))
                }
                orb(pad,.zero,V(9.2,8.9,8.11),base,.hair,shadow:7)
            }
        }
        if wavy {
            let step=style == .ringlets ? 8 : 13
            for row in 0...3 {
                let n = [1,step,step+4,step+6][row]
                for i in 0..<n {
                    let a=Float(i)*2*Float.pi/Float(n)+Float(row)*0.38
                    let b=Float(row)*0.446+0.087*sin(a*3+Float(i))
                    let radius:Float=(style == .ringlets ? 5.87 : 4.23)*(0.91+0.16*cos(3.31*Float(i)))
                    let size=radius*(row==3 ? 0.97 : 1.03)
                    let unit=V(sin(a)*sin(b),cos(b),cos(a)*sin(b))
                    let pos=(cap-V(repeating:radius*0.58))*unit
                    let curl=scalp.child(pos,ry(a)*rx(-0.33))
                    let hue:Float=1+sin(a*45+Float(i))*0.13
                    orb(curl,.zero,V(size*1.19,size*1.2,size),base*hue,.hair,
                        rotation:rz(sin(a)*0.26),shadow:row==3 && i%2==0 ? size*0.73 : 0)
                    if i % 3 == 0 {
                        orb(curl,V(-1.15,size*0.54,1.6),V(size*0.76,size*0.73,size*0.72),base*(hue+0.09),.hair)
                    }
                }
            }
            for j in -4...4 {
                let u=Float(j)/4
                let size:Float=(style == .ringlets ? 4.21 : 3.31)+sin(Float(j)*2.41)*0.84
                let v = V(u*w*0.93,12.6-4.55*u*u+sin(u*4)*1.15,(d-2.64)*sqrt(max(0.08,1-0.94*u*u))-1.89)
                let curl=head.child(v,ry(u*0.94)*rz(-0.36+0.4*u))
                orb(curl,.zero,V(size*1.22,size*1.26,size),base*(1+Float(j%2)*0.14),.hair,shadow:2.12)
                orb(curl,V(size*0.47,-size*0.51,1.98),V(size*0.64,size*0.75,size*0.58),base*1.14,.hair)
            }
            if style == .puffs || untied && pose.stage == .child {
                for side:Float in [-1,1] {
                    let puff=head.child(V(side*w*0.87,h*0.80,-5),rz(-side*0.67))
                    orb(puff,.zero,V(7.5,8.3,7.7),low,.hair,shadow:6)
                    for j in 0..<10 {
                        let a=Float(j)*0.2*Float.pi
                        orb(puff,V(sin(a)*5.6,cos(a)*5.7,cos(3*a)*3.2),V(4.2,4.6,4.44),
                            j%2==0 ? base : base*1.13,.hair)
                    }
                    orb(puff,V(0,-6.34,0),V(6.1,1.8,6.8),tint(0xE79953),.cloth)
                }
            }
        } else {
            let count=veryShort ? 12 : 23
            for i in 0..<count {
                let a=Float(i)*2*Float.pi/Float(count)
                let part=scalp.child(.zero,ry(a))
                let b:Float=(0.64+0.06*sin(a*5))*(veryShort ? 0.85 : 1.05)
                let angle:Float = 0.21+sin(3*a)*0.12
                let dist:Float = cap.z-2.13
                let rad:Float = (veryShort ? 2.87 : 3.77)
                let origin=V(0,cos(b)*(cap.y-2.21),sin(b)*dist)
                let hue:Float = 1.055+sin(Float(i)*14)*0.124
                orb(part,origin,V(rad,cap.z*0.69,3.7),base*hue,.hair,
                    rotation:rx(b-Float.pi*0.5)*rz(angle),round:0.88,taper:-0.16)
            }
            if !veryShort {
                let sweep:Float=style == .fringe ? 0.03 : (style == .waves ? -0.60 : 0.74)
                for i in -4...4 {
                    let u=Float(i)/4
                    let x=u*w*0.76
                    let y=13.2+1.71*sin((u+0.21)*4.3)-u*u*2.11
                    let z=(d-2.4)*sqrt(max(0.1,1-u*u*0.62))
                    let lock=head.child(V(x,y,z-4.3),ry(u*0.55)*rz(sweep+u*0.17)*rx(-0.68))
                    let wide:Float = style == .waves ? 5.6 : 4.8
                    let length:Float = style == .fringe ? 6.1 : 7.1
                    orb(lock,.zero,V(wide,length,3.8),base*(1.02+0.09*Float(i%3)),.hair,taper:0.17,arc:0.32,shadow:2.18)
                    if i%2==0 {
                        stroke(lock,V(-1.0,-length+1.2,0.83),V(-1.2,-0.34,8.7),V(-0.66,length-0.87,0.82),
                            0.268,high,.hair,end:0.26,segments:8)
                    }
                }
            }
        }
        if baby && wavy {
            for side:Float in [-1,1]{
                let tuft=head.child(V(side*(w-2.26),6.27,5.02),rz(0.36*side))
                orb(tuft,.zero,V(3.92,4.61,3.9),c.hair,.hair)
            }
        }
    }
}
