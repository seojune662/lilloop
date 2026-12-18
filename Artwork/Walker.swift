import simd
import Foundation
import LoopCore

extension Sculpture {
    /// Each stage has its own leg length, rib cage, head ratio and wardrobe.
    /// Y is up, +Z is the travel direction. The same joints are projected in
    /// profile or directly from the ceiling, including the passing foot.
    mutating func walker(_ c:Palette,_ pose:PortraitPose) {
        let j=pose.stage.id
        let t=pose.t
        let toddler=pose.stage == .toddler, child=pose.stage == .child
        let young=toddler || child, elder=pose.stage == .senior
        let walking=pose.motion == .travel, held=pose.motion == .lift
        let sit=pose.motion == .sit
        let point=pose.motion == .reach, up=pose.motion == .lookUp
        let wave=pose.motion == .delighted || pose.motion == .balance
        let tease=pose.motion == .tease && pose.stage.isAdult
        let climbing=pose.motion == .climb
        let overhead=pose.view == .floor && !held
        let leg:Float=[0,33,47,62,72,71,66][j]
        let trunk:Float=[0,26,30,37,41,42,40][j]
        let headScale:Float=[0,0.99,0.95,0.89,0.863,0.85,0.894][j]
        let headHeight=headScale*46
        let spanY=leg+trunk+headHeight+6
        let breadth:Float=[0,13.7,13.5,14.7,15.2,16.4,16.1][j]
        let pace:Float=walking ? (elder ? 0.265 : 0.346) : 0
        let yaw:Float=walking ? 1.31 : (point ? 0.92 : 0.135)
        let spin=Float(pose.yaw)*Float.pi/180
        let camera=overhead ? rx(Float.pi/2)*ry(spin) : rx(0.046)*ry(yaw+spin)
        let level=Frame3(.zero,camera)
        let hipY:Float = (sit ? 7.5 : leg) - (walking ? 2.72*abs(sin(t)) : 0)
        let neckline=hipY+trunk
        let neckZ:Float=elder ? 4.4 : (walking ? 1.8 : 0.0)
        let sway:Float=(walking ? 0.038*sin(t) : held ? 0.08*sin(t) : 0.017*cos(t))
        let hips=V(held ? 3.1*sin(t) : 0,hipY,0)
        let shoulders=V(hips.x-sway*trunk,neckline+0.53*sin(t),neckZ)
        let twist:Float=walking ? sin(t)*0.166 : 0.012*cos(t)
        let body=level.child((hips+shoulders)*0.5,rz(sway)*ry(twist)*rx(neckZ/trunk))
        let headY=neckline+headHeight*0.56
        let tilt:Float = overhead ? (up ? -1.28 : -0.074) : (pose.motion == .sleepy ? 0.27 : -0.024)
        let angle:Float=walking && !overhead ? -0.27 : 0.0
        let hp=shoulders+V(0,headY-neckline,elder ? 1.3 : 0.85)
        let face=level.child(hp,ry(angle+Float(pose.glance)*0.085)*rx(tilt)*rz(sway-0.044),headScale)
        centerAnchor=sit || held || overhead
        field=overhead ? (young ? 104 : 129) : spanY*1.19
        unit=overhead ? (young ? 76 : 91) : spanY
        focus=SIMD2(0,overhead ? 0 : (sit ? (trunk+headHeight-leg*0.52)*0.5 : spanY*0.50))

        let cream=tint(0xF9F2E5)
        let top=tint([0,0xF3AB36,0xDE704D,0x47826D,0x365F8B,0x884851,0xCE8052][j])
        let pants=tint([0,0x347486,0x3C5268,0x404259,0x643F38,0x395667,0x4B525D][j])
        let cuff=blend(top,cream,0.18)
        let kicks=tint([0,0xDC5C37,0xFDB23E,0xD9D9CE,0xC77644,0xECD7BC,0x713E2A][j])
        let height=trunk*0.5
        let halfDepth:Float = young ? 10.55 : 10.12
        let lower:Float = young ? 7.71 : 8.49
        orb(level,hips,V(breadth+0.42,10.31,halfDepth),pants,.cloth,round:0.66,shadow:8.4)
        orb(body,V(0,height+0.39,0),V(6.1,9.32,5.81),c.skin,.skin,shadow:5.0)
        orb(body,V(0,-0.17,0),V(breadth,height+4.4,halfDepth),top,.cloth,round:0.44,taper:0.016,shadow:halfDepth)
        orb(body,V(0,height-2.38,0),V(8.32,4.7,7.16),cuff,.cloth,round:0.71)
        orb(body,V(0,-height+2.96,0),V(breadth-0.03,4.11,halfDepth+0.22),top*0.85,.cloth,round:0.48)
        if young {
            // Woven coveralls and brass snaps.
            orb(body,V(0,-height+1.72,0),V(breadth+0.41,9.16,halfDepth+0.61),pants,.cloth,round:0.42)
            orb(body,V(0,-3.47,halfDepth-1.41),V(8.92,height*0.77,2.37),pants,.cloth,round:0.28)
            orb(body,V(0,-4.51,halfDepth+0.84),V(4.76,3.66,0.60),blend(pants,cream,0.158),.cloth,round:0.49)
            for side:Float in [-1,1] {
                span(body,V(side*5.75,3,halfDepth+0.25),V(side*9.5,height-0.76,5.47),1.81,pants,.cloth,round:0.15)
                orb(body,V(side*6.15,3.35,halfDepth+1.38),V(1.05,1.12,0.5),tint(0xFFBF4B),.gloss)
            }
            if child {
                orb(body,V(0,1.73,-11.59),V(13.76,14.5,5.7),tint(0xD39A42),.cloth,round:0.58)
                orb(body,V(0,-3.94,-16),V(10.97,5.52,2.62),tint(0xEAB45B),.cloth,round:0.49)
            }
        } else if pose.stage == .teen {
            orb(body,V(0,height-4.3,-7.61),V(15.17,10.73,8.22),top*0.86,.cloth,round:0.69)
            for side:Float in [-1,1] {
                stroke(body,V(side*2.96,height-2.13,8.73),V(side*2.29,10.25,12.01),
                       V(side*3.91,2.34,10.66),0.35,cream,.cloth)
            }
            orb(body,V(0,-8.11,8.89),V(9.86,5.49,2.51),cuff,.cloth,round:0.62)
        } else {
            orb(body,V(0,0,9.55),V(5.94,height*0.91,1.34),cream,.cloth,round:0.31,taper:0.35)
            for side:Float in [-1,1] {
                let lapel=body.child(V(7.37*side,height*0.48,8.82),rz(-side*0.32))
                orb(lapel,.zero,V(3.34,height*0.51,1.89),cuff,.cloth,round:0.69,taper:0.24)
            }
            for i in 0..<4 {
                orb(body,V(-6.78,Float(i)*5.78-13.14,9.74),V(0.89,0.89,0.67),tint(0xD6AD6D),.gloss)
            }
            if elder {
                orb(body,V(0,height-0.66,0.24),V(13.3,5.4,12.21),tint(0x577068),.cloth)
                orb(body,V(-4.45,height-10.53,10.21),V(4.3,11.37,2.49),tint(0x65847B),.cloth,rotation:rz(-0.18),round:0.34)
            }
        }
        for side:Float in [-1,1] {
            let a=t+(side<0 ? Float.pi : 0)
            let stride=sin(a)
            let rising=max(0,cos(a))
            let hip=hips+V(side*lower,0,0)
            let strideZ = leg*pace*stride
            let ankle:V,knee:V
            if sit {
                knee=hip+V(side*0.45,-1.29,leg*0.45)
                ankle=knee+V(1.06*side,-leg*0.44,leg*0.105*stride)
            } else {
                let swing:Float=held ? leg*0.22*stride : 0
                let lift:Float=walking ? rising*leg*0.14 : (held ? (stride+1)*leg*0.12 : 0)
                ankle=V((lower+1.05)*side,5.14+lift,strideZ+swing+(walking ? 0 : side*1.87))
                let bend:Float = walking ? 1.93+leg*(rising*0.121) : (held ? 6.88 : 1.38)
                knee=blend(hip,ankle,0.494)+V(0,0,bend)
            }
            let width=lower*0.99
            span(level,hip,knee,width,pants,.cloth,to:width*0.81,depth:1.08,round:0.33,shadow:true)
            span(level,knee,ankle,width*0.85,pants,.cloth,to:width*0.62,round:0.28,shadow:true)
            orb(level,knee,V(width*0.805,width*0.835,width*0.876),pants,.cloth)
            let shoe=level.child(ankle,ry(side*(walking ? 0.045 : 0.164))*rx(held ? 0.8 : (walking ? -0.27*stride*rising : 0)),young ? 0.84 : 1)
            orb(shoe,V(0,3.55,0),V(5.61,3.04,5.82),pants*1.21,.cloth,round:0.4)
            orb(shoe,V(0,0.11,3.5),V(5.65,4.97,10.93),kicks,.cloth,round:0.75,shadow:4.32)
            orb(shoe,V(0,-3.62,3.53),V(5.87,1.87,11.17),cream,.cloth,round:0.39)
            for i in 0..<3 {
                orb(shoe,V(0,4.67-Float(i)*0.31,3.71+Float(i)*1.80),V(3.73,0.57,0.66),cream,.cloth)
            }
            let reach=point && side<0
            let raised=held || climbing || reach || wave || (tease && side>0)
            let shoulder=body.at(V(side*(breadth-2.01),height-2.58,0))
            let elbow,wrist:V
            let arm=trunk*0.57
            if raised {
                let rock:Float=sin(2*t+side*1.77)
                if reach {
                    elbow=shoulder+camera*V(2.33,0.8,arm)
                    wrist=elbow+camera*V(5.3,arm*0.35,arm*0.78)
                } else {
                    let offset:Float=held ? 1.0 : (wave ? 0.41 : 0.74)
                    elbow=shoulder+camera*V(side*arm*0.82,arm*(offset-0.71+0.16*rock),arm*0.46)
                    wrist=elbow+camera*V(side*arm*0.23*rock,arm*0.85,arm*0.26)
                }
            } else {
                let swing:Float=walking ? -stride : 0.11
                elbow=shoulder+camera*V(side*(3.91+1.03*swing),-arm*(0.89-0.16*abs(swing)),arm*(0.54*swing-0.113))
                wrist=elbow+camera*V(side*(-0.48+2.02*swing),-arm*(0.84-0.14*abs(swing)),arm*(0.61*swing+0.28))
            }
            let sleeved=Frame3()
            span(sleeved,shoulder,elbow,6.18,top,.cloth,to:5.23,round:0.41,shadow:true)
            orb(sleeved,shoulder,V(5.93,5.76,5.91),top,.cloth)
            orb(sleeved,elbow,V(5.16,5.14,5.16),top,.cloth)
            span(sleeved,elbow,wrist,5.35,top,.cloth,to:3.94,round:0.38,shadow:true)
            let palmRot=axes(along:wrist-elbow,facing:camera*front3)
            let cuffFrame=Frame3(wrist,palmRot)
            orb(cuffFrame,.zero,V(4.52,2.6,4.49),cuff,.cloth,round:0.35)
            palm(cuffFrame.child(V(0,3.98,0),rx(-1.57),young ? 0.97 : 1.09),c,side,point:reach,mature:tease && side>0)
        }
        head(face,c,pose)
    }
}

