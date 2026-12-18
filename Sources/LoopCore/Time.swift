import Foundation

/// Calendar labels are fixed when a record is made. A later time-zone change
/// must not silently move yesterday's completion into today.
package struct Day: Hashable, Comparable, Codable, Sendable, Identifiable {
    package let raw: Int
    package var id: Int { raw }
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        return calendar
    }

    package init(_ date: Date, timeZone: TimeZone = .autoupdatingCurrent) {
        var calendar = Self.calendar
        calendar.timeZone = timeZone
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        raw = (c.year ?? 0) * 10000 + (c.month ?? 0) * 100 + (c.day ?? 0)
    }

    package var noon: Date {
        Self.calendar.date(
            from: DateComponents(
                year: raw / 10000, month: raw / 100 % 100,
                day: raw % 100, hour: 12)) ?? .distantPast
    }
    package func shifted(_ days: Int) -> Day {
        Day(Self.calendar.date(byAdding: .day, value: days, to: noon) ?? noon)
    }
    package func distance(to day: Day) -> Int {
        Self.calendar.dateComponents([.day], from: noon, to: day.noon).day ?? 0
    }
    package static func < (lhs: Day, rhs: Day) -> Bool { lhs.raw < rhs.raw }
    package var short: String { "\(raw / 100 % 100)월 \(raw % 100)일" }
    package var weekday: String {
        ["일", "월", "화", "수", "목", "금", "토"][Self.calendar.component(.weekday, from: noon) - 1]
    }
}

package enum Pace: String, CaseIterable, Codable, Sendable {
    case seasons, chapter, real, quick, daily, standard, slow
    package static let suggested: [Self] = [.seasons, .chapter, .real]
    package static let fixed: [Self] = [.quick, .daily, .standard, .slow]
    private var secondsPerYear: Double? {
        switch self {
        case .seasons, .chapter: nil
        case .quick: 3_600
        case .daily: 86_400
        case .standard: 259_200
        case .slow: 604_800
        case .real: 31_556_952
        }
    }
    package var title: String {
        switch self {
        case .seasons: "사계절"
        case .chapter: "한 계절"
        case .quick: "1시간에 한 살"
        case .daily: "하루에 한 살"
        case .standard: "3일에 한 살"
        case .slow: "일주일에 한 살"
        case .real: "현실과 함께"
        }
    }

    /// The two curves have the same age landmarks with a different number
    /// of real days in each chapter. Fixed rates from version 1 stay valid.
    private static let years: [Double] = [0, 8 / 12, 2, 6, 13, 19, 26, 31, 40, 45, 65, 100]
    private static let longDays: [Double] = [-7, 0, 14, 35, 63, 90, 126, 150, 210, 240, 365, 584]
    private static let shortDays: [Double] = [-3.5, 0, 7, 14, 22, 30, 40, 48, 60, 68, 90, 132]
    private var days: [Double] { self == .chapter ? Self.shortDays : Self.longDays }

    private static func interpolate(_ x: Double, from: [Double], to: [Double]) -> Double {
        if x <= from[0] { return to[0] }
        for i in 1..<from.count where x <= from[i] {
            if x == from[i] { return to[i] }
            let u = (x - from[i - 1]) / (from[i] - from[i - 1])
            return to[i - 1] + u * (to[i] - to[i - 1])
        }
        return to[to.count - 1]
    }

    private func seconds(_ years: Double) -> TimeInterval {
        if let rate = secondsPerYear { return years * rate }
        return Self.interpolate(years, from: Self.years, to: days) * 86_400
    }

    package func interval(from age: Double = LifeClock.firstAge, to years: Double) -> TimeInterval {
        if let rate = secondsPerYear { return (years - age) * rate }
        return seconds(years) - seconds(age)
    }

    package func age(from base: Double, elapsed: TimeInterval) -> Double {
        guard elapsed > 0 else { return base }
        let years: Double
        if let rate = secondsPerYear {
            years = base + elapsed / rate
        } else {
            years = Self.interpolate((seconds(base) + elapsed) / 86_400, from: days, to: Self.years)
        }
        // Snap sub-microsecond rounding at exact stage boundaries.
        let value = abs(years.rounded() - years) < 1e-11 ? years.rounded() : years
        return min(100, max(base, value))
    }
}

package enum Stage: Int, CaseIterable, Codable, Sendable, Identifiable {
    case baby, toddler, child, teen, adult, midlife, senior
    package var id: Int { rawValue }
    package var firstYear: Int { [0, 2, 6, 13, 19, 40, 65][rawValue] }
    package var title: String { ["아기", "유아", "어린이", "청소년", "어른", "중년", "할머니"][rawValue] }
    package var next: Stage? { Stage(rawValue: rawValue + 1) }
    package var isAdult: Bool { rawValue >= Stage.adult.rawValue }
    package static func at(_ years: Double) -> Stage {
        allCases.last(where: { years >= Double($0.firstYear) }) ?? .baby
    }
    package var range: String {
        guard let next else { return "\(firstYear)세부터" }
        return "\(firstYear)~\(next.firstYear - 1)세"
    }
    package var story: String {
        switch self {
        case .baby: "손을 뻗고 기어 다니며 주변을 살핍니다."
        case .toddler: "걷기 시작했고, 무엇이든 직접 해 보려 합니다."
        case .child: "학교에서 배운 것을 돌아오자마자 이야기합니다."
        case .teen: "자기만의 취향과 진로를 찾고 있습니다."
        case .adult: "스스로 일상을 꾸리며 어떤 삶을 살지 정해 가는 시기입니다."
        case .midlife: "오래 지켜 온 습관이 주변 사람에게 본보기가 됩니다."
        case .senior: "지난 시간을 돌아보며 다음 세대에게 이야기를 전합니다."
        }
    }
}

/// Age is elapsed wall time, including sleep and time the process wasn't running.
/// A rate change starts a new segment at the current fractional age.
package struct LifeClock: Codable, Equatable, Sendable {
    package static let firstAge = 8.0 / 12
    package private(set) var anchor: Date
    package private(set) var base: Double
    package private(set) var pace: Pace
    /// Growing up is something the player switches on. While it is off the
    /// age stays where it was. Absent in saves from when everyone grew.
    private var stopped: Bool?
    package var isGrowing: Bool { stopped != true }
    package init(start: Date, pace: Pace = .seasons, age: Double = Self.firstAge, growing: Bool = true) {
        anchor = start
        base = age
        self.pace = pace
        stopped = growing ? nil : true
    }

    package func age(_ now: Date) -> Double {
        guard isGrowing else { return base }
        return pace.age(from: base, elapsed: now.timeIntervalSince(anchor))
    }
    /// Time spent switched off is not lived through later: turning growth
    /// back on continues from the age it stopped at.
    package mutating func setGrowing(_ on: Bool, at now: Date) {
        guard on != isGrowing else { return }
        if on {
            anchor = now
            stopped = nil
        } else {
            base = age(now)
            anchor = max(anchor, now)
            stopped = true
        }
    }
    package func stage(_ now: Date) -> Stage { Stage.at(age(now)) }
    package func label(_ now: Date) -> String {
        let amount = age(now)
        return amount < 2 ? "생후 \(month(now))개월" : "\(Int(amount))세"
    }
    package func date(at years: Int) -> Date {
        anchor.addingTimeInterval(pace.interval(from: base, to: Double(years)))
    }
    package mutating func change(_ pace: Pace, at now: Date) {
        guard pace != self.pace else { return }
        base = age(now)
        anchor = max(anchor, now)
        self.pace = pace
    }
    /// Back to the first day, keeping the pace and whether it grows.
    package mutating func restart(at now: Date) {
        base = Self.firstAge
        anchor = now
    }
}
