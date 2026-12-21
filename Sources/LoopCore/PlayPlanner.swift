import Foundation
import CoreGraphics

/// Dynamic capacities in body lengths. Traits change which routes are
/// feasible, as well as which ones are rewarding to explore.
struct Ability: Sendable {
    let actor: DesktopActor
    let run, jump, reach, climb, stride: CGFloat
    let wings: Bool
    /// On a scooter: no hands free to grip, so no climbing and no vaults.
    let wheels: Bool
    let gravity: CGFloat = 13.4
    init(_ actor: DesktopActor, stage: Stage) {
        self.actor = actor
        wings = [.mallard, .puffin, .parrot, .owl, .jet].contains(actor)
        wheels = actor.onWheels
        let values: (CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)
        switch actor {
        case .tabby, .tuxedo, .siamese: values = (2.76, 1.85, 0.86, 1.47, 0.86)
        case .corgi, .fox, .raccoon: values = (2.54, 1.24, 0.74, 1.19, 1.13)
        case .rabbit: values = (2.26, 1.66, 0.72, 1.22, 0.94)
        case .panda: values = (1.48, 0.76, 0.87, 0.82, 0.79)
        case .football: values = (2.83, 1.19, 0.95, 1.04, 1.17)
        case .soccer: values = (3.09, 1.31, 0.93, 1.09, 1.21)
        case .silk: values = (2.69, 1.69, 1.01, 1.73, 1.14)
        case .jet: values = (2.53, 1.34, 0.92, 1.21, 1.04)
        case .ninja: values = (2.95, 1.62, 1.02, 1.55, 1.15)
        case .astronaut: values = (1.68, 1.2, 0.89, 0.94, 0.87)
        case .robot, .knight, .firefighter: values = (1.84, 1.0, 0.9, 0.97, 0.91)
        case .original where stage == .baby: values = (1.22, 0.76, 0.71, 0.83, 0.76)
        case .original where stage == .senior || stage == .toddler: values = (1.52, 0.82, 0.86, 0.92, 0.84)
        case .original: values = (2.18, 1.16, 0.96, 1.11, 1.02)
        case .penguin, .chick: values = (1.54, 0.93, 0.65, 0.88, 0.55)
        // A small electric scooter: a steady roll and a little hop, no reach.
        case .gamst: values = (2.2, 0.42, 0, 0, 1.02)
        default: values = (2.91, 1.23, 0.82, 1.73, 0.63)
        }
        (run, jump, reach, climb, stride) = values
    }
}

package enum PlayIntent: String, Sendable {
    case consider, trot, jump, vault, climb, fly, recover, descend, balance, investigate
}

/// An intention is an edge and a possible take-off point. There is no
/// timeline, duration, animation clip, or precomputed series of positions.
struct Aim: Sendable {
    var edge: Foothold?
    var end: CGPoint
    var launchX: CGFloat
    var lip: CGFloat?
    var side: CGFloat
    var lift: CGFloat
    var pace: CGFloat
    var intent: PlayIntent
    var obstacle: Foothold? = nil
    var runningJump: Bool { intent == .jump || intent == .vault }
    var inOpenAir: Bool { edge == nil && intent == .fly }
    var climbing: Bool { lip != nil }
    var grips: Bool { intent == .climb }
    func catchX(_ h: CGFloat) -> CGFloat { (lip ?? end.x) - side * 0.27 * h }
}

struct Curiosity: Sendable {
    struct Memory: Sendable {
        var key: Foothold.ID?
        var place: CGPoint
        var at: Double
        var failed: Bool
    }
    let ability: Ability
    private(set) var visits: [Memory] = []
    private var discoveries = [Foothold.ID: Double]()
    private var focus: (id: Foothold.ID, point: CGPoint, until: Double)?
    private var excursion: (rail: Foothold, x: CGFloat, until: Double)?
    private var contacts: [(CGPoint, Double)] = []
    private var circuit: (a: CGPoint, b: CGPoint, at: Double)?
    private var state: UInt64
    init(_ ability: Ability, seed: UInt64) { self.ability = ability; state = seed }
    mutating func next() -> CGFloat {
        state &+= 0x9e3779b97f4a7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
        z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
        z = z ^ (z >> 31)
        return CGFloat(z >> 11) / 9007199254740992
    }
    mutating func remember(_ place: CGPoint, on edge: Foothold?, time: Double, failed: Bool = false) {
        if failed { excursion = nil }
        visits.removeAll { time - $0.at > 52 }
        if visits.count >= 42 { visits.removeFirst() }
        visits.append(Memory(key: edge?.id, place: place, at: time, failed: failed))
    }
    /// Two jumps may keep going to the same spots even if there are long
    /// walks in between. Learn those contacts separately from exploration.
    mutating func landed(at p: CGPoint, on edge: Foothold, time: Double, scale h: CGFloat) {
        remember(p, on: edge, time: time)
        if contacts.count == 3 {
            let last = contacts[2].0
            if time - contacts[0].1 < 22 && p.distance(to: contacts[1].0) < 0.46 * h
                && last.distance(to: contacts[0].0) < 0.46 * h
            {
                circuit = (last, p, time)
                excursion = nil
            }
            contacts.removeFirst()
        }
        contacts.append((p, time))
    }
    private func repeated(_ p: CGPoint, scale h: CGFloat, time: Double) -> CGFloat {
        guard let c = circuit, time - c.at < 10 else { return 0 }
        let d = min(c.a.distance(to: p), c.b.distance(to: p)) / h
        return 9 * min(1, max(0, (0.84 - d) * 2.55)) * (1 - (time - c.at) / 10)
    }
    /// New edges attract the eyes first. A recently moved, reachable object
    /// tends to win the next comparison. Tiny detector jitter is ignored.
    mutating func notice(
        _ world: Playfield, after old: Playfield, from p: CGPoint,
        standingOn current: Foothold?, at time: Double
    ) -> CGPoint? {
        var known = [Foothold.ID: CGPoint]()
        for edge in old.rails where !edge.isFloor {
            known[edge.id] = edge.perch?.frame.origin
        }
        discoveries = discoveries.filter { time - $0.value < 4 }
        var best: (score: CGFloat, id: Foothold.ID, point: CGPoint)?
        var survives = false
        for edge in world.rails where !edge.isFloor {
            guard let seat = edge.perch else { continue }
            if focus?.id == edge.id { survives = true }
            let change = known[edge.id].map { seat.frame.origin.distance(to: $0) / world.scale }
            let fresh = change == nil
            if fresh && discoveries.count < 300 { discoveries[edge.id] = time }
            let movement = change ?? 1
            guard movement > 0.046, edge.id != current?.id else { continue }
            let point = edge.point(p.x)
            let distance = point.distance(to: p) / world.scale
            guard distance < 7 else { continue }
            let relevance: CGFloat = (fresh ? 1.5 : 1.07) + min(0.81, movement * 1.3) - distance * 0.253
            if relevance > (best?.score ?? 0) { best = (relevance, edge.id, point) }
        }
        if !survives { focus = nil }
        guard let best else { return nil }
        focus = (best.id, best.point, time + 3.35)
        return best.point
    }

    private func familiarity(_ edge: Foothold?, at p: CGPoint, time: Double, scale: CGFloat) -> CGFloat {
        var cost: CGFloat = 0
        for v in visits {
            let age = time - v.at
            guard age < 52 else { continue }
            let same = v.key == edge?.id && edge?.isFloor == false
            let near = max(0, 1 - v.place.distance(to: p) / (scale * 1.65))
            guard same || near > 0 else { continue }
            if v.failed {
                cost += (same ? 6.2 : 2.9 * near) * max(0, 1 - age / 11)
            } else {
                cost += ((same ? 2.72 : 0) + 1.86 * near) * (1 - age / 52) / (1 + 0.24 * age)
            }
        }
        return cost + repeated(p, scale: scale, time: time)
    }

    /// Estimate actual launch velocity and range, not just euclidean
    /// proximity. The solver can still miss or find a different contact.
    func route(
        to edge: Foothold, x: CGFloat, from origin: CGPoint, on start: Foothold,
        in world: Playfield, energy: CGFloat, draw: CGFloat
    ) -> Aim? {
        let h = world.scale, end = edge.point(x)
        let dir: CGFloat = end.x >= origin.x ? 1 : -1
        let rise = (end.y - origin.y) / h
        let dx = abs(end.x - origin.x) / h
        let ceiling = (world.top - origin.y) / h - max(0.56, min(0.99, edge.headroom / h - 0.04))
        let run = ability.run * (0.89 + 0.11 * energy)
        // No headroom still allows a step off the lip under gravity.
        let jump = max(0, min(ability.jump * (0.84 + energy * 0.16), ceiling))
        let launch = start.nearest(end.x - dir * h * min(dx, 0.89 + draw * 0.75))
        var result = Aim(
            edge: edge, end: end, launchX: launch, side: dir, lift: 0, pace: run * (0.69 + draw * 0.31), intent: .trot)
        if start == edge {
            guard dx > 0.64 else { return nil }
            result.launchX = end.x
            if dx > 1.06, draw > 0.62, jump > 0.24 {
                result.intent = .jump; result.launchX = launch
                result.lift = h * min(jump, 0.47 + 0.48 * draw)
            } else {
                // A few steps are walked. Only a longer stretch is worth
                // breaking into a run for.
                let u = min(1, max(0, (dx - 1.4) / 3.2))
                result.pace = run * (0.4 + (0.29 + 0.31 * draw) * u * u * (3 - 2 * u))
            }
            return result
        }
        let nearest = start.nearest(end.x)
        let minGap = abs(end.x - nearest) / h
        let flightRange =
            (sqrt(max(0, 2 * jump / ability.gravity))
                + sqrt(max(0, 2 * (jump - rise) / ability.gravity))) * run * 1.18
        if ability.wings && (rise > jump - 0.26 || minGap > flightRange * 0.84 || draw > 0.53) {
            result.intent = .fly;
            result.launchX = start.nearest(origin.x + dir * min(h * 0.52, abs(end.x - origin.x) * 0.25))
            return result
        }
        let face = edge.side(dir)
        let gapToFace = ((face ?? origin.x) - origin.x) * dir / h
        // 사용자 결정(2026-12-18): 벽을 타지 않는다. Only a lip within a jump
        // and an arm's length is gripped and pulled up onto. A taller side
        // is not scaled: the way up is another foothold, or there is none.
        let canGrab =
            !ability.wings && !ability.wheels && rise > 0.56 && face != nil && gapToFace > 0.21 && rise < jump + ability.reach - 0.04
            && gapToFace - abs(start.nearest(face ?? origin.x) - origin.x) / h < max(0.54, run * 0.51)
        if canGrab, let face, rise >= jump - 0.18 || (draw < 0.43 && rise > 0.86) {
            result.lip = face
            result.end.x = edge.nearest(face + dir * 0.34 * h)
            result.launchX = start.nearest(face - dir * h * min(gapToFace, 0.87 + 0.41 * draw))
            result.lift = max(0.04, min(jump, max(0.31, rise - 0.64))) * h
            result.intent = .climb
            return result
        }
        guard jump >= rise + 0.012 || rise < 0, minGap < flightRange + 0.05 else { return nil }
        if rise < -0.14, jump < 0.12 || draw < 0.39 {
            result.intent = .descend
            result.launchX = start.nearest(end.x - dir * h * min(0.26, dx))
        } else {
            result.intent = .jump
            let chosen = max(0.16, rise + 0.15 + draw * 0.31, min(0.81, dx * 0.38))
            result.lift = h * max(0, min(jump, chosen))
        }
        let up = result.lift / h
        let t = sqrt(2 * up / ability.gravity) + sqrt(max(0, 2 * (up - rise) / ability.gravity))
        if minGap > t * run * 1.24 {
            result.intent = .jump; result.lift = h * max(0, jump)
        }
        let span = max(
            0.1,
            (sqrt(2 * result.lift / h / ability.gravity) + sqrt(max(0, 2 * (result.lift / h - rise) / ability.gravity)))
                * run * 1.03)
        if abs(result.launchX - end.x) > span * h { result.launchX = start.nearest(end.x - dir * span * h) }
        return result
    }

    /// For a low, exposed object, solve for a landing *beyond* its far
    /// edge. Constrain the quadratic at both corners, including the reach
    /// of the feet, and reject the arc if it would exceed available power.
    private func vault(
        _ edge: Foothold, from p: CGPoint, on base: Foothold, in world: Playfield,
        energy: CGFloat, draw: CGFloat
    ) -> Aim? {
        guard edge.id != base.id, let r = edge.perch?.frame, !ability.wings, !ability.wheels else { return nil }
        let h = world.scale
        let side: CGFloat = r.midX > p.x ? 1 : -1
        let near = side > 0 ? r.minX : r.maxX
        let far = side > 0 ? r.maxX : r.minX
        let rise = (edge.y - base.y) / h
        let clear = min(ability.jump * (0.84 + energy * 0.16), (world.top - base.y) / h - 1.058)
        guard rise > 0.12, rise < clear - 0.129, r.minY < base.y + 0.53 * h,
            (near - p.x) * side > 0.46 * h, (near - p.x) * side < 4.95 * h,
            edge.side(side) != nil, edge.side(-side) != nil
        else { return nil }
        let pad: CGFloat = ability.actor.isCat ? 0.38 : 0.235
        let reach = 0.73 + 0.11 * draw + (ability.actor.isCat ? 0.15 : 0)
        let launch = base.nearest(near - side * h * reach)
        let land = base.nearest(far + side * h * reach)
        let span = side * (land - launch) / h
        guard span > 0.8, (launch - p.x) * side > -0.084 * h else { return nil }
        let u = ((near - launch) * side / h - pad) / span
        let v = ((land - far) * side / h - pad) / span
        let ratio = min(4 * u * (1 - u), 4 * v * (1 - v))
        guard ratio > 0.15 else { return nil }
        let pace = ability.run * (0.94 + 0.06 * energy)
        let power = ability.gravity * span * span / (8 * pace * pace * 1.38)
        let extra = ability.actor.isCat ? 0.175 : 0.128
        let lift = max((rise + extra) / ratio, power)
        guard lift < clear else { return nil }
        return Aim(
            edge: base, end: base.point(land), launchX: launch, side: side,
            lift: min(clear, lift + 0.065 + 0.083 * draw) * h, pace: pace, intent: .vault, obstacle: edge)
    }

    /// Rarely a set of perfectly good local steps keeps leading back to
    /// the same two places. Pick a fresh destination beyond the loop and
    /// work towards it across multiple landings. The plan is disposable:
    /// a discovery, a moved goal or a failed step reopens the decision.
    private mutating func explore(
        from p: CGPoint, on base: Foothold, in world: Playfield,
        energy: CGFloat, time: Double, around lure: CGPoint?
    ) -> Aim? {
        let h = world.scale
        if focus != nil { excursion = nil; return nil }
        if let goal = excursion {
            guard time < goal.until, let (edge, x) = world.match(goal.rail, x: goal.x),
                p.distance(to: edge.point(x)) > h * 0.41,
                let step = pursue(edge.point(x), from: p, on: base, energy: energy, in: world, time: time)
            else { excursion = nil; return nil }
            return step
        }
        let recent = visits.suffix(10).filter { !$0.failed && $0.key != nil && time - $0.at < 18 }
        guard recent.count >= 4 else { return nil }
        let past = recent.dropLast(2)
        guard
            circuit.map({ time - $0.at < 1.5 }) == true
                || recent.suffix(2).allSatisfy({ here in
                    past.contains { $0.place.distance(to: here.place) < 0.43 * h }
                })
        else { return nil }
        var selected: (edge: Foothold, x: CGFloat, score: CGFloat)?
        for edge in world.rails {
            let samples = min(7, 1 + Int(edge.width / (1.9 * h)))
            for i in 0..<samples {
                let x = edge.low + (CGFloat(i) + 0.17 + 0.66 * next()) * edge.width / CGFloat(samples)
                let spot = edge.point(x), distance = p.distance(to: spot) / h
                guard distance > 0.97 else { continue }
                let space = recent.suffix(5).map { $0.place.distance(to: spot) / h }.min() ?? 0
                guard space > 0.68 else { continue }
                let detour = lure.map { max(0, spot.distance(to: $0) / h - 2.15) } ?? 0
                let cost = familiarity(edge, at: spot, time: time, scale: h)
                let score = min(3, space) + next() - 0.103 * distance - cost - 1.51 * detour
                if score > (selected?.score ?? -.infinity) { selected = (edge, x, score) }
            }
        }
        guard let dest = selected else { return nil }
        if let direct = route(to: dest.edge, x: dest.x, from: p, on: base, in: world, energy: energy, draw: next()),
            repeated(direct.end, scale: h, time: time) < 1
        {
            return direct
        }
        let goal = dest.edge.point(dest.x)
        guard let step = pursue(goal, from: p, on: base, energy: energy, in: world, time: time),
            repeated(step.end, scale: h, time: time) < 1,
            recent.suffix(4).allSatisfy({ $0.place.distance(to: step.end) > 0.38 * h })
        else { return nil }
        excursion = (dest.edge, dest.x, time + min(7, 2.2 + p.distance(to: goal) / (h * ability.run)))
        return step
    }

    /// Receding horizon. Evaluate promising first moves against what the
    /// companion could do *after* the landing. Commit only to the first move.
    mutating func choose(
        from p: CGPoint, on base: Foothold, facing: CGFloat, energy: CGFloat,
        in world: Playfield, time: Double, around lure: CGPoint? = nil
    ) -> Aim? {
        let h = world.scale
        if let f = focus, time > f.until || f.id == base.id { focus = nil }
        if let step = explore(from: p, on: base, in: world, energy: energy, time: time, around: lure) { return step }
        var plans = [(CGFloat, Aim)]()
        var opportunities = [(Foothold, CGFloat)]()
        let adventurous = ability.actor.isCat || ability.actor == .ninja
        for edge in world.rails {
            let isHere = base == edge
            let draw = next()
            let range = edge.width
            let near = edge.nearest(p.x)
            let toRight = edge.low + range / 2 > p.x
            var x = edge.nearest(near + (toRight ? 1 : -1) * min(h * (0.14 + draw * 0.66), range * 0.55))
            if isHere || edge.isFloor {
                // Seek low-traffic regions within reach rather than walking
                // to the ends of a window and reversing at a fixed interval.
                let radius = h * (isHere ? 4.5 : 2.3)
                let padding = edge.isFloor ? min(0.38 * h, range * 0.25) : 0
                var lo = max(edge.low + padding, near - radius), hi = min(edge.high - padding, near + radius)
                if edge.isFloor && !isHere && !ability.wings {
                    // A slow or heavy visitor can run out of viable ideas
                    // if every sampled spot is beyond its actual range.
                    // Include a walk to either end of the current platform.
                    let up = max(0, min(ability.jump * (0.84 + energy * 0.16), (world.top - p.y) / h - 0.96))
                    let drop = max(0, (p.y - edge.y) / h)
                    let airtime = sqrt(2 * up / ability.gravity) + sqrt(2 * (up + drop) / ability.gravity)
                    let reach = airtime * h * ability.run * (0.89 + 0.11 * energy) * 0.97
                    lo = max(lo, base.low - reach)
                    hi = min(hi, base.high + reach)
                    if lo > hi { lo = edge.nearest(p.x); hi = lo }
                }
                var best: CGFloat = -.infinity
                for _ in 0..<6 {
                    let xx = lo + next() * (hi - lo)
                    let cost = familiarity(edge, at: edge.point(xx), time: time, scale: h)
                    let gain = min(1.4, abs(xx - p.x) / h) + 0.5 * next() - cost
                    if gain > best { x = xx; best = gain }
                }
            } else if edge.contains(p.x) && range > h {
                x = edge.nearest(p.x + (draw - 0.5) * min(range, h * 2.9))
            }
            let end = edge.point(x)
            let distance = p.distance(to: end) / h
            guard distance > (isHere ? 0.61 : 0.20) else { continue }
            let rise = (edge.y - p.y) / h
            let past = familiarity(edge, at: end, time: time, scale: h)
            let fresh = discoveries[edge.id].map { max(0, 1 - (time - $0) / 4) } ?? 0
            var value: CGFloat = (isHere ? 0.38 : edge.isFloor ? 1.23 : 2.27) + 2 * fresh - past
            // Play stays in the neighbourhood of a pointer that has stopped.
            if let lure { value -= 1.5 * max(0, end.distance(to: lure) / h - 2.6) }
            if let f = focus {
                let fade = max(0, (f.until - time) / 3.35)
                let approach = (p.distance(to: f.point) - end.distance(to: f.point)) / h
                value += fade * (edge.id == f.id ? 1.48 : min(0.9, max(-0.37, approach * 0.33)))
            }
            if !isHere && !edge.isFloor {
                value += 0.42 * min(1.6, max(-0.6, rise))
                if adventurous {
                    value += 0.75 * (edge.y - world.ground.y) / world.frame.height + (range < h ? 0.23 : 0)
                }
                if base.kind != edge.kind { value += 0.34 }
                if edge.kind == .icon || edge.kind == .button { value += 0.15 }
                opportunities.append((edge, value))
            }
            if let leap = vault(edge, from: p, on: base, in: world, energy: energy, draw: draw) {
                let beyond = familiarity(base, at: leap.end, time: time, scale: h)
                let momentum: CGFloat = leap.side == facing ? 0.42 : -0.16
                let affinity: CGFloat =
                    ability.actor.playsBall || ability.actor == .ninja || ability.actor == .silk ? 0.62 : adventurous ? 0.36 : 0.09
                let bonus = momentum + affinity + 1.89 * draw - 0.45 - 0.62 * (1 - energy)
                let leverage = value + bonus - 0.53 * beyond - 0.162 * distance
                plans.append((leverage, leap))
            }
            guard let plan = route(to: edge, x: x, from: p, on: base, in: world, energy: energy, draw: draw) else {
                continue
            }
            let cost =
                0.16 * distance + 0.18 * abs(plan.launchX - p.x) / h
                + (1 - energy) * (plan.climbing ? 0.72 : 0.22) * max(0, rise)
            var score = value + next() * 1.13 - cost
            if facing * plan.side > 0 { score += 0.24 }
            if distance < 0.59 { score -= 0.53 }
            if ability.actor.playsBall && plan.intent == .jump { score += min(0.52, distance * 0.25) }
            if plan.intent == .climb { score += adventurous ? 0.62 : 0.32 }
            plans.append((score, plan))
        }
        plans.sort { $0.0 > $1.0 }
        var winner: (CGFloat, Aim)?
        for (score, plan) in plans.prefix(9) {
            guard let edge = plan.edge else { continue }
            var future: CGFloat = 0
            for (other, reward) in opportunities
            where other.id != edge.id && other.id != plan.obstacle?.id && reward > 0 {
                let rise = (other.y - edge.y) / h
                let gap = abs(other.nearest(plan.end.x) - plan.end.x) / h
                guard rise < ability.jump + 0.3, rise > -2.45, gap < ability.run * 0.91 || edge.contains(other.low)
                else { continue }
                future = max(future, reward - gap * 0.33 + 0.25 * rise)
            }
            let utility = score + future * 0.39
            if utility > (winner?.0 ?? -.infinity) { winner = (utility, plan) }
        }
        // A bird may also explore the air above the supports. Choose an
        // unvisited volume, then look for a real perch from up there.
        let maxY = world.top - 1.09 * h
        if ability.wings && maxY - p.y > 0.72 * h {
            let margin = min(0.60 * h, world.frame.width * 0.19)
            let ceiling = min(maxY, p.y + h * 5.7)
            for _ in 0..<7 {
                let x = world.frame.minX + margin + next() * (world.frame.width - 2 * margin)
                let y = p.y + 0.56 * h + next() * (ceiling - p.y - 0.56 * h)
                let end = CGPoint(x: x, y: y)
                let side: CGFloat = x > p.x ? 1 : -1
                let span = abs(x - p.x) / h
                let interest = min(0.45, span * 0.22) - max(0, span - 5.6) * 0.27
                let old = familiarity(nil, at: end, time: time, scale: h)
                let away = lure.map { max(0, end.distance(to: $0) / h - 2.6) } ?? 0
                let score = 0.64 + interest + next() * 1.42 - old - (1 - energy) * 0.55 - away
                if score > (winner?.0 ?? -.infinity) {
                    let aim = Aim(
                        edge: nil, end: end, launchX: base.nearest(p.x + side * h * min(span * 0.28, 0.72)),
                        lip: nil, side: side, lift: min(0.66 * h, (end.y - p.y) * 0.7),
                        pace: ability.run * 0.82, intent: .fly)
                    winner = (score, aim)
                }
            }
        }
        if let winner { return winner.1 }
        if base.isFloor {
            // On a narrow, empty desktop all sampled points can be too
            // close for a full stride. Look for a shorter step or a hop
            // without waiting for the memory of the last visit to fade.
            let left = p.x - base.low, right = base.high - p.x
            let room = max(left, right)
            guard room > 0.29 * h else { return nil }
            let side: CGFloat = right > left ? 1 : -1
            let span = min(room * 0.8, h * (0.48 + next() * 0.81))
            let end = base.point(p.x + side * span)
            let clearance = (world.top - base.y) / h - 1.08
            let hop = energy > 0.38 && clearance > 0.23 && next() < 0.57
            let up = hop ? min(ability.jump * 0.73, clearance, 0.23 + next() * 0.47) : 0
            let pace = ability.run * (0.53 + 0.41 * next())
            let reach = 2 * pace * sqrt(2 * up / ability.gravity) * h
            let launch = hop ? end.x - side * min(span, reach) : end.x
            return Aim(
                edge: base, end: end, launchX: launch, side: side, lift: up * h, pace: pace,
                intent: hop ? .jump : .trot)
        }
        // Even a tiny high island with no valid run-up has a way down.
        let end = world.ground.point(p.x + facing * 0.14 * h)
        return Aim(
            edge: world.ground, end: end, launchX: p.x, side: facing, lift: 0, pace: ability.run, intent: .descend)
    }
    /// After a catch or a missed landing, prefer an unvisited platform inside
    /// the *current* trajectory envelope. Do not apply a new vertical impulse.
    mutating func refuge(from p: CGPoint, velocity: CGPoint, in world: Playfield, time: Double) -> Aim? {
        let h = world.scale, g = h * ability.gravity
        let apex = p.y + pow(max(0, velocity.y), 2) / (2 * g)
        var best: (CGFloat, Aim)?
        for edge in world.rails where edge.y < apex - 1 {
            let t = velocity.y / g + sqrt(2 * (apex - edge.y) / g)
            guard t > 0.09 else { continue }
            let x = edge.nearest(p.x + velocity.x * t)
            let required = (x - p.x) / t
            guard
                (abs(required - velocity.x) < h * (0.31 + 2.2 * t) && abs(required) < ability.run * h * 1.5)
                    || edge.isFloor
            else { continue }
            let end = edge.point(x)
            let gain =
                (edge.isFloor ? 0.1 : 2.5) - 0.53 * t - 0.26 * abs(required - velocity.x) / h
                - familiarity(edge, at: end, time: time, scale: h) + 0.42 * next()
            if gain > (best?.0 ?? -.infinity) {
                best = (
                    gain,
                    Aim(
                        edge: edge, end: end, launchX: p.x, side: x > p.x ? 1 : -1, lift: 0, pace: ability.run,
                        intent: .descend)
                )
            }
        }
        return best?.1
    }
}
