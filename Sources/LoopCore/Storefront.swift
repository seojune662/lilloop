import Foundation

// 사용자 결정(2026-12-18): 캐릭터 하나, 고른 다섯, 전부를 판다. 치즈 고양이와 아기는
// 무료다. What was bought is whatever the store's server confirms, never
// what a checkout page showed.

/// What the store charges for and what it costs right now. There is one only
/// in a build that sells. Without it nothing has a price and every character
/// is free to take.
package struct Storefront: Equatable, Sendable {
    /// The three things on sale.
    package enum Offer: String, CaseIterable, Codable, Sendable {
        case single, five, all
        /// How many characters the buyer names. The whole store names none.
        package var count: Int? {
            switch self {
            case .single: 1
            case .five: 5
            case .all: nil
            }
        }
    }

    package struct Price: Equatable, Sendable {
        /// In the currency's smallest unit, as the payment provider writes it.
        package let amount: String
        package let currency: String
        /// As the server wrote it for showing: "₩1,100".
        package let label: String
        package init(amount: String, currency: String, label: String) {
            self.amount = amount; self.currency = currency; self.label = label
        }
    }

    /// What can be bought right now. Empty while sales are closed and until
    /// the server has answered.
    package let prices: [Offer: Price]
    package let selling: Set<DesktopActor>

    /// A store that charges and is not open: nothing can be bought, and
    /// nothing it would charge for is given away.
    package static let closed = Storefront(prices: [:], selling: [])

    package init(prices: [Offer: Price], selling: Set<DesktopActor>) {
        // The two free characters are never for sale.
        let sold: Set<DesktopActor> = prices.isEmpty ? [] : selling.filter { !$0.isStarter }
        self.selling = sold
        self.prices = sold.isEmpty ? [:] : prices
    }

    package var isOpen: Bool { !prices.isEmpty }
    /// Open or not, everything but the two starters has to be bought.
    package func charges(for actor: DesktopActor) -> Bool { !actor.isStarter }
    package func sells(_ actor: DesktopActor) -> Bool { selling.contains(actor) }
    package func label(_ offer: Offer) -> String? { prices[offer]?.label }
}

/// One purchase, checked against what the player has and what is on sale.
package struct Order: Equatable, Sendable {
    package let offer: Storefront.Offer
    /// In the store's order. The whole store names none.
    package let actors: [DesktopActor]
}

package enum OrderProblem: Error, Equatable, Sendable {
    /// That offer has no price right now.
    case closed
    /// Not as many characters as the offer is for.
    case count
    case repeated
    case notForSale(DesktopActor)
    case owned(DesktopActor)
    /// The whole store, when all of it is already here.
    case nothingLeft
}

package extension Game {
    /// What is on sale that the player does not have, in the store's order.
    func missing(in storefront: Storefront) -> [DesktopActor] {
        DesktopActor.allCases.filter { storefront.sells($0) && !owns($0) }
    }

    func order(
        _ offer: Storefront.Offer, _ actors: [DesktopActor] = [], in storefront: Storefront
    ) throws(OrderProblem) -> Order {
        guard storefront.prices[offer] != nil else { throw .closed }
        guard let count = offer.count else {
            guard !missing(in: storefront).isEmpty else { throw .nothingLeft }
            return Order(offer: offer, actors: [])
        }
        guard actors.count == count else { throw .count }
        guard Set(actors).count == count else { throw .repeated }
        for actor in actors {
            guard storefront.sells(actor) else { throw .notForSale(actor) }
            guard !owns(actor) else { throw .owned(actor) }
        }
        return Order(offer: offer, actors: DesktopActor.allCases.filter(actors.contains))
    }

    /// The server's word on what was bought replaces what was held before:
    /// a purchase adds to it and a refund takes away. Answers whether
    /// anything changed.
    @discardableResult
    mutating func license(_ actors: [DesktopActor]) -> Bool {
        let confirmed = Set(actors)
        let next = DesktopActor.allCases.filter(confirmed.contains)
        guard next != (licensed ?? []) else { return false }
        // An earlier save works out what was free from what it wears. Settle
        // that first, or a bought character it wore would count as free.
        if collection == nil { collection = free }
        licensed = next.isEmpty ? nil : next
        // A character received with a code is not the store's to take.
        if !owns(preferences.desktop.own) {
            let have = owned
            preferences.desktop.own =
                DesktopActor.starters.first(where: have.contains) ?? have.first ?? .original
        }
        return true
    }
}
