import Foundation
import Testing
@testable import LoopStore

@Suite struct StoreSiteTests {
    @Test func anOriginIsHTTPSWithAHostAndNothingElse() {
        #expect(StoreSite(origin: "https://www.lilloop.app", environment: .live)?.origin.absoluteString == "https://www.lilloop.app")
        #expect(StoreSite(origin: "https://WWW.LilLoop.app/", environment: .live)?.origin.absoluteString == "https://www.lilloop.app")
        #expect(StoreSite(origin: "https://shop.example:443", environment: .sandbox)?.origin.absoluteString == "https://shop.example")
        #expect(StoreSite(origin: "https://shop.example:8443", environment: .sandbox)?.origin.absoluteString == "https://shop.example:8443")
        for bad in [
            "http://www.lilloop.app", "www.lilloop.app", "https://", "https://user@shop.example", "https://u:p@shop.example",
            "https://shop.example/api", "https://shop.example?x=1", "https://shop.example#x", "file:///tmp", "",
        ] {
            #expect(StoreSite(origin: bad, environment: .sandbox) == nil, "\(bad)")
        }
        #expect(StoreSite.production.origin.absoluteString == "https://www.lilloop.app")
        #expect(StoreSite.production.environment == .live)
    }

    @Test func eachSideHasItsOwnAddresses() {
        #expect(StoreSite.production.endpoint("config").absoluteString == "https://www.lilloop.app/api/live/config")
        #expect(Fixture.site.endpoint("entitlements").absoluteString == "https://shop.example/api/sandbox/entitlements")
        #expect(Fixture.site.endpoint("checkout").absoluteString == "https://shop.example/api/sandbox/checkout")
    }

    @Test func onlyThePagesOfTheStoresOwnSiteAreTrusted() {
        let site = StoreSite.production
        let trusts = { site.trusts(URL(string: $0)!) }
        #expect(trusts("https://www.lilloop.app/pay/?_ptxn=txn_1"))
        #expect(trusts("https://WWW.LILLOOP.APP:443/pay/"))
        #expect(!trusts("http://www.lilloop.app/pay/"))
        #expect(!trusts("https://lilloop.app/pay/"))
        #expect(!trusts("https://www.lilloop.app.evil.example/pay/"))
        #expect(!trusts("https://evil.example/www.lilloop.app/pay/"))
        #expect(!trusts("https://www.lilloop.app@evil.example/pay/"))
        #expect(!trusts("https://user@www.lilloop.app/pay/"))
        #expect(!trusts("https://www.lilloop.app:8443/pay/"))
        #expect(!trusts("lilloop://purchase"))
        #expect(!trusts("file:///Applications"))
    }

    @Test func theSwitchIsOffUnlessTheBuildSells() {
        #expect(StoreSite.resolve(salesFlag: false, variables: [:]) == nil)
        #expect(StoreSite.resolve(salesFlag: false, variables: ["LILLOOP_STORE_ORIGIN": "https://shop.example"]) == nil)
        #expect(StoreSite.resolve(salesFlag: true, variables: [:]) == .production)
    }

    @Test func aDevelopmentRunCanAskForTheSandboxAndNeverGetsRealMoneyInstead() {
        let sandbox = StoreSite.resolve(
            salesFlag: false, variables: ["LILLOOP_STORE": "sandbox", "LILLOOP_STORE_ORIGIN": "https://shop.example"])
        #expect(sandbox == Fixture.site)
        // Asked for and not possible: nothing, also in a build that sells.
        #expect(StoreSite.resolve(salesFlag: true, variables: ["LILLOOP_STORE": "sandbox"]) == nil)
        #expect(
            StoreSite.resolve(
                salesFlag: true, variables: ["LILLOOP_STORE": "sandbox", "LILLOOP_STORE_ORIGIN": "http://shop.example"])
                == nil)
        #expect(
            StoreSite.resolve(salesFlag: true, variables: ["LILLOOP_STORE": "live", "LILLOOP_STORE_ORIGIN": "https://x.example"])
                == nil)
    }

    @Test func aSandboxRunKeepsItsOwnSaveAndItsOwnFile() {
        let live = URL(fileURLWithPath: "/Users/x/Library/Application Support/LilLoop", isDirectory: true)
        #expect(StoreSite.production.saveDirectory(beside: live) == live)
        let apart = Fixture.site.saveDirectory(beside: live)
        #expect(apart.path == "/Users/x/Library/Application Support/LilLoop-Sandbox")
        #expect(PurchaseFile(directory: live, environment: .live).url.lastPathComponent == "purchases.json")
        #expect(PurchaseFile(directory: apart, environment: .sandbox).url.lastPathComponent == "purchases-sandbox.json")
    }
}
