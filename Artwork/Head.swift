import simd
import Foundation
import LoopCore

struct Palette {
    let style: Features
    let skin: V
    let hair: V
    let iris: V
    let pink: V
    let flush: V
    let brow: V
    var mouth: V { blend(skin,tint(0x4C1820),0.90) }
    init(_ f:Features, stage:Stage) {
        self.style=f
        skin=tint(f.skin.rgb)
        let base = tint(f.pigment.rgb)
        hair = stage == .senior ? blend(base,tint(0xDFD9CD),0.84) :
            (stage == .midlife ? blend(base,tint(0xBBA99E),0.15) : base)
        iris=tint(f.iris.rgb)
        let light=max(0.42,skin.x)
        flush=V(light*1.15,light*0.42,light*0.37)
        pink=blend(V(skin.x*1.06,skin.y*0.69,skin.z*0.73),flush,0.40)
        brow=blend(base,tint(0x431D1A),stage == .senior ? 0.26 : 0.45)
    }
}

extension Sculpture {
    /// Coordinates in a 41 mm miniature head. The eyelids, irises, fringe
    /// and ears share this coordinate system through all camera changes.
    mutating func head(_ f:Frame3,_ c:Palette,_ pose:PortraitPose) {
        let stage=pose.stage, baby=stage == .baby
        let adult=stage.isAdult
        let lifted=pose.motion == .lift
        let laughing=pose.motion == .delighted
        let smiling=pose.motion == .smile || pose.motion == .balance
        let quiet=pose.motion == .sleepy
        let surprised=lifted || pose.motion == .lookUp || pose.motion == .climb
        let t=pose.t
        let look=Float(pose.glance)/3
        let w:Float=baby ? 20.6 : (adult ? 18.6 : 19.8)
        let d:Float=baby ? 19.7 : 18.9
        let h:Float=baby ? 21.2 : 22.6
        let taper: Float=baby ? -0.037 : (adult ? 0.106 : 0.027)
        func face(_ x:Float,_ y:Float,_ z:Float=0) -> V {
            let width=pow(max(0.01,1-y*y/(h*h)),0.46)*(1+taper*y/h)
            return V(x,y,d*sqrt(max(0.001,width*width-x*x/(w*w)))+z)
        }
        orb(f,.zero,V(w,h,d),c.skin,.face,round:0.92,taper:taper,shadow:18.7,accent:c.flush)
        let dark=blend(c.brow,tint(0x3B1B17),0.56)
        let closed=quiet || (pose.motion == .still && (pose.tick==18 || pose.tick==19))
        let eyeY:Float = adult ? 0.05 : (baby ? -2.05 : -1.55)
        let eyeSize:Float = adult ? 0.79 : (baby ? 1.01 : 0.96)
        for side:Float in [-1,1] {
            let ear=f.child(V(w*0.965*side,-3.2,-0.6),ry(0.41*side)*rz(-0.11*side))
            orb(ear,.zero,V(3.44,4.77,2.78),blend(c.skin,c.pink,0.33),.skin,shadow:2.25)
            orb(ear,V(side*0.55,0.2,1.97),V(1.98,2.87,0.97),c.pink,.skin)
            orb(ear,V(side*0.03,-0.87,2.52),V(1.3,1.4,0.6),c.skin,.skin)
            let x=side*(adult ? 7.45 : 7.72)
            let y=eyeY+(surprised ? 0.46 : 0)
            let eye=f.child(face(x,y,-0.38),ry(side*0.357)*rx(-y/23),eyeSize)
            if closed || laughing {
                let lift:Float=laughing ? 1.99 : -1.52
                stroke(eye,V(-2.88,0,0.45), V(0,lift,1.26),V(2.88,0,0.45),
                       0.36,dark,.hair,end:0.81)
            } else {
                let height:Float = surprised ? 3.57 : 3.28
                let width:Float = 3.54
                orb(eye,V(0,-0.14,0),V(width,height,1.13),tint(0xFFF4DB),.enamel,shadow:1.04)
                let pupil=eye.child(V(-0.20*side+0.65*look,0.08+(surprised ? 0.26 : 0),0.73),
                                       ry(-0.17*side+look*0.21)*rx(-0.08))
                orb(pupil,.zero,V(2.92,3.01,0.81),c.iris,.iris)
                orb(pupil,V(-0.92,1.14,0.76),V(0.67,0.71,0.23),tint(0xFFFFFE),.glint)
                orb(pupil,V(0.88,-1,0.76),V(0.28,0.29,0.16),tint(0xFAFDFF),.glint)
                stroke(eye,V(-width*0.87,1.12,0.48),V(0,height*1.49,1.36),V(width*0.91,1.12,0.49),
                       0.245,dark,.hair,end:1.18)
            }
            let offset:Float=surprised ? 1.55 : (laughing ? 0.70 : 0)
            let by:Float=y+6.15+offset+(quiet ? -1.8 : 0)
            let bx:Float=abs(x)
            let b1=face((bx-2.68)*side,by+(lifted ? 1.4 : -0.14),0.28)
            let b2=face(bx*side,by+1.85,0.88)
            let b3=face((bx+3.1)*side, by-(lifted ? 0.65 : 0.16),0.16)
            stroke(f,b1,b2,b3,baby ? 0.51 : 0.66,blend(c.brow,c.skin,0.23),.hair,end:0.45)
            if stage == .senior {
                for i in 0..<2 {
                    let y=eyeY-1-Float(i)*1.11
                    stroke(f,face(side*10.53,y),face(side*12.0,y-1,0.3),face(side*12.91,y-0.97),
                           0.144,blend(c.skin,c.brow,0.33),.skin,end:0.5)
                }
            }
        }
        let noseY:Float=eyeY-3.8
        orb(f,face(0,noseY,0.12),V(2.01,1.61,1.9),blend(c.skin,c.pink,0.18),.skin,shadow:1.28)
        for sign:Float in [-1,1] {
            orb(f,face(sign*0.88,noseY-0.83,1.46),V(0.27,0.15,0.25),blend(c.skin,c.mouth,0.47),.matte)
        }
        let mouthY:Float = noseY-3.91
        let mouth=f.child(face(0,mouthY),rx(-mouthY/h))
        let lips=blend(c.pink,c.mouth,0.43)
        if lifted || surprised && !laughing {
            let size:Float=lifted ? 2.41+0.25*sin(t*2) : 1.31
            orb(mouth,.zero,V(0.97*size,size,0.66),lips,.lips)
            orb(mouth,V(0,0.13,0.34),V(0.82*size,0.82*size,0.55),c.mouth,.matte)
            orb(mouth,V(0,-0.43*size,0.844),V(0.46*size,0.235*size,0.18),c.flush,.lips)
        } else if laughing || smiling || pose.motion == .tease {
            let wide:Float=laughing ? 4.74 : 3.6
            let deep:Float=laughing ? 2.5 : 1.52
            let smile=mouth.child(V(0,0.22,0))
            orb(smile,V(0,-0.40,0),V(wide,deep+0.31,0.73),lips,.lips,taper:0.25)
            orb(smile,V(0,-0.26,0.35),V(wide*0.92,deep,0.63),c.mouth,.matte,taper:0.32)
            orb(smile,V(0,-deep*0.68,0.93),V(wide*0.54,deep*0.33,0.22),c.flush,.lips)
            let toothWidth:Float=baby ? 0.78 : wide*0.71
            for s:Float in [-1,1] {
                let tx:Float=baby ? 0.69 : 0.03
                orb(smile,V(s*tx,deep*0.48,0.87),V(toothWidth,deep*0.23,0.21),tint(0xFFFFF6),.matte,round:0.45)
            }
        } else {
            let bend:Float=quiet ? 0.12 : -2.61
            let corners:Float=quiet ? -0.3 : 0.48
            stroke(mouth,V(-2.95,corners,-0.02),V(0,bend,0.83),V(2.96,corners,-0.02),
                   0.35,lips,.lips,end:1.02,segments:12)
            if !quiet {
                orb(mouth,V(0,-1.64,0.01),V(1.61,0.51,0.35),blend(c.skin,c.pink,0.62),.lips)
            }
        }
        hair(f,c,pose,size:V(w,h,d))
        if stage == .senior { glasses(f,c,w:w) }
    }

    mutating func glasses(_ f:Frame3,_ c:Palette,w:Float) {
        let metal=tint(0x84552B)
        for side:Float in [-1,1] {
            let rim=f.child(V(side*7.75,-0.89,20.16),ry(0.27*side))
            for i in 0..<26 {
                func pt(_ n:Int)->V {
                    let a=Float(n)/13*Float.pi
                    return V(cos(a)*6.12,sin(a)*5.47,0)
                }
                span(rim,pt(i),pt(i+1),0.30,metal,.gloss)
            }
            span(rim,V(side*6.1,0,0),V(side*7.3,0.2,-1.21),0.52,metal,.gloss)
            span(f,rim.atLocal(V(side*7.3,0.2,-1.21),in:f),V(side*(w+0.35),0.7,0),0.31,metal,.gloss)
        }
        stroke(f,V(-2.1,-0.26,21.72),V(0,1.66,22.65),V(2.1,-0.26,21.72),0.31,metal,.gloss)
    }
}

private extension Frame3 {
    func atLocal(_ p:V,in parent:Frame3) -> V {
        simd_transpose(parent.r)*(at(p)-parent.p)/parent.scale
    }
}
