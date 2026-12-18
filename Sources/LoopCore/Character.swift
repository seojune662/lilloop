import Foundation

/// A longer-running pattern guides what the companion does in a quiet moment.
/// These are game outcomes, derived again when an activity is edited.
package enum DirectionOfGrowth: Equatable, Sendable {
    case curious
    case learning(Habit)
    case withdrawn

    package var line: String {
        switch self {
        case .curious: "밖에 뭐가 있지?"
        case .withdrawn: "조금 혼자 있고 싶어."
        case .learning(.study): "오늘은 무슨 책 읽어?"
        case .learning(.exercise): "한 바퀴 더 걸을까?"
        case .learning(.work): "나도 끝까지 해 볼래!"
        case .learning(.kindness): "네 옆이 제일 좋아."
        case .learning(.rest): "같이 숨 한번 고르자."
        case .learning(.dream): "다음엔 뭐에 도전할까?"
        }
    }

    package func story(_ stage: Stage) -> String {
        if self == .curious { return stage.story }
        if self == .withdrawn {
            switch stage {
            case .baby, .toddler: return "낯선 소리에 쉽게 움츠러듭니다. 익숙한 놀이부터 다시 시작하면 회복됩니다."
            case .child, .teen: return "좋아하던 일을 미루고 혼자 있는 시간이 늘었습니다. 작은 목표 하나를 지키는 것부터 회복이 시작됩니다."
            case .adult: return "시작한 일을 자주 그만둡니다. 오늘 지킬 수 있는 작은 목표부터 다시 세울 수 있습니다."
            case .midlife, .senior: return "사람을 만나는 일을 피하게 되었습니다. 짧은 산책 목표 하나가 변화의 시작이 됩니다."
            }
        }
        guard case let .learning(habit) = self else { return stage.story }
        let span: Int
        switch stage {
        case .baby, .toddler: span = 0
        case .child, .teen: span = 1
        case .adult, .midlife: span = 2
        case .senior: span = 3
        }
        let arc: [String]
        switch habit {
        case .study:
            arc = [
                "책장 넘기는 소리가 나면 고개를 듭니다.",
                "가방에 늘 책 한 권을 넣고 다니며, 짧은 소설을 쓰기 시작했습니다.",
                "밤마다 조금씩 쓴 글로 동네 책방에 첫 책을 냈습니다.",
                "손주에게 직접 쓴 동화를 들려줍니다.",
            ]
        case .exercise:
            arc = [
                "발을 구르며 움직이는 연습을 합니다.",
                "운동장을 매일 한 바퀴씩 더 돌고, 계주 대표로 나갑니다.",
                "매일 아침 달리던 길에서 동네 러닝 모임을 시작했습니다.",
                "손주와 공원을 한 바퀴 돌고도 걸음이 가볍습니다.",
            ]
        case .work:
            arc = [
                "리본을 풀고 묶기를 반복하며 한 가지에 오래 집중합니다.",
                "며칠 동안 조립한 모형을 끝내 완성했습니다.",
                "작은 작업실에서 오래 구상한 물건을 직접 만듭니다.",
                "손주에게 고장 난 물건을 고치는 법을 가르칩니다.",
            ]
        case .kindness:
            arc = [
                "만나는 사람마다 손을 흔들어 인사합니다.",
                "전학 온 친구 옆에 가장 먼저 다가가 앉습니다.",
                "동네 저녁 식사 모임을 꾸리고, 처음 온 사람도 편하게 맞이합니다.",
                "오래 알고 지낸 이웃들의 생일을 모두 기억합니다.",
            ]
        case .rest:
            arc = [
                "가만히 쉬는 법을 익혔습니다.",
                "생각이 많은 날에는 학교 뒤뜰에서 잠시 쉽니다.",
                "식물을 돌보며 일과 휴식의 균형을 잡았고, 베란다는 작은 정원이 되었습니다.",
                "아침마다 손주와 화분에 물을 줍니다.",
            ]
        case .dream:
            arc = [
                "가 보지 않은 구석까지 먼저 가 봅니다.",
                "처음 해 보는 일에도 먼저 손을 듭니다.",
                "낯선 곳을 여행하고 기록하는 일을 시작했습니다.",
                "배낭은 여전히 현관에 있고, 다음 여행은 손주와 함께 갑니다.",
            ]
        }
        return arc[span]
    }
}

package extension LifeClock {
    /// A continuous visual growth curve within and between the photographic stages.
    func stature(_ now: Date) -> Double {
        Self.stature(age: age(now))
    }
    static func stature(age years: Double) -> Double {
        let points: [(Double, Double)] = [
            (0, 0.98), (8.0 / 12.0, 1), (2, 1.04), (6, 1.12),
            (13, 1.23), (19, 1.33), (40, 1.33), (65, 1.28), (100, 1.22),
        ]
        for (a, b) in zip(points, points.dropFirst()) where years <= b.0 {
            let ratio = max(0, (years - a.0) / (b.0 - a.0))
            return a.1 + ratio * (b.1 - a.1)
        }
        return 1.22
    }
}

package struct LocalReply: Equatable, Sendable {
    package let action: Conversation
    package let line: String

    /// A tiny local dialogue tree. The user's text never enters Game, storage or logs.
    package static func to(_ text: String, game: Game, at now: Date, choice: Int) -> LocalReply {
        let compact = String(text.prefix(160)).lowercased().filter { !$0.isWhitespace }
        let day = Day(now)
        let growth = game.growth(on: day)
        let stage = game.companion.clock.stage(now)
        let young = stage == .toddler
        func contains(_ terms: String...) -> Bool { terms.contains { compact.contains($0) } }
        func response(_ action: Conversation, _ message: String? = nil) -> LocalReply {
            guard stage != .baby else { return LocalReply(action: action, line: "") }
            return LocalReply(action: action, line: message ?? Lines.say(action, game: game, at: now, choice: choice))
        }
        if contains("싫어", "그만해", "장난그만", "조용") { return response(.cuddle, "응. 살짝 옆에 있을게.") }
        if contains("놀리", "메롱", "장난", "바보", "뻐큐", "🖕", "쌍욕", "씨발", "ㅋㅋ", "tease") { return response(.tease) }
        if contains("이름", "누구") { return response(.hello, "내 이름은 " + game.companion.name + "!") }
        if contains("몇살", "나이", "생일") { return response(.hello, "나 지금 " + game.companion.clock.label(now) + "!") }
        if contains("힘들", "속상", "우울", "지쳤", "피곤", "괜찮을", "포기", "슬퍼", "tired") {
            return response(.cuddle, young ? "토끼 빌려줄게. 꼬옥!" : "오늘은 내가 안아 줄게.")
        }
        if contains("사랑", "고마", "예쁘", "귀여", "보고싶", "안아", "쓰담", "좋아", "love") {
            return response(.cuddle, growth.bond >= 45 ? "나도, 아주 많이 ♥" : "헤헤, 나도 좋아!")
        }
        if contains("목표", "공부", "일하", "약속", "집중", "완료", "계획") {
            let goals = game.todaysGoals(day)
            if goals.isEmpty { return response(.pep, "작은 약속 하나 해 볼까?") }
            let count = goals.filter { $0.isDone(day) }.count
            if count == goals.count { return response(.pep, "오늘 약속은 다 지켰어!") }
            if game.timer?.running == true { return response(.pep, "쉿, 옆에서 기다릴게.") }
            return response(.pep, "오늘 약속 \(goals.count-count)개 남았어!")
        }
        if contains("잘자", "자자", "코자", "졸려", "잠와", "goodnight") {
            return response(.cuddle, young ? "토끼랑 코오… 잘 자." : "잘 자, 내일 또 보자.")
        }
        if contains("놀자", "재밌", "공놀이", "까꿍") { return response(.play) }
        if contains("응원", "파이팅", "화이팅", "할수있", "잘할") { return response(.pep) }
        if contains("기분", "어때", "행복", "취미", "뭐해", "뭐하", "어떻게") {
            if growth.disposition.isTired { return response(.cuddle, "지금은 조금 쉬고 싶어.") }
            return response(.hello, growth.direction.line)
        }
        if contains("안녕", "왔어", "반가", "hello", "하이") { return response(.hello) }
        let fallback =
            young
            ? ["응?", "또 해 줘.", "뭐야?"]
            : ["응, 듣고 있어. 더 얘기해 줘.", "그랬구나. 난 네 편이야.", "우리 잠깐 걸으며 얘기할까?"]
        return response(.hello, fallback[abs(choice % fallback.count)])
    }
}
