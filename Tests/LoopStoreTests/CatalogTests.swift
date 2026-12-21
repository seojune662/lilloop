import Foundation
import Testing
import LoopCore

/// The server sells from `Site/api/_lib/catalog.json`. It has to name the
/// same characters as the app, in the same order.
@Suite struct CatalogTests {
    private struct Catalog: Decodable {
        struct Offer: Decodable { let count: Int? }
        let starters: [String]
        let paid: [String]
        let offers: [String: Offer]
    }

    @Test func theServersCatalogIsTheAppsCharacters() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("Site/api/_lib/catalog.json"))
        let catalog = try JSONDecoder().decode(Catalog.self, from: data)
        #expect(catalog.starters == DesktopActor.starters.map(\.rawValue))
        // A local build's own character (DesktopActor.localOnly) is not sold.
        #expect(catalog.paid == DesktopActor.released.filter { !$0.isStarter }.map(\.rawValue))
        #expect(catalog.paid.count == 22)
        #expect(Set(catalog.offers.keys) == Set(Storefront.Offer.allCases.map(\.rawValue)))
        for offer in Storefront.Offer.allCases {
            #expect(catalog.offers[offer.rawValue]?.count == offer.count)
        }
    }
}
