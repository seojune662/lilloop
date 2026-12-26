import Foundation

/// A small, user-controlled palette. This module has no classifier or influence
/// on growth. The labels and the final appearance can be edited independently.
package struct Features: Codable, Hashable, Sendable {
    package enum Skin: Int, CaseIterable, Codable, Sendable {
        case pearl, peach, honey, sand, amber, cinnamon, walnut, umber, espresso
        package var rgb: Int {
            [0xFFE0CF, 0xF9C3A5, 0xF1AE80, 0xD99567, 0xC47D53, 0xAC6747, 0x8A5039, 0x663C2D, 0x472921][rawValue]
        }
        package var title: String { ["펄", "피치", "허니", "샌드", "앰버", "시나몬", "월넛", "엄버", "에스프레소"][rawValue] }
    }
    package enum Hair: Int, CaseIterable, Codable, Sendable {
        case sprout, fringe, waves, ringlets, curls, puffs, sweep, wisps
        package var title: String { ["새싹", "앞머리", "웨이브", "굵은 컬", "잔곱슬", "양갈래", "가르마", "솜털"][rawValue] }
    }
    package enum Pigment: Int, CaseIterable, Codable, Sendable {
        case ink, brown, chestnut, pecan, copper, gold, flax
        package var rgb: Int { [0x272126, 0x442A25, 0x653C2D, 0x916345, 0xAD522D, 0xD4994A, 0xEFC88A][rawValue] }
        package var title: String { ["검정", "흑갈색", "밤색", "갈색", "적갈색", "금발", "연한 금발"][rawValue] }
    }
    package enum Iris: Int, CaseIterable, Codable, Sendable {
        case coal, cocoa, amber, olive, blue, grey
        package var rgb: Int { [0x372623, 0x784636, 0xAE7436, 0x5A805E, 0x46789A, 0x708386][rawValue] }
        package var title: String { ["진한 갈색", "갈색", "호박색", "녹색", "푸른색", "회색"][rawValue] }
    }
    package var skin: Skin
    package var hair: Hair
    package var pigment: Pigment
    package var iris: Iris

    package init(_ skin: Skin, _ hair: Hair, _ pigment: Pigment, _ iris: Iris) {
        self.skin = skin; self.hair = hair; self.pigment = pigment; self.iris = iris
    }

    package static func preset(_ look: Look) -> Features {
        switch look {
        case .first: Features(.peach, .fringe, .ink, .coal)
        case .second: Features(.umber, .curls, .ink, .cocoa)
        case .third: Features(.pearl, .sprout, .copper, .olive)
        case .fourth: Features(.cinnamon, .waves, .brown, .coal)
        case .fifth: Features(.amber, .ringlets, .chestnut, .amber)
        case .sixth: Features(.sand, .sweep, .ink, .coal)
        case .seventh: Features(.honey, .waves, .chestnut, .olive)
        case .eighth: Features(.amber, .fringe, .brown, .cocoa)
        case .ninth: Features(.pearl, .sweep, .flax, .blue)
        case .tenth: Features(.honey, .sprout, .brown, .coal)
        case .eleventh: Features(.walnut, .puffs, .ink, .coal)
        case .twelfth: Features(.peach, .ringlets, .pecan, .grey)
        case .classic: Features(.peach, .wisps, .brown, .cocoa)
        }
    }
}

/// Two real camera projections. The initial choice is made before play starts.
package enum SurfaceView: String, Codable, Sendable, CaseIterable {
    case floor, wall
    package var title: String { self == .floor ? "바닥" : "벽면" }
    package var symbol: String { self == .floor ? "arrow.up.and.down.and.arrow.left.and.right" : "macwindow" }
    package var subtitle: String { self == .floor ? "위에서 내려보기" : "옆에서 바라보기" }
}

/// Missing in legacy files. Defaults apply until the creator is confirmed.
package struct DesktopOptions: Codable, Sendable, Equatable {
    package var view: SurfaceView
    package var draggable = true
    package var snap = true
    package var sounds = false
    package var pin = false
    /// Existing profiles did not explicitly opt into walking over content.
    /// Free roaming is available only as a deliberate overhead-camera choice.
    package var floorEdgeOnly: Bool?
    /// The preference alone survives a relaunch. The focus point never does.
    private var followCursor: Bool?
    package var followsCursor: Bool {
        get { followCursor ?? true }
        set { followCursor = newValue ? nil : false }
    }
    /// 장난 모드. Absent means off: only a player who turned it on has a
    /// character that really moves things in other apps' windows.
    private var mischief: Bool?
    package var meddles: Bool {
        get { mischief ?? false }
        set { mischief = newValue ? true : nil }
    }
    /// 사용자 요청(2026-12-19): 미식축구·축구 선수에게 동료가 와서 캐치볼·패스 놀이를
    /// 한다. Absent means on. See PassingGame.swift and Desktop/PitchPlay.swift.
    private var squad: Bool?
    package var playsWithTeammates: Bool {
        get { squad ?? true }
        set { squad = newValue ? nil : false }
    }
    /// 사용자 요청(2026-12-19, 이어서): "캐치볼 기본은 한명 추가하는거로 하고 계속 + 로 더할 수
    /// 있게 해." How many teammates come out; absent means one.
    private var mates: Int?
    package var teammateCount: Int {
        get { min(PassingGame.mostTeammates, max(1, mates ?? 1)) }
        set {
            let n = min(PassingGame.mostTeammates, max(1, newValue))
            mates = n == 1 ? nil : n
        }
    }
    /// The player's own choice among `DesktopActor`, which stays as it is
    /// while a received character is on the desktop. That one is never
    /// written here: an earlier version of the app cannot open a save that
    /// names an actor it does not have.
    package var actor: DesktopActor?
    package var own: DesktopActor {
        get { actor ?? .original }
        set { actor = newValue == .original ? nil : newValue }
    }
    /// A character received with a code, on the desktop instead (Guest.swift).
    private var received: SavedGuest?
    package var guest: Guest? {
        get { received?.guest }
        set { received = newValue.map(SavedGuest.init) }
    }
    /// Whose body is on the desktop. Choosing one of the player's own sends
    /// a received character away.
    package var character: DesktopActor {
        get { guest?.body ?? own }
        set {
            guest = nil
            own = newValue
        }
    }
    package var usesWholeFloor: Bool { view == .floor && floorEdgeOnly == false }
    package var usesPlatforms: Bool { snap && draggable && !usesWholeFloor }
    package var position: SavedPlace?
    package init(view: SurfaceView = .floor) { self.view = view }
}

package struct SavedPlace: Codable, Sendable, Equatable {
    package let x: Double
    package let y: Double
    package let display: UInt32?
    package init(x: Double, y: Double, display: UInt32?) {
        self.x = min(1, max(0, x))
        self.y = min(1, max(0, y))
        self.display = display
    }
}

package extension Preferences {
    var desktop: DesktopOptions {
        get { space ?? DesktopOptions() }
        set { space = newValue }
    }
}
