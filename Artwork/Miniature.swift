import Foundation
import LoopCore
import simd

extension Sculpture {
    static func actor(_ features: Features, _ pose: PortraitPose) -> Self {
        var scene = Self()
        let colors=Palette(features,stage:pose.stage)
        if pose.stage == .baby { scene.infant(colors,pose) }
        else { scene.walker(colors,pose) }
        return scene
    }

    // Tiny rounded fingers follow the palm plane. A special adult gesture is
    // opt-in and age-gated by both the game's policy and this call site.
    mutating func palm(_ f:Frame3,_ c:Palette,_ side:Float,point:Bool=false,mature:Bool=false) {
        orb(f,V(0,0,0),V(3.46,2.48,3.43),c.skin,.skin,shadow:2.33)
        for i in 0...3 {
            let u=Float(i)-1.5
            let length:Float = point && i==0 ? 7.05 : (mature && i==1 ? 9.02 : (point || mature ? 2.69 : 5.01-u*u*0.36))
            let x=u*1.44*side
            let lean:Float = (point || mature) && length<4 ? 1.46 : 0
            let start=V(x,-0.21,0.84)
            let end=V(1.18*x,-0.42+lean,length)
            span(f,start,end,0.91,c.skin,.skin,to:0.73,arc:0.23,round:0.51)
            if length>3 {
                orb(f,end+V(0,0.49,-0.09),V(0.46,0.24,0.7),blend(c.skin,c.pink,0.22),.skin)
            }
        }
        span(f,V(-1.45*side,0,-1.32),V(-3.94*side,0,1.74),1.52,c.skin,.skin,to:1.07)
    }

    mutating func foot(_ f:Frame3,_ c:Palette,_ side:Float) {
        orb(f,V(0,0,0.81),V(4.17,3.48,6.18),c.skin,.skin,taper:-0.09,shadow:3.19)
        orb(f,V(0,-2.41,1.03),V(3.68,1.36,5.64),blend(c.skin,c.pink,0.27),.skin,round:0.85)
        for i in 0...4 {
            let t=Float(i)/4
            let radius:Float=1.11-0.47*t
            let x=(t-0.5)*6.46*side
            let digit=V(x,-1.14,6.6-1.75*t*t)
            orb(f,digit,V(radius,radius*1.21,1.65-t*0.39),blend(c.skin,c.pink,0.14),.skin)
        }
    }

    /// A fitted cotton diaper has front and back coverage, gathered leg
    /// openings, two fastening tabs and a stitched sun motif at the front.
    mutating func diaper(_ f:Frame3) {
        let white=tint(0xF9F9F4), shade=tint(0xE5E8E5)
        orb(f,V(0,-0.54,0),V(16.48,12.22,13.73),white,.cloth,round:0.69,taper:0.025,shadow:10.83)
        orb(f,V(0,5.94,-0.10),V(16.07,3.22,13.39),tint(0xECF5F1),.cloth,round:0.38)
        for y:Float in [6.44,7.64] {
            orb(f,V(0,y,0),V(16.16-y*0.04,0.76,13.54-y*0.036),white,.cloth)
        }
        for side:Float in [-1,1] {
            let clasp=f.child(V(11.77*side,3.22,8.79),ry(side*0.70)*rz(side*0.125))
            orb(clasp,.zero,V(4.72,2.81,1.47),tint(0xB7D9D4),.cloth,round:0.43)
            orb(clasp,V(-side*1.12,0.12,1.21),V(3.17,2.11,0.45),tint(0xEFF6F2),.cloth,round:0.39)
            for j in 0...4 {
                let a:Float=Float(j)*0.37-0.55
                let crease=f.child(V(side*(10.18+2.24*sin(a)), -6.32+sin(a)*2.06, 8.67*cos(a)),ry(side*0.54))
                orb(crease,.zero,V(3.93,1.36,1.28),shade,.cloth,rotation:rz(side*0.78))
            }
        }
        let sun=f.child(V(0,0,13.5))
        orb(sun,.zero,V(1.68,1.68,0.36),tint(0xF9BB47),.cloth)
        for i in 0...7 {
            let a=Float(i)*Float.pi/4
            let spot=sun.child(.zero,rz(a))
            orb(spot,V(0,2.53,-0.14),V(0.21,0.58,0.32),tint(0xFEB658),.cloth)
        }
    }

    mutating func infant(_ c:Palette,_ pose:PortraitPose) {
        let lifted=pose.motion == .lift, crawling=pose.motion == .travel
        let perched=pose.motion == .sit, waving=pose.motion == .delighted
        let reaching=pose.motion == .reach, climb=pose.motion == .climb
        let top=pose.view == .floor && !lifted
        let t=pose.t, breath=sin(t)
        let shift=Float(pose.glance)/3
        let turn:Float = crawling ? 1.24 : reaching ? 0.73 : (lifted ? 0.03 : 0.10)
        let spin=Float(pose.yaw)*Float.pi/180
        let camera=(top ? rx(Float.pi/2)*ry(spin) : rx(crawling ? 0.125 : 0.087)*ry(turn+spin))
        let f=Frame3(.zero,camera)
        unit=86
        if top {
            field=crawling ? 125 : 113
            unit=crawling ? 91 : 86
            focus=SIMD2(0,crawling ? -4.4 : -2.1)
            centerAnchor=true
        } else if lifted || perched {
            field=134;focus=SIMD2(0,27.8); centerAnchor=true
        } else if crawling {
            field=119;focus=SIMD2(5,26.4)
        } else {
            field=113;focus=SIMD2(0,43)
        }

        let hip:V, shoulders:V, head:Frame3, belly:Frame3
        if crawling {
            let sway:Float=2.4*sin(t), bob:Float=0.87*cos(2*t)
            hip=V(sway,20.1+bob,-12.77)
            shoulders=V(-sway,23.5-bob,12.22)
            belly=f.child((hip+shoulders)*0.5,ry(-sway*0.058)*rx(1.433))
            head=f.child(V(-sway*0.63,31.22+1.01*cos(2*t),27.34),
                         ry((top ? 0 : -0.57)+0.12*sin(t))*rx(0.105+0.042*cos(2*t))*rz(sway*0.026),0.958)
        } else {
            let sway:Float = lifted ? 0.133*sin(t) : (waving ? 0.043*cos(t) : 0.016*breath)
            hip=V(lifted ? 3.0*sin(t) : 0,12.64+0.35*breath,-0.4)
            shoulders=V(hip.x-25.4*sway,38+0.87*breath,climb ? 5.25 : 0.41)
            belly=f.child((hip+shoulders)*0.5,rz(sway)*rx(climb ? 0.2 : 0.01))
            let pitch:Float = top ? (pose.motion == .lookUp ? -1.22 : -0.41) : (lifted ? -0.24 : (pose.motion == .sleepy ? 0.28 : -0.045))
            let yaw:Float = (reaching ? 0.22 : 0)+0.24*shift+0.054*sin(t)
            let roll:Float = (lifted ? 0.13*sin(t-0.36) : -0.06+0.036*cos(t))
            head=f.child(V(shoulders.x-4.12*sway,60.5+0.65*breath,climb ? 8.0 : 2.12),
                         ry(yaw)*rx(pitch+0.035*cos(t))*rz(roll))
        }
        // The hip, abdomen, neck and head overlap as rounded, continuous volumes.
        orb(belly,V(0,0.62,0),V(14.33,17.62,11.68),c.skin,.skin,round:0.86,taper:-0.135,shadow:10.41)
        orb(belly,V(0,13.37,0),V(8.44,10.36,7.1),c.skin,.skin,shadow:6.6)
        orb(belly,V(0,-0.77,11.65),V(0.67,0.49,0.29),blend(c.skin,c.mouth,0.39),.skin)
        diaper(f.child(hip,crawling ? rx(1.05)*ry(0.09*sin(t)) : rz(lifted ? 0.109*sin(t) : 0)))
        for side:Float in [-1,1] {
            let wave=t+(side>0 ? Float.pi : 0)
            let stride=sin(wave), air=max(0,cos(wave))
            let upper=hip+V(9.25*side,-2.0,2.4)
            let knee:V,ankle:V,legFrame:Rotation
            if crawling {
                knee=V(side*10.77,6.86+3.37*max(0,-cos(wave)),-9.42-7.54*stride)
                ankle=knee+V(side*1.26,0.11+1.74*air,-16.2)
                legFrame=ry(.pi)*rx(0.14)
            } else if lifted || perched {
                let z:Float=perched ? 15.65 : 6.5+7.83*stride
                knee=upper+V(5.92*side,perched ? -5.8 : -12.73+3*stride,z)
                ankle=knee+V(side*0.57,-13.1+1.9*cos(wave), (perched ? 2 : -4.5)+stride*6.1)
                legFrame=ry(side*0.17)*rx((perched ? -0.3 : 0.53)+0.4*stride)
            } else {
                knee=V(side*19.16,10.17,13.81)
                ankle=V(side*(12.84+0.99*stride),5.32,25.9+1.35*stride)
                legFrame=ry(-0.24*side)*rx(-1.05+0.16*stride)*rz(0.12*side)
            }
            span(f,upper,knee,7.81,c.skin,.skin,to:6.51,shadow:true)
            orb(f,knee,V(6.73,6.73,6.83),c.skin,.skin,shadow:5.99)
            span(f,knee,ankle,6.34,c.skin,.skin,to:4.08,depth:0.96,round:0.74,shadow:true)
            foot(f.child(ankle,legFrame),c,side)

            let shoulder=shoulders+V(side*(crawling ? 12.73 : 10.73),-2.02,0.58)
            let elbow:V,wrist:V, palmR:Rotation
            if crawling {
                wrist=V(side*(20.76+1.4*air),2.84+6.98*air,21.55+9.16*stride)
                elbow=blend(shoulder,wrist,0.47)+V(4.81*side,0,-3.2-3.6*air)
                palmR=ry(0.35*side)*rx(0.42*air)
            } else if lifted || climb || waving {
                let rise:Float = lifted ? 0.63 : (climb ? 0.21 : 0.07)
                let wiggle:Float=0.71*sin(2*t+0.51*side)
                elbow=shoulder+V(side*(10.2-2.43*rise),7.4*rise-1.14+3.01*wiggle,6.71)
                wrist=elbow+V(side*(5.74+4.12*stride),5.57+6.7*rise+2.8*wiggle,6.2+3.5*air)
                palmR=rz(-side*(0.47+0.37*stride))*rx(-1.87)
            } else if reaching && side == -1 {
                elbow=shoulder+V(6.7,5.4,13.64)
                wrist=elbow+V(10.04,8.93,13.82)
                palmR=ry(0.65)*rx(-0.67)
            } else {
                elbow=shoulder+V(side*5.11,-11.71,6.35)
                wrist=elbow+V(-side*4.15,-7.32+breath,9.11)
                palmR=ry(-0.49*side)*rx(0.31)
            }
            orb(f,shoulder,V(5.61,5.53,5.76),c.skin,.skin,shadow:4.81)
            span(f,shoulder,elbow,5.60,c.skin,.skin,to:4.62,round:0.39,shadow:true)
            orb(f,elbow,V(4.48,4.53,4.51),c.skin,.skin)
            span(f,elbow,wrist,4.81,c.skin,.skin,to:3.35,round:0.52,shadow:true)
            palm(f.child(wrist,palmR,1.05),c,side,point:reaching && side == -1)
        }
        self.head(head,c,pose)
    }
}
