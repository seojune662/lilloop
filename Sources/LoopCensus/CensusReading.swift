import CensusKit
import CoreGraphics
import Foundation
import LoopCore

/// One window, read the way `Research/ScreenCensus` measured it.
///
/// The straight steps in brightness give every drawn side of every box and
/// every rule. The ink that is left over gives the lines of writing and the
/// small marks. When the app was asked as well, the kinds are known too.
/// Nothing here recognizes a character: rectangles are all that leave.
package struct CensusReading: Sendable, Equatable {
    package struct Tally: Sendable, Equatable {
        /// Closed boxes found in the pixels.
        package var boxes = 0
        /// Drawn lines that are not the side of a box, either direction.
        package var rules = 0
        /// Lines of writing, and the words they were divided into.
        package var lines = 0
        package var words = 0
        /// Ink that is neither a box, a line nor writing.
        package var marks = 0
        /// Elements the app listed.
        package var listed = 0
        package init() {}
    }

    /// The window, in AppKit screen points.
    package let bounds: CGRect
    package private(set) var elements: [ScreenElement] = []
    package private(set) var boxes: [CGRect] = []
    /// Faces of controls an app listed. Nobody settles in front of one.
    package private(set) var buttons: [CGRect] = []
    package private(set) var blocked: [CGRect] = []
    /// Drawn vertical lines. Nothing stands on one; they are kept so that
    /// every side that was found can be shown.
    package private(set) var uprights: [CGRect] = []
    package private(set) var tally = Tally()

    package init(bounds: CGRect) { self.bounds = bounds }

    /// - Parameters:
    ///   - census: rectangles with the origin at the top-left, y downwards.
    ///   - bounds: the same window in AppKit screen points.
    ///   - origin: where the window's top-left corner lies in the census.
    package init(_ census: Census, bounds: CGRect, origin: CGPoint = .zero) {
        self.bounds = bounds
        func place(_ r: CGRect) -> CGRect? {
            guard r.width.isFinite, r.height.isFinite, r.minX.isFinite, r.minY.isFinite else { return nil }
            let flipped = CGRect(
                x: bounds.minX + r.minX - origin.x, y: bounds.maxY - (r.maxY - origin.y), width: r.width,
                height: r.height)
            let inside = flipped.intersection(bounds)
            return inside.isNull || inside.width < 1 || inside.height < 0.4 ? nil : inside
        }
        func add(_ kind: VisibleObject.Kind, _ rect: CGRect) {
            let element = ScreenElement(kind, rect)
            if element.usable { elements.append(element) }
        }
        func shelf(_ rect: CGRect) {
            if rect.width >= 45, rect.height >= 18 { boxes.append(rect) }
        }
        var written = Set<Int>()
        for line in census.lines { written.insert(line.owner) }
        let excluded: Flags = [.covered, .secure, .windowControl, .pictured]

        for (index, item) in census.items.enumerated() {
            let visual = item.flags.contains(.visual)
            switch item.kind {
            case .box: tally.boxes += 1
            case .rule: tally.rules += 1
            case .mark where !written.contains(index): tally.marks += 1
            case .window: break
            default: if !visual { tally.listed += 1 }
            }
            guard item.flags.isDisjoint(with: excluded),
                let rect = place(item.contact)
            else { continue }
            // Where the close, minimize and zoom buttons are drawn. Nothing
            // says that is what they are, so the corner itself is left out.
            if visual, rect.width < 43, rect.height < 50, rect.minX < bounds.minX + 78, rect.maxY > bounds.maxY - 42 {
                continue
            }
            switch item.kind {
            case .button, .toggle, .link, .menu, .tab:
                add(.button, rect)
                buttons.append(rect)
            case .field:
                add(.field, rect)
                blocked.append(rect)
            case .slider, .knob, .progress:
                add(.slider, rect)
                blocked.append(rect)
            case .text, .heading:
                // Its lines stand for it. A block nobody could divide is
                // one foothold when it is no taller than a line or two.
                if !written.contains(index) { add(.text, rect) }
            case .image:
                if visual { break }
                if rect.width < 43, rect.height < 50 { add(.icon, rect) } else { shelf(rect) }
            case .separator, .rule:
                if rect.width >= rect.height { add(.separator, rect) } else { uprights.append(rect) }
            case .box:
                // A label in the middle is a button's. One at the near end
                // of a long box is what a text field looks like.
                var centred = false
                if item.flags.contains(.inscribed) {
                    let box = item.contact.insetBy(dx: -1, dy: -1)
                    var held = CGRect.null
                    for line in census.lines where box.contains(line.rect) { held = held.union(line.rect) }
                    for (other, mark) in census.items.enumerated()
                    where mark.kind == .mark && !written.contains(other) && box.contains(mark.contact) {
                        held = held.union(mark.contact)
                    }
                    centred = !held.isNull && abs(held.midX - box.midX) <= max(3, 0.1 * box.width)
                }
                Self.sort(rect, centred: centred, add: add, shelf: shelf)
            case .group, .toolbar, .table, .row, .cell:
                // A container counts when its edge is really drawn.
                guard item.flags.contains(.snapped) else { break }
                if item.flags.contains(.inscribed) || item.flags.contains(.roleless) {
                    add(.button, rect)
                } else {
                    shelf(rect)
                }
            case .mark:
                if !written.contains(index) { add(.icon, rect) }
            case .window, .scrollbar, .other:
                break
            }
        }
        for line in census.lines {
            tally.lines += 1
            tally.words += line.words.count
            guard census.items.indices.contains(line.owner), let rect = place(line.rect) else { continue }
            let owner = census.items[line.owner]
            guard owner.flags.isDisjoint(with: excluded) else { continue }
            // The three title-bar dots can be grouped into a single line
            // of ink. Apply the same corner exclusion as DetailDetector,
            // without obscuring a window title or an app-provided label.
            if owner.flags.contains(.visual), rect.maxX < bounds.minX + 83,
                rect.maxY > bounds.maxY - 39, rect.height <= 19
            { continue }
            add(.text, rect)
        }
        // A border a couple of points wide is found twice, once along
        // each side of the stroke. The outer one is the box.
        func lining(_ inner: CGRect, of outer: CGRect) -> Bool {
            inner != outer && outer.insetBy(dx: -0.5, dy: -0.5).contains(inner) && inner.minX - outer.minX <= 4.5
                && outer.maxX - inner.maxX <= 4.5 && inner.minY - outer.minY <= 4.5 && outer.maxY - inner.maxY <= 4.5
        }
        let faces = boxes + elements.filter { $0.kind != .text && $0.kind != .separator }.map(\.rect)
        elements.removeAll { item in
            item.kind != .text && item.kind != .separator && faces.contains { lining(item.rect, of: $0) }
        }
        boxes.removeAll { box in faces.contains { lining(box, of: $0) } }
    }

    /// A drawn box says nothing about what it is. One with a label in the
    /// middle looks like a button. For the rest the size decides, by the
    /// same limits the contrast detector uses.
    private static func sort(
        _ rect: CGRect, centred: Bool, add: (VisibleObject.Kind, CGRect) -> Void, shelf: (CGRect) -> Void
    ) {
        if centred, rect.height <= 78 {
            add(.button, rect)
        } else if rect.width <= 40, rect.height <= 40, rect.width <= 1.8 * rect.height, rect.height <= 1.8 * rect.width {
            // A check box, a dot, a swatch: a small thing with nothing
            // written in the middle of it.
            add(.icon, rect)
        } else if rect.height <= 78, rect.width > rect.height * (rect.height > 36 ? 11 : 8) {
            add(.field, rect)
        } else if rect.height <= 52 {
            add(.button, rect)
        } else {
            shelf(rect)
        }
    }
}

extension CensusReading {
    /// A reading from a picture of the window alone, with no app to ask.
    ///
    /// - Parameters:
    ///   - image: the window, at any scale. It is turned into brightness,
    ///     measured and dropped.
    ///   - bounds: its frame in AppKit screen points.
    ///   - regions: the parts no window in front hides, relative to the
    ///     window's bottom-left corner. Nil when all of it shows. What is
    ///     hidden is blanked before anything is measured.
    package static func pixels(_ image: CGImage, bounds: CGRect, visible regions: [CGRect]? = nil) -> CensusReading? {
        let local = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height)
        guard bounds.width >= 60, bounds.height >= 38, bounds.width <= 16384, bounds.height <= 16384,
            var raster = Raster(image, frame: local)
        else { return nil }
        var census = Census(window: local)
        if let regions {
            let seen = regions.map {
                CGRect(x: $0.minX, y: bounds.height - $0.maxY, width: $0.width, height: $0.height)
            }
            let hidden = ScreenCensus.exposed(local, under: seen).filter { $0.width > 0.5 && $0.height > 0.5 }
            census.covers = hidden
            raster.blank(hidden)
        }
        return read(&census, raster: raster, bounds: bounds, origin: .zero)
    }

    /// The same for a raster that is already at hand, and for a census the
    /// app has already filled in. With `listed` the frames the app gave are
    /// moved onto the edges that are drawn; without it everything comes
    /// from the pixels.
    package static func read(
        _ census: inout Census, raster: Raster, bounds: CGRect, origin: CGPoint, listed: Bool = false
    ) -> CensusReading {
        let segments = Edges.segments(in: raster)
        let activity = CensusKit.Activity.measure(raster)
        if listed {
            Fusion.fuse(&census, raster: raster, segments: segments, activity: activity)
        } else {
            _ = Fusion.visualOnly(&census, raster: raster, segments: segments, activity: activity)
        }
        return CensusReading(census, bounds: bounds, origin: origin)
    }
}

extension CensusReading {
    /// A tree or a railing inside a photograph can look exactly like a
    /// stack of tiny UI outlines in the luminance pass. Keep the photo's
    /// measured rim and any independently detected overlays on top of it.
    /// Filter before the cap on the number of elements per window so
    /// the remaining controls do not get crowded out by texture.
    package func landmarks(joining layout: ScreenLayout, source: Int32 = 0, number: UInt32? = nil) -> Landmarks {
        let base = layout.landmarks(source: source, number: number)
        let pictures = layout.objects.compactMap { $0.kind == .image ? $0.rect : nil }
        guard !pictures.isEmpty, tally.listed == 0 else { return landmarks(joining: base) }
        func isTexture(_ rect: CGRect) -> Bool {
            pictures.contains { picture in
                picture.insetBy(dx: -2, dy: -2).contains(rect)
                    && rect.width * rect.height < 0.8 * picture.width * picture.height
            }
        }
        var ink = self
        ink.elements.removeAll { isTexture($0.rect) }
        ink.boxes.removeAll(where: isTexture)
        return ink.landmarks(joining: base)
    }
}

extension Raster {
    /// Replace what must not be looked at with a flat grey.
    mutating func blank(_ areas: [CGRect]) {
        for area in areas {
            let x0 = max(0, Int(((area.minX - origin.x) * scale).rounded(.down)))
            let y0 = max(0, Int(((area.minY - origin.y) * scale).rounded(.down)))
            let x1 = min(width, Int(((area.maxX - origin.x) * scale).rounded(.up)))
            let y1 = min(height, Int(((area.maxY - origin.y) * scale).rounded(.up)))
            guard x1 > x0, y1 > y0 else { continue }
            for y in y0..<y1 {
                for x in (y * width + x0)..<(y * width + x1) { luma[x] = 128 }
            }
        }
    }
}
