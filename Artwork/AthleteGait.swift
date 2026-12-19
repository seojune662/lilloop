import Foundation
import LoopCore
import simd

/// How the football and soccer players walk, jog and run: measured on
/// people, not drawn.
///
/// Source: the CMU Graphics Lab Motion Capture Database,
/// http://mocap.cs.cmu.edu (free to use, also in products that are sold; not
/// to be resold as data, so only curves fitted to it are kept, in
/// AthleteGaitCaptured.swift). Trials: walking, subject 35 (01–16, 28–30),
/// 16 (15, 16, 31, 32, 47, 58) and 02 (01); brisk walking, 16 (21, 22) and
/// 02 (02); jogging, 35 (17, 18), 16 (35, 36) and 02 (03); running, 35
/// (19–26) and 09 (01–11). Each skeleton was posed from its ASF/AMC files,
/// projected on the plane it travels in, cut at every contact of either
/// foot, scaled by its leg length (hip to ankle) and averaged into one
/// cycle per gait. CMU knees read about 12° more bent than gait-lab norms
/// when walking (a little less when running); the hips were raised to take
/// that out.
///
/// Lengths are leg lengths, angles radians, speeds leg lengths a second
/// unless said otherwise. A foot's phase starts when it meets the ground.
/// The leg curves run over the cycle warped so that stance and swing each
/// take half of it, so that gaits with different duty factors blend contact
/// with contact and toe-off with toe-off.
///
/// What the rig is given: the ankle of each foot and the pitch of its sole,
/// the height of the hips and how far ahead of the body they are, the turn
/// of the pelvis and of the shoulders, the list of the pelvis, the sway of
/// the trunk, and each wrist relative to its shoulder. A planted sole rolls
/// on the measured boot without slipping (`Sole`); in the air the ankle
/// follows the captured path from the boot's last place to its next one.
struct AthleteGait {
    struct Canon {
        /// Mean speed, share of the cycle a foot is down, and where the flat
        /// foot is relative to the steadily moving body at mid-stance.
        let speed, duty, footprint: Float
        /// Height of the ankle above its flat-footed height, and the pitch
        /// of the foot (toe up +), over the warped cycle.
        let ankle, pitch: [Float]
        /// Sine terms of the swing: the share of its way from toe-off to the
        /// next contact the ankle has made, less the plain share of time;
        /// and how far the lowest point of the foot is off the ground.
        let swing, clear: [Float]
        /// Over the cycle: hips above the flat-footed ankle; hips ahead of
        /// the steadily moving body; yaw of the pelvis and of the shoulders
        /// (+ when the near side is ahead); list of the pelvis (+ near hip
        /// up); trunk pitch (+ forward); near upper arm and forearm from
        /// straight down (+ forward); near wrist outward of its shoulder.
        let hip, hipX, pelvisYaw, chestYaw, list, trunk, upper, fore, handZ: [Float]
    }

    /// One foot as the rig places it: the ankle (the foot bone's origin)
    /// from the point on the ground under the moving body, in body heights,
    /// and the pitch of the sole.
    struct Foot {
        var ankle: UV
        var pitch: Float
        /// Placed where the motor kept it, not to be eased toward standing;
        /// and lifted by this much for a step under the body.
        var kept = false
        var rise: Float = 0
        /// A kept boot in the air takes its step at the captured height
        /// however slowly the body goes: none of it at either end of the
        /// swing, all of it in the middle.
        var lifted: Float = 0
    }

    /// Everything the rig takes from the gait at one moment, in body heights
    /// and radians, in its own axes (x ahead, y up, near side +z).
    struct Frame {
        /// Height of the hip joints, and how far they are ahead of the point
        /// under the body.
        var hip, hipX: Float
        var pelvisYaw, chestYaw, list: Float
        /// Forward pitch of the trunk about its mean; the rig's lean comes
        /// from the motor.
        var trunk: Float
        /// Near foot, far foot.
        var feet: [Foot]
        /// Each wrist from its shoulder in the plane of travel, and outward
        /// of it.
        var hands: [UV]
        var handOut: [Float]
    }

    /// Where one foot last went down, as the motor kept it
    /// (AthleteStride.Plant): cycles since, where the flat foot is now
    /// relative to the body, the cycles after going down that it came up
    /// (if it has), and how high a step back under the body lifts it.
    struct Contact {
        var since, place: Float
        var rose: Float?
        var rise: Float
        /// Walking backward, the place kept is the one the swing goes back to.
        var backward = false
        /// How much of the foot is kept there, rather than where the gait
        /// alone puts it (`AthleteStride.Plant.hold`).
        var hold: Float = 1
    }

    let actor: DesktopActor
    /// Thigh and shank, body heights; body heights a cycle; the share of a
    /// cycle each foot is down; the flat foot at mid-stance.
    let leg, cycle, duty, footprint: Float
    private let ankle, pitch, swing, clear, hip, hipX, pelvisYaw, chestYaw, list, trunk, upper, fore, handZ: [Float]

    /// The four captured gaits blended for a speed in body heights a second.
    /// Walking up to about 2.15 leg lengths a second, running from about
    /// 2.65, where people change gait; between them a short blend. The
    /// players run faster than anyone captured here (6 to 7 leg lengths a
    /// second at full speed, the running capture 4): past it, the change
    /// from jogging to running goes on a little further, as it does in
    /// sprinters (the heel comes up higher, the knee and arms drive more).
    init(_ actor: DesktopActor, speed: Float, leg: Float) {
        self.actor = actor
        self.leg = leg
        let v = max(0, speed) / leg
        cycle = Float(AthleteStride.cycle(actor, speed: CGFloat(speed)) ?? CGFloat(leg * (0.86 + 0.52 * v)))
        let running = ease((v - 2.15) / 0.5)
        let brisk = sat((v - Self.walk.speed) / (Self.brisk.speed - Self.walk.speed))
        let fast = min(1.8, max(0, (v - Self.jog.speed) / (Self.run.speed - Self.jog.speed)))
        let canons = [Self.walk, Self.brisk, Self.jog, Self.run]
        let w = [(1 - running) * (1 - brisk), (1 - running) * brisk, running * (1 - fast), running * fast]
        func blend(_ part: (Canon) -> Float) -> Float { zip(canons, w).reduce(0) { $0 + part($1.0) * $1.1 } }
        func blend(_ part: (Canon) -> [Float]) -> [Float] {
            var out = [Float](repeating: 0, count: part(canons[0]).count)
            for (c, k) in zip(canons, w) where k != 0 {
                for (i, x) in part(c).enumerated() { out[i] += x * k }
            }
            return out
        }
        // Past the fastest capture the planted foot still sweeps about one
        // leg length under the body, as it does at every pace, so the stance
        // takes a smaller share of the longer cycle.
        let sweep = Self.run.duty * (0.86 + 0.52 * Self.run.speed)
        var share = blend { $0.duty }
        if v > Self.run.speed { share = mixf(share, sweep / (0.86 + 0.52 * v), running) }
        duty = share
        footprint = blend { $0.footprint }
        ankle = blend { $0.ankle }
        pitch = blend { $0.pitch }
        swing = blend { $0.swing }
        clear = blend { $0.clear }
        // Slower than the slowest capture, the hips, trunk and arms move
        // less about the same means.
        let calm = 0.4 + 0.6 * sat(v / Self.walk.speed)
        func calmed(_ part: (Canon) -> [Float]) -> [Float] {
            let c = blend(part)
            return [c[0]] + c.dropFirst().map { $0 * calm }
        }
        hip = calmed { $0.hip }
        hipX = calmed { $0.hipX }
        pelvisYaw = calmed { $0.pelvisYaw }
        chestYaw = calmed { $0.chestYaw }
        list = calmed { $0.list }
        trunk = calmed { $0.trunk }
        upper = calmed { $0.upper }
        fore = calmed { $0.fore }
        handZ = calmed { $0.handZ }
    }

    /// A Fourier series [mean, cos 1, sin 1, cos 2, …] at `t` periods.
    static func series(_ c: [Float], _ t: Float) -> Float {
        var value = c[0]
        let a = 2 * Float.pi * t
        var h = 1
        while 2 * h < c.count {
            value += c[2 * h - 1] * cos(Float(h) * a) + c[2 * h] * sin(Float(h) * a)
            h += 1
        }
        return value
    }

    /// The pose of the gait `cycles` into it (the near foot met the ground
    /// at every whole number), for a boot with `sole` and arm segments `arm`.
    /// With `contacts` from the motor, each boot stays where it went down
    /// and swings from there to where the gait, `moving` of the way from
    /// `standing` (the rig's standing feet), puts it next.
    /// A kept boot rolls on its sole by the pitch the rig draws it at,
    /// `pitched` of the captured one.
    func frame(
        cycles: Float, sole: Sole, arm: UV, contacts: [Contact?] = [nil, nil], moving: Float = 1,
        standing: [Float] = [0, 0], pitched: Float = 1
    ) -> Frame {
        let near = cycles - floor(cycles)
        let far = near + 0.5 - floor(near + 0.5)
        let ground = sole.lift(0)
        var hands = [UV](), out = [Float]()
        for u in [near, far] {
            let a = Self.series(upper, u), f = Self.series(fore, u)
            hands.append(UV(sin(a), -cos(a)) * arm.x + UV(sin(f), -cos(f)) * arm.y)
            out.append(Self.series(handZ, u) * leg)
        }
        let mean = trunk[0]
        return Frame(
            hip: ground + Self.series(hip, near) * leg, hipX: Self.series(hipX, near) * leg,
            pelvisYaw: Self.series(pelvisYaw, near), chestYaw: Self.series(chestYaw, near),
            list: Self.series(list, near), trunk: Self.series(trunk, near) - mean,
            feet: [
                foot(near, sole: sole, ground: ground, contact: contacts.first ?? nil, moving: moving,
                     standing: standing.first ?? 0, pitched: pitched),
                foot(far, sole: sole, ground: ground, contact: contacts.count > 1 ? contacts[1] : nil, moving: moving,
                     standing: standing.count > 1 ? standing[1] : 0, pitched: pitched),
            ],
            hands: hands, handOut: out)
    }

    /// The warped phase: stance over [0, 1), swing over [1, 2).
    private func warped(_ u: Float) -> Float { u < duty ? u / duty : 1 + (u - duty) / (1 - duty) }

    /// Pitch of a planted sole at warped phase `w`: on the heel as captured
    /// while the toe is up, then whatever pitch lifts the ankle as high as
    /// the captured one as the heel comes up. A boot does not bend at the
    /// ball of the foot, so it pitches less than the captured foot did.
    private func planted(_ w: Float, sole: Sole, ground: Float) -> Float {
        let captured = Self.series(pitch, w / 2)
        if captured > 0 && w < 0.5 { return captured }
        return sole.pitch(lifting: ground + max(0, Self.series(ankle, w / 2)) * leg)
    }

    private func foot(
        _ u: Float, sole: Sole, ground: Float, contact: Contact?, moving: Float, standing: Float, pitched: Float
    ) -> Foot {
        var kept = place(u, sole: sole, ground: ground, contact: contact, moving: moving, standing: standing, pitched: pitched)
        guard let contact, contact.hold < 1 else { return kept }
        // Letting go: from where it is kept to where the rig would put the
        // gait's own foot, eased toward standing as it does.
        let free = place(u, sole: sole, ground: ground, contact: nil, moving: moving, standing: standing, pitched: 1)
        let x = standing + (free.ankle.x - standing) * moving, h = contact.hold
        kept.ankle = UV(x + (kept.ankle.x - x) * h, free.ankle.y + (kept.ankle.y - free.ankle.y) * h)
        kept.pitch = free.pitch + (kept.pitch - free.pitch) * h
        kept.rise *= h
        kept.lifted *= h
        return kept
    }

    private func place(
        _ u: Float, sole: Sole, ground: Float, contact: Contact?, moving: Float, standing: Float, pitched: Float
    ) -> Foot {
        var u = u
        // Where the flat foot is, relative to the body, as the body passes
        // over it at the cycle's length per cycle; or, when the motor kept
        // where it went down, that place, however the body has moved since.
        var print = footprint * leg + cycle * (duty / 2 - u)
        var down = u < duty
        var s = (u - duty) / (1 - duty)
        if let contact {
            u = contact.since
            print = contact.place
            if let rose = contact.rose, u >= rose {
                down = false
                s = min(1, (u - rose) / max(0.0001, 1 - rose))
            } else {
                down = true
            }
        }
        // A kept boot turns about the point of it on the ground as the rig
        // draws it, so that point stays where it is.
        let rolled = contact == nil ? 1 : pitched
        if down {
            let tilt = planted(contact == nil ? warped(u) : min(0.9999, u / duty), sole: sole, ground: ground)
            return Foot(
                ankle: UV(print + sole.roll(tilt * rolled), sole.lift(tilt)), pitch: tilt, kept: contact != nil,
                rise: contact?.rise ?? 0)
        }
        let w = 1 + s
        // In the air: from where the boot left the ground to where it will
        // meet it next, a cycle further on, along the captured path.
        let off = planted(1 - 0.0001, sole: sole, ground: ground)
        let on = planted(0, sole: sole, ground: ground)
        let from = UV(footprint * leg - cycle * duty / 2 + sole.roll(off), sole.lift(off))
        let to = UV(footprint * leg + cycle * duty / 2 + sole.roll(on), sole.lift(on))
        var share = s
        for (k, b) in swing.enumerated() { share += b * sin(Float(k + 1) * .pi * s) }
        // The place it left, gone back with the ground under the body, and
        // the place it will land, still ahead by what is left of the cycle;
        // the less the body is walking, the nearer its standing place.
        var left = from.x - cycle * (u - duty)
        var land = to.x + cycle * (1 - u)
        if let contact {
            if contact.backward {
                left = standing + (left - standing) * moving
                land = print + sole.roll(on * rolled)
            } else {
                left = print + sole.roll(off * rolled)
                land = standing + (land - standing) * moving
            }
        }
        let x = left + (land - left) * share
        // Height as captured, its two ends matched to the rolled boot.
        let captured = ground + Self.series(ankle, w / 2) * leg
        let start = ground + Self.series(ankle, 0.5) * leg, end = ground + Self.series(ankle, 1) * leg
        var y = captured + (from.y - start) * (1 - s) + (to.y - end) * s
        // The pitch as captured, its two ends matched to the boot's.
        var tilt = Self.series(pitch, w / 2)
        tilt += (off - Self.series(pitch, 0.5)) * (1 - ease(s / 0.35))
        tilt += (on - Self.series(pitch, 1)) * ease((s - 0.65) / 0.35)
        // A boot reaches further below the ankle than a foot, whose toes
        // bend: it clears the ground by as much as the person's foot did,
        // pointing its toe down no further than that allows, and lifted
        // where even that would not do. Just off the toe it is lifted
        // rather than turned, so that the toe does not scrape forward.
        var gap: Float = 0
        for (k, b) in clear.enumerated() { gap += b * sin(Float(k + 1) * .pi * s) }
        gap = max(0, gap) * leg
        if tilt < 0 { tilt = max(tilt, mixf(tilt, sole.pitch(lifting: y - gap), ease(s / 0.3))) }
        y = max(y, sole.lift(tilt) + gap)
        return Foot(ankle: UV(x, y), pitch: tilt, kept: contact != nil, lifted: contact == nil ? 0 : sin(.pi * s))
    }
}

/// The underside of a boot as the rig measured it: the lower convex hull of
/// its sole in the ankle's plane, heel to toe, the ankle at the origin. It
/// rolls on the ground without slipping: from the heel at contact, flat,
/// then up onto the toe, the point touching the ground never slides.
struct Sole {
    private let points: [UV]
    private let arcs: [Float]
    private let flat: Int
    /// The pitch that lifts the ankle highest, straight above the toe.
    private let top: Float

    init(_ hull: [UV]) {
        // A boot nobody measured: the cleat's own heel and toe.
        let p = hull.count >= 2 ? hull : [UV(-0.037, -0.055), UV(0.112, -0.055)]
        points = p
        var a = [Float](repeating: 0, count: p.count)
        for i in 1..<p.count { a[i] = a[i - 1] + simd_length(p[i] - p[i - 1]) }
        arcs = a
        flat = p.indices.max { -p[$0].y < -p[$1].y || (-p[$0].y == -p[$1].y && $0 > $1) } ?? 0
        func height(_ pitch: Float) -> Float {
            let down = UV(-sin(pitch), -cos(pitch))
            return p.reduce(-Float.infinity) { max($0, simd_dot(down, $1)) }
        }
        var best: Float = 0
        for i in 0...150 where height(-Float(i) * 0.01) > height(best) { best = -Float(i) * 0.01 }
        top = best
    }

    /// The point of the sole on the ground at `pitch` (toe up +).
    private func contact(_ pitch: Float) -> Int {
        let down = UV(-sin(pitch), -cos(pitch))
        var best = 0
        var most = -Float.infinity
        for (i, p) in points.enumerated() {
            let d = simd_dot(down, p)
            if d > most + 1e-7 || (abs(d - most) <= 1e-7 && (pitch < 0) == (i > best)) { most = d; best = i }
        }
        return best
    }

    /// Height of the ankle with the sole on the ground at `pitch`.
    func lift(_ pitch: Float) -> Float {
        let down = UV(-sin(pitch), -cos(pitch))
        return points.reduce(-Float.infinity) { max($0, simd_dot(down, $1)) }
    }

    /// How far ahead of its flat-footed place the ankle is with the sole
    /// rolled to `pitch` without slipping.
    func roll(_ pitch: Float) -> Float {
        let j = contact(pitch)
        let p = points[j]
        return arcs[j] - arcs[flat] - (p.x * cos(pitch) - p.y * sin(pitch)) + points[flat].x
    }

    /// The pitch, onto the toes (≤ 0), that lifts the ankle to `height`,
    /// or as high as it goes with the toe still down.
    func pitch(lifting height: Float) -> Float {
        guard height > lift(0) + 1e-6 else { return 0 }
        var low = top, high: Float = 0
        if lift(low) <= height { return low }
        for _ in 0..<22 {
            let mid = (low + high) / 2
            if lift(mid) > height { low = mid } else { high = mid }
        }
        return (low + high) / 2
    }
}
