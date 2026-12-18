#if DEBUG
import AppKit
import PlayKit

/// A known paint inset lets the AX test measure the difference between
/// the frame an app reports and the actual painted edge of its button.
private final class SampleButton: NSButton {
    override var isFlipped: Bool { false }
    init(_ label: String, _ frame: CGRect) {
        super.init(frame: frame)
        title = label
        isBordered = false
        setAccessibilityLabel(label)
        setAccessibilityRole(.button)
        setButtonType(.momentaryChange)
    }
    required init?(coder: NSCoder) { nil }
    override func draw(_ dirtyRect: NSRect) {
        Ink.box(bounds.insetBy(dx: 3, dy: 5), 8, .systemBlue)
        Ink.text(title, bounds.midX, bounds.midY, 14, .white, center: true)
    }
}

@MainActor final class Desk: NSView {
    static let dimensions = CGSize(width: 930, height: 626)
    let stamp: NSButton = SampleButton("확인", CGRect(x: 286, y: 265, width: 166, height: 64))
    let rail = NSSlider(frame: CGRect(x: 218, y: 103, width: 300, height: 39))
    let scroll = NSScrollView(frame: CGRect(x: 606, y: 68, width: 302, height: 400))
    private let list = NSView(frame: CGRect(x: 0, y: 0, width: 302, height: 640))
    init() {
        super.init(frame: CGRect(origin: .zero, size: Self.dimensions))
        for v in [stamp, rail, scroll] { addSubview(v) }
        rail.setAccessibilityRole(.slider)
        rail.doubleValue = 0.34
        rail.setAccessibilityLabel("크기")
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.automaticallyAdjustsContentInsets = false
        scroll.documentView = list
        for i in 0..<8 {
            list.addSubview(
                SampleButton("행 " + String(i + 1), CGRect(x: 0, y: CGFloat(i) * 80, width: 294, height: 80)))
        }
    }
    required init?(coder: NSCoder) { nil }
    func resetScroll(_ amount: CGFloat = 0) {
        list.scroll(CGPoint(x: 0, y: list.bounds.height - scroll.contentView.bounds.height - amount))
    }
    func mark(_ token: Int) -> Mark? {
        guard let window else { return nil }
        func desktop(_ box: CGRect, _ view: NSView) -> CGRect { window.convertToScreen(view.convert(box, to: nil)) }
        let frame = desktop(bounds, self)
        switch token {
        case 0: return Mark(0, .window, rect: frame, clip: frame)
        case 1: return Mark(1, .button, rect: desktop(stamp.bounds.insetBy(dx: 3, dy: 5), stamp), clip: frame)
        case 2:
            guard let cell = rail.cell as? NSSliderCell else { return nil }
            return Mark(2, .thumb, rect: desktop(cell.knobRect(flipped: rail.isFlipped), rail), clip: frame)
        default: return nil
        }
    }
}
#endif
