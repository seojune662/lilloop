import Testing
import Foundation
import LoopCore

@Suite struct SiteTests {
    private var browser: AppRule {
        var app = AppRule(id: "com.apple.Safari", name: "Safari")
        app.sites = [
            SiteRule("youtube.com", category: .leisure)!,
            SiteRule("music.youtube.com", category: nil)!,
            SiteRule("class.youtube.com", category: .focus)!,
        ]
        return app
    }

    @Test func validAndInvalidDomains() {
        #expect(SiteRule("  YouTube.com.  ", category: .leisure)?.domain == "youtube.com")
        for invalid in [
            "", "com", "co_m", "com..example", "https://example.org", "example.org/path", "*.com",
            "example.org:80", "example.org?x=y", "a.test@evil.org", "-.com", ".org", ".youtube.com",
            "bad-.edu", "192.168.0.1", "foo.9", String(repeating: "A", count: 64) + ".com",
        ] {
            #expect(SiteRule(invalid, category: .focus) == nil)
        }
    }

    @Test func siteScopeHonorsSubdomainExclusionsAndActualHost() throws {
        let rules = try #require(browser.sites)
        func category(_ string: String) -> ActivityKind? {
            SiteRule.classify(URL(string: string)!, rules: rules)
        }
        #expect(category("https://youtube.com") == .leisure)
        #expect(category("https://WWW.youtube.COM:443/watch?v=example") == .leisure)
        #expect(category("http://sub.class.youtube.com/video") == .focus)
        #expect(category("http://music.youtube.com/video") == nil)
        #expect(category("https://sub.music.youtube.com/") == nil)
        #expect(category("https://notyoutube.com/") == nil)
        #expect(category("https://youtube.com.example.org") == nil)
        #expect(category("https://youtube.com@unrelated.org/") == nil)
        #expect(category("https://example.org/redirect?url=https://youtube.com") == nil)
        #expect(category("file://youtube.com/example") == nil)
        #expect(category("about:blank") == nil)
    }

    @Test func siteConsentHasNoImplicitAppWideFallback() throws {
        var settings = Monitoring()
        settings.rules = [browser]
        #expect(!settings.wantsSites)
        #expect(settings.permission(for: browser.id, trusted: true, visible: true) == nil)
        settings.recordTime = true
        #expect(settings.wantsSites)
        #expect(!settings.wantsAppTime)
        #expect(settings.permission(for: browser.id, trusted: false, visible: true) == nil)
        settings.rules[0].category = .neutral
        #expect(!settings.wantsAppTime)
        let permission = try #require(settings.permission(for: browser.id, trusted: true, visible: false))
        #expect(permission.category == nil)
        #expect(!permission.geometry)
        #expect(permission.matched(nil) == nil)
        #expect(permission.matched(.neutral) == nil)
        #expect(permission.matched(.focus)?.category == .focus)
        #expect(permission.matched(.leisure)?.sites == [])
        settings.rules[0].excluded = true
        #expect(settings.permission(for: browser.id, trusted: true, visible: true) == nil)
        settings.rules[0].excluded = false
        settings.paused = true
        #expect(settings.permission(for: browser.id, trusted: true, visible: true) == nil)
    }

    @Test func visitedAddressesNeverEnterStorage() throws {
        let now = Date()
        var game = Game(now: now)
        game.monitoring.recordTime = true
        game.monitoring.rules = [browser]
        let p = try #require(game.monitoring.permission(for: browser.id, trusted: true, visible: false))
        let url = try #require(URL(string: "https://abcdef.youtube.com/watch?token=a_PRIVATE_token"))
        let kind = SiteRule.classify(url, rules: p.sites)
        var meter = ActivityMeter()
        let allowed = p.matched(kind)
        _ = meter.observe(allowed, day: Day(now), uptime: 5, idleSeconds: 1)
        let interval = meter.observe(allowed, day: Day(now), uptime: 6, idleSeconds: 1)
        game.record(try #require(interval))
        let saved = String(decoding: try JSONEncoder().encode(game), as: UTF8.self)
        #expect(!saved.contains("abcdef.youtube"))
        #expect(!saved.contains("PRIVATE"))
        #expect(!saved.contains("watch?"))
        #expect(game.activities.first?.label == "Safari")
        #expect(game.activities.first?.category == .leisure)
    }
}
