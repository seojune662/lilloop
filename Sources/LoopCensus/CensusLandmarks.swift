import CoreGraphics
import Foundation
import LoopCore

extension CensusReading {
    /// The most of each that one window hands to the play field. A page of
    /// small print would otherwise turn into a thousand footholds.
    package static let most = (elements: 420, boxes: 140, uprights: 96)

    /// The geometry the play field stands on.
    ///
    /// With `base`, what the contrast detector found and this reading did
    /// not is kept: filled shapes with no straight side, photographs, text
    /// on a picture. Where both found the same thing the measured edge is
    /// used, because it was taken at the full resolution of the display.
    package func landmarks(joining base: Landmarks? = nil, source: Int32 = 0, number: UInt32? = nil) -> Landmarks {
        var elements = self.elements, boxes = self.boxes
        if let base {
            // What a thing is, the contrast detector has more to go on:
            // colour, fill and shape, where a measured outline has only
            // its size. Where both found it, its word for it is kept and
            // the measured edge with it.
            let named = base.elements.filter { $0.kind != .text && $0.kind != .separator }
            var plain = [CGRect]()
            elements = elements.compactMap { item in
                if item.kind == .text {
                    // The knob of a switch and the arrows of a stepper are
                    // measured like a line of writing as tall as the
                    // control. A caption leaves room above and below it.
                    let control = named.contains { twin in
                        [.button, .slider, .icon, .field].contains(twin.kind) && item.rect.height >= 0.8 * twin.rect.height
                            && Self.area(twin.rect.intersection(item.rect)) >= 0.6 * Self.area(item.rect)
                    }
                    return control ? nil : item
                }
                guard item.kind != .separator else { return item }
                if let twin = named.first(where: { Self.same($0.rect, item.rect) }) {
                    let renamed = ScreenElement(twin.kind, item.rect)
                    return twin.kind == item.kind ? item : (renamed.usable ? renamed : twin)
                }
                if base.boxes.contains(where: { Self.same($0, item.rect) }), item.rect.width >= 45, item.rect.height >= 18 {
                    plain.append(item.rect)
                    return nil
                }
                return item
            }
            boxes = boxes.filter { box in
                guard let twin = named.first(where: { Self.same($0.rect, box) }) else { return true }
                let renamed = ScreenElement(twin.kind, box)
                elements.append(renamed.usable ? renamed : twin)
                return false
            }
            boxes += plain
            let surfaces = boxes + elements.filter { $0.kind != .text && $0.kind != .separator }.map(\.rect)
            let rules = elements.filter { $0.kind == .separator }.map(\.rect)
            let regions = base.elements.filter { $0.kind == .text }.map(\.rect)
            var loose = [ScreenElement]()
            // Ink left over beside a line (a check box, a bullet, an icon)
            // is measured as part of it. The other detector knows what
            // writing looks like: where it ends the line a glyph or so
            // short of the ink, that much is not writing. Smaller
            // differences are its own padding, and the ink is kept.
            for index in elements.indices where elements[index].kind == .text {
                let line = elements[index].rect
                let partners = regions.filter { Self.sameLine($0, line) }
                guard partners.count == 1, let region = partners.first,
                    elements.filter({ $0.kind == .text && Self.sameLine(region, $0.rect) }).count == 1
                else { continue }
                let glyph = 7...(2.2 * line.height + 8)
                let low = glyph.contains(region.minX - line.minX) ? region.minX : line.minX
                let high = glyph.contains(line.maxX - region.maxX) ? region.maxX : line.maxX
                if high - low >= 11, high - low < line.width {
                    elements[index] = ScreenElement(
                        .text, CGRect(x: low, y: line.minY, width: high - low, height: line.height))
                    // What was cut off is still there: a radio button, a
                    // check box. It is about as wide as the line is tall.
                    for (near, cut) in [(line.minX, low - line.minX), (line.maxX, line.maxX - high)] where cut > 0 {
                        let wide = min(cut - 3, line.height)
                        let mark = ScreenElement(
                            .icon,
                            CGRect(
                                x: near == line.minX ? near : near - wide, y: line.minY, width: wide,
                                height: line.height))
                        if mark.usable, !surfaces.contains(where: { Self.same($0, mark.rect) || $0.contains(mark.rect) }) {
                            loose.append(mark)
                        }
                    }
                }
            }
            // A wide gap in a line makes two of it here. Where the other
            // detector read one line across the gap, it is one.
            for region in regions {
                let parts = elements.indices.filter { index in
                    let r = elements[index].rect
                    guard elements[index].kind == .text, region.height <= 1.7 * r.height else { return false }
                    let tall = min(r.maxY, region.maxY) - max(r.minY, region.minY)
                    let wide = min(r.maxX, region.maxX) - max(r.minX, region.minX)
                    return tall >= 0.5 * r.height && wide >= 0.6 * r.width
                }
                guard parts.count >= 2 else { continue }
                let rects = parts.map { elements[$0].rect }.sorted { $0.minX < $1.minX }
                let height = rects.map(\.height).max() ?? 0
                let together = zip(rects, rects.dropFirst()).allSatisfy { $1.minX - $0.maxX <= 3 * height }
                guard together else { continue }
                let whole = rects.dropFirst().reduce(rects[0]) { $0.union($1) }
                elements[parts[0]] = ScreenElement(.text, whole)
                for index in parts.dropFirst().sorted(by: >) { elements.remove(at: index) }
            }
            let writing = elements.filter { $0.kind == .text }.map(\.rect)
            for old in base.elements {
                if old.kind == .icon, max(old.rect.width, old.rect.height) <= 48,
                    let index = elements.firstIndex(where: {
                        $0.kind == .icon && Self.sameRoundIcon($0.rect, old.rect)
                    })
                {
                    elements[index] = ScreenElement(.icon, elements[index].rect.union(old.rect))
                    continue
                }
                switch old.kind {
                case .text:
                    if Self.written(old.rect, in: writing) { continue }
                case .separator:
                    if rules.contains(where: { Self.sameRule($0, old.rect) }) { continue }
                    // One side of a box that was found whole is not a line of its own.
                    if surfaces.contains(where: { Self.side(old.rect, of: $0) }) { continue }
                default:
                    if surfaces.contains(where: { Self.same($0, old.rect) }) { continue }
                }
                elements.append(old)
            }
            for old in base.boxes where !surfaces.contains(where: { Self.same($0, old) }) { boxes.append(old) }
            for mark in loose {
                let taken = elements.contains { $0.kind != .text && $0.kind != .separator && $0.rect.intersects(mark.rect) }
                if !taken { elements.append(mark) }
            }
        }
        // One side of a box that was found whole is not a line of its
        // own, whichever of the two found the box and whichever the line.
        let whole = boxes + elements.filter { $0.kind != .text && $0.kind != .separator }.map(\.rect)
        // A completed task often has a line through its caption. Do not
        // place a second landing halfway down the row on that stroke.
        let labels = elements.filter { $0.kind == .text }.map(\.rect)
        elements.removeAll { item in
            guard item.kind == .separator else { return false }
            let line = item.rect
            if whole.contains(where: { Self.side(line, of: $0) }) { return true }
            return labels.contains { label in
                abs(label.midY - line.midY) <= label.height * 0.24 && line.height < label.height * 0.28
                    && line.minX >= label.minX - 2 && line.maxX <= label.maxX + 2
            }
        }
        // Nor is a band across a control: the lit half of a switch, the
        // stroke through a small button. Nobody stands halfway down one.
        let controls = elements.filter {
            [.button, .field, .slider, .icon].contains($0.kind) && $0.rect.height <= 34
        }.map(\.rect)
        elements.removeAll { item in
            item.kind != .text && item.kind != .separator && controls.contains { Self.band(item.rect, of: $0) }
        }
        boxes.removeAll { box in controls.contains { Self.band(box, of: $0) } }
        // The glyph drawn on a button is the button's, as its caption is.
        let faces = elements.filter { $0.kind == .button || ($0.kind == .field && $0.rect.height < 62) }.map(\.rect)
        // Of a pill only the flat middle is found, and what is written in
        // it may begin under the round end. It is the caption all the
        // same: the part of it that lies in the pill stands for it.
        for index in elements.indices where elements[index].kind == .text {
            let line = elements[index].rect
            guard !faces.contains(where: { $0.insetBy(dx: -3, dy: -2).contains(line) }),
                let face = faces.first(where: { face in
                    let wide = min(line.maxX, face.maxX) - max(line.minX, face.minX)
                    return line.minY >= face.minY - 2 && line.maxY <= face.maxY + 2 && wide >= 0.6 * line.width
                        && face.minX - line.minX <= face.height && line.maxX - face.maxX <= face.height
                })
            else { continue }
            let kept = line.intersection(face.insetBy(dx: -3, dy: -2))
            if !kept.isNull, kept.width >= 11 { elements[index] = ScreenElement(.text, kept) }
        }
        elements.removeAll { item in
            item.kind == .icon
                && faces.contains { $0.insetBy(dx: -3, dy: -2).contains(item.rect) && $0.width > item.rect.width + 4 }
        }
        var dividers = (base?.uprights ?? []) + uprights
        if dividers.count > Self.most.uprights {
            dividers = Array(dividers.sorted { $0.height > $1.height }.prefix(Self.most.uprights))
        }
        return Landmarks(
            window: base?.window ?? bounds, buttons: (base?.buttons ?? []) + buttons,
            boxes: Array(boxes.prefix(Self.most.boxes)), blocked: (base?.blocked ?? []) + blocked,
            source: base?.source ?? source, number: base?.number ?? number, covers: base?.covers ?? [],
            elements: Array(elements.prefix(Self.most.elements)), uprights: dividers)
    }

    private static func area(_ r: CGRect) -> CGFloat { r.isNull ? 0 : r.width * r.height }

    // On a circular icon the contrast pass sees the narrow, flat top.
    // The outline can recover the diameter but miss a few points above
    // the centre. One shared silhouette gives both the width and the top.
    private static func sameRoundIcon(_ a: CGRect, _ b: CGRect) -> Bool {
        guard a.intersects(b), min(a.width, b.width) < 0.78 * max(a.width, b.width) else { return false }
        let whole = a.union(b)
        guard max(whole.width, whole.height) <= 48,
            abs(whole.width - whole.height) <= whole.width * 0.18,
            abs(a.midX - b.midX) <= 0.16 * whole.width, abs(a.midY - b.midY) <= 0.16 * whole.height,
            min(a.height, b.height) >= 0.7 * whole.height
        else { return false }
        return area(a.intersection(b)) >= 0.75 * min(area(a), area(b))
    }

    /// Two findings of one box: most of either lies in the other, or the
    /// tops coincide from end to end.
    static func same(_ a: CGRect, _ b: CGRect) -> Bool {
        let shared = a.intersection(b)
        guard !shared.isNull else { return false }
        // Two outlines of one small drawing differ more than two of a box.
        let small = max(a.width, a.height, b.width, b.height) < 50
        if area(shared) >= (small ? 0.6 : 0.72) * max(area(a), area(b)) { return true }
        // Of a round one, the other detector keeps the flat middle of the
        // top: the same height, a narrower stretch of it.
        if small, abs(a.maxY - b.maxY) <= 2.5, abs(a.minY - b.minY) <= 2.5 {
            let inner = a.width < b.width ? a : b, outer = a.width < b.width ? b : a
            if inner.minX >= outer.minX - 1.5, inner.maxX <= outer.maxX + 1.5, inner.width >= 0.4 * outer.width { return true }
        }
        return abs(a.maxY - b.maxY) <= 3 && abs(a.minX - b.minX) <= 4 && abs(a.maxX - b.maxX) <= 4
            && abs(a.minY - b.minY) <= max(6, 0.3 * max(a.height, b.height))
    }

    /// A slice of a control from one side of it to the other.
    static func band(_ r: CGRect, of face: CGRect) -> Bool {
        r.height < face.height - 2.5 && abs(r.minX - face.minX) <= 2.5 && abs(r.maxX - face.maxX) <= 2.5
            && r.minY >= face.minY - 2 && r.maxY <= face.maxY + 2
    }

    /// Two findings of one line of writing.
    static func sameLine(_ a: CGRect, _ b: CGRect) -> Bool {
        let tall = min(a.maxY, b.maxY) - max(a.minY, b.minY)
        let wide = min(a.maxX, b.maxX) - max(a.minX, b.minX)
        return tall >= 0.5 * min(a.height, b.height) && wide >= 0.5 * min(a.width, b.width)
    }

    static func sameRule(_ a: CGRect, _ b: CGRect) -> Bool {
        let shared = min(a.maxX, b.maxX) - max(a.minX, b.minX)
        return abs(a.midY - b.midY) <= 2.5 && shared >= 0.6 * min(a.width, b.width)
    }

    /// A hairline that runs along the top or the bottom of a box.
    static func side(_ rule: CGRect, of box: CGRect) -> Bool {
        let shared = min(rule.maxX, box.maxX) - max(rule.minX, box.minX)
        guard shared >= 0.8 * rule.width, rule.width >= 0.7 * box.width else { return false }
        return abs(rule.midY - box.maxY) <= 2.5 || abs(rule.midY - box.minY) <= 2.5
    }

    /// Whether lines already found account for most of this stretch of
    /// writing. One wide region often spans what was measured as several
    /// lines or columns.
    static func written(_ rect: CGRect, in lines: [CGRect]) -> Bool {
        var covered: CGFloat = 0
        for line in lines {
            let tall = min(line.maxY, rect.maxY) - max(line.minY, rect.minY)
            let wide = min(line.maxX, rect.maxX) - max(line.minX, rect.minX)
            guard tall >= 0.5 * min(line.height, rect.height), wide > 0 else { continue }
            covered += wide * tall
        }
        return covered >= 0.5 * area(rect)
    }
}
