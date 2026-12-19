import Foundation
import LoopCore

/// Buying, from the app's side: opens checkouts, remembers which are still
/// open, and asks the server what came of them. It grants nothing itself;
/// what it returns is the server's word, for the game to take.
package actor Purchases {
    package nonisolated let site: StoreSite
    private let client: StoreClient
    private let file: PurchaseFile
    private var front: (storefront: Storefront, read: Date)?

    package init(site: StoreSite, directory: URL, transport: any StoreTransport = NetworkTransport()) {
        self.site = site
        client = StoreClient(site: site, transport: transport)
        file = PurchaseFile(directory: directory, environment: site.environment)
    }

    /// What the server said, and whether to keep looking.
    package struct Standing: Equatable, Sendable {
        /// Every bought character that is still the buyer's.
        package let actors: [DesktopActor]
        /// Checkouts opened here that came to an end with this answer.
        package let settled: [Entitlements.Receipt]
        /// A checkout opened here is still unpaid.
        package let waiting: Bool
        /// It was opened recently enough to look again in a few seconds.
        package let watching: Bool
    }

    /// What is on sale. Closed while the server says so, and while it
    /// cannot be reached: nothing is given away for want of an answer.
    package func storefront(now: Date = Date()) async -> Storefront {
        // An open store is asked again after five minutes, a closed one sooner.
        if let front, now.timeIntervalSince(front.read) < (front.storefront.isOpen ? 300 : 15) {
            return front.storefront
        }
        let read = (try? await client.storefront()) ?? .closed
        front = (read, now)
        return read
    }

    /// Sales were refused: ask again before showing a price.
    package func forgetStorefront() { front = nil }

    /// Opens a checkout for the order. The secret is on disk before it is
    /// used: an order paid for by a secret that was then lost could never
    /// be claimed.
    package func begin(_ order: Order, now: Date = Date()) async throws(StoreError) -> Checkout {
        var record = try file.load()
        let secret: InstallSecret
        if let kept = record.key {
            secret = kept
        } else {
            secret = .make()
            record.secret = secret.value
            try file.save(record)
        }
        let checkout = try await client.checkout(order, secret: secret)
        // Something else may have been written while the server answered.
        record = try file.load()
        if !record.pending.contains(where: { $0.transaction == checkout.transaction }) {
            record.pending.append(.init(transaction: checkout.transaction, opened: now))
        }
        try file.save(record)
        return checkout
    }

    /// Asks the server what was bought, when the occasion calls for it.
    /// Nil when it did not ask. A failure changes nothing: only an answer
    /// can take a character away.
    package func refresh(
        on occasion: RefreshPolicy.Occasion, now: Date = Date()
    ) async throws(StoreError) -> Standing? {
        let before = try file.load()
        guard let secret = before.key,
            RefreshPolicy.asks(
                on: occasion, hasSecret: true, opened: before.pending.map(\.opened), checked: before.checked, now: now)
        else { return nil }
        let answer = try await client.entitlements(secret: secret)
        var record = try file.load()
        let ended = Dictionary(
            answer.orders.filter { $0.status != .pending }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var settled = [Entitlements.Receipt]()
        record.pending.removeAll { open in
            if let receipt = ended[open.transaction] {
                settled.append(receipt)
                return true
            }
            return !RefreshPolicy.keeps(open.opened, now: now)
        }
        record.checked = now
        try file.save(record)
        let opened = record.pending.map(\.opened)
        return Standing(
            actors: answer.actors, settled: settled, waiting: !opened.isEmpty,
            watching: RefreshPolicy.watching(opened, now: now))
    }

    /// Without asking anyone: whether a checkout opened here is unsettled,
    /// and whether it is recent enough to keep looking.
    package func open(now: Date = Date()) -> (waiting: Bool, watching: Bool) {
        guard let record = try? file.load() else { return (false, false) }
        let opened = record.pending.map(\.opened).filter { RefreshPolicy.keeps($0, now: now) }
        return (!opened.isEmpty, RefreshPolicy.watching(opened, now: now))
    }
}
