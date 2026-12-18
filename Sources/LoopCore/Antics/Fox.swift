import CoreGraphics

/// The fox's turns: what it does with a moment to itself, and how often.
/// How each one looks is in Artwork/Cast/Fox.swift. See Antics.swift.
extension Repertoire {
    static let fox = Repertoire([
        Antic("nestle", title: "꼬리를 감고 장난감 쥐와 쉬는 중", seconds: 7.2...8.8, room: 1.7, headroom: 1.1, energy: 0...0.45),
        Antic("cache", title: "열매를 낙엽 밑에 숨기는 중", seconds: 7.0...8.0, room: 1.9, headroom: 1.1, energy: 0.2...1),
        // The nose goes up, searches, and then it comes on.
        Antic("sneeze", title: "냄새를 맡다 재채기하는 중", seconds: 4.4...4.7, room: 1.0, headroom: 1.0),
        // Sitting on its haunches, the head leaning into the paw.
        Antic("scratch", title: "뒷발로 귀를 긁는 중", seconds: 4.6...5.4, room: 1.0, headroom: 0.95),
        // Forepaws raking in turn, clods landing a body length behind.
        Antic("dig", title: "앞발로 땅을 파는 중", seconds: 4.4...5.4, room: 2.0, headroom: 1.05, energy: 0.35...1),
        // Straight up, the brush on end, and a stare at whoever did it.
        Antic(
            "startle", title: "깜짝 놀라 뛰어오르는 중", seconds: 2.3...2.7, occasion: .poked, room: 0.9,
            headroom: 1.5),
        // Sitting down facing the screen, the brush sweeping the floor.
        Antic(
            "grin", title: "꼬리를 흔들며 웃는 중", seconds: 3.6...4.2, occasion: .poked, facesViewer: true, room: 1.2,
            headroom: 0.95),
    ])
}
