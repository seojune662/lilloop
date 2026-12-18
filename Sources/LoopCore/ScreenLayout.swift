import Foundation
import CoreGraphics

/// All coordinates are AppKit screen points. A photograph receives a contact
/// point from its actual cutout. No AI result is interpreted as a coordinate.
package struct VisibleObject: Sendable, Equatable {
    package enum Kind: String, Codable, Sendable {
        case image, card, button, row, window, slider, text, field, icon, separator
    }
    package let kind: Kind
    package let rect: CGRect
    // Low-frequency colors for the second, local observation only. A picture
    // can be replaced while the window frame and card stay exactly the same.
    private let colors: [UInt8]
    // Bounding boxes alone give false contacts on circles, rounded corners
    // and cutouts. Edges are sampled in image order (left to right, top down).
    package struct Edges: Sendable, Equatable {
        let top: [Bool], left: [Bool], right: [Bool]
        package init(top: [Bool], left: [Bool], right: [Bool]) { self.top = top; self.left = left; self.right = right }
        func solid(_ row: [Bool], at t: CGFloat) -> Bool {
            guard !row.isEmpty, t.isFinite, (0...1).contains(t) else { return false }
            return row[min(row.count - 1, Int(t * CGFloat(row.count)))]
        }
    }
    private let edges: Edges?
    package init(_ kind: Kind, _ rect: CGRect, colors: [UInt8] = [], edges: Edges? = nil) {
        self.kind = kind; self.rect = rect; self.colors = colors; self.edges = edges
    }
    func supports(_ x: CGFloat, margin: CGFloat) -> Bool {
        guard let edges else { return true }
        return [-1.0, -0.5, 0, 0.5, 1.0].allSatisfy {
            edges.solid(edges.top, at: (x + $0 * margin - rect.minX) / rect.width)
        }
    }
    /// Trim transparent corners and reject a circular or fragmented top.
    /// Keep the visible span, not the encompassing rectangle.
    package var platform: CGRect? {
        if kind.isDetail {
            guard ScreenElement(kind, rect).usable else { return nil }
        } else if rect.width < 45 || rect.height < 18 {
            return nil
        }
        guard let edge = edges?.top, !edge.isEmpty else { return rect }
        var start = 0, best = 0..<0
        for i in 0...edge.count {
            if i == edge.count || !edge[i] {
                if i - start > best.count { best = start..<i }
                start = i + 1
            }
        }
        let dx = rect.width / CGFloat(edge.count)
        let width = dx * CGFloat(best.count)
        let minimum: CGFloat = kind.isDetail ? max(10, rect.width * 0.34) : max(40, rect.width * 0.44)
        guard width >= minimum else { return nil }
        return CGRect(x: rect.minX + dx * CGFloat(best.lowerBound), y: rect.minY, width: width, height: rect.height)
    }
    func touches(_ y: CGFloat, right: Bool) -> Bool {
        guard let edges else { return true }
        return edges.solid(right ? edges.right : edges.left, at: (rect.maxY - y) / rect.height)
    }
    func resembles(_ other: Self) -> Bool {
        guard kind == other.kind, colors.count == other.colors.count else { return false }
        guard !colors.isEmpty else { return true }
        var total = 0, changed = 0
        for (a, b) in zip(colors, other.colors) {
            let delta = abs(Int(a) - Int(b))
            total += delta
            if delta > 32 { changed += 1 }
        }
        return total <= colors.count * 7 && changed * 8 <= colors.count
    }
}

package struct ScreenLayout: Sendable {
    package let bounds: CGRect
    package let objects: [VisibleObject]
    package let protected: [CGRect]
    package init(in bounds: CGRect, objects: [VisibleObject], protected: [CGRect]) {
        self.bounds = bounds
        self.objects = objects.filter {
            $0.rect.origin.x.isFinite && $0.rect.origin.y.isFinite && $0.rect.width >= ($0.kind == .separator ? 0.4 : 10)
                && $0.rect.height >= ($0.kind == .separator ? 0.5 : 6)
                && bounds.insetBy(dx: -0.5, dy: -0.5).contains($0.rect)
        }
        self.protected = protected.filter { $0.intersects(bounds) }
    }

    package struct Body: Sendable {
        package let sitting: CGRect?
        package let pointing: CGRect?
        package let fingertip: CGPoint?
        package let waiting: CGRect?
        package init(sitting: CGRect?, pointing: CGRect?, fingertip: CGPoint?, waiting: CGRect? = nil) {
            self.sitting = sitting
            self.pointing = pointing
            self.fingertip = fingertip
            self.waiting = waiting
        }
    }

    package struct Visit: Sendable, Equatable {
        package let support: VisibleObject
        package let subject: VisibleObject?
        package let pivot: CGPoint
        package let contact: CGPoint?
        package let silhouette: CGRect
        package let waiting: CGRect?
        package var envelope: CGRect { waiting.map { silhouette.union($0) } ?? silhouette }
        package let height: CGFloat
        package let flip: Bool
        package let nearPointer: Bool
        package var action: String { contact == nil ? "sit" : "reach" }
        package var focus: VisibleObject { subject ?? support }

        /// Match both surfaces again after an asynchronous decision. A moved
        /// card, replaced image or changed scale invalidates a stale answer.
        package func corresponds(to next: Visit, tolerance: CGFloat = 2.5) -> Bool {
            func close(_ a: CGRect, _ b: CGRect) -> Bool {
                abs(a.midX - b.midX) <= tolerance && abs(a.midY - b.midY) <= tolerance
                    && abs(a.width - b.width) <= tolerance && abs(a.height - b.height) <= tolerance
            }
            return action == next.action && flip == next.flip && support.resembles(next.support)
                && focus.resembles(next.focus) && close(support.rect, next.support.rect)
                && close(focus.rect, next.focus.rect) && pivot.distance(to: next.pivot) <= tolerance
        }
    }

    /// A seat owns the top edge. A reach additionally needs a second surface
    /// touching the actual index finger at a plausible height. Reject space
    /// occupied by words, other controls, the user's pointer or an image.
    package func visits(body: Body, size: CGFloat, screen: CGRect, pointer: CGPoint?) -> [Visit] {
        guard size.isFinite, size >= 20, size <= 420 else { return [] }
        let space = screen.insetBy(dx: 3, dy: 3)
        let items = Array(objects.prefix(48))
        var results = [(Int, Visit)]()
        func propose(
            _ ledge: VisibleObject, _ subject: VisibleObject?, _ pivot: CGPoint, _ contact: CGPoint?,
            _ rect: CGRect, _ h: CGFloat, _ flip: Bool
        ) {
            let front = ledge.rect
            func footprint(_ shape: CGRect) -> CGRect {
                let x = pivot.x + (flip ? -shape.maxX : shape.minX) * h
                return CGRect(x: x, y: pivot.y + shape.minY * h, width: shape.width * h, height: shape.height * h)
            }
            let bodyBox = footprint(rect)
            let margin = max(10, h * 0.18, bodyBox.width * 0.29)
            guard pivot.x >= front.minX + margin, pivot.x <= front.maxX - margin,
                front.maxY == pivot.y, ledge.supports(pivot.x, margin: margin)
            else { return }
            if let subject, let contact, !subject.touches(contact.y, right: flip) { return }
            func clear(_ box: CGRect, reaching: Bool) -> Bool {
                guard box.width > 4, box.height > 4, space.contains(box),
                    ledge.kind == .window || bounds.insetBy(dx: -1, dy: -1).contains(box)
                else { return false }
                let clearance = box.insetBy(dx: 2, dy: 2)
                if protected.contains(where: { $0.intersects(clearance.insetBy(dx: -4, dy: -3)) }) { return false }
                if items.contains(where: {
                    $0 != ledge && !(reaching && $0 == subject) && $0.kind != .window && $0.rect.intersects(clearance)
                }) {
                    return false
                }
                if let pointer, box.insetBy(dx: -8, dy: -8).contains(pointer) { return false }
                return true
            }
            guard clear(bodyBox, reaching: contact != nil) else { return }
            var waiting: CGRect?
            if contact != nil, let shape = body.waiting {
                let rest = footprint(shape)
                if clear(rest, reaching: false) { waiting = rest }
            }
            let interest = (subject ?? ledge).rect
            let near = pointer.map { interest.insetBy(dx: -36, dy: -36).contains($0) } ?? false
            var rank = near ? 42 : 0
            if subject != nil { rank += 68 }
            if subject?.kind == .image { rank += 40 }
            if ledge.kind == .image { rank += 15 }
            if ledge.kind == .window { rank -= 37 }
            if h < size { rank -= 11 }
            let visit = Visit(
                support: ledge, subject: subject, pivot: pivot, contact: contact, silhouette: bodyBox, waiting: waiting,
                height: h, flip: flip, nearPointer: near)
            results.append((rank, visit))
        }
        for ledge in items
        where !ledge.kind.isDetail && ledge.rect.width >= max(46, size * 0.5) {
            let r = ledge.rect
            guard screen.contains(r) || ledge.kind == .window else { continue }
            for h in [size, size * 0.82, size * 0.66] {
                if let rect = body.pointing, let tip = body.fingertip, tip.x > 0, tip.y > 0 {
                    for object in items where object != ledge && (object.kind == .image || object.kind == .button) {
                        let y = r.maxY + tip.y * h
                        guard y > object.rect.minY + 7, y < object.rect.maxY - 7 else { continue }
                        for flip in [true, false] {
                            let point = CGPoint(x: flip ? object.rect.maxX : object.rect.minX, y: y)
                            let pivot = CGPoint(x: point.x + (flip ? tip.x : -tip.x) * h, y: r.maxY)
                            propose(ledge, object, pivot, point, rect, h, flip)
                        }
                    }
                }
                if let rect = body.sitting {
                    for fraction in [0.75, 0.25, 0.5, 0.87, 0.13] {
                        let pivot = CGPoint(x: r.minX + r.width * fraction, y: r.maxY)
                        propose(ledge, nil, pivot, nil, rect, h, pivot.x > bounds.midX)
                    }
                }
            }
        }
        // Keep only one representative per support and subject. The list is
        // also the closed vocabulary offered to the remote classifier.
        var best = [Visit]()
        for (_, candidate) in results.sorted(by: { $0.0 > $1.0 }) {
            if !best.contains(where: { $0.support == candidate.support && $0.subject == candidate.subject }) {
                best.append(candidate)
            }
            if best.count == 8 { break }
        }
        return best
    }
}

/// A first touch, then a short dwell to invite another. Re-entering the
/// object triggers one response. Never store pointer coordinates or paths.
package struct ContactCue: Sendable {
    private var entered: Double?
    package private(set) var began: Double = 0
    package private(set) var held = false
    package init() {}
    package mutating func sample(inside: Bool, age: Double) {
        guard age.isFinite, age >= 0, inside else { entered = nil; held = false; return }
        if entered == nil { entered = age }
        guard let entered, !held, age - entered >= 0.16 else { return }
        if age - began >= 1.05 { began = age }
        held = true
    }
}
