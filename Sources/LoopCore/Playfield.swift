import Foundation
import CoreGraphics

/// A *connected* stretch of a visible edge. A foreground window can split
/// the top of another window into several independent stretches.
package struct Foothold: Sendable, Equatable {
    package struct ID: Sendable, Hashable {
        let owner: Int32
        let window: UInt32?
        let kind: VisibleObject.Kind
        // Local coordinates survive a window move. There is no content in an id.
        let left, top, width, depth: CGFloat
        static let ground = ID(owner: -1, window: nil, kind: .window, left: 0, top: 0, width: -1, depth: 0)
        init(
            owner: Int32, window: UInt32?, kind: VisibleObject.Kind, left: CGFloat, top: CGFloat,
            width: CGFloat, depth: CGFloat
        ) {
            self.owner = owner; self.window = window; self.kind = kind
            self.left = left; self.top = top; self.width = width; self.depth = depth
        }
        init(_ seat: Perch) {
            // Dragging can turn a local 87.5 pt edge into 87.49999999999.
            // Remove cancellation noise before rounding to the five-point
            // identity grid. All contact coordinates retain full precision.
            func bin(_ x: CGFloat) -> CGFloat { ((x * 1024).rounded() / (5 * 1024)).rounded() }
            self.init(
                owner: seat.source, window: seat.number, kind: seat.detail ?? (seat.isWindow ? .window : .card),
                left: seat.isWindow ? 0 : bin(seat.frame.minX - seat.window.minX),
                top: seat.isWindow ? 0 : bin(seat.frame.maxY - seat.window.maxY),
                width: seat.isWindow ? 0 : bin(seat.frame.width),
                depth: seat.isWindow ? 0 : bin(seat.frame.height))
        }
    }
    package let id: ID
    package let low, high, y, headroom: CGFloat
    package let perch: Perch?
    let climbLeft, climbRight: CGFloat?
    package var isFloor: Bool { perch == nil }
    package var width: CGFloat { high - low }
    package var kind: VisibleObject.Kind? { isFloor ? nil : id.kind }
    func nearest(_ x: CGFloat) -> CGFloat { min(high, max(low, x)) }
    func contains(_ x: CGFloat, pad: CGFloat = 0) -> Bool { x >= low - pad && x <= high + pad }
    func point(_ x: CGFloat) -> CGPoint { CGPoint(x: nearest(x), y: y) }
    func seat(at x: CGFloat) -> Perch? {
        guard let p = perch else { return nil }
        return Perch(
            frame: p.frame, map: Landmarks(window: p.window, source: p.source, number: p.number),
            x: nearest(x), detail: p.detail)
    }

    /// A side can be gripped only if there is an exposed face below it.
    func side(_ direction: CGFloat) -> CGFloat? {
        guard let p = perch, direction > 0 ? climbLeft != nil : climbRight != nil else { return nil }
        return direction > 0 ? p.frame.minX : p.frame.maxX
    }
}

/// Geometry is rebuilt only when detections or window positions change, never
/// in the 120 Hz solver. All coordinates are AppKit units, positive y up.
package struct Playfield: Sendable {
    package let terrain: Terrain
    package let rails: [Foothold]
    package let poles: [PlayPole]
    package var ground: Foothold { rails[0] }
    var top: CGFloat { terrain.field.visible.maxY - 4 }
    var frame: CGRect { terrain.field.visible }
    var scale: CGFloat { terrain.field.height }
    private let byID: [Foothold.ID: [Int]]

    package init(_ world: Terrain) {
        let yard = world.field, screen = yard.visible, h = yard.height
        // Use the same margins on the floor and in the air so landing
        // at the edge of the screen never moves the body sideways.
        var rails = [
            Foothold(
                id: .ground, low: screen.minX + 0.26 * h, high: screen.maxX - 0.26 * h,
                y: world.floor, headroom: h, perch: nil, climbLeft: nil, climbRight: nil)
        ]
        var indices: [Foothold.ID: [Int]] = [.ground: [0]]
        for map in world.maps where map.window.intersects(screen) {
            func add(_ r: CGRect, _ detail: VisibleObject.Kind?) {
                let y = r.maxY, outer = r == map.window
                let size = yard.supportHeight(r, detail: detail)
                guard y > world.floor + 2, y < screen.maxY - 0.5 * size - 4, r.maxX > screen.minX, r.minX < screen.maxX,
                    outer || map.window.insetBy(dx: -2, dy: -2).contains(r)
                else { return }
                // Subtract blocked intervals exactly. Sampling at regular x
                // intervals loses narrow targets and allows tunnelling at seams.
                let margin = min(r.width * 0.26, size * 0.24)
                let inset = detail == nil ? yard.limits.minX - screen.minX : size * 0.49 + 3
                let low = max(screen.minX + inset, r.minX + margin)
                let high = min(screen.maxX - inset, r.maxX - margin)
                guard low <= high else { return }
                var spans = [(low, high)]
                let headroom = min(h, (screen.maxY - 5 - y) / 1.08)
                let body = max(size, headroom) * 0.44
                func cut(_ box: CGRect, _ lo: CGFloat, _ hi: CGFloat, _ pad: CGFloat) {
                    guard box.maxY > lo, box.minY < hi else { return }
                    let a = box.minX - pad - 0.01, b = box.maxX + pad + 0.01
                    guard a < high, b > low else { return }
                    for i in spans.indices.reversed() {
                        let (l, r) = spans[i]
                        guard r > a, l < b else { continue }
                        spans.remove(at: i)
                        if l < a { spans.append((l, a)) }
                        if b < r { spans.append((b, r)) }
                    }
                }
                let bottom = y - (outer ? 0.35 * size : 0)
                let crown = y + max(size, headroom)
                for box in map.covers {
                    cut(box, bottom, crown, body)
                    cut(box, y - 4, y + 1, margin * 0.84)
                }
                if detail == nil { for box in map.blocked { cut(box, bottom, crown, body) } }
                for box in map.buttons where box != r && !box.contains(r) { cut(box, bottom, crown, body) }
                guard !spans.isEmpty else { return }
                func climbBase(_ x: CGFloat) -> CGFloat? {
                    guard r.height >= 0.24 * h, x > screen.minX + 0.36 * h, x < screen.maxX - 0.36 * h else {
                        return nil
                    }
                    var base = r.minY
                    for box in map.covers + map.blocked where box.minX < x + 4 && box.maxX > x - 4 && box.minY < y + 3 {
                        base = max(base, box.maxY + 2)
                    }
                    return y - base >= 0.21 * h ? base : nil
                }
                for (a, b) in spans.sorted(by: { $0.0 < $1.0 }) {
                    let mid = (a + b) / 2
                    guard let seat = yard.perch(on: r, in: map, x: mid, detail: detail), abs(seat.foot.x - mid) < 0.001
                    else { continue }
                    let key = Foothold.ID(seat)
                    if indices[key]?.contains(where: { abs(rails[$0].low - a) < 1 && abs(rails[$0].high - b) < 1 })
                        == true
                    {
                        continue
                    }
                    let edge = Foothold(
                        id: key, low: a, high: b, y: y, headroom: headroom, perch: seat,
                        climbLeft: a - r.minX < h * 0.32 ? climbBase(r.minX) : nil,
                        climbRight: r.maxX - b < h * 0.32 ? climbBase(r.maxX) : nil)
                    indices[key, default: []].append(rails.count)
                    rails.append(edge)
                }
            }
            // Compute the exclusion list once per map. Long text documents
            // otherwise scan every other line for each potential foothold.
            let captions = map.elements.compactMap { item -> CGRect? in
                if item.kind == .button || (item.kind == .field && item.rect.height < 62) {
                    return item.rect.insetBy(dx: -3, dy: -2)
                }
                return nil
            }
            for value in map.elements where value.usable {
                if value.kind == .text && captions.contains(where: { $0.contains(value.rect) }) { continue }
                add(value.rect, value.kind)
            }
            for r in map.boxes { add(r, nil) }
            add(map.window, nil)
        }
        self.terrain = world; self.rails = rails; byID = indices
        poles = world.maps.flatMap { map in
            map.visibleUprights(in: screen).map { PlayPole(rect: $0, map: map) }
        }
    }

    /// The same field with only the floor and `edges`, and no dividers: what
    /// a ball meets in a game among players who stand on some of the edges.
    /// See PassingGame.
    init(_ base: Playfield, edges: [Foothold]) {
        terrain = base.terrain
        var kept = [base.ground]
        var indices: [Foothold.ID: [Int]] = [.ground: [0]]
        for edge in edges where !edge.isFloor && !kept.contains(edge) {
            indices[edge.id, default: []].append(kept.count)
            kept.append(edge)
        }
        rails = kept
        byID = indices
        poles = []
    }

    func match(_ old: Foothold, x: CGFloat) -> (Foothold, CGFloat)? {
        guard let seat = old.seat(at: x) else { return (ground, ground.nearest(x)) }
        if let list = byID[old.id] {
            for i in list {
                let edge = rails[i]
                guard let rect = edge.perch?.frame else { continue }
                let nx = rect.minX + rect.width * seat.fraction
                if edge.contains(nx, pad: 0.5) { return (edge, edge.nearest(nx)) }
            }
            return nil
        }
        // A vision rectangle can jitter across a quantisation boundary.
        guard let next = terrain.follow(seat), let support = rail(for: next) else { return nil }
        return (support, next.foot.x)
    }
    func rail(for seat: Perch) -> Foothold? {
        guard let entries = byID[Foothold.ID(seat)] else { return nil }
        return entries.lazy.map { rails[$0] }.first { $0.contains(seat.foot.x, pad: 1) && abs($0.y - seat.foot.y) < 1 }
    }
    /// Solve the actual x at the instant of crossing, including sub-pixel
    /// separators. Edges act like one-way platforms on the way up.
    func impact(from a: CGPoint, to b: CGPoint, passing skip: Foothold.ID? = nil) -> (Foothold, CGFloat)? {
        guard b.y <= a.y else { return nil }
        var hit: (Foothold, CGFloat)?
        for edge in rails where edge.y <= a.y + 0.0001 && edge.y >= b.y && edge.y > (hit?.0.y ?? -.infinity) {
            guard edge.isFloor || edge.id != skip else { continue }
            let t = (a.y - edge.y) / max(0.0001, a.y - b.y)
            let x = a.x + t * (b.x - a.x)
            if edge.isFloor || edge.contains(x) { hit = (edge, edge.nearest(x)) }
        }
        return hit
    }
}
