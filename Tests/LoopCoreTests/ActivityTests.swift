import Testing
import Foundation
import LoopCore

@Suite struct ActivityTests {
    let now = Day(Date()).noon
    var day: Day { Day(now) }
    let app = AppRule(id: "com.example.design", name: "그리기", category: .focus, useGeometry: true)

    var optedIn: Monitoring {
        var policy = Monitoring()
        policy.rules = [app]
        policy.recordTime = true
        policy.readGeometry = true
        return policy
    }

    @Test func newGameNeverCollects() {
        let game = Game(now: now)
        #expect(game.activities.isEmpty)
        #expect(!game.monitoring.wantsTime)
        #expect(!game.monitoring.wantsGeometry)
        #expect(game.monitoring.permission(for: app.id, trusted: true, visible: true) == nil)
    }

    @Test func leastPrivilegeMatrix() {
        for mask in 0..<256 {
            let enabled: (Int) -> Bool = { mask & (1 << $0) != 0 }
            let time = enabled(0), geometry = enabled(1), paused = enabled(2), excluded = enabled(3)
            let classified = enabled(4), play = enabled(5), trusted = enabled(6), visible = enabled(7)
            var policy = Monitoring()
            policy.recordTime = time
            policy.readGeometry = geometry
            policy.paused = paused
            policy.rules = [
                AppRule(
                    id: app.id, name: app.name, category: classified ? .focus : nil,
                    useGeometry: play, excluded: excluded)
            ]
            let p = policy.permission(for: app.id, trusted: trusted, visible: visible)
            let allowed = !paused && !excluded
            #expect((p?.category == .focus) == (allowed && time && classified))
            #expect((p?.geometry == true) == (allowed && geometry && play && trusted && visible))
            #expect(policy.permission(for: "unrelated.app", trusted: trusted, visible: visible) == nil)
            #expect(policy.permission(for: "", trusted: trusted, visible: visible) == nil)
        }
    }

    @Test func meteringDoesNotBridgeUnknownOrIdleIntervals() throws {
        let p = try #require(optedIn.permission(for: app.id, trusted: false, visible: true))
        var meter = ActivityMeter()
        #expect(meter.observe(p, day: day, uptime: 1, idleSeconds: 2) == nil)
        #expect(meter.observe(p, day: day, uptime: 2.5, idleSeconds: 3)?.seconds == 1.5)
        #expect(meter.observe(nil, day: day, uptime: 3, idleSeconds: 1) == nil)
        #expect(meter.observe(p, day: day, uptime: 4, idleSeconds: 1) == nil)
        #expect(meter.observe(p, day: day, uptime: 5, idleSeconds: 120) == nil)
        #expect(meter.observe(p, day: day, uptime: 6, idleSeconds: 1) == nil)
        #expect(meter.observe(p, day: day, uptime: 7, idleSeconds: 1)?.seconds == 1)
        #expect(meter.observe(p, day: day, uptime: 180, idleSeconds: 2) == nil)
        #expect(meter.observe(p, day: day.shifted(1), uptime: 181, idleSeconds: 2) == nil)
        #expect(meter.observe(p, day: day.shifted(1), uptime: 179, idleSeconds: 2) == nil)
        meter.reset()
        #expect(meter.observe(p, day: day, uptime: 180, idleSeconds: 2) == nil)
    }

    @Test func appSwitchCannotCrossCharge() throws {
        var state = optedIn
        state.rules.append(AppRule(id: "second", name: "Other", category: .leisure))
        let a = state.permission(for: app.id, trusted: false, visible: false)
        let b = state.permission(for: "second", trusted: false, visible: false)
        var meter = ActivityMeter()
        _ = meter.observe(a, day: day, uptime: 1, idleSeconds: 0)
        #expect(meter.observe(b, day: day, uptime: 2, idleSeconds: 0) == nil)
        let result = meter.observe(b, day: day, uptime: 3, idleSeconds: 0)
        let record = try #require(result)
        #expect(record.appID == "second")
        #expect(record.category == .leisure)
        #expect(meter.observe(a, day: day, uptime: 4, idleSeconds: 0) == nil)
    }

    @Test func watchingWithoutInputRequiresAnExplicitRule() throws {
        var prefs = optedIn
        let original = try #require(prefs.permission(for: app.id, trusted: false, visible: false))
        #expect(!original.accepts(idleSeconds: 1800))
        prefs.rules[0].includeIdle = true
        let watching = try #require(prefs.permission(for: app.id, trusted: false, visible: false))
        var meter = ActivityMeter()
        #expect(meter.observe(watching, day: day, uptime: 0, idleSeconds: 1800) == nil)
        #expect(meter.observe(watching, day: day, uptime: 1, idleSeconds: 1801)?.seconds == 1)
        // Choosing hands-free viewing cannot bridge sleep, app switches, or pauses.
        #expect(meter.observe(watching, day: day, uptime: 135, idleSeconds: 1900) == nil)
        #expect(meter.observe(original, day: day, uptime: 136, idleSeconds: 1901) == nil)
        prefs.recordTime = false
        #expect(prefs.permission(for: app.id, trusted: true, visible: true)?.includeIdle == false)
    }

    @Test func revokedBeforeDeliveryDropsSample() {
        var game = Game(now: now)
        game.monitoring = optedIn
        let row = Activity(day: day, label: app.name, seconds: 25, category: .focus, appID: app.id)
        game.monitoring.paused = true
        game.record(row)
        game.monitoring = optedIn
        game.monitoring.rules[0].excluded = true
        game.record(row)
        game.monitoring.rules[0].excluded = false
        game.monitoring.rules[0].category = .rest
        game.record(row)
        #expect(game.activities.isEmpty)
    }

    @Test func correctedEntriesAreSealed() throws {
        var game = Game(now: now)
        game.monitoring = optedIn
        for _ in 0...2 {
            game.record(Activity(day: day, label: app.name, seconds: 600, category: .focus, appID: app.id))
        }
        #expect(game.activities.count == 1)
        let entry = try #require(game.activities.first)
        #expect(entry.seconds == 1800)
        game.correct(entry.id, category: .rest, seconds: 900)
        #expect(game.activities[0].edited)
        #expect(game.activities[0].detected == .focus)
        game.record(Activity(day: day, label: app.name, seconds: 90, category: .focus, appID: app.id))
        #expect(game.activities.count == 2)
        #expect(game.totals(on: day).rest == 900)
        #expect(game.totals(on: day).focus == 90)
        game.removeActivity(entry.id)
        #expect(game.totals(on: day).rest == 0)
        game.eraseActivities()
        #expect(game.activities.isEmpty)
        #expect(game.monitoring == optedIn)
    }

    @Test func thirtyLocalDatesOfRetention() {
        var game = Game(now: now)
        for i in 0...40 {
            game.record(Activity(day: day.shifted(-i), label: "시간", seconds: 10, category: .focus))
        }
        game.trimActivities(today: day)
        #expect(game.activities.count == 30)
        #expect(game.activities.last?.day == day.shifted(-29))
        #expect(game.activities.first?.day == day)
    }

    @Test func manualEntriesDoNotRequireObservation() {
        var game = Game(now: now)
        game.record(Activity(day: day, label: "영어 듣기", seconds: 900, category: .focus))
        game.record(Activity(day: day, label: "기타", seconds: 120, category: .neutral))
        game.record(Activity(day: day, label: "   ", seconds: 123, category: .leisure))
        game.record(Activity(day: day, label: "잘못된 시간", seconds: -.infinity, category: .leisure))
        game.record(Activity(day: day, label: "잘못된 시간", seconds: .nan, category: .leisure))
        #expect(game.activities.count == 2)
        #expect(game.totals(on: day).total == 1020)
        #expect(!game.monitoring.recordTime)
        #expect(game.growth(on: day).mood > 72)
    }
}
