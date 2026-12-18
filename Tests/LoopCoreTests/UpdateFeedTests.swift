import Foundation
import Testing

@testable import LoopCore

struct UpdateFeedTests {
    private func feed(tag: String = "v0.4.0", draft: Bool = false, prerelease: Bool = false, assets: String? = nil)
        -> Data
    {
        let image = """
            {"name": "LIL-LOOP-0.4.0.dmg", "size": 320586758, "state": "uploaded",
             "digest": "sha256:D51125DE41BD775DA401254ACE9851DE60B110B4B995EB244B6EDD5141229EEA",
             "browser_download_url": "https://github.com/seojune662/lilloop/releases/download/v0.4.0/LIL-LOOP-0.4.0.dmg"}
            """
        return Data(
            """
            {"tag_name": "\(tag)", "draft": \(draft), "prerelease": \(prerelease),
             "html_url": "https://github.com/seojune662/lilloop/releases/tag/\(tag)",
             "body": "notes", "assets": [\(assets ?? image)]}
            """.utf8)
    }

    @Test func versionsCompareByNumberNotText() throws {
        let v = { (text: String) in try #require(AppVersion(text)) }
        #expect(try v("0.3.0") < v("0.4.0"))
        #expect(try v("0.9.0") < v("0.10.0"))
        #expect(try v("v1.2") == v("1.2.0"))
        #expect(try !(v("1.2.0") < v("1.2")))
        #expect(try v("1.2.1") > v("1.2"))
        #expect(try v("V2").description == "2")
        for broken in ["", "v", "1..2", "0.5.0-beta", "1.2.3.4.5", "abc", "1.x", "١.٢"] {
            #expect(AppVersion(broken) == nil, "\(broken)")
        }
    }

    @Test func readsTheReleaseAndItsDiskImage() throws {
        let release = try #require(try UpdateFeed.release(from: feed()))
        #expect(release.version == AppVersion("0.4.0"))
        #expect(release.download.absoluteString.hasSuffix("/v0.4.0/LIL-LOOP-0.4.0.dmg"))
        #expect(release.size == 320_586_758)
        #expect(release.sha256 == "d51125de41bd775da401254ace9851de60b110b4b995eb244b6edd5141229eea")
        #expect(release.page?.absoluteString == "https://github.com/seojune662/lilloop/releases/tag/v0.4.0")
    }

    @Test func offersNothingThatIsNotAPublishedImage() throws {
        #expect(try UpdateFeed.release(from: feed(draft: true)) == nil)
        #expect(try UpdateFeed.release(from: feed(prerelease: true)) == nil)
        #expect(try UpdateFeed.release(from: feed(tag: "nightly")) == nil)
        #expect(try UpdateFeed.release(from: feed(assets: "")) == nil)
        let elsewhere = """
            {"name": "LIL-LOOP-0.4.0.dmg", "size": 10,
             "browser_download_url": "https://example.com/seojune662/lilloop/releases/download/v0.4.0/LIL-LOOP-0.4.0.dmg"}
            """
        #expect(try UpdateFeed.release(from: feed(assets: elsewhere)) == nil)
        let plain = """
            {"name": "LIL-LOOP-0.4.0.dmg", "size": 10,
             "browser_download_url": "http://github.com/seojune662/lilloop/releases/download/v0.4.0/LIL-LOOP-0.4.0.dmg"}
            """
        #expect(try UpdateFeed.release(from: feed(assets: plain)) == nil)
        let otherProject = """
            {"name": "LIL-LOOP-0.4.0.dmg", "size": 10,
             "browser_download_url": "https://github.com/someone/else/releases/download/v0.4.0/LIL-LOOP-0.4.0.dmg"}
            """
        #expect(try UpdateFeed.release(from: feed(assets: otherProject)) == nil)
        let notes = """
            {"name": "notes.txt", "size": 10,
             "browser_download_url": "https://github.com/seojune662/lilloop/releases/download/v0.4.0/notes.txt"}
            """
        #expect(try UpdateFeed.release(from: feed(assets: notes)) == nil)
        #expect(throws: (any Error).self) { try UpdateFeed.release(from: Data("{}".utf8)) }
    }

    @Test func aMalformedDigestIsIgnoredNotTrusted() throws {
        let odd = """
            {"name": "LIL-LOOP-0.4.0.dmg", "size": 10, "digest": "sha256:xyz",
             "browser_download_url": "https://github.com/seojune662/lilloop/releases/download/v0.4.0/LIL-LOOP-0.4.0.dmg"}
            """
        let release = try #require(try UpdateFeed.release(from: feed(assets: odd)))
        #expect(release.sha256 == nil)
    }

    @Test func checksComeAroundAgain() {
        let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let hours = { (h: Double) in now.addingTimeInterval(h * 3600) }
        #expect(UpdateFeed.due(last: nil, now: now, every: 8 * 3600))
        #expect(!UpdateFeed.due(last: hours(-7), now: now, every: 8 * 3600))
        #expect(UpdateFeed.due(last: hours(-8), now: now, every: 8 * 3600))
        // The clock was set back: a "last check" in the future does not block them.
        #expect(UpdateFeed.due(last: hours(30), now: now, every: 8 * 3600))
    }
}
