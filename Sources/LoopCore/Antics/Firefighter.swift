import CoreGraphics

/// The firefighter's turns: what it does with a moment to itself, and how often.
/// How each one looks is in Artwork/Cast/Firefighter.swift. See Antics.swift.
extension Repertoire {
    static let firefighter = Repertoire(
        [
            Antic(
                "rescue", title: "이동장에서 아기 고양이를 안아 살피는 중", seconds: 8.0...9.2, room: 1.5, headroom: 1.25,
                energy: 0.15...1),
            // The water comes down a body length and a quarter ahead of him.
            Antic(
                "hose", title: "호스로 물을 뿌리는 중", seconds: 6.2...7.4, weight: 1.2, room: 2.6, headroom: 1.2,
                energy: 0.35...1),
            Antic("flame", title: "발밑의 불씨를 밟아 끄는 중", seconds: 5.7...6.2, room: 0.9, headroom: 1.2),
            // The axe goes up to a body length and a third above the ground.
            Antic("axe", title: "도끼를 휘두르는 중", seconds: 5.6...6.6, room: 1.3, headroom: 1.45, energy: 0.45...1),
            Antic(
                "flex", title: "근육을 뽐내는 중", seconds: 4.6...5.2, weight: 0.8, facesViewer: true, room: 0.8,
                headroom: 1.2, energy: 0.6...1),
            Antic(
                "salute", title: "경례하는 중", seconds: 2.6...3.1, occasion: .poked, facesViewer: true, room: 0.6,
                headroom: 1.15, energy: 0...1),
            Antic("radioCheck", title: "무전으로 안부를 확인하고 고개를 끄덕이는 중", seconds: 4.8...5.6,
                  occasion: .poked, facesViewer: true, room: 0.85, headroom: 1.25, energy: 0...1),
            Antic("waterBreak", title: "물 한 모금 마시며 호흡을 고르는 중", seconds: 6.5...7.6,
                  weight: 1.5, room: 0.85, headroom: 1.25, energy: 0...0.45),
        ], eagerness: 0.65, lull: 6...13, answers: 0.75)
}
