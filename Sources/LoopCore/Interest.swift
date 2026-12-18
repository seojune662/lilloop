import CoreGraphics
import Foundation

/// What a character does with a thing on the screen besides standing on it.
package struct Engagement: Sendable, Equatable {
    package enum Act: String, Sendable {
        /// Stop and stare at it.
        case watch
        /// Reach out and pat it.
        case touch
        /// A cat's quick swats with one front paw.
        case bat
        /// Sit down on it.
        case sit
    }
    package let act: Act
    /// Nil for a plain box or the top of a window.
    package let kind: VisibleObject.Kind?
    /// The thing itself, in screen points.
    package let subject: CGRect
    /// Where the eyes go, and the hand or the paw.
    package let point: CGPoint
    package let face: CGFloat
    package let began: Double
    package let ends: Double
    let rail: Foothold.ID
    let spot: CGPoint
    /// Where the thing stood on was when this began. A window that is
    /// dragged away takes the moment with it.
    let anchor: CGPoint
}

/// How much each kind of character cares about what is on the screen.
/// A baby cannot leave a button alone. A cat stares, swats, and then sits
/// on it. A grown-up takes a seat on the edge, and an athlete would rather
/// go over a line of writing than around it.
struct Temper: Sendable {
    /// Chances, each out of one, taken when there is a moment to spare.
    var watches: CGFloat = 0.3, touches: CGFloat = 0.15, sits: CGFloat = 0.3, hurdles: CGFloat = 0.2
    /// Going out of the way to get on top of a button.
    var mounts: CGFloat = 0.15
    var swats = false
    /// Legs hang over the edge, so there has to be room under the seat.
    var dangles = false
    /// How far ahead a hand or a paw gets, and between which heights, in
    /// body lengths from the soles. A grown body squats for a low thing.
    var near: CGFloat = 0.17, far: CGFloat = 0.36, low: CGFloat = 0.05, high: CGFloat = 1.0
    /// Seconds of ordinary play between one thing and the next.
    var lull = 5.0
    /// Where a hand is held without stretching, and where the eyes are.
    var rest: CGFloat = 0.62, eye: CGFloat = 0.86
    /// Small things are for cats.
    var likesSmall = false

    init(_ actor: DesktopActor, stage: Stage) {
        if actor.isBird {
            (watches, touches, sits, hurdles, mounts, lull) = (0.4, 0.3, 0, 0, 0.2, 5)
            (near, far, low, high, rest, eye) = (0.2, 0.36, 0, 0.5, 0.12, 0.62)
        } else if actor == .original && stage == .baby {
            (watches, touches, sits, hurdles, mounts, lull) = (0.75, 0.7, 0, 0, 0.12, 4.5)
            (near, far, low, high, rest, eye) = (0.3, 0.52, 0, 0.5, 0.2, 0.42)
        } else if actor == .original || actor.wearsGear {
            dangles = true
            switch actor {
            case .football: (watches, touches, sits, hurdles, mounts, lull) = (0.2, 0.06, 0.5, 0.65, 0.2, 6)
            case .ninja: (watches, touches, sits, hurdles, mounts, lull) = (0.2, 0.08, 0.35, 0.7, 0.2, 6)
            case .robot: (watches, touches, sits, hurdles, mounts, lull) = (0.4, 0.4, 0.3, 0.15, 0.15, 5)
            case .astronaut, .knight, .firefighter:
                (watches, touches, sits, hurdles, mounts, lull) = (0.3, 0.2, 0.4, 0.25, 0.15, 5.5)
            default:
                switch stage {
                case .toddler, .child: (watches, touches, sits, hurdles, mounts, lull) = (0.55, 0.5, 0.2, 0.15, 0.2, 5)
                case .senior: (watches, touches, sits, hurdles, mounts, lull) = (0.35, 0.12, 0.6, 0.03, 0.1, 6)
                default: (watches, touches, sits, hurdles, mounts, lull) = (0.3, 0.15, 0.5, 0.35, 0.18, 5.5)
                }
            }
        } else {
            // Four legs.
            likesSmall = actor.isCat
            swats = actor.isCat || actor == .raccoon
            (near, far, low, high, rest, eye) = (0.34, 0.6, 0, 0.52, 0.16, 0.5)
            switch actor {
            case .tabby, .tuxedo, .siamese: (watches, touches, sits, hurdles, mounts, lull) = (0.6, 0.55, 0.5, 0.25, 0.4, 5.5)
            case .rabbit: (watches, touches, sits, hurdles, mounts, lull) = (0.4, 0.12, 0.3, 0.45, 0.15, 5)
            case .panda: (watches, touches, sits, hurdles, mounts, lull) = (0.4, 0.3, 0.6, 0.03, 0.1, 5.5)
            default: (watches, touches, sits, hurdles, mounts, lull) = (0.45, 0.3, 0.35, 0.2, 0.2, 5.5)
            }
        }
    }

    func cares(_ kind: VisibleObject.Kind) -> CGFloat {
        switch kind {
        case .button: 1
        case .icon: likesSmall ? 1.05 : 0.9
        case .slider: likesSmall ? 1 : 0.8
        case .field: 0.6
        case .text: 0.55
        default: 0
        }
    }
}

/// A character's interest in what is around it. It adds nothing to how a
/// body moves: it asks the same simulation to walk a few steps, to stand
/// still for a while, or to take a jump the planner would not have picked,
/// and it tells the motor what the hands, the seat and the eyes are doing
/// meanwhile. One thing leads to the next: a look becomes a pat, and a cat
/// that has swatted at a button sits down on it. All of it is forgotten
/// with the play session.
struct Interest: Sendable {
    enum Wish {
        case stay(Double, face: CGFloat)
        case go(Aim)
    }
    /// Off until the desktop asks for it, so a bare simulation plays as
    /// it always did.
    var enabled = false
    private(set) var current: Engagement?
    /// How many times each thing was done this session.
    private(set) var tally = [Engagement.Act: Int]()
    private(set) var hurdles = 0
    let temper: Temper
    private var state: UInt64
    private var rested = 0.0
    private var sprung = 0.0
    /// Sitting is for now and then. Not again for a good while.
    private var seated = 0.0
    private var pending: (act: Engagement.Act, kind: VisibleObject.Kind, subject: CGRect, spot: CGFloat, rail: Foothold.ID, until: Double)?
    private var seen = [(rect: CGRect, at: Double)]()
    /// What has just been done, for what comes naturally after it.
    private var ended: (what: Engagement, at: Double, whole: Bool)?
    private var place: Foothold.ID?
    /// The button it has set out to get on top of.
    private var bound: Foothold.ID?
    /// The low thing it has stepped back from, to come at it running.
    private var runUp: (rect: CGRect, until: Double, draw: CGFloat)?
    /// The edge it is on its way to, for the low thing that stands on it.
    private var headed: (lane: Foothold.ID, rect: CGRect, until: Double, draw: CGFloat)?
    private var sought = 0.0
    /// The simulation is asked again this often while something goes on,
    /// so that whatever interrupts it is not waited out.
    private static let glance = 1.2

    init(_ actor: DesktopActor, stage: Stage, seed: UInt64) {
        temper = Temper(actor, stage: stage)
        state = seed ^ 0x6c62272e07bb0142
    }

    private mutating func next() -> CGFloat {
        state &+= 0x9e3779b97f4a7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
        z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
        z = z ^ (z >> 31)
        return CGFloat(z >> 11) / 9007199254740992
    }

    private func familiar(_ rect: CGRect, at time: Double) -> CGFloat {
        var most: CGFloat = 0
        for memory in seen where abs(memory.rect.midX - rect.midX) < 6 && abs(memory.rect.maxY - rect.maxY) < 6 {
            most = max(most, CGFloat(max(0, 1 - (time - memory.at) / 28)))
        }
        return most
    }

    private mutating func remember(_ rect: CGRect, at time: Double) {
        seen.removeAll { time - $0.at > 28 || (abs($0.rect.midX - rect.midX) < 6 && abs($0.rect.maxY - rect.maxY) < 6) }
        if seen.count >= 24 { seen.removeFirst() }
        seen.append((rect, time))
    }

    private mutating func finish(_ time: Double, whole: Bool) {
        guard let now = current else { return }
        current = nil
        ended = (now, time, whole)
        rested = max(rested, time + temper.lull * Double(0.6 + 0.9 * next()))
    }

    private mutating func begin(
        _ act: Engagement.Act, kind: VisibleObject.Kind?, subject: CGRect, point: CGPoint, from p: CGPoint,
        on base: Foothold, face: CGFloat, time: Double, seconds: Double
    ) -> Wish {
        current = Engagement(
            act: act, kind: kind, subject: subject, point: point, face: face, began: time, ends: time + seconds,
            rail: base.id, spot: p, anchor: base.perch?.frame.origin ?? .zero)
        tally[act, default: 0] += 1
        ended = nil
        remember(subject, at: time)
        return .stay(min(seconds, Self.glance), face: face)
    }

    /// A reading of the same edge may differ by a point from the last.
    private static func same(_ now: Engagement, _ base: Foothold) -> Bool {
        if base.id == now.rail { return true }
        guard let frame = base.perch?.frame, now.rail != .ground else { return false }
        return base.id.kind == now.rail.kind && frame.origin.distance(to: now.anchor) < 3
    }

    /// Called where the planner would be asked for the next move.
    mutating func decide(
        from p: CGPoint, on base: Foothold, facing: CGFloat, height: CGFloat, energy: CGFloat, in world: Playfield,
        time: Double, body: Ability
    ) -> Wish? {
        guard enabled else { return nil }
        let h = world.scale
        let arrived = place != base.id
        place = base.id
        if let now = current {
            // Asked again in the middle of it. Carry on if the thing is
            // still there.
            if time < now.ends - 0.05, Self.same(now, base), abs(p.x - now.spot.x) < 0.2 * h,
                now.act == .sit || Self.find(now.subject, in: world) != nil
            {
                return .stay(min(now.ends - time, Self.glance), face: now.face)
            }
            finish(time, whole: time >= now.ends - 0.05)
        }
        if let last = ended {
            ended = nil
            if last.whole, time - last.at < 0.9, energy > 0.25,
                let more = follow(last.what, from: p, on: base, facing: facing, height: height, in: world, time: time, body: body)
            {
                return more
            }
        }
        if let want = pending {
            pending = nil
            if want.rail == base.id, abs(p.x - want.spot) < 0.2 * h, time < want.until,
                let (kind, rect) = Self.find(want.subject, in: world),
                let reach = contact(with: rect, on: base, height: height, facing: facing, at: p.x)
            {
                return begin(
                    want.act, kind: kind, subject: rect, point: reach.point, from: p, on: base, face: reach.face,
                    time: time, seconds: seconds(for: want.act))
            }
        }
        guard energy > 0.3 else { return nil }
        if temper.hurdles > 0, time >= sprung {
            // Having backed off for a run-up, it goes; otherwise it is a
            // matter of fancy.
            var lined = runUp.flatMap { time < $0.until ? (rect: $0.rect, draw: $0.draw) : nil }
            runUp = nil
            if let goal = headed, time >= goal.until || base.id == goal.lane {
                // Arrived on the edge it set out for, or it took too long.
                if lined == nil, time < goal.until { lined = (goal.rect, goal.draw) }
                headed = nil
            }
            if lined != nil || next() < temper.hurdles * (0.45 + 0.55 * energy),
                let leap = hurdle(
                    from: p, on: base, facing: facing, energy: energy, in: world, time: time, body: body, only: lined)
            {
                if let later = leap.after {
                    runUp = (later.rect, time + 5, later.draw)
                    sprung = time + 0.3
                } else {
                    hurdles += 1
                    sprung = time + 0.8
                    // One may follow another in the same run. Going
                    // looking for the next can wait.
                    sought = max(sought, time + 12)
                }
                return .go(leap.aim)
            }
        }
        // Having got onto the button it set out for is reason enough,
        // whatever was done a moment ago.
        let invited = arrived && bound == base.id
        if arrived { bound = nil }
        guard time >= rested || invited else { return nil }
        if let seat = sit(at: p, on: base, facing: facing, height: height, energy: energy, in: world, time: time) {
            return seat
        }
        if let wish = attend(from: p, on: base, facing: facing, height: height, in: world, time: time, body: body) {
            return wish
        }
        if temper.mounts > 0, time >= rested, next() < temper.mounts,
            let hop = mount(from: p, on: base, energy: energy, in: world, time: time, body: body)
        {
            return .go(hop)
        }
        if temper.hurdles > 0, energy > 0.45, time >= rested, time >= sought, headed == nil,
            next() < 1.2 * temper.hurdles
        {
            // Looked for, found or not, it is not looked for again at once.
            sought = time + 9 + 9 * Double(next())
            if let way = seek(from: p, on: base, energy: energy, in: world, time: time, body: body) {
                return .go(way)
            }
        }
        return nil
    }

    private mutating func seconds(for act: Engagement.Act) -> Double {
        switch act {
        case .watch: 1.3 + 1.3 * Double(next())
        case .touch: 2.1 + 1.5 * Double(next())
        case .bat: 1.9 + 1.5 * Double(next())
        case .sit: 2.6 + 2.8 * Double(next())
        }
    }

    /// What comes naturally after the thing that has just run its course.
    private mutating func follow(
        _ done: Engagement, from p: CGPoint, on base: Foothold, facing: CGFloat, height: CGFloat, in world: Playfield,
        time: Double, body: Ability
    ) -> Wish? {
        switch done.act {
        case .watch:
            // Having looked at it long enough, a hand goes out.
            guard temper.touches > 0, next() < 0.3 + 0.7 * temper.touches,
                let (kind, rect) = Self.find(done.subject, in: world)
            else { return nil }
            let act: Engagement.Act = temper.swats ? .bat : .touch
            guard let spot = stand(for: rect, from: p, on: base, height: height, facing: facing, scale: world.scale) else {
                return nil
            }
            return approach(act, kind: kind, rect: rect, spot: spot, from: p, on: base, facing: facing, height: height,
                scale: world.scale, time: time, body: body)
        case .touch, .bat:
            // And having had a go at the thing underfoot, it is sat on.
            guard temper.sits > 0, let frame = base.perch?.frame, abs(done.subject.maxY - base.y) < 1.5,
                abs(frame.minX - done.subject.minX) < 4, next() < min(0.6, 0.8 * temper.sits)
            else { return nil }
            return sit(at: p, on: base, facing: facing, height: height, energy: 0, in: world, time: time, sure: true)
        case .sit:
            return nil
        }
    }

    // MARK: Sitting

    private mutating func sit(
        at p: CGPoint, on base: Foothold, facing: CGFloat, height: CGFloat, energy: CGFloat, in world: Playfield,
        time: Double, sure: Bool = false
    ) -> Wish? {
        // A check box is something to stand on for a moment. To sit there
        // would be to sit on the head of a pin.
        guard temper.sits > 0, let frame = base.perch?.frame, frame.width >= 0.2 * height else { return nil }
        if !sure {
            guard time >= seated else { return nil }
            let liking: CGFloat
            switch base.kind {
            case .button: liking = 1
            case .icon: liking = temper.likesSmall ? 1 : 0.7
            case .field, .slider: liking = 0.6
            case .text, .separator: liking = 0.2
            default: liking = 0.25
            }
            let again = familiar(frame, at: time)
            // Tired legs sit sooner.
            guard next() < temper.sits * liking * (1.1 - 0.6 * energy) * (1 - 0.8 * again) else { return nil }
        }
        if temper.dangles {
            // Legs go over the edge. Whatever lies right under the seat
            // would be in the way of them.
            let under = world.impact(
                from: CGPoint(x: p.x, y: base.y - 1), to: CGPoint(x: p.x, y: world.ground.y), passing: base.id)
            guard base.y - (under?.0.y ?? world.ground.y) >= 0.3 * height else { return nil }
        }
        let ahead = CGPoint(x: p.x + facing * 0.6 * height, y: base.y + 0.3 * height)
        let pause = seconds(for: .sit) * Double(1.3 - 0.4 * energy)
        let long = temper.dangles ? max(3.05,pause) : pause
        seated = time + long + 16 + 14 * Double(next())
        return begin(
            .sit, kind: base.kind, subject: frame, point: ahead, from: p, on: base, face: facing, time: time,
            seconds: long)
    }

    // MARK: Looking and touching

    /// Every element that can be seen, whether or not anybody can stand on it.
    private static func things(in world: Playfield) -> [(VisibleObject.Kind, CGRect)] {
        var all = [(VisibleObject.Kind, CGRect)]()
        let screen = world.frame
        for map in world.terrain.maps {
            for element in map.elements where element.usable && screen.contains(element.rect) {
                let r = element.rect.insetBy(dx: -2, dy: -2)
                if map.covers.contains(where: { $0.intersects(r) }) { continue }
                // The word on a button is the button.
                if element.isCaption(in: map) { continue }
                all.append((element.kind, element.rect))
            }
        }
        return all
    }

    private static func find(_ subject: CGRect, in world: Playfield) -> (VisibleObject.Kind, CGRect)? {
        things(in: world).first {
            abs($0.1.minX - subject.minX) < 3 && abs($0.1.maxY - subject.maxY) < 3 && abs($0.1.width - subject.width) < 6
        }
    }

    /// Where a hand or a paw would meet the thing if the body stood at
    /// `x`, and which way the body would face. Nil when it cannot.
    private func contact(
        with rect: CGRect, on base: Foothold, height: CGFloat, facing: CGFloat, at x: CGFloat
    ) -> (point: CGPoint, face: CGFloat)? {
        let low = base.y + temper.low * height, high = base.y + temper.high * height
        // Standing on it: the spot just ahead of the feet.
        if abs(rect.maxY - base.y) < 1.5, x >= rect.minX - 1, x <= rect.maxX + 1 {
            let reach = temper.near + 0.3 * (temper.far - temper.near)
            // Leave room for the paw. When a landing happens right at
            // the corner, the other end of the same item may be closer
            // to a natural reach than the one under the chest.
            let room = facing>0 ? rect.maxX-x : x-rect.minX
            let face = room<0.6*reach*height && rect.width-room>room+0.09*height ? -facing:facing
            let ahead = x + face * reach * height
            // At the very end of it the paw goes to the corner.
            return (CGPoint(x: min(rect.maxX - 1, max(rect.minX + 1, ahead)), y: rect.maxY), face)
        }
        guard rect.maxY > low, rect.minY < high else { return nil }
        let y = min(rect.maxY - 1, max(rect.minY + 1, base.y + temper.rest * height))
        if x < rect.minX - temper.near * height * 0.6 {
            guard rect.minX - x <= temper.far * height else { return nil }
            return (CGPoint(x: rect.minX, y: y), 1)
        }
        if x > rect.maxX + temper.near * height * 0.6 {
            guard x - rect.maxX <= temper.far * height else { return nil }
            return (CGPoint(x: rect.maxX, y: y), -1)
        }
        // It floats in front of the body. Reach to the part of it that
        // lies the way the body faces.
        let ahead = x + facing * temper.near * height
        guard ahead >= rect.minX, ahead <= rect.maxX else { return nil }
        return (CGPoint(x: ahead, y: y), facing)
    }

    /// The nearest place on this edge from which the thing can be reached.
    private func stand(
        for rect: CGRect, from p: CGPoint, on base: Foothold, height: CGFloat, facing: CGFloat, scale h: CGFloat
    ) -> CGFloat? {
        let middle = (temper.near + temper.far) * 0.5 * height
        // Where the body is now, to the left of it, to the right of it.
        var spots = [p.x, rect.minX - middle, rect.maxX + middle]
        if abs(rect.maxY - base.y) < 1.5 { spots.append(min(rect.maxX - 2, max(rect.minX + 2, p.x))) }
        var best: CGFloat?
        for spot in spots where base.contains(spot) && abs(spot - p.x) < 2.8 * h {
            let turned: CGFloat = spot < rect.minX ? 1 : (spot > rect.maxX ? -1 : facing)
            guard contact(with: rect, on: base, height: height, facing: turned, at: spot) != nil else { continue }
            if abs(spot - p.x) < abs((best ?? .infinity) - p.x) { best = spot }
        }
        return best
    }

    /// Does it here, or walks the few steps first.
    private mutating func approach(
        _ act: Engagement.Act, kind: VisibleObject.Kind, rect: CGRect, spot: CGFloat, from p: CGPoint, on base: Foothold,
        facing: CGFloat, height: CGFloat, scale h: CGFloat, time: Double, body: Ability
    ) -> Wish? {
        if abs(spot - p.x) < 0.1 * h {
            let turned: CGFloat = p.x < rect.minX ? 1 : (p.x > rect.maxX ? -1 : facing)
            guard let reach = contact(with: rect, on: base, height: height, facing: turned, at: p.x) else { return nil }
            return begin(
                act, kind: kind, subject: rect, point: reach.point, from: p, on: base, face: reach.face, time: time,
                seconds: seconds(for: act))
        }
        pending = (act, kind, rect, spot, base.id, time + 6)
        remember(rect, at: time)
        // A curious walk, not a sprint.
        return .go(
            Aim(
                edge: base, end: base.point(spot), launchX: spot, side: spot > p.x ? 1 : -1, lift: 0,
                pace: body.run * 0.6, intent: .trot))
    }

    private mutating func attend(
        from p: CGPoint, on base: Foothold, facing: CGFloat, height: CGFloat, in world: Playfield, time: Double,
        body: Ability
    ) -> Wish? {
        let roll = next()
        let hands = roll < temper.touches
        guard hands || roll < temper.touches + temper.watches * (1 - temper.touches) else { return nil }
        let h = world.scale
        var best: (score: CGFloat, kind: VisibleObject.Kind, rect: CGRect, spot: CGFloat?)?
        for (kind, rect) in Self.things(in: world) {
            let liking = temper.cares(kind)
            guard liking > 0, abs(rect.midX - p.x) < 3.4 * h + rect.width / 2, abs(rect.midY - p.y) < 1.6 * h else {
                continue
            }
            let spot = stand(for: rect, from: p, on: base, height: height, facing: facing, scale: h)
            // A hand needs to get there. Eyes do not.
            if hands, spot == nil { continue }
            let walk = spot.map { abs($0 - p.x) / h }
            let away = max(0, abs(rect.midX - p.x) - rect.width / 2) / h
            var score = liking - 0.3 * (walk ?? away) - 1.6 * familiar(rect, at: time) + 0.55 * next()
            if temper.likesSmall, rect.width < 0.5 * h { score += 0.2 }
            if abs(rect.maxY - base.y) < 1.5 { score += 0.1 }
            if score > (best?.score ?? 0.25) { best = (score, kind, rect, spot) }
        }
        guard let best else { return nil }
        if hands, let spot = best.spot {
            return approach(
                temper.swats ? .bat : .touch, kind: best.kind, rect: best.rect, spot: spot, from: p, on: base,
                facing: facing, height: height, scale: h, time: time, body: body)
        }
        // Stops where it is and looks.
        let middle = CGPoint(x: min(best.rect.maxX, max(best.rect.minX, p.x)), y: best.rect.midY)
        let face: CGFloat = abs(best.rect.midX - p.x) < 0.15 * h ? facing : (best.rect.midX > p.x ? 1 : -1)
        return begin(
            .watch, kind: best.kind, subject: best.rect, point: middle, from: p, on: base, face: face, time: time,
            seconds: seconds(for: .watch))
    }

    // MARK: Getting on top

    /// A button or an icon within a jump, to get on top of. The way there
    /// is worked out as the planner would work it out.
    private mutating func mount(
        from p: CGPoint, on base: Foothold, energy: CGFloat, in world: Playfield, time: Double, body: Ability
    ) -> Aim? {
        let h = world.scale
        let guide = Curiosity(body, seed: 1)
        var best: (score: CGFloat, plan: Aim, id: Foothold.ID)?
        for edge in world.rails where edge.id != base.id && !edge.isFloor {
            guard let kind = edge.kind, kind == .button || kind == .icon || kind == .slider, let r = edge.perch?.frame
            else { continue }
            let x = (edge.low + edge.high) / 2
            let away = p.distance(to: edge.point(x)) / h
            guard away < 3.2, familiar(r, at: time) < 0.2 else { continue }
            let draw = next()
            guard let plan = guide.route(to: edge, x: x, from: p, on: base, in: world, energy: energy, draw: draw) else {
                continue
            }
            let score = temper.cares(kind) - 0.25 * away + 0.4 * draw + (temper.likesSmall && r.width < h ? 0.2 : 0)
            if score > (best?.score ?? 0.2) { best = (score, plan, edge.id) }
        }
        bound = best?.id
        return best?.plan
    }

    // MARK: Going over

    /// Whether the side of a box stands between two places on an edge, low
    /// enough to be walked into rather than passed in front of.
    private static func walled(
        from a: CGFloat, to b: CGFloat, on base: Foothold, in world: Playfield, besides skip: Foothold.ID, body: Ability
    ) -> Bool {
        let sign: CGFloat = b > a ? 1 : -1, h = world.scale
        return world.rails.contains { other in
            guard other.id != base.id, other.id != skip, !other.isFloor, other.y > base.y + 0.08 * h,
                other.y - base.y <= (body.jump + body.reach - 0.06) * h, let face = other.side(sign),
                let bottom = sign > 0 ? other.climbLeft : other.climbRight, base.y + 0.64 * h > bottom
            else { return false }
            return (face - a) * sign > -0.3 * h && (b - face) * sign > -0.27 * h
        }
    }

    /// A low thing with no side to grip, standing on the way: a line of
    /// writing, an icon, a small button. The arc is solved the same way the
    /// planner solves a vault, for a landing beyond the far end. Standing
    /// too close to it, the body first backs off for a run-up; the second
    /// value is then the thing it means to come back for.
    private mutating func hurdle(
        from p: CGPoint, on base: Foothold, facing: CGFloat, energy: CGFloat, in world: Playfield, time: Double,
        body: Ability, only: (rect: CGRect, draw: CGFloat)? = nil, dry: Bool = false
    ) -> (aim: Aim, after: (rect: CGRect, draw: CGFloat)?, rect: CGRect, draw: CGFloat)? {
        guard !body.wings else { return nil }
        let h = world.scale
        let clear = min(body.jump * (0.84 + energy * 0.16), (world.top - base.y) / h - 1.058)
        var best: (score: CGFloat, aim: Aim, after: (rect: CGRect, draw: CGFloat)?, rect: CGRect, draw: CGFloat)?
        for edge in world.rails where edge.id != base.id && !edge.isFloor {
            guard let r = edge.perch?.frame, edge.side(1) == nil || edge.side(-1) == nil, r.height >= 6 else { continue }
            if let only, abs(r.minX - only.rect.minX) > 3 || abs(r.maxY - only.rect.maxY) > 3 { continue }
            let rise = (edge.y - base.y) / h
            // It has to stand in the way of the legs, and be low and short
            // enough to go over.
            guard rise > 0.045, rise < min(0.5, clear - 0.129), r.minY < base.y + 0.3 * h, r.minY > base.y - 0.12 * h,
                r.width < 1.7 * h
            else { continue }
            let side: CGFloat = r.midX > p.x ? 1 : -1
            let near = side > 0 ? r.minX : r.maxX, far = side > 0 ? r.maxX : r.minX
            let gap = (near - p.x) * side
            guard gap > 0.05 * h, gap < 4.6 * h else { continue }
            // The same leap that was stepped back for. Failing that, and
            // for anything come across, a harder or an easier one: how
            // high and how far is the body's to choose.
            let first = only?.draw ?? next()
            for draw in [first, (first + 0.37).truncatingRemainder(dividingBy: 1), (first + 0.71).truncatingRemainder(dividingBy: 1)] {
                let pad: CGFloat = body.actor.isCat ? 0.38 : 0.235
                let reach = 0.73 + 0.11 * draw + (body.actor.isCat ? 0.15 : 0)
                let launch = base.nearest(near - side * h * reach), land = base.nearest(far + side * h * reach)
                let span = side * (land - launch) / h
                guard span > 0.8 else { continue }
                // From here, or from a few steps further back.
                let ready = gap > 0.46 * h && (launch - p.x) * side > -0.084 * h
                let back = base.nearest(launch - side * h * (0.7 + 0.5 * draw))
                if !ready {
                    guard (launch - back) * side > 0.45 * h, abs(back - p.x) < 2.6 * h,
                        !Self.walled(from: p.x, to: back, on: base, in: world, besides: edge.id, body: body)
                    else { continue }
                }
                let start = ready ? p.x : back
                let u = ((near - launch) * side / h - pad) / span, v = ((land - far) * side / h - pad) / span
                let ratio = min(4 * u * (1 - u), 4 * v * (1 - v))
                guard ratio > 0.15 else { continue }
                let pace = body.run * (0.94 + 0.06 * energy)
                let needed = body.gravity * span * span / (8 * pace * pace * 1.38)
                let lift = max((rise + (body.actor.isCat ? 0.175 : 0.128)) / ratio, needed)
                // A walk back costs a little breath. Leave room for that.
                guard lift < clear - (ready ? 0 : 0.03) else { continue }
                var power = min(clear, lift + 0.065 + 0.083 * draw) * h
                // How high the soles are at `x` along the way over.
                func arc(_ x: CGFloat) -> CGFloat {
                    let t = (x - launch) * side / (span * h)
                    return 4 * power * t * (1 - t)
                }
                // Nothing may stand in the way: neither the side of a box on
                // the run-up or in the air, nor a top the feet would come down
                // on before the landing. What stays above the soles all the
                // way is passed in front of, like everything else up there.
                guard !Self.walled(from: start, to: launch, on: base, in: world, besides: edge.id, body: body) else { continue }
                func crowded() -> Bool {
                    world.rails.contains { other in
                    guard other.id != edge.id, other.id != base.id, !other.isFloor, other.y > base.y + 0.08 * h else {
                        return false
                    }
                    let above = other.y - base.y
                    if let face = other.side(side), let bottom = side > 0 ? other.climbLeft : other.climbRight,
                        (face - launch) * side > 0, (land - face) * side > 0
                    {
                        // Its side would be met below its top.
                        let y = arc(face - side * 0.27 * h)
                        if y < above - 0.08 * h, base.y + y + 0.64 * h > bottom, above - y <= (body.reach + 0.05) * h {
                            return true
                        }
                    }
                    // As high as the thing or lower makes no difference:
                    // whatever reaches as far as the landing is landed on.
                    let middle = (launch + land) / 2
                    // The part of it that lies under the way down.
                    let from = side > 0 ? max(other.low, middle) : min(other.high, middle)
                    let to = side > 0 ? min(other.high, land) : max(other.low, land)
                    guard (to - from) * side > 0 else { return false }
                    return arc(from) > above && arc(to) <= above
                    }
                }
                if crowded() {
                    // A flatter leap, with less to spare over the thing,
                    // may pass under what the higher one comes down on.
                    power = min(clear, lift + 0.03) * h
                    guard !crowded() else { continue }
                }
                let score =
                    (side == facing ? 0.4 : 0) - 0.14 * abs(near - p.x) / h - 1.2 * familiar(r, at: time) + 0.5 * draw
                    + (edge.kind == .text ? 0.25 : 0) - (ready ? 0 : 0.35)
                guard score > (best?.score ?? -0.4) else { continue }
                if ready {
                    best = (
                        score,
                        Aim(
                            edge: base, end: base.point(land), launchX: launch, side: side, lift: power, pace: pace,
                            intent: .vault, obstacle: edge), nil, r, draw
                    )
                } else {
                    best = (
                        score,
                        Aim(
                            edge: base, end: base.point(back), launchX: back, side: -side, lift: 0, pace: body.run * 0.7,
                            intent: .trot), (r, draw), r, draw
                    )
                }
                break
            }
        }
        guard let best else { return nil }
        if best.after == nil, !dry { remember(best.rect, at: time) }
        return (best.aim, best.after, best.rect, best.draw)
    }

    /// An edge within a move from here with something low standing on it.
    /// The body goes to where the run-up for it would begin; what happens
    /// once it is there is decided there, as for anything else it comes
    /// across. The way is worked out as the planner would work it out.
    private mutating func seek(
        from p: CGPoint, on base: Foothold, energy: CGFloat, in world: Playfield, time: Double, body: Ability
    ) -> Aim? {
        let h = world.scale
        let guide = Curiosity(body, seed: 1)
        // Edges long enough to run along, the nearest first, and not many.
        // The one it stands on is among them: the thing may be behind it,
        // or the run-up may lie on the far side of the thing.
        let lanes = world.rails.filter { lane in
            lane.width >= 1.5 * h && abs(lane.y - p.y) < 2.4 * h && abs(lane.nearest(p.x) - p.x) < 4.2 * h
        }.sorted { abs($0.y - p.y) + abs($0.nearest(p.x) - p.x) < abs($1.y - p.y) + abs($1.nearest(p.x) - p.x) }
        var best: (score: CGFloat, plan: Aim, lane: Foothold.ID, rect: CGRect, draw: CGFloat)?
        for lane in lanes.prefix(8) {
            for part in [0.08, 0.5, 0.92] as [CGFloat] {
                let x = lane.low + lane.width * part
                guard
                    let leap = hurdle(
                        from: lane.point(x), on: lane, facing: part < 0.5 ? 1 : -1, energy: energy, in: world,
                        time: time, body: body, dry: true)
                else { continue }
                // From where it would run, or from where it would first step back to.
                let start = leap.after == nil ? x : leap.aim.end.x
                let draw = next()
                let plan: Aim
                if lane.id == base.id {
                    // A few steps along the same edge. Nearer than that,
                    // it is where it needs to be already.
                    guard abs(start - p.x) > 0.3 * h,
                        !Self.walled(from: p.x, to: start, on: base, in: world, besides: base.id, body: body)
                    else { continue }
                    plan = Aim(
                        edge: base, end: base.point(start), launchX: start, side: start > p.x ? 1 : -1, lift: 0,
                        pace: body.run * 0.7, intent: .trot)
                } else if let way = guide.route(to: lane, x: start, from: p, on: base, in: world, energy: energy, draw: draw) {
                    plan = way
                } else {
                    continue
                }
                let away = p.distance(to: lane.point(start)) / h
                let score = 0.5 * draw - 0.2 * away - 1.2 * familiar(leap.rect, at: time)
                if score > (best?.score ?? -1.2) { best = (score, plan, lane.id, leap.rect, leap.draw) }
            }
        }
        guard let best else { return nil }
        headed = (best.lane, best.rect, time + 9, best.draw)
        return best.plan
    }

    // MARK: When the screen changes

    /// Called when the screen has been read again. False when the thing
    /// that was being looked at or touched is no longer there, so that the
    /// next move is chosen at once instead of patting the air.
    mutating func revalidate(in world: Playfield, at time: Double) -> Bool {
        if let want = pending, Self.find(want.subject, in: world) == nil { pending = nil }
        guard let now = current, now.act != .sit else { return true }
        if Self.find(now.subject, in: world) != nil { return true }
        finish(time, whole: false)
        return false
    }

    // MARK: Every step

    /// Ends what the world has moved away from, and gives the motor the
    /// seat, the hand and the eyes for this step. Returns where to look.
    mutating func drive(
        _ motor: inout MotorControl, foot: CGPoint, height: CGFloat, support: Foothold?, busy: Bool, time: Double
    ) -> CGFloat? {
        motor.seat = 0
        motor.reach = 0
        guard let now = current else { return nil }
        guard time < now.ends else {
            finish(time, whole: true)
            return nil
        }
        guard !busy, let base = support, Self.same(now, base), abs(foot.x - now.spot.x) < 0.22 * height + 4,
            abs(foot.y - now.spot.y) < 3, (base.perch?.frame.origin ?? .zero).distance(to: now.anchor) < 3
        else {
            finish(time, whole: false)
            return nil
        }
        let t = time - now.began, left = now.ends - time
        func ease(_ x: Double) -> CGFloat {
            let u = CGFloat(max(0, min(1, x)))
            return u * u * (3 - 2 * u)
        }
        let dx = (now.point.x - foot.x) / height, dy = (now.point.y - foot.y) / height
        let look = atan2(dy - temper.eye, max(0.2, abs(dx)))
        switch now.act {
        case .sit:
            // Up again a moment before leaving.
            motor.seat = ease(left / 0.35)
            return nil
        case .watch:
            return look
        case .touch:
            // Out, then pat, pat, pat, and back.
            let weight = ease(t / 0.32) * ease(left / 0.3)
            let tempo = 0.59+0.093*sin(now.began*2.33)
            let progress = max(0,t-0.32)/tempo
            let beat = 0.5 - 0.5 * cos(2 * .pi * progress + 0.34*sin(progress*4.81))
            let away = 1 - CGFloat(beat)
            motor.reach = weight
            motor.reachAt = CGPoint(x: dx - now.face * 0.05 * away, y: dy + 0.04 * away)
            return look
        case .bat:
            // Three quick swats, a pause with the paw held back, again.
            let period=0.263+0.037*sin(now.began*2.13)
            let cycle=max(0,t-0.25).truncatingRemainder(dividingBy:period*3+0.47)
            let swatting=t>0.25 && cycle<period*3
            let fraction=min(3,cycle/period)
            let swing=swatting ? 0.5-0.5*cos(2 * .pi * fraction+0.32*sin(fraction * .pi)):0
            let away = 1 - CGFloat(swing)
            motor.reach = ease(t / 0.2) * ease(left / 0.25) * (swatting ? 1 : 0.55)
            motor.reachAt = CGPoint(x: dx - now.face * 0.079 * away, y: dy + 0.158 * away)
            return look
        }
    }
}

package extension PlaySimulation {
    /// Whether the character takes an interest in what it stands among:
    /// staring at buttons and writing, patting or batting them, sitting
    /// down on them, and hurdling low ones.
    var isCurious: Bool {
        get { interest.enabled }
        set { interest.enabled = newValue }
    }
    /// What it is doing with something right now, if anything.
    var engagement: Engagement? { interest.current }
    /// How often it has done each thing since the session began.
    func count(of act: Engagement.Act) -> Int { interest.tally[act] ?? 0 }
    var hurdles: Int { interest.hurdles }
}
