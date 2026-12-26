import SwiftUI
import LoopCore
import LoopArt

struct SheetRouter: View {
    @Environment(Model.self) private var model
    let sheet: Sheet
    var body: some View {
        switch sheet {
        case let .goal(draft): GoalEditor(draft: draft)
        case let .entry(draft): ActivityEditor(draft: draft)
        case .rename:
            NameEditor(name: model.name, child: model.person.childName, grandchild: model.person.grandchildName)
        case .talk: TalkSheet()
        case .growth: GrowthSheet()
        case let .family(event): FamilySheet(event: event)
        case .code: CodeSheet()
        }
    }
}

// MARK: Settings page

/// 사용자 결정(2026-12-19): 설정은 홈, 스토어와 나란히 있는 페이지다. 따로 여는
/// 윈도우 없이 사이드바에서 바로 들어가 바꾼다. One switch at the top chooses
/// the part; each part is a grouped form that takes effect as it is changed.
struct SettingsPage: View {
    @Environment(Model.self) private var model
    /// A form wider than this reads as two far-apart columns.
    private let measure: CGFloat = 640
    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            Picker("설정 분류", selection: $model.settingsPane) {
                ForEach(SettingsPane.shown, id: \.self) { pane in Text(pane.title).tag(pane) }
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            .padding(.top, 14).padding(.bottom, 2)
            GeometryReader { geo in
                Group {
                    switch model.settingsPane {
                    case .general: GeneralPane()
                    case .desktop: DesktopPane()
                    case .growth: GrowthPane()
                    case .privacy: PrivacyPane()
                    }
                }
                .formStyle(.grouped)
                // The margins grow, not the frame: the scroller stays at the window's edge.
                .contentMargins(.horizontal, max(0, (geo.size.width - measure) / 2), for: .scrollContent)
            }
        }
    }
}

private struct GeneralPane: View {
    @Environment(Model.self) private var model
    @State private var login = Background.opensAtLogin
    @State private var problem: String?
    var body: some View {
        Form {
            Section {
                Toggle(
                    isOn: Binding(
                        get: { login },
                        set: { on in
                            do {
                                try Background.setOpensAtLogin(on)
                                problem = nil
                            } catch {
                                problem = error.localizedDescription
                            }
                            login = Background.opensAtLogin
                        })
                ) {
                    Text("로그인 시 열기")
                    Text("로그인하면 윈도우 없이 캐릭터와 메뉴 막대의 ∞만 시작합니다.")
                }
                .disabled(!Background.packaged)
                if !Background.packaged {
                    Text("패키지된 LIL LOOP.app에서 실행할 때 설정할 수 있습니다.").caption()
                } else if let problem {
                    HStack {
                        Text("로그인 항목을 바꾸지 못했습니다. \(problem)").caption()
                        Spacer()
                        Button("로그인 항목 열기…") { Background.openLoginItems() }.controlSize(.small)
                    }
                }
                if Feature.journal || (model.grows && model.game.announcesGrowth) {
                Toggle(
                    "알림",
                    isOn: Binding(
                        get: { model.prefs.alerts == true },
                        set: { on in
                            guard on else { return model.set(\Preferences.alerts, false) }
                            Task {
                                let granted = await Background.requestAlerts()
                                model.set(\Preferences.alerts, granted)
                                if !granted { model.notify("시스템 설정 → 알림에서 LIL LOOP를 허용하십시오.") }
                            }
                        })
                )
                .disabled(!Background.packaged)
                Text(Feature.journal ? "집중 타이머가 끝나거나 새 성장 단계에 도달하면 알립니다." : "새 성장 단계에 도달하면 알립니다.").caption()
                }
            } header: {
                Text("백그라운드")
            } footer: {
                Text(
                    "윈도우를 닫아도 캐릭터는 화면에 남고, 메뉴 막대의 ∞에서 계속 쓸 수 있습니다. ∞가 보이지 않으면 메뉴 막대에 자리가 모자란 것입니다. 앱을 다시 열거나 캐릭터를 우클릭해 ‘LIL LOOP 열기’를 고르십시오. 완전히 끝내려면 ⌘Q를 누릅니다."
                )
                .caption().frame(maxWidth: .infinity, alignment: .leading)
            }
            if model.actor != .original, model.game.offersGrowth {
                Section {
                    LabeledContent("아기의 성장") {
                        HStack {
                            Text("성장 중").foregroundStyle(.secondary)
                            Button("변경…") { model.editIdentity() }
                        }
                    }
                } footer: {
                    Text("내 캐릭터에 있는 아기가 자라고 있습니다. 지금 쓰는 캐릭터는 달라지지 않습니다. 끄려면 변경…을 누르십시오.")
                        .caption().frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Section("데이터") {
                LabeledContent("저장 위치") {
                    Button("Finder에서 보기") { NSWorkspace.shared.open(LocalStore.live.directory) }
                }
                if Feature.journal {
                    LabeledContent("활동 기록") {
                        Button("활동 열기") {
                            model.showWindow?()
                            model.page = .activity
                        }
                    }
                }
            }
            UpdateSection()
        }
    }
}

/// 사용자 결정(2026-12-19): 설정에서 바로, 원하는 대로 바꾼다. Every switch has the
/// name it has on 홈 and in the menus, and one line under it saying what it does.
private struct DesktopPane: View {
    @Environment(Model.self) private var model
    @State private var size = 132.0
    private func pref<V>(_ key: WritableKeyPath<Preferences, V>) -> Binding<V> {
        Binding(get: { model.prefs[keyPath: key] }, set: { model.set(key, $0) })
    }
    private func space(_ key: WritableKeyPath<DesktopOptions, Bool>) -> Binding<Bool> {
        Binding(get: { model.space[keyPath: key] }, set: { model.space(key, $0) })
    }
    private func line(_ title: String, _ note: String? = nil, _ value: Binding<Bool>) -> some View {
        Toggle(isOn: value) {
            Text(title)
            if let note { Text(note) }
        }
    }
    var body: some View {
        Form {
            Section("캐릭터") {
                line("화면에 표시", "끄면 캐릭터를 숨깁니다. 여기와 메뉴 막대의 ∞에서 다시 켭니다.", pref(\Preferences.showCompanion))
                LabeledContent("캐릭터") {
                    Picker("캐릭터", selection: Binding(get: { model.member }, set: { model.use($0) })) {
                        ForEach(model.members) { Text($0.title).tag($0) }
                    }
                    .labelsHidden().fixedSize()
                    Button("스토어 열기") {
                        model.showWindow?()
                        model.page = .store
                    }
                }
                LabeledContent("크기") {
                    HStack {
                        Slider(value: $size, in: Preferences.sizes, step: Preferences.sizeStep)
                            .frame(width: 180).accessibilityLabel("캐릭터 크기")
                            .onChange(of: size) { _, value in model.resize(to: value) }
                            // It can also change in the figure's menu or under a pinch.
                            .onChange(of: model.prefs.size) { _, value in if value != size { size = value } }
                        Text("\(Int(size))").monospacedDigit().foregroundStyle(.secondary).frame(width: 30)
                    }
                }
                Picker(selection: Binding(get: { model.space.view }, set: { model.space(\.view, $0) })) {
                    ForEach(SurfaceView.allCases.reversed(), id: \.self) { view in
                        Text(view.subtitle).tag(view)
                    }
                } label: {
                    Text("보는 방향")
                    Text("옆에서 보면 창 위를 걷고, 위에서 보면 화면을 바닥처럼 씁니다.")
                }
                Picker("디스플레이", selection: pref(\Preferences.displayID)) {
                    Text("기본 화면").tag(UInt32?.none)
                    ForEach(NSScreen.screens, id: \.loopDisplayID) { screen in
                        Text(screen.localizedName).tag(screen.loopDisplayID)
                    }
                }
            }
            Section("움직임") {
                line(
                    "돌아다니기", model.roamingNote ?? "스스로 걸어 다닙니다. 끄면 놓아 둔 자리에 머뭅니다.",
                    Binding(get: { model.roams }, set: { model.setRoaming($0) })
                )
                .disabled(model.roamingNote != nil)
                if model.roams {
                    Picker("다니는 범위", selection: pref(\Preferences.roaming)) {
                        Text("화면 전체").tag(Roaming.wander)
                        Text("한쪽에서만").tag(Roaming.corner)
                    }
                }
                line(
                    "커서 따라오기", "커서가 멈추면 근처로 와서 놉니다. 끄면 갈 곳을 스스로 고릅니다.",
                    Binding(get: { model.followsPointer }, set: { model.space(\.followsCursor, $0) })
                )
                .disabled(!model.explores)
                if model.space.view == .floor {
                    line(
                        "화면 전체를 걸어 다니기", "중력을 끄고 화면 전체를 위에서 본 바닥으로 씁니다.",
                        Binding(
                            get: { model.space.usesWholeFloor },
                            set: { model.space(\.floorEdgeOnly, !$0) }))
                }
                line(
                    "자리에 고정", "지금 자리에서 움직이지 않습니다. 돌아다니기를 켜면 풀립니다.",
                    Binding(
                        get: { model.space.pin },
                        set: { on in if model.space.pin != on { model.onPin?() } }))
                Picker(selection: pref(\Preferences.sitOnLeft)) {
                    Text("왼쪽 아래").tag(true)
                    Text("오른쪽 아래").tag(false)
                } label: {
                    Text("시작 위치")
                    Text("‘처음 자리로 부르기’를 하면 돌아가는 자리입니다.")
                }
                line("동작 줄이기", "걷기와 뛰기, 개인기를 멈추고 가만히 있습니다.", pref(\Preferences.reduceMotion))
            }
            Section("장난") {
                line("장난 모드", "옆에 있는 스크롤 막대를 잡아당겨 실제로 스크롤합니다. 누르기, 선택, 입력은 하지 않습니다.", space(\.meddles))
                if model.space.meddles {
                    if !model.trusted {
                        LabeledContent("손쉬운 사용 권한") {
                            HStack {
                                StatusTag("필요", tint: .orange)
                                Button("시스템 설정 열기…") { model.requestTrust?() }.controlSize(.small)
                            }
                        }
                    }
                    Text("스크롤 위치만 바꿉니다. 직접 스크롤하거나 마우스를 누르면 바로 놓고, ‘개인정보 보호’에서 끈 앱은 건드리지 않습니다.")
                        .caption().fixedSize(horizontal: false, vertical: true)
                    if let note = model.mischiefSightNote {
                        Text(note).caption().fixedSize(horizontal: false, vertical: true)
                    }
                }
                line(
                    "거친 장난 허용",
                    model.member.talks
                        ? "넘어졌다가 일어날 때 욕을 합니다."
                        : "다 자란 캐릭터가 가끔 가운뎃손가락 같은 거친 동작을 합니다.", pref(\Preferences.cheeky))
            }
            Section {
                line("드래그해서 옮기기", "끄면 캐릭터 위의 클릭이 뒤에 있는 앱으로 통과합니다.", space(\.draggable))
                // 감스트 also talks where he cannot be picked up.
                if model.member.talks {
                    line("소리", "캐릭터가 하는 말과, 들고 놓을 때 나는 소리입니다.", space(\.sounds))
                } else {
                    line("들고 놓을 때 소리", nil, space(\.sounds)).disabled(!model.space.draggable)
                }
                line("창 위에 올라가기", "창의 윗변을 발판으로 씁니다.", space(\.snap))
                    .disabled(model.space.usesWholeFloor || !model.space.draggable)
                if let action = model.onBoxes {
                    if model.linkedWindow {
                        Button("창 연결 해제", action: action)
                    } else {
                        line(
                            "창 안의 글자와 버튼도 밟기",
                            "보이는 창의 글줄과 버튼을 발판으로 씁니다. 읽는 방법은 ‘개인정보 보호’에서 고릅니다.",
                            Binding(get: { model.hasBoxes }, set: { on in if on != model.hasBoxes { action() } })
                        )
                        .disabled(
                            !model.hasBoxes
                                && (!model.prefs.showCompanion || model.privacy.paused
                                    || model.windowStudyStatus != nil)
                        )
                    }
                    if let status = model.detectionStatus {
                        if !model.privacy.paused, model.prefs.showCompanion, let show = model.onBoxDetails {
                            Button(model.needsRecording ? model.boxDetails : "밟을 수 있는 곳 보기", action: show)
                        }
                        Text(status).caption().fixedSize(horizontal: false, vertical: true)
                    }
                }
            } header: {
                Text("마우스와 발판")
            } footer: {
                Text(
                    model.space.draggable
                        ? "끌면 아래쪽 발판에 선이 나타납니다. 놓으면 중력으로 떨어지고, 두 번 클릭하면 뜁니다."
                        : "캐릭터를 클릭하면 뒤에 있는 앱으로 통과합니다."
                )
                .caption().frame(maxWidth: .infinity, alignment: .leading)
            }
            Section {
                HStack {
                    Button("처음 자리로 부르기") { model.onRecall?() }
                    Button("손 뻗기 미리보기") { model.onPreview?() }
                        .disabled(!model.prefs.showCompanion)
                        .help("다른 앱을 읽지 않고 LIL LOOP 윈도우 안에서만 움직입니다.")
                    Spacer()
                }
            }
        }
        .onAppear { size = model.prefs.size }
    }
}

private struct GrowthPane: View {
    @Environment(Model.self) private var model
    var body: some View {
        Form {
            Section("프로필") {
                HStack(spacing: 12) {
                    Avatar(size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.name).font(.headline)
                        Text("\(model.stage.title) · \(model.person.clock.label(model.now))").caption()
                    }
                    Spacer()
                    Button("이름…") {
                        model.showWindow?()
                        model.sheet = .rename
                    }
                    Button("프로필 편집…") { model.editIdentity() }
                }
                Text("모습, 내 사진, 배경, 시점과 성장 속도를 다시 정할 수 있습니다.").caption()
            }
            Section {
                Picker(
                    "성장 속도",
                    selection: Binding(get: { model.person.clock.pace }, set: { model.changePace($0) })
                ) {
                    ForEach(Pace.allCases, id: \.self) { pace in Text(pace.title).tag(pace) }
                }
                if let next = model.stage.next {
                    LabeledContent(
                        "\(next.firstYear)세까지",
                        value: "약 \(Format.until(model.person.clock.date(at: next.firstYear), now: model.now))")
                }
            } footer: {
                Text("현재 나이는 유지되고 바꾼 순간부터 새 속도가 적용됩니다. 앱을 꺼 둔 동안에도 시간은 흐릅니다.")
                    .caption().frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

// MARK: Sheets

private struct NameEditor: View {
    @Environment(Model.self) private var model
    @State var name: String
    @State var child: String
    @State var grandchild: String
    private func clean(_ value: String) -> String {
        String(value.trimmingCharacters(in: .whitespacesAndNewlines).prefix(10))
    }
    private var valid: Bool { ![name, child, grandchild].contains { clean($0).isEmpty } }
    private func save() {
        guard valid else { return }
        model.update {
            $0.companion.name = clean(name)
            $0.companion.childName = clean(child)
            $0.companion.grandchildName = clean(grandchild)
        }
        model.sheet = nil
    }
    var body: some View {
        SheetFrame(title: "이름", width: 360) {
            Form {
                field("이름", $name)
                if Feature.journal, model.person.has(.birth) { field("딸", $child) }
                if Feature.journal, model.person.has(.grandchild) { field("손주", $grandchild) }
            }
            Text("열 글자까지 입력할 수 있습니다.").caption()
        } actions: {
            Spacer()
            Button("취소", role: .cancel) { model.sheet = nil }.keyboardShortcut(.cancelAction)
            Button("저장") { save() }.keyboardShortcut(.defaultAction).disabled(!valid)
        }
    }
    private func field(_ label: String, _ value: Binding<String>) -> some View {
        TextField(label, text: value)
            .onSubmit { save() }
            .onChange(of: value.wrappedValue) { _, v in
                if v.count > 10 { value.wrappedValue = String(v.prefix(10)) }
            }
    }
}

private struct TalkSheet: View {
    @Environment(Model.self) private var model
    @State private var words = ""
    @FocusState private var typing: Bool
    private var meaningful: Bool { !words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private func send() {
        guard meaningful else { return }
        model.sheet = nil
        model.speak(words)
    }
    var body: some View {
        SheetFrame(title: "\(model.name)에게 말 걸기", width: 380) {
            TextField("메시지", text: $words, prompt: Text("오늘 기분은 어때?"))
                .textFieldStyle(.roundedBorder).focused($typing).onSubmit { send() }
                .onChange(of: words) { _, value in
                    if value.count > 160 { words = String(value.prefix(160)) }
                }
            HStack(spacing: 6) {
                quick(.hello, "인사")
                quick(.pep, "응원 부탁")
                quick(.tease, model.game.mayTease(at: model.now) ? "거친 장난" : "장난")
            }
            Text("짧은 한국어 표현을 이 Mac에서 알아듣습니다. 대화 내용은 저장하지 않습니다.")
                .caption().fixedSize(horizontal: false, vertical: true)
        } actions: {
            Spacer()
            Button("취소", role: .cancel) { model.sheet = nil }.keyboardShortcut(.cancelAction)
            Button("보내기") { send() }.keyboardShortcut(.defaultAction).disabled(!meaningful)
        }
        .onAppear { typing = true }
    }
    private func quick(_ action: Conversation, _ title: String) -> some View {
        Button(title) {
            model.sheet = nil
            model.react(action)
        }
        .controlSize(.small)
    }
}

private struct GrowthSheet: View {
    @Environment(Model.self) private var model
    var body: some View {
        let growth = model.growth
        SheetFrame(title: "친밀도와 마음", width: 440) {
            Form {
                Section {
                    LabeledContent("친밀도", value: "\(growth.bond)")
                    LabeledContent("완료한 목표", value: "\(growth.completions)회")
                } footer: {
                    Text("15에서 시작합니다. 목표 완료마다 5점, 함께 놀 때마다 2점이 오르고 각각 하루 세 번까지 반영됩니다.")
                        .caption().frame(maxWidth: .infinity, alignment: .leading)
                }
                Section {
                    LabeledContent("마음", value: "\(growth.mood) · \(growth.disposition.title)")
                    LabeledContent("오늘 집중", value: "+\(growth.effortToday)")
                    LabeledContent("오늘 휴식", value: "+\(growth.restToday)")
                    LabeledContent("오락 한도 초과", value: "\(growth.excessToday)분")
                } footer: {
                    Text(
                        "72를 기준으로 최근 7일을 반영하고 지난날의 영향은 하루에 68%씩 남습니다. 목표 완료 +6, 함께 놀기 +1(각 3회), 집중 15분마다 +2, 휴식 15분마다 +1(각 4회), 초과 오락 10분마다 −4(8회)."
                    )
                    .caption().frame(maxWidth: .infinity, alignment: .leading)
                }
                Section {
                    LabeledContent("성향", value: growth.character)
                } footer: {
                    Text(growth.reflection).caption().frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .formStyle(.grouped).scrollDisabled(true)
            .padding(.horizontal, -20)
            .frame(height: 452)
        } actions: {
            Button("활동 보기") {
                model.sheet = nil
                model.page = .activity
            }
            Spacer()
            Button("완료") { model.sheet = nil }.keyboardShortcut(.defaultAction)
        }
    }
}
