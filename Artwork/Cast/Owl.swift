import CoreGraphics
import Foundation
import LoopCore
import simd

/// The owl: what it has besides the rig it shares, and how each of its
/// turns (LoopCore/Antics/Owl.swift) looks. See Cast.swift.
///
/// Its rig is `Avian`, which gives it a body, a neck and legs from the
/// photographs. The head is made here instead: a skull with a flat face
/// that looks forward, two large eyes with a lid that comes down from above
/// and a third that slides across, ear tufts, and a hooked bill. So are
/// the feet. What each spare bone carries is listed in `Part`.
struct OwlCast: CastMember {
    private func individualityBasePages() -> [CGImage] { [Sheet.picture(), Flat.sheet.page()].compactMap { $0 } }

    func build(_ mesh: inout Skin, paint: Int) {
        if BirdFigure.active(.owl) {
            // Tripo's owl brings its own body (BirdFigure); the props are ours.
            Things.build(&mesh, flat: paint + 1)
            buildIndividuality(&mesh, page: paint + 2)
            return
        }
        BirdMantle.dress(&mesh,actor:.owl,center:V(-0.015,0.17,0),radii:V(0.25,0.28,0.15))
        mesh.remove([.head, .thighL, .thighR, .calfL, .calfR, .footL, .footR])
        Head.build(&mesh, art: paint, flat: paint + 1, portrait: paint + 3)
        BirdMantle.foldedWings(&mesh,actor:.owl)
        Feet.build(&mesh, art: paint, flat: paint + 1, feather: mesh.textile.swatches.count - 3)
        BirdSilhouette.owlTarsi(&mesh, page: mesh.textile.swatches.count - 3)
        Plumage.contour(&mesh, bones: [.trunk, .neck], density: 2300,
                        length: 0.027, width: 0.011, lift: 0.0020,
                        flow: V(-0.48, -1, 0), salt: 113)
        Plumage.contour(&mesh, bones: [.head], density: 4300, length: 0.013,
                        width: 0.006, lift: 0.0011, salt: 127) { p, n in
            p.x < 0.09 && n.y > -0.35
        }
        Plumage.contour(&mesh, bones: [.head], density: 6500, length: 0.009,
                        width: 0.0035, lift: 0.0007, flow: V(0, -1, 0), salt: 131) { p, _ in
            guard p.x > 0.105 && p.x < 0.180 && p.y > -0.015 && p.y < 0.17 else { return false }
            for side: Float in [-1, 1] {
                let eye = Form.eye(side), d = UV(p.y - eye.y, p.z - eye.z)
                if simd_length(d) < 0.055 { return false }
            }
            return true
        }
        Plumage.contour(&mesh,bones:[.head],density:4100,length:0.017,width:0.0037,lift:0.0008,
                        flow:V(-0.15,-1,0),salt:433) { p,n in
            p.y < 0.035 && (abs(p.z) > 0.045 || n.x < 0.4)
        }
        Things.build(&mesh, flat: paint + 1)
    
        buildIndividuality(&mesh, page: paint + 2)
    }

    /// A little warmer and deeper than the photographs, for the amber of the eyes.
    var grade: Grade {
        Grade(rim: V4(0.05, 0.043, 0.03, 1), light: V4(1.1, 1, 1.1, 1), tone: V4(1.0, 1.0, 0.02, 1))
    }

    func direct(_ m: inout LiveMotion) {
        guard let take = Take(m) else { return }
        // How far the legs fold under it, or straighten.
        var crouch: Float = 0
        switch take.name {
        case "doze": crouch = 0.3 * take.span(0.2, take.length - 0.7, soft: 0.8)
        case "threat": crouch = 0.5 * take.span(0.05, 3.8, soft: 0.3)
        case "branch": crouch = -0.1 * take.span(0.05, 4.2, soft: 0.25)
        case "pellet": crouch = 0.2 * take.span(0.3, 4.4, soft: 0.5)
        case "fluff": crouch = 0.25 * take.span(0.6, 3.6, soft: 0.6)
        default: break
        }
        m.load += CGFloat(take.w * crouch)
        // The head is held where the turn has it: no idle nodding under it.
        m.gaze -= m.gaze * CGFloat(take.w) * 0.8
    }

    func finish(_ sk: inout Skeleton, _ m: LiveMotion) {
        // How far round the head is turned, for Tripo's owl to share along
        // its neck: a swivel goes past a half turn, which the head's own
        // axes cannot tell from a turn the other way.
        var twist: Float?
        defer { BirdFigure.finish(&sk, m, actor: .owl, twist: twist) }
        defer { BirdMantle.settleWings(&sk,actor:.owl) }
        defer { finishIndividuality(&sk, m) }
        let near = max(-1, min(1, sk.toViewer.z * 1.7))
        var p = Manner(m, near: near)
        let take = Take(m)
        if let take { p.perform(take, near: near) }
        let head = settle(&sk, p)
        twist = p.turn
        if let take { stage(&sk, take, head) }
    }
}

// MARK: - Which bone carries what

private enum Part {
    static let tuftL = Bone.earL, tuftR = Bone.earR
    static let jaw = Bone.nose
    static let pupilL = Bone.prop0, pupilR = Bone.prop1
    static let lidL = Bone.prop2, lidR = Bone.prop3
    static let filmL = Bone.prop4, filmR = Bone.prop5
    static let glintL = Bone.prop6, glintR = Bone.prop7
    static let pellet = Bone.prop8, throat = Bone.prop9
    /// The marks of a hoot, the letters of a sleeper, and loose feathers.
    static let marks = [Bone.prop10, .prop11, .prop12]
    static let zeds = [Bone.prop13, .prop14]
    static let feathers = [Bone.prop15, .prop16]
}

// MARK: - Measures

/// Where things are on the head, in the head's own axes: x out of the
/// face, y up, z to its left, from the top of the neck, in body heights.
private enum Form {
    static let skullAt = RaptorPortrait.owlCenter, skullR = RaptorPortrait.owlRadii
    static let faceAt = V(0.095, 0.062, 0), faceR = V(0.085, 0.118, 0.138)
    /// What the head turns and tilts about.
    static let centre = V(0.04, 0.065, 0)
    static let eyeR = RaptorPortrait.owlEyeR
    static func eye(_ side: Float) -> V { RaptorPortrait.owlEye(side) }
    /// The eyes look a little apart.
    static func stare(_ side: Float) -> Rotation { ry(-0.07 * side) }
    static func tuft(_ side: Float) -> V { V(0.028, 0.168, 0.084 * side) }
    static let jaw = V(0.164, 0.03, 0)
    /// The shoulder, in the trunk's axes, as the rig measured it.
    static let shoulder = V(0.0854, 0.2588, 0)
}

// MARK: - Paint

private func ink(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
        blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

/// The same numbers every time: the feathers are painted once and must not
/// differ from one launch to the next.
private struct Dice {
    var state: UInt64
    init(_ seed: UInt64) { state = seed &* 0x9e3779b97f4a7c15 &+ 0x1234567 }
    mutating func next() -> CGFloat {
        state &+= 0x9e3779b97f4a7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
        z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
        z = z ^ (z >> 31)
        return CGFloat(z >> 11) / 9007199254740992
    }
    mutating func span(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * next() }
}

/// Flat colours.
private enum Flat: Int {
    case horn, talon, pupil, film, glint, mouth, toe, fluff, pellet, bone, ink, throat
    static let sheet = Swatches([
        0x3A3531, 0x221D1A, 0x050403, 0xBFD0D8, 0xFFFFFF, 0xB8595C, 0xBFAE8E, 0xECE4D2, 0x5B5148, 0xDAD4C6, 0xF2A93B,
        0xF7F2E6,
    ])
    func paint(_ page: Int, gloss: Float = 0, glow: Float = 0, light: Float = 1) -> Paint {
        Flat.sheet.paint(rawValue, on: page, gloss: gloss, glow: glow, light: light)
    }
}

/// The page of pictures: the face, an iris, and feathers.
private enum Sheet {
    static let side: CGFloat = 512
    static let face = CGRect(x: 16, y: 16, width: 240, height: 240)
    static let iris = CGRect(x: 280, y: 16, width: 112, height: 112)
    static let lid = CGRect(x: 416, y: 16, width: 32, height: 96)
    static let tuft = CGRect(x: 464, y: 16, width: 32, height: 160)
    static let breast = CGRect(x: 16, y: 272, width: 224, height: 224)

    static func middle(_ r: CGRect) -> UV { UV(Float(r.midX / side), Float(r.midY / side)) }
    static func half(_ r: CGRect, inset: CGFloat = 1) -> UV {
        UV(Float((r.width / 2 - inset) / side), Float((r.height / 2 - inset) / side))
    }
    /// A strip from its foot (the bottom of the picture) to its tip.
    static func strip(_ r: CGRect) -> (from: UV, to: UV) {
        (
            UV(Float((r.minX + 1) / side), Float((r.maxY - 1) / side)),
            UV(Float((r.maxX - 1) / side), Float((r.minY + 1) / side))
        )
    }

    static func picture() -> CGImage? {
        paintPage(width: Int(side), height: Int(side)) { c in
            c.setLineCap(.round)
            paintFace(c)
            paintIris(c)
            paintLid(c)
            paintTuft(c)
            paintBreast(c)
        }
    }

    /// The breast from in front: white at the throat, bold dark streaks on
    /// buff below it, fine bars on the belly. Its edge is ragged and what
    /// is outside it is not drawn, so the photograph shows round it.
    private static func paintBreast(_ c: CGContext) {
        let r = breast
        let mid = CGPoint(x: r.midX, y: r.midY)
        var dice = Dice(17)
        c.saveGState()
        c.clip(to: r.insetBy(dx: 3, dy: 3))
        c.beginPath()
        for k in 0..<64 {
            let a = CGFloat(k) / 64 * 2 * .pi
            let d = dice.span(0.86, 0.98)
            let p = CGPoint(x: mid.x + cos(a) * d * r.width * 0.37, y: mid.y + sin(a) * d * r.height * 0.48)
            if k == 0 { c.move(to: p) } else { c.addLine(to: p) }
        }
        c.closePath()
        c.clip()
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        if let ground = CGGradient(
            colorsSpace: space, colors: [ink(0xE4CFA4), ink(0xE9DBBD), ink(0xECE5D6)] as CFArray,
            locations: [0, 0.6, 1])
        {
            c.drawRadialGradient(
                ground, startCenter: mid, startRadius: 0, endCenter: mid, endRadius: r.width * 0.5,
                options: [.drawsAfterEndLocation])
        }
        c.setFillColor(ink(0xFBF7EC))
        c.fillEllipse(in: CGRect(x: mid.x - 44, y: r.minY + 2, width: 88, height: 46))
        for row in 0..<6 {
            let y = r.minY + 50 + CGFloat(row) * 25
            let count = row < 4 ? 5 : 4
            for k in 0..<count {
                let x = mid.x + (CGFloat(k) - CGFloat(count - 1) / 2) * 30 + (row % 2 == 0 ? 0 : 12) + dice.span(-4, 4)
                let h = max(13, 30 - CGFloat(row) * 3) + dice.span(-3, 3), w = max(5, 11 - CGFloat(row))
                c.setFillColor(ink(0xC39A5E, 0.6))
                c.fillEllipse(in: CGRect(x: x - w, y: y - 4, width: 2 * w, height: h + 8))
                c.setFillColor(ink(0x402B1A, 0.95))
                c.fillEllipse(in: CGRect(x: x - w / 2, y: y, width: w, height: h))
            }
        }
        for row in 0..<4 {
            let y = r.minY + 168 + CGFloat(row) * 12
            c.setStrokeColor(ink(0x8A6B48, 0.6))
            c.setLineWidth(3)
            c.move(to: CGPoint(x: r.minX, y: y))
            for x in stride(from: r.minX, through: r.maxX, by: 10) {
                c.addLine(to: CGPoint(x: x, y: y + dice.span(-3, 3)))
            }
            c.strokePath()
        }
        c.restoreGState()
    }

    /// The face as it is seen from straight ahead. A point of the head at
    /// (y, z) is painted at `at(z, y)`.
    private static func paintFace(_ c: CGContext) {
        let r = face
        let kx = r.width / 2 / CGFloat(Form.faceR.z), ky = r.height / 2 / CGFloat(Form.faceR.y)
        let mid = CGFloat(Form.faceAt.y)
        func at(_ z: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.midX - z * kx, y: r.midY - (y - mid) * ky) }
        func oval(_ z: CGFloat, _ y: CGFloat, _ a: CGFloat, _ b: CGFloat) -> CGRect {
            let p = at(z, y)
            return CGRect(x: p.x - a * kx, y: p.y - b * ky, width: 2 * a * kx, height: 2 * b * ky)
        }
        var dice = Dice(3)
        c.saveGState()
        let whole = r.insetBy(dx: -8, dy: -8)
        c.clip(to: whole)
        // The ruff, which is what shows of it from the side.
        c.setFillColor(ink(0xB98E58))
        c.fill(whole)
        for _ in 0..<260 {
            let a = dice.span(0, 2 * .pi), d = dice.span(0.78, 1.08)
            let p = CGPoint(x: r.midX + cos(a) * d * r.width / 2, y: r.midY + sin(a) * d * r.height / 2)
            let l = dice.span(5, 13)
            c.setStrokeColor(ink(dice.next() < 0.6 ? 0x4E3520 : 0xE6CFA0, 0.55))
            c.setLineWidth(dice.span(1.5, 3.2))
            c.move(to: p)
            c.addLine(to: CGPoint(x: p.x + cos(a) * l, y: p.y + sin(a) * l))
            c.strokePath()
        }
        // The disc.
        let disc = oval(0, mid, 0.123, 0.105)
        c.setFillColor(ink(0xDCC59C))
        c.fillEllipse(in: disc)
        c.saveGState()
        c.addEllipse(in: disc)
        c.clip()
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        for side: CGFloat in [-1, 1] {
            // Paler about each eye, with the fine feathers running out from it.
            let eye = at(0.07 * side, 0.088)
            if let glow = CGGradient(
                colorsSpace: space, colors: [ink(0xF6EEDB), ink(0xF0E2C4, 0.85), ink(0xDCC59C, 0)] as CFArray,
                locations: [0, 0.55, 1])
            {
                c.drawRadialGradient(
                    glow, startCenter: eye, startRadius: 0.03 * kx, endCenter: eye, endRadius: 0.105 * kx, options: [])
            }
            for k in 0..<64 {
                let a = (CGFloat(k) + dice.span(-0.3, 0.3)) / 64 * 2 * .pi
                let from = dice.span(0.044, 0.052), to = dice.span(0.07, 0.112)
                c.setStrokeColor(ink(k % 2 == 0 ? 0xA9834F : 0xFFF8E6, k % 2 == 0 ? 0.5 : 0.6))
                c.setLineWidth(dice.span(0.9, 1.8))
                c.move(to: CGPoint(x: eye.x + cos(a) * from * kx, y: eye.y + sin(a) * from * ky))
                c.addLine(to: CGPoint(x: eye.x + cos(a) * to * kx, y: eye.y + sin(a) * to * ky))
                c.strokePath()
            }
        }
        // The forehead comes down between the brows in the colour of the crown.
        c.move(to: at(0, 0.098))
        c.addLine(to: at(0.125, 0.172))
        c.addLine(to: at(0.125, 0.2))
        c.addLine(to: at(-0.125, 0.2))
        c.addLine(to: at(-0.125, 0.172))
        c.closePath()
        c.setFillColor(ink(0xBE9560))
        c.fillPath()
        for _ in 0..<70 {
            let z = dice.span(-0.11, 0.11), y = dice.span(0.1 + abs(z) * 0.6, 0.185)
            let p = at(z, y)
            c.setStrokeColor(ink(dice.next() < 0.7 ? 0x4A321E : 0xE9D5A8, 0.6))
            c.setLineWidth(dice.span(1.4, 2.6))
            c.move(to: p)
            c.addLine(to: CGPoint(x: p.x + z * 60, y: p.y - dice.span(5, 11)))
            c.strokePath()
        }
        for side: CGFloat in [-1, 1] {
            // A dark line over a white brow: the frown.
            c.setStrokeColor(ink(0x2E1E12))
            c.setLineWidth(7)
            c.move(to: at(0.012 * side, 0.112))
            c.addQuadCurve(to: at(0.124 * side, 0.176), control: at(0.06 * side, 0.15))
            c.strokePath()
            c.setStrokeColor(ink(0xFFFBF0))
            c.setLineWidth(8.5)
            c.move(to: at(0.011 * side, 0.094))
            c.addQuadCurve(to: at(0.118 * side, 0.158), control: at(0.055 * side, 0.134))
            c.strokePath()
            // The socket, most of it under the eye itself.
            c.setFillColor(ink(0x1D130C))
            c.fillEllipse(in: oval(0.0715 * side, 0.088, 0.05, 0.051))
        }
        // The bristles about the bill, and the white of the chin.
        c.setFillColor(ink(0xFFFBF0))
        c.fillEllipse(in: oval(0, 0.052, 0.027, 0.047))
        c.fillEllipse(in: oval(0, -0.022, 0.075, 0.036))
        for k in 0..<40 {
            let a = CGFloat(k) / 39 * .pi
            let from = at(0.02 * cos(a), 0.05 - 0.02 * sin(a))
            let to = at(0.06 * cos(a) * dice.span(0.7, 1), 0.05 - 0.062 * sin(a) * dice.span(0.75, 1))
            c.setStrokeColor(ink(k % 3 == 0 ? 0xC9B48C : 0xFFFBF0, 0.8))
            c.setLineWidth(dice.span(1, 2))
            c.move(to: from)
            c.addLine(to: to)
            c.strokePath()
        }
        c.restoreGState()
        // The dark rim of the disc, broken like feathers.
        c.setStrokeColor(ink(0x3A2616))
        c.setLineWidth(6)
        c.saveGState()
        c.translateBy(x: disc.midX, y: disc.midY)
        c.scaleBy(x: disc.width / 2, y: disc.height / 2)
        // Open at the top, where the brows run out to the tufts.
        c.addArc(center: .zero, radius: 1, startAngle: -0.16 * .pi, endAngle: 1.16 * .pi, clockwise: false)
        c.restoreGState()
        c.strokePath()
        for k in 0..<90 {
            let a = (-0.16 + 1.32 * CGFloat(k) / 89) * .pi
            let d = dice.span(0.93, 1.04)
            let p = CGPoint(x: disc.midX + cos(a) * d * disc.width / 2, y: disc.midY + sin(a) * d * disc.height / 2)
            c.setFillColor(ink(k % 2 == 0 ? 0x24170D : 0xEAD7AE, 0.85))
            let s = dice.span(2.2, 4.2)
            c.fillEllipse(in: CGRect(x: p.x - s, y: p.y - s, width: 2 * s, height: 2 * s))
        }
        c.restoreGState()
    }

    /// An eye from in front: the amber of an eagle-owl, darker at its edge.
    private static func paintIris(_ c: CGContext) {
        let r = iris
        let mid = CGPoint(x: r.midX, y: r.midY), full = r.width / 2
        var dice = Dice(5)
        c.saveGState()
        c.clip(to: r.insetBy(dx: -8, dy: -8))
        c.setFillColor(ink(0x150D08))
        c.fill(r.insetBy(dx: -8, dy: -8))
        let edge = 0.76 * full
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        if let amber = CGGradient(
            colorsSpace: space, colors: [ink(0xFFD84A), ink(0xFFAE1C), ink(0xF07A08), ink(0xB84A02)] as CFArray,
            locations: [0, 0.45, 0.86, 1])
        {
            c.saveGState()
            c.addEllipse(in: CGRect(x: mid.x - edge, y: mid.y - edge, width: 2 * edge, height: 2 * edge))
            c.clip()
            c.drawRadialGradient(amber, startCenter: mid, startRadius: 0, endCenter: mid, endRadius: edge, options: [])
            for k in 0..<72 {
                let a = (CGFloat(k) + dice.span(-0.4, 0.4)) / 72 * 2 * .pi
                c.setStrokeColor(ink(k % 2 == 0 ? 0xA94700 : 0xFFE680, 0.35))
                c.setLineWidth(dice.span(0.7, 1.5))
                let from = dice.span(0.12, 0.3) * full, to = dice.span(0.5, 0.76) * full
                c.move(to: CGPoint(x: mid.x + cos(a) * from, y: mid.y + sin(a) * from))
                c.addLine(to: CGPoint(x: mid.x + cos(a) * to, y: mid.y + sin(a) * to))
                c.strokePath()
            }
            c.restoreGState()
        }
        c.setStrokeColor(ink(0x3C1A04))
        c.setLineWidth(3.5)
        c.strokeEllipse(in: CGRect(x: mid.x - edge, y: mid.y - edge, width: 2 * edge, height: 2 * edge))
        // The least the pupil ever is.
        c.setFillColor(ink(0x050403))
        c.fillEllipse(in: CGRect(x: mid.x - 9, y: mid.y - 9, width: 18, height: 18))
        c.restoreGState()
    }

    /// A lid from its middle (the top of the picture) to its edge.
    private static func paintLid(_ c: CGContext) {
        let r = lid.insetBy(dx: -8, dy: -8)
        c.saveGState()
        c.clip(to: r)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        if let skin = CGGradient(
            colorsSpace: space,
            colors: [ink(0xC9A874), ink(0xBB955F), ink(0xA07A4A), ink(0x2B1B10), ink(0x2B1B10)] as CFArray,
            locations: [0, 0.6, 0.8, 0.88, 1])
        {
            c.drawLinearGradient(
                skin, start: CGPoint(x: r.midX, y: lid.minY), end: CGPoint(x: r.midX, y: lid.maxY),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        c.restoreGState()
    }

    /// One feather of a tuft: dark down the middle and at the tip, tawny at
    /// its edges and its foot.
    private static func paintTuft(_ c: CGContext) {
        let r = tuft.insetBy(dx: -8, dy: -8)
        c.saveGState()
        c.clip(to: r)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        if let ground = CGGradient(
            colorsSpace: space, colors: [ink(0x8A6238), ink(0xC49A62), ink(0xBF9660)] as CFArray,
            locations: [0, 0.5, 1])
        {
            c.drawLinearGradient(
                ground, start: CGPoint(x: r.midX, y: tuft.minY), end: CGPoint(x: r.midX, y: tuft.maxY),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        // The dark streak widens to take the whole tip.
        c.setFillColor(ink(0x2A1B10))
        c.move(to: CGPoint(x: tuft.minX - 8, y: tuft.minY - 8))
        c.addLine(to: CGPoint(x: tuft.maxX + 8, y: tuft.minY - 8))
        c.addLine(to: CGPoint(x: tuft.maxX + 8, y: tuft.minY + 26))
        c.addLine(to: CGPoint(x: tuft.midX + 5, y: tuft.minY + 80))
        c.addLine(to: CGPoint(x: tuft.midX + 2.5, y: tuft.maxY + 8))
        c.addLine(to: CGPoint(x: tuft.midX - 2.5, y: tuft.maxY + 8))
        c.addLine(to: CGPoint(x: tuft.midX - 5, y: tuft.minY + 80))
        c.addLine(to: CGPoint(x: tuft.minX - 8, y: tuft.minY + 26))
        c.closePath()
        c.fillPath()
        c.restoreGState()
    }
}

// MARK: - Making parts

extension Skin {
    /// A tapering tube along a path: a bill, a talon, a toe, a feather of a
    /// tuft. `across` and `flat` squeeze it along `wide` and at right
    /// angles to that. With `strip`, a picture runs up it from its foot,
    /// seen on both of its faces.
    fileprivate mutating func horn(
        _ bone: Bone, _ paint: Paint, path: [V], radii: [Float], across: Float = 1, flat: Float = 1,
        wide: V = front3, strip: (from: UV, to: UV)? = nil, sides: Int = 10
    ) {
        guard path.count >= 2, path.count == radii.count else { return }
        var points = [(p: V, n: V, uv: UV?)]()
        var triangles = [UInt32]()
        var run = [Float](repeating: 0, count: path.count)
        for i in 1..<path.count { run[i] = run[i - 1] + simd_length(path[i] - path[i - 1]) }
        let whole = max(0.00001, run[path.count - 1])
        for i in 0..<path.count {
            let along = simd_normalize(path[min(path.count - 1, i + 1)] - path[max(0, i - 1)])
            var a = wide - simd_dot(wide, along) * along
            if simd_length_squared(a) < 1e-8 { a = up3 - simd_dot(up3, along) * along }
            a = simd_normalize(a)
            let b = simd_cross(along, a)
            for k in 0..<sides {
                let angle = Float(k) / Float(sides) * 2 * Float.pi
                let cs = cos(angle), sn = sin(angle)
                let p = path[i] + (a * (cs * across) + b * (sn * flat)) * radii[i]
                let n = a * (cs / max(0.05, across)) + b * (sn / max(0.05, flat))
                let uv = strip.map {
                    UV(mixf($0.from.x, $0.to.x, 0.5 + 0.5 * cs), mixf($0.from.y, $0.to.y, run[i] / whole))
                }
                points.append((p, n, uv))
                if i < path.count - 1 {
                    let q = UInt32(i * sides + k), r = UInt32(i * sides + (k + 1) % sides), s = UInt32(sides)
                    triangles += [q, r, q + s, r, r + s, q + s]
                }
            }
        }
        add(bone, paint, points: points, triangles: triangles)
    }

    /// Part of a sphere about the bone's own origin: `half` is how far it
    /// reaches from its middle, which is at +x of `rot`. A lid. With
    /// `strip`, a picture runs from its middle to its edge.
    fileprivate mutating func cap(
        _ bone: Bone, _ paint: Paint, radius: Float, rot: Rotation = eye3, half: Float,
        strip: (from: UV, to: UV)? = nil, rings: Int = 7, sides: Int = 20
    ) {
        var points = [(p: V, n: V, uv: UV?)]()
        var triangles = [UInt32]()
        for j in 0...rings {
            let from = half * Float(j) / Float(rings)
            for k in 0..<sides {
                let round = Float(k) / Float(sides) * 2 * Float.pi
                let d = rot * V(cos(from), sin(from) * cos(round), sin(from) * sin(round))
                // Map the full feather patch across the dome. Repeating
                // a single column around every latitude produces rings
                // on the closed eye.
                let uv = strip.map { bounds in
                    let f = UV(0.5 - 0.5 * d.z, 0.5 + 0.5 * d.y)
                    return bounds.from + (bounds.to - bounds.from) * f
                }
                points.append((d * radius, d, uv))
                if j < rings {
                    let q = UInt32(j * sides + k), r = UInt32(j * sides + (k + 1) % sides), s = UInt32(sides)
                    triangles += [q, r, q + s, r, r + s, q + s]
                }
            }
        }
        add(bone, paint, points: points, triangles: triangles)
    }

    /// A round, slightly domed patch facing +x that lies on a ball of
    /// `on` whatever the bone's scale (s², s, s) makes of it: a pupil.
    fileprivate mutating func lens(_ bone: Bone, _ paint: Paint, radius: Float, on ball: Float, sides: Int = 24) {
        var points = [(p: V, n: V, uv: UV?)]()
        var triangles = [UInt32]()
        let rings = 4
        let sag = radius * radius / (2 * ball)
        for j in 0...rings {
            let out = Float(j) / Float(rings)
            for k in 0..<sides {
                let round = Float(k) / Float(sides) * 2 * Float.pi
                let across = V(0, cos(round), sin(round))
                points.append((V(-sag * out * out, 0, 0) + across * (radius * out), right3 + across * (0.9 * out), nil))
                if j < rings {
                    let q = UInt32(j * sides + k), r = UInt32(j * sides + (k + 1) % sides), s = UInt32(sides)
                    triangles += [q, r, q + s, r, r + s, q + s]
                }
            }
        }
        add(bone, paint, points: points, triangles: triangles)
    }
}

// MARK: - The head

private enum Head {
    static func build(_ mesh: inout Skin, art: Int, flat: Int, portrait: Int) {
        RaptorPortrait.sculpt(&mesh, .owl, page: portrait)
        for side: Float in [-1, 1] { RaptorPortrait.owlRim(&mesh, side: side, page: portrait) }
        // Real orbital recesses and a small exposed cornea. The measured
        // feather map has neither a baked iris nor a second painted bill.
        let ahead = ry(.pi / 2)
        let r = Form.eyeR
        for side: Float in [1, -1] {
            let left = side > 0
            let look = Form.stare(side)
            mesh.ball(
                .head, Paint(portrait + 1, 0.5, 0.5).finished(.photograph), at: Form.eye(side), radii: V(repeating: r),
                rot: look * ahead, patch: UV(0.5, 0.5), rings: 22, sides: 36)
            mesh.lens(left ? Part.pupilL : Part.pupilR, Flat.pupil.paint(flat, gloss: 0.42), radius: 0.0145, on: r)
            // Closed, the lid is in front of the eye and a little above.
            mesh.cap(
                left ? Part.lidL : Part.lidR, Paint(portrait + 2, 0.5, 0.5).finished(.photograph),
                radius: r * 1.055, rot: rz(0.09), half: 1.22,
                strip: (UV(left ? 0.15 : 0.85, 0.95), UV(left ? 0.85 : 0.15, 0.05)), rings: 16, sides: 36)
            mesh.cap(left ? Part.filmL : Part.filmR, Flat.film.paint(flat, gloss: 0.7), radius: r * 1.045, half: 1.26)
            mesh.ball(
                left ? Part.glintL : Part.glintR, Flat.glint.paint(flat, glow: 0.2), radii: V(0.0010, 0.0035, 0.0035),
                rings: 4, sides: 10)

            // A tuft: three feathers, the middle one longest. The bone's y
            // runs up it and its z out to that side of the head.
            let tuft = left ? Part.tuftL : Part.tuftR
            let strip = (from: UV(0.06, 0.97), to: UV(0.94, 0.03))
            let wide = simd_normalize(V(0.5, 0, 0.87 * side))
            mesh.horn(
                tuft, Paint(portrait + 4, 0.5, 0.5).finished(.photograph),
                path: [V(0, -0.012, 0), V(0.002, 0.033, 0.003 * side), V(0, 0.074, 0.01 * side), V(-0.006, 0.105, 0.02 * side)],
                radii: [0.020, 0.020, 0.012, 0.0004], flat: 0.48, wide: wide, strip: strip)
            mesh.horn(
                tuft, Paint(portrait + 4, 0.5, 0.5, light: 0.96).finished(.photograph),
                path: [V(0.013, -0.012, 0), V(0.020, 0.029, 0.0), V(0.025, 0.058, 0.006 * side), V(0.027, 0.078, 0.012 * side)],
                radii: [0.015, 0.015, 0.009, 0.0004], flat: 0.48, wide: wide, strip: strip)
            mesh.horn(
                tuft, Paint(portrait + 4, 0.5, 0.5, light: 0.94).finished(.photograph),
                path: [V(-0.013, -0.012, 0), V(-0.018, 0.029, 0.004 * side), V(-0.025, 0.062, 0.012 * side), V(-0.030, 0.086, 0.022 * side)],
                radii: [0.015, 0.015, 0.009, 0.0004], flat: 0.48, wide: wide, strip: strip)
        }
        // The bill: hooked, and all but hidden in the bristles.
        let horn = Flat.horn.paint(flat, gloss: 0.55)
        mesh.horn(
            .head, horn,
            path: [V(0.142, 0.065, 0), V(0.171, 0.060, 0), V(0.188, 0.047, 0), V(0.196, 0.027, 0), V(0.190, 0.004, 0), V(0.181, -0.014, 0)],
            radii: [0.019, 0.020, 0.017, 0.012, 0.006, 0.0005], across: 0.76, sides: 16)
        mesh.horn(
            Part.jaw, Flat.horn.paint(flat, gloss: 0.45, light: 0.9),
            path: [V(-0.012, 0, 0), V(0.01, -0.002, 0), V(0.024, -0.003, 0), V(0.032, -0.001, 0)],
            radii: [0.017, 0.016, 0.011, 0.0005], across: 0.8, flat: 0.6)
        mesh.ball(Part.jaw, Flat.mouth.paint(flat), at: V(0.006, 0.004, 0), radii: V(0.014, 0.0045, 0.009), rings: 6, sides: 10)
    }
}

// MARK: - The breast

private enum Breast {
    /// What of the trunk the picture covers, in the trunk's own axes.
    static let top: Float = 0.3, bottom: Float = -0.14, half: Float = 0.17

    /// A second skin just outside the front of the trunk the rig made,
    /// which is where its photograph, taken from the side, is stretched.
    static func build(_ mesh: inout Skin, art: Int) {
        let trunk = Float(Bone.trunk.rawValue)
        let r = Sheet.breast, side = Float(Sheet.side)
        var points = [(p: V, n: V, uv: UV?)]()
        var triangles = [UInt32]()
        var made = [UInt32: UInt32]()
        for t in stride(from: 0, to: mesh.indices.count - 2, by: 3) {
            let corner = [mesh.indices[t], mesh.indices[t + 1], mesh.indices[t + 2]]
            guard
                corner.allSatisfy({
                    let v = mesh.vertices[Int($0)]
                    return v.point.w == trunk && v.normal.x > 0.2 && v.point.y < top
                })
            else { continue }
            for c in corner {
                if made[c] == nil {
                    let v = mesh.vertices[Int(c)]
                    let p = V(v.point.x, v.point.y, v.point.z), n = V(v.normal.x, v.normal.y, v.normal.z)
                    let u = sat(0.5 - p.z / (2 * half)), w = sat((top - p.y) / (top - bottom))
                    made[c] = UInt32(points.count)
                    points.append(
                        (
                            p + n * 0.004, n,
                            UV((Float(r.minX) + Float(r.width) * u) / side, (Float(r.minY) + Float(r.height) * w) / side)
                        ))
                }
                triangles.append(made[c]!)
            }
        }
        if !triangles.isEmpty { mesh.add(.trunk, Paint(art, 0, 0), points: points, triangles: triangles) }
    }
}

// MARK: - The feet

private enum Feet {
    /// Feathered to the claws. The bone is at the ankle, a little above
    /// the ground the talons stand on.
    static func build(_ mesh: inout Skin, art: Int, flat: Int, feather: Int) {
        for bone in [Bone.footL, Bone.footR] {
            let toe = Flat.toe.paint(flat), talon = Flat.talon.paint(flat, gloss: 0.7)
            mesh.ball(bone, Paint(feather, 0.60, 0.84).finished(.photograph), at: V(0.002, 0.004, 0),
                      radii: V(0.029, 0.025, 0.029), patch: UV(0.03, 0.04), rings: 12, sides: 20)
            // Three toes ahead and one behind.
            let toes: [(V, V)] = [
                (V(0.072, -0.008, 0), V(1, 0, 0)), (V(0.062, -0.008, 0.036), V(0.86, 0, 0.5)),
                (V(0.062, -0.008, -0.036), V(0.86, 0, -0.5)), (V(-0.04, -0.008, 0), V(-1, 0, 0)),
            ]
            for (end, way) in toes {
                mesh.horn(bone, toe, path: [V(0, -0.002, 0), end * 0.5 + V(0, 0.003, 0), end], radii: [0.013, 0.012, 0.0095], sides: 8)
                mesh.horn(
                    bone, talon,
                    path: [end, end + way * 0.014 + V(0, 0.003, 0), end + way * 0.026 + V(0, -0.002, 0), end + way * 0.031 + V(0, -0.0098, 0)],
                    radii: [0.0075, 0.0062, 0.004, 0.0004], wide: simd_cross(way, up3), sides: 8)
            }
        }
    }
}

// MARK: - Things

private enum Things {
    static func build(_ mesh: inout Skin, flat: Int) {
        // A pellet: fur, with a small bone or two showing.
        mesh.ball(Part.pellet, Flat.pellet.paint(flat), radii: V(0.05, 0.037, 0.037), rings: 8, sides: 12)
        mesh.ball(Part.pellet, Flat.bone.paint(flat), at: V(0.028, 0.02, 0.016), radii: V(0.016, 0.008, 0.008), rings: 4, sides: 8)
        mesh.ball(Part.pellet, Flat.bone.paint(flat), at: V(-0.022, 0.018, -0.018), radii: V(0.008, 0.013, 0.008), rings: 4, sides: 8)
        // The white of the throat, which only shows when it calls.
        mesh.ball(Part.throat, Flat.throat.paint(flat), radii: V(0.075, 0.07, 0.085), rings: 10, sides: 16)
        let mark = Flat.ink.paint(flat, glow: 1)
        for bone in Part.marks {
            // An arc that bulges ahead, about the bone's own origin.
            var path = [V](), radii = [Float]()
            for k in 0...10 {
                let a = (Float(k) / 10 - 0.5) * 1.8
                path.append(V(cos(a), sin(a), 0) * 0.13)
                radii.append(0.015 * (0.4 + 0.6 * sin(Float(k) / 10 * .pi)))
            }
            mesh.horn(bone, mark, path: path, radii: radii, sides: 8)
        }
        for bone in Part.zeds {
            let a: Float = 0.036
            mesh.rod(bone, mark, from: V(-a, a, 0), to: V(a, a, 0), radius: 0.0085, sides: 8)
            mesh.rod(bone, mark, from: V(a, a, 0), to: V(-a, -a, 0), radius: 0.0085, sides: 8)
            mesh.rod(bone, mark, from: V(-a, -a, 0), to: V(a, -a, 0), radius: 0.0085, sides: 8)
        }
        for bone in Part.feathers {
            mesh.ball(bone, Flat.fluff.paint(flat), radii: V(0.042, 0.004, 0.015), rings: 6, sides: 10)
            mesh.rod(bone, Flat.toe.paint(flat), from: V(-0.05, 0, 0), to: V(0.036, 0, 0), radius: 0.002, sides: 6)
        }
    }
}

/// The pellet once the bill has let go of it: it falls, bounces twice and
/// rolls to a stop.
private enum Pellet {
    static let shown: Float = 2.05, dropped: Float = 2.3, gone: Float = 5.0
    static let radius: Float = 0.036, gravity: Float = 13.4
    /// About where the bill is when it lets go, from the ground under the body.
    static let from = V(0.44, 0.36, 0)
    /// How far along and how high, `s` seconds after it is let go.
    static func flight(_ s: Float) -> (x: Float, y: Float) {
        let height = from.y - radius
        let fall = sqrt(2 * height / gravity)
        if s < fall { return (0.1 * s, radius + height - 0.5 * gravity * s * s) }
        var time = s - fall, x = 0.1 * fall
        var up = gravity * fall * 0.42, along: Float = 0.32
        for _ in 0..<2 {
            let hop = 2 * up / gravity
            if time < hop { return (x + along * time, radius + up * time - 0.5 * gravity * time * time) }
            time -= hop; x += along * hop
            up *= 0.42; along *= 0.7
        }
        return (x + along / 3.5 * (1 - exp(-3.5 * time)), radius)
    }
}

// MARK: - What it does unasked

/// A value that goes through `keys` (seconds, value), easing from each to
/// the next.
private func keyed(_ t: Float, _ keys: [(Float, Float)]) -> Float {
    var last = keys[0]
    if t <= last.0 { return last.1 }
    for key in keys.dropFirst() {
        if t < key.0 { return last.1 + (key.1 - last.1) * ease((t - last.0) / max(0.0001, key.0 - last.0)) }
        last = key
    }
    return last.1
}

/// Shaped like one blink: 0, quickly 1, more slowly 0 again.
private func once(_ t: Float, _ start: Float, _ lasting: Float) -> Float {
    let x = (t - start) / lasting
    guard x > 0, x < 1 else { return 0 }
    return x < 0.38 ? ease(x / 0.38) : ease((1 - x) / 0.62)
}

/// Everything about the owl that can change from one moment to the next,
/// besides what the rig poses. Without a turn these are the small things
/// it does all the time; a turn changes them.
private struct Manner {
    /// Each upper lid, from 0 (wide open) to 1 (shut), and each third lid.
    var lidL: Float, lidR: Float
    var filmL: Float = 0, filmR: Float = 0
    /// From 0 (a point) to 1 (the whole iris).
    var pupil: Float
    /// Each tuft from 0 (laid back) to 1 (straight up).
    var tuftL: Float, tuftR: Float
    /// The bill, from shut to as wide as it goes.
    var gape: Float = 0
    /// The head: turned (toward -z when more), nodded up, tipped onto its
    /// +z ear (all in radians), and moved, in the body's axes.
    var turn: Float, nod: Float = 0, tip: Float = 0
    var shift = V.zero
    var headSize: Float = 1
    /// The body: how much bigger than itself each way; tipped back about
    /// the hips, turned about its upright, leaned to one side.
    var puff = V(repeating: 1)
    var pitch: Float = 0, shake: Float = 0, sway: Float = 0
    /// The white throat swollen, and the wings out, from 0 to 1.
    var throat: Float = 0, spread: Float = 0

    func mixed(_ b: Manner, _ w: Float) -> Manner {
        var o = self
        o.lidL = mixf(lidL, b.lidL, w); o.lidR = mixf(lidR, b.lidR, w)
        o.filmL = mixf(filmL, b.filmL, w); o.filmR = mixf(filmR, b.filmR, w)
        o.pupil = mixf(pupil, b.pupil, w)
        o.tuftL = mixf(tuftL, b.tuftL, w); o.tuftR = mixf(tuftR, b.tuftR, w)
        o.gape = mixf(gape, b.gape, w)
        o.turn = mixf(turn, b.turn, w); o.nod = mixf(nod, b.nod, w); o.tip = mixf(tip, b.tip, w)
        o.shift = mix3(shift, b.shift, w)
        o.headSize = mixf(headSize, b.headSize, w)
        o.puff = mix3(puff, b.puff, w)
        o.pitch = mixf(pitch, b.pitch, w); o.shake = mixf(shake, b.shake, w); o.sway = mixf(sway, b.sway, w)
        o.throat = mixf(throat, b.throat, w); o.spread = mixf(spread, b.spread, w)
        return o
    }

    static func pulse(_ t: Double, every: Double, lasting: Double, salt: Double) -> Float {
        let n = floor(t / every)
        let start = n * every + hash(n + salt) * (every - lasting)
        return once(Float(t - start), 0, Float(lasting))
    }
    static func hash(_ x: Double) -> Double {
        let s = sin(x * 127.1 + 311.7) * 43758.5453
        return s - floor(s)
    }
    /// A value that holds still, then goes quickly to another, as an
    /// owl's head does: between -1 and 1.
    static func glance(_ t: Double, every: Double, salt: Double) -> Float {
        let n = floor(t / every)
        let x = Float(t - n * every)
        let a = Float(hash(n - 1 + salt) * 2 - 1), b = Float(hash(n + salt) * 2 - 1)
        return a + (b - a) * ease(x / 0.32)
    }

    init(_ m: LiveMotion, near: Float) {
        let t = Double(m.seconds)
        let tired = Float(m.tired), alert = Float(m.alert)
        let rushed = sat(Float(m.air) + Float(m.lift) + Float(m.pace) * 0.6)
        let blink = Manner.pulse(t, every: 4.7, lasting: 0.46, salt: 1)
        let heavy: Float = 0.055 + 0.50 * ease((tired - 0.4) / 0.5) - 0.035 * alert
        lidL = heavy + (1 - heavy) * blink
        lidR = lidL
        let film = Manner.pulse(t, every: 7.3, lasting: 0.4, salt: 2)
        filmL = film
        filmR = film
        pupil = 0.5 + 0.05 * Float(sin(t * 0.63)) + 0.16 * alert - 0.12 * tired
        let flick = Manner.pulse(t, every: 6.1, lasting: 0.5, salt: 3)
        let up: Float = 0.5 + 0.4 * alert - 0.3 * tired - 0.5 * rushed
        tuftL = up + 0.3 * flick
        tuftR = up + 0.3 * Manner.pulse(t, every: 8.3, lasting: 0.5, salt: 4)
        // It looks about in quick, exact turns and holds still between
        // them, mostly on the side the person watching is on.
        let look = 0.6 * Manner.glance(t, every: 3.4, salt: 5) + 0.4 * Manner.glance(t, every: 5.9, salt: 6)
        let calm = 1 - 0.75 * alert
        turn = -2.5 * Float(m.headLead) - near * (0.5 + 0.42 * look) * calm + (1 - abs(near)) * 0.3 * look * calm
        tip = 0.1 * Manner.glance(t, every: 4.3, salt: 7) * calm
    }

    // MARK: The turns

    /// What a turn makes of all this, taken up and given back with its weight.
    mutating func perform(_ take: Take, near: Float) {
        var q = self
        let t = take.t
        // Which way the head turns to face the person watching.
        let d: Float = near >= 0 ? -1 : 1
        func both(_ lid: Float) { q.lidL = lid; q.lidR = lid }
        func tufts(_ up: Float) { q.tuftL = up; q.tuftR = up }
        switch take.name {
        case "swivel":
            // Round by way of the viewer until it looks behind, and past
            // that; then back the way it came, quickly, and a little beyond.
            let far = Float.pi * (1.1 + 0.16 * take.seed)
            let keys: [(Float, Float)] = [
                (0.3, turn), (1.4, d * 1.5), (2.0, d * 1.5), (3.7, d * far), (4.8, d * far), (5.4, -d * 0.7),
                (6.0, -d * 0.7), (6.5, turn),
            ]
            q.turn = keyed(t, keys)
            let speed = min(1, abs(q.turn - keyed(t - 0.07, keys)) * 4)
            q.tip = 0.2 * d * take.span(3.9, 4.7, soft: 0.25)
            q.nod = 0.06 * take.span(3.6, 4.8, soft: 0.3)
            both(mixf(lidL, 0.05, take.span(0.3, 6.2, soft: 0.3)) + 0.9 * once(t, 1.55, 0.36))
            q.filmL = once(t, 4.05, 0.45)
            q.filmR = q.filmL
            q.pupil = 0.6
            tufts(0.92 - 0.6 * speed)
        case "gauge":
            // The eyes stay on the viewer; the head goes from side to side
            // and then round, and at the end down and up.
            let on = take.span(0.35, 6.3, soft: 0.3)
            let side = keyed(t, [(0.7, 0), (1.25, 1), (1.65, 1), (2.35, -1), (2.75, -1), (3.4, 1), (3.6, 1)])
            let round = 4 * Float.pi * ease((t - 3.6) / 2.0)
            let out = 1 - ease((t - 5.6) / 0.5)
            let z = 0.105 * (t < 3.6 ? side : cos(round)) * out
            let y = (t < 3.6 ? 0 : 0.06 * sin(round) * out) - 0.075 * once(t, 5.75, 0.75) - 0.015 * on
            q.shift = V(0.02 * on, y, z)
            q.turn = mixf(turn, z * 1.6, on)
            q.tip = mixf(tip, -z * 1.3, on)
            both(mixf(lidL, 0.03, on))
            q.pupil = mixf(pupil, 0.2 + 0.1 * abs(z) / 0.105, on)
            tufts(mixf(tuftL, 1, on))
        case "tilt":
            let way: Float = take.seed < 0.5 ? 1 : -1
            let quarter = Float.pi / 2 * 0.97
            let on = take.span(0.3, 5.5, soft: 0.3)
            q.tip = way * keyed(t, [(0.5, 0), (1.5, quarter), (2.7, quarter), (3.5, -quarter), (4.7, -quarter), (5.4, 0)])
            q.turn = mixf(turn, 0, on)
            q.nod = 0.04 * on
            q.shift = V(0.02, 0.02, 0) * on
            both(mixf(lidL, 0, on) + once(t, 2.05, 0.4) + once(t, 4.1, 0.4))
            q.pupil = mixf(pupil, 0.72, take.span(0.6, 5.2, soft: 0.8))
            tufts(mixf(tuftL, 1, on))
        case "wink":
            let first = take.seed < 0.5
            let one = take.span(0.8, 2.2, soft: 0.45), two = take.span(2.6, 4.0, soft: 0.45)
            let on = take.span(0.3, 4.3, soft: 0.3)
            let left = first ? one : two, right = first ? two : one
            q.lidL = mixf(lidL, 0.04, on) + 0.96 * left
            q.lidR = mixf(lidR, 0.04, on) + 0.96 * right
            q.tip = mixf(tip, 0.2 * (left - right), on)
            q.turn = mixf(turn, 0, on)
            q.pupil = mixf(pupil, 0.8, on)
            q.tuftL = mixf(tuftL, 0.9, on) - 0.6 * left
            q.tuftR = mixf(tuftR, 0.9, on) - 0.6 * right
        case "fluff":
            // Thin for a moment, then out to a ball; shaken; thin again
            // before it is itself.
            let big = keyed(t, [(0.15, 0), (0.5, -0.12), (1.5, 1), (3.3, 1), (3.9, -0.14), (4.5, 0)])
            q.puff = V(1 + 0.2 * big, 1 + 0.42 * big, 1 + 0.62 * big)
            let quake = take.span(1.7, 3.2, soft: 0.35)
            let beat = (t - 1.7) * 2 * Float.pi * 6.5
            q.shake = 0.3 * quake * sin(beat)
            // The head is late, and the tufts later.
            q.turn = mixf(turn, -0.45 * sin(beat - 1), quake)
            q.tip = mixf(tip, 0.22 * sin(beat - 0.5), quake)
            let shut = take.span(0.8, 3.5, soft: 0.4)
            both(mixf(lidL, 0.93, shut))
            q.tuftL = mixf(tuftL, 0.05, shut) + 0.3 * quake * sin(beat - 2) + 0.5 * once(t, 3.6, 0.9)
            q.tuftR = mixf(tuftR, 0.05, shut) - 0.3 * quake * sin(beat - 2) + 0.5 * once(t, 3.7, 0.9)
            q.headSize = 1 + 0.1 * max(0, big)
            q.shift = V(0, -0.085 * max(0, big), 0)
        case "hoot":
            // A short one and a long one, a breath before each.
            let short = take.span(0.9, 1.4, soft: 0.14), long = take.span(2.1, 3.2, soft: 0.16)
            let breath = take.span(0.3, 0.95, soft: 0.25) + take.span(1.55, 2.15, soft: 0.25)
            let voice = max(short, long)
            let on = take.span(0.2, 3.7, soft: 0.3)
            q.throat = voice
            q.gape = 0.24 * voice
            q.pitch = 0.05 * breath - 0.2 * voice
            q.puff = V(1 + 0.05 * breath - 0.03 * voice, 1 + 0.04 * breath, 1 + 0.07 * breath)
            q.nod = 0.06 * voice
            q.shift = V(0.03 * voice, 0.012 * breath, 0)
            both(mixf(lidL, 0.5, voice))
            q.turn = mixf(turn, d * 0.2, on)
            q.tip = mixf(tip, 0, on)
            tufts(mixf(tuftL, 0.95, on))
        case "pellet":
            let bent = take.span(0.25, 4.6, soft: 0.6)
            let first = once(t, 0.95, 0.42), second = once(t, 1.45, 0.42), third = once(t, 1.95, 0.5)
            let heave = first + second + third
            let look = take.span(2.75, 4.5, soft: 0.3)
            let shut = take.span(0.5, 2.6, soft: 0.25)
            q.pitch = -0.28 * bent - 0.06 * heave
            q.puff = V(1 + 0.07 * heave, 1 - 0.05 * heave, 1 + 0.09 * heave)
            q.shift = V(0.05 * bent + 0.05 * heave, -0.04 * bent - 0.02 * heave, 0)
            q.nod = -0.3 * bent - 0.12 * heave - 0.2 * look
            q.gape = 0.3 * first + 0.55 * second + take.span(1.95, 2.5, soft: 0.15)
            both(mixf(mixf(lidL, 1, shut), 0.02, look))
            q.tip = mixf(tip, 0, bent) + 0.4 * (take.span(3.0, 3.7, soft: 0.25) - take.span(3.85, 4.5, soft: 0.25))
            q.turn = mixf(turn, d * 0.12, bent)
            q.pupil = mixf(pupil, 0.25, look)
            tufts(mixf(mixf(tuftL, 0.1, shut), 1, look))
        case "doze":
            let on = take.span(0.2, take.length - 0.7, soft: 0.8)
            let breath = sin(t * 1.9)
            q.puff = V(1 + (0.13 + 0.015 * breath) * on, 1 + (0.07 + 0.02 * breath) * on, 1 + 0.16 * on)
            // The head sinks slowly, twice, and comes up with a start.
            func droop(_ a: Float, _ b: Float) -> Float {
                if t < a { return 0 }
                if t < b { let x = (t - a) / (b - a); return x * x }
                return 1 - ease((t - b) / 0.22)
            }
            let down = max(droop(1.4, 3.3), droop(4.0, 5.7))
            let woken = once(t, 3.3, 0.9) + once(t, 5.7, 0.8)
            q.nod = (-0.45 * down + 0.07 * woken) * on
            q.shift = V(0.03 * down, -0.03 * on - 0.035 * down, 0)
            q.tip = mixf(tip, 0.14 * down, on)
            let half = mixf(0.56 + 0.26 * down, 0.1, woken), closed = mixf(1, 0.55, woken)
            q.lidL = mixf(lidL, near >= 0 ? half : closed, on)
            q.lidR = mixf(lidR, near >= 0 ? closed : half, on)
            tufts(mixf(tuftL, 0.12, on) + 0.6 * woken)
            q.pupil = mixf(pupil, 0.4, on)
            q.turn = mixf(turn, d * 0.4, on)
        case "threat":
            let on = keyed(t, [(0.1, 0), (0.48, 1.1), (0.75, 1), (3.5, 1), (4.1, 0)])
            let held = take.span(0.7, 3.5, soft: 0.4)
            let rock = sin((t - 0.7) * 2 * Float.pi * 0.75) * held
            q.spread = on
            q.puff = V(1 + 0.3 * on, 1 + 0.12 * on, 1 + 0.3 * on)
            q.sway = 0.13 * rock
            q.shift = V(0.05 * on, -0.07 * on, 0.05 * rock)
            q.nod = -0.1 * on
            q.tip = mixf(tip, 0.22 * rock, sat(on))
            var clack: Float = 0
            for k in 0..<3 { clack += once(t, 1.0 + 0.24 * Float(k), 0.2) + once(t, 2.4 + 0.24 * Float(k), 0.2) }
            q.gape = 0.6 * clack
            both(mixf(lidL, 0, sat(on)))
            q.pupil = mixf(pupil, 0.1, sat(on))
            tufts(mixf(tuftL, 0, sat(on)))
            q.turn = mixf(turn, 0, sat(on))
            q.headSize = 1 + 0.08 * on
        case "branch":
            // Thin, tall and shut; then one eye, to see whether it worked.
            let on = keyed(t, [(0.05, 0), (0.3, 1.08), (0.5, 1), (4.0, 1), (4.35, -0.25), (4.75, 0)])
            let stiff = sat(on)
            q.puff = V(1 - 0.27 * on, 1 + 0.16 * on, 1 - 0.3 * on)
            q.pitch = 0.26 * on
            q.shift = V(-0.01, 0.03, 0) * on
            q.headSize = 1 - 0.1 * on
            let peek = take.span(2.0, 2.75, soft: 0.3) + take.span(3.25, 3.7, soft: 0.14)
            let slit = mixf(0.84, 0.08, peek)
            q.lidL = mixf(lidL, near >= 0 ? slit : 0.84, stiff)
            q.lidR = mixf(lidR, near >= 0 ? 0.84 : slit, stiff)
            q.turn = mixf(turn, d * 0.5 * peek, stiff)
            q.tip = mixf(tip, 0, stiff)
            q.sway = 0.03 * sin(t * 1.7) * stiff
            q.pupil = mixf(pupil, 0.3, stiff)
            tufts(mixf(tuftL, 1, stiff))
        default: return
        }
        self = mixed(q, take.w)
    }
}

// MARK: - Putting it together

private struct Mount {
    var at: V, turn: Rotation, size: Float
    func point(_ p: V) -> V { at + turn * (p * size) }
}

extension OwlCast {
    /// Places everything the rig does not: the body and the head as the
    /// manner has them, and what hangs on the head.
    fileprivate func settle(_ sk: inout Skeleton, _ p: Manner) -> Mount {
        // The body, about its hips.
        let hip = sk.origin(.trunk), trunk = sk.turn(.trunk)
        let extra = rx(p.sway) * rz(p.pitch) * ry(p.shake)
        /// Where something fixed to the trunk has gone to.
        func carried(_ q: V) -> V { hip + extra * (trunk * (p.puff * (trunk.transpose * (q - hip)))) }
        let was = sk.origin(.head), shoulder = hip + trunk * Form.shoulder
        var top = was, neck = shoulder
        if p.puff != V(repeating: 1) || p.pitch != 0 || p.shake != 0 || p.sway != 0 {
            sk.put(.trunk, at: hip, rot: extra * trunk, scale: p.puff)
            neck = carried(shoulder)
            top = neck + extra * (was - shoulder)
            for wing in [Bone.wingL, .wingR] {
                let size = simd_length(sk.basis(wing).columns.0)
                sk.put(wing, at: carried(sk.origin(wing)), rot: extra * sk.turn(wing), scale: size)
            }
        }
        top += p.shift
        if simd_distance_squared(top, was) > 1e-10 { sk.lay(.neck, from: neck, to: top, stretched: true) }
        if p.spread > 0.001 {
            // Out to the sides and turned forward, like a shield.
            let open = sat(p.spread)
            for side: Float in [1, -1] {
                let wing: Bone = side > 0 ? .wingL : .wingR
                let size = simd_length(sk.basis(wing).columns.0)
                let out = extra * ry(side * (.pi / 2 + 0.45)) * rz(0.5)
                let rot = Rotation(simd_slerp(simd_quatf(sk.turn(wing)), simd_quatf(out), ease(open)))
                let at = carried(shoulder + trunk * V(-0.02, -0.02, side * 0.085))
                sk.put(wing, at: mix3(sk.origin(wing), at, open), rot: rot, scale: mixf(size, 1, open) * max(1, p.spread))
            }
        }
        if p.throat > 0.001 {
            sk.put(Part.throat, at: carried(hip + trunk * V(0.2, 0.24, 0)), rot: extra * trunk, scale: 1.25 * sat(p.throat))
        }

        // The rig nods the head and turns it. Keep the nod, and turn it
        // about the middle of the skull instead of the top of the neck.
        let rigged = sk.turn(.head)
        let nod = atan2(-rigged.columns.1.x, rigged.columns.1.y)
        let level = rz(nod)
        let turned = ry(p.turn) * rz(nod + p.nod) * rx(p.tip)
        let middle = top + level * Form.centre
        let head = Mount(at: middle - turned * (Form.centre * p.headSize), turn: turned, size: p.headSize)
        sk.put(.head, at: head.at, rot: head.turn, scale: head.size)

        let r = Form.eyeR
        // Where the light catches a wet eye does not turn with the head.
        let shine = simd_normalize(sk.toViewer * 0.86 + up3 * 0.46 - sk.toScreenRight * 0.2)
        for side: Float in [1, -1] {
            let left = side > 0
            let eye = head.point(Form.eye(side))
            let look = head.turn * Form.stare(side)
            let lid = sat(left ? p.lidL : p.lidR), film = sat(left ? p.filmL : p.filmR)
            let wide = 0.2 + 0.8 * sat(p.pupil)
            sk.put(
                left ? Part.pupilL : Part.pupilR, at: eye + look.columns.0 * ((r + 0.0012) * head.size), rot: look,
                scale: V(wide * wide, wide, wide) * head.size)
            sk.put(left ? Part.lidL : Part.lidR, at: eye, rot: look * rz((1 - lid) * 1.95), scale: head.size)
            if film < 0.008 { sk.hide(left ? Part.filmL : Part.filmR) }
            else { sk.put(left ? Part.filmL : Part.filmR, at: eye, rot: look * ry(side * (1 - film) * 2.15), scale: head.size) }
            let open = sat(1.4 - 2.2 * max(lid, film))
            sk.put(
                left ? Part.glintL : Part.glintR, at: eye + shine * (r * 1.02 * head.size),
                rot: Skeleton.swing(from: right3, to: shine), scale: head.size * open)

            let raised = sat(left ? p.tuftL : p.tuftR)
            let flat = V(-0.8, 0.3, 0.52 * side), up = V(-0.12, 0.9, 0.42 * side)
            let way = simd_normalize(mix3(flat, up, raised))
            sk.put(
                left ? Part.tuftL : Part.tuftR, at: head.point(Form.tuft(side)),
                rot: head.turn * Skeleton.swing(from: up3, to: way), scale: head.size)
        }
        let gape = sat(p.gape)
        sk.put(
            Part.jaw, at: head.point(Form.jaw + V(-0.02 * (1 - ease(gape * 3)), 0.004 * (1 - gape), 0)),
            rot: head.turn * rz(0.12 - 0.87 * gape), scale: head.size)
        return head
    }

    /// What a turn brings with it: marks of sound, a pellet, loose feathers.
    fileprivate func stage(_ sk: inout Skeleton, _ take: Take, _ head: Mount) {
        let t = take.t, w = take.w
        let mouth = head.point(V(0.2, 0.022, 0))
        switch take.name {
        case "hoot":
            // Each call sends arcs out ahead, one after another.
            let calls: [(start: Float, count: Int)] = [(0.95, 2), (2.15, 3)]
            let life: Float = 0.75
            for call in calls {
                for k in 0..<call.count {
                    let age = t - call.start - 0.16 * Float(k)
                    guard age > 0, age < life else { continue }
                    let part = age / life
                    let size = 0.55 + 0.75 * part
                    let seen = ease(age / 0.08) * ease((life - age) / 0.25) * w
                    let far = 0.07 + 0.42 * pow(part, 0.8)
                    sk.put(Part.marks[k], at: mouth + V(far - 0.13 * size, 0.012, 0), scale: size * seen)
                }
            }
        case "pellet":
            guard t > Pellet.shown else { return }
            let since = t - Pellet.dropped
            var at = mouth
            var spin: Float = 0
            if since > 0 {
                let flight = Pellet.flight(since)
                let loose = ease(since / 0.2)
                at = V(
                    mixf(mouth.x, Pellet.from.x, loose) + flight.x,
                    flight.y + (mouth.y - Pellet.from.y) * (1 - ease(since / 0.1)), mouth.z * (1 - loose))
                spin = -flight.x / Pellet.radius
            }
            let size = ease((t - Pellet.shown) / 0.2) * (1 - ease((t - Pellet.gone) / 0.5)) * w
            sk.put(Part.pellet, at: at, rot: rz(spin), scale: size)
        case "doze":
            // A letter for each breath while the head is sinking.
            let births: [[Float]] = [[1.8, 4.3], [2.6, 5.1]]
            let life: Float = 1.5
            for (k, bone) in Part.zeds.enumerated() {
                for born in births[k] {
                    let age = t - born
                    guard age > 0, age < life else { continue }
                    let seen = ease(age / 0.2) * ease((life - age) / 0.4) * w
                    let at = head.point(V(-0.02, 0.2, 0)) + V(-0.07 - 0.05 * age + 0.03 * sin(age * 2.6), 0.06 + 0.2 * age, 0)
                    sk.put(bone, at: at, rot: sk.facingViewer * rz(0.2 * sin(age * 2.1)), scale: (0.7 + 0.6 * age / life) * seen)
                }
            }
        case "fluff":
            // Two feathers shaken loose, on the side they can be seen
            // from. They rock down slowly and lie.
            let front: Float = sk.toViewer.z >= 0 ? 1 : -1
            for (k, bone) in Part.feathers.enumerated() {
                let age = t - 2.0 - 0.45 * Float(k)
                guard age > 0 else { continue }
                let side: Float = k == 0 ? 1 : -1
                let start = V(-0.08 + 0.22 * side, 0.6, 0.3 * front)
                let landing = (start.y + 0.12 - 0.012) / 0.3
                let aloft = min(age, landing)
                let rocking = sat((landing - age) / 0.4)
                let at = V(
                    start.x + 0.07 * sin(aloft * 3.1 + Float(k)) + 0.03 * aloft * side,
                    max(0.012, start.y + 0.12 * (1 - exp(-age * 5)) - 0.3 * age), start.z)
                let seen = ease(age / 0.15) * ease((take.length - 0.35 - t) / 0.4) * w
                sk.put(
                    bone, at: at, rot: ry(aloft * 1.3 + Float(k)) * rz(0.6 * rocking * sin(aloft * 3.1 + Float(k) + 1.2)),
                    scale: seen)
            }
        default: break
        }
    }
}

// MARK: - Personal prop work
extension OwlCast {
    private static let individualityColors = Swatches([
        0xE6C992, 0x426B73, 0x70AEB3, 0x628A41, 0xAC753E, 0xF3EFE0, 0x4D392C, 0xCF7861,
    ])
    func pages() -> [CGImage] {
        individualityBasePages() + [Self.individualityColors.page()].compactMap { $0 } + RaptorPortrait.pages(.owl) + BirdProps.pages() + BirdMantle.pages(.owl)
    }
    /// Keep the face details together, including the lids and whiskers already fitted.
    private func individualityLook(_ sk: inout Skeleton, pitch: Float, yaw: Float = 0, w: Float) {
        sk.move(
            [.head, .earL, .earR, .nose, .prop0, .prop1, .prop2, .prop3, .prop4, .prop5, .prop6, .prop7, .prop9],
            turn: ry(yaw * w) * rz(pitch * w), about: sk.origin(.head))
    }
    private func buildIndividuality(_ mesh: inout Skin, page: Int) {
        func ink(_ n: Int, gloss: Float = 0) -> Paint { Self.individualityColors.paint(n, on: page, gloss: gloss) }

        BirdProps.leaf(&mesh, .prop17)
        mesh.ball(.prop18, ink(1, gloss: 0.5), radii: V(0.022, 0.012, 0.016), rings: 7, sides: 10)
        for z: Float in [-1, 1] {
            for x: Float in [-0.012, 0, 0.012] {
                mesh.rod(
                    .prop18, ink(6), from: V(x, 0, z * 0.009), to: V(x - 0.006, -0.008, z * 0.025), radius: 0.0015,
                    sides: 5)
            }
        }

    }
    private func finishIndividuality(_ sk: inout Skeleton, _ m: LiveMotion) {
        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        guard a.name == "leafListen" else { return }
        let work = a.during(0.04, 0.95, soft: 0.10)
        let watch = a.during(0.12, 0.78)
        let pin = a.ramp(0.38, 0.49) * (1 - a.ramp(0.65, 0.76))
        let leaf = V(0.17, 0.012, side * 0.055)
        individualityLook(&sk, pitch: -0.45 * watch, yaw: 0.14 * sin(a.t * 3) * watch, w: w)
        sk.move(
            [.head, .earL, .earR, .nose] + Array(Bone.prop.prefix(8)),
            by: V(0.018 * sin(a.t * 4) * watch, 0.012 * cos(a.t * 4) * watch, 0) * w)
        sk.put(.prop17, at: leaf, rot: rz(0.09 * sin(a.t * 12) * (1 - pin)), scale: work * w)
        let escape = a.ramp(0.69, 0.88)
        sk.put(
            .prop18, at: leaf + V(-0.02 + 0.24 * escape, 0.008, side * 0.04 * escape),
            rot: ry(0.15 * sin(a.t * 19)), scale: work * w)
        let thigh: Bone = near ? .thighL : .thighR, calf: Bone = near ? .calfL : .calfR,
            foot: Bone = near ? .footL : .footR
        let home = sk.origin(foot)
        let goal = mix3(home, leaf + V(-0.035, 0.045, side * 0.02), pin * w)
        let reached = sk.limb(thigh, calf, from: sk.origin(thigh), to: goal, pole: V(-1, 0.15, 0))
        sk.put(foot, at: reached.end, rot: sk.turn(foot))
        // Follow the escaped beetle with two brisk, separated head motions.
        individualityLook(&sk, pitch: 0, yaw: 0.28 * a.ramp(0.74, 0.78) - 0.12 * a.ramp(0.84, 0.88), w: w)

    }
}
