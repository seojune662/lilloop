import Foundation
import LoopCore

/// 사용자 결정(2026-12-18): 기본 캐릭터만 있는 앱으로 시작한다. 아기가 자라는 이야기는
/// 여러 이벤트 가운데 하나이고, 목표·타이머·타임라인·활동 기록과 거기서 나오는 점수는
/// 지우지 않고 가려 둔다. 켜면 화면과 기록이 예전대로 돌아온다.
enum Feature {
    /// Goals, the focus timer, the timeline, the activity record and the
    /// bond and mood scores worked out from them.
    static let journal = false
}

extension Page {
    /// The pages the window offers, in sidebar order.
    static var shown: [Page] { Feature.journal ? allCases : [.home, .store, .settings] }
}

extension SettingsPane {
    /// Growing up is set where the baby's look is chosen, not here.
    static var shown: [SettingsPane] { Feature.journal ? allCases : [.general, .desktop, .privacy] }
}
