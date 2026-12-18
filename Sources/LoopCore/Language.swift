import Foundation

package extension String {
    /// Helpful for Korean labels after editable names and goals.
    private var hasFinal: Bool {
        guard let u = unicodeScalars.last?.value else { return false }
        if (0xAC00...0xD7A3).contains(u) { return (u - 0xAC00) % 28 != 0 }
        if (65...90).contains(u) || (97...122).contains(u) {
            // Common final sounds of names written in the Latin alphabet,
            // including the suggested Sol, and names such as Ivy or Sam.
            let ending = suffix(2).lowercased()
            return ending == "ng" || ["l", "m", "n"].contains(String(ending.suffix(1)))
        }
        return "013678".contains(String(UnicodeScalar(u)!))
    }
    var object: String { self + (hasFinal ? "을" : "를") }
    var subject: String { self + (hasFinal ? "이" : "가") }
    var and: String { self + (hasFinal ? "과" : "와") }
    var possessive: String {
        let hangul = unicodeScalars.last.map { (0xAC00...0xD7A3).contains($0.value) } ?? false
        return self + (hangul && hasFinal ? "이의" : "의")
    }
    var calling: String { self + (hasFinal ? "아" : "야") }
}

package enum Conversation: String, Sendable, CaseIterable {
    case cuddle, play, hello, pep, tease, goal
    package var title: String {
        switch self {
        case .cuddle: "쓰다듬기"
        case .play: "놀아 주기"
        case .hello: "인사하기"
        case .pep: "응원해 줘"
        case .tease: "장난치기"
        case .goal: "해냈어!"
        }
    }
}

package enum Lines {
    package static func greeting(stage: Stage, growth: Growth, firstDay: Bool) -> String {
        guard stage != .baby else { return "" }
        if growth.disposition == .weary { return "조금만 쉬었다 갈래?" }
        if growth.disposition == .uneasy { return "꼬옥 안아 줘…" }
        if growth.disposition == .bright { return "우리 오늘 제법인데?" }
        if firstDay && growth.completions == 0 { return "안녕! 같이 놀자 ♥" }
        switch stage {
        case .baby: return ""
        case .toddler: return "나 혼자 걸을 수 있어!"
        case .child: return "오늘은 뭘 배워 볼까?"
        case .teen: return "같이 있으면 좀 든든해."
        case .adult: return "오늘도 같이 힘내 볼까?"
        case .midlife: return "잠깐 차 한 잔 어때?"
        case .senior: return "오늘도 얼굴 보니 좋구나."
        }
    }
    package static func say(_ action: Conversation, game: Game, at now: Date, choice: Int) -> String {
        let stage = game.companion.clock.stage(now)
        guard stage != .baby else { return "" }
        let young = stage == .toddler
        let growth = game.growth(on: Day(now))
        let replies: [String]
        switch action {
        case .cuddle:
            if growth.disposition.isTired { return "이제 조금 괜찮아졌어." }
            replies = young ? ["또.", "한 번 더.", "좋아."] : ["따뜻하다. 고마워!", "내가 안아 줄 차례!", "오늘도 내 편이지?"]
        case .play:
            replies =
                young ? ["내가 할래.", "잡았다!", "한 번 더!"] : ["자, 내 공 받아!", "방금 내가 이겼지?", "너랑 놀 때가 제일 좋아."]
        case .hello:
            if stage == .senior { return "왔구나! 밥은 먹었니?" }
            replies = young ? ["왔어?", "안녕.", "여기!"] : ["기다리고 있었어.", "어서 와, 오늘 어땠어?", "오늘도 잘 부탁해!"]
        case .pep:
            replies = ["난 네 편이야!", "한 번에 한 걸음만.", "벌써 여기까지 왔잖아!", "너라면 할 수 있어."]
        case .tease:
            if game.mayTease(at: now) {
                replies = ["야, 씨발. 나 보고 싶었지?", "까불지 마, 이 자식아! ♡", "존나 반갑네, 친구야!"]
            } else if growth.bond >= 45 {
                replies = ["메롱! 못 잡겠지?", "내가 더 귀엽지롱.", "어라? 네 코 어디 갔지?"]
            } else {
                replies = ["메롱!", "토끼가 그랬대!", "안 볼 거야. 흥!"]
            }
        case .goal:
            replies =
                young
                ? ["짝짝짝! 해냈다!", "우와, 나도 배울래!", "최고야! 또 해 보자."] : ["해냈네! 나도 배웠어.", "오늘 약속을 지켰구나!", "우리, 꽤 멋진 팀이야."]
        }
        return replies[abs(choice % replies.count)]
    }
}
