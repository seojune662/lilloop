import SwiftUI
import LoopCore
import LoopArt

/// Everything needed day to day, from the menu bar: what to do with the
/// character and how it behaves, each as a switch. The window stays closed.
struct StatusPanel: View {
    @Environment(Model.self) private var model
    let open: (Page?) -> Void
    let settings: () -> Void
    let quit: () -> Void
    @State private var title = ""
    @State private var habit: Habit = .study
    @FocusState private var focus: Field?
    private enum Field { case goal }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.setup != nil {
                pending
            } else {
                header
                Divider()
                if Feature.journal {
                    goals
                    Divider()
                }
                companion
            }
            Divider()
            VStack(spacing: 0) {
                Button("LIL LOOP 열기") { open(nil) }
                if model.setup == nil {
                    Button("스토어…") { open(.store) }
                    Button("설정…") { settings() }
                }
                Divider().padding(.vertical, 4).padding(.horizontal, 8)
                if let version = Updater.shared.readyVersion {
                    Button("\(version) 버전으로 다시 시작") { Updater.shared.restart() }
                }
                Button("LIL LOOP 종료") { quit() }
            }
            .buttonStyle(MenuRowStyle()).padding(5)
        }
        .frame(width: 312)
        .environment(\.loopLook, model.look)
    }

    private var pending: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("아직 캐릭터가 없습니다").font(.headline)
            Text("이름을 정하면 캐릭터가 화면에 나타납니다.").hint()
                .fixedSize(horizontal: false, vertical: true)
            Button("이름 정하기") { open(nil) }.padding(.top, 2)
        }
        .padding(12)
    }

    private var header: some View {
        VStack(spacing: 9) {
            HStack(spacing: 10) {
                Avatar(size: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text(model.name).font(.headline).lineLimit(1)
                    Text(model.kind).caption().lineLimit(1)
                }
                Spacer(minLength: 4)
                Menu {
                    more
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .help("더 보기").accessibilityLabel("더 보기")
            }
            if Feature.journal {
                VStack(spacing: 5) {
                    StatBar(title: "친밀도", value: model.growth.bond, tint: .pink)
                    StatBar(title: "마음", value: model.growth.mood, tint: .green)
                }
                .font(.callout)
            }
            if model.actor == .original, model.grows, let moment = model.person.clock.comingUp(model.now) {
                Text("\(moment.title)까지 약 \(Format.until(moment.date, now: model.now))")
                    .caption().frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(12)
    }

    private var goals: some View {
        let list = model.goals
        let done = list.filter { $0.isDone(model.today) }.count
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("오늘의 목표").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                if !list.isEmpty { Text("\(done)/\(list.count)").caption().monospacedDigit() }
            }
            if list.isEmpty {
                Text("목표가 없습니다. 아래에 입력하고 Return을 누르십시오.").caption()
                    .fixedSize(horizontal: false, vertical: true)
            } else if list.count > 7 {
                ScrollView { rows(list) }.frame(height: 196)
            } else {
                rows(list)
            }
            HStack(spacing: 6) {
                TextField("새 목표", text: $title, prompt: Text("새 목표"))
                    .textFieldStyle(.roundedBorder).labelsHidden().focused($focus, equals: .goal)
                    .onSubmit { add() }
                    .onChange(of: title) { _, value in
                        if value.count > 50 { title = String(value.prefix(50)) }
                    }
                Picker("종류", selection: $habit) {
                    ForEach(Habit.allCases, id: \.self) { item in
                        Label(item.label, systemImage: item.symbol).tag(item)
                    }
                }
                .labelsHidden().fixedSize().help("목표 종류")
            }
            .padding(.top, 2)
            if let note = model.lastSaveError ?? model.message {
                Text(note).caption().fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
            }
        }
        .padding(12)
        .animation(.easeOut(duration: 0.15), value: model.message)
    }

    private func rows(_ list: [Goal]) -> some View {
        VStack(spacing: 1) {
            ForEach(list) { goal in
                PanelGoal(
                    goal: goal,
                    edit: {
                        open(.goals); model.sheet = .goal(goal)
                    })
            }
        }
    }

    private func add() {
        if model.quickAdd(title: title, habit: habit) { title = "" }
    }

    private var companion: some View {
        VStack(alignment: .leading, spacing: 10) {
            ActionButtons()
            HStack {
                TrickMenu(actor: model.actor)
                if let activity = model.playStatus {
                    Text(activity).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
                }
                Spacer(minLength: 0)
            }
            .controlSize(.small)
            if model.speaks, let reaction = model.reaction, !reaction.text.isEmpty {
                Text("“\(reaction.text)”").hint().lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            BehaviorSwitches(compact: true)
            HStack {
                Text("크기")
                Spacer()
                SizeSlider(width: 150).controlSize(.small)
            }
            if !Feature.journal, let note = model.lastSaveError ?? model.message {
                Text(note).caption().fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
    }

    /// Less often needed: which character, the camera, and where it stands.
    @ViewBuilder private var more: some View {
        Picker("캐릭터", selection: Binding(get: { model.actor }, set: { model.use($0) })) {
            ForEach(model.owned) { actor in Text(model.title(of: actor)).tag(actor) }
        }
        Picker("보는 방향", selection: Binding(get: { model.space.view }, set: { model.space(\.view, $0) })) {
            ForEach(SurfaceView.allCases.reversed(), id: \.self) { view in Text(view.subtitle).tag(view) }
        }
        Divider()
        Toggle(
            "자리에 고정",
            isOn: Binding(get: { model.space.pin }, set: { on in if model.space.pin != on { model.onPin?() } }))
        Toggle(
            "클릭 통과",
            isOn: Binding(get: { !model.space.draggable }, set: { model.space(\.draggable, !$0) }))
        Button("처음 자리로 부르기") { model.onRecall?() }
        if let study = model.onStudy, model.prefs.showCompanion {
            Button(model.windowStudyStatus.map { $0 + " · 중지" } ?? "글자를 가리지 않는 자리 찾기…", action: study)
                .disabled(model.privacy.paused && model.windowStudyStatus == nil)
        }
        if model.privacy.readGeometry || model.hasBoxes || model.privacy.paused {
            Divider()
            Toggle(
                "화면 인식 일시 정지",
                isOn: Binding(get: { model.privacy.paused }, set: { model.set(\Monitoring.paused, $0) }))
        }
        if Feature.journal {
            Divider()
            ForEach(model.family) { member in
                Button("\(member.relationship) \(member.name) 부르기") { model.invite(member) }
            }
            Button("타임라인") { open(.album) }
            Button("활동") { open(.activity) }
        }
    }
}

private struct PanelGoal: View {
    @Environment(Model.self) private var model
    let goal: Goal
    let edit: () -> Void
    var body: some View {
        let done = goal.isDone(model.today)
        let timer = model.game.timer.flatMap { $0.goalID == goal.id ? $0 : nil }
        HStack(spacing: 8) {
            Button {
                model.toggle(goal)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: done ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 15))
                        .foregroundStyle(done ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.tertiary))
                    Text(goal.title).lineLimit(1).strikethrough(done)
                        .foregroundStyle(done ? .secondary : .primary)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(goal.title) \(done ? "완료 취소" : "완료")")
            .help(done ? "완료 취소" : "완료로 표시")
            if let timer {
                Text(Format.countdown(timer.remaining(model.now))).monospacedDigit().foregroundStyle(.secondary)
                TimerControls(timer: timer)
            } else if goal.minutes > 0 && !done {
                Button {
                    model.start(goal)
                } label: {
                    Label("\(goal.minutes)분", systemImage: "play.fill")
                }
                .controlSize(.small).help("타이머 시작").disabled(model.game.timer != nil)
            }
        }
        .frame(minHeight: 24)
        .contextMenu {
            Button("편집…") { edit() }
        }
    }
}
