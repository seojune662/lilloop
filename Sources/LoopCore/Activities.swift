import Foundation

package enum ActivityKind: String, CaseIterable, Codable, Sendable {
    case focus, rest, leisure, neutral
    package var title: String {
        switch self {
        case .focus: "집중"
        case .rest: "휴식"
        case .leisure: "오락"
        case .neutral: "중립"
        }
    }
    package var icon: String {
        switch self {
        case .focus: "scope"
        case .rest: "cup.and.saucer.fill"
        case .leisure: "gamecontroller.fill"
        case .neutral: "minus.circle"
        }
    }
}

/// A missing rule is always a denial. Position access and time accounting
/// are separate choices. A disabled rule vetoes both, including after relaunch.
package struct AppRule: Codable, Identifiable, Equatable, Sendable {
    package let id: String
    package var name: String
    package var category: ActivityKind?
    package var useGeometry: Bool
    package var excluded: Bool
    package var sites: [SiteRule]?
    package var includeIdle: Bool?

    package init(
        id: String, name: String, category: ActivityKind? = nil,
        useGeometry: Bool = false, excluded: Bool = false
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.useGeometry = useGeometry
        self.excluded = excluded
    }
}

/// How the inside of windows is read for footholds.
///
/// 사용자 결정(2026-12-20): 기본은 손쉬운 사용이다. 화면 기록 표시가 켜지지 않고
/// 창을 찍어 분석하지 않아 배터리를 덜 쓴다. 화면 기록은 그림으로만 그린 카드,
/// 사진, 캔버스까지 찾고 싶을 때 고른다.
package enum PlatformReader: String, Codable, Sendable, CaseIterable {
    /// Each app is asked where its controls and lines of writing are.
    case access
    /// Each window is captured and measured, which finds drawn shapes too.
    case screen
}

package struct Monitoring: Codable, Equatable, Sendable {
    package var recordTime = false
    package var readGeometry = false
    /// Opt-in only. Missing in earlier saves and never implied by AX access.
    package var automaticPlatforms: Bool?
    /// Missing in earlier saves, which then read with Accessibility.
    package var platformReader: PlatformReader?
    package var paused = false
    package var rules: [AppRule] = []
    package var allowanceMinutes = 60
    package init() {}

    package var wantsTime: Bool {
        wantsAppTime || wantsSites
    }
    package var wantsAppTime: Bool {
        !paused && recordTime && rules.contains { !$0.excluded && $0.category != nil && !$0.usesSites }
    }
    package var wantsSites: Bool {
        !paused && recordTime && rules.contains { !$0.excluded && $0.usesSites }
    }
    package var wantsGeometry: Bool {
        !paused && readGeometry && rules.contains { !$0.excluded && $0.useGeometry }
    }
    /// What automatic platforms read with.
    package var reader: PlatformReader { platformReader ?? .access }

    package func permission(for appID: String, trusted: Bool, visible: Bool) -> Permission? {
        guard !paused, !appID.isEmpty,
            let rule = rules.first(where: { $0.id == appID }), !rule.excluded
        else { return nil }
        let category = recordTime && !rule.usesSites ? rule.category : nil
        let sites = recordTime && trusted && rule.usesSites ? rule.sites ?? [] : []
        let geometry = readGeometry && rule.useGeometry && trusted && visible
        guard category != nil || geometry || !sites.isEmpty else { return nil }
        return Permission(
            id: rule.id, name: rule.name, category: category, geometry: geometry, sites: sites,
            includeIdle: rule.includeIdle == true && (category != nil || !sites.isEmpty))
    }

    package func permits(_ id: String, category: ActivityKind) -> Bool {
        guard !paused, recordTime, let rule = rules.first(where: { $0.id == id }), !rule.excluded else { return false }
        if rule.usesSites { return rule.sites?.contains { $0.category == category } == true }
        return rule.category == category
    }
}

package struct Permission: Sendable, Equatable {
    package let id: String
    package let name: String
    package let category: ActivityKind?
    package let geometry: Bool
    package let sites: [SiteRule]
    package let includeIdle: Bool

    package func accepts(idleSeconds: Double) -> Bool {
        idleSeconds >= 0 && (includeIdle || idleSeconds < 120)
    }

    package func matched(_ result: ActivityKind?) -> Permission? {
        guard let result, sites.contains(where: { $0.category == result }) else { return nil }
        return Permission(id: id, name: name, category: result, geometry: false, sites: [], includeIdle: includeIdle)
    }
}

package struct Activity: Codable, Sendable, Identifiable, Equatable {
    package let id: UUID
    package var day: Day
    package var label: String
    package var seconds: Double
    package var category: ActivityKind
    package let appID: String?
    package let detected: ActivityKind?
    package var edited: Bool
    package var automatic: Bool { appID != nil }

    package init(day: Day, label: String, seconds: Double, category: ActivityKind, appID: String? = nil) {
        self.id = UUID()
        self.day = day
        self.label = label
        self.seconds = seconds
        self.category = category
        self.appID = appID
        self.detected = appID == nil ? nil : category
        self.edited = false
    }
}

/// Only intervals bracketed by the same consented foreground app count.
/// Use monotonic time for duration, a local calendar label for the day.
/// An unrecognized app, inactivity or a gap (sleep, lock) breaks continuity.
package struct ActivityMeter: Sendable {
    private struct Sample: Sendable {
        let id: String
        let category: ActivityKind
        let uptime: TimeInterval
        let day: Day
    }
    private var previous: Sample?
    package init() {}
    package mutating func reset() { previous = nil }
    package mutating func observe(
        _ permission: Permission?, day: Day, uptime: TimeInterval,
        idleSeconds: Double
    ) -> Activity? {
        guard let p = permission, let category = p.category, p.accepts(idleSeconds: idleSeconds) else {
            reset()
            return nil
        }
        let old = previous
        previous = Sample(id: p.id, category: category, uptime: uptime, day: day)
        guard let old, old.id == p.id, old.day == day, old.category == category else { return nil }
        let delta = uptime - old.uptime
        guard delta > 0, delta <= 5 else { return nil }
        return Activity(day: day, label: p.name, seconds: delta, category: category, appID: p.id)
    }
}

package struct DailyTotals: Equatable, Sendable {
    package var focus = 0.0
    package var rest = 0.0
    package var leisure = 0.0
    package var neutral = 0.0
    package var total: Double { focus + rest + leisure + neutral }

    package init() {}
    package mutating func add(_ row: Activity) {
        let interval = max(0, min(row.seconds, 24 * 3600))
        switch row.category {
        case .focus: focus += interval
        case .rest: rest += interval
        case .leisure: leisure += interval
        case .neutral: neutral += interval
        }
    }
    package subscript(_ kind: ActivityKind) -> Double {
        switch kind {
        case .focus: focus
        case .rest: rest
        case .leisure: leisure
        case .neutral: neutral
        }
    }
}
