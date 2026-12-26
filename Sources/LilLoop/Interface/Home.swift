import SwiftUI
import LoopCore
import LoopArt

/// 사용자 결정(2026-12-19 밤): 창 절반을 차지하던 큰 그림 칸은 별로였다. The
/// character is a portrait beside its name, and the page is one column.
struct Home: View {
    @Environment(Model.self) private var model
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if model.showTip { BackgroundTip() }
                HomeHeader()
                if Feature.journal { CompanionSummary() }
                if model.actor == .original { LookCard() }
                DesktopCard()
                CollectionCard()
                if Feature.journal { HomeGoals() }
            }
            .padding(20)
            .frame(maxWidth: 700, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .toolbar {
            if Feature.journal {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        model.addGoal()
                    } label: {
                        Label("새 목표", systemImage: "plus")
                    }.help("새 목표")
                }
            }
        }
    }
}

/// The character in a small studio, its name, and what can be done with it.
private struct HomeHeader: View {
    @Environment(Model.self) private var model
    static let portrait: CGFloat = 144
    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(spacing: 6) {
                CompanionScene()
                    .frame(width: Self.portrait, height: Self.portrait)
                if model.prefs.showCompanion && model.space.draggable {
                    Label(model.space.usesPlatforms ? "창 위로 끌어 놓기" : "끌어서 화면에 놓기", systemImage: "hand.draw")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        .help(model.space.usesPlatforms ? "그림을 창이나 박스 위로 끌어 놓으세요." : "그림을 끌어 화면에 놓으세요.")
                }
            }
            .frame(width: Self.portrait)
            // Centred against the picture, not counting the hint under it.
            VStack(alignment: .leading, spacing: 14) {
                CharacterTitle()
                if model.speaks, let reaction = model.reaction, !reaction.text.isEmpty {
                    Text("“\(reaction.text)”").hint().lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                HeaderActions()
            }
            .frame(maxWidth: .infinity, minHeight: Self.portrait, alignment: .leading)
        }
    }
}

/// The character's own actions and its tricks, in one row where they fit.
private struct HeaderActions: View {
    @Environment(Model.self) private var model
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                actions(icons: true)
                extras
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) { actions(icons: true) }
                HStack(spacing: 8) { extras }
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) { actions(icons: false) }
                HStack(spacing: 8) { extras }
            }
        }
    }
    private func actions(icons: Bool) -> some View {
        ForEach(model.actions) { action in
            Button {
                model.perform(action)
            } label: {
                Label(action.title, systemImage: action.symbol).lineLimit(1).fixedSize()
            }
            .labelStyle(TitleWithIcon(icon: icons))
        }
    }
    @ViewBuilder private var extras: some View {
        TrickMenu(actor: model.actor)
        if model.actor.playsBall { UniformButton(actor: model.actor).fixedSize() }
    }
}

/// 사용자 결정(2026-12-18): 할 수 있는 일은 캐릭터마다 다르다. 고양이는 쓰다듬고,
/// 선수는 어깨를 부딪친다. The symbols go when the three do not fit.
struct ActionButtons: View {
    @Environment(Model.self) private var model
    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(icons: true)
            row(icons: false)
        }
    }
    private func row(icons: Bool) -> some View {
        HStack(spacing: 8) {
            ForEach(model.actions) { action in
                Button {
                    model.perform(action)
                } label: {
                    Label(action.title, systemImage: action.symbol).lineLimit(1).fixedSize()
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
        .labelStyle(TitleWithIcon(icon: icons))
    }
}

private struct TitleWithIcon: LabelStyle {
    let icon: Bool
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            if icon { configuration.icon }
            configuration.title
        }
    }
}

/// The name, and what kind of character it is.
private struct CharacterTitle: View {
    @Environment(Model.self) private var model
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(model.name).font(.title.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                IconButton("pencil", "이름 변경") { model.sheet = .rename }
                Spacer(minLength: 4)
            }
            Text(model.kind).hint().lineLimit(1)
        }
    }
}

/// Only the baby has a look to change, and only the baby can grow up.
/// 사용자 결정(2026-12-19): 다른 캐릭터의 홈에는 아기 이야기를 꺼내지 않는다. While
/// its clock runs under another character, the switch is in 설정 › 일반.
private struct LookCard: View {
    @Environment(Model.self) private var model
    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("모습과 성장").font(.headline)
                Text(status).caption().fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button("모습 바꾸기…") { model.editIdentity() }
        }
        .card()
    }
    private var status: String {
        guard model.grows else { return "성장은 꺼져 있습니다. 지금 모습 그대로 지냅니다." }
        if let next = model.person.clock.comingUp(model.now) {
            return "성장 중 · \(next.title)까지 약 \(Format.until(next.date, now: model.now))"
        }
        return "성장 중"
    }
}

/// How it behaves on the desktop. Each line is a switch; the same switches
/// are in the menu bar and in the character's own menu.
private struct DesktopCard: View {
    @Environment(Model.self) private var model
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "데스크톱") {
                Button("모든 설정") {
                    model.settingsPane = .desktop
                    model.page = .settings
                }
                .buttonStyle(.link).font(.callout).help("보는 방향, 디스플레이, 마우스와 발판")
            }
            VStack(alignment: .leading, spacing: 9) {
                BehaviorSwitches()
                Divider()
                HStack {
                    Text("크기")
                    Spacer()
                    SizeSlider(width: 150).controlSize(.small)
                }
            }
            .card()
        }
    }
}

/// The modes, as switches. Used by the window and the menu bar panel.
struct BehaviorSwitches: View {
    @Environment(Model.self) private var model
    var compact = false
    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 7 : 9) {
            line(
                "화면에 표시", nil,
                Binding(get: { model.prefs.showCompanion }, set: { model.set(\Preferences.showCompanion, $0) }))
            line(
                "돌아다니기", model.roamingNote ?? (compact ? nil : "끄면 놓아 둔 자리에 머뭅니다."),
                Binding(get: { model.roams }, set: { model.setRoaming($0) })
            )
            .disabled(model.roamingNote != nil)
            line(
                "커서 따라오기", followNote,
                Binding(get: { model.followsPointer }, set: { model.space(\.followsCursor, $0) })
            )
            .disabled(!model.explores)
            line(
                "장난 모드",
                model.mischiefNote ?? (compact ? nil : "옆에 있는 스크롤 막대를 잡아당겨 실제로 스크롤합니다. 누르거나 선택하지는 않습니다."),
                Binding(get: { model.space.meddles }, set: { model.space(\.meddles, $0) })
            )
            if model.space.meddles, !model.trusted, let ask = model.requestTrust {
                Button("손쉬운 사용 설정 열기…", action: ask).controlSize(.small)
            }
            // 사용자 요청(2026-12-19): 미식축구·축구 선수의 동료 (Desktop/PitchPlay.swift).
            // 한 명으로 시작해 ＋로 더한다.
            if PitchSession.plays(model.space.character) {
                line(
                    PitchSession.title(for: model.space.character),
                    compact ? nil : "공을 가진 선수를 끌면 그쪽으로 패스합니다. 선수를 창 위에 올려 두어도 거기서 주고받습니다.",
                    Binding(get: { model.space.playsWithTeammates }, set: { model.space(\.playsWithTeammates, $0) })
                )
                .disabled(!model.explores)
                if model.space.playsWithTeammates {
                    Stepper(
                        value: Binding(get: { model.space.teammateCount }, set: { model.space(\.teammateCount, $0) }),
                        in: 1...PassingGame.mostTeammates
                    ) {
                        Text("동료 \(model.space.teammateCount)명")
                    }
                    .disabled(!model.explores)
                }
            }
            if model.onBoxes != nil {
                line(
                    "창 안의 글자와 버튼도 밟기", compact && !model.hasBoxes ? nil : model.recognitionNote,
                    Binding(get: { model.hasBoxes }, set: { on in if on != model.hasBoxes { model.onBoxes?() } })
                )
                .disabled(!model.hasBoxes && (model.privacy.paused || model.windowStudyStatus != nil))
                if model.hasBoxes, model.needsRecording, let open = model.onBoxDetails {
                    Button("\(model.boxPermission) 설정 열기…", action: open).controlSize(.small)
                }
            }
        }
    }
    /// Why following the pointer is greyed out, or what it does.
    private var followNote: String? {
        if !model.explores {
            if !model.roams { return "돌아다니기를 켜면 쓸 수 있습니다." }
            return model.space.usesPlatforms ? nil : "창 위를 다닐 때만 쓸 수 있습니다."
        }
        return compact ? nil : "끄면 화면 전체에서 갈 곳을 스스로 고릅니다."
    }
    private func line(_ title: String, _ note: String?, _ value: Binding<Bool>) -> some View {
        Toggle(isOn: value) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                if let note { Text(note).caption().fixedSize(horizontal: false, vertical: true) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch).controlSize(.small)
    }
}

/// The characters the player has. One click puts another on the desktop.
private struct CollectionCard: View {
    @Environment(Model.self) private var model
    private let columns = [GridItem(.adaptive(minimum: 76, maximum: 96), spacing: 7)]
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "내 캐릭터") {
                HStack(spacing: 12) {
                    CodeButton()
                    Button("스토어") { model.page = .store }
                }
                .buttonStyle(.link).font(.callout)
            }
            LazyVGrid(columns: columns, alignment: .leading, spacing: 7) {
                ForEach(model.members) { choice in
                    let out = model.member == choice
                    Button {
                        model.use(choice)
                    } label: {
                        ActorTile(actor: choice.actor, selected: out, title: choice.title, guest: choice.guest)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(choice.title)
                    .accessibilityAddTraits(out ? .isSelected : [])
                    .help("\(choice.title) 사용")
                }
                Button {
                    model.page = .store
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "plus").font(.system(size: 17, weight: .medium))
                            .frame(height: 40)
                        Text("더 받기").font(.system(size: 11))
                    }
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 5).padding(.horizontal, 3)
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.14), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("스토어에서 다른 캐릭터 받기")
            }
        }
    }
}

/// The home scene: backdrop, fixtures, then the companion and any visitor.
/// A house or other fixture stored in `Game.home` appears behind the people.
private struct CompanionScene: View {
    @Environment(Model.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var idleFrame = 0
    @State private var tapped = false
    private var reduced: Bool { reduceMotion || model.prefs.reduceMotion }
    private var canMove: Bool { model.prefs.showCompanion && model.space.draggable }

    private func cuddle() {
        if let first = model.actions.first(where: { $0.effect != .talk }) { model.perform(first) }
        if !reduced {
            withAnimation(.spring(duration: 0.25)) { tapped = true }
            withAnimation(.spring(duration: 0.48).delay(0.2)) { tapped = false }
        }
    }
    private var face: ArtFrame {
        if model.stage == .baby && model.reaction == nil && !model.growth.disposition.isTired && !reduced {
            return idleFrame == 0 ? .baby : .idle(idleFrame)
        }
        return Images.pose(stage: model.stage, mood: model.growth.disposition, reaction: model.reaction)
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            // A square portrait: the character fills most of it.
            let baby = model.stage == .baby && model.actor == .original
            let creature = min(h * (baby ? 0.74 : 0.84), w * 0.9)
            let floor = h * 0.94
            let visitor = model.reaction?.visitor
            let center = visitor == nil ? w / 2 : w / 2 - creature * 0.24
            ZStack(alignment: .topLeading) {
                SceneBackdrop(horizon: 0.76)
                FixtureLayer(scene: model.game.home, floor: floor, unit: min(h * 0.66, w * 0.84))
                GroundShadow(width: creature * (baby ? 0.62 : 0.3), seated: baby)
                    .position(x: center, y: floor - 2)
                if let visitor {
                    let height = visitor.proportion * creature
                    let x = w / 2 + creature * 0.27
                    GroundShadow(width: height * (visitor.stage == .baby ? 0.62 : 0.3), seated: visitor.stage == .baby)
                        .position(x: x, y: floor - 2)
                    Photo(.portrait(visitor.stage.rawValue)).frame(width: height, height: height, alignment: .bottom)
                        .position(x: x, y: floor - height / 2)
                        .accessibilityLabel("\(visitor.relationship) \(visitor.name)")
                        .transition(.opacity)
                }
                Button(action: cuddle) {
                    let hero = model.space.character
                    let pose = PortraitPose(model.stage, .wall, model.reaction == nil ? .still : .delighted)
                    let miniature = Studio.shared.draw(pose, actor: hero, pixels: 512, kit: model.prefs.attire(for: hero))
                    Photo(face, personal: miniature?.image ?? model.photos.pictures[model.stage]?.image)
                        .frame(width: creature, height: creature, alignment: .bottom)
                        .offset(y: tapped ? -5 : 0)
                }
                .buttonStyle(.plain)
                .overlay {
                    if canMove { HomeHandle(model: model, tap: cuddle).accessibilityHidden(true) }
                }
                .position(x: center, y: floor - creature / 2)
                .accessibilityLabel("\(model.name) · \(model.actions.first?.title ?? "")")
                .help(
                    canMove
                        ? "클릭: \(model.actions.first?.title ?? "") · 드래그: 데스크톱에 놓기" : model.actions.first?.title ?? "")
            }
            .frame(width: w, height: h)
            .animation(reduced ? nil : .easeInOut(duration: 0.3), value: visitor?.id)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .task(id: reduced) {
            idleFrame = 0
            guard !reduced else { return }
            do {
                while !Task.isCancelled {
                    try await Task.sleep(for: .seconds(5.2))
                    guard model.stage == .baby, model.photos.pictures[.baby] == nil, model.reaction == nil,
                        NSApp.isActive
                    else { continue }
                    for (index, ms) in [
                        (1, 70), (2, 95), (1, 70), (0, 4700), (3, 320), (4, 260), (5, 160),
                        (6, 620), (7, 860), (6, 180), (5, 150), (4, 200), (3, 430), (0, 180),
                    ] {
                        idleFrame = index
                        try await Task.sleep(for: .milliseconds(ms))
                    }
                }
            } catch { return }
        }
    }
}

/// After the first setup the window is optional. Say so once.
private struct BackgroundTip: View {
    @Environment(Model.self) private var model
    @State private var atLogin = Background.opensAtLogin
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "menubar.arrow.up.rectangle").font(.title3).foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 3) {
                Text("이 윈도우는 닫아도 됩니다").font(.headline)
                Text(
                    Feature.journal
                        ? "LIL LOOP는 메뉴 막대의 ∞에서 계속 실행됩니다. 목표 확인과 완료, 타이머, 새 목표 추가를 거기서 할 수 있습니다."
                        : "캐릭터는 화면에 남고, 메뉴 막대의 ∞나 캐릭터 우클릭으로 계속 조작합니다. 윈도우는 앱을 다시 열면 나타납니다."
                )
                    .hint().fixedSize(horizontal: false, vertical: true)
                if Background.packaged {
                    if atLogin {
                        Label("로그인하면 자동으로 열립니다.", systemImage: "checkmark").caption().padding(.top, 3)
                    } else {
                        Button("로그인 시 자동으로 열기") {
                            do {
                                try Background.setOpensAtLogin(true)
                                atLogin = Background.opensAtLogin
                            } catch {
                                model.notify("로그인 항목에 추가할 수 없습니다. 설정 > 일반에서 다시 시도하십시오.")
                            }
                        }
                        .controlSize(.small).padding(.top, 4)
                    }
                }
            }
            Spacer(minLength: 4)
            IconButton("xmark", "닫기") { model.showTip = false }
        }
        .card()
    }
}

private struct CompanionSummary: View {
    @Environment(Model.self) private var model
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // The name is in the header above.
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(model.growth.character).hint().lineLimit(1)
                Spacer(minLength: 4)
                StatusTag("\(model.stage.title) · \(model.person.clock.label(model.now))")
            }
            VStack(spacing: 9) {
                StatBar(title: "친밀도", value: model.growth.bond, tint: .pink)
                StatBar(title: "마음", value: model.growth.mood, tint: .green)
                Divider()
                HStack(spacing: 6) {
                    if let moment = model.person.clock.comingUp(model.now) {
                        Button {
                            model.page = .album
                        } label: {
                            Label(
                                "\(moment.title)까지 약 \(Format.until(moment.date, now: model.now))",
                                systemImage: "calendar"
                            )
                            .lineLimit(1)
                        }
                        .buttonStyle(.link).help("타임라인 열기")
                    }
                    Spacer(minLength: 4)
                    Button("자세히…") { model.sheet = .growth }
                        .buttonStyle(.link).help("점수에 영향을 준 활동 보기")
                }
                .font(.callout)
            }
            .card()
        }
    }
}

struct Suggestion: Identifiable {
    let title: String, habit: Habit, minutes: Int
    var id: String { title }
    static let defaults: [Suggestion] = [
        Suggestion(title: "책 10분 읽기", habit: .study, minutes: 10),
        Suggestion(title: "20분 산책하기", habit: .exercise, minutes: 20),
        Suggestion(title: "25분 집중하기", habit: .work, minutes: 25),
    ]
}

struct SuggestionRow: View {
    @Environment(Model.self) private var model
    let suggestion: Suggestion
    var body: some View {
        HStack(spacing: 10) {
            SymbolBadge(suggestion.habit.symbol, tint: suggestion.habit.tint, size: 22)
            Text(suggestion.title)
            Spacer()
            Button("추가") {
                model.quickAdd(title: suggestion.title, habit: suggestion.habit, minutes: suggestion.minutes)
            }
            .controlSize(.small).help("\(suggestion.title) 목표 추가")
        }
        .padding(.vertical, 5)
    }
}

/// Rows separated by hairlines inside one group box.
struct RowStack<Data: RandomAccessCollection, Row: View>: View where Data.Element: Identifiable {
    let items: Data
    @ViewBuilder let row: (Data.Element) -> Row
    var body: some View {
        VStack(spacing: 0) {
            ForEach(items) { item in
                if item.id != items.first?.id { Divider() }
                row(item)
            }
        }
    }
}

private struct HomeGoals: View {
    @Environment(Model.self) private var model
    var body: some View {
        let goals = model.goals
        let done = goals.filter { $0.isDone(model.today) }.count
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "오늘의 목표", detail: goals.isEmpty ? nil : "\(done)/\(goals.count)") {
                if goals.isEmpty {
                    Text("\(model.today.short) \(model.today.weekday)요일").caption()
                } else {
                    Button("모두 보기") { model.page = .goals }.buttonStyle(.link).font(.callout)
                }
            }
            if let timer = model.game.timer { TimerStrip(timer: timer) }
            if goals.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Text("추천 목표").caption().padding(.bottom, 4)
                    RowStack(items: Suggestion.defaults) { SuggestionRow(suggestion: $0) }
                }
                .card()
            } else {
                RowStack(items: goals) { GoalRow(goal: $0, compact: true) }.card(2)
            }
            Button {
                model.addGoal()
            } label: {
                Label("목표 추가…", systemImage: "plus")
            }
        }
    }
}
