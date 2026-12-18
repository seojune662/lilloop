import Foundation
import CoreGraphics

/// A line thrown to a real edge ahead: the top or the underside of a
/// window, or the top of the stage when no window is in reach. While the
/// line flies the body keeps its own momentum. Once the hook bites, the
/// rope is a pendulum about a fixed pivot. It can only be reeled in, never
/// paid out, and reeling in keeps the angular momentum. The acrobat pumps
/// toward the far side and lets go while still rising.
struct RopeSwing: Sendable {
    /// Where the hook bites, and the window that carries it.
    struct Hook: Sendable, Equatable {
        var point: CGPoint
        let source: Int32
        let number: UInt32?
        /// The window the point lies on, as last seen. Nil for the stage.
        var window: CGRect?
    }
    var hook: Hook
    var anchor: CGPoint { hook.point }
    let side: CGFloat
    /// Seconds for the line to fly out to the anchor.
    let cast: CGFloat
    /// Angle from straight down, toward `side`, at which to let go.
    let letGo: CGFloat
    /// Lines still to throw after this one.
    let remaining: Int
    /// The hands hang this far above the soles.
    let grip: CGFloat
    private(set) var length: CGFloat = 0
    /// The length the acrobat hauls the rope in to after the bite.
    private(set) var hauled: CGFloat = 0
    private(set) var angle: CGFloat = 0
    private(set) var rate: CGFloat = 0
    private(set) var age: CGFloat = 0
    private(set) var bitten = false
    /// Fraction of the line that is out.
    var reach: CGFloat { bitten ? 1 : min(1, age / cast) }
    var swinging: CGFloat { age - cast }

    init(hook: Hook, side: CGFloat, cast: CGFloat, letGo: CGFloat, remaining: Int, grip: CGFloat) {
        self.hook = hook; self.side = side; self.cast = cast
        self.letGo = letGo; self.remaining = remaining; self.grip = grip
    }

    /// The best edge ahead of the hands, or nil when there is none in
    /// reach. A window edge hidden behind another window does not count.
    static func hook(from hand: CGPoint, toward side: CGFloat, in world: Playfield) -> Hook? {
        let h = world.scale
        var best: (hook: Hook, cost: CGFloat)?
        func consider(_ y: CGFloat, _ low: CGFloat, _ high: CGFloat, _ map: Landmarks?) {
            let rise = y - hand.y
            guard rise >= 0.9 * h, rise <= 6.5 * h else { return }
            // A start about half a radian behind the pivot gives a full arc.
            let ahead = max(0.8 * h, min(2.6 * h, 0.6 * rise))
            let lo = max(low, world.ground.low), hi = min(high, world.ground.high)
            guard lo <= hi else { return }
            let x = min(hi, max(lo, hand.x + side * ahead))
            let dx = (x - hand.x) * side
            guard dx >= 0.45 * h, dx <= 3.2 * h else { return }
            let point = CGPoint(x: x, y: y)
            if let map, map.covers.contains(where: { $0.insetBy(dx: -3, dy: -3).contains(point) }) { return }
            var cost = abs(dx - ahead) / h + 0.35 * abs(rise - 2.8 * h) / h
            if map == nil { cost += 0.9 }
            guard cost < (best?.cost ?? .infinity) else { return }
            best = (Hook(point: point, source: map?.source ?? -1, number: map?.number, window: map?.window), cost)
        }
        for map in world.terrain.maps {
            let r = map.window.intersection(world.frame)
            guard !r.isNull, r.width > 0.3 * h else { continue }
            if map.window.maxY < world.top - 0.05 * h { consider(map.window.maxY, r.minX + 4, r.maxX - 4, map) }
            if map.window.minY > world.ground.y + 1.4 * h { consider(map.window.minY, r.minX + 4, r.maxX - 4, map) }
        }
        consider(world.top, world.frame.minX, world.frame.maxX, nil)
        return best?.hook
    }

    /// The window under the hook moved. False when it is gone.
    mutating func follow(_ world: Playfield) -> Bool {
        guard let old = hook.window else { return true }
        guard let map = world.terrain.maps.first(where: { $0.source == hook.source && $0.number == hook.number })
        else { return false }
        let now = map.window
        let x = min(now.maxX - 4, max(now.minX + 4, hook.point.x + now.minX - old.minX))
        let y = abs(hook.point.y - old.maxY) < abs(hook.point.y - old.minY) ? now.maxY : now.minY
        hook.point = CGPoint(x: x, y: y)
        hook.window = now
        return true
    }

    /// The hook takes the weight. The rope is as long as the line that is
    /// out; the swing starts from where the hands are and how they move.
    mutating func bite(hand: CGPoint, velocity: CGPoint, scale h: CGFloat) {
        let r = CGPoint(x: hand.x - anchor.x, y: hand.y - anchor.y)
        length = max(0.8 * h, hypot(r.x, r.y))
        // Haul in hand over hand: a shorter rope lifts the body and,
        // keeping its angular momentum, swings it faster.
        hauled = min(length, max(1.4 * h, min(2.4 * h, 0.58 * length)))
        angle = atan2(r.x, -r.y)
        rate = (velocity.x * cos(angle) + velocity.y * sin(angle)) / length
        bitten = true
    }

    mutating func wait(_ dt: CGFloat) { age += dt }

    /// One step of the pendulum. `lowest` is the lowest the hands may go.
    /// Returns where the hands are.
    mutating func step(_ dt: CGFloat, gravity g: CGFloat, lowest: CGFloat, scale h: CGFloat) -> CGPoint {
        age += dt
        let longest = max(0.7 * h, min(hauled, anchor.y - lowest))
        let next = max(min(length, longest), length - 3.2 * h * dt)
        rate *= (length * length) / (next * next)
        length = next
        // Legs and hips pump through the bottom of the arc, toward the far side.
        let pump = abs(angle) < 0.6 ? side * h * (side * rate > 0 ? 2 : 0.4) : 0
        rate += dt * (-g / length * sin(angle) + pump / length - 0.03 * rate)
        angle += rate * dt
        return CGPoint(x: anchor.x + sin(angle) * length, y: anchor.y - cos(angle) * length)
    }

    /// Velocity of the hands along the arc.
    var velocity: CGPoint { CGPoint(x: cos(angle) * length * rate, y: sin(angle) * length * rate) }
    /// `clear`: a release now comes down inside the screen. If not, the
    /// acrobat rides the arc to its end and drops from there.
    func shouldLetGo(clear: Bool) -> Bool {
        guard bitten else { return false }
        if clear && side * angle >= letGo && side * rate > 0 { return true }
        // Never over the top: off before the rope passes the horizontal.
        if side * angle > 1.4 { return true }
        return (swinging > 0.35 && side * rate < 0.2) || swinging > 3.2
    }
}

/// A flight on the twin turbines: a short crouch, a climb, a cruise to a
/// point over the chosen landing, a hover on the palm jets, and a steady
/// descent into a braced landing. The pilot steers by velocity, so the
/// path bends smoothly whatever the windows do meanwhile.
struct JetFlight: Sendable {
    enum Phase: Sendable { case crouch, climb, cruise, hover, descend }
    private(set) var phase: Phase = .crouch
    private(set) var since: CGFloat = 0
    let side: CGFloat
    var target: Foothold
    var landX: CGFloat
    /// Height of the soles while cruising.
    let peak: CGFloat
    /// Height of the soles while hovering over the landing.
    var hover: CGFloat

    static let crouch: CGFloat = 0.34
    static let hold: CGFloat = 0.62

    /// The best landing toward `side`: preferably the top of a window,
    /// a few body lengths away, with room to hover above it.
    static func plan(from foot: CGPoint, on base: Foothold, toward side: CGFloat, in world: Playfield,
                     height: CGFloat) -> JetFlight? {
        let h = world.scale
        let ceiling = world.top - 1.08 * world.scale
        var best: (edge: Foothold, x: CGFloat, hover: CGFloat, cost: CGFloat)?
        for edge in world.rails where edge.width >= 0.4 * h || edge.isFloor {
            let want = foot.x + side * 4.6 * h
            // Come down well inside the edge, not on its last few points.
            let inset = min(0.3 * h, edge.width * 0.3)
            let x = min(edge.high - inset, max(edge.low + inset, want))
            let dx = (x - foot.x) * side
            guard dx >= 1.5 * h, dx <= 9 * h else { continue }
            let hover = min(edge.y + 0.95 * h, ceiling)
            guard hover >= edge.y + 0.3 * h else { continue }
            let cost = abs(dx - 4.6 * h) / h + (edge.isFloor ? 1.2 : 0) - 0.25 * min(2, max(0, edge.y - foot.y) / h)
                + (edge.id == base.id ? 0.8 : 0)
            if cost < (best?.cost ?? .infinity) { best = (edge, x, hover, cost) }
        }
        guard let best else { return nil }
        let peak = min(ceiling, max(foot.y, best.hover) + 1.15 * h)
        return JetFlight(side: side, target: best.edge, landX: best.x, peak: max(peak, best.hover), hover: best.hover)
    }

    /// Main and palm thrust for this moment, each 0...1.
    var thrust: (main: CGFloat, palms: CGFloat) {
        switch phase {
        case .crouch: let u = min(1, since / Self.crouch); return (0.3 * u, 0.6 * u)
        case .climb: return (1, 0.7)
        case .cruise: return (1, 0.3)
        case .hover: return (0.5, 1)
        case .descend: return (0.35, 0.9)
        }
    }

    /// Advance the controller. Returns the new foot point and velocity.
    mutating func step(_ dt: CGFloat, foot: CGPoint, velocity v: CGPoint, in world: Playfield,
                       height: CGFloat, time: Double) -> (CGPoint, CGPoint) {
        let h = world.scale
        since += dt
        var v = v
        func steer(_ goal: CGPoint, _ accel: CGFloat) {
            v.x += max(-accel * dt, min(accel * dt, goal.x - v.x))
            v.y += max(-accel * dt, min(accel * dt, goal.y - v.y))
        }
        let over = CGPoint(x: landX, y: hover)
        switch phase {
        case .crouch:
            v = .zero
            if since >= Self.crouch {
                phase = .climb; since = 0
                v = CGPoint(x: side * 0.4 * h, y: 2.4 * h)
            }
        case .climb:
            steer(CGPoint(x: side * 0.9 * h, y: 3.4 * h), 14 * h)
            if foot.y >= peak - 0.25 * h || since > 0.9 { phase = .cruise; since = 0 }
        case .cruise:
            let dx = over.x - foot.x
            let y = abs(dx) > 1.3 * h ? peak : over.y
            let goal = CGPoint(x: max(-4.2 * h, min(4.2 * h, 2.1 * dx)), y: max(-2.5 * h, min(2.5 * h, 3 * (y - foot.y))))
            steer(goal, 10 * h)
            if (abs(dx) < 0.16 * h && abs(over.y - foot.y) < 0.22 * h) || since > 4.5 { phase = .hover; since = 0 }
        case .hover:
            let bob = 0.05 * h * sin(CGFloat(time) * 5.1)
            let goal = CGPoint(x: 3.2 * (over.x - foot.x), y: 3.2 * (over.y + bob - foot.y))
            steer(goal, 8 * h)
            if since >= Self.hold { phase = .descend; since = 0 }
        case .descend:
            steer(CGPoint(x: 3 * (landX - foot.x), y: -2.2 * h), 8 * h)
        }
        var p = foot
        p.x += v.x * dt
        p.y += v.y * dt
        p.x = min(world.ground.high, max(world.ground.low, p.x))
        let crown = world.top - 1.06 * h
        if p.y > crown { p.y = crown; v.y = min(0, v.y) }
        return (p, v)
    }

    /// The landing moved with its window, or is gone.
    mutating func follow(_ world: Playfield, height: CGFloat) {
        if let (edge, x) = world.match(target, x: landX) {
            let inset = min(0.3 * world.scale, edge.width * 0.3)
            target = edge; landX = min(edge.high - inset, max(edge.low + inset, x))
        } else {
            target = world.ground; landX = world.ground.nearest(landX)
        }
        hover = min(target.y + 0.95 * world.scale, world.top - 1.08 * world.scale)
    }
}
