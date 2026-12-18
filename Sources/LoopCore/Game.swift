import Foundation

package enum Roaming: String, Codable, CaseIterable, Sendable {
    case wander, corner, still
    package var title: String {
        switch self {
        case .wander: "돌아다니기"
        case .corner: "한쪽에서만 다니기"
        case .still: "제자리"
        }
    }
}

package struct Preferences: Codable, Sendable, Equatable {
    package var space: DesktopOptions?
    /// Per sport so switching characters or a team never changes the other player.
    private var uniforms: [String: SportsKit]?
    package func uniform(for actor: DesktopActor) -> SportsKit {
        guard actor.playsBall else { return SportsKit() }
        return uniforms?[actor.rawValue] ?? SportsKit()
    }
    package mutating func dress(_ actor: DesktopActor, in kit: SportsKit) {
        guard actor.playsBall else { return }
        var value = kit
        value.number = min(99, max(0, kit.number))
        value.roots = CharacterIdentity(look: .first, roots: kit.roots).roots
        if let id = kit.teamID, !SportsTeam.all(for: actor).contains(where: { $0.id == id }) {
            value.teamID = nil
        }
        var changed = uniforms ?? [:]
        changed[actor.rawValue] = value == SportsKit() ? nil : value
        uniforms = changed.isEmpty ? nil : changed
    }
    package var showCompanion = true
    /// The desktop figure's height in points, before its age scales it.
    /// The low end is a cat that can walk along a line of small print.
    package static let sizes: ClosedRange<Double> = 48...240
    package static let sizeStep = 4.0
    /// What a save may hold. Earlier versions went from 60 to 300, so a
    /// size from either range has to be read back.
    package static let readableSizes: ClosedRange<Double> = min(sizes.lowerBound, 60)...max(sizes.upperBound, 300)
    package var size = 132.0
    package var roaming: Roaming = .wander {
        didSet {
            // Told to stay, it remembers where it was allowed to go.
            if roaming != .still {
                resumes = nil
            } else if oldValue != .still {
                resumes = oldValue == .corner ? .corner : nil
            }
        }
    }
    /// Where it roamed before it was told to stay, when that was not the
    /// whole screen. Absent in earlier saves and while it is roaming.
    package var resumes: Roaming?
    // Retain the legacy key for compatibility with existing profiles.
    package var bubbles = false
    package var cheeky = false
    package var displayID: UInt32?
    package var sitOnLeft = false
    package var reduceMotion = false
    /// Absent until the player decides. System alerts stay off by default.
    package var alerts: Bool?
    package init() {}
}

package struct CareDay: Codable, Sendable, Identifiable, Equatable {
    package let day: Day
    package var interactions: Int
    package var id: Day { day }
}

package struct Game: Codable, Sendable, Equatable {
    package var version = 1
    package var companion: Companion
    package var ancestors: [Companion] = []
    /// The characters the player has. Absent in saves from before the store.
    package var collection: [DesktopActor]?
    /// The characters that were bought, as the store's server last confirmed
    /// them. Absent until something is bought. See Storefront.swift.
    package var licensed: [DesktopActor]?
    package var preferences = Preferences()
    /// Stage portraits and family photos are shared local display preferences.
    package var portraits: PortraitSelection?
    /// Fixtures in the home scene. Absent in saves from before they existed.
    package var scene: HomeScene?
    package var monitoring = Monitoring()
    package var goals: [Goal] = []
    package var timer: FocusTimer?
    package private(set) var care: [CareDay] = []
    package private(set) var activities: [Activity] = []
    package static let retentionDays = 30

    package init(now: Date) { companion = Companion(now: now) }

    package func todaysGoals(_ day: Day) -> [Goal] { goals.filter { $0.visible(on: day) } }

    @discardableResult
    package mutating func toggleGoal(_ id: UUID, day: Day) -> Bool {
        guard let i = goals.firstIndex(where: { $0.id == id }), !goals[i].archived,
            day >= goals[i].created
        else { return false }
        if timer?.goalID == id { timer = nil }
        if goals[i].completed.contains(day) {
            goals[i].completed.removeAll { $0 == day }
            if day == Day(companion.metAt) { companion.previousChecks?.remove(id) }
            return false
        }
        guard goals[i].repeats || goals[i].completed.isEmpty else { return false }
        goals[i].completed.append(day)
        return true
    }

    package mutating func saveGoal(_ goal: Goal) {
        var goal = goal
        goal.title = String(goal.title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(50))
        guard !goal.title.isEmpty else { return }
        goal.minutes = min(180, max(0, goal.minutes))
        if let i = goals.firstIndex(where: { $0.id == goal.id }) {
            if timer?.goalID == goal.id && (goals[i].minutes != goal.minutes || goal.archived) { timer = nil }
            // A sheet can stay open while a timer finishes.
            goal.completed = goals[i].completed
            goals[i] = goal
        } else {
            goals.append(goal)
        }
    }

    package mutating func deleteGoal(_ id: UUID) {
        if timer?.goalID == id { timer = nil }
        goals.removeAll { $0.id == id }
        companion.previousChecks?.remove(id)
    }

    @discardableResult
    package mutating func startTimer(for id: UUID, at now: Date) -> Bool {
        guard timer == nil, let goal = goals.first(where: { $0.id == id }),
            goal.visible(on: Day(now)), !goal.isDone(Day(now)), goal.minutes > 0
        else { return false }
        timer = FocusTimer(goal: goal, now: now)
        return true
    }

    /// A countdown is a user commitment, not a second activity monitor.
    /// Completion is applied once, on the day the countdown actually ended.
    @discardableResult
    package mutating func resolveTimer(at now: Date) -> Goal? {
        guard let timer, let end = timer.finishDate, end <= now else { return nil }
        self.timer = nil
        guard let goal = goals.first(where: { $0.id == timer.goalID }),
            !goal.isDone(Day(end)), toggleGoal(goal.id, day: Day(end))
        else { return nil }
        return goal
    }

    package mutating func interact(_ day: Day) {
        if let i = care.firstIndex(where: { $0.day == day }) {
            care[i].interactions = min(care[i].interactions + 1, 3)
        } else {
            care.append(CareDay(day: day, interactions: 1))
        }
    }

    package mutating func record(_ entry: Activity) {
        guard entry.seconds > 0, entry.seconds.isFinite else { return }
        if let appID = entry.appID {
            // Recheck consent at commit time as well as at sampling time.
            guard monitoring.permits(appID, category: entry.category) else { return }
            if let i = activities.lastIndex(where: {
                !$0.edited && $0.day == entry.day && $0.appID == appID && $0.category == entry.category
            }) {
                activities[i].seconds = min(86_400, activities[i].seconds + entry.seconds)
                return
            }
        }
        var checked = entry
        checked.seconds = min(86_400, checked.seconds)
        checked.label = String(checked.label.trimmingCharacters(in: .whitespacesAndNewlines).prefix(64))
        guard !checked.label.isEmpty else { return }
        activities.append(checked)
    }

    /// Corrected records are sealed. New samples must not undo a correction.
    package mutating func correct(_ id: UUID, category: ActivityKind, seconds: Double, label: String? = nil) {
        guard let i = activities.firstIndex(where: { $0.id == id }), seconds > 0, seconds.isFinite else { return }
        if let label, !activities[i].automatic {
            let name = label.trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty { activities[i].label = String(name.prefix(64)) }
        }
        activities[i].category = category
        activities[i].seconds = min(86_400, seconds)
        activities[i].edited = true
    }

    package mutating func removeActivity(_ id: UUID) { activities.removeAll { $0.id == id } }
    package mutating func eraseActivities() { activities.removeAll() }
    package mutating func trimActivities(today: Day) {
        let earliest = today.shifted(1 - Self.retentionDays)
        activities.removeAll { $0.day < earliest }
    }
    package func totals(on day: Day) -> DailyTotals {
        activities.reduce(into: DailyTotals()) { if $1.day == day { $0.add($1) } }
    }
    package func growth(on day: Day) -> Growth { Growth(game: self, today: day) }
    package func mayTease(at date: Date) -> Bool {
        preferences.cheeky && companion.clock.stage(date).isAdult && growth(on: Day(date)).bond >= 70
    }

    @discardableResult
    package mutating func startNextGeneration(at now: Date) -> Bool {
        companion.advance(to: now)
        guard companion.has(.grandchild) else { return false }
        ancestors.append(companion)
        companion = Companion(name: companion.grandchildName, now: now, pace: companion.clock.pace)
        companion.identity = ancestors.last?.identity
        let firstDay = Day(now)
        companion.previousChecks = Set(goals.filter { $0.completed.contains(firstDay) }.map(\.id))
        if companion.name == companion.grandchildName { companion.grandchildName = "보미" }
        preferences.cheeky = false
        care = []
        return true
    }
}
