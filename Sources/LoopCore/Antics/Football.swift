import CoreGraphics

/// The football player's turns: what it does with a moment to itself, and
/// how often. How each one looks is in Artwork/Cast/Football.swift. See
/// Antics.swift.
extension Repertoire {
    static let football = Repertoire(
        [
            Antic("toss", title: "공을 던져 올렸다 받는 중", seconds: 3.4...4.8, weight: 1.1, room: 0.7, headroom: 1.8),
            Antic("bounce", title: "공을 바닥에 튀기는 중", seconds: 4.0...4.1, weight: 1.2, room: 1.0),
            Antic("dance", title: "터치다운 춤을 추는 중", seconds: 4.7...4.8, facesViewer: true, room: 0.8, headroom: 1.5, energy: 0.45...1),
            Antic("finger", title: "가운뎃손가락을 들어 보이는 중", seconds: 3.1...3.3, weight: 0.8, facesViewer: true, headroom: 1.2, energy: 0...1, cheeky: true),
            Antic("spike", title: "공을 내리꽂고 환호하는 중", seconds: 3.3...3.4, weight: 0.9, room: 0.9, headroom: 1.85, energy: 0.5...1),
            Antic("spin", title: "손끝에서 공을 돌리는 중", seconds: 4.4...4.5, weight: 0.9, room: 0.7, headroom: 1.2),
            Antic("breather", title: "숨을 고르고 물을 마시는 중", seconds: 5.4...5.6, weight: 1.6, room: 0.8, headroom: 1.2, energy: 0...0.45),
            Antic("fumble", title: "놓칠 뻔한 공을 붙잡는 중", seconds: 3.3...3.4, occasion: .poked, headroom: 1.3, energy: 0...1),
            Antic("flex", title: "근육을 뽐내는 중", seconds: 3.1...3.2, occasion: .poked, facesViewer: true, headroom: 1.2, energy: 0.3...1),
        ], eagerness: 0.65, lull: 6...13, answers: 0.8)
}
