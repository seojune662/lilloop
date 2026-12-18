import Foundation

/// Five moments in the game's first chapter. The current age determines
/// which ones are open, so previews and pace changes cannot create rewards.
package enum FirstMoment: Int, CaseIterable, Sendable, Identifiable {
    case hello = 8, glance = 10, candle = 12, echo = 16, point = 20
    package var id: Int { rawValue }
    package var title: String {
        switch self {
        case .hello: "첫 만남"
        case .glance: "고개 돌리기"
        case .candle: "첫 생일"
        case .echo: "말 따라 하기"
        case .point: "작은 손짓"
        }
    }
    package var line: String {
        switch self {
        case .hello: "아… 안녕!"
        case .glance: "응? 나 불렀어?"
        case .candle: "후우… 초 하나!"
        case .echo: "또, 또! 한 번 더!"
        case .point: "저기! 저것 좀 봐."
        }
    }
    package var story: String {
        switch self {
        case .hello: "손을 뻗고 기어 다니며 주변을 살핍니다."
        case .glance: "이름을 부르면 하던 놀이를 멈추고 고개를 돌립니다."
        case .candle: "첫 생일입니다. 초 하나를 켰습니다."
        case .echo: "‘한 번 더’라는 말을 배웠고, 공을 건네면 똑같이 따라 합니다."
        case .point: "궁금한 것이 생기면 손가락으로 가리키며 눈을 맞춥니다."
        }
    }
}

package extension LifeClock {
    func month(_ now: Date) -> Int {
        let months = age(now) * 12
        return Int(abs(months.rounded() - months) < 1e-9 ? months.rounded() : months)
    }
    func firstMoment(_ now: Date) -> FirstMoment {
        let current = month(now)
        return FirstMoment.allCases.last(where: { $0.rawValue <= current }) ?? .hello
    }
    func date(for moment: FirstMoment) -> Date {
        anchor.addingTimeInterval(pace.interval(from: base, to: Double(moment.rawValue) / 12))
    }
    func comingUp(_ now: Date) -> (title: String, date: Date)? {
        let age = age(now)
        if let next = FirstMoment.allCases.first(where: { $0.rawValue > month(now) }) {
            return (next.title, date(for: next))
        }
        let years = (Stage.allCases.map(\.firstYear) + FamilyMoment.allCases.map(\.age))
            .filter { Double($0) > age }.min()
        guard let years else { return nil }
        let title: String
        switch years {
        case 26: title = "소중한 만남"
        case 31: title = "딸의 탄생"
        case 45: title = "가족 소풍"
        case 65: title = "첫 손주"
        default: title = "\(years)세"
        }
        return (title, date(at: years))
    }
}
