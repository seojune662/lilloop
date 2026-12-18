import SwiftUI
import LoopCore
import LoopArt

struct Root: View {
    @Environment(Model.self) private var model
    var body: some View {
        @Bindable var binding = model
        Group {
            if let setup = model.setup {
                FirstMeeting(mode: setup, game: model.game, now: model.now, photos: model.photos)
            } else {
                Browser()
            }
        }
        .environment(\.loopLook, model.look)
        .overlay(alignment: .bottom) {
            if let info = model.lastSaveError ?? model.message {
                Toast(text: info).padding(.bottom, 18)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .allowsHitTesting(false)
            }
        }
        .animation(.easeOut(duration: 0.2), value: model.message)
        .sheet(item: $binding.sheet) { sheet in
            SheetRouter(sheet: sheet).environment(model).environment(\.locale, Locale(identifier: "ko_KR"))
                .environment(\.loopLook, model.look)
        }
    }
}

/// Source list on the left, the selected page on the right. The window title
/// and toolbar follow the page.
private struct Browser: View {
    @Environment(Model.self) private var model
    var body: some View {
        NavigationSplitView {
            Sidebar().navigationSplitViewColumnWidth(min: 176, ideal: 196, max: 240)
        } detail: {
            Group {
                switch model.page {
                case .home: Home()
                case .goals: GoalsPage()
                case .album: Timeline()
                case .activity: ActivityPage()
                case .store: StorePage()
                case .settings: SettingsPage()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .navigationTitle(model.page.rawValue)
        }
    }
}

private struct Sidebar: View {
    @Environment(Model.self) private var model
    var body: some View {
        let open = model.goals.filter { !$0.isDone(model.today) }.count
        List(selection: Binding<Page?>(get: { model.page }, set: { if let page = $0 { model.page = page } })) {
            ForEach(Page.shown) { page in
                Label(page.rawValue, systemImage: page.icon).tag(page)
                    .badge(page == .goals ? open : 0)
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .top, spacing: 0) {
            Button {
                model.sheet = .rename
            } label: {
                HStack(spacing: 10) {
                    Avatar(size: 36).background(Anchor(model: model))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(model.name).font(.headline).lineLimit(1)
                        Text(model.kind).caption().lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14).padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).help("이름 변경")
        }
    }
}

/// The current character in a small circle: the head of the person's
/// portrait, or the whole of any other figure.
struct Avatar: View {
    @Environment(Model.self) private var model
    @Environment(\.loopLook) private var look
    var size: CGFloat = 36
    var body: some View {
        if model.actor == .original {
            portrait
        } else {
            ActorPicture(actor: model.actor, pixels: 144, kit: model.prefs.uniform(for: model.actor))
                .padding(size * 0.12)
                .frame(width: size, height: size)
                .background(Color.primary.opacity(0.07))
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.12)))
                .accessibilityHidden(true)
        }
    }
    private var portrait: some View {
        let stage = model.stage
        let image = model.photos.pictures[stage]?.image ?? Images.get(.portrait(stage.rawValue), look: look)
        let aspect = CGFloat(image.width) / CGFloat(max(1, image.height))
        let width = size * (stage == .baby ? 1.5 : 1.9)
        return Image(decorative: image, scale: 1).resizable().interpolation(.high)
            .frame(width: width, height: width / aspect)
            .offset(y: size * 0.1)
            .frame(width: size, height: size, alignment: .top)
            .background(Color.primary.opacity(0.07))
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(Color.primary.opacity(0.12)))
            .accessibilityHidden(true)
    }
}

/// The sidebar portrait is a safe, first-party target for trying the reach
/// gesture without permission. Its position comes from our own view hierarchy.
private struct Anchor: NSViewRepresentable {
    let model: Model
    final class FrameView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
    func makeNSView(context: Context) -> FrameView {
        let marker = FrameView()
        model.previewAnchor = { [weak marker] in
            guard let marker, let window = marker.window, window.isVisible, !window.isMiniaturized else { return nil }
            return window.convertToScreen(marker.convert(marker.bounds, to: nil))
        }
        return marker
    }
    func updateNSView(_ nsView: FrameView, context: Context) {}
}
