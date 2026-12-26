import SwiftUI
import LoopArt
import LoopCore

// 사용자 요청(2026-12-22): 코드를 입력해야 캐릭터가 나타난다. What a code brings is
// for Support/Received.swift; this is where it is typed.

/// Opens the sheet. On 홈 and in the store.
struct CodeButton: View {
    @Environment(Model.self) private var model
    var body: some View {
        Button("코드 입력…") { model.enterCode() }
            .help("받은 코드로 캐릭터를 추가합니다.")
    }
}

struct CodeSheet: View {
    @Environment(Model.self) private var model
    @State private var code = ""
    @FocusState private var typing: Bool
    private var typed: String { code.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        if case .arrived(let member) = model.reception {
            SheetFrame(title: "캐릭터를 받았습니다", width: 400) {
                Arrival(member: member)
            } actions: {
                Spacer()
                Button("닫기", role: .cancel) { model.sheet = nil }.keyboardShortcut(.cancelAction)
                Button("데스크톱에서 사용") {
                    if let here = model.members.first(where: { $0 == member }) { model.use(here) }
                    model.sheet = nil
                }
                .keyboardShortcut(.defaultAction)
            }
        } else {
            SheetFrame(title: "코드 입력", width: 400) {
                VStack(alignment: .leading, spacing: 8) {
                    TextField("코드", text: $code, prompt: Text("코드"))
                        .textFieldStyle(.roundedBorder).font(.system(.title3, design: .monospaced))
                        .labelsHidden().autocorrectionDisabled().focused($typing)
                        .disabled(model.reception.isBusy)
                        .onSubmit { send() }
                        .onChange(of: code) { _, value in if value.count > 100 { code = String(value.prefix(100)) } }
                    note
                }
            } actions: {
                Spacer()
                Button(model.reception.isBusy ? "닫기" : "취소", role: .cancel) { model.sheet = nil }
                    .keyboardShortcut(.cancelAction)
                Button("받기") { send() }.keyboardShortcut(.defaultAction)
                    .disabled(typed.isEmpty || model.reception.isBusy)
            }
            .onAppear { typing = true }
            // A field that was disabled while the code was looked up.
            .onChange(of: model.reception.isBusy) { _, busy in if !busy { typing = true } }
        }
    }

    private func send() {
        guard !typed.isEmpty else { return }
        model.receive(typed)
    }

    @ViewBuilder private var note: some View {
        switch model.reception {
        case .asking, .arrived:
            Text("받은 코드를 입력하면 그 캐릭터가 ‘내 캐릭터’에 추가됩니다.").caption()
                .fixedSize(horizontal: false, vertical: true)
        case .refused(let reason):
            Label(reason, systemImage: "exclamationmark.triangle").font(.subheadline)
                .foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
        case .checking:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("코드를 확인하는 중…").caption()
            }
        case .fetching(let title, let share):
            ProgressView(value: share) {
                Text("‘\(title)’ 받는 중…").caption()
            }
        }
    }
}

/// Who came, and what to know of it.
private struct Arrival: View {
    @Environment(Model.self) private var model
    let member: Member
    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            ActorPicture(actor: member.actor, pixels: 320, kit: member.guest?.attire ?? model.prefs.uniform(for: member.actor))
                .frame(width: 104, height: 104)
            VStack(alignment: .leading, spacing: 6) {
                Text(member.title).font(.title2.weight(.semibold)).lineLimit(2)
                Text("‘내 캐릭터’에 추가했습니다.").hint()
                if member.talks {
                    Toggle(isOn: Binding(get: { model.space.sounds }, set: { model.space(\.sounds, $0) })) {
                        Text("소리 켜기")
                        Text("말을 하는 캐릭터입니다.")
                    }
                    .padding(.top, 4)
                }
            }
            Spacer(minLength: 0)
        }
    }
}
