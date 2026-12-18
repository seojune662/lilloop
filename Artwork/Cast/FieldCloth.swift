import CoreGraphics
import Foundation
import simd

/// Small, real-colour fabric tiles. The use of an inset on every side
/// keeps the colour of an adjacent material out of the final mip levels.
enum FieldCloth: Int, CaseIterable {
    case thermal, indigo, turnout, leather

    private static let cuts: [CGImage?] = allCases.map { cloth in
        guard let image = Art.fieldFabrics() else { return nil }
        let side = min(image.width, image.height) / 2
        let area = CGRect(x: side * (cloth.rawValue % 2), y: side * (cloth.rawValue / 2),
                          width: side, height: side).insetBy(dx: 12, dy: 12)
        guard let crop = image.cropping(to: area) else { return nil }
        return paintPage(width: 384, height: 384) { context in
            context.translateBy(x: 0, y: 384)
            context.scaleBy(x: 1, y: -1)
            context.interpolationQuality = .high
            let bounds = CGRect(x: 0, y: 0, width: 384, height: 384)
            context.draw(crop, in: bounds)
            if cloth == .indigo {
                // Keep the dye and weave. Large highlights on the fold of
                // the reference would otherwise repeat across every sleeve.
                context.setFillColor(CGColor(srgbRed: 0.13, green: 0.134, blue: 0.155, alpha: 0.61))
                context.fill(bounds)
            }
        }
    }

    var page: CGImage? { Self.cuts[rawValue] }
}

/// A sewn limb with biased folds, shaped muscle volume and gathered
/// cloth near the joint. The seam and the fasteners share the very same
/// parameterization as the garment, so they stay seated as the arm moves.
struct SuitLimb {
    let bone: Bone
    let length: Float
    let shoulder: Float
    let cuff: Float
    let fullness: Float
    let side: Float
    let squash: Float
    let pleat: Float
    let offset: Float

    init(_ bone: Bone, _ length: Float, _ shoulder: Float, _ cuff: Float, side: Float,
         fullness: Float, squash: Float = 1, pleat: Float = 0.003, offset: Float = 0) {
        self.bone = bone
        self.length = length
        self.shoulder = shoulder
        self.cuff = cuff
        self.fullness = fullness
        self.side = side
        self.squash = squash
        self.pleat = pleat
        self.offset = offset
    }

    private func axis(_ t: Float) -> V {
        let c = sin(sat(t) * .pi)
        return V(offset * c, -length * t, side * fullness * 0.53 * c)
    }

    func point(_ t: Float, _ angle: Float, raise: Float = 0) -> V {
        let u = sat(t)
        let c = cos(angle), s = sin(angle)
        let arc = max(0, sin(u * .pi))
        let knee = 1 - ease(abs(u - 0.855) / 0.24)
        let elbow = 1 - ease(abs(u - 0.19) / 0.22)
        let bell = 1 - ease(abs(u - 0.42) / 0.53)
        let hem = t < 0 ? -length * t / (shoulder * 0.85) : length * (t - 1) / (cuff * 0.83)
        let cap = sqrt(max(0.0001, 1 - pow(sat(hem), 2)))
        let skew = angle * side + u * 2.6
        let diagonal = 1.8 * sin(skew) + 0.7 * sin(3 * skew + u * 5)
        let folds = sin(39 * u + diagonal) + 0.48 * cos(63 * u + 2.8 * c - s)
        let wrist = (0.23 * arc + 0.77 * knee + 0.58 * elbow) * folds
        let seam = (0.53 * cos(5 * skew - 7 * u) + 0.31 * sin(11 * angle + 3 * u)) * arc
        let shape = mixf(shoulder, cuff, ease(u)) + fullness * bell + pleat * (wrist + seam)
        let radial = max(0.00015, shape * cap + raise)
        return axis(t) + V(radial * c, 0, radial * squash * s)
    }

    func build(_ mesh: inout Skin, fabric: Paint, thread: Paint) {
        let upper = -shoulder * 0.85 / length
        let lower = 1 + cuff * 0.83 / length
        AerialRig.surface(&mesh, bone, fabric, rows: 54, sides: 40) { v, u in
            point(mixf(upper, lower, v), (u - 0.5) * 2 * .pi)
        }
        let line = (0...30).map { i -> V in
            let t = Float(i) / 30
            return point(t, side * (2.03 + 0.073 * sin(t * 4.4)), raise: 0.00039)
        }
        mesh.aerialTube(bone, thread, line, radius: 0.00089, sides: 6)
    }

    /// The folded-under edges sink into the underlying garment rather
    /// than floating above a hollow cylinder as its cross section varies.
    func band(_ mesh: inout Skin, from: Float, to: Float, fabric: Paint, roll: Float = 0.0018,
              bias: Float = 0, bulge: Float = 0, textured: Bool = false) {
        AerialRig.surface(&mesh, bone, fabric, rows: 12, sides: 48, textured: textured) { v, u in
            let a = (u - 0.5) * 2 * Float.pi
            let t = mixf(from, to, v) + bias * cos(a)
            let edge = ease(min(v, 1 - v) * 12)
            let fold = bulge * pow(max(0, sin(v * .pi)), 0.78)
            return point(t, a, raise: mixf(-0.00082, roll, edge) + fold)
        }
    }
}
