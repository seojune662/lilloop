import Foundation
import Testing
import LoopCore
@testable import LoopStore

/// The app's own client and a real save against a real sandbox server, one
/// step at a time, with a person or a browser paying in between. Skipped
/// unless asked for:
///
///     LILLOOP_E2E_ORIGIN=https://…  the sandbox server (never the live one),
///                                   or http://127.0.0.1:8787, the one on this
///                                   Mac (Site/api/_dev/server.js)
///     LILLOOP_E2E_DIR=/path         kept between steps: the save, the secret
///     LILLOOP_E2E_STEP=…            one of
///         checkout:<offer>[:<actor,actor>]   writes <dir>/checkout-url.txt
///         expect:<actor,actor>               the server says they are bought
///         expectNot:<actor,actor>            the server says they are not
///         status                             prints what the server says
///         code:<code>                        uses a code and fetches what it brings
///         codeFails:<code>                   the server does not take it
///         holds:<id,id>                      the characters the server says came
///                                            with codes; the rest are thrown out
///     LILLOOP_E2E_WAIT=60           seconds an expectation may take
@Suite struct EndToEndTests {
    private static let environment = ProcessInfo.processInfo.environment
    private static var asked: Bool {
        environment["LILLOOP_E2E_ORIGIN"] != nil && environment["LILLOOP_E2E_DIR"] != nil
            && environment["LILLOOP_E2E_STEP"] != nil
    }

    @Test(.enabled(if: asked)) func step() async throws {
        let env = Self.environment
        let origin = env["LILLOOP_E2E_ORIGIN"] ?? "", near = Nearby(origin)
        let site = try #require(StoreSite(origin: near == nil ? origin : "https://store.test", environment: .sandbox))
        let directory = URL(fileURLWithPath: try #require(env["LILLOOP_E2E_DIR"]), isDirectory: true)
        let parts = try #require(env["LILLOOP_E2E_STEP"]).split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        let said = parts.count > (parts[0] == "checkout" ? 2 : 1) ? parts.last! : ""
        let named = try ["checkout", "expect", "expectNot"].contains(parts[0])
            ? said.split(separator: ",").map { try #require(DesktopActor(rawValue: String($0)), "unknown character \($0)") } : []
        let store = LocalStore(directory: directory)
        var game = try store.load(now: Date())
        if !game.isSetUp {
            game.begin(name: "시험", with: .tabby, look: .first, at: Date(), firstLaunch: true)
            try store.save(game)
        }
        let purchases = Purchases(site: site, directory: directory, transport: near)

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
        case "code":
            let began = Date(), gift = try await purchases.redeem(said)
            let item = try await purchases.fetch(gift)
            print("E2E received \(item.id) \(item.title) \(gift.files.count) files \(gift.size) bytes in \(String(format: "%.2f", Date().timeIntervalSince(began))) s \(item.folder.path)")
            #expect(purchases.shelf.items().contains(item))
        case "codeFails":
            do {
                let gift = try await purchases.redeem(said)
                Issue.record("the server took it: \(gift.id)")
            } catch {
                print("E2E refused \(error)")
            }
        case "holds":
            let standing = try #require(try await purchases.refresh(on: .manual), "no secret: use a code first")
            let characters = try #require(standing.characters, "the server did not say")
            #expect(Set(characters.map(\.id)) == Set(said.split(separator: ",").map(String.init)))
            for id in purchases.shelf.ids() where !characters.contains(where: { $0.id == id }) { purchases.shelf.remove(id) }
            for gift in characters { _ = try await purchases.fetch(gift) }
            print("E2E holds \(purchases.shelf.items().map { "\($0.id) \($0.title)" })")
        default:
            Issue.record("unknown step \(parts[0])")
        }
    }
}

/// The store on this Mac, which has no certificate to answer https with. The
/// client is not told: it speaks to `https://store.test`.
private struct Nearby: StoreTransport {
    let port: Int
    init?(_ origin: String) {
        guard let parts = URLComponents(string: origin), parts.scheme == "http", parts.host == "127.0.0.1",
            let port = parts.port
        else { return nil }
        self.port = port
    }
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        var request = request
        var parts = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!
        parts.scheme = "http"
        parts.host = "127.0.0.1"
        parts.port = port
        request.url = parts.url
        let (data, response) = try await URLSession(configuration: .ephemeral).data(for: request)
        return (data, response as! HTTPURLResponse)
    }
}
