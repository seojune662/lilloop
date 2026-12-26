import SwiftUI
import LoopCore
import LoopArt

/// 사용자 결정(2026-12-18): 놀이터가 아니라 스토어다. 캐릭터를 하나씩 값을 매겨 팔
/// 자리이고, 값은 아직 없다. 값이 없는 동안에는 ‘받기’로 바로 받는다.
struct StorePage: View {
    @Environment(Model.self) private var model
    @State private var actor = DesktopActor.tabby
    @State private var category: DesktopActor.Shelf?
    private var shelves: [DesktopActor.Shelf] {
        category.map { [$0] } ?? DesktopActor.Shelf.allCases
    }
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 7), count: 7)
    private var owned: Bool { model.game.owns(actor) }
    private var inUse: Bool { owned && model.isOut(actor) && model.prefs.showCompanion }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 9) {
                    HStack(alignment: .center, spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(actor.title).font(.title2.bold()).lineLimit(1).minimumScaleFactor(0.79)
                            Text(note).caption().lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        if actor.playsBall { UniformButton(actor: actor) }
                        if !owned {
                            AcquireButton(actor: actor)
                        } else if inUse {
                            Label("사용 중", systemImage: "checkmark").foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                        } else {
                            Button("데스크톱에서 사용") { model.use(actor) }.buttonStyle(.borderedProminent)
                        }
                    }
                    .id("showcase")
                    StoreSalesBar()
                    Picker("캐릭터 종류", selection: $category) {
                        Text("전체").tag(DesktopActor.Shelf?.none)
                        ForEach(DesktopActor.Shelf.allCases, id: \.self) { shelf in
                            Text(shelf.rawValue).tag(Optional(shelf))
                        }
                    }
                    .labelsHidden().pickerStyle(.segmented).padding(.top, 4)
                    ForEach(shelves, id: \.self) { shelf in
                        VStack(alignment: .leading, spacing: 5) {
                            if category == nil {
                                Text(shelf.rawValue).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                            }
                            LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                                ForEach(model.game.shown.filter { $0.shelf == shelf }) { choice in
                                    Button {
                                        actor = choice
                                        proxy.scrollTo("showcase", anchor: .top)
                                    } label: {
                                        ActorTile(
                                            actor: choice, selected: actor == choice,
                                            status: StoreLabel.status(
                                                choice, owned: model.game.owns(choice), in: model.storefront),
                                            inUse: model.isOut(choice) && model.game.owns(choice))
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(choice.title)
                                    .accessibilityAddTraits(actor == choice ? .isSelected : [])
                                    .help(choice.title)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 3)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 8)
                .frame(maxWidth: 900)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .modifier(CheckoutPresenter())
        .toolbar {
            ToolbarItem(placement: .primaryAction) { CodeButton() }
        }
        .onAppear {
            // One made for the player (Received.swift) is not the store's.
            actor = model.space.own
            category = actor.playsBall ? .sports : nil
            model.openStore()
        }
    }

    private var note: String {
        if actor.playsBall {
            let kit = model.prefs.uniform(for: actor)
            if let team = kit.team(for: actor) {
                return "\(team.title) · \(kit.away ? "원정" : "홈") · #\(kit.number)"
            }
        }
        let shelf = actor.shelf.rawValue
        if owned { return "\(shelf) · 보유 중" }
        if let sale = StoreLabel.note(actor, in: model.storefront) { return "\(shelf) · \(sale)" }
        if let price = StoreLabel.price(actor) { return "\(shelf) · \(price)" }
        return actor.isStarter ? "\(shelf) · 무료로 시작할 수 있는 캐릭터" : "\(shelf) · 가격 미정"
    }
}

enum StoreLabel {
    /// Nil while the character has no price.
    static func price(_ actor: DesktopActor) -> String? {
        actor.price.map { "₩\($0.formatted(.number.grouping(.automatic)))" }
    }
}

/// One character in a grid: the store's shelves and the player's own row.
struct ActorTile: View {
    @Environment(Model.self) private var model
    let actor: DesktopActor
    let selected: Bool
    /// The store names what it sells; the player's own row names who it is.
    var title: String? = nil
    var status: String? = nil
    var inUse = false
    /// The character received with a code that has this body.
    var guest: Guest? = nil
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        VStack(spacing: 2) {
            ActorPicture(
                actor: actor, stage: model.stage, look: model.look,
                personal: actor == .original ? model.photos.desktop(model.stage) : nil,
                kit: guest?.attire ?? model.prefs.uniform(for: actor)
            )
            .frame(height: 40)
            .shadow(color: .black.opacity(0.12), radius: 1.5, y: 1)
            Text(title ?? actor.title)
                .font(.system(size: 11, weight: selected ? .semibold : .regular))
                .lineLimit(1).minimumScaleFactor(0.8)
            if let status {
                Text(status).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .padding(.vertical, 5).padding(.horizontal, 3)
        .frame(maxWidth: .infinity)
        .background(selected ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.045), in: shape)
        .overlay(
            shape.strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.08), lineWidth: selected ? 2 : 1)
        )
        .overlay(alignment: .topTrailing) {
            if inUse {
                Image(systemName: "checkmark.circle.fill")
                    .symbolRenderingMode(.palette).foregroundStyle(.white, Color.accentColor)
                    .padding(5).accessibilityLabel("데스크톱에서 사용 중")
            }
        }
        .contentShape(shape)
    }
}

/// Local scene coordinates with the Y axis pointing up, as on the desktop.
struct CourseSprite {
    let image: CGImage
    let rect: CGRect
    let shadow: FootShadow?
    init?(
        _ frame: CompanionPanel.Frame, actor: DesktopActor, look: Look, pixels: Int = 320,
        kit: SportsKit? = nil, prepared: Kinetic.Prepared? = nil
    ) {
        guard let pose = frame.figure else { return nil }
        let bounds: CGRect
        var liveFigure: RenderedFigure?
        if let live = frame.live,
            let figure = prepared?.draw(live, pixels: pixels) ?? Kinetic.shared.draw(
                live, actor: actor, stage: pose.stage, look: look, pixels: pixels, kit: kit ?? SportsKit())
        {
            liveFigure = figure
            image = figure.image
            bounds = figure.rect
        } else if actor != .original, let sculpt = Studio.shared.draw(pose, actor: actor, jump: frame.jump, kit: kit) {
            image = sculpt.image
            bounds = sculpt.rect
        } else if let picture = Art.photo(pose, look: look) {
            image = picture.image
            bounds = picture.rect
        } else {
            return nil
        }
        let h = frame.height
        let p = frame.visualFoot
        rect = CGRect(
            x: p.x + h * bounds.minX, y: p.y + h * bounds.minY, width: bounds.width * h, height: bounds.height * h)
        shadow = FootShadow(frame, actor: actor, width: rect.width, figure: liveFigure)
    }
}
