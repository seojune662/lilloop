import CoreGraphics
import Foundation

package extension VisibleObject.Kind {
    var isDetail: Bool {
        switch self {
        case .text, .button, .field, .slider, .icon, .separator: true
        default: false
        }
    }
}

/// A transient shape. There is deliberately no title, value or text content.
package struct ScreenElement: Equatable, Sendable {
    package let kind: VisibleObject.Kind
    package let rect: CGRect
    package init(_ kind: VisibleObject.Kind, _ rect: CGRect) {
        self.kind = kind
        self.rect = rect
    }

    package var usable: Bool {
        guard rect.size.width > 0, rect.size.height > 0, rect.minX.isFinite, rect.maxX.isFinite,
            rect.minY.isFinite, rect.maxY.isFinite
        else { return false }
        switch kind {
        case .text: return rect.width >= 11 && (6...100).contains(rect.height)
        case .separator: return rect.width >= 64 && (0.5...7).contains(rect.height)
        case .icon: return rect.width >= 11 && (10...85).contains(rect.height)
        case .field: return rect.width >= 30 && (12...180).contains(rect.height)
        case .button, .slider: return rect.width >= 10 && (8...125).contains(rect.height)
        default: return rect.width >= 45 && rect.height >= 18
        }
    }

    /// The word painted on a button must not catch a fall from *inside*
    /// the button. Retain the label for inspection and precise targeting.
    func isCaption(in map: Landmarks) -> Bool {
        guard kind == .text else { return false }
        return map.elements.contains {
            ($0.kind == .button || ($0.kind == .field && $0.rect.height < 62))
                && $0.rect.insetBy(dx: -3, dy: -2).contains(rect)
        }
    }

    /// Prefer a real button to its label, and an exact hit to the margin of
    /// an adjacent line. A thin rule has a tiny, forgiving pick area.
    func score(at p: CGPoint) -> CGFloat? {
        let pad: CGFloat = kind == .separator ? 5 : (kind == .icon ? 4 : 2.5)
        guard rect.insetBy(dx: -pad, dy: -pad).contains(p) else { return nil }
        let outside: CGFloat = rect.contains(p) ? 0 : 12
        let priority: CGFloat
        switch kind {
        case .button, .slider: priority = 0
        case .icon: priority = 1
        case .field: priority = 2
        case .text: priority = 4
        default: priority = 6
        }
        return outside + priority + min(1.5, rect.width / 600) + min(1, abs(rect.midY - p.y) / max(1, rect.height))
    }
}

package extension ScreenLayout {
    /// Retain only the geometry needed for physics. No colour samples or
    /// Vision observations leave the analysis stage.
    func landmarks(source: Int32 = 0, number: UInt32? = nil) -> Landmarks {
        var boxes = [CGRect](), elements = [ScreenElement]()
        for object in objects {
            guard let rect = object.platform else { continue }
            if object.kind.isDetail {
                let element = ScreenElement(object.kind, rect)
                if element.usable { elements.append(element) }
            } else {
                boxes.append(rect)
            }
        }
        return Landmarks(window: bounds, boxes: boxes, source: source, number: number, elements: elements,
            uprights: objects.filter { $0.kind == .separator && $0.rect.height > $0.rect.width }.map(\.rect))
    }
}

package extension Landmarks {
    var count: Int { boxes.count + elements.count + uprights.count }
}
