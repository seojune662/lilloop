import CoreGraphics
import Foundation
import LoopCore
import simd

/// The turns 감스트 gets off his scooter for (Sources/LoopCore/Antics/Gamst.swift),
/// scripted to the clips they come from (GamstCues):
///
/// - "dismount": he gets off, stretches with his hands on his back, looks
///   round and asks the way, and gets back on.
/// - "shotgun": bored, he lets the scooter fall over, turns round in a puff
///   of smoke into the red Korea shirt with his gaming chair behind him,
///   sits, holds his head through "이게 뭐야" and pounds the arms of the
///   chair at his sides with both fists on every one of the twelve thumps
///   of the recording (broadcast uX_Et5er1Ck, 22:31), his right fist up
///   beside his head and down, his left pumping at his chest, then lifts
///   them off to his lap and leans back, calm again.
/// - "peach": the same way into the blue Barcelona shirt with a fork and a
///   canned peach half on it; he looks down at it, brings it up to his
///   lips, holds it there half in his mouth on the fork, takes it in whole
///   and chews (ZUYG1KAh6SE, 24:03), and says "뽀또 개 레전드".
/// - "crash": the front wheel catches and he goes over the handlebar onto
///   his face; he groans, gets up rubbing his back (swearing, when rude
///   turns are allowed), picks the scooter up and rides on. Also after a
///   hard landing (PlaySimulation.landed).
///
/// After each he picks the scooter up and sits back on it, so that every
/// turn ends where riding begins. Everything is scripted for a viewer on
/// his right (+z) and mirrored when they are on his left, so that he turns
/// to them and falls away from them either way.
enum GamstActs {
    enum Act: String, CaseIterable {
        case dismount, shotgun, peach, crash

        var script: GamstScript {
            switch self {
            case .dismount: GamstActs.dismount
            case .shotgun: GamstActs.shotgun
            case .peach: GamstActs.peach
            case .crash: GamstActs.crash
            }
        }
    }

    // MARK: Places, for a viewer on his right

    /// Standing on the near side of the scooter, and where he plays a
    /// reaction, ahead of it.
    static let beside = V(0, 0, 0.27)
    static let spot = V(0.5, 0, 0.27)
    /// Turned to the viewer.
    static let toViewer: Float = -.pi / 2

    // MARK: Stances

    static var still: Skeleton { GamstRide.rest.skeleton }
    /// Standing, his knees a little bent over flat feet (`ankle`).
    static let standHips = V(0.0073, 0.342, 0)

    /// His shoes as the models have them, all three outfits alike: bound
    /// toes down, the heel 1.1 to 1.5 cm over the ball. Flat on the ground,
    /// heel and ball both down to within 3 mm, a foot is turned toes up by
    /// `flat` and its ankle is then `ankle` over the ground
    /// (GamstContactTests measures both on the models).
    static let flat: Float = 0.113
    static let ankle: Float = 0.062

    /// A way along the ground for the toes, turned up by `flat`.
    static func level(_ along: V) -> V {
        simd_normalize(V(along.x, 0, along.z)) * cos(flat) + V(0, sin(flat), 0)
    }

    /// A hand hanging by his side as he stands, under hips at `hips`.
    static func hanging(_ side: Float, hips: V = standHips) -> GamstStance.Hand {
        let bone: Bone = side > 0 ? .handL : .handR
        let off = still.origin(bone) - still.origin(.pelvis)
        let r = still.turn(bone)
        return GamstStance.Hand(
            at: hips + off + V(0.008, 0.006, side * 0.012), pole: V(-0.3, -0.1, side), fingers: -r.columns.1,
            back: side * r.columns.2)
    }

    /// A foot flat on the ground beside `p`, toes a little out.
    static func planted(_ p: V, yaw: Float, side: Float, spread: Float = 0.075, ahead: Float = 0.005)
        -> GamstStance.Foot
    {
        let r = ry(yaw)
        return GamstStance.Foot(
            at: p + r * V(ahead, ankle, side * spread), pole: r * V(1, 0.1, side * 0.25),
            toes: level(r * V(1, 0, side * 0.18)), up: V(0, 1, 0))
    }

    /// Where a foot rests on the scooter's foot bar (GamstScooter.pegTop),
    /// as it stands upright: the ankle (at the inner edge of the shoe) just
    /// clear of the deck, the shoe out over the end of the bar, the bar
    /// under the arch; and which way its toes go, a little out.
    static func onPeg(_ side: Float) -> V { V(0.025, GamstScooter.pegTop + ankle, side * 0.045) }
    static func pegToes(_ side: Float) -> V { ry(-side * 0.1) * level(V(1, 0, 0)) }

    /// A foot of his somewhere off the ground, flat, toes `out` (radians)
    /// and `up` from flat (radians).
    static func lifted(_ p: V, side: Float, out: Float = 0.12, up: Float = 0, pole: V = V(1, 0.2, 0.4))
        -> GamstStance.Foot
    {
        GamstStance.Foot(
            at: p, pole: V(pole.x, pole.y, side * pole.z),
            toes: ry(-side * out) * V(cos(flat + up), sin(flat + up), 0), up: V(0, 1, 0))
    }

    /// A foot lying on its top behind him (face down or kneeling), toes
    /// back and tipped down by `tipped` so that the shoe's collar and toe
    /// box both rest on the ground; its ankle is then `lying` over it
    /// (GamstContactTests measures both on the model).
    static let tipped: Float = 0.52, lying: Float = 0.036
    static func lyingFoot(_ p: V, side: Float, pole: V = V(0, -1, 0.3)) -> GamstStance.Foot {
        GamstStance.Foot(
            at: p + V(0, lying, 0), pole: V(pole.x, pole.y, side * pole.z), toes: V(-cos(tipped), -sin(tipped), 0),
            up: V(sin(tipped), -cos(tipped), 0))
    }

    static func standing(at p: V, yaw: Float) -> GamstStance {
        var s = GamstStance(
            at: p, yaw: yaw, hands: (hanging(1), hanging(-1)),
            feet: (planted(p, yaw: yaw, side: 1), planted(p, yaw: yaw, side: -1)))
        s.hips = standHips
        return s
    }

    /// On the scooter as GamstRide sits him there: hands on the grips and
    /// feet on the foot bar, both holding on wherever the scooter goes.
    static let riding: GamstStance = {
        func grip(_ side: Float) -> GamstStance.Hand {
            let bar = GamstScooter.place(V(GamstScooter.grip.x, GamstScooter.grip.y, side * GamstScooter.grip.z))
            let wrist = bar + V(-0.062, 0.022, -side * 0.004)
            return GamstStance.Hand(
                at: wrist, pole: V(-0.2, -0.35, side), fingers: simd_normalize(bar - wrist + V(0, -0.012, 0)),
                back: V(0, 1, 0), hold: 1, on: wrist)
        }
        func peg(_ side: Float) -> GamstStance.Foot {
            let ankle = onPeg(side)
            return GamstStance.Foot(
                at: ankle, pole: V(1, 0.15, side * 0.55), toes: pegToes(side), up: V(0, 1, 0), hold: 1, on: ankle)
        }
        var s = GamstStance(hands: (grip(1), grip(-1)), feet: (peg(1), peg(-1)))
        s.hips = GamstScooter.place(GamstScooter.seat) + V(0, 0.062, 0)
        s.pitch = GamstRide.lean * 0.45
        s.lean = GamstRide.lean * 0.55
        s.look = V(0, GamstRide.lean * 0.75, 0)
        return s
    }()

    /// The same angle as `angle`, the nearest to `ref`.
    static func nearest(_ angle: Float, to ref: Float) -> Float {
        angle + 2 * .pi * ((ref - angle) / (2 * .pi)).rounded()
    }

    // MARK: Pieces every turn is made of

    /// Off the seat to the near side, to stand beside it facing ahead, in
    /// 1.1 s. Sitting, his feet do not reach the ground (the seat is higher
    /// than his legs are long), so the near foot comes up off the foot bar
    /// and out past its end, and he slides off the edge of the seat until
    /// it is down; up onto that leg, the other foot comes up off the bar,
    /// over the deck under the front of the seat and behind the stem, out
    /// past the end of the bar and down beside the first; then the first
    /// steps out.
    static func getOff(_ k: inout GamstKeys, from t: Float) {
        k.add(t + 0.14) { s in
            s.hips = V(-0.075, 0.375, 0.04); s.pitch = 0.12; s.lean = 0.28; s.roll = 0.04
            s.look = V(-0.3, -0.05, 0)
            s.footL = lifted(V(0.035, 0.19, 0.115), side: 1)
        }
        let down = V(-0.035, 0, 0.215)
        k.add(t + 0.38) { s in
            s.hips = V(-0.05, 0.356, 0.155); s.pitch = 0.08; s.lean = 0.22; s.roll = 0.08
            s.look = V(-0.2, -0.02, 0)
            s.footL = planted(down, yaw: 0, side: 1, spread: 0, ahead: 0)
        }
        k.add(t + 0.5) { s in
            s.hips = V(-0.035, 0.352, 0.18); s.pitch = 0.04; s.lean = 0.16; s.roll = 0.04
            s.handL = hanging(1, hips: s.hips)
        }
        k.add(t + 0.56) { s in s.footR = lifted(V(0.03, 0.205, -0.045), side: -1, out: 0, up: 0.3, pole: V(1, 0.3, 0.2)) }
        k.add(t + 0.68) { s in
            s.hips = V(-0.03, 0.35, 0.185); s.lean = 0.1; s.roll = 0.02
            s.look = V(-0.1, 0.02, 0)
            s.footR.at = V(0.022, 0.205, 0.06)
            s.handR = hanging(-1, hips: s.hips)
        }
        k.add(t + 0.78) { s in s.footR.at = V(0.01, 0.18, 0.17) }
        var stand = standing(at: beside, yaw: nearest(0, to: k.last.yaw))
        stand.footL = planted(down, yaw: 0, side: 1, spread: 0, ahead: 0)  // where it came down
        stand.hips = standHips + V(0, 0, -0.06)
        k.put(t + 0.92, stand)
        k.add(t + 1.1) { s in
            s.hips = standHips
            s.footL = planted(beside, yaw: s.yaw, side: 1)
        }
    }

    /// From standing beside it facing ahead, back onto the seat, in 1.25 s:
    /// the near foot a step in, hands to the grips, the other foot up, over
    /// the deck and down on its side of the foot bar; then, sitting down,
    /// the near foot up and in over its end of the bar and down on it.
    static func getOn(_ k: inout GamstKeys, from t: Float) {
        let yaw = k.last.yaw
        let at = k.last.at
        k.add(t + 0.14) { s in
            s.hips = standHips + V(-0.02, 0.004, -0.06)
            s.footL = planted(V(-0.02, 0, 0.215), yaw: 0, side: 1, spread: 0, ahead: 0)
        }
        k.add(t + 0.3) { s in
            s.hips = V(-0.025, 0.348, -0.085); s.lean = 0.1; s.pitch = 0.03; s.look = V(0, 0.1, 0)
            for side: Float in [1, -1] {
                var h = riding.hand(side)
                h.at -= at
                s.setHand(side, h)
            }
        }
        k.add(t + 0.42) { s in s.footR = lifted(V(0.01, 0.18, 0.17), side: -1, out: 0, up: 0.3, pole: V(1, 0.3, 0.2)) }
        k.add(t + 0.54) { s in
            s.hips = V(-0.015, 0.35, -0.09); s.lean = 0.12; s.roll = 0.03
            s.footR.at = V(0.022, 0.205, 0.06)
        }
        k.add(t + 0.66) { s in s.footR.at = V(0.03, 0.205, -0.045) }
        k.add(t + 0.74) { s in
            s.hips = V(-0.03, 0.352, -0.1); s.lean = 0.14; s.roll = 0.01
            s.footR = riding.footR
        }
        k.add(t + 0.88) { s in
            s.hips = V(-0.06, 0.374, -0.17); s.lean = 0.2; s.roll = -0.02
            s.footL = lifted(V(0.02, 0.19, 0.14), side: 1)
        }
        let seated = riding.hips - at
        k.add(t + 1.0) { s in
            s.hips = seated; s.roll = 0
            s.pitch = riding.pitch; s.lean = riding.lean; s.look = riding.look
            s.footL.at = V(0.03, 0.19, 0.045)
        }
        k.add(t + 1.1) { s in s.footL = riding.footL }
        var sat = riding
        sat.yaw = yaw
        k.put(t + 1.25, sat)
    }

    /// Turns on the spot to `yaw`, a foot at a time.
    static func turn(_ k: inout GamstKeys, to yaw: Float, from t: Float, taking d: Float = 0.3) {
        let y0 = k.last.yaw, at = k.last.at
        k.add(t + d * 0.5) { s in
            s.yaw = y0 + (yaw - y0) * 0.55
            s.footL = planted(at, yaw: yaw, side: 1)
        }
        k.add(t + d) { s in
            s.yaw = yaw
            s.footR = planted(at, yaw: yaw, side: -1)
        }
    }

    /// Walks from where he stands to `to`, facing the way he already faces.
    static func walk(_ k: inout GamstKeys, to p: V, from t: Float, step: Float = 0.2) {
        let start = k.last.at, yaw = k.last.yaw
        let d = p - start
        let steps = max(2, Int((simd_length(d) / 0.17).rounded(.up)))
        for i in 1...steps {
            let first = i % 2 == 1
            let side: Float = first ? 1 : -1
            let along = Float(i) / Float(steps)
            let lead = i == steps ? V.zero : simd_normalize(d) * 0.04
            k.add(t + step * Float(i)) { s in
                s.at = start + d * along
                s.setFoot(side, planted(start + d * along + lead, yaw: yaw, side: side))
                // The other arm swings forward with each step.
                var swing = s.hand(-side)
                swing.at = hanging(-side).at + V(i == steps ? 0 : 0.035, 0, 0)
                s.setHand(-side, swing)
                var back = s.hand(side)
                back.at = hanging(side).at + V(i == steps ? 0 : -0.025, 0, 0)
                s.setHand(side, back)
            }
        }
        // Feet together where he stops.
        k.add(t + step * Float(steps) + step * 0.8) { s in
            s.footL = planted(p, yaw: yaw, side: 1); s.footR = planted(p, yaw: yaw, side: -1)
        }
    }

    /// A turn right round on the spot with a little hop, in a puff of
    /// smoke: what he changes his clothes in. 0.58 s; the cloud begins
    /// 0.03 s in and is thickest when the clothes change, 0.23 s in.
    static func spin(_ k: inout GamstKeys, from t: Float) {
        let y0 = k.last.yaw, at = k.last.at
        func feet(_ s: inout GamstStance, _ yaw: Float, _ lift: Float) {
            for side: Float in [1, -1] {
                var f = planted(at, yaw: yaw, side: side)
                f.at.y += lift
                f.toes = simd_normalize(f.toes + V(0, -0.35 * lift / 0.05, 0))
                s.setFoot(side, f)
            }
        }
        k.add(t + 0.12) { s in
            s.hips.y = standHips.y - 0.035; s.lean = 0.12
            for side: Float in [1, -1] {
                var h = hanging(side, hips: s.hips); h.at += V(0.02, 0.06, side * 0.05); s.setHand(side, h)
            }
        }
        for (i, lift) in [Float(0.035), 0.055, 0.035].enumerated() {
            k.add(t + 0.21 + 0.09 * Float(i)) { s in
                s.yaw = y0 - .pi / 2 * Float(i + 1)
                s.hips.y = standHips.y + 0.02 + (i == 1 ? 0.025 : 0)
                s.lean = 0.02
                feet(&s, s.yaw, lift)
                for side: Float in [1, -1] {
                    var h = hanging(side, hips: s.hips); h.at += V(0.0, 0.12, side * 0.1); s.setHand(side, h)
                }
            }
        }
        k.add(t + 0.48) { s in
            s.yaw = y0 - 2 * .pi
            s.hips.y = standHips.y - 0.03; s.lean = 0.12
            feet(&s, s.yaw, 0)
        }
        k.add(t + 0.58) { s in
            s.hips = standHips; s.lean = 0.04
            s.handL = hanging(1); s.handR = hanging(-1)
        }
    }

    /// Picks the scooter up from where it lies on its far side, and turns
    /// to face ahead beside it. It comes up between 0.7 and 1.15 s in.
    static func pickUp(_ k: inout GamstKeys, from t: Float) {
        let face = nearest(.pi / 2, to: k.last.yaw)
        let at = V(0, 0, 0.25)
        k.add(t + 0.14) { s in
            s.at = at
            s.yaw += (face - s.yaw) * 0.5
            s.footL = planted(at, yaw: face, side: 1, spread: 0.1)
        }
        k.add(t + 0.25) { s in
            s.yaw = face
            s.footR = planted(at, yaw: face, side: -1, spread: 0.1)
        }
        // Bent down, both hands on the edge of the deck.
        k.add(t + 0.55) { s in
            s.hips = V(-0.05, 0.27, 0); s.pitch = 0.5; s.lean = 0.55; s.look = V(0, -0.25, 0)
            for (side, x) in [(Float(1), Float(0.09)), (-1, -0.07)] {
                var h = s.hand(side)
                h.hold = 1; h.on = V(x, GamstScooter.deck * GamstScooter.scale, 0.07)
                h.fingers = V(0.5, -0.85, 0); h.back = V(0, 0.4, side); h.pole = V(-0.2, 0.2, side)
                s.setHand(side, h)
                var f = s.foot(side)
                f.pole = ry(face) * V(1, 0.2, side * 0.35)
                s.setFoot(side, f)
            }
        }
        k.add(t + 0.7)
        k.add(t + 1.15) { s in s.hips = V(-0.01, 0.335, 0); s.pitch = 0.12; s.lean = 0.18; s.look = V(0, 0, 0) }
        k.add(t + 1.32) { s in
            s.hips = standHips; s.pitch = 0; s.lean = 0.04
            s.handL = hanging(1); s.handR = hanging(-1)
        }
        let ahead = nearest(0, to: face)
        k.add(t + 1.45) { s in
            s.at = beside
            s.yaw = face + (ahead - face) * 0.5
            s.footL = planted(beside, yaw: ahead, side: 1)
        }
        k.add(t + 1.6) { s in
            s.yaw = ahead
            s.footR = planted(beside, yaw: ahead, side: -1)
        }
    }

    // MARK: Things to do with his hands

    static func onHead(_ side: Float) -> GamstStance.Hand {
        GamstStance.Hand(
            at: V(0, 0.92, side * 0.15), pole: V(0.25, 0.2, side), fingers: V(0.25, 0.15, -side), back: V(0, 1, side * 0.45),
            head: 1)
    }

    static func onLap(_ side: Float, hips: V) -> GamstStance.Hand {
        GamstStance.Hand(
            at: hips + V(0.11, 0.04, side * 0.09), pole: V(-0.3, -0.3, side), fingers: V(1, -0.45, -side * 0.15),
            back: V(0, 1, side * 0.2))
    }

    /// Seated in the chair behind him (GamstWardrobe.seatTop), down on its
    /// cushion and his back against its back (GamstLookTests).
    static var seatHips: V { V(-0.005, GamstWardrobe.seatTop + 0.032, 0) }

    /// Sitting forward in it on the balls of his feet, the heels a little
    /// up (the shoes as bound: ball down, heel 1.1 to 1.5 cm over it); flat,
    /// the ankle 1 cm lower, would tip each thigh down 4 degrees.
    static func seatedFeet(_ s: inout GamstStance) {
        let r = ry(s.yaw)
        for side: Float in [1, -1] {
            s.setFoot(
                side,
                GamstStance.Foot(
                    at: s.at + r * V(0.13, 0.072, side * 0.085), pole: r * V(1, 0.3, side * 0.35),
                    toes: r * simd_normalize(V(1, 0, side * 0.25)), up: V(0, 1, 0)))
        }
    }

    // MARK: The turns

    /// When his recorded lines begin, in seconds of each turn (GamstCues).
    static var shotgunLine: Float { Float(GamstCues.shotgunLine) }
    static let strikes: [Float] = GamstCues.shotgunThumps.map { Float(GamstCues.shotgunLine + $0) }

    static let dismount: GamstScript = {
        var k = GamstKeys(riding)
        k.add(0.25)
        getOff(&k, from: 0.25)  // to 1.35
        // A stretch, arms up and leaning back.
        k.add(1.75) { s in
            s.hips = standHips + V(0, 0.012, 0); s.lean = -0.1; s.look = V(0, 0.32, 0)
            for side: Float in [1, -1] {
                s.setHand(side, GamstStance.Hand(
                    at: V(0.03, 1.1, side * 0.09), pole: V(0, 0, side), fingers: V(0, 1, 0), back: V(0, 0, side)))
            }
        }
        k.add(2.25) { s in s.lean = -0.14 }
        // Hands on the small of his back.
        k.add(2.75) { s in
            s.hips = standHips; s.lean = -0.2; s.look = V(0, 0.22, 0)
            for side: Float in [1, -1] {
                s.setHand(side, GamstStance.Hand(
                    at: V(-0.1, 0.42, side * 0.1), pole: V(-0.6, 0, side), fingers: V(0, -1, side * 0.1),
                    back: V(-1, 0, side * 0.2)))
            }
        }
        // Looking round, and to whoever is watching as he asks the way.
        k.add(3.2) { s in s.lean = -0.05; s.twist = -0.3; s.look = V(-0.75, 0.08, 0) }
        k.add(4.0) { s in s.twist = -0.22; s.look = V(-0.85, 0.04, 0) }
        k.add(4.5) { s in s.twist = 0.28; s.look = V(0.45, 0.02, 0) }
        k.add(4.8) { s in
            s.twist = 0; s.lean = 0.04; s.look = V(0, 0.04, 0)
            s.handL = hanging(1); s.handR = hanging(-1)
        }
        getOn(&k, from: 4.85)
        k.add(k.end + 0.25)
        return k.script
    }()

    /// Off, the scooter let fall, along to the spot, round to the viewer,
    /// and round again in a puff into the other clothes: 2.88 s.
    static func abandon(_ k: inout GamstKeys) {
        k.add(0.25)
        getOff(&k, from: 0.25)  // the scooter falls at 0.95
        walk(&k, to: spot, from: 1.36, step: 0.17)
        turn(&k, to: nearest(toViewer, to: k.last.yaw), from: k.end + 0.02)
        spin(&k, from: k.end + 0.01)
    }

    /// Round again into his own clothes, back to the scooter, up with it
    /// and on.
    static func backOn(_ k: inout GamstKeys, from t: Float) {
        spin(&k, from: t)
        turn(&k, to: nearest(.pi, to: k.last.yaw), from: k.end + 0.02)
        walk(&k, to: beside, from: k.end + 0.02, step: 0.17)
        pickUp(&k, from: k.end + 0.02)
        getOn(&k, from: k.end + 0.02)
        k.add(k.end + 0.3)
    }

    /// When the things of a turn happen, worked out from its keys.
    struct Times {
        var spinIn: Float = 0, spinOut: Float = 0, lift: Float = 0, end: Float = 0
    }

    static let shotgunTimes: Times = makeShotgun().times
    static let shotgun: GamstScript = makeShotgun().script

    private static func makeShotgun() -> (script: GamstScript, times: Times) {
        var k = GamstKeys(riding)
        var times = Times()
        abandon(&k)
        times.spinIn = k.end - 0.58
        // Sat down in the chair that came with the smoke.
        let t = k.end
        k.add(t + 0.18) { s in
            s.hips = V(0.01, 0.31, 0); s.lean = 0.32; s.pitch = 0.08
            for side: Float in [1, -1] { s.setHand(side, onLap(side, hips: s.hips)) }
        }
        k.add(t + 0.36) { s in
            s.hips = seatHips; s.lean = 0.14; s.pitch = -0.06
            seatedFeet(&s)
        }
        // Holding his head through "이게 뭐야".
        let line = shotgunLine
        k.add(line + 0.12) { s in
            s.lean = 0.2; s.look = V(0, -0.12, 0)
            s.handL = onHead(1); s.handR = onHead(-1)
        }
        k.add(strikes[0] - 0.35)
        // The fists (`fist`), sat back against the chair as in the clip;
        // under them his own hands go to his lap, where they are when the
        // fists stop. Then he leans forward, and back, calm.
        k.add(strikes[0] - 0.1) { s in
            s.lean = 0.04; s.pitch = -0.08
            for side: Float in [1, -1] { s.setHand(side, onLap(side, hips: s.hips)) }
        }
        let last = strikes[strikes.count - 1]
        k.add(last)
        k.add(last + 0.3) { s in s.lean = 0.12; s.look = V(0, -0.05, 0) }
        k.add(last + 0.6) { s in s.lean = -0.14; s.pitch = -0.1; s.look = V(0.18, 0.14, 0.1) }
        k.add(last + 1.3)
        // Up out of the chair.
        k.add(last + 1.5) { s in s.hips = V(0.03, 0.3, 0); s.lean = 0.36; s.pitch = 0.1; s.look = V(0, 0, 0) }
        k.add(last + 1.72) { s in
            let at = s.at, yaw = s.yaw
            s = standing(at: at, yaw: yaw)
        }
        times.spinOut = k.end + 0.02
        backOn(&k, from: times.spinOut)
        times.lift = liftTime(k)
        times.end = k.end
        return (k.script, times)
    }

    static let peachTimes: Times = makePeach().times
    static let peach: GamstScript = makePeach().script

    /// The fork's hand in front of his chest, the fork upright.
    static func holdingFork(_ side: Float) -> GamstStance.Hand {
        GamstStance.Hand(
            at: V(0.24, 0.6, side * 0.07), pole: V(-0.2, -0.5, side), fingers: V(0.15, -0.1, -side),
            back: V(1, -0.35, side * 0.15))
    }

    /// The fork held up beside his face, upright: the verdict.
    static func raisedFork(_ side: Float) -> GamstStance.Hand {
        var h = holdingFork(side)
        h.at = V(0.22, 0.72, side * 0.15)
        h.pole = V(-0.3, -0.7, side)
        return h
    }

    /// The other hand under the peach as it goes up to his mouth, where he
    /// holds the can in the clip: in front of his chest, palm up.
    static func underChin(_ side: Float) -> GamstStance.Hand {
        GamstStance.Hand(
            at: V(0.25, 0.64, side * 0.035), pole: V(-0.3, -0.6, side), fingers: V(1, 0.1, -side * 0.45),
            back: V(0, -1, 0))
    }

    /// The middle of his lips on the Barcelona model, from his head's pivot
    /// as he stands still (x ahead, y up): where the peach goes in.
    /// GamstLookTests finds them on the model by their colour.
    static let lips = V(0.1, 0.008, 0)

    /// The bite, as in the clip (ZUYG1KAh6SE, 24:03): the peach comes up and
    /// touches his lips, goes in about half way on the fork, stays there
    /// while he works at it, goes in whole, and the fork comes out empty.
    static let bite: (touch: Float, held: Float, whole: Float, gone: Float) = (5.42, 5.78, 7.0, 7.2)

    /// How far the tips of the fork are behind his lips, in body heights (in
    /// front of them below 0), while the fork is at his mouth: the peach
    /// just touching them, half of it in his mouth, a little in and out as
    /// he works at it, then in whole and out of sight behind his face.
    static func inMouth(_ t: Float) -> Float {
        let touch: Float = -0.03, half: Float = 0, whole: Float = 0.042
        if t < bite.held { return touch + (half - touch) * ease((t - bite.touch) / (bite.held - bite.touch)) }
        let working = window(t, bite.held, bite.whole, soft: 0.2) * 0.004 * sin(2 * .pi * 1.6 * (t - bite.held))
        return half + working + (whole - half) * ease((t - bite.whole) / (bite.gone - bite.whole))
    }

    private static func makePeach() -> (script: GamstScript, times: Times) {
        var k = GamstKeys(riding)
        var times = Times()
        abandon(&k)
        times.spinIn = k.end - 0.58
        // Looking down at the peach on the fork, the other hand cupped
        // under it.
        k.add(k.end + 0.3) { s in
            s.lean = 0.18; s.look = V(0, -0.6, 0)
            s.handL = holdingFork(1)
            s.handR = GamstStance.Hand(
                at: V(0.26, 0.52, -0.04), pole: V(-0.3, -0.6, -1), fingers: V(1, 0, 0.35), back: V(0, -1, 0))
        }
        k.add(5.0)
        // Up to his lips, his head up to meet it and the other hand under
        // it; it touches them (`inMouth`).
        k.add(5.3) { s in
            s.lean = 0.1; s.look = V(0, 0.1, 0)
            s.handL.mouth = 0.8
            s.handL.fingers = V(0.1, -0.2, -1); s.handL.back = V(1, 0.3, 0.2)
            s.handR = underChin(-1)
        }
        k.add(bite.touch) { s in s.lean = 0.12; s.look = V(0, 0.06, 0); s.handL.mouth = 1 }
        // Half of it in, leaning into it; working at it with the fork in,
        // looking at whoever is watching.
        k.add(bite.held) { s in s.lean = 0.17; s.look = V(0, -0.02, 0) }
        k.add(6.4) { s in s.lean = 0.15; s.look = V(0, 0.03, 0) }
        k.add(bite.whole)
        // In whole; the fork out of his mouth, empty, and chewing.
        k.add(bite.gone) { s in s.lean = 0.17; s.look = V(0, -0.03, 0) }
        k.add(7.55) { s in s.handL.mouth = 0.3; s.look = V(0, 0.02, 0) }
        k.add(7.85) { s in
            s.handL = holdingFork(1)
            s.handL.at = V(0.22, 0.5, 0.08)
            s.handR = hanging(-1)
        }
        k.add(8.45)
        // Swallowed; and the verdict, the fork up.
        k.add(8.62) { s in s.look = V(0, -0.14, 0) }
        k.add(8.8) { s in s.look = V(0, 0.08, 0) }
        k.add(9.12) { s in
            s.look = V(0, 0.14, 0); s.lean = 0.0
            s.handL = raisedFork(1)
        }
        k.add(10.15)
        k.add(10.42) { s in s.handL = hanging(1); s.look = V(0, 0.04, 0); s.lean = 0.04 }
        times.spinOut = k.end + 0.03
        backOn(&k, from: times.spinOut)
        times.lift = liftTime(k)
        times.end = k.end
        return (k.script, times)
    }

    static let crashTimes: Times = makeCrash().times
    static let crash: GamstScript = makeCrash().script

    private static func makeCrash() -> (script: GamstScript, times: Times) {
        var k = GamstKeys(riding)
        var times = Times()
        k.add(0.15)
        // The front wheel catches and the scooter pitches over it (`scene`):
        // the seat coming up behind him lifts him up and forward off it,
        // against the bars, his feet still on the foot bar.
        k.add(0.27) { s in s.hips = V(0.02, 0.45, 0); s.pitch = 0.3; s.lean = 0.3 }
        k.add(0.38) { s in s.hips = V(0.12, 0.53, 0.02); s.pitch = 0.6; s.lean = 0.4; s.look = V(0, 0.1, 0) }
        // Over them, his legs trailing up behind clear of the bars, arms
        // out for the ground; drifting a little to this side, so that he
        // comes down beside the scooter as it falls the other way.
        k.add(0.5) { s in
            s.hips = V(0.3, 0.69, 0.05); s.pitch = 1.0; s.lean = 0.3; s.look = V(0, 0.45, 0)
            for side: Float in [1, -1] {
                s.setHand(side, GamstStance.Hand(
                    at: V(0.62, 0.45, 0.05 + side * 0.17), pole: V(0, -1, side * 0.5), fingers: V(1, -0.3, 0), back: V(0, 1, 0)))
                s.setFoot(side, GamstStance.Foot(
                    at: V(0.1, 0.56, 0.05 + side * 0.1), pole: V(0.5, -1, side * 0.2), toes: simd_normalize(V(-0.6, -0.5, 0)),
                    up: simd_normalize(V(0.5, -0.6, 0))))
            }
        }
        k.add(0.62) { s in
            s.hips = V(0.42, 0.53, 0.12); s.pitch = 1.25; s.lean = 0.25; s.look = V(0, 0.55, 0)
            for side: Float in [1, -1] {
                var h = s.hand(side); h.at = V(0.76, 0.22, 0.1 + side * 0.17); s.setHand(side, h)
                var f = s.foot(side); f.at = V(0.2, 0.6, 0.12 + side * 0.08); f.toes = V(-0.7, -0.3, 0); f.up = V(0.3, -0.7, 0)
                s.setFoot(side, f)
            }
        }
        // Down in front of the bars, his legs beside the front wheel.
        k.add(0.7) { s in
            s.hips = V(0.44, 0.36, 0.15); s.pitch = 1.32; s.lean = 0.22; s.look = V(0, 0.58, 0)
            for side: Float in [1, -1] {
                var h = s.hand(side); h.at = V(0.82, 0.12, 0.11 + side * 0.17); s.setHand(side, h)
                var f = s.foot(side); f.at = V(0.3, 0.55, 0.155 + side * 0.065); f.toes = V(-0.6, -0.6, 0); f.up = V(0.6, -0.6, 0)
                s.setFoot(side, f)
            }
        }
        k.add(0.78) { s in
            s.hips = V(0.43, 0.21, 0.15); s.pitch = 1.38; s.lean = 0.2; s.look = V(0, 0.6, 0)
            for side: Float in [1, -1] {
                var h = s.hand(side); h.at = V(0.84, 0.06, 0.12 + side * 0.17); s.setHand(side, h)
                var f = s.foot(side); f.at = V(0.21, 0.27, 0.17 + side * 0.06)
                f.toes = V(-0.5, -0.6, 0); f.up = V(0.6, -0.5, 0); s.setFoot(side, f)
            }
        }
        // Down on his face, a little to this side of where the scooter
        // falls, so that his legs lie clear of it, the shoes on their tops.
        k.add(0.92) { s in
            s.hips = V(0.44, 0.1, 0.15); s.pitch = 1.47; s.lean = 0.08; s.look = V(-0.7, 0.3, 0.2)
            s.handL.at = V(0.85, 0.035, 0.29); s.handR.at = V(0.88, 0.035, -0.03)
            s.footL = lyingFoot(V(0.16, 0, 0.25), side: 1)
            s.footR = lyingFoot(V(0.16, 0, 0.12), side: -1)
        }
        k.add(1.02) { s in s.hips.y = 0.092 }
        k.add(1.15) { s in s.hips.y = 0.1 }
        k.add(1.6) { s in s.look = V(-0.85, 0.35, 0.25) }
        k.add(2.0) { s in s.look = V(-0.6, 0.3, 0.15) }
        // Up onto his hands and knees.
        k.add(2.45) { s in
            s.hips = V(0.42, 0.2, 0.15); s.pitch = 1.0; s.lean = 0.35; s.look = V(-0.3, 0.5, 0)
            s.handL.at = V(0.8, 0.035, 0.27); s.handR.at = V(0.8, 0.035, 0.01)
            s.footL = lyingFoot(V(0.22, 0, 0.24), side: 1, pole: V(0.4, -1, 0.1))
            s.footR = lyingFoot(V(0.22, 0, 0.105), side: -1, pole: V(0.4, -1, 0.1))
        }
        // Kneeling up.
        k.add(2.85) { s in
            s.hips = V(0.44, 0.22, 0.15); s.pitch = 0.25; s.lean = 0.15; s.look = V(-0.2, 0.05, 0)
            s.handL = GamstStance.Hand(
                at: V(0.4, 0.3, 0.27), pole: V(-0.4, -0.3, 1), fingers: V(0, -1, 0.1), back: V(-1, 0, 0.3))
            s.handR = GamstStance.Hand(
                at: V(0.55, 0.26, 0.04), pole: V(-0.3, -0.3, -1), fingers: V(1, -0.5, 0), back: V(0, 1, 0))
        }
        // One foot up, and standing: each foot first up off its top, then
        // round to flat as it comes forward, so that its toes clear the floor.
        k.add(2.93) { s in s.footL.at = V(0.24, lying + 0.095, 0.25) }
        k.add(3.2) { s in
            s.hips = V(0.45, 0.27, 0.15); s.lean = 0.28
            s.footL = planted(V(0.52, 0, 0.15), yaw: 0, side: 1)
        }
        k.add(3.27) { s in s.footR.at = V(0.24, lying + 0.095, 0.105) }
        var up = standing(at: V(0.47, 0, 0.15), yaw: 0)
        up.lean = 0.2
        k.put(3.55, up)
        // Rubbing his back; "아유 씨발" to whoever is watching.
        k.add(3.72) { s in
            s.lean = 0.3; s.look = V(-0.85, 0.06, 0)
            s.handL = GamstStance.Hand(
                at: V(-0.1, 0.4, 0.09), pole: V(-0.6, -0.1, 1), fingers: V(0, -1, 0.2), back: V(-1, 0, 0.3))
            s.handR = GamstStance.Hand(
                at: V(0.1, 0.35, -0.1), pole: V(-0.2, -0.3, -1), fingers: V(0.6, -0.8, 0.1), back: V(0.2, 0.3, -1))
        }
        k.add(4.55) { s in s.look = V(-0.5, 0.04, 0) }
        k.add(4.72) { s in s.lean = 0.04; s.look = V(0, 0.04, 0); s.handL = hanging(1); s.handR = hanging(-1) }
        turn(&k, to: -.pi, from: k.end + 0.02)
        walk(&k, to: beside, from: k.end + 0.02, step: 0.18)
        pickUp(&k, from: k.end + 0.02)
        getOn(&k, from: k.end + 0.02)
        k.add(k.end + 0.3)
        times.lift = liftTime(k)
        times.end = k.end
        return (k.script, times)
    }

    /// When the scooter starts coming up in the last pickUp.
    private static func liftTime(_ k: GamstKeys) -> Float {
        // pickUp, then getOn (1.25 s) and the 0.3 s at the end.
        k.end - 0.3 - 1.25 - 0.02 - 1.6 + 0.7
    }

    // MARK: Moments of the turns

    static func window(_ t: Float, _ a: Float, _ b: Float, soft: Float) -> Float {
        ease((t - a) / soft) * ease((b - t) / soft)
    }

    static func bump(_ t: Float, _ at: Float, _ width: Float) -> Float {
        let u = (t - at) / width
        return exp(-u * u)
    }

    /// How high each fist is through the thumps, from down on the arm of
    /// the chair (0) to the top of its stroke (1), as in the clip
    /// (gamst-shotgun-motion at 30 frames a second). His right fist (`big`)
    /// makes the strokes: down on every thump, a bounce, a wait on the arm,
    /// up beside his head, a moment there and down fast onto the next. His
    /// left pumps only to his chest and back while the right waits, so on
    /// every thump both fists are down. Before the first, both come down
    /// from his head; after the last, they bounce a little and are lifted
    /// off the arms to his lap (`overlay`).
    static func fist(_ t: Float, big: Bool) -> Float {
        func fall(_ v: Float) -> Float { 1 - v * v }
        let first = strikes[0], last = strikes[strikes.count - 1]
        if t <= first {
            let down = strikes[1] - strikes[0]
            let u = (t - (first - down)) / down
            return u <= 0.84 ? 1 : fall((u - 0.84) / 0.16)
        }
        if t >= last {
            let u = (t - last) / 0.35
            return u >= 1 ? 0 : (big ? 0.15 : 0.08) * sin(.pi * u)
        }
        var i = 0
        while i < strikes.count - 2 && strikes[i + 1] <= t { i += 1 }
        let u = (t - strikes[i]) / (strikes[i + 1] - strikes[i])
        if big {
            if u < 0.1 { return 0.08 * sin(.pi * u / 0.1) }
            if u < 0.3 { return 0 }
            if u < 0.72 { return ease((u - 0.3) / 0.42) }
            return u < 0.84 ? 1 : fall((u - 0.84) / 0.16)
        }
        if u < 0.1 { return 0 }
        if u < 0.36 { return ease((u - 0.1) / 0.26) }
        if u < 0.48 { return 1 }
        return u < 0.64 ? fall((u - 0.48) / 0.16) : 0
    }

    /// Which of his hands makes the strokes: his right (+z).
    static func strokes(_ side: Float) -> Bool { side > 0 }

    /// Just after a thump: 1, falling away.
    static func jolt(_ t: Float) -> Float {
        var most: Float = 0
        for s in strikes where t >= s && t - s < 0.3 { most = max(most, exp(-(t - s) / 0.07)) }
        return most
    }

    /// What goes on over the keys: shaking, pounding, chewing, rubbing.
    static func overlay(_ act: Act, _ s: inout GamstStance, _ t: Float) {
        switch act {
        case .shotgun:
            let line = shotgunLine
            let grab = window(t, line + 0.05, strikes[0] - 0.32, soft: 0.15)
            if grab > 0 {
                let u = t - line
                s.look.x += grab * 0.14 * sin(2 * .pi * 2.3 * u)
                s.look.z += grab * 0.07 * sin(2 * .pi * 1.15 * u + 1)
                s.lean += grab * 0.05 * sin(2 * .pi * 1.15 * u)
            }
            // In over 0.1 s before the first thump; out over 0.3 s after the
            // last, the fists lifted off the arms of the chair on their way
            // to his lap (GamstContactTests).
            let last = strikes[strikes.count - 1]
            let pound = ease((t - (strikes[0] - 0.36)) / 0.1) * ease((last + 0.45 - t) / 0.3)
            let fingered = !GamstWardrobe.fingers(.korea).isEmpty
            if pound > 0 {
                for side: Float in [1, -1] {
                    let big = strokes(side)
                    let h = fist(t, big: big)
                    var hand = s.hand(side)
                    // Down at his side onto the arm of the chair, as in the
                    // clip (GamstWardrobe.armLift), where it is seen to land
                    // from the front: a hammer fist on the middle of the pad,
                    // little finger down, the back of the hand out and the
                    // knuckles toward the viewer, the arm all but straight
                    // (his arms are short). The right goes up beside his
                    // head with the elbow out, the left to the front of his
                    // chest, both with their knuckles ahead. The hand has no
                    // fingers close into a real fist (GamstWardrobe.Finger) as it
                    // goes down, its little finger and the heel of the hand
                    // lowest; on a hand without them, end on and squeezed
                    // (`clench`), its fingers turned in toward him.
                    let tune0 = (ProcessInfo.processInfo.environment["GAMST_TUNE"] ?? "").split(separator: ",").compactMap { Float($0) }
                    let dy: Float = tune0.count > 3 ? tune0[3] : 0
                    let down = fingered ? V(0.0, 0.4205 + dy, side * 0.2145) : V(0.0, 0.412, side * 0.223)
                    let top = big ? V(0.05, 0.76, side * 0.19) : V(0.2, 0.47, side * 0.06)
                    hand.at = mix3(hand.at, mix3(down, top, h), pound)
                    if t > last { hand.at.y += 0.05 * sin(.pi * (1 - pound)) }
                    let fingers = big ? V(0.75, 0.65, side * 0.1) : V(1, 0.25, -side * 0.3)
                    let back = big ? V(-0.4, 0, side) : V(0, 0.35, side)
                    let pole = big ? V(0.1, -0.6, side * 0.8) : V(-0.2, -0.8, side * 0.7)
                    let tune = (ProcessInfo.processInfo.environment["GAMST_TUNE"] ?? "").split(separator: ",").compactMap { Float($0) }
                    let fy: Float = tune.count > 1 ? tune[1] : 0, by: Float = tune.count > 0 ? tune[0] : -0.2
                    let fz: Float = tune.count > 2 ? tune[2] : 0.3
                    hand.fingers = mix3(hand.fingers, mix3(V(1, fy, side * fz), fingers, h), pound)
                    hand.back = mix3(hand.back, mix3(V(0, by, side), back, h), pound)
                    hand.pole = mix3(hand.pole, mix3(V(-0.3, -0.4, side), pole, h), pound)
                    hand.head *= 1 - pound
                    hand.clench = pound
                    s.setHand(side, hand)
                }
                let j = jolt(t)
                s.lean += pound * 0.08 * j
                s.look.y -= pound * 0.08 * j
                s.twist += pound * 0.1 * (fist(t, big: true) - 0.5 * fist(t, big: false))
                s.look.x += pound * 0.08 * sin(2 * .pi * 1.7 * (t - strikes[0]))
            }
            let calm = window(t, strikes[strikes.count - 1] + 0.6, strikes[strikes.count - 1] + 1.4, soft: 0.2)
            s.lean += calm * 0.02 * sin(2 * .pi * 0.4 * t)
        case .peach:
            let looking = window(t, 3.2, 5.0, soft: 0.2)
            s.look.y += looking * 0.04 * sin(2 * .pi * 0.9 * (t - 3.2))
            s.look.x += looking * 0.1 * sin(2 * .pi * 0.45 * (t - 3.2))
            s.handL.back += looking * V(0, 0.25 * sin(2 * .pi * 0.7 * (t - 3.2)), 0)
            // His jaw at the peach with the fork in (as `inMouth` works it).
            let work = window(t, bite.held, bite.whole, soft: 0.2)
            s.look.y += work * 0.025 * sin(2 * .pi * 1.6 * (t - bite.held))
            let chew = window(t, bite.gone, 8.45, soft: 0.15)
            let c = sin(2 * .pi * 2.2 * (t - bite.gone))
            s.look.y += chew * 0.05 * c
            s.look.z += chew * 0.035 * sin(2 * .pi * 1.1 * (t - bite.gone))
            s.lean += chew * 0.012 * c
            let line = Float(GamstCues.peachLine)
            s.look.y -= 0.14 * (bump(t, line + 0.6, 0.12) + bump(t, line + 1.25, 0.12))
        case .crash:
            let lying = window(t, 1.1, 2.0, soft: 0.15)
            s.look.x += lying * 0.08 * sin(2 * .pi * 1.3 * (t - 1.1))
            let swear = Float(GamstCues.crashSwear)
            let rub = window(t, 3.72, 4.6, soft: 0.12)
            s.handL.at += rub * V(0, 0.022 * sin(2 * .pi * 2.6 * (t - 3.72)), 0.018 * cos(2 * .pi * 2.6 * (t - 3.72)))
            let shake = window(t, swear, swear + 1.1, soft: 0.12)
            s.look.x += shake * 0.13 * sin(2 * .pi * 2.6 * (t - swear))
        case .dismount:
            break
        }
    }

    /// What is with him besides his body at a moment of a turn.
    struct Scene {
        var outfit = GamstWardrobe.Outfit.riding
        /// The scooter over on its far side, and pitched nose down about
        /// its front tyre, in radians.
        var tip: Float = 0, nose: Float = 0
        /// The chair (0 out of sight, 1 there), its seat turned on it, and
        /// how far it has rolled back from its place behind him.
        var chair: Float = 0, swivel: Float = 0, roll: Float = 0
        /// The fork in his near hand, and the peach on it.
        var fork: Float = 0, peach: Float = 1
        /// Seconds into a cloud of smoke, and where it is.
        var poof: Float?
        var cloud = V.zero
    }

    /// The scooter over on its side: 0.45 s falling, a bounce, then lying
    /// still until it is picked up, 0.45 s coming up.
    static func fallen(_ t: Float, from t0: Float, lift t1: Float) -> Float {
        let fall: Float = 0.45, lie: Float = 1.3
        var a: Float = 0
        if t > t0 { let u = min(1, (t - t0) / fall); a = lie * u * u }
        if t > t0 + fall, t < t0 + fall + 0.2 { a = lie - 0.08 * sin(.pi * (t - t0 - fall) / 0.2) }
        if t > t1 { a = lie * (1 - ease((t - t1) / 0.45)) }
        return a
    }

    /// Up from nothing with a little overshoot, and back to nothing.
    static func pop(_ t: Float, in a: Float, out b: Float) -> Float {
        guard t > a, t < b + 0.12 else { return 0 }
        let up = min(1, (t - a) / 0.12)
        let grow = up < 1 ? sin(up * .pi * 0.62) / sin(.pi * 0.62) : 1
        return grow * (1 - ease((t - b) / 0.12))
    }

    static func scene(_ act: Act, _ t: Float) -> Scene {
        var s = Scene()
        func cloud(_ starts: [Float], at place: V) {
            for start in starts where t >= start && t < start + 0.9 { s.poof = t - start; s.cloud = place }
        }
        switch act {
        case .dismount:
            // On its stand, leaning a little, while he is off it.
            s.tip = 0.07 * ease((t - 1.2) / 0.3) * (1 - ease((t - 4.95) / 0.25))
        case .shotgun:
            let times = shotgunTimes
            let change = times.spinIn + 0.23, back = times.spinOut + 0.23
            s.outfit = t >= change && t < back ? .korea : .riding
            s.tip = fallen(t, from: 0.95, lift: times.lift)
            s.chair = pop(t, in: change, out: back)
            // It comes spinning in the smoke and is still before he has
            // turned round in front of it; it wobbles as he pounds; as he
            // gets up out of it, it rolls back out of his way and spins
            // away in the smoke: never with its arms through him
            // (GamstContactTests).
            let settle = 1.3 * (1 - ease((t - change) / 0.2))
            let wobble = 0.05 * (fist(t, big: true) - 0.5 * fist(t, big: false)) * window(t, strikes[0] - 0.3, strikes[11] + 0.2, soft: 0.1)
            s.roll = 0.15 * ease((t - (times.spinOut - 0.45)) / 0.4)
            let away = 2.6 * ease((t - (times.spinOut + 0.12)) / 0.35)
            s.swivel = settle - wobble + away
            cloud([times.spinIn + 0.03, times.spinOut + 0.03], at: spot)
        case .peach:
            let times = peachTimes
            let change = times.spinIn + 0.23, back = times.spinOut + 0.23
            s.outfit = t >= change && t < back ? .barcelona : .riding
            s.tip = fallen(t, from: 0.95, lift: times.lift)
            s.fork = pop(t, in: change, out: back)
            // In whole and behind his face by then, so it leaves the fork
            // unseen (GamstLookTests).
            s.peach = t < bite.gone ? 1 : 0
            cloud([times.spinIn + 0.03, times.spinOut + 0.03], at: spot)
        case .crash:
            let dip: Float = 0.42
            if t > 0.15 && t < 0.38 { s.nose = dip * ease((t - 0.15) / 0.23) }
            if t >= 0.38 && t < 0.62 { let u = (t - 0.38) / 0.24; s.nose = dip * (1 - u * u) }
            if t >= 0.62 && t < 0.74 { s.nose = -0.035 * sin(.pi * (t - 0.62) / 0.12) }
            s.tip = fallen(t, from: 0.62, lift: crashTimes.lift)
        }
        return s
    }

    // MARK: On the rig

    /// The fork's place in his hand (its grip in his palm, the tines out
    /// past his thumb and a little toward his fingertips), and where the
    /// tips of the tines are from the wrist, for the near hand on `side`.
    static func forkMount(_ side: Float) -> (offset: V, rot: Rotation, tips: V)? {
        guard let fork = GamstWardrobe.fork else { return nil }
        let grip = fork.pivots[0], tips = fork.pivots[1]
        let along = simd_normalize(tips - grip)
        // The flat of the tines, from the file (Scripts/GamstModel/fork3.py).
        var flat = V(-0.454, -0.891, -0.006)
        flat = simd_normalize(flat - simd_dot(flat, along) * along)
        let file = Rotation(columns: (along, flat, simd_cross(along, flat)))
        let a = simd_normalize(V(1, -0.25, 0))
        var n = V(0, 0, side)
        n = simd_normalize(n - simd_dot(n, a) * a)
        let hand = Rotation(columns: (a, n, simd_cross(a, n)))
        let rot = hand * file.transpose
        let offset = V(0.0, -0.045, -side * 0.012)
        return (offset, rot, offset + rot * ((tips - grip) * GamstWardrobe.forkScale))
    }

    static func handFrame(fingers: V, back: V, side: Float) -> Rotation {
        let y = -simd_normalize(fingers)
        var b = back - simd_dot(back, y) * y
        if simd_length_squared(b) < 1e-6 { b = abs(y.y) < 0.9 ? V(0, 1, 0) : V(1, 0, 0); b -= simd_dot(b, y) * y }
        let z = side * simd_normalize(b)
        return Rotation(columns: (simd_cross(y, z), y, z))
    }

    static func footFrame(toes: V, up: V) -> Rotation {
        let x = simd_normalize(toes)
        var y = up - simd_dot(up, x) * x
        if simd_length_squared(y) < 1e-6 { y = V(0, 1, 0) - x * x.y }
        y = simd_normalize(y)
        return Rotation(columns: (x, y, simd_cross(x, y)))
    }

    /// Him in a stance: the body above the legs as he stands still, set
    /// over his hips and bent as the stance says, then each limb reached to
    /// its place.
    static func apply(
        _ s: GamstStance, _ sk: inout Skeleton, scooter: (V) -> V, fork: (side: Float, tips: V, depth: Float)?,
        squeeze: Bool = true
    ) {
        let still = Self.still
        let standing = still.origin(.pelvis)
        let facing = ry(s.yaw)
        let root = s.at + facing * s.hips
        let pelvis = facing * rz(-s.pitch) * rx(s.roll)
        let chest = pelvis * ry(s.twist) * rz(-s.lean) * rx(s.tilt)
        func carry(_ bones: [Bone], _ r: Rotation) {
            for bone in bones {
                let b = still.basis(bone)
                let size = V(simd_length(b.columns.0), simd_length(b.columns.1), simd_length(b.columns.2))
                sk.put(bone, at: root + r * (still.origin(bone) - standing), rot: r * still.turn(bone), scale: size)
            }
        }
        carry([.trunk, .neck, .head, .armL, .armR, .elbowL, .elbowR, .handL, .handR], chest)
        carry([.pelvis, .thighL, .thighR, .calfL, .calfR, .footL, .footR], pelvis)
        let look = ry(s.look.x) * rz(s.look.y) * rx(s.look.z)
        sk.swivel(.head, chest * look * chest.transpose)
        // `limb` swings a limb the shortest way from hanging straight down in
        // the rig's axes; turned round, he takes its front round with him
        // (the fronts of his thighs up as he sits facing the viewer, not
        // their sides).
        func turnedWith(_ bones: [Bone]) {
            for bone in bones {
                let b = sk.basis(bone)
                let size = V(simd_length(b.columns.0), simd_length(b.columns.1), simd_length(b.columns.2))
                sk.put(bone, at: sk.origin(bone), rot: sk.turn(bone) * facing, scale: size)
            }
        }
        for side: Float in [1, -1] {
            let f = s.foot(side)
            let thigh: Bone = side > 0 ? .thighL : .thighR, calf: Bone = side > 0 ? .calfL : .calfR
            var ankle = f.at
            if f.hold > 0.001 { ankle = mix3(ankle, scooter(f.on), min(1, f.hold)) }
            let reach = sk.limb(thigh, calf, from: sk.origin(thigh), to: ankle, pole: f.pole)
            turnedWith([thigh, calf])
            sk.put(side > 0 ? .footL : .footR, at: reach.end, rot: footFrame(toes: f.toes, up: f.up))
        }
        // The head as it is turned now, for a hand on it or the fork at the mouth.
        let head = sk.turn(.head) * still.turn(.head).transpose
        let crown = sk.origin(.head)
        for side: Float in [1, -1] {
            let h = s.hand(side)
            let arm: Bone = side > 0 ? .armL : .armR, fore: Bone = side > 0 ? .elbowL : .elbowR
            let rot = handFrame(fingers: facing * h.fingers, back: facing * h.back, side: side)
            var wrist = s.at + facing * h.at
            if h.head > 0.001 { wrist = mix3(wrist, crown + head * V(-0.005, 0.135, side * 0.105), min(1, h.head)) }
            if h.mouth > 0.001, let fork, fork.side == side {
                let mouth = crown + head * (lips - V(fork.depth, 0, 0))
                wrist = mix3(wrist, mouth - rot * fork.tips, min(1, h.mouth))
            }
            if h.hold > 0.001 { wrist = mix3(wrist, scooter(h.on), min(1, h.hold)) }
            let reach = sk.limb(arm, fore, from: sk.origin(arm), to: wrist, pole: facing * h.pole)
            turnedWith([arm, fore])
            // A fist: the fingers' own (GamstWardrobe.Finger), or, on a hand
            // without them (`squeeze`), as near as the hand comes, shorter
            // along the fingers (y), narrower across the knuckles (x, which
            // brings the thumb in) and thicker through the palm (z), its
            // axes as `handFrame` gives them.
            let c = squeeze ? h.clench : 0
            sk.put(side > 0 ? .handL : .handR, at: reach.end, rot: rot, scale: V(1 - 0.3 * c, 1 - 0.45 * c, 1 + 0.3 * c))
        }
    }

    /// The scooter as the scene has it: pitched about its front tyre, over
    /// about the line its tyres stand on. Returns where a point of it (as it
    /// stands upright) is now.
    static func placeScooter(
        _ sk: inout Skeleton, tip: Float, nose: Float, toward: Float, wheels: (front: Float, rear: Float)
    ) -> (V) -> V {
        let contact = V(GamstScooter.place(GamstScooter.frontAxle).x, 0, 0)
        let pitch = rz(-nose), roll = rx(-toward * tip)
        let turn = roll * pitch
        func at(_ p: V) -> V { roll * (contact + pitch * (p - contact)) }
        sk.put(GamstCast.Part.frame, at: at(V(GamstScooter.ahead, 0, 0)), rot: turn)
        sk.put(GamstCast.Part.front, at: at(GamstScooter.place(GamstScooter.frontAxle)), rot: turn * rz(wheels.front))
        sk.put(GamstCast.Part.rear, at: at(GamstScooter.place(GamstScooter.rearAxle)), rot: turn * rz(wheels.rear))
        return at
    }

    /// The puffs of the cloud, from its middle on the ground, and their
    /// sizes: mostly on the viewer's side of him, where they hide him.
    static let puffs: [(V, Float)] = [
        (V(0.08, 0.22, 0.16), 1.5), (V(-0.1, 0.45, 0.1), 1.8), (V(0.12, 0.62, 0.12), 1.6), (V(-0.06, 0.18, 0.04), 1.3),
        (V(0.0, 0.86, 0.08), 1.4), (V(0.14, 0.4, 0.02), 1.6), (V(-0.12, 0.68, 0.14), 1.5), (V(0.04, 0.5, 0.2), 1.7),
    ]

    /// Him for a turn of these, if one is on. Returns the outfit he wears
    /// and how far each hand is clenched.
    static func pose(_ sk: inout Skeleton, _ m: LiveMotion) -> GamstWardrobe.Worn {
        guard let take = Take(m), let act = Act(rawValue: take.name), take.w > 0.002 else { return .init() }
        let toward: Float = sk.toViewer.z < 0 ? -1 : 1
        let t = take.t
        var stance = act.script.stance(t)
        overlay(act, &stance, t)
        if toward < 0 { stance = stance.mirrored() }
        let scene = Self.scene(act, t)
        func seen(_ v: V) -> V { V(v.x, v.y, toward * v.z) }
        var acted = sk
        let scooter = placeScooter(
            &acted, tip: scene.tip, nose: scene.nose, toward: toward, wheels: GamstRide.wheelTurns(m))
        // The chair behind where he sits, facing the viewer.
        if scene.chair > 0.001 {
            let yaw = toward * toViewer
            let base = seen(spot) + ry(yaw) * V(-0.04 - scene.roll, 0, 0)
            let size = V(repeating: scene.chair)
            acted.put(GamstWardrobe.Part.base, at: base, rot: ry(yaw), scale: size)
            acted.put(
                GamstWardrobe.Part.seat, at: base + V(0, GamstWardrobe.seatRise * scene.chair, 0),
                rot: ry(yaw + toward * scene.swivel), scale: size)
        }
        let mount = scene.fork > 0.001 || stance.handL.mouth + stance.handR.mouth > 0 ? forkMount(toward) : nil
        let fingered = !GamstWardrobe.fingers(scene.outfit).isEmpty && take.w > 0.5
        apply(stance, &acted, scooter: scooter, fork: mount.map { (toward, $0.tips, act == .peach ? inMouth(t) : 0) },
              squeeze: !fingered)
        if scene.fork > 0.001, let mount, let fork = GamstWardrobe.fork {
            let hand: Bone = toward > 0 ? .handL : .handR
            acted.attach(GamstWardrobe.Part.fork, to: hand, at: mount.offset, rot: mount.rot, scale: V(repeating: scene.fork))
            let tips = (fork.pivots[1] - fork.pivots[0]) * GamstWardrobe.forkScale * scene.fork
            let peach = scene.fork * scene.peach
            if peach > 0.001 {
                acted.attach(GamstWardrobe.Part.peach, to: GamstWardrobe.Part.fork, at: tips, scale: V(repeating: peach))
            }
        }
        if let age = scene.poof {
            for (i, (offset, size)) in puffs.enumerated() where i < GamstWardrobe.Part.puffs.count {
                let delay = 0.02 * Float(i)
                let grow = ease((age - delay) / 0.1), fade = 1 - ease((age - 0.3 - delay * 0.5) / 0.4)
                let drift = ease((age - 0.2) / 0.5)
                let at = seen(scene.cloud + offset * (1 + 0.5 * drift) + V(0, 0.1 * drift, 0))
                let scale = size * grow * fade
                if scale > 0.001 { acted.put(GamstWardrobe.Part.puffs[i], at: at, scale: scale) }
            }
        }
        sk = blend(sk, acted, take.w)
        guard take.w > 0.5 else { return .init() }
        return .init(outfit: scene.outfit, clench: SIMD2(stance.handL.clench, stance.handR.clench))
    }

    /// Between two poses of the same rig: places and sizes in a straight
    /// line, turns the shortest way.
    static func blend(_ a: Skeleton, _ b: Skeleton, _ w: Float) -> Skeleton {
        guard w < 0.999 else { return b }
        var out = b
        for i in out.joints.indices {
            let ja = a.joints[i], jb = b.joints[i]
            func columns(_ j: JointTransform) -> (V, V, V) { (V(j.x.x, j.x.y, j.x.z), V(j.y.x, j.y.y, j.y.z), V(j.z.x, j.z.y, j.z.z)) }
            let ca = columns(ja), cb = columns(jb)
            let sa = V(simd_length(ca.0), simd_length(ca.1), simd_length(ca.2))
            let sb = V(simd_length(cb.0), simd_length(cb.1), simd_length(cb.2))
            func turn(_ c: (V, V, V), _ s: V) -> simd_quatf? {
                guard s.x > 1e-5, s.y > 1e-5, s.z > 1e-5 else { return nil }
                return simd_quatf(Rotation(columns: (c.0 / s.x, c.1 / s.y, c.2 / s.z)))
            }
            let qa = turn(ca, sa), qb = turn(cb, sb)
            let q: simd_quatf
            switch (qa, qb) {
            case let (x?, y?): q = simd_slerp(x, simd_dot(x.vector, y.vector) < 0 ? simd_quatf(vector: -y.vector) : y, w)
            case let (x?, nil): q = x
            case let (nil, y?): q = y
            case (nil, nil): continue
            }
            let r = Rotation(q), s = sa + (sb - sa) * w
            out.joints[i] = JointTransform(
                x: V4(r.columns.0 * s.x, 0), y: V4(r.columns.1 * s.y, 0), z: V4(r.columns.2 * s.z, 0),
                origin: ja.origin + (jb.origin - ja.origin) * w)
        }
        return out
    }
}
