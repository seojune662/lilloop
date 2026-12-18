import SwiftUI
import LoopCore
import LoopArt

struct ActivityPage: View {
    @Environment(Model.self) private var model
    @State private var erase = false
    private var monitoring: Monitoring { model.privacy }
    private var enabled: Bool { monitoring.recordTime || monitoring.readGeometry }
    private var status: String {
        if !enabled { return "감지 꺼짐" }
        if monitoring.paused { return "일시 정지됨" }
        if !monitoring.wantsTime && !monitoring.wantsGeometry { return "허용한 앱 없음" }
        if monitoring.wantsSites && !model.trusted { return "사이트 권한 필요" }
        if monitoring.wantsGeometry && !model.trusted && !monitoring.wantsTime { return "권한 대기 중" }
        return "허용한 앱만 감지 중"
    }

    var body: some View {
        let day = model.selectedDay
        let entries = Array(model.game.activities.filter { $0.day == day }.reversed())
        let totals = model.game.totals(on: day)
        HStack(alignment: .top, spacing: 20) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(spacing: 12) {
                        HStack(spacing: 0) {
                            ForEach(ActivityKind.allCases, id: \.self) { kind in
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 4) {
                                        Circle().fill(kind.hue).frame(width: 7, height: 7)
                                        Text(kind.title).caption()
                                    }
                                    Text(Format.duration(totals[kind])).font(.title3.weight(.semibold))
                                        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        GeometryReader { geo in
                            HStack(spacing: 0) {
                                ForEach(ActivityKind.allCases, id: \.self) { kind in
                                    Rectangle().fill(kind.hue)
                                        .frame(width: geo.size.width * totals[kind] / max(1, totals.total))
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.primary.opacity(0.08)).clipShape(Capsule())
                        }
                        .frame(height: 6)
                        .accessibilityHidden(true)
                    }
                    .card()
                    if entries.isEmpty {
                        EmptyNote(
                            symbol: "chart.bar", title: "기록 없음",
                            text: "도구 막대의 +로 직접 기록하거나, 허용한 앱의 사용 시간을 자동으로 모을 수 있습니다."
                        ).card()
                    } else {
                        RowStack(items: entries) { ActivityLine(entry: $0) }.card(2)
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 9) {
                        Label("자동 감지", systemImage: "lock.shield").font(.headline)
                        StatusTag(
                            status, tint: enabled && !monitoring.paused ? .green : .secondary,
                            symbol: monitoring.paused ? "pause.fill" : nil)
                        if !enabled {
                            Text("선택한 앱만 대상입니다. 방문 주소, 입력한 글, 화면 이미지는 저장하지 않습니다.").caption()
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            if monitoring.recordTime {
                                Text("시간 기록: \(model.privacyStatus.isEmpty ? "허용한 앱에서만" : model.privacyStatus)")
                                    .caption()
                            }
                            if monitoring.readGeometry {
                                Text(
                                    "윈도우 위치: \(model.space.usesWholeFloor ? "바닥 전체를 이동 중" : model.trusted ? "허용한 앱에서만" : "손쉬운 사용 권한 필요")"
                                ).caption()
                            }
                        }
                        Button("앱 및 권한…") { model.openSettings?(.privacy) }
                        if enabled {
                            Button(monitoring.paused ? "감지 재개" : "감지 일시 정지") {
                                model.set(\Monitoring.paused, !monitoring.paused)
                            }
                        }
                    }
                    .card()
                    LeisureBudget(total: totals.leisure)
                    HStack {
                        Text("이 Mac에 30일간 보관").caption()
                        Spacer()
                        Button("모두 삭제…") { erase = true }
                            .buttonStyle(.link).font(.subheadline)
                            .disabled(model.game.activities.isEmpty)
                    }
                    .padding(.horizontal, 4)
                }
            }
            .frame(width: 236).scrollBounceBehavior(.basedOnSize)
        }
        .padding(20)
        .navigationSubtitle("\(day.short) \(day.weekday)요일 · 총 \(Format.duration(totals.total))")
        .toolbar {
            ToolbarItemGroup(placement: .principal) {
                ControlGroup {
                    Button {
                        model.selectedDay = day.shifted(-1)
                    } label: {
                        Label("전날", systemImage: "chevron.left")
                    }
                    .disabled(day <= model.today.shifted(1 - Game.retentionDays))
                    Button("오늘") { model.selectedDay = model.today }.disabled(day == model.today)
                    Button {
                        model.selectedDay = day.shifted(1)
                    } label: {
                        Label("다음 날", systemImage: "chevron.right")
                    }
                    .disabled(day >= model.today)
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    model.sheet = .entry(Activity(day: day, label: "", seconds: 900, category: .focus))
                } label: {
                    Label("직접 기록", systemImage: "plus")
                }.help("활동 직접 기록")
            }
        }
        .onAppear {
            model.selectedDay = model.today
            model.refreshTrust?()
        }
        .alert("활동 기록을 모두 삭제하겠습니까?", isPresented: $erase) {
            Button("취소", role: .cancel) {}
            Button("모두 삭제", role: .destructive) {
                model.update { $0.eraseActivities() }
                model.onPermissionChanged?()
                model.notify("활동 기록을 모두 삭제했습니다.")
            }
        } message: {
            Text("최근 30일의 직접 기록과 자동 기록, 성장에 준 영향이 지워집니다. 목표와 앱 권한 설정은 유지됩니다.")
        }
    }
}

private struct LeisureBudget: View {
    @Environment(Model.self) private var model
    let total: Double
    var body: some View {
        let budget = model.privacy.allowanceMinutes
        let over = max(0, Int(total / 60) - budget)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("하루 오락 한도").font(.headline)
                Spacer()
                Stepper(
                    "\(budget)분", value: Binding(get: { budget }, set: { model.set(\Monitoring.allowanceMinutes, $0) }),
                    in: 0...720, step: 5
                ).fixedSize()
            }
            ProgressView(value: min(1, total / max(1, Double(budget) * 60))).tint(over > 0 ? .red : .orange)
            Text(over > 0 ? "한도를 \(over)분 넘겼습니다." : "한도 안의 오락은 점수에 영향을 주지 않습니다.").caption()
            Text("초과 10분마다 마음이 4점, 하루 최대 32점 내려갑니다. 한도를 바꾸면 지난 기록도 다시 계산합니다.")
                .caption().fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }
}

private struct ActivityLine: View {
    @Environment(Model.self) private var model
    let entry: Activity
    var body: some View {
        HStack(spacing: 10) {
            SymbolBadge(entry.category.icon, tint: entry.category.hue, size: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.label).lineLimit(1)
                Text("\(entry.category.title) · \(entry.automatic ? "자동" : "직접 기록")\(entry.edited ? " · 수정됨" : "")")
                    .caption()
            }
            Spacer()
            Text(Format.duration(entry.seconds)).monospacedDigit().foregroundStyle(.secondary)
            IconButton("pencil", "분류와 시간 수정") { model.sheet = .entry(entry) }
        }
        .padding(.vertical, 6).padding(.horizontal, 2)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { model.sheet = .entry(entry) }
    }
}

struct ActivityEditor: View {
    @Environment(Model.self) private var model
    @State var draft: Activity
    @State private var remove = false
    @State private var changedTime = false
    private var wholeSeconds: Int {
        min(86_400, max(draft.seconds > 0 ? 1 : 0, Int(draft.seconds.rounded())))
    }
    private var minutes: Binding<Int> {
        Binding(
            get: { wholeSeconds / 60 },
            set: { value in
                draft.seconds = Double(min(86_400, min(1_440, max(0, value)) * 60 + wholeSeconds % 60))
                changedTime = true
            })
    }
    private var seconds: Binding<Int> {
        Binding(
            get: { wholeSeconds % 60 },
            set: { value in
                draft.seconds = Double(min(86_400, wholeSeconds / 60 * 60 + min(59, max(0, value))))
                changedTime = true
            })
    }
    @FocusState private var writing: Bool
    private var existing: Bool { model.game.activities.contains { $0.id == draft.id } }
    private var allowed: Bool {
        !draft.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && draft.seconds > 0
            && draft.seconds <= 86400
    }

    private func submit() {
        guard allowed else { return }
        let current = model.game.activities.first { $0.id == draft.id }
        model.update { game in
            if let current {
                game.correct(
                    draft.id, category: draft.category, seconds: changedTime ? draft.seconds : current.seconds,
                    label: draft.label)
            } else {
                game.record(draft)
            }
        }
        model.sheet = nil
    }

    var body: some View {
        SheetFrame(title: existing ? "활동 수정" : "활동 기록", width: 420) {
            Form {
                LabeledContent("날짜", value: "\(draft.day.short) \(draft.day.weekday)요일")
                if let detected = draft.detected {
                    LabeledContent("앱", value: draft.label)
                    LabeledContent("자동 분류", value: detected.title)
                } else {
                    TextField("이름", text: $draft.label, prompt: Text("예: 영어 공부, 영상 시청"))
                        .focused($writing)
                        .onChange(of: draft.label) { _, v in if v.count > 64 { draft.label = String(v.prefix(64)) } }
                }
                Picker("분류", selection: $draft.category) {
                    ForEach(ActivityKind.allCases, id: \.self) { kind in
                        Label(kind.title, systemImage: kind.icon).tag(kind)
                    }
                }
                LabeledContent("시간") {
                    HStack(spacing: 4) {
                        TextField("분", value: minutes, format: .number.grouping(.never))
                            .labelsHidden().multilineTextAlignment(.trailing).frame(width: 52)
                        Stepper("분", value: minutes, in: 0...1440).labelsHidden()
                        Text("분").padding(.trailing, 6)
                        TextField("초", value: seconds, format: .number.grouping(.never))
                            .labelsHidden().multilineTextAlignment(.trailing).frame(width: 38)
                            .disabled(wholeSeconds == 86_400)
                        Stepper("초", value: seconds, in: 0...59).labelsHidden().disabled(wholeSeconds == 86_400)
                        Text("초")
                    }
                }
            }
            Text("집중과 휴식은 마음을 올립니다. 오락은 한도를 넘은 만큼만 내리고, 중립은 반영하지 않습니다.")
                .caption().fixedSize(horizontal: false, vertical: true)
        } actions: {
            if existing {
                Button("삭제…", role: .destructive) { remove = true }
            }
            Spacer()
            Button("취소", role: .cancel) { model.sheet = nil }.keyboardShortcut(.cancelAction)
            Button("저장") { submit() }.keyboardShortcut(.defaultAction).disabled(!allowed)
        }
        .onAppear { if !existing { writing = true } }
        .alert("이 활동을 삭제하겠습니까?", isPresented: $remove) {
            Button("취소", role: .cancel) {}
            Button("삭제", role: .destructive) {
                model.update { $0.removeActivity(draft.id) }
                model.sheet = nil
            }
        }
    }
}
