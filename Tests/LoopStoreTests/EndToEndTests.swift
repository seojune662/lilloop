import Foundation
import Testing
import LoopCore
@testable import LoopStore

/// The app's own client and a real save against a real sandbox server, one
/// step at a time, with a person or a browser paying in between. Skipped
/// unless asked for:
///
///     LILLOOP_E2E_ORIGIN=https://…  the sandbox server (never the live one)
///     LILLOOP_E2E_DIR=/path         kept between steps: the save, the secret
///     LILLOOP_E2E_STEP=…            one of
///         checkout:<offer>[:<actor,actor>]   writes <dir>/checkout-url.txt
///         expect:<actor,actor>               the server says they are bought
///         expectNot:<actor,actor>            the server says they are not
///         status                             prints what the server says
///     LILLOOP_E2E_WAIT=60           seconds an expectation may take
@Suite struct EndToEndTests {
    private static let environment = ProcessInfo.processInfo.environment
    private static var asked: Bool {
        environment["LILLOOP_E2E_ORIGIN"] != nil && environment["LILLOOP_E2E_DIR"] != nil
            && environment["LILLOOP_E2E_STEP"] != nil
    }

    @Test(.enabled(if: asked)) func step() async throws {
        let env = Self.environment
        let site = try #require(StoreSite(origin: env["LILLOOP_E2E_ORIGIN"] ?? "", environment: .sandbox))
        let directory = URL(fileURLWithPath: try #require(env["LILLOOP_E2E_DIR"]), isDirectory: true)
        let parts = try #require(env["LILLOOP_E2E_STEP"]).split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        let named = try (parts.count > (parts[0] == "checkout" ? 2 : 1) ? parts.last! : "")
            .split(separator: ",").map { try #require(DesktopActor(rawValue: String($0)), "unknown character \($0)") }
        let store = LocalStore(directory: directory)
        var game = try store.load(now: Date())
        if !game.isSetUp {
            game.begin(name: "시험", with: .tabby, look: .first, at: Date(), firstLaunch: true)
            try store.save(game)
        }
        let purchases = Purchases(site: site, directory: directory)

        switch parts[0] {
        case "checkout":
            let offer = try #require(Storefront.Offer(rawValue: parts.count > 1 ? parts[1] : ""))
            let front = await purchases.storefront()
            try #require(front.isOpen, "the server says sales are closed, or did not answer")
            let order = try game.order(offer, named, in: front)
            let checkout = try await purchases.begin(order)
            try Data(checkout.url.absoluteString.utf8).write(to: directory.appendingPathComponent("checkout-url.txt"))
            print("E2E checkout \(offer.rawValue) \(front.label(offer) ?? "") \(checkout.transaction) \(checkout.url.absoluteString)")
        case "expect", "expectNot":
            let wanted = parts[0] == "expect"
            let wait = TimeInterval(env["LILLOOP_E2E_WAIT"] ?? "") ?? 60
            let deadline = Date().addingTimeInterval(wait)
            while true {
                // The same question the refresh button asks, and the same way of taking the answer.
                let standing = try #require(try await purchases.refresh(on: .manual), "no secret: open a checkout first")
                game.license(standing.actors)
                try store.save(game)
                print("E2E licensed \(standing.actors.map(\.rawValue)) waiting \(standing.waiting) settled \(standing.settled.map { "\($0.id) \($0.status.rawValue)" })")
                if named.allSatisfy({ game.owns($0) == wanted }) || Date() >= deadline { break }
                try await Task.sleep(for: .seconds(RefreshPolicy.interval))
            }
            let saved = try store.load(now: Date())
            for actor in named {
                #expect(saved.owns(actor) == wanted, "\(actor.rawValue) owned: \(saved.owns(actor))")
                if wanted { #expect(saved.licensed?.contains(actor) == true) }
            }
            if !wanted { #expect(!named.contains(saved.actor), "a refunded character is still on the desktop") }
        case "status":
            let standing = try #require(try await purchases.refresh(on: .manual), "no secret: open a checkout first")
            print("E2E licensed \(standing.actors.map(\.rawValue)) waiting \(standing.waiting) owned \(game.owned.map(\.rawValue))")
        default:
            Issue.record("unknown step \(parts[0])")
        }
    }
}
