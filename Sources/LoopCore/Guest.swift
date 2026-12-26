import Foundation

// 사용자 요청(2026-12-22): 개인을 위해 만든 캐릭터는 코드로 준다. 코드를 넣은 사람의
// 앱에만 나타난다. 감스트는 앱에 들어 있고 코드만 필요하다(DesktopActor.code).

/// A character made for someone in particular and received with a code. It is
/// not one of `DesktopActor`, which are everyone's. It brings its own model
/// and borrows the rest from one of them: the body it is drawn on, how that
/// moves and the turns it does.
package struct Guest: Equatable, Hashable, Sendable {
    /// The owner's name for it, the same on every Mac.
    package let id: String
    package let body: DesktopActor

    /// Nil for a name that could not be one, and for a body nothing
    /// received can have.
    package init?(id: String, body: DesktopActor) {
        guard Self.names(id), Self.bodies.contains(body) else { return nil }
        self.id = id
        self.body = body
    }

    /// Whether `id` could be one: small letters and digits, so that it is
    /// the same as the name of a folder.
    package static func names(_ id: String) -> Bool {
        (1...32).contains(id.utf8.count)
            && id.utf8.allSatisfy { (0x30...0x39).contains($0) || (0x61...0x7A).contains($0) }
    }

    /// The bodies a received character can have. Not among them are those
    /// whose code is cut to one model of ours (the knight's visor, the
    /// mechanic's goggles, the robot's face, the ginger kitten, the two
    /// players, 감스트 on his scooter) and the baby. Site/api/_dev/bodies.json
    /// lists the same for the owner's desk.
    package static let bodies: [DesktopActor] = [
        .corgi, .tuxedo, .siamese, .fox, .rabbit, .panda, .raccoon,
        .penguin, .chick, .mallard, .owl, .parrot, .puffin,
        .astronaut, .ninja, .firefighter, .silk,
    ]

    /// What this version of the app can show. A character that needs more
    /// says so (`NEEDS` in Site/api/_dev/gifts.js) and waits for an update.
    package static let understood = 1
}

/// How a save writes it down. Another version of the app may know other
/// bodies, and a save that names one has to open all the same.
struct SavedGuest: Codable, Equatable, Sendable {
    var id: String
    var body: String
    init(_ guest: Guest) {
        id = guest.id
        body = guest.body.rawValue
    }
    var guest: Guest? { DesktopActor(rawValue: body).flatMap { Guest(id: id, body: $0) } }
}

package extension Preferences {
    /// What the character on the desktop is drawn with: its kit, and the
    /// model of the received one when that is whose body `actor` is. The
    /// store and the lists draw everyone as they are, with `uniform(for:)`.
    func attire(for actor: DesktopActor) -> SportsKit {
        var kit = uniform(for: actor)
        if let guest = desktop.guest, guest.body == actor { kit.guest = guest.id }
        return kit
    }
}

package extension Guest {
    /// What it is drawn with, which tells its pictures from those of the
    /// body it borrows.
    var attire: SportsKit {
        var kit = SportsKit()
        kit.guest = id
        return kit
    }
}

package extension Game {
    /// Puts a received character on the desktop. The player's own stays
    /// chosen under it, and is there again when the received one goes.
    mutating func use(_ guest: Guest) { preferences.desktop.guest = guest }

    /// The received character was taken back, or is not on this Mac any
    /// more. Answers whether it was the one on the desktop.
    @discardableResult
    mutating func dismiss(_ id: String) -> Bool {
        guard preferences.desktop.guest?.id == id else { return false }
        preferences.desktop.guest = nil
        return true
    }
}
