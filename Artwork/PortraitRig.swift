import CoreGraphics
import LoopCore
import simd

/// Tailoring for the six walking ages. The front study has isolated
/// sleeves, trouser legs and shoes. A side photograph of somebody walking
/// also contains a second hand, a second foot and the gaps between them.
struct PortraitRig {
    let age: Stage
    let study: Biped.Study
    let arm, leg: UV

    private var small: Bool { age == .toddler }
    private var dress: Bool { age == .child || age == .senior }
    private var hem: Float { age == .child ? 0.687 : 0.892 }

    func build(_ mesh: inout Skin) {
        let s = study
        let portrait=PortraitHead(age:age,study:s,front:mesh[1],side:mesh[0])
        portrait.build(&mesh)
        portrait.neck(&mesh)
        jacket(&mesh, chin:portrait.guide.chin)
        if dress { skirt(&mesh) }
        let seat = xy(0.50, small ? 0.546 : dress ? 0.465 : 0.574)
        if dress {mesh.ovoid(.pelvis, 1, seat, xy(0.175, 0.026), V(0.065, 0.055, 0.09))}
        else {
            let mat=mesh[1]
            mesh.fittedSurface(.pelvis,rows:32,sides:48) {v,turn in
                let r=sin(v * .pi),y=0.055*cos(v * .pi)
                let p=V(0.065*cos(turn)*r,y,0.09*sin(turn)*r)
                // Frontal photographs run across the hips, not from the
                // abdomen round to the back as an ovoid patch would.
                let uv=seat+UV(-0.175*sin(turn)*r,-y)
                return (p,mat.tex(mat.fabric(uv)))
            }
        }
        for near in [false, true] {
            sleeve(&mesh, near, skin:portrait.guide.skin)
            trousers(&mesh, near)
            shoe(&mesh, near ? .footL : .footR)
        }
    }

    // Take the back from a strip of the matching material, keeping the
    // opening, fasteners and bib confined to the front of the garment.
    private func jacket(_ mesh: inout Skin, chin:Float) {
        let chest: Float = age == .child ? 0.083 : small ? 0.094 : 0.099
        let shoulder = study.hip.y - study.shoulder.y
        let top=shoulder+(small ? 0.040:0.043)
        let bottom: Float = dress ? 0.022 : small ? -0.031 : age == .midlife ? -0.03 : -0.058
        let neck = chin+0.025
        let end: Float = dress ? 0.48 : small ? 0.558 : age == .midlife ? 0.521 : 0.549
        let back = mesh[0], front = mesh[1]
        mesh.fittedSurface(.trunk, rows: 56, sides: 48, split: true) { t, theta in
            let c = cos(theta), s = sin(theta), y = mixf(top, bottom, t)
            // Full breadth just above the joint, so the shoulder line runs
            // over the sleeve cap instead of stopping short of it.
            let flare = ease((top-y)/max(0.020,top-shoulder-0.011))
            let waist = ease((shoulder - y) / 0.17)
            let skirt = ease((0.087 - y) / 0.115)
            let hem = ease((bottom + 0.016 - y) / 0.016)
            let breadth = 0.038 + (chest - 0.038) * flare - 0.017 * waist + 0.026 * skirt
            let depth = 0.036 + 0.038 * flare - 0.011 * waist + 0.014 * skirt
            let wrinkles =
                (0.0022 * sin(theta * 7 + t * 1.1) + 0.0014 * sin(theta * 11 - t * 3))
                * flare * (0.45 + waist)
            let p = V(c * (depth + wrinkles) * (1 - hem * 0.11), y, s * (breadth + wrinkles))
            let v = mixf(neck, end, t)
            if c < 0 && age != .child && !small {
                let x: Float = age == .senior ? 0.409 : 0.452
                let ux = x + s * 0.079
                let uy = mixf(study.shoulder.y + 0.005, study.hip.y - 0.064, t)
                return (p, back.tex(back.fabric(xy(ux, uy))))
            }
            let half = mixf(0.082, 0.222, flare)
            return (p, front.tex(front.fabric(xy(0.50 - half * s, v))))
        }
    }

    private func skirt(_ mesh: inout Skin) {
        let mat = mesh[1]
        let little = age == .child
        // Every ring follows a separate joint when the wearer sits,
        // with the same lengthwise gathers continuing across the knee.
        mesh.fittedSurface(.gear, rows: Bone.cloth.count - 1, sides: 64, bands: Bone.cloth) { t, theta in
            let spread = ease(t * 1.23)
            let fold = (0.0066 * sin(theta * 11 + 0.36 * t) + 0.0034 * sin(theta * 17 - t * 0.3)) * spread
            let x = mixf(0.065, little ? 0.137 : 0.125, spread) + fold
            let z = mixf(0.082, little ? 0.119 : 0.138, spread) + fold
            let y = mixf(0.096, study.hip.y - hem, t) + 0.003 * sin(theta * 5) * t
            let v = mixf(little ? 0.39 : 0.398, little ? 0.645 : 0.812, t)
            let half = mixf(0.159, little ? 0.275 : 0.28, ease((v - 0.638) / 0.134))
            return (V(cos(theta) * x, y, sin(theta) * z), mat.tex(mat.fabric(xy(0.5 - half * sin(theta), v))))
        }
    }

    private func sleeve(_ mesh: inout Skin, _ near: Bool, skin:UV) {
        let upper: Bone = near ? .armL : .armR
        let fore: Bone = near ? .elbowL : .elbowR
        let hand: Bone = near ? .handL : .handR
        let k: Float = age == .child ? 0.83 : small ? 0.91 : age == .teen ? 1.04 : 1
        let front = mesh[1]
        let shoulderY: Float = small ? 0.276 : age == .child ? 0.234 : 0.254
        let cuffY: Float = small ? 0.537 : age == .child ? 0.508 : age == .teen ? 0.535 : 0.545
        func center(_ y: Float) -> UV {
            let mid: Float = near ? 0.087 : 0.913
            let ends = front.across(y, around: mid, width: 0.22)
            let u = ends.map { mixf($0.x, $0.y, near ? 0.42 : 0.58) } ?? mid
            return xy(u, y)
        }
        let top = center(shoulderY), elbow = center((shoulderY + cuffY) * 0.50)
        let wrist = center(cuffY - 0.013)
        // A set-in sleeve: the cap sits just above the shoulder seam and
        // continues the jacket's slope instead of rising into a puff.
        sleeveSegment(&mesh,upper,top,elbow,arm.x,0.037*k,0.031*k,0.0355*k,0.023*k,0.96,0.34)
        let end=(small ? Float(0.021):0.025)*k
        sleeveSegment(&mesh,fore,elbow,wrist,arm.y,0.032*k,end,0.031*k,0.024*k,0.93,0.48)
        if !PortraitHead.sameSkin(front,wrist,skin) {
            mesh.fittedSurface(fore,rows:6,sides:36) {v,turn in
                let r=end+0.0012*sin(.pi*v)
                let p=V(cos(turn)*r,-arm.y+mixf(0.005,0.0005,v),sin(turn)*r*0.93)
                return (p,front.tex(front.fabric(wrist+UV(cos(turn)*0.015,0.004*(v-0.5)))))
            }
        }
        let original=center(cuffY+(small ? 0.019:0.041))
        let palm=PortraitHead.sameSkin(front,original,skin) ? original:skin
        grip(&mesh, hand, palm, near ? 1 : -1, k)
    }

    private func sleeveSegment(_ mesh:inout Skin,_ bone:Bone,_ a:UV,_ b:UV,_ length:Float,
                               _ start:Float,_ end:Float,_ middle:Float,_ width:Float,_ depth:Float,_ cap:Float) {
        let mat=mesh[1],src=(b-a)*UV(mat.ratio,1),dir=simd_normalize(src)
        let perpendicular=UV(dir.y/mat.ratio,-dir.x),swell=middle-(start+end)*0.5
        mesh.fittedSurface(bone,rows:36,sides:36) {v,turn in
            let t=sat((v-0.12)/0.76),e=(v-min(0.88,max(0.12,v)))/0.12
            let angle=e * Float.pi/2
            let crease=0.0009*sin(t*22+2*turn)*sin(.pi*t)
            let r=mixf(start,end,t)+4*t*(1-t)*swell+crease
            let x=cos(turn)*cos(angle),z=sin(turn)*cos(angle)
            let p=V(x*r,-length*t-r*sin(angle)*cap,z*r*depth)
            let w=width*min(1.14,max(0.52,r/start))
            let pole=mix2(a,b,t)+UV(dir.x/mat.ratio,dir.y)*(w*sin(angle)*cap)
            return (p,mat.tex(mat.fabric(pole+perpendicular*(x*w))))
        }
    }

    private func grip(_ mesh: inout Skin, _ hand: Bone, _ sample: UV, _ sign: Float, _ k: Float) {
        let color = Paint(1, sample.x, sample.y, gloss: 0.035).finished(.skin)
        // The wrist stays seated in the cuff even at the pole. Separate
        // knuckles, curled fingers and the opposed thumb also turn with it.
        mesh.ovoid(hand, 1, sample, xy(0.022, 0.012), V(0.021, 0.026, 0.014) * k, offset: V(0, -0.013, 0))
        for i in 0..<4 {
            let x = Float(i) * 0.0091 - 0.0136
            let length: Float = [0.023, 0.03, 0.033, 0.029][i]
            let from = V(x, -0.028, 0.001 * sign) * k
            let knuckle = V(x + 0.001, -0.029 - length * 0.56, -0.003 * sign) * k
            let end = V(x + 0.002, -0.027 - length, -0.009 * sign) * k
            mesh.rod(hand, color, from: from, to: knuckle, radius: 0.0053 * k, sides: 8)
            mesh.rod(hand, color, from: knuckle, to: end, radius: 0.0048 * k, sides: 8)
            mesh.ball(hand, color, at: end, radii: V(repeating: 0.0048 * k), rings: 5, sides: 8)
        }
        mesh.ball(
            hand, color, at: V(0.018, -0.02, -0.006 * sign) * k,
            radii: V(0.008, 0.017, 0.008) * k, rot: rz(0.32), rings: 8, sides: 10)
    }

    private func trousers(_ mesh: inout Skin, _ near: Bool) {
        let thigh: Bone = near ? .thighL : .thighR
        let calf: Bone = near ? .calfL : .calfR
        let u: Float = near ? 0.339 : 0.661
        let high: Float = dress ? (age == .child ? 0.70 : 0.86) : small ? 0.543 : 0.57
        let knee: Float = dress ? high + 0.016 : 0.719
        let k: Float = dress ? 0.79 : small ? 1.05 : 1
        let front = mesh[1]
        for upper in [true, false] {
            let length = upper ? leg.x : leg.y
            let r0: Float = upper ? 0.054 : 0.040
            let r1: Float = upper ? 0.039 : dress ? 0.028 : 0.037
            let low: Float = dress ? 0.922 : 0.912
            mesh.fittedSurface(upper ? thigh : calf, rows: 28, sides: 22) { v, phi in
                let t = sat((v - 0.14) / 0.72)
                let end = (v - min(0.86, max(0.14, v))) / 0.14
                let cap = end * 1.57
                let calfCurve = sin(t * .pi) * (upper ? 0.003 : dress ? 0.009 : 0.002)
                let wave = sin(t * 25 + sin(phi * 2) * 1.5 + phi) * (dress ? 0.0005 : 0.002)
                let overlap: Float = upper && !dress ? mixf(0.59, 1, ease((t - 0.105) * 3.7)) : 1
                let r = (mixf(r0, r1, t) + calfCurve + wave) * k * overlap
                let along = -length * t - sin(cap) * r * (upper || v < 0.5 ? 0.75 : 0.44)
                let x = cos(phi) * r * cos(cap)
                let z = sin(phi) * r * cos(cap) * 0.92
                let y = upper ? mixf(high, knee, t) : mixf(knee, low, t)
                let width = min(dress ? 0.041 : 0.09, r * 0.69 / front.ratio)
                let center = mixf(u, near ? 0.351 : 0.649, t)
                let sample = xy(center - sin(phi) * width, y)
                return (V(x, along, z), front.tex(front.fabric(sample)))
            }
        }
    }

    private func shoe(_ mesh: inout Skin, _ bone: Bone) {
        let mat = mesh[1]
        let black = age == .senior
        let k: Float = small ? 0.91 : age == .child ? 0.93 : 1
        let floor = study.heel.y - 1
        // The sole has its own bevel, arch and taper. The source is a
        // single toe box, isolated from the other stride in the side study.
        let u: Float = bone == .footL ? 0.348 : 0.652
        let soleRow: Float = black ? 0.984 : 0.980
        let band = mat.across(0.958, around: u, width: 0.289)
        let mid = band.map { ($0.x + $0.y) * 0.5 } ?? u
        let radius = band.map { ($0.y - $0.x) * 0.415 } ?? 0.064
        func surface(_ t:Float,_ angle:Float)->V {
            let c = cos(angle), s = sin(angle)
            let toe = ease((c + 0.4) * 1.1)
            let arc = ease((1 - t) * 4)
            let upperFit:Float=t>0 && t<0.8 ? sin(.pi*t/0.8):0
            // The ankle-plane contour is the rig's support hull. Preserve
            // every X/Y coordinate and tailor only the upper's breadth.
            let h = t < 0.80 ? mixf(0.083, 0.017, t / 0.80) : mixf(0.017, 0, (t - 0.8) * 5)
            let roll = 0.006 * ease((c - 0.63) / 0.37)
            let cuff = ease((h - 0.025) / 0.055)
            let upper = 1 - (1 - ease(t * 9)) * 0.95
            let lower = 0.94 + 0.06 * arc
            let x = mixf(0.04, 0.002, cuff) + c * mixf(0.083, 0.031, cuff) * upper * lower
            let z = s * (0.031 + 0.005 * toe - 0.004 * cuff-0.002*upperFit) * upper * lower
            return V(x*k,floor+h+roll,z*k)
        }
        mesh.fittedSurface(bone, rows: 24, sides: 32) { t, angle in
            let c=cos(angle),s=sin(angle)
            let v = t > 0.80 ? soleRow : mixf(0.935, 0.97, t / 0.8)
            let shade = t > 0.80 ? c : s
            return (surface(t,angle), mat.tex(mat.fabric(xy(mid + shade * radius, v))))
        }
        if !black {
            let cotton = Paint(1, mid, 0.949, gloss: 0.045, light: 1.12).finished(.woven)
            for i in 0..<4 {
                let t = mixf(0.11,0.43,Float(i)/3)
                let pt=surface(t,0)+V(0,0.0016,0)
                for sign: Float in [-1, 1] {
                    mesh.rod(
                        bone, cotton, from: pt, to: surface(t,sign*0.56)+V(0,0.0016,0),
                        radius: 0.0019, sides: 6)
                }
            }
        }
    }
}

extension Skin {
    /// An elliptical garment or shoe. Derive tangents from the final
    /// surface, so pleats, seam rolls and boot bevels respond to light.
    mutating func fittedSurface(
        _ part: Bone, rows: Int, sides: Int, bands: [Bone]? = nil, split: Bool = false,
        sample: (Float, Float) -> (V, UV)
    ) {
        let offset = UInt32(vertices.count)
        let stride = UInt32(sides)
        var grid: [(V, UV)] = []
        grid.reserveCapacity((rows + 1) * sides)
        for i in 0...rows {
            for j in 0..<sides {
                var theta = Float(j) * 2 * .pi / Float(sides)
                if split {
                    // Coincident meridians either side of the seam keep
                    // triangles from interpolating through a second atlas page.
                    let half = sides / 2
                    theta = j < half ? -.pi / 2 : .pi / 2
                    theta += 0.00001 + (.pi - 0.00002) * Float(j % half) / Float(half - 1)
                }
                grid.append(sample(Float(i) / Float(rows), theta))
            }
        }
        for i in 0...rows {
            let joint = (bands?[i] ?? part).rawValue
            var box = regions[joint]
            for j in 0..<sides {
                let index = i * sides + j
                let next = i * sides + (j + 1) % sides
                let around = grid[next].0 - grid[i * sides + (j + sides - 1) % sides].0
                let along = grid[min(rows, i + 1) * sides + j].0 - grid[max(0, i - 1) * sides + j].0
                let n = simd_cross(around, along)
                let normal = simd_length_squared(n) > 1e-17 ? simd_normalize(n) : front3
                let (p, uv) = grid[index]
                vertices.append(
                    MeshPoint(point: V4(p, Float(joint)), normal: V4(normal, 1), uv: V4(uv.x, uv.y, -1, -1)))
                box.add(p)
                if i < rows {
                    let a = offset + UInt32(index), b = offset + UInt32(next)
                    indices.append(contentsOf: [a, b, a + stride, b, b + stride, a + stride])
                }
            }
            regions[joint] = box
        }
    }
}
