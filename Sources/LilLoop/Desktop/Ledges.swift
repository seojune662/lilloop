import SwiftUI
import LoopCore

/// Live geometry for our own cards. The user can try an actual drop before
/// deciding whether to grant any external app an Accessibility permission.
struct LedgeMark: NSViewRepresentable {
    final class Marker: NSView {
        static let active = NSHashTable<Marker>.weakObjects()
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil { Self.active.add(self) } else { Self.active.remove(self) }
        }
    }
    func makeNSView(context: Context) -> Marker { Marker() }
    func updateNSView(_ nsView: Marker, context: Context) {}
    @MainActor static func map(window: NSWindow, gear: CGRect?) -> Landmarks? {
        guard window.isVisible, !window.isMiniaturized, window.attachedSheet == nil,
            let root = window.contentView
        else { return nil }
        let rect = window.convertToScreen(root.convert(root.bounds, to: nil))
        let boxes = Marker.active.allObjects.compactMap { view -> CGRect? in
            guard view.window === window, !view.isHiddenOrHasHiddenAncestor else { return nil }
            // In a layer-hosted SwiftUI stack the visibleRect can extend to
            // the whole scroll viewport. Intersect it with this card.
            let clipped = view.bounds.intersection(view.visibleRect)
            guard !clipped.isNull, clipped.width >= 45, clipped.height >= 18 else { return nil }
            let r = window.convertToScreen(view.convert(clipped, to: nil))
            let raw = window.convertToScreen(view.convert(view.bounds, to: nil))
            guard r.maxY >= raw.maxY - 1 else { return nil }
            return rect.insetBy(dx: -1, dy: -1).contains(r) ? r : nil
        }.sorted { $0.maxY == $1.maxY ? $0.minX < $1.minX : $0.maxY < $1.maxY }
        return Landmarks(
            window: rect, buttons: [gear].compactMap { $0 },
            boxes: boxes.enumerated().filter { !boxes[..<$0.offset].contains($0.element) }.map(\.element),
            source: ProcessInfo.processInfo.processIdentifier, number: UInt32(exactly: window.windowNumber))
    }
}
