import AppKit
import SwiftUI
import LoopCore
import LoopArt

// The interface uses the system font, semantic colours, the user's accent
// colour and standard controls, so it follows light and dark appearance,
// increased contrast and each macOS release without its own theme.

extension Habit {
    var symbol: String {
        switch self {
        case .study: "book.closed.fill"
        case .exercise: "figure.walk"
        case .work: "hammer.fill"
        case .kindness: "person.2.fill"
        case .rest: "leaf.fill"
        case .dream: "flag.fill"
        }
    }
    var tint: Color {
        switch self {
        case .study: .blue
        case .exercise: .green
        case .work: .orange
        case .kindness: .pink
        case .rest: .teal
        case .dream: .purple
        }
    }
}

extension ActivityKind {
    var hue: Color {
        switch self {
        case .focus: .blue
        case .rest: .green
        case .leisure: .orange
        case .neutral: .gray
        }
    }
}

extension Felt {
    /// Desktop reactions are drawn as system symbols instead of toy artwork.
    var glyph: (symbol: String, color: NSColor) {
        switch self {
        case .heart: ("heart.fill", .systemPink)
        case .sprout: ("leaf.fill", .systemGreen)
        case .star: ("sparkle", .systemYellow)
        case .book: ("book.closed.fill", .systemBlue)
        case .shoe: ("figure.walk", .systemGreen)
        case .tomato: ("hammer.fill", .systemOrange)
        case .bunny: ("moon.zzz.fill", .systemIndigo)
        case .ball: ("circle.fill", .systemOrange)
        case .chat: ("ellipsis.bubble.fill", .systemGray)
        }
    }
}

extension Habit {
    var felt: Felt {
        switch self {
        case .study: .book
        case .exercise: .shoe
        case .work: .tomato
        case .kindness: .heart
        case .rest: .sprout
        case .dream: .star
        }
    }
}

enum Format {
    static func duration(_ seconds: Double) -> String {
        let value = Int(max(0, seconds))
        if value == 0 { return "0분" }
        if value < 60 { return "\(value)초" }
        if value < 3600 { return "\(value / 60)분" }
        let spare = value / 60 % 60
        return "\(value / 3600)시간" + (spare == 0 ? "" : " \(spare)분")
    }
    static func countdown(_ seconds: Double) -> String {
        let value = max(0, Int(ceil(seconds)))
        return String(format: "%02d:%02d", value / 60, value % 60)
    }
    static func until(_ date: Date, now: Date) -> String {
        let diff = max(0, date.timeIntervalSince(now))
        return interval(diff)
    }

    static func interval(_ diff: TimeInterval) -> String {
        if diff >= 365.2425 * 86400 {
            let total = Int((diff / 31_556_952 * 12).rounded())
            let months = total % 12
            return "\(total/12)년" + (months == 0 ? "" : " \(months)개월")
        }
        if diff >= 86400 { return "\(Int(ceil(diff/86400)))일" }
        if diff >= 3600 { return "\(Int(ceil(diff/3600)))시간" }
        return "\(max(1, Int(ceil(diff/60))))분"
    }

    static func milestone(_ year: Int, at pace: Pace) -> String {
        let seconds = pace.interval(to: Double(year))
        if pace == .real { return interval(seconds) }
        let minutes = Int((seconds / 60).rounded())
        let days = minutes / 1440, hours = minutes / 60 % 24
        return [
            days > 0 ? "\(days)일" : nil, hours > 0 ? "\(hours)시간" : nil,
            minutes % 60 > 0 ? "\(minutes%60)분" : nil,
        ].compactMap { $0 }.joined(separator: " ")
    }
}

private struct AppearanceKey: EnvironmentKey {
    static let defaultValue: Look = .classic
}
extension EnvironmentValues {
    var loopLook: Look {
        get { self[AppearanceKey.self] }
        set { self[AppearanceKey.self] = newValue }
    }
}

struct Photo: View {
    @Environment(\.loopLook) private var defaultLook
    let art: ArtFrame
    var fill = false
    let look: Look?
    let personal: CGImage?
    init(_ art: ArtFrame, fill: Bool = false, look: Look? = nil, personal: CGImage? = nil) {
        self.art = art; self.fill = fill; self.look = look; self.personal = personal
    }
    var body: some View {
        Image(decorative: personal ?? Images.get(art, look: look ?? defaultLook), scale: 1)
            .resizable().interpolation(.high)
            .aspectRatio(contentMode: fill ? .fill : .fit)
            .accessibilityHidden(true)
    }
}

/// A soft contact shadow. The radial falloff also renders without a
/// compositing filter, so an offscreen review looks the same.
struct GroundShadow: View {
    var width: CGFloat
    var seated: Bool
    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            Rectangle().fill(
                RadialGradient(
                    colors: [Color.black.opacity(0.26), Color.black.opacity(0)],
                    center: .center, startRadius: w * 0.03, endRadius: w / 2)
            )
            .frame(width: w, height: w).scaleEffect(x: 1, y: h / w)
            .position(x: w / 2, y: h / 2)
        }
        .frame(width: width * 1.25, height: seated ? 26 : 16)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// White glyph on a tinted tile, as in System Settings.
struct SymbolBadge: View {
    let symbol: String
    var tint: Color = .accentColor
    var size: CGFloat = 22
    init(_ symbol: String, tint: Color = .accentColor, size: CGFloat = 22) {
        self.symbol = symbol; self.tint = tint; self.size = size
    }
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
            .fill(tint.gradient)
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: symbol).font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundStyle(.white)
            )
            .accessibilityHidden(true)
    }
}

struct IconButton: View {
    let symbol: String
    let label: String
    let action: () -> Void
    init(_ symbol: String, _ label: String, action: @escaping () -> Void) {
        self.symbol = symbol; self.label = label; self.action = action
    }
    var body: some View {
        Button(action: action) { Image(systemName: symbol) }
            .buttonStyle(.borderless).help(label).accessibilityLabel(label)
    }
}

struct StatusTag: View {
    let text: String
    var tint: Color = .secondary
    var symbol: String? = nil
    init(_ text: String, tint: Color = .secondary, symbol: String? = nil) {
        self.text = text; self.tint = tint; self.symbol = symbol
    }
    var body: some View {
        HStack(spacing: 3) {
            if let symbol { Image(systemName: symbol) }
            Text(text)
        }
        .font(.caption.weight(.medium)).foregroundStyle(tint)
        .padding(.horizontal, 7).padding(.vertical, 2.5)
        .background(tint.opacity(0.14), in: Capsule()).fixedSize()
    }
}

struct StatBar: View {
    let title: String
    let value: Int
    var tint: Color = .accentColor
    var body: some View {
        HStack(spacing: 10) {
            Text(title).frame(width: 46, alignment: .leading)
            ProgressView(value: Double(min(100, max(0, value))), total: 100).tint(tint)
            Text("\(value)").monospacedDigit().foregroundStyle(.secondary)
                .frame(width: 28, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title).accessibilityValue("100점 중 \(value)점")
    }
}

/// A choice in a grid: neutral well, accent ring when selected.
struct ChoiceTile<Label: View>: View {
    let selected: Bool
    var radius: CGFloat = 10
    let action: () -> Void
    @ViewBuilder var label: Label
    @State private var over = false
    var body: some View {
        Button(action: action) {
            label
                .background(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(selected ? Color.accentColor.opacity(0.13) : Color.primary.opacity(over ? 0.08 : 0.045))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(selected ? Color.accentColor : Color.clear, lineWidth: 2)
                )
                .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
        .buttonStyle(.plain).onHover { over = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A row that highlights like a menu item. Used by the menu bar panel.
struct MenuRowStyle: ButtonStyle {
    @State private var over = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 8).frame(height: 24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(over && enabled ? Color.white : Color.primary)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(over && enabled ? Color.accentColor : Color.clear)
            )
            .opacity(enabled ? 1 : 0.4)
            .contentShape(Rectangle())
            .onHover { over = $0 }
    }
}

struct Toast: View {
    let text: String
    var body: some View {
        Text(text).font(.callout.weight(.medium)).multilineTextAlignment(.center)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.1)))
            .shadow(color: .black.opacity(0.14), radius: 9, y: 3)
    }
}

extension View {
    /// The system group box, which is also a ledge the companion can sit on
    /// while this window is in front.
    func card(_ inset: CGFloat = 4) -> some View {
        GroupBox {
            self.padding(inset).frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .background(LedgeMark())
    }
    func hint() -> some View {
        font(.callout).foregroundStyle(.secondary)
    }
    func caption() -> some View {
        font(.subheadline).foregroundStyle(.secondary)
    }
}

/// Section title with an optional trailing accessory.
struct SectionTitle<Trailing: View>: View {
    let title: String
    var detail: String? = nil
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title).font(.headline)
            if let detail { Text(detail).font(.headline).foregroundStyle(.secondary).monospacedDigit() }
            Spacer(minLength: 8)
            trailing
        }
    }
}
extension SectionTitle where Trailing == EmptyView {
    init(_ title: String, detail: String? = nil) {
        self.title = title; self.detail = detail; self.trailing = EmptyView()
    }
}

struct EmptyNote: View {
    let symbol: String
    let title: String
    let text: String
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 26)).foregroundStyle(.tertiary)
            Text(title).font(.headline)
            Text(text).hint().multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 26)
    }
}

/// Title, content and a trailing row of buttons, like a standard sheet.
struct SheetFrame<Content: View, Actions: View>: View {
    let title: String
    var width: CGFloat = 440
    @ViewBuilder let content: Content
    @ViewBuilder let actions: Actions
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.title3.weight(.semibold))
                .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 14)
            VStack(alignment: .leading, spacing: 14) { content }
                .padding(.horizontal, 20)
            HStack(spacing: 8) { actions }
                .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 18)
        }
        .frame(width: width)
    }
}
