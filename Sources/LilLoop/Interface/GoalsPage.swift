import SwiftUI
import LoopCore
import LoopArt

struct GoalRow: View {
    @Environment(Model.self) private var model
    let goal: Goal
    var compact = false
    var history = false
    private var complete: Bool { goal.isDone(model.today) }
    private var timing: Bool { model.game.timer?.goalID == goal.id }

    var body: some View {
        HStack(spacing: 10) {
            if !history {
                Button {
                    model.toggle(goal)
                } label: {
                    Image(systemName: complete ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 17))
                        .foregroundStyle(complete ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.tertiary))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(goal.title) \(complete ? "완료 취소" : "완료")")
                .help(complete ? "완료 취소" : "완료로 표시")
            }
            SymbolBadge(goal.habit.symbol, tint: goal.habit.tint, size: compact ? 20 : 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(goal.title).lineLimit(1)
                    .strikethrough(complete && !history)
                    .foregroundStyle(complete && !history ? .secondary : .primary)
                if !compact { Text(detail).caption().lineLimit(1) }
            }
            Spacer(minLength: 4)
            if timing {
                Image(systemName: "timer").foregroundStyle(Color.accentColor).help("타이머 진행 중")
            } else if !history && goal.minutes > 0 && !complete {
                Button {
                    model.start(goal)
                } label: {
                    Label("\(goal.minutes)분", systemImage: "play.fill")
                }
                .controlSize(.small).help("타이머 시작")
            }
            Menu {
                actions
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel("\(goal.title) 동작")
        }
        .padding(.vertical, compact ? 5 : 7).padding(.horizontal, 2)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { edit() }
        .contextMenu { actions }
        .background(LedgeMark())
    }

    private var detail: String {
        var parts = [goal.repeats ? "매일" : "한 번"]
        if goal.minutes > 0 { parts.append("\(goal.minutes)분") }
        if goal.repeats && !history && goal.streak(model.today) > 0 {
            parts.append("\(goal.streak(model.today))일 연속")
        } else if !goal.completed.isEmpty {
            parts.append("\(goal.completed.count)회 완료")
        }
        parts.append(goal.habit.lesson)
        return parts.joined(separator: " · ")
    }

    private func edit() {
        model.showWindow?()
        model.sheet = .goal(goal)
    }

    @ViewBuilder private var actions: some View {
        Button("편집…") { edit() }
        if !history && goal.minutes > 0 && !complete && model.game.timer == nil {
            Button("\(goal.minutes)분 타이머 시작") { model.start(goal) }
        }
        Divider()
        Button(goal.archived ? "보관 해제" : "보관") {
            var revised = goal
            revised.archived.toggle()
            model.update { $0.saveGoal(revised) }
        }
    }
}

struct TimerStrip: View {
    @Environment(Model.self) private var model
    let timer: FocusTimer
    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 8) {
                Image(systemName: "timer").foregroundStyle(Color.accentColor)
                Text(Format.countdown(timer.remaining(model.now))).font(.body.weight(.semibold)).monospacedDigit()
                Text(model.game.goals.first(where: { $0.id == timer.goalID })?.title ?? "")
                    .foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 4)
                TimerControls(timer: timer)
            }
            ProgressView(value: min(1, max(0, 1 - timer.remaining(model.now) / timer.total)))
        }
        .card()
    }
}

struct TimerControls: View {
    @Environment(Model.self) private var model
    let timer: FocusTimer
    var body: some View {
        HStack(spacing: 6) {
            Button {
                model.tick(force: true)
                model.update { $0.timer?.toggle(at: model.now) }
            } label: {
                Image(systemName: timer.running ? "pause.fill" : "play.fill")
            }
            .help(timer.running ? "일시 정지" : "계속")
            .accessibilityLabel(timer.running ? "일시 정지" : "계속")
            Button {
                model.update { $0.timer = nil }
            } label: {
                Image(systemName: "stop.fill")
            }
            .help("타이머 중지").accessibilityLabel("타이머 중지")
        }
        .controlSize(.small)
    }
}

struct GoalsPage: View {
    @Environment(Model.self) private var model
    @State private var archived = false

    var body: some View {
        let active = model.goals
        let finished = active.filter { $0.isDone(model.today) }.count
        let rows = archived ? model.game.goals.filter { !$0.visible(on: model.today) } : active
        HStack(alignment: .top, spacing: 20) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if rows.isEmpty {
                        if archived {
                            EmptyNote(
                                symbol: "archivebox", title: "보관한 목표 없음",
                                text: "보관한 목표와 끝난 일회성 목표가 여기에 표시됩니다."
                            ).card()
                        } else {
                            VStack(alignment: .leading, spacing: 0) {
                                Text("추천 목표").caption().padding(.bottom, 4)
                                RowStack(items: Suggestion.defaults) { SuggestionRow(suggestion: $0) }
                            }
                            .card()
                        }
                    } else {
                        RowStack(items: rows) { GoalRow(goal: $0, history: archived) }.card(2)
                    }
                    if !archived {
                        Text("지킨 목표의 종류에 따라 \(model.name.possessive) 성향이 달라집니다. 행을 두 번 클릭하면 편집할 수 있습니다.")
                            .caption().fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4)
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            VStack(spacing: 14) {
                FocusCard()
                WeekShelf()
            }
            .frame(width: 236)
        }
        .padding(20)
        .navigationSubtitle(
            active.isEmpty ? "\(model.today.short) \(model.today.weekday)요일" : "오늘 \(finished)/\(active.count)"
        )
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("보기", selection: $archived) {
                    Text("오늘").tag(false)
                    Text("보관함").tag(true)
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 150)
            }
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

private struct WeekShelf: View {
    @Environment(Model.self) private var model
    var body: some View {
        let days = (-6...0).map { model.today.shifted($0) }
        let goalDays = Set(model.game.goals.flatMap(\.completed))
        VStack(alignment: .leading, spacing: 10) {
            Text("최근 7일").font(.headline)
            HStack(spacing: 0) {
                ForEach(days) { day in
                    let done = goalDays.contains(day)
                    VStack(spacing: 5) {
                        Text(day.weekday).font(.caption)
                            .foregroundStyle(day == model.today ? .primary : .secondary)
                        ZStack {
                            Circle().fill(done ? Color.accentColor : Color.primary.opacity(0.07))
                            if done {
                                Image(systemName: "checkmark").font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.white)
                            } else {
                                Text("\(day.raw % 100)").font(.system(size: 9.5)).foregroundStyle(.secondary)
                            }
                        }
                        .frame(width: 20, height: 20)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(day.short) \(done ? "완료" : "기록 없음")")
                }
            }
        }
        .card()
    }
}

private struct FocusCard: View {
    @Environment(Model.self) private var model
    var body: some View {
        let timer = model.game.timer
        let active = model.game.goals.first { $0.id == timer?.goalID }
        let suggested = model.goals.first { $0.minutes > 0 && !$0.isDone(model.today) }
        VStack(alignment: .leading, spacing: 10) {
            Label("집중 타이머", systemImage: "timer").font(.headline)
            if let timer {
                Text(Format.countdown(timer.remaining(model.now)))
                    .font(.system(size: 34, weight: .semibold)).monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .center)
                ProgressView(value: min(1, max(0, 1 - timer.remaining(model.now) / timer.total)))
                HStack {
                    Text(active?.title ?? "").caption().lineLimit(1)
                    Spacer(minLength: 4)
                    TimerControls(timer: timer)
                }
                Text(timer.running ? "시간이 끝나면 목표가 완료됩니다." : "일시 정지됨").caption()
            } else {
                Text("타이머가 도는 동안 캐릭터는 돌아다니지 않습니다.").hint()
                    .fixedSize(horizontal: false, vertical: true)
                if let suggested {
                    Button {
                        model.start(suggested)
                    } label: {
                        Label("\(suggested.minutes)분 시작", systemImage: "play.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    Text(suggested.title).caption().lineLimit(1)
                } else {
                    Button {
                        model.addGoal(title: "25분 집중하기", habit: .work, minutes: 25)
                    } label: {
                        Label("집중 목표 만들기…", systemImage: "plus").frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .card()
    }
}

struct GoalEditor: View {
    @Environment(Model.self) private var model
    @State var draft: Goal
    @State private var confirmDelete = false
    @FocusState private var writing: Bool
    private var existing: Bool { model.game.goals.contains { $0.id == draft.id } }
    private var valid: Bool { !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private func commit() {
        guard valid else { return }
        model.update { $0.saveGoal(draft) }
        model.sheet = nil
    }
    var body: some View {
        SheetFrame(title: existing ? "목표 편집" : "새 목표", width: 440) {
            Form {
                TextField("제목", text: $draft.title, prompt: Text("예: 잠들기 전 책 읽기"))
                    .focused($writing)
                    .onSubmit { commit() }
                    .onChange(of: draft.title) { _, value in
                        if value.count > 50 { draft.title = String(value.prefix(50)) }
                    }
                Picker("종류", selection: $draft.habit) {
                    ForEach(Habit.allCases, id: \.self) { habit in
                        Label("\(habit.label) — \(habit.lesson)", systemImage: habit.symbol).tag(habit)
                    }
                }
                Picker("반복", selection: $draft.repeats) {
                    Text("매일").tag(true)
                    Text("한 번만").tag(false)
                }
                .pickerStyle(.segmented).fixedSize()
                .disabled(!draft.completed.isEmpty)
                LabeledContent("집중 타이머") {
                    HStack(spacing: 8) {
                        Toggle(
                            "집중 타이머", isOn: Binding(get: { draft.minutes > 0 }, set: { draft.minutes = $0 ? 25 : 0 })
                        )
                        .labelsHidden().toggleStyle(.switch).controlSize(.small)
                        if draft.minutes > 0 {
                            Stepper("\(draft.minutes)분", value: $draft.minutes, in: 1...180).fixedSize()
                        }
                    }
                }
            }
            Text(
                draft.minutes > 0
                    ? "이 목표를 지키면 \(draft.habit.lesson) 성향이 쌓입니다. 타이머를 시작하면 시간이 끝날 때 자동으로 완료됩니다."
                    : "이 목표를 지키면 \(draft.habit.lesson) 성향이 쌓입니다."
            )
            .caption().fixedSize(horizontal: false, vertical: true)
        } actions: {
            if existing {
                Button("삭제…", role: .destructive) { confirmDelete = true }
                Button(draft.archived ? "보관 해제" : "보관") {
                    draft.archived.toggle()
                    commit()
                }
            }
            Spacer()
            Button("취소", role: .cancel) { model.sheet = nil }.keyboardShortcut(.cancelAction)
            Button(existing ? "저장" : "추가") { commit() }
                .keyboardShortcut(.defaultAction).disabled(!valid)
        }
        .onAppear { if draft.title.isEmpty { writing = true } }
        .alert("이 목표를 삭제하겠습니까?", isPresented: $confirmDelete) {
            Button("취소", role: .cancel) {}
            Button("삭제", role: .destructive) {
                model.update { $0.deleteGoal(draft.id) }
                model.sheet = nil
            }
        } message: {
            Text("완료 기록과 성장에 준 영향도 함께 지워집니다. 기록을 남기려면 보관하십시오.")
        }
    }
}
