/// The miniature is a costume for play. Identity, age, photos and family
/// belong to the underlying profile, even when an animal is on screen.
package enum DesktopActor: String, Codable, CaseIterable, Identifiable, Sendable {
    case original
    case tabby, tuxedo, siamese, corgi, fox, rabbit, panda, raccoon
    case football, soccer, silk, jet, astronaut, robot, knight, ninja, firefighter
    case penguin, chick, mallard, owl, parrot, puffin
    /// 감스트 on his electric scooter (Artwork/Cast/Gamst.swift): a local build only for now.
    case gamst

    package var id: Self { self }
    package var title: String {
        switch self {
        case .original: "아기"
        case .tabby: "치즈 고양이"
        case .tuxedo: "턱시도 고양이"
        case .siamese: "샴 고양이"
        case .corgi: "웰시 코기"
        case .fox: "여우"
        case .rabbit: "토끼"
        case .panda: "판다"
        case .raccoon: "라쿤"
        case .football: "미식축구 선수"
        case .soccer: "축구 선수"
        case .silk: "줄타기 곡예사"
        case .jet: "제트 정비사"
        case .astronaut: "우주비행사"
        case .robot: "로봇"
        case .knight: "기사"
        case .ninja: "닌자"
        case .firefighter: "소방관"
        case .penguin: "펭귄"
        case .chick: "병아리"
        case .mallard: "청둥오리"
        case .owl: "부엉이"
        case .parrot: "앵무새"
        case .puffin: "퍼핀"
        case .gamst: "감스트"
        }
    }
}

package extension DesktopActor {
    var isCat: Bool { self == .tabby || self == .tuxedo || self == .siamese }

    var playsBall: Bool { self == .football || self == .soccer }
    var modeled: Bool { self == .soccer || self == .silk || self == .jet || self == .gamst }

    var wearsGear: Bool {
        switch self {
        case .football, .soccer, .silk, .jet, .astronaut, .robot, .knight, .ninja, .firefighter, .gamst: true
        default: false
        }
    }

    var isBird: Bool {
        switch self {
        case .penguin, .chick, .mallard, .owl, .parrot, .puffin: true
        default: false
        }
    }

    /// Rides about seated, hands on the grips (감스트 on his scooter): it
    /// rolls, brakes before it turns round and hops a little, but grips,
    /// climbs, vaults, sits on ledges, rides poles and throws nothing.
    var onWheels: Bool { self == .gamst }

    /// Made for a local build only (감스트): not in the store's catalogue or
    /// the server's, and kept out of any save a release has to read, since
    /// an installed release cannot open a save naming one it does not have.
    var localOnly: Bool { self == .gamst }
    /// Everyone a release has.
    static var released: [DesktopActor] { allCases.filter { !$0.localOnly } }
}
