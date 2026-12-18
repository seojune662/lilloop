import CoreGraphics
import Foundation

// 사용자 요청(2026-12-18): "그리고 전부 다 실사처럼 만들어". 던지기 기능 바로 뒤에 온 말이라
// 던지는 장면 전체로 읽었다. 그 범위는 내 해석이다. 여기서는 손으로 던진 공이 땅에 닿은
// 뒤를 맡는다: 둥근 공처럼 튀지 않고 실제 럭비공 모양대로 튄다.

/// A football thrown by hand meets the floor and the walls as the pointed
/// oval it is. Where it touches is seldom under its middle, so the blow
/// that sends it back up also sets it turning end over end, and no two
/// bounces are alike. Only the shape, the give of the ground and its grip
/// are put in; the tumbling comes out of them.
///
/// Only `oval` balls move like this. Every other toy is round and stays
/// with `move`, and so do the passes whose timing is worked out ahead.
extension LooseBall {
    /// Its length to its width, as the ball in the passer's hand has it.
    package static let slender: CGFloat = 1.66
    /// How much of the speed it meets the ground and a wall with comes back.
    static let liveliness: (floor: CGFloat, wall: CGFloat) = (0.58, 0.6)
    /// How well each holds it from sliding.
    static let grip: (floor: CGFloat, wall: CGFloat) = (0.34, 0.3)
    /// How hard it is to set turning end over end, for its mass and the
    /// square of its half width. A real one is a shell: about this.
    static let inertia: CGFloat = 1.1

    /// The height of its lowest point.
    package var lowest: CGFloat { oval ? center.y - reach(CGPoint(x: 0, y: -1)).far : center.y - radius }

    /// Its outline is an arc on each side, the two meeting in a point at
    /// each end. How far it reaches toward `way`, a direction of length
    /// one, and which point of it is the furthest that way, from its middle.
    func reach(_ way: CGPoint, at turned: CGFloat? = nil) -> (far: CGFloat, point: CGPoint) {
        let long = radius * Self.slender, arc = (long * long + radius * radius) / (2 * radius)
        let c = cos(turned ?? angle), s = sin(turned ?? angle)
        let along = way.x * c + way.y * s, across = -way.x * s + way.y * c
        var u = along > 0 ? long : -long, v: CGFloat = 0
        if abs(along) * arc <= long {
            u = arc * along
            v = arc * across - (across >= 0 ? 1 : -1) * (arc - radius)
        }
        let point = CGPoint(x: u * c - v * s, y: u * s + v * c)
        return (point.x * way.x + point.y * way.y, point)
    }

    private enum Face: Equatable {
        case floor(CGFloat)
        case ceiling(CGFloat)
        /// A wall at `x`, facing `toward`: 1 when the ball is to its right.
        case wall(x: CGFloat, toward: CGFloat)

        /// The way it faces.
        var normal: CGPoint {
            switch self {
            case .floor: CGPoint(x: 0, y: 1)
            case .ceiling: CGPoint(x: 0, y: -1)
            case .wall(_, let toward): CGPoint(x: toward, y: 0)
            }
        }
    }

    /// Out of the surface, should turning have carried a part of it in.
    private mutating func clear(_ face: Face) {
        let far = reach(CGPoint(x: -face.normal.x, y: -face.normal.y)).far
        switch face {
        case .floor(let y): center.y = max(center.y, y + far)
        case .ceiling(let y): center.y = min(center.y, y - far)
        case .wall(let x, let toward): center.x = toward > 0 ? max(center.x, x + far) : min(center.x, x - far)
        }
    }

    /// The blow of meeting a surface that faces `n`, at `r` from the
    /// middle. True when it came too gently to bounce.
    private mutating func strike(at r: CGPoint, facing n: CGPoint, lively: CGFloat, grip: CGFloat, soft: CGFloat) -> Bool {
        let t = CGPoint(x: n.y, y: -n.x)
        // The speed of the point that touches: the middle's and the turning's.
        let vx = speed.x - spin * r.y, vy = speed.y + spin * r.x
        let vn = vx * n.x + vy * n.y, vt = vx * t.x + vy * t.y
        guard vn < 0 else { return false }
        let dead = -vn < soft
        let inertia = Self.inertia * radius * radius
        let rn = r.x * n.y - r.y * n.x, rt = r.x * t.y - r.y * t.x
        // What a push into the surface and one along it each do to the
        // speed of the touching point, into it and along it.
        let a = 1 + rn * rn / inertia, b = rn * rt / inertia, c = 1 + rt * rt / inertia
        let back = -(1 + (dead ? 0 : lively)) * vn
        // Held from sliding if the surface can hold it, sliding if not.
        var pn = (c * back + b * vt) / (a * c - b * b), pt = (-a * vt - b * back) / (a * c - b * b)
        if pn <= 0 || abs(pt) > grip * pn {
            let sliding: CGFloat = vt > 0 ? 1 : vt < 0 ? -1 : pt > 0 ? -1 : 1
            let over = a - sliding * grip * b
            if over > 0.05 {
                pn = back / over
                pt = -sliding * grip * pn
            } else {
                pn = back / a
                pt = 0
            }
        }
        func after(_ pn: CGFloat, _ pt: CGFloat) -> (speed: CGPoint, spin: CGFloat) {
            (
                CGPoint(x: speed.x + pn * n.x + pt * t.x, y: speed.y + pn * n.y + pt * t.y),
                spin + (pn * rn + pt * rt) / inertia
            )
        }
        func energy(_ v: CGPoint, _ w: CGFloat) -> CGFloat { v.x * v.x + v.y * v.y + inertia * w * w }
        var next = after(pn, pt)
        // Nothing it meets may leave it with more than it came with.
        if energy(next.speed, next.spin) > energy(speed, spin) { next = after(back / a, 0) }
        speed = next.speed
        spin = next.spin
        return dead
    }

    mutating func tumble(_ dt: CGFloat, in world: Playfield) {
        age += dt
        let h = world.scale
        let up = CGPoint(x: 0, y: 1), east = CGPoint(x: 1, y: 0)
        resting = false
        floored = nil
        let wide = reach(east).far, tall = reach(up).far
        let floor = world.ground.y + tall
        center.x = max(world.frame.minX + wide, min(world.frame.maxX - wide, center.x))
        center.y = max(floor, min(max(floor, world.top - tall), center.y))
        speed.y -= 9.8 * h * dt
        var remaining = dt
        /// What it has met in this step, and the floor it lies on.
        var met = [Face]()
        var bed: CGFloat?
        for _ in 0..<3 where remaining > 1e-7 {
            let from = angle
            var turning = spin * remaining
            if twist != 0 {
                // A spiral: the nose along the line of flight, nodding a
                // little about it as a thrown ball does.
                let nose = atan2(speed.y, speed.x) + 0.055 * sin(0.6 * abs(twist) * age)
                turning = (nose - angle).remainder(dividingBy: 2 * .pi)
            }
            let dx = speed.x * remaining, dy = speed.y * remaining
            let wide = (reach(east, at: from).far, reach(east, at: from + turning).far)
            let tall = (reach(up, at: from).far, reach(up, at: from + turning).far)
            var hit: CGFloat = 1
            var face: Face?
            /// When the room between it and a surface runs out, given the
            /// room before and after. Its turning takes up room as well.
            func cross(_ before: CGFloat, _ after: CGFloat, slack: CGFloat) -> CGFloat? {
                guard after <= 0, after < before, before >= -slack else { return nil }
                return before <= 0 ? 0 : before / (before - after)
            }
            func consider(_ one: Face, _ t: CGFloat?) {
                guard let t, t <= hit, !met.contains(one) else { return }
                hit = t
                face = one
            }
            func wall(_ x: CGFloat, _ toward: CGFloat, slack: CGFloat) -> CGFloat? {
                cross(toward * (center.x - x) - wide.0, toward * (center.x + dx - x) - wide.1, slack: slack)
            }
            consider(.wall(x: world.frame.maxX, toward: -1), wall(world.frame.maxX, -1, slack: .infinity))
            consider(.wall(x: world.frame.minX, toward: 1), wall(world.frame.minX, 1, slack: .infinity))
            for pole in world.poles {
                for (x, toward) in [(pole.rect.minX, CGFloat(-1)), (pole.rect.maxX, 1)] {
                    guard let t = wall(x, toward, slack: 0.001) else { continue }
                    let y = center.y + dy * t
                    if y >= pole.rect.minY - 0.4 * radius, y <= pole.rect.maxY + 0.4 * radius {
                        consider(.wall(x: x, toward: toward), t)
                    }
                }
            }
            consider(
                .ceiling(world.top), cross(world.top - center.y - tall.0, world.top - center.y - dy - tall.1, slack: .infinity))
            // Horizontal supports are one-way, as they are for a round ball.
            for rail in world.rails {
                guard let t = cross(center.y - tall.0 - rail.y, center.y + dy - tall.1 - rail.y, slack: 0.0001),
                    rail.isFloor || rail.contains(center.x + dx * t)
                else { continue }
                consider(.floor(rail.y), t)
            }
            center.x += dx * hit
            center.y += dy * hit
            angle = from + turning * hit
            remaining *= 1 - hit
            for held in met { clear(held) }
            guard let face else { break }
            met.append(face)
            clear(face)
            let n = face.normal
            if twist != 0 {
                // The spiral ends here. It was turning no faster than its
                // path was bending; some of the turn about its length is
                // left, and dies away.
                let fast = speed.x * speed.x + speed.y * speed.y
                spin = fast > 0.0001 ? -9.8 * h * speed.x / fast : 0
                drift = 0.45 * twist
                twist = 0
            } else {
                drift *= 0.6
            }
            let ground = n.y > 0
            let dead = strike(
                at: reach(CGPoint(x: -n.x, y: -n.y)).point, facing: n,
                lively: ground ? Self.liveliness.floor : Self.liveliness.wall,
                grip: ground ? Self.grip.floor : Self.grip.wall, soft: 0.45 * h)
            if case .floor(let y) = face {
                floored = y
                if dead { bed = y }
            }
            if case .wall = face { hits += 1 }
        }
        roll += (twist + drift) * dt
        guard let bed else { return }
        // Lying on the ground: the grass takes the rocking out of it.
        drift *= exp(-5 * dt)
        spin *= exp(-3.5 * dt)
        let lean = abs(sin(angle))
        // Never left standing on its point.
        if lean > 0.9995, abs(spin) < 0.3 { spin += speed.x > 0 ? -0.5 : 0.5 }
        if abs(speed.x) < 0.07 * h, abs(speed.y) < 0.25 * h, abs(spin) < 0.8, lean < 0.16 {
            speed = .zero
            spin = 0
            drift = 0
            let flat = (angle / .pi).rounded() * .pi
            angle += (flat - angle) * (1 - exp(-14 * dt))
            center.y = bed + reach(CGPoint(x: 0, y: -1)).far
            resting = true
        }
    }
}
