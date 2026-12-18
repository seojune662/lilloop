import SwiftUI
import LoopCore
import LoopArt

struct Home: View {
    @Environment(Model.self) private var model
    var body: some View {
        // The scene takes a fixed share so that both columns fit the
        // smallest window; a stack would let the two minimums overflow.
        GeometryReader { geo in
            let scene = min(330, max(200, (geo.size.width - 20) * 0.44))
            HStack(alignment: .top, spacing: 20) {
                VStack(spacing: 10) {
                    CompanionScene()
                    HStack(spacing: 8) {
                        action("쓰다듬기", "hand.tap") { model.react(.cuddle) }
                        action("놀기", "figure.play") { model.react(.play) }
                        if model.stage == .baby {
                            action("부르기", "hand.wave") { model.react(.hello) }
                        } else {
                            action("말 걸기", "text.bubble") { model.sheet = .talk }
                        }
                    }
                    .labelStyle(TitleWithIcon(icon: scene >= 280))
                }
                .frame(width: scene)
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if model.showTip { BackgroundTip() }
                        CompanionSummary()
                        HomeGoals()
                    }
                    .padding(.trailing, 2)
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxWidth: .infinity)
            }
        }
        .padding(20)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    model.addGoal()
                } label: {
                    Label("새 목표", systemImage: "plus")
                }.help("새 목표")
            }
        }
    }
    private func action(_ title: String, _ symbol: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Label(title, systemImage: symbol).lineLimit(1).frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
    }
}

/// Three buttons share the scene's width; drop the symbols when it is narrow.
private struct TitleWithIcon: LabelStyle {
    let icon: Bool
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            if icon { configuration.icon }
            configuration.title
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
        model.react(.cuddle)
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
            let baby = model.stage == .baby
            let creature = min(h * (baby ? 0.54 : 0.66), w * 0.84)
            let floor = h * 0.9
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
                    let miniature = Studio.shared.draw(pose, actor: hero, pixels: 512)
                    Photo(face, personal: miniature?.image ?? model.photos.pictures[model.stage]?.image)
                        .frame(width: creature, height: creature, alignment: .bottom)
                        .offset(y: tapped ? -5 : 0)
                }
                .buttonStyle(.plain)
                .overlay {
                    if canMove { HomeHandle(model: model, tap: cuddle).accessibilityHidden(true) }
                }
                .position(x: center, y: floor - creature / 2)
                .accessibilityLabel("\(model.name.object) 쓰다듬기")
                .help(canMove ? "클릭해서 쓰다듬기 · 드래그해서 데스크톱에 놓기" : "쓰다듬기")
                if canMove {
                    Label(model.space.usesPlatforms ? "창이나 박스 위로 끌어 놓기" : "드래그해서 화면에 놓기", systemImage: "hand.draw")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .position(x: w / 2, y: h - 15)
                        .allowsHitTesting(false)
                }
                if model.stage != .baby, let response = model.reaction {
                    Text(response.text)
                        .font(.callout).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center).lineLimit(2)
                        .frame(maxWidth: w - 36)
                        .position(x: w / 2, y: max(30, floor - creature - 26))
                        .allowsHitTesting(false)
                }
            }
            .frame(width: w, height: h)
            .animation(reduced ? nil : .easeInOut(duration: 0.3), value: visitor?.id)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .frame(minHeight: 280)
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
                Text("LIL LOOP는 메뉴 막대의 ∞에서 계속 실행됩니다. 목표 확인과 완료, 타이머, 새 목표 추가를 거기서 할 수 있습니다.")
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
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(model.name).font(.title.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    IconButton("pencil", "이름 변경") { model.sheet = .rename }
                    Spacer(minLength: 4)
                    StatusTag("\(model.stage.title) · \(model.person.clock.label(model.now))")
                }
                Text(model.growth.character).hint().lineLimit(1)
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
