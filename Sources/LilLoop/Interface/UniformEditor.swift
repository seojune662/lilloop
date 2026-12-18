import SwiftUI
import LoopArt
import LoopCore

struct UniformButton: View {
    @Environment(Model.self) private var model
    let actor: DesktopActor
    @State private var open = false
    var body: some View {
        Button {
            open = true
        } label: {
            Label("선수 꾸미기", systemImage: "tshirt")
        }
        .help("응원 팀과 유니폼, 등번호, 선수 모습 선택")
        .popover(isPresented: $open) {
            UniformEditor(actor: actor, kit: model.prefs.uniform(for: actor)) { kit in
                model.update { $0.preferences.dress(actor, in: kit) }
                open = false
            }
        }
    }
}

private extension Color {
    init(kit rgb: Int) {
        self.init(
            .sRGB, red: Double(rgb >> 16 & 255) / 255, green: Double(rgb >> 8 & 255) / 255,
            blue: Double(rgb & 255) / 255)
    }
}

struct TeamSwatch: View {
    let colors: KitColors
    var body: some View {
        HStack(spacing: 0) {
            Color(kit: colors.shirt).frame(width: 11)
            Color(kit: colors.trim).frame(width: 4)
            Color(kit: colors.shorts).frame(width: 7)
        }
        .frame(height: 15)
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(.primary.opacity(0.14)))
        .accessibilityHidden(true)
    }
}

private enum KitViewpoint: String, CaseIterable, Sendable {
    case front = "앞", profile = "옆", back = "뒤"
    var heading: CGFloat {
        switch self {
        case .front: .pi / 2
        case .profile: 0
        case .back: -.pi / 2
        }
    }
}

/// Generating a new set of materials can take longer than a keystroke.
/// Skip superseded drafts without blocking the search field or the stepper.
private actor KitRenderer {
    static let shared = KitRenderer()
    func portrait(_ actor: DesktopActor, kit: SportsKit, from view: KitViewpoint) -> RenderedFigure? {
        guard !Task.isCancelled else { return nil }
        var motion = LiveMotion()
        motion.heading = view.heading
        motion.stride = view == .front ? 0.61 : 0.11
        return Kinetic.shared.draw(motion, actor: actor, pixels: 332, kit: kit)
    }
}

private struct UniformPortrait: View {
    let actor: DesktopActor
    let kit: SportsKit
    let view: KitViewpoint
    @State private var loaded = ""
    @State private var picture: CGImage?

    var body: some View {
        let key = actor.rawValue + "/" + kit.appearanceID + "/" + view.rawValue
        ZStack {
            if let picture {
                Image(decorative: picture, scale: 1)
                    .resizable().interpolation(.high).scaledToFit()
                    .shadow(color: .black.opacity(0.16), radius: 3, y: 2)
                    .opacity(loaded == key ? 1 : 0.34)
            } else if loaded == key {
                Image(systemName: "tshirt").font(.largeTitle)
            }
            if loaded != key { ProgressView().controlSize(.small) }
        }
        .frame(width: 113, height: 134)
        .task(id: key) {
            let frame = await KitRenderer.shared.portrait(actor, kit: kit, from: view)
            guard !Task.isCancelled else { return }
            picture = frame?.image
            loaded = key
        }
    }
}

/// Editing happens on a draft. Preview the actual posed mesh in the chosen
/// uniform; cancelling leaves both the desktop and the saved player alone.
struct UniformEditor: View {
    @Environment(\.dismiss) private var dismiss
    let actor: DesktopActor
    let save: (SportsKit) -> Void
    @State private var kit: SportsKit
    @State private var query = ""
    @State private var custom = ""
    @State private var viewpoint = KitViewpoint.front
    private var team: SportsTeam? { kit.team(for: actor) }
    private var teams: [SportsTeam] {
        SportsTeam.all(for: actor).filter {
            query.isEmpty || $0.title.localizedCaseInsensitiveContains(query)
                || $0.name.localizedCaseInsensitiveContains(query) || $0.id.localizedCaseInsensitiveContains(query)
        }
    }
    init(actor: DesktopActor, kit: SportsKit, save: @escaping (SportsKit) -> Void) {
        self.actor = actor
        self.save = save
        _kit = State(initialValue: kit)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("\(actor.title) 꾸미기").font(.title2.bold())
                Spacer()
                Button("처음 모습") {
                    kit = SportsKit(); query = ""; custom = ""; viewpoint = .front
                }
                .buttonStyle(.link).font(.callout)
            }
            HStack(alignment: .top, spacing: 16) {
                teamList.frame(width: 200)
                Divider()
                VStack(alignment: .leading, spacing: 11) {
                    portrait
                    HStack {
                        Picker("유니폼", selection: $kit.away) {
                            Text("홈").tag(false)
                            Text("원정").tag(true)
                        }.labelsHidden().pickerStyle(.segmented).frame(width: 114)
                        Spacer()
                        Text("등번호")
                        TextField(
                            "등번호",
                            value: Binding(
                                get: { kit.number },
                                set: { kit.number = min(99, max(0, $0)) }
                            ), format: .number.grouping(.never)
                        )
                        .monospacedDigit().textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.center).frame(width: 38)
                        .help("0부터 99까지 입력")
                        Stepper("등번호", value: $kit.number, in: 0...99).labelsHidden()
                    }
                    Divider()
                    tones
                    Picker("머리", selection: $kit.hair) {
                        ForEach(PlayerHair.allCases, id: \.self) { hair in Text(hair.title).tag(hair) }
                    }
                    .pickerStyle(.menu)
                    roots
                }
                .frame(width: 284)
            }
            .frame(height: 387)
            Divider()
            HStack {
                Text("선수 설정은 이 Mac에 저장됩니다.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("취소") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("적용") {
                    addCustom()
                    save(kit)
                }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
            }
        }
        .padding(18)
        .frame(width: 556)
    }

    private var teamList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(actor == .football ? "응원 팀 · NFL" : "응원 팀 · 국가대표").font(.headline)
            TextField("팀 이름 검색", text: $query)
                .textFieldStyle(.roundedBorder)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        if teams.isEmpty {
                            Text("일치하는 팀이 없습니다.").font(.callout).foregroundStyle(.secondary).padding(.top)
                        }
                        ForEach(teams) { item in
                            let active = item.id == team?.id
                            Button {
                                kit.teamID = item.id
                            } label: {
                                HStack(spacing: 7) {
                                    TeamSwatch(colors: kit.away ? item.away : item.home)
                                    Text(item.title).lineLimit(1).font(
                                        .system(size: 12, weight: active ? .semibold : .regular)
                                    )
                                    .minimumScaleFactor(0.85)
                                    Spacer(minLength: 0)
                                    if active {
                                        Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(
                                            Color.accentColor)
                                    }
                                }
                                .padding(.vertical, 7).padding(.horizontal, 6)
                                .background(
                                    active ? Color.accentColor.opacity(0.14) : .clear,
                                    in: RoundedRectangle(cornerRadius: 6)
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(active ? .isSelected : [])
                            .help(item.name)
                            .id(item.id)
                        }
                    }
                    .padding(.trailing, 6)
                }
                .onAppear { if let id = team?.id { proxy.scrollTo(id, anchor: .center) } }
            }
        }
    }

    private var portrait: some View {
        let colors = kit.colors(for: actor)
        return HStack(spacing: 5) {
            UniformPortrait(actor: actor, kit: kit, view: viewpoint)
            VStack(alignment: .leading, spacing: 4) {
                Text(team?.title ?? actor.title).font(.headline).lineLimit(2)
                Text(team?.name ?? "").font(.caption).foregroundStyle(.secondary).lineLimit(2)
                Text("#\(kit.number)").font(.system(size: 29, weight: .bold, design: .rounded)).monospacedDigit()
                Picker("선수 보는 방향", selection: $viewpoint) {
                    ForEach(KitViewpoint.allCases, id: \.self) { view in
                        Text(view.rawValue).tag(view)
                    }
                }
                .labelsHidden().pickerStyle(.segmented).controlSize(.small).frame(width: 116)
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(
                colors: [Color(kit: colors.shirt).opacity(0.2), Color.primary.opacity(0.045)],
                startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 12))
    }

    private var tones: some View {
        HStack(spacing: 11) {
            Text("피부색")
            Spacer()
            ForEach(PlayerTone.allCases, id: \.self) { tone in
                Button {
                    kit.tone = tone
                } label: {
                    Circle().fill(Color(kit: tone.rgb))
                        .frame(width: 23, height: 23)
                        .overlay(Circle().strokeBorder(.primary.opacity(0.16)))
                        .padding(2)
                        .overlay(Circle().strokeBorder(kit.tone == tone ? Color.accentColor : .clear, lineWidth: 2))
                }
                .buttonStyle(.plain).help(tone.title).accessibilityLabel(tone.title)
                .accessibilityAddTraits(kit.tone == tone ? .isSelected : [])
            }
        }
    }
    private var roots: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("인종·배경")
                Menu {
                    ForEach(
                        CharacterIdentity.suggestions
                            + kit.roots.filter { !CharacterIdentity.suggestions.contains($0) }, id: \.self
                    ) { option in
                        Toggle(
                            option,
                            isOn: Binding(
                                get: { kit.roots.contains(option) },
                                set: { selected in
                                    if selected {
                                        kit.roots.append(option)
                                    } else {
                                        kit.roots.removeAll { $0 == option }
                                    }
                                }))
                    }
                    Divider()
                    Button("선택 지우기") { kit.roots.removeAll() }
                } label: {
                    Text(kit.roots.isEmpty ? "선택 안 함" : kit.roots.joined(separator: ", ")).lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .help(kit.roots.joined(separator: ", "))
            }
            HStack {
                TextField("직접 입력", text: $custom).textFieldStyle(.roundedBorder).onSubmit { addCustom() }
                Button("추가") { addCustom() }.disabled(CharacterIdentity.clean(custom).isEmpty)
            }
            Text("복수 선택 가능 · 외모와 능력에 영향을 주지 않습니다.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
    private func addCustom() {
        kit.roots = CharacterIdentity(look: .first, roots: kit.roots + custom.components(separatedBy: ",")).roots
        custom = ""
    }
}
