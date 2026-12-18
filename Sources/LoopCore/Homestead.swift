import Foundation

/// Things that share the home scene with the companion. The scene is drawn
/// back to front: backdrop, fixtures, people. Nothing is placed by default.
/// `house` is reserved so its artwork can arrive without a storage migration.
package struct Fixture: Codable, Equatable, Sendable, Identifiable {
    package enum Kind: String, Codable, Sendable, CaseIterable {
        case house
        package var title: String {
            switch self {
            case .house: "집"
            }
        }
    }
    package var id = UUID()
    package var kind: Kind
    /// Horizontal centre on the scene floor. 0 is the leading edge, 1 the trailing edge.
    package var x: Double
    /// Height relative to the tallest companion standing in the same scene.
    package var scale: Double

    package init(_ kind: Kind, x: Double = 0.76, scale: Double = 1.6) {
        self.kind = kind
        self.x = min(1, max(0, x))
        self.scale = min(4, max(0.25, scale))
    }
}

/// One fixture of each kind. Kept separate from desktop preferences because
/// the scene belongs to the companion's world, not to a display.
package struct HomeScene: Codable, Equatable, Sendable {
    package private(set) var fixtures: [Fixture] = []
    package init() {}
    package var isEmpty: Bool { fixtures.isEmpty }
    package func has(_ kind: Fixture.Kind) -> Bool { fixtures.contains { $0.kind == kind } }

    package mutating func place(_ fixture: Fixture) {
        let clean = Fixture(fixture.kind, x: fixture.x, scale: fixture.scale)
        if let i = fixtures.firstIndex(where: { $0.kind == fixture.kind }) {
            var kept = clean
            kept.id = fixtures[i].id
            fixtures[i] = kept
        } else {
            fixtures.append(clean)
        }
    }
    package mutating func remove(_ kind: Fixture.Kind) { fixtures.removeAll { $0.kind == kind } }

    package var isValid: Bool {
        Set(fixtures.map(\.kind)).count == fixtures.count
            && fixtures.allSatisfy { (0...1).contains($0.x) && (0.25...4).contains($0.scale) }
    }
}

package extension Game {
    /// Saves written before fixtures existed have no scene.
    var home: HomeScene {
        get { scene ?? HomeScene() }
        set { scene = newValue.isEmpty ? nil : newValue }
    }
}
