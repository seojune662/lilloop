import SwiftUI
import LoopCore
import LoopArt

/// Everything needed day to day, from the menu bar: today's goals, the focus
/// timer, a quick goal, a word with the companion. The window stays closed.
struct StatusPanel: View {
    @Environment(Model.self) private var model
    let open: (Page?) -> Void
    let settings: () -> Void
    let quit: () -> Void
    @State private var title = ""
    @State private var habit: Habit = .study
    @State private var talking = false
    @State private var words = ""
    @FocusState private var focus: Field?
    private enum Field { case goal, talk }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.setup != nil {
                pending
            } else {
                header
                Divider()
                goals
                Divider()
                companion
            }
            Divider()
            VStack(spacing: 0) {
                Button("LIL LOOP 열기") { open(nil) }
                if model.setup == nil {
                    Button("설정…") { settings() }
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
            Text("설정을 마치지 않았습니다").font(.headline)
            Text("캐릭터 설정을 끝내면 여기에서 목표와 타이머를 사용할 수 있습니다.").hint()
                .fixedSize(horizontal: false, vertical: true)
            Button("설정 계속하기") { open(nil) }.padding(.top, 2)
        }
        .padding(12)
    }

    private var header: some View {
        VStack(spacing: 9) {
            HStack(spacing: 10) {
                Avatar(size: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text(model.name).font(.headline).lineLimit(1)
                    Text("\(model.stage.title) · \(model.person.clock.label(model.now)) · \(model.together)일째")
                        .caption().lineLimit(1)
                }
                Spacer(minLength: 4)
                Toggle(
                    isOn: Binding(
                        get: { model.prefs.showCompanion }, set: { model.set(\Preferences.showCompanion, $0) })
                ) {
                    Image(systemName: model.prefs.showCompanion ? "eye" : "eye.slash")
                }
                .toggleStyle(.button).help("데스크톱에 표시").accessibilityLabel("데스크톱에 표시")
            }
            VStack(spacing: 5) {
                StatBar(title: "친밀도", value: model.growth.bond, tint: .pink)
                StatBar(title: "마음", value: model.growth.mood, tint: .green)
            }
            .font(.callout)
            if let moment = model.person.clock.comingUp(model.now) {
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
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Button("쓰다듬기") { model.react(.cuddle) }
                Button("놀기") { model.react(.play) }
                if model.stage == .baby {
                    Button("부르기") { model.react(.hello) }
                } else {
                    Toggle("말 걸기", isOn: $talking).toggleStyle(.button)
                        .onChange(of: talking) { _, on in if on { focus = .talk } }
                }
                Spacer(minLength: 0)
                Menu {
                    more
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .help("캐릭터 옵션").accessibilityLabel("캐릭터 옵션")
            }
            Button { open(.playground) } label: {
                Label("놀이터 · 캐릭터 바꾸기", systemImage: "figure.run")
            }
            .buttonStyle(.borderless)
            if model.playAvailable {
                HStack(spacing: 4) {
                    if model.playsFreely {
                        Button { model.pausePlay() } label: {
                            Label("자유 놀이 멈추기", systemImage: "pause.circle")
                        }.buttonStyle(.borderless)
                    } else {
                        Button { model.onFreePlay?(model.space.character) } label: {
                            Label("화면 전체에서 놀기", systemImage: "play.circle")
                        }.buttonStyle(.borderless)
                    }
                    Spacer(minLength: 0)
                    ExplorationPicker()
                }
            }
            if let action = model.onBoxes, model.prefs.showCompanion {
                if model.hasBoxes, !model.privacy.paused, let show = model.onBoxDetails {
                    Button(action: show) {
                        Label(model.boxDetails, systemImage: model.needsRecording ? "gear" : "viewfinder")
                    }
                    .buttonStyle(.borderless)
                }
                Button(action: action) {
                    HStack {
                        Image(systemName: model.hasBoxes ? "stop.circle" : "square.stack.3d.up")
                        Text(model.boxAction)
                        Spacer()
                    }
                }
                .buttonStyle(.borderless)
                .disabled(!model.hasBoxes && (model.privacy.paused || model.windowStudyStatus != nil))
                if let status = model.detectionStatus {
                    Text(status).hint().lineLimit(2).fixedSize(horizontal: false, vertical: true)
                } else if !model.hasBoxes {
                    Text("화면 기록을 한 번 허용하면 보이는 창의 글줄과 버튼, 카드가 발판이 됩니다.").hint().fixedSize(horizontal: false, vertical: true)
                }
            }
            if let study = model.onStudy, model.prefs.showCompanion {
                Button(action: study) {
                    HStack {
                        Image(systemName: model.windowStudyStatus == nil ? "viewfinder" : "stop.circle")
                        Text(model.windowStudyStatus.map { $0 + " · 중지" } ?? "창에서 자리 찾기…")
                        Spacer()
                    }
                }
                .buttonStyle(.borderless)
                .disabled(model.privacy.paused && model.windowStudyStatus == nil)
                .help("현재 창에서 글자를 가리지 않는 자리를 찾습니다.")
                if let last = model.lastWindowStudy, model.windowStudyStatus == nil {
                    Text(last).hint().lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
            }
            if talking && model.stage != .baby {
                TextField("메시지", text: $words, prompt: Text("\(model.name)에게 할 말"))
                    .textFieldStyle(.roundedBorder).labelsHidden().focused($focus, equals: .talk)
                    .onSubmit {
                        let text = words.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !text.isEmpty else { return }
                        model.speak(String(text.prefix(160)))
                        words = ""
                    }
            }
            if model.stage != .baby, let reaction = model.reaction {
                Text("“\(reaction.text)”").hint().lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(12)
    }

    @ViewBuilder private var more: some View {
        ForEach(model.family) { member in
            Button("\(member.relationship) \(member.name) 부르기") { model.invite(member) }
        }
        if !model.family.isEmpty { Divider() }
        Picker("시점", selection: Binding(get: { model.space.view }, set: { model.space(\.view, $0) })) {
            ForEach(SurfaceView.allCases, id: \.self) { view in Text("\(view.title) 시점").tag(view) }
        }
        .pickerStyle(.inline)
        Toggle(
            "현재 자리에 고정",
            isOn: Binding(get: { model.space.pin }, set: { on in if model.space.pin != on { model.onPin?() } }))
        Toggle(
            "클릭 통과",
            isOn: Binding(get: { !model.space.draggable }, set: { model.space(\.draggable, !$0) }))
        Button("화면으로 부르기") { model.onRecall?() }
        if model.privacy.recordTime || model.privacy.readGeometry || model.hasBoxes || model.privacy.paused {
            Divider()
            Toggle(
                "모든 감지 일시 정지",
                isOn: Binding(get: { model.privacy.paused }, set: { model.set(\Monitoring.paused, $0) }))
        }
        Divider()
        Button("타임라인") { open(.album) }
        Button("활동") { open(.activity) }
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
