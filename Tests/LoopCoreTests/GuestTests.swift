import Foundation
import Testing

@testable import LoopArt
@testable import LoopCore

/// 사용자 요청(2026-12-22): 개인을 위해 만든 캐릭터는 코드로 주고, 코드를 넣은 사람에게만
/// 나타난다. What a received character is to the save and to the player's own.
@Suite struct GuestTests {
    private let day0 = Date(timeIntervalSince1970: 1_700_000_000)
    private func started(_ starter: DesktopActor = .tabby) -> Game {
        var game = Game(now: day0)
        game.begin(name: "서준", with: starter, look: .first, at: day0, firstLaunch: true)
        return game
    }

    @Test func aNameAndABody() {
        #expect(Guest(id: "bori", body: .corgi) != nil && Guest(id: "bori2", body: .owl) != nil)
        for id in ["", "Bori", "보리", "bo ri", "../bori", "bori.glb", String(repeating: "a", count: 33)] {
            #expect(Guest(id: id, body: .corgi) == nil, "\(id)")
        }
        // Bodies cut to one model of ours, and the baby, are nobody else's.
        for body in [DesktopActor.original, .tabby, .football, .soccer, .jet, .robot, .knight, .gamst] {
            #expect(Guest(id: "bori", body: body) == nil, "\(body)")
        }
    }

    @Test func thePlayersOwnStaysUnderIt() throws {
        var game = started()
        let bori = try #require(Guest(id: "bori", body: .corgi))
        game.use(bori)
        #expect(game.preferences.desktop.guest == bori && game.preferences.desktop.character == .corgi)
        #expect(game.preferences.desktop.own == .tabby && game.preferences.desktop.actor == .tabby)
        // It is not one of the player's own, whose body is drawn plain.
        #expect(game.owned == [.tabby] && !game.owns(.corgi))
        #expect(game.preferences.attire(for: .corgi).guest == "bori")
        #expect(game.preferences.attire(for: .tabby).guest == nil && game.preferences.uniform(for: .corgi).guest == nil)
        // Someone else's going away changes nothing; its own brings the cat back.
        #expect(!game.dismiss("choco") && game.preferences.desktop.guest == bori)
        #expect(game.dismiss("bori") && game.preferences.desktop.character == .tabby)
        // Choosing one of the player's own sends it away.
        game.use(bori)
        game.use(.tabby)
        #expect(game.preferences.desktop.guest == nil && game.preferences.desktop.character == .tabby)
    }

    @Test func aRefundLeavesItWhereItIs() throws {
        var game = started()
        game.license([.fox])
        game.use(.fox)
        game.use(try #require(Guest(id: "bori", body: .corgi)))
        game.license([])
        #expect(game.preferences.desktop.guest?.id == "bori" && game.preferences.desktop.own == .tabby)
        // A save from before the store takes what it wears for what it has,
        // and never what was received.
        var early = Game(now: day0)
        early.use(try #require(Guest(id: "bori", body: .corgi)))
        #expect(early.collection == nil && early.owned == [.original])
    }

    @Test func aSaveNamesItWhereAnEarlierVersionDoesNotLook() throws {
        var game = started()
        let plain = try JSONEncoder().encode(game)
        #expect(!String(decoding: plain, as: UTF8.self).contains("received"))
        game.use(try #require(Guest(id: "bori", body: .corgi)))
        let data = try JSONEncoder().encode(game)
        let desktop = try #require(
            ((try JSONSerialization.jsonObject(with: data) as? [String: Any])?["preferences"] as? [String: Any])?["space"]
                as? [String: Any])
        // 0.4.6 opens this save with the cat on the desktop: the actor it
        // knows is there, and the rest it does not read.
        #expect(desktop["actor"] as? String == "tabby")
        #expect(desktop["received"] as? [String: String] == ["id": "bori", "body": "corgi"])
        let back = try JSONDecoder().decode(Game.self, from: data)
        #expect(back == game && back.preferences.desktop.guest?.body == .corgi)
        // One on a body this version does not have: the player's own is
        // shown, and the save still opens.
        let later = String(decoding: data, as: UTF8.self)
            .replacingOccurrences(of: "\"body\":\"corgi\"", with: "\"body\":\"dragon\"")
        let opened = try JSONDecoder().decode(Game.self, from: Data(later.utf8))
        #expect(opened.preferences.desktop.guest == nil && opened.preferences.desktop.character == .tabby)
    }
}

/// The owner's desk (Site/api/_dev) says whether a model fits a body before
/// it is given to anyone. It has to ask for what the drawing asks for.
@Suite struct GuestDeskTests {
    private struct Desk: Decodable {
        struct Family: Decodable {
            let joints: [String]
            let only: [String]?
            let with: [String: [String]]?
        }
        struct Body: Decodable { let title, family: String }
        let families: [String: Family]
        let bodies: [String: Body]
        let codes: [String]
    }
    private func desk() throws -> Desk {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        return try JSONDecoder().decode(
            Desk.self, from: Data(contentsOf: root.appendingPathComponent("Site/api/_dev/bodies.json")))
    }

    @Test func itOffersTheBodiesTheAppDraws() throws {
        let desk = try desk()
        #expect(Set(desk.bodies.keys) == Set(Guest.bodies.map(\.rawValue)))
        for (name, body) in desk.bodies {
            let actor = try #require(DesktopActor(rawValue: name))
            #expect(body.title == actor.title, "\(name)")
            #expect(body.family == (actor.isBird ? "bird" : actor.wearsGear ? "person" : "quadruped"), "\(name)")
        }
    }

    /// A code the app answers itself never gets to the server: the owner
    /// cannot give it to anyone else.
    @Test func itKeepsOffTheCodesTheAppAnswers() throws {
        #expect(try desk().codes == DesktopActor.allCases.compactMap(\.code))
    }

    @Test(arguments: ["corgi", "owl", "ninja"])
    func itAsksForEveryJointTheAppNeeds(_ name: String) throws {
        let actor = try #require(DesktopActor(rawValue: name)), desk = try desk()
        let family = try #require(desk.families[desk.bodies[name]?.family ?? ""])
        let asked = Set(family.joints + (family.with ?? [:]).values.flatMap { $0 })
        let model = try RiggedModel(glb: try Data(contentsOf: GuestLookTests.models.appendingPathComponent(name + ".glb")))
        let page = try #require(model.texture)
        func fits(_ model: RiggedModel) -> Bool {
            if actor.isBird { return BirdFigure.fitted(model, page) != nil }
            guard actor.wearsGear else { return QuadrupedFigure.fitted(model, page) != nil }
            return CastFigure.Fit(model) != nil
        }
        #expect(fits(model))
        for (k, joint) in model.names.enumerated() {
            var without = model
            // A name no body has: a mark, which a bird allows itself.
            without.names[k] = "mark.nothing"
            if !fits(without) { #expect(asked.contains(joint), "the app needs \(joint), and the desk does not ask for it") }
        }
        // And every bird's joint it does not know is refused by both.
        if let only = family.only {
            var strange = model
            strange.names[0] = "Bip01"
            #expect(!fits(strange))
            #expect(only.allSatisfy { Bone(named: $0) != nil })
        }
    }
}
