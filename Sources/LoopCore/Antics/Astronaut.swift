import CoreGraphics

/// The astronaut's turns: what it does with a moment to itself, and how often.
/// How each one looks is in Artwork/Cast/Astronaut.swift. See Antics.swift.
///
/// The desktop has ordinary gravity for walking. In its own turns it has
/// the Moon's: it goes up slowly, hangs, and comes down slowly.
extension Repertoire {
    static let astronaut = Repertoire([
        Antic("sample", title: "암석을 채집해 표본 통에 담는 중", seconds: 8.0...9.0, room: 1.2, headroom: 1.2, energy: 0.25...1),
        // Half a body length up, once round at the top, and a small hop after.
        Antic(
            "bound", title: "저중력으로 뛰어올라 공중제비를 도는 중", seconds: 3.6...3.9, room: 1.1, headroom: 1.7,
            energy: 0.55...1),
        // Up on the pack's jets to under half a body length, and down again.
        Antic("jetpack", title: "추진기를 뿜으며 떠 있는 중", seconds: 3.8...4.6, room: 0.8, headroom: 1.6, energy: 0.3...1),
        // Asleep on its feet, which leave the ground; awake with a start.
        Antic(
            "doze", title: "선 채로 졸다가 떠오르는 중", seconds: 5.6...6.8, weight: 1.4, room: 0.7, headroom: 1.35,
            energy: 0...0.45),
        // A staff drawn from behind the pack and driven in ahead of it.
        Antic("flag", title: "깃발을 꽂고 경례하는 중", seconds: 6.0...6.8, room: 1.3, headroom: 1.5),
        // To the viewer: three taps light the panel, then a slow wave.
        Antic(
            "wrist", title: "손목 패널을 켜고 손을 흔드는 중", seconds: 4.6...5.4, facesViewer: true, room: 0.8,
            headroom: 1.2),
        // A spanner let go of, watched as it drifts up turning, and caught.
        Antic("float", title: "공구를 놓아 띄웠다가 잡는 중", seconds: 4.8...5.2, room: 0.9, headroom: 1.3),
        Antic("moonwalk", title: "제자리에서 문워크를 하는 중", seconds: 3.8...4.6, weight: 0.8, room: 0.8, energy: 0.35...1),
        // Poked: three raps on the helmet, or nearly over and back.
        Antic("knock", title: "헬멧을 두드려 보는 중", seconds: 2.4...2.9, occasion: .poked, room: 0.7, headroom: 1.3),
        Antic(
            "stumble", title: "느리게 휘청이며 팔을 휘젓는 중", seconds: 2.9...3.3, occasion: .poked, room: 1.5,
            headroom: 1.25),
    ])
}
