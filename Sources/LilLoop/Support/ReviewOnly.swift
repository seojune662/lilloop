#if DEBUG
import AppKit

extension NSWindow {
    /// Render only this process's own layers. Offscreen cached views skip
    /// the system glass effect. Its real sidebar content is composited on
    /// a neutral material for the developer preview and the example films.
    func renderContents(_ content: NSView) -> NSBitmapImageRep {
        let frameRoot = content.superview
        let view =
            frameRoot?.bounds.size == content.bounds.size && !(self is CompanionPanel)
            ? frameRoot ?? content : content
        view.layoutSubtreeIfNeeded()
        let rect = view.bounds
        guard let rep = view.bitmapImageRepForCachingDisplay(in: rect) else { fatalError("Empty view \(rect)") }
        view.cacheDisplay(in: rect, to: rep)
        guard !(self is CompanionPanel), let source = rep.cgImage else { return rep }
        let scale = CGFloat(rep.pixelsWide) / rect.width
        guard
            let cg = CGContext(
                data: nil, width: rep.pixelsWide, height: rep.pixelsHigh,
                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return rep }
        cg.scaleBy(x: scale, y: scale)
        let light = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) != .darkAqua
        cg.setFillColor(CGColor(gray: light ? 1 : 0.14, alpha: 1))
        cg.fill(rect)
        cg.draw(source, in: rect)
        // cacheDisplay may omit an occluded scroll document after a
        // resize, or the first page a window that is never shown opens on.
        // The page's own backing layers still contain it. The page is the
        // widest scrolling area that is not the sidebar's list.
        if let scroll = content.scrollingPage(), let page = scroll.documentView, let layer = page.layer {
            let area = page.convert(page.bounds, to: nil)
            let shown = scroll.contentView.convert(scroll.contentView.bounds, to: nil)
            cg.saveGState()
            cg.clip(to: area.intersection(shown).intersection(rect))
            cg.setFillColor(CGColor(gray: light ? 1 : 0.14, alpha: 1))
            cg.fill(rect)
            cg.translateBy(x: area.minX, y: page.isFlipped ? area.maxY : area.minY)
            if page.isFlipped { cg.scaleBy(x: 1, y: -1) }
            page.displayIfNeeded()
            layer.render(in: cg)
            cg.restoreGState()
        }
        if #available(macOS 26, *), let bar = content.firstChild(NSGlassEffectView.self),
            let inside = bar.contentView, let layer = inside.layer,
            let list = inside.firstChild(NSOutlineView.self), bar.frame.width < rect.width * 0.45
        {
            let area = inside.convert(inside.bounds, to: nil)
            cg.saveGState()
            cg.setFillColor(CGColor(gray: light ? 1 : 0.14, alpha: 1))
            cg.fill(CGRect(x: 0, y: 0, width: area.maxX, height: area.minY))
            cg.fill(CGRect(x: 0, y: 0, width: area.minX, height: rect.height))
            cg.fill(CGRect(x: 0, y: area.maxY, width: area.maxX, height: rect.height - area.maxY))
            cg.addPath(CGPath(roundedRect: area, cornerWidth: 16, cornerHeight: 16, transform: nil))
            cg.clip()
            cg.setFillColor(CGColor(gray: light ? 0.966 : 0.19, alpha: 1))
            cg.fill(CGRect(x: area.minX, y: area.minY, width: area.width, height: area.height - 40))
            cg.clip(to: CGRect(x: area.minX, y: area.minY, width: area.width, height: area.height - 40))
            cg.saveGState()
            cg.translateBy(x: area.minX, y: area.minY)
            layer.render(in: cg)
            cg.restoreGState()
            if let content = list.layer {
                let listBox = list.convert(list.bounds, to: nil)
                cg.translateBy(x: listBox.minX, y: listBox.maxY)
                cg.scaleBy(x: 1, y: -1)
                content.render(in: cg)
            }
            cg.restoreGState()
        }
        cg.setBlendMode(.destinationOver)
        cg.setFillColor(CGColor(gray: light ? 0.957 : 0.18, alpha: 1))
        cg.fill(rect)
        return NSBitmapImageRep(cgImage: cg.makeImage()!)
    }

    func showForInspection() {
        alphaValue = 0
        ignoresMouseEvents = true
        orderBack(nil)
    }
}
extension NSView {
    fileprivate func firstChild<T: NSView>(_ target: T.Type) -> T? {
        if let result = self as? T { return result }
        for view in subviews { if let found = view.firstChild(target) { return found } }
        return nil
    }
    private func everyChild<T: NSView>(_ target: T.Type) -> [T] {
        ((self as? T).map { [$0] } ?? []) + subviews.flatMap { $0.everyChild(target) }
    }
    /// The window page's scroll view: the widest one holding neither a list
    /// nor text.
    fileprivate func scrollingPage() -> NSScrollView? {
        everyChild(NSScrollView.self)
            .filter { scroll in
                guard let page = scroll.documentView, !scroll.isHidden, scroll.bounds.width > 200 else { return false }
                return !(page is NSTableView) && !(page is NSTextView)
            }
            .max { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height }
    }
}
#endif
