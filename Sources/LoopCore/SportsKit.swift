import Foundation

/// A logo-free, representative uniform combination. RGB values are sRGB.
package struct KitColors: Codable, Equatable, Sendable {
    package var shirt: Int
    package var trim: Int
    package var shorts: Int
    package var helmet: Int
    package var socks: Int
    package var ink: Int

    package init(shirt: Int, trim: Int, shorts: Int, helmet: Int, socks: Int, ink: Int) {
        self.shirt = shirt; self.trim = trim; self.shorts = shorts
        self.helmet = helmet; self.socks = socks; self.ink = ink
    }
}

package enum PlayerTone: String, Codable, CaseIterable, Sendable {
    case porcelain, fair, warm, tan, brown, deep

    package var title: String {
        switch self {
        case .porcelain: "밝은 살구"
        case .fair: "연한 베이지"
        case .warm: "따뜻한 베이지"
        case .tan: "황갈색"
        case .brown: "진한 갈색"
        case .deep: "깊은 갈색"
        }
    }
    package var rgb: Int {
        switch self {
        case .porcelain: 0xF3D6C5
        case .fair: 0xE4B99B
        case .warm: 0xCB9874
        case .tan: 0xAF7956
        case .brown: 0x815338
        case .deep: 0x503325
        }
    }
}

package enum PlayerHair: String, Codable, CaseIterable, Sendable {
    case cropped, curls, tied, shaved

    package var title: String {
        switch self {
        case .cropped: "짧은 머리"
        case .curls: "곱슬머리"
        case .tied: "묶은 머리"
        case .shaved: "민머리"
        }
    }
}

/// Identity choices belong to the player, independently of the selected sport.
package struct SportsKit: Codable, Equatable, Sendable {
    package var teamID: String?
    package var number: Int = 11
    package var away: Bool = false
    package var tone: PlayerTone = .tan
    package var roots: [String] = []
    package var hair: PlayerHair = .cropped
    /// The received character whose model is worn on this body (Guest.swift).
    /// Told where the desktop's character is drawn, and never saved.
    package var guest: String?

    package init() {}

    /// Texture and geometry cache key. Heritage changes identity, not art.
    package var appearanceID: String {
        "\(teamID ?? "default")/\(min(99, max(0, number)))/\(away ? 1 : 0)/\(tone.rawValue)/\(hair.rawValue)"
    }

    /// Invalid or cross-sport saved choices fall back to the sport default.
    package func team(for actor: DesktopActor) -> SportsTeam? {
        let teams = SportsTeam.all(for: actor)
        let defaultID = actor == .football ? "nfl-lar" : "soccer-kor"
        return teams.first { $0.id == teamID } ?? teams.first { $0.id == defaultID }
    }

    package func colors(for actor: DesktopActor) -> KitColors {
        let team = team(for: actor) ?? SportsTeam.football[0]
        return away ? team.away : team.home
    }

    private enum CodingKeys: String, CodingKey { case teamID, number, away, tone, roots, hair }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        teamID = try c.decodeIfPresent(String.self, forKey: .teamID)
        number = min(99, max(0, try c.decodeIfPresent(Int.self, forKey: .number) ?? 11))
        away = try c.decodeIfPresent(Bool.self, forKey: .away) ?? false
        tone = PlayerTone(rawValue: try c.decodeIfPresent(String.self, forKey: .tone) ?? "") ?? .tan
        roots = try c.decodeIfPresent([String].self, forKey: .roots) ?? []
        hair = PlayerHair(rawValue: try c.decodeIfPresent(String.self, forKey: .hair) ?? "") ?? .cropped
    }
}

package struct SportsTeam: Identifiable, Equatable, Sendable {
    package let id: String
    package let title: String
    package let name: String
    package let home: KitColors
    package let away: KitColors

    package static func all(for actor: DesktopActor) -> [SportsTeam] {
        if actor == .football { return football }
        if actor == .soccer { return soccer }
        return []
    }

    // Verified 2026-12-18. These are representative colour combinations,
    // rather than a weekly uniform schedule or reproductions of team marks.
    // Roster: https://www.nfl.com/teams/
    // RGB reference: https://teamcolorcodes.com/nfl-team-color-codes/
    // 2026 updates: https://www.tennesseetitans.com/news/titans-unveil-new-uniforms-logo-to-represent-the-next-chapter-of-franchise-history
    // https://www.atlantafalcons.com/news/authentic-fast-timeless-atlanta-falcons-unveil-new-uniforms
    // https://www.baltimoreravens.com/the-next-flight/
    // https://www.therams.com/news/rams-announce-2026-jersey-schedule
    private static func nfl(
        _ code: String, _ title: String, _ name: String, _ shirt: Int, _ trim: Int, _ pants: Int, _ helmet: Int,
        socks: Int? = nil, ink: Int = 0xFFFFFF, roadPants: Int? = nil, roadInk: Int? = nil
    ) -> SportsTeam {
        SportsTeam(
            id: "nfl-" + code, title: title, name: name,
            home: KitColors(shirt: shirt, trim: trim, shorts: pants, helmet: helmet, socks: socks ?? shirt, ink: ink),
            away: KitColors(shirt: 0xFFFFFF, trim: trim, shorts: roadPants ?? pants, helmet: helmet, socks: socks ?? shirt, ink: roadInk ?? shirt))
    }

    fileprivate static let football: [SportsTeam] = [
        nfl("ari", "애리조나 카디널스", "Arizona Cardinals", 0x97233F, 0xFFFFFF, 0xFFFFFF, 0xFFFFFF, roadInk: 0x97233F),
        nfl("atl", "애틀랜타 팰컨스", "Atlanta Falcons", 0xA71930, 0x101820, 0xFFFFFF, 0x101820, socks: 0x101820, roadInk: 0xA71930),
        nfl("bal", "볼티모어 레이븐스", "Baltimore Ravens", 0x241773, 0x101820, 0xFFFFFF, 0x101820, socks: 0x241773, roadPants: 0x241773),
        nfl("buf", "버펄로 빌스", "Buffalo Bills", 0x00338D, 0xC60C30, 0xFFFFFF, 0xFFFFFF),
        nfl("car", "캐롤라이나 팬서스", "Carolina Panthers", 0x101820, 0x0085CA, 0xBFC0BF, 0xBFC0BF, roadPants: 0xFFFFFF, roadInk: 0x101820),
        nfl("chi", "시카고 베어스", "Chicago Bears", 0x0B162A, 0xC83803, 0xFFFFFF, 0x0B162A, roadPants: 0x0B162A),
        nfl("cin", "신시내티 벵골스", "Cincinnati Bengals", 0x101820, 0xFB4F14, 0xFFFFFF, 0xFB4F14),
        nfl("cle", "클리블랜드 브라운스", "Cleveland Browns", 0x311D00, 0xFF3C00, 0xFFFFFF, 0xFF3C00, roadPants: 0x311D00),
        nfl("dal", "댈러스 카우보이스", "Dallas Cowboys", 0x003594, 0xFFFFFF, 0x869397, 0x869397, socks: 0x002244, roadPants: 0xA5ACAF, roadInk: 0x003594),
        nfl("den", "덴버 브롱코스", "Denver Broncos", 0xFB4F14, 0x002244, 0xFFFFFF, 0x002244, socks: 0x002244, roadInk: 0x002244),
        nfl("det", "디트로이트 라이언스", "Detroit Lions", 0x0076B6, 0xB0B7BC, 0xB0B7BC, 0xB0B7BC),
        nfl("gb", "그린베이 패커스", "Green Bay Packers", 0x203731, 0xFFB612, 0xFFB612, 0xFFB612),
        nfl("hou", "휴스턴 텍선스", "Houston Texans", 0x03202F, 0xA71930, 0x03202F, 0x03202F, roadPants: 0xFFFFFF),
        nfl("ind", "인디애나폴리스 콜츠", "Indianapolis Colts", 0x002C5F, 0xFFFFFF, 0xFFFFFF, 0xFFFFFF),
        nfl("jax", "잭슨빌 재규어스", "Jacksonville Jaguars", 0x006778, 0xD7A22A, 0x101820, 0x101820, socks: 0x101820, roadPants: 0x101820, roadInk: 0x101820),
        nfl("kc", "캔자스시티 치프스", "Kansas City Chiefs", 0xE31837, 0xFFB81C, 0xFFFFFF, 0xE31837, roadPants: 0xE31837),
        nfl("lv", "라스베이거스 레이더스", "Las Vegas Raiders", 0x101820, 0xA5ACAF, 0xA5ACAF, 0xA5ACAF),
        nfl("lac", "로스앤젤레스 차저스", "Los Angeles Chargers", 0x0080C6, 0xFFC20E, 0xFFC20E, 0xFFFFFF, roadPants: 0xFFFFFF, roadInk: 0x0080C6),
        nfl("lar", "로스앤젤레스 램스", "Los Angeles Rams", 0x003594, 0xFFD100, 0xFFD100, 0x003594, ink: 0xFFD100, roadPants: 0xFFD100),
        nfl("mia", "마이애미 돌핀스", "Miami Dolphins", 0x008E97, 0xFC4C02, 0xFFFFFF, 0xFFFFFF),
        nfl("min", "미네소타 바이킹스", "Minnesota Vikings", 0x4F2683, 0xFFC62F, 0xFFFFFF, 0x4F2683, roadPants: 0x4F2683),
        nfl("ne", "뉴잉글랜드 패트리어츠", "New England Patriots", 0x002244, 0xC60C30, 0x002244, 0xB0B7BC, roadPants: 0x002244),
        nfl("no", "뉴올리언스 세인츠", "New Orleans Saints", 0x101820, 0xD3BC8D, 0xD3BC8D, 0xD3BC8D, ink: 0xD3BC8D, roadInk: 0x101820),
        nfl("nyg", "뉴욕 자이언츠", "New York Giants", 0x0B2265, 0xFFFFFF, 0xFFFFFF, 0x0B2265, roadPants: 0xA5ACAF, roadInk: 0xA71930),
        nfl("nyj", "뉴욕 제츠", "New York Jets", 0x125740, 0xFFFFFF, 0xFFFFFF, 0x125740),
        nfl("phi", "필라델피아 이글스", "Philadelphia Eagles", 0x004C54, 0xA5ACAF, 0xFFFFFF, 0x004C54, roadPants: 0x004C54),
        nfl("pit", "피츠버그 스틸러스", "Pittsburgh Steelers", 0x101820, 0xFFB612, 0xFFB612, 0x101820),
        nfl("sf", "샌프란시스코 포티나이너스", "San Francisco 49ers", 0xAA0000, 0xFFFFFF, 0xB3995D, 0xB3995D),
        nfl("sea", "시애틀 시호크스", "Seattle Seahawks", 0x002244, 0x69BE28, 0x002244, 0x002244, roadPants: 0xA5ACAF, roadInk: 0x002244),
        nfl("tb", "탬파베이 버커니어스", "Tampa Bay Buccaneers", 0xD50A0A, 0xFF7900, 0x34302B, 0x34302B, socks: 0x101820, roadInk: 0xD50A0A),
        nfl("ten", "테네시 타이탄스", "Tennessee Titans", 0x4B92DB, 0xC8102E, 0xFFFFFF, 0xFFFFFF, roadPants: 0x4B92DB, roadInk: 0x4B92DB),
        nfl("was", "워싱턴 커맨더스", "Washington Commanders", 0x5A1414, 0xFFB612, 0xFFB612, 0x5A1414, ink: 0xFFB612, roadPants: 0x5A1414),
    ]

    // National-team colours, simplified into original, crest-free graphics.
    // Manufacturer colour names are approximated in sRGB, not official brand HEX values.
    // 2026 home: https://news.adidas.com/world-cup-2026/adidas-reveals-largest-ever-collection-of-home-kits-ahead-of-fifa-world-cup-2026-/s/a62a06a3-ea5a-4cb7-a585-0379b40ab18f
    // 2026 away: https://news.adidas.com/world-cup-2026/adidas-returns-the-trefoil-to-the-fifa-world-cup--for-the-first-time-in-36-years-with-launch-of-away/s/7e665ee4-0c98-4d79-85f7-1fe089e0e56c
    // Nike product colour references: https://www.nike.com/t/south-korea-national-team-2026-match-home-mens-nike-aero-fit-soccer-jersey-ev2gV30e
    // https://www.nike.com/t/brazil-national-team-2026-match-away-mens-nike-aero-fit-soccer-jersey-9T2RLU8D
    // https://www.nike.com/t/england-national-team-2026-stadium-away-mens-nike-dri-fit-soccer-jersey-Xr7kAXeW
    // https://www.nike.com/t/france-national-team-2026-stadium-away-mens-nike-dri-fit-soccer-jersey-T0lfLEZh
    // https://www.walk-inmycloset.com/collections/nike/products/nike-korea-2026-stadium-away-mens-jersey-iu3858-567
    // Shorts: https://www.nike.com/t/england-2026-stadium-home-mens-nike-dri-fit-soccer-replica-shorts-v9imMTdI
    // https://www.nike.com/gb/t/england-2026-stadium-away-football-dri-fit-replica-shorts-qSyMZSZT/IB5403-451
    // https://www.adidas.com.ph/japan-26-home-shorts/JN1868.html
    private static func nation(
        _ code: String, _ title: String, _ name: String,
        _ shirt: Int, _ trim: Int, _ shorts: Int, _ socks: Int, _ ink: Int,
        _ road: Int, _ roadTrim: Int, _ roadShorts: Int, _ roadSocks: Int, _ roadInk: Int
    ) -> SportsTeam {
        SportsTeam(
            id: "soccer-" + code, title: title, name: name,
            home: KitColors(shirt: shirt, trim: trim, shorts: shorts, helmet: shirt, socks: socks, ink: ink),
            away: KitColors(shirt: road, trim: roadTrim, shorts: roadShorts, helmet: road, socks: roadSocks, ink: roadInk))
    }
    private static let soccer: [SportsTeam] = [
        nation("kor", "대한민국", "Korea Republic", 0xE52B35, 0x181A25, 0xE52B35, 0xE52B35, 0xFFFFFF, 0x514078, 0xDCEB88, 0x514078, 0x514078, 0xDCEB88),
        nation("bra", "브라질", "Brazil", 0xF7D54A, 0x16764C, 0x2145A0, 0xFFFFFF, 0x16764C, 0x213D83, 0x101820, 0x101820, 0x213D83, 0xF7D54A),
        nation("arg", "아르헨티나", "Argentina", 0x75B6E5, 0xFFFFFF, 0x101820, 0xFFFFFF, 0x101820, 0x131A29, 0x6CA8C9, 0x131A29, 0x131A29, 0xFFFFFF),
        nation("eng", "잉글랜드", "England", 0xFFFFFF, 0x18243C, 0xFFFFFF, 0xFFFFFF, 0x18243C, 0xCF2638, 0x18243C, 0x18243C, 0xCF2638, 0xFFFFFF),
        nation("fra", "프랑스", "France", 0x193B83, 0xC88456, 0x193B83, 0x193B83, 0xFFFFFF, 0xB7D5C9, 0xB8734D, 0xB7D5C9, 0xB7D5C9, 0xB8734D),
        nation("ger", "독일", "Germany", 0xFFFFFF, 0x111820, 0x111820, 0xFFFFFF, 0x111820, 0x192B43, 0x65C8CB, 0x192B43, 0x192B43, 0xFFFFFF),
        nation("esp", "스페인", "Spain", 0xB91D33, 0xE8C64A, 0x173663, 0xB91D33, 0xE8C64A, 0xF2EFE4, 0xA89A58, 0xF2EFE4, 0xF2EFE4, 0x671F32),
        nation("ita", "이탈리아", "Italy", 0x1765AC, 0xD5B46A, 0xFFFFFF, 0x1765AC, 0xFFFFFF, 0xE9F2F5, 0x315A83, 0xFFFFFF, 0xE9F2F5, 0x315A83),
        nation("jpn", "일본", "Japan", 0x173E8C, 0xFFFFFF, 0xFFFFFF, 0x173E8C, 0xFFFFFF, 0xF3F0E8, 0xBB2638, 0x172642, 0xF3F0E8, 0x172642),
        nation("mex", "멕시코", "Mexico", 0x116344, 0xB72B37, 0xFFFFFF, 0xB72B37, 0xFFFFFF, 0xF1EFE6, 0x155441, 0x155441, 0x155441, 0x155441),
    ]
}
