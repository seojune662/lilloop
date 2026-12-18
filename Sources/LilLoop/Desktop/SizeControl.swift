import AppKit
import LoopCore
import SwiftUI

extension Model {
    /// Every way of resizing the desktop figure ends here: inside the range,
    /// in whole steps, and written only when the step changes. A pinch
    /// arrives many times a second and each new size rebuilds the playfield.
    func resize(to value: Double) {
        let range = Preferences.sizes, step = Preferences.sizeStep
        let snapped = (min(range.upperBound, max(range.lowerBound, value)) / step).rounded() * step
        if snapped != prefs.size { set(\Preferences.size, snapped) }
    }
}

/// The size, where the figure is chosen and where it is set up.
struct SizeSlider: View {
    @Environment(Model.self) private var model
    var width: CGFloat = 180
    var body: some View {
        HStack(spacing: 6) {
            Slider(
                value: Binding(get: { model.prefs.size }, set: { model.resize(to: $0) }),
                in: Preferences.sizes, step: Preferences.sizeStep
            )
            .frame(width: width).accessibilityLabel("캐릭터 크기")
            Text("\(Int(model.prefs.size))").monospacedDigit().foregroundStyle(.secondary)
                .frame(width: 30, alignment: .trailing)
        }
    }
}

/// A slider in the figure's own menu, the way the system menus hold volume
/// and brightness. It resizes as it moves, with the menu still open.
@MainActor final class SizeRow: NSView {
    private let slider: NSSlider
    private let readout = NSTextField(labelWithString: "")
    private let change: (Double) -> Double

    /// `change` is given the slider's value and answers with the size in use.
    init(value: Double, change: @escaping (Double) -> Double) {
        self.change = change
        slider = NSSlider(
            value: value, minValue: Preferences.sizes.lowerBound, maxValue: Preferences.sizes.upperBound,
            target: nil, action: nil)
        super.init(frame: NSRect(x: 0, y: 0, width: 250, height: 30))
        let label = NSTextField(labelWithString: "크기")
        label.font = .menuFont(ofSize: 0)
        readout.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        readout.textColor = .secondaryLabelColor
        readout.alignment = .right
        readout.stringValue = "\(Int(value))"
        slider.controlSize = .small
        slider.isContinuous = true
        slider.target = self
        slider.action = #selector(moved)
        slider.setAccessibilityLabel("캐릭터 크기")
        for view in [label, slider, readout] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            // Beside the titles of the other rows, past the checkmark column.
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 22),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            slider.leadingAnchor.constraint(equalTo: label.trailingAnchor, constant: 10),
            slider.centerYAnchor.constraint(equalTo: centerYAnchor),
            readout.leadingAnchor.constraint(equalTo: slider.trailingAnchor, constant: 6),
            readout.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            readout.widthAnchor.constraint(equalToConstant: 28),
            readout.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    @objc private func moved() {
        readout.stringValue = "\(Int(change(slider.doubleValue)))"
    }
}

extension Director {
    /// Two fingers spread or pinched over the figure. The gesture reports a
    /// fraction at a time, so the size it would have reached is kept here
    /// between events and the saved size follows it in steps.
    func magnify(by fraction: CGFloat, phase: NSEvent.Phase) {
        guard model.setup == nil, options.draggable, grip == nil, course == nil else { pinch = nil; return }
        if phase.contains(.began) || pinch == nil { pinch = model.prefs.size }
        let range = Preferences.sizes
        let next = min(range.upperBound, max(range.lowerBound, (pinch ?? model.prefs.size) * (1 + Double(fraction))))
        pinch = next
        model.resize(to: next)
        if phase.contains(.ended) || phase.contains(.cancelled) { pinch = nil }
    }
}
