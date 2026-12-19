import SwiftUI
import UniformTypeIdentifiers
import LoopCore

/// App exclusions apply to both the screen reader and the optional AX source.
struct PrivacyPane: View {
    @Environment(Model.self) private var model
    @State private var rule: AppRule?
    @State private var failed = false
    /// Asking macOS is cheap and never prompts; it is asked again whenever
    /// the player comes back, which is when System Settings may have changed it.
    @State private var recording = CGPreflightScreenCaptureAccess()
    /// Something that is switched on cannot work without it.
    private var needsTrust: Bool {
        model.space.meddles || model.privacy.readGeometry || (model.hasBoxes && !model.readsScreen)
            || model.privacy.rules.contains { $0.usesSites && !$0.excluded }
    }
    /// 화면 기록 is needed only when windows are captured.
    private var needsRecording: Bool { model.hasBoxes && model.readsScreen }
    private func choose(_ reader: PlatformReader) {
        guard reader != model.privacy.reader else { return }
        // Saved first: macOS may ask to quit and reopen after a grant.
        model.set(\Monitoring.platformReader, reader)
        if reader == .screen, !CGPreflightScreenCaptureAccess() {
            _ = CGRequestScreenCaptureAccess()
        } else if reader == .access, !AXIsProcessTrusted() {
            model.requestTrust?()
        }
        recording = CGPreflightScreenCaptureAccess()
    }
    private func state(_ granted: Bool, needed: Bool) -> StatusTag {
        if granted { return StatusTag("허용됨", tint: .green) }
        return needed ? StatusTag("필요", tint: .orange) : StatusTag("꺼짐")
    }
    private func toggle(_ key: WritableKeyPath<Monitoring, Bool>) -> Binding<Bool> {
        Binding(get: { model.privacy[keyPath: key] }, set: { model.set(key, $0) })
    }
    var body: some View {
        let observance = model.privacy
        Form {
            // 사용자 결정(2026-12-19, UI·UX 개선): 무엇이 허용되어 있는지 한곳에서 보인다.
            Section {
                LabeledContent {
                    HStack {
                        state(model.trusted, needed: needsTrust)
                        if !model.trusted, let ask = model.requestTrust {
                            Button("시스템 설정 열기…", action: ask).controlSize(.small)
                        }
                    }
                } label: {
                    Text("손쉬운 사용")
                    Text("장난 모드, 창 안의 글자와 버튼 찾기, 아래에서 허용한 앱의 위치 읽기에 씁니다.")
                }
                LabeledContent {
                    HStack {
                        state(recording, needed: needsRecording)
                        if !recording, needsRecording {
                            Button("시스템 설정 열기…") {
                                if let url = URL(
                                    string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
                                {
                                    NSWorkspace.shared.open(url)
                                }
                            }
                            .controlSize(.small)
                        }
                    }
                } label: {
                    Text("화면 기록")
                    Text(
                        recording || needsRecording
                            ? "창 안을 화면 기록으로 읽을 때 씁니다. 허용한 뒤 앱을 다시 열어야 할 수 있습니다."
                            : "‘읽는 방법’에서 화면 기록을 고를 때만 macOS가 허용을 묻습니다.")
                }
            } header: {
                Text("macOS 권한")
            } footer: {
                Text("어느 것도 허용하지 않아도 캐릭터는 화면 바닥과 창의 윗변 위에서 움직입니다.")
                    .caption().frame(maxWidth: .infinity, alignment: .leading)
            }
            Section {
                if Feature.journal {
                    Toggle("앱 사용 시간 기록", isOn: toggle(\Monitoring.recordTime))
                    Text("앞에 있는 허용 앱의 이름과 ID, 날짜, 분류, 누적 시간만 이 Mac에 30일간 보관합니다. 기본적으로 2분 동안 입력이 없으면 기록을 멈춥니다.")
                        .caption().fixedSize(horizontal: false, vertical: true)
                }
                Toggle(isOn: toggle(\Monitoring.readGeometry)) {
                    Text("윈도우와 상자 위치 읽기")
                    Text("손쉬운 사용으로, 아래에서 허용한 앱의 버튼과 상자 위치를 찾습니다. 창의 바깥 테두리는 권한 없이도 확인합니다.")
                }
                if #available(macOS 15.2, *) {
                    if let action = model.onBoxes {
                        if model.linkedWindow {
                            Button("창 연결 해제", action: action)
                        } else {
                            Toggle(
                                isOn: Binding(
                                    get: { model.hasBoxes }, set: { on in if on != model.hasBoxes { action() } })
                            ) {
                                Text("창 안의 글자와 버튼도 밟기")
                                Text("보이는 창의 글줄과 버튼 위치를 이 Mac에서 찾습니다. 화면이나 글자 내용은 저장하거나 전송하지 않습니다.")
                            }
                            .disabled(!model.hasBoxes && (model.privacy.paused || !model.prefs.showCompanion))
                            // 사용자 결정(2026-12-20): 손쉬운 사용이 기본, 화면 기록은 고를 수 있게.
                            if model.hasBoxes {
                                Picker(selection: Binding(get: { model.privacy.reader }, set: { choose($0) })) {
                                    Text("손쉬운 사용").tag(PlatformReader.access)
                                    Text("화면 기록").tag(PlatformReader.screen)
                                } label: {
                                    Text("읽는 방법")
                                    Text(
                                        model.privacy.reader == .screen
                                            ? "창을 찍어 재므로 그림으로만 그린 카드, 사진, 캔버스 안도 찾습니다. 배터리를 더 쓰고 화면 공유 표시가 켜집니다."
                                            : "각 앱에 버튼과 글의 위치만 묻습니다. 화면 공유 표시가 없고 배터리를 덜 씁니다. Chrome, Slack, VS Code 같은 앱은 위치를 알려 주도록 깨우며, 그 앱이 조금 더 일합니다."
                                    )
                                }
                            }
                        }
                        if let status = model.detectionStatus {
                            if !observance.paused, model.prefs.showCompanion, let show = model.onBoxDetails {
                                Button(model.needsRecording ? model.boxDetails : "밟을 수 있는 곳 보기", action: show)
                            }
                            Text(status).caption().fixedSize(horizontal: false, vertical: true)
                        } else if let single = model.onSingleWindow {
                            Button("창 하나만 허용하기…", action: single)
                                .disabled(model.privacy.paused || !model.prefs.showCompanion)
                        }
                    }
                }
            } header: {
                Text("화면 읽기")
            } footer: {
                Text(
                    (Feature.journal ? "허용하지 않아도 목표와 타이머, 직접 적은 활동으로 자랍니다. " : "")
                        + "아래에서 끈 앱은 어떤 읽기에서도 빠집니다. ‘글자를 가리지 않는 자리 찾기’는 앞쪽 창이나 직접 고른 창을 최대 두 번 분석하며, Codex CLI를 직접 고른 경우에만 후보 정보를 전송합니다."
                )
                .caption().frame(maxWidth: .infinity, alignment: .leading)
            }
            Section {
                if observance.rules.isEmpty {
                    Text(
                        Feature.journal
                            ? "허용한 앱이 없습니다. Safari나 Chrome을 추가하면 등록한 사이트만 분류할 수도 있습니다."
                            : "허용한 앱이 없습니다. 여기에 추가한 앱만 손쉬운 사용으로 위치를 읽습니다. 장난 모드는 이 목록과 상관없이 스크롤 막대를 찾습니다."
                    )
                        .hint().fixedSize(horizontal: false, vertical: true)
                } else {
                    ForEach(observance.rules) { item in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.name).lineLimit(1)
                                Text(summary(item)).caption().lineLimit(1)
                            }
                            Spacer()
                            Toggle(
                                "\(item.name) 감지",
                                isOn: Binding(
                                    get: { !item.excluded },
                                    set: { on in
                                        var revised = item
                                        revised.excluded = !on
                                        store(revised)
                                    })
                            )
                            .labelsHidden().toggleStyle(.switch).controlSize(.small)
                            .help(item.excluded ? "이 앱의 감지 다시 켜기" : "이 앱을 모든 감지에서 제외")
                            IconButton("slider.horizontal.3", "\(item.name) 범위 수정") { rule = item }
                            IconButton("minus.circle", "\(item.name) 제거") {
                                model.update { state in state.monitoring.rules.removeAll { $0.id == item.id } }
                            }
                        }
                    }
                }
            } header: {
                HStack {
                    Text("허용한 앱")
                    Spacer()
                    Button {
                        chooseApp()
                    } label: {
                        Label("앱 추가…", systemImage: "plus")
                    }
                    .controlSize(.small)
                }
            } footer: {
                Text(
                    Feature.journal
                        ? "스위치를 끄면 그 앱의 시간 기록과 위치 읽기가 모두 중지됩니다. 지난 기록은 ‘활동’에서 따로 삭제할 수 있습니다."
                        : "스위치를 끄면 그 앱은 위치 읽기와 화면 인식에서 모두 빠집니다."
                )
                    .caption().frame(maxWidth: .infinity, alignment: .leading)
            }
            if (Feature.journal && observance.recordTime) || observance.readGeometry || model.hasBoxes
                || observance.paused
            {
                Section {
                    Toggle("화면 인식 일시 정지", isOn: toggle(\Monitoring.paused))
                }
            }
        }
        .onAppear { model.refreshTrust?() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            recording = CGPreflightScreenCaptureAccess()
            model.refreshTrust?()
        }
        .sheet(item: $rule) { item in RuleEditor(draft: item, save: { value in store(value) }).environment(model) }
        .alert("이 앱의 식별자를 읽을 수 없습니다.", isPresented: $failed) { Button("확인") {} }
    }

    private func summary(_ item: AppRule) -> String {
        if item.excluded { return "모든 감지에서 제외됨" }
        let label =
            item.usesSites
            ? "등록 사이트만 · \(item.sites?.count ?? 0)개" : item.category.map { "시간 · \($0.title)" } ?? "시간 기록 안 함"
        let idle = item.includeIdle == true ? " · 무입력 포함" : ""
        return label + idle + (item.useGeometry ? " · 위치 허용" : " · 위치 차단")
    }
    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.title = "허용할 앱 선택"
        panel.prompt = "선택"
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let id = Bundle(url: url)?.bundleIdentifier, id != Bundle.main.bundleIdentifier else {
            failed = true; return
        }
        let displayName = url.deletingPathExtension().lastPathComponent
        rule = model.privacy.rules.first { $0.id == id } ?? AppRule(id: id, name: displayName)
    }
    private func store(_ rule: AppRule) {
        model.update { state in
            if let i = state.monitoring.rules.firstIndex(where: { $0.id == rule.id }) {
                state.monitoring.rules[i] = rule
            } else {
                state.monitoring.rules.append(rule)
            }
        }
    }
}

struct RuleEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var draft: AppRule
    let save: (AppRule) -> Void
    @State private var domain = ""
    @State private var kind: ActivityKind? = .leisure
    @State private var confirmed = false
    private var siteMode: Bool { draft.supportsSites && draft.sites != nil }
    private var valid: Bool {
        if siteMode {
            return confirmed && domain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && draft.sites?.contains(where: { $0.category != nil }) == true
        }
        return draft.useGeometry || draft.category != nil
    }
    var body: some View {
        SheetFrame(title: draft.name, width: 460) {
            Text(draft.id).caption().lineLimit(1).textSelection(.enabled).padding(.top, -10)
            if Feature.journal, draft.supportsSites {
                Picker(
                    "기록 범위",
                    selection: Binding(
                        get: { siteMode },
                        set: { on in
                            draft.sites = on ? [] : nil
                            draft.category = nil
                            confirmed = false
                        })
                ) {
                    Text("앱 단위").tag(false)
                    Text("등록한 사이트만").tag(true)
                }
                .pickerStyle(.segmented).labelsHidden()
            }
            if !Feature.journal {
                EmptyView()
            } else if siteMode {
                siteList
            } else {
                Form {
                    Picker("시간 분류", selection: $draft.category) {
                        Text("기록 안 함").tag(ActivityKind?.none)
                        ForEach(ActivityKind.allCases, id: \.self) { cat in Text(cat.title).tag(Optional(cat)) }
                    }
                }
            }
            if Feature.journal, draft.category != nil || siteMode {
                Toggle(
                    "입력 없이 보는 시간도 포함",
                    isOn: Binding(get: { draft.includeIdle == true }, set: { draft.includeIdle = $0 }))
                Text("영상 시청에 유용합니다. 앞에 켜 둔 채 자리를 비운 시간도 포함됩니다.")
                    .caption().fixedSize(horizontal: false, vertical: true).padding(.top, -8)
            }
            Toggle("윈도우·상자·버튼 위치 읽기 허용", isOn: $draft.useGeometry)
            Text("옆에서 보는 방향이고 ‘윈도우와 상자 위치 읽기’도 켜져 있어야 합니다. 위치만 허용하면 사용 시간이나 주소는 읽지 않습니다.")
                .caption().fixedSize(horizontal: false, vertical: true).padding(.top, -8)
        } actions: {
            Spacer()
            Button("취소", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
            Button("저장") {
                draft.excluded = false
                if !siteMode && draft.category == nil { draft.includeIdle = nil }
                save(draft)
                dismiss()
            }
            .keyboardShortcut(.defaultAction).disabled(!valid)
        }
    }

    private func add() {
        guard let item = SiteRule(domain, category: kind) else { return }
        draft.sites?.removeAll { $0.id == item.id }
        draft.sites?.append(item)
        domain = ""
    }

    @ViewBuilder private var siteList: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                TextField("도메인", text: $domain, prompt: Text("예: youtube.com"))
                    .textFieldStyle(.roundedBorder).labelsHidden().onSubmit { add() }
                Picker("분류", selection: $kind) {
                    ForEach(ActivityKind.allCases, id: \.self) { cat in Text(cat.title).tag(Optional(cat)) }
                    Text("제외").tag(ActivityKind?.none)
                }
                .labelsHidden().frame(width: 92)
                Button("추가") { add() }.disabled(SiteRule(domain, category: kind) == nil)
            }
            if !domain.isEmpty && SiteRule(domain, category: kind) == nil {
                Text("https://와 경로를 빼고 영문 도메인만 입력하십시오.").caption()
            }
            if draft.sites?.isEmpty == false {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(draft.sites ?? []) { site in
                            HStack {
                                Text(site.domain).lineLimit(1)
                                Spacer()
                                Text(site.category?.title ?? "제외").foregroundStyle(.secondary)
                                IconButton("minus.circle", "규칙 제거") {
                                    draft.sites?.removeAll { $0.id == site.id }
                                }
                            }
                            .padding(.vertical, 3)
                        }
                    }
                }
                .frame(height: min(96, CGFloat(draft.sites?.count ?? 0) * 26)).scrollBounceBehavior(.basedOnSize)
            }
            Text(
                "도메인과 하위 사이트에 적용되고 더 구체적인 규칙이 우선합니다. 손쉬운 사용으로 현재 윈도우의 주소를 잠시 읽어 이 Mac에서 대조하며, 입력한 규칙과 분류별 합계만 저장합니다. 방문 주소나 페이지 내용은 저장하지 않습니다. 개인정보 보호 윈도우도 포함될 수 있고 주소를 알 수 없으면 건너뜁니다."
            )
            .caption().fixedSize(horizontal: false, vertical: true)
            Toggle("이 브라우저의 주소 대조에 동의", isOn: $confirmed).toggleStyle(.checkbox)
        }
    }
}
