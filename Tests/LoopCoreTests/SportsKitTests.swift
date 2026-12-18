import Foundation
import Testing
@testable import LoopCore

@Suite struct SportsKitTests {
    @Test func completeCatalogsHaveStableDistinctIDsAndValidColors() {
        let nfl = SportsTeam.all(for: .football)
        let soccer = SportsTeam.all(for: .soccer)
        #expect(nfl.count == 32)
        #expect(soccer.count >= 10)
        #expect(soccer.contains { $0.name == "Korea Republic" })
        let all = nfl + soccer
        #expect(Set(all.map(\.id)).count == all.count)
        for team in all {
            #expect(!team.title.isEmpty && !team.name.isEmpty)
            #expect(team.home != team.away)
            for colors in [team.home, team.away] {
                for rgb in [colors.shirt, colors.trim, colors.shorts, colors.helmet, colors.socks, colors.ink] {
                    #expect((0...0xFFFFFF).contains(rgb))
                }
            }
        }
        #expect(nfl.allSatisfy { $0.away.shirt == 0xFFFFFF })
        #expect(SportsTeam.all(for: .original).isEmpty)
    }

    @Test func identityAndUniformChoicesSurviveStorage() throws {
        var kit = SportsKit()
        kit.teamID = "nfl-ten"
        kit.number = 0
        kit.away = true
        kit.tone = .deep
        kit.roots = ["대한민국", "브라질"]
        kit.hair = .tied
        let data = try JSONEncoder().encode(kit)
        #expect(try JSONDecoder().decode(SportsKit.self, from: data) == kit)
        var otherRoots = kit
        otherRoots.roots = ["일본"]
        #expect(otherRoots.appearanceID == kit.appearanceID)
        otherRoots.number = 99
        #expect(otherRoots.appearanceID != kit.appearanceID)
    }

    @Test func olderAndFutureChoicesDecodeSafely() throws {
        let decoder = JSONDecoder()
        #expect(try decoder.decode(SportsKit.self, from: Data("{}".utf8)) == SportsKit())
        let future = Data(#"{"number":1234,"hair":"future-style","tone":"future-tone","teamID":"retired-team"}"#.utf8)
        let kit = try decoder.decode(SportsKit.self, from: future)
        #expect(kit.number == 99)
        #expect(kit.hair == .cropped && kit.tone == .tan)
        #expect(kit.colors(for: .football) == SportsKit().colors(for: .football))
    }

    @Test func teamSelectionCannotLeakAcrossSports() throws {
        var kit = SportsKit()
        kit.teamID = "soccer-kor"
        #expect(kit.colors(for: .football) == SportsKit().colors(for: .football))
        let korea = try #require(SportsTeam.all(for: .soccer).first { $0.id == kit.teamID })
        #expect(kit.colors(for: .soccer) == korea.home)
        kit.away = true
        #expect(kit.colors(for: .soccer) == korea.away)
        #expect(kit.tone == .tan && kit.number == 11)
    }
}
