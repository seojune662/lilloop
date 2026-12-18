import LoopCore
import SwiftUI

/// The version, the automatic update switch and what the last check found.
struct UpdateSection: View {
    @Environment(\.locale) private var locale
    private var updater: Updater { .shared }

    var body: some View {
        Section {
            if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
                LabeledContent("버전", value: version)
            }
            if updater.available {
                Toggle(isOn: Binding(get: { updater.automatic }, set: { updater.automatic = $0 })) {
                    Text("자동으로 업데이트")
                    Text("새 버전이 나오면 받아 두었다가 LIL LOOP를 끝낼 때 설치합니다.")
                }
            }
            HStack(alignment: .firstTextBaseline) {
                Text(status).caption().fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                action
            }
        } header: {
            Text("업데이트")
        } footer: {
            if updater.available {
                Text("확인할 때 GitHub에 있는 LIL LOOP 릴리스 페이지에만 연결합니다. 이름이나 기록은 보내지 않습니다.")
                    .caption().frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var status: String {
        switch updater.state {
        case .idle:
            guard let last = updater.lastCheck else { return "아직 확인하지 않았습니다." }
            return "마지막 확인: \(checked(last))"
        case .checking:
            return "확인하는 중…"
        case .current:
            return "최신 버전입니다." + (updater.lastCheck.map { " 마지막 확인: \(checked($0))" } ?? "")
        case let .downloading(version, done):
            return "\(version) 버전을 받는 중… \(Int((done * 100).rounded()))%"
        case let .ready(version):
            return "\(version) 버전을 받아 두었습니다. LIL LOOP를 끝낼 때 설치됩니다."
        case let .manual(version, reason):
            return "\(version) 버전이 나왔습니다. \(reason) 릴리스 페이지에서 받아 설치하십시오."
        case let .failed(reason):
            return "확인하지 못했습니다. \(reason)"
        case let .unavailable(reason):
            return reason
        }
    }

    @ViewBuilder private var action: some View {
        switch updater.state {
        case .unavailable:
            EmptyView()
        case .checking:
            ProgressView().controlSize(.small)
        case let .downloading(_, done):
            ProgressView(value: done).frame(width: 90)
        case .ready:
            Button("다시 시작해 설치") { updater.restart() }
        case .manual:
            Button("릴리스 페이지 열기") { updater.openReleasePage() }
        case .idle, .current, .failed:
            Button("지금 확인") { updater.check() }
        }
    }

    private func checked(_ date: Date) -> String {
        date.formatted(.dateTime.month().day().hour().minute().locale(locale))
    }
}
