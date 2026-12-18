import SwiftUI
import LoopCore
import LoopArt

/// A new character cannot start from a default portrait. All edits are drafts
/// until the player explicitly confirms their origins, name and play space.
struct FirstMeeting: View {
    @Environment(Model.self) private var model
    let mode: SetupMode
    @State private var draft: ProfileDraft
    @State private var step: Int
    @State private var preview: Stage
    @State private var options: DesktopOptions
    @State private var album: PersonalAlbum
    @State private var editPhotos = false
    @State private var family: FamilyMoment?
    @State private var customized = false
    @State private var openAtLogin = false
    @State private var autoDetect = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    private static let steps = ["배경", "모습", "환경"]

    init(
        mode: SetupMode, game: Game, now: Date, step: Int = 0, preview: Stage? = nil,
        family: FamilyMoment? = nil, photos: PersonalAlbum = PersonalAlbum()
    ) {
        self.mode = mode
        var profile = ProfileDraft(game: game, firstLaunch: mode == .firstMeeting)
        if game.companion.identity == nil {
            // A custom background has no sample card. Show a neutral shuffle
            // instead of always opening the same face for every free entry.
            profile.look = Look.natural.randomElement() ?? .fifth
            profile.features = .preset(profile.look)
        }
        _draft = State(initialValue: profile)
        _step = State(initialValue: step)
        _preview = State(initialValue: preview ?? (mode == .edit ? game.companion.clock.stage(now) : .baby))
        _options = State(initialValue: game.preferences.desktop)
        _album = State(initialValue: photos)
        _family = State(initialValue: family)
        _customized = State(initialValue: game.companion.identity?.features != nil)
    }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 600
            VStack(spacing: 0) {
                header.padding(.bottom, compact ? 12 : 16)
                Group {
                    switch step {
                    case 0: OriginsPage(draft: $draft, customized: customized, compact: compact)
                    case 1:
                        StylePage(
                            draft: $draft, stage: $preview, album: album, openPhotos: { editPhotos = true },
                            compact: compact, changed: { customized = true })
                    default:
                        WorldPage(
                            draft: $draft, options: $options, album: album, event: $family, compact: compact,
                            login: mode == .firstMeeting && Background.packaged ? $openAtLogin : nil,
                            automatic: mode == .firstMeeting && model.onBoxes != nil ? $autoDetect : nil)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider().padding(.top, compact ? 12 : 16)
                footer.padding(.top, 12)
            }
            .padding(.horizontal, 28).padding(.top, 6).padding(.bottom, 18)
            .frame(maxWidth: 1080, maxHeight: 760)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle(mode == .edit ? "프로필 편집" : "새 캐릭터")
        .sheet(isPresented: $editPhotos) {
            PhotoSetup(look: draft.look, stage: preview, album: album) { copy, stage in
                album = copy; preview = stage
            }
            .environment(\.loopLook, draft.look)
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            // The window title already names the task; this names the step.
            Text(["배경 선택", "이름과 모습", "데스크톱과 성장 속도"][min(2, max(0, step))])
                .font(.title2.weight(.semibold))
            Spacer()
            HStack(spacing: 8) {
                ForEach(Self.steps.indices, id: \.self) { n in
                    if n > 0 { Rectangle().fill(.quaternary).frame(width: 18, height: 1) }
                    Button {
                        if n < step { move(n) }
                    } label: {
                        HStack(spacing: 5) {
                            ZStack {
                                Circle().fill(n <= step ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary))
                                if n < step {
                                    Image(systemName: "checkmark").font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(.white)
                                } else {
                                    Text("\(n + 1)").font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(n == step ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                                }
                            }
                            .frame(width: 18, height: 18)
                            Text(Self.steps[n]).font(.callout.weight(n == step ? .semibold : .regular))
                                .foregroundStyle(n <= step ? .primary : .secondary)
                        }
                    }
                    .buttonStyle(.plain).allowsHitTesting(n < step)
                    .accessibilityAddTraits(n == step ? .isSelected : [])
                    .accessibilityLabel(["인종과 배경", "모습과 이름", "시점과 성장"][n])
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Group {
                if step == 0 {
                    Label("선택한 배경은 이 Mac에만 저장됩니다.", systemImage: "lock")
                } else if step == 1 {
                    Text("이름과 모습은 나중에 바꿀 수 있습니다.")
                } else if mode == .previousVersion {
                    Text("기존 나이와 목표, 기록은 그대로 이어집니다.")
                } else {
                    Text("시점과 성장 속도는 나중에 바꿀 수 있습니다.")
                }
            }
            .caption()
            Spacer(minLength: 8)
            if mode == .edit {
                Button("취소", role: .cancel) { model.cancelEditing() }.keyboardShortcut(.cancelAction)
            }
            if step > 0 {
                Button("이전") { move(step - 1) }
            }
            let last = mode == .edit ? "저장" : (mode == .previousVersion ? "이어서 시작" : "시작")
            Button(step == 2 ? last : "계속") {
                if step < 2 {
                    move(step + 1)
                } else {
                    draft.acceptPending()
                    guard draft.canBegin else { return }
                    let first = mode == .firstMeeting
                    model.finishSetup(
                        identity: draft.identity, name: draft.cleanName, pace: draft.pace, pictures: album,
                        desktop: options)
                    if first && model.setup == nil && openAtLogin { try? Background.setOpensAtLogin(true) }
                    if first && model.setup == nil && autoDetect && !model.hasBoxes { model.onBoxes?() }
                }
            }
            .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            .disabled(step == 0 ? !draft.hasRoots : !draft.canBegin)
        }
        .controlSize(.large)
    }

    private func move(_ value: Int) {
        if step == 0 { draft.acceptPending() }
        if value > 0 && !draft.hasRoots { return }
        if value > 1 && !draft.canBegin { return }
        withAnimation(reduced ? nil : .easeInOut(duration: 0.18)) { step = value }
    }
}

private struct OriginsPage: View {
    @Binding var draft: ProfileDraft
    let customized: Bool
    let compact: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 10 : 14) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("인종·민족 배경").font(.headline)
                    Text("여러 개를 고르거나 직접 입력하세요. 사진은 예시이며 다음 단계에서 원하는 얼굴을 고를 수 있습니다.").hint()
                }
                Spacer()
                if !draft.roots.isEmpty {
                    Button("모두 해제") { draft.clear() }.controlSize(.small)
                }
            }
            GeometryReader { proxy in
                let gap: CGFloat = 8
                let w = (proxy.size.width - gap * 5) / 6, h = (proxy.size.height - gap) / 2
                Grid(horizontalSpacing: gap, verticalSpacing: gap) {
                    ForEach(0..<2, id: \.self) { row in
                        GridRow {
                            ForEach(0..<6, id: \.self) { col in
                                let item = OriginChoice.gallery[row * 6 + col]
                                OriginCard(item: item, selected: draft.roots.contains(item.title)) {
                                    if customized { draft.toggle(item.title) } else { draft.startWith(item) }
                                }
                                .frame(width: w, height: h)
                            }
                        }
                    }
                }
            }
            HStack(spacing: 6) {
                ForEach(OriginChoice.more, id: \.self) { label in
                    Toggle(
                        label,
                        isOn: Binding(
                            get: { draft.roots.contains(label) },
                            set: { _ in
                                let first = draft.roots.isEmpty
                                draft.toggle(label)
                                if first && !customized {
                                    draft.look =
                                        label == "흑인"
                                        ? .eleventh : label == "백인" ? .third : label == "아시아인" ? .tenth : .fifth
                                    draft.features = .preset(draft.look)
                                }
                            })
                    )
                    .toggleStyle(.button)
                }
                TextField("직접 입력", text: $draft.pending, prompt: Text("직접 입력 · 쉼표로 구분"))
                    .textFieldStyle(.roundedBorder).labelsHidden()
                    .accessibilityLabel("다른 인종 또는 민족 직접 입력")
                    .onSubmit { draft.acceptPending() }
                Button("추가") { draft.acceptPending() }
                    .disabled(CharacterIdentity.clean(draft.pending).isEmpty)
            }
            if !draft.custom.isEmpty {
                HStack(spacing: 6) {
                    Text("직접 입력").caption()
                    ScrollView(.horizontal) {
                        HStack(spacing: 5) {
                            ForEach(draft.custom, id: \.self) { root in
                                Button {
                                    draft.toggle(root)
                                } label: {
                                    Label(root, systemImage: "xmark").labelStyle(.titleAndIcon)
                                }
                                .controlSize(.small).accessibilityLabel("\(root) 선택 해제")
                            }
                        }
                        .padding(.horizontal, 2).padding(.vertical, 3)
                    }
                    .frame(height: 29)
                }
            }
        }
    }
}

private struct OriginCard: View {
    let item: OriginChoice
    let selected: Bool
    let action: () -> Void
    var body: some View {
        ChoiceTile(selected: selected, action: action) {
            GeometryReader { geo in
                let w = geo.size.width, h = geo.size.height
                VStack(spacing: 0) {
                    Photo(.baby, look: item.sample)
                        .frame(width: w - 16, height: max(10, h - 40), alignment: .bottom)
                        .padding(.top, 8)
                    Text(item.title).font(.callout.weight(selected ? .semibold : .regular))
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .frame(width: w - 8, height: 32)
                }
                .frame(width: w, height: h)
                .overlay(alignment: .topTrailing) {
                    if selected {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 17))
                            .symbolRenderingMode(.palette).foregroundStyle(.white, Color.accentColor)
                            .padding(7)
                    }
                }
            }
        }
        .accessibilityLabel(item.title)
    }
}
