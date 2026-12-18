import Foundation
import CoreGraphics

/// Going to where the user is working: the pointer, or the text caret while
/// they type. The body gets there the way it gets anywhere else, by walking,
/// jumping and pulling up onto a lip it can reach. It never appears at the
/// goal and it never scales a wall. Where no chain of footholds leads
/// closer, it stops at the nearest place it can stand.
extension Curiosity {
    /// Where to stand on an edge to be near a point, and how far the body is
    /// from the point there. `nil` when every place on the edge would put the
    /// body over the point: a figure there takes the user's next click.
    func place(on edge: Foothold, near lure: CGPoint, from x: CGFloat, scale h: CGFloat) -> (x: CGFloat, gap: CGFloat)? {
        let over = lure.y > edge.y - 0.06*h && lure.y < edge.y + edge.headroom + 0.06*h
        guard over else {
            let x = edge.nearest(lure.x)
            let dy = lure.y < edge.y ? edge.y - lure.y : lure.y - edge.y - edge.headroom
            return (x, hypot(x - lure.x, dy))
        }
        let first: CGFloat = x <= lure.x ? -1 : 1
        for side in [first, -first] {
            let beside = edge.nearest(lure.x + side*0.47*h)
            if abs(beside - lure.x) >= 0.36*h { return (beside, abs(beside - lure.x)) }
        }
        return nil
    }

    /// Where a jump from one edge comes down on another: past the end of
    /// the first one when the lure is that way, otherwise the nearest part,
    /// and always a little in from the end of the edge it lands on.
    private func landings(on to: Foothold, from: Foothold, toward x: CGFloat, scale h: CGFloat) -> (CGFloat, CGFloat?) {
        let margin = min(0.35*h, to.width*0.5)
        func inside(_ x: CGFloat) -> CGFloat { min(to.high - margin, max(to.low + margin, x)) }
        let near = inside(from.nearest(x))
        let beyond = inside(x > from.high ? from.high + min(x - from.high, 0.7*h)
            : x < from.low ? from.low - min(from.low - x, 0.7*h) : x)
        return abs(beyond - near) > 1 ? (beyond, near) : (near, nil)
    }

    private func seconds(for hop: Aim, from p: CGPoint, scale h: CGFloat) -> CGFloat {
        let g = ability.gravity, up = hop.lift/h, rise = (hop.end.y - p.y)/h
        switch hop.intent {
        case .fly: return 0.6 + hop.end.distance(to: p)/(ability.run*h)
        case .climb: return 0.95 + sqrt(2*up/g) + max(0, rise - up)/max(0.3, ability.climb)
        default: return 0.45 + sqrt(2*up/g) + sqrt(max(0, 2*(up - rise)/g))
        }
    }

    /// A jump that has just failed is not repeated at once, and a second
    /// failure closes that way for a while. Without this, a place the body
    /// cannot really reach would be tried for as long as the pointer rests.
    private func gaveUp(on edge: Foothold, time: Double) -> Bool {
        var count = 0, latest = Double.infinity
        for visit in visits where visit.failed && visit.key == edge.id {
            let age = time - visit.at
            if age < 40 { count += 1 }
            latest = min(latest, age)
        }
        return latest < 6 || count >= 2
    }

    /// Every exposed perch is in flying range. Compare direct approaches,
    /// including the cost of leaving the current rail, without imposing
    /// a walker's jump limit or searching chains of intermediate hops.
    private mutating func approachByAir(_ lure: CGPoint, from p: CGPoint, on base: Foothold, energy: CGFloat,
                                        in world: Playfield, time: Double) -> Aim? {
        let h=world.scale
        var best: (cost: CGFloat, edge: Foothold, x: CGFloat)?
        for edge in world.rails {
            let stays=edge == base
            if !stays && !edge.isFloor && gaveUp(on:edge,time:time) { continue }
            guard let spot=place(on:edge,near:lure,from:p.x,scale:h) else { continue }
            let distance=p.distance(to:edge.point(spot.x))
            let cost=spot.gap + 0.045*distance/ability.run + (stays ? -0.10:0.027)*h
            if cost < (best?.cost ?? .infinity) { best=(cost,edge,spot.x) }
        }
        guard let best else { return nil }
        if best.edge == base {
            let dx=best.x-p.x
            guard abs(dx)>0.3*h else {return nil}
            return Aim(edge:base,end:base.point(best.x),launchX:best.x,side:dx>0 ? 1:-1,lift:0,
                       pace:ability.run*(0.89+0.11*energy)*min(1,0.46+0.2*abs(dx)/h),intent:.trot)
        }
        return route(to:best.edge,x:best.x,from:p,on:base,in:world,energy:energy,draw:next())
    }

    /// The first move of the quickest chain of ordinary moves that ends at
    /// the reachable place nearest the lure. `nil` means the body is there
    /// already, or that nowhere it can get to is nearer than where it is.
    mutating func pursue(_ lure: CGPoint, from p: CGPoint, on base: Foothold, energy: CGFloat,
                         in world: Playfield, time: Double) -> Aim? {
        if ability.wings {return approachByAir(lure,from:p,on:base,energy:energy,in:world,time:time)}
        let h = world.scale, rails = world.rails, n = rails.count
        guard let home = rails.firstIndex(of: base)
            ?? rails.firstIndex(where: { $0.id == base.id && $0.contains(p.x, pad: 1) })
        else { return nil }
        let g = ability.gravity
        let pace = ability.run*(0.89 + 0.11*energy)
        let jump = ability.jump*(0.84 + 0.16*energy)
        var cost = [CGFloat](repeating: .infinity, count: n)
        var entry = [CGFloat](repeating: p.x, count: n)
        // The first edge of the chain to each edge, and where to land on it.
        var first = [Int](repeating: -1, count: n)
        var firstX = [CGFloat](repeating: 0, count: n)
        var firstFrom = [CGFloat](repeating: p.x, count: n)
        var settled = [Bool](repeating: false, count: n)
        var closed = [Bool](repeating: false, count: n)
        for i in 0..<n where !rails[i].isFloor { closed[i] = gaveUp(on: rails[i], time: time) }
        // Every hop takes at least .45s and remaining path costs are
        // non-negative. Once a settled stop beats that bound even a
        // perfect arrival elsewhere cannot improve it.
        let meter = 0.045*h
        var incumbent = CGFloat.infinity
        let ascent=sqrt(2*jump/g)
        let bounds = rails.map { ($0.low,$0.high,$0.y) }
        cost[home] = 0
        while true {
            var u = -1, next = CGFloat.infinity
            for i in 0..<n where !settled[i] && cost[i] < next { u = i; next=cost[i] }
            guard u >= 0 else { break }
            settled[u] = true
            let from = rails[u], at = from.point(entry[u])
            // Half a minute away is not a place to set out for.
            guard cost[u] < 30 else { break }
            if let place = place(on:from,near:lure,from:entry[u],scale:h) {
                let price=place.gap+meter*(cost[u]+abs(place.x-entry[u])/(pace*h))-(u == home ? 0.1*h : 0)
                incumbent=min(incumbent,price)
            }
            let minimum=cost[u]+0.45
            guard minimum*meter<=incumbent else {break}
            for v in 0..<n where cost[v] > minimum && !closed[v] {
                let (left,right,level)=bounds[v]
                // The same bounds the route applies, before paying for it.
                let rise = (level - from.y)/h
                guard rise < jump + ability.reach else { continue }
                let apart=max(0,left-from.high,from.low-right)/h
                let range=(ascent+sqrt(max(0,2*(jump-rise)/g)))*pace*1.18
                guard apart < max(range,0.6)+0.06 else {continue}
                // Ballistic motion takes at least the free-fall time.
                // Cap the bound at the minimum extra time of a pull-up.
                let drop=min(0.5,sqrt(2*abs(rise)/g))
                if minimum+drop > cost[v]+0.000001 {continue}
                let to = rails[v]
                let (landing, other) = landings(on: to, from: from, toward: lure.x, scale: h)
                func attempt(from origin: CGFloat) {
                    let start = from.point(origin)
                    var x = landing
                    var found = route(to: to, x: x, from: start, on: from, in: world, energy: energy, draw: 0.5)
                    if found == nil, let other {
                        x = other
                        found = route(to: to, x: x, from: start, on: from, in: world, energy: energy, draw: 0.5)
                    }
                    guard let hop = found else { return }
                    let total = cost[u] + abs(hop.launchX - at.x)/(pace*h) + seconds(for: hop, from: start, scale: h)
                    guard total < cost[v] else { return }
                    cost[v] = total; entry[v] = hop.end.x
                    first[v] = u == home ? v : first[u]
                    if u == home { firstX[v] = x; firstFrom[v] = origin }
                }
                attempt(from: at.x)
                // A lip is gripped from beside it, so a body in front of a
                // box first steps out to its corner. Only a rise that
                // needs the hands is worth that walk.
                guard rise > 0.56 else { continue }
                for side: CGFloat in [1, -1] {
                    guard let face = to.side(side) else { continue }
                    let beside = face - side*0.9*h
                    if from.contains(beside) && abs(beside - at.x) > 0.3*h { attempt(from: beside) }
                }
            }
        }
        var goal = -1, least = CGFloat.infinity, stand = p.x
        for v in 0..<n where cost[v] < .infinity {
            guard let spot = place(on: rails[v], near: lure, from: entry[v], scale: h) else { continue }
            // A place a little nearer is not worth a long way round, and
            // staying on this edge wins a tie.
            let score = spot.gap + 0.045*h*(cost[v] + abs(spot.x - entry[v])/(pace*h)) - (v == home ? 0.1*h : 0)
            if score < least { least = score; goal = v; stand = spot.x }
        }
        guard goal >= 0 else { return nil }
        if goal == home {
            let dx = stand - p.x
            guard abs(dx) > 0.3*h else { return nil }
            // Run when it is far, and slow to a walk for the last steps.
            return Aim(edge: base, end: base.point(stand), launchX: stand, side: dx > 0 ? 1 : -1, lift: 0,
                       pace: pace*min(1, 0.46 + 0.2*abs(dx)/h), intent: .trot)
        }
        let step = first[goal]
        guard step >= 0 else { return nil }
        return route(to: rails[step], x: firstX[step], from: base.point(firstFrom[step]), on: base, in: world,
                     energy: energy, draw: next())
    }
}
