import CoreGraphics

/// 감스트 on his scooter (Artwork/Cast/Gamst.swift, GamstActs.swift). Riding,
/// he pulls up to ask the way, thanks whoever told him and sits there
/// rattling with the motor. Off it, he gets down to stretch and ask the
/// way; bored, he lets the scooter fall and plays his "shotgun" in the red
/// Korea shirt on a gaming chair; he eats a canned peach half whole in the
/// blue Barcelona shirt; and now and then he goes over the handlebar (also
/// after a hard landing, PlaySimulation.landed). Each turn has its lines at
/// set moments (GamstCues), so the long ones last exactly as long as what
/// they are scripted to.
extension Repertoire {
    static let gamst = Repertoire([
        Antic("ask", title: "상동호수공원 가는 길을 묻는 중", seconds: 3.4...3.9,
              weight: 1.2, room: 0.8, headroom: 1.05, energy: 0...1),
        Antic("rattle", title: "스쿠터 위에서 덜덜 떨리는 중", seconds: 3.6...4.4,
              weight: 1.0, room: 0.8, headroom: 1.05, energy: 0...1),
        Antic("thanks", title: "“예, 감사드리고” 인사하는 중", seconds: 2.6...3,
              occasion: .poked, facesViewer: true, room: 0.8, headroom: 1.05, energy: 0...1),
        Antic("askYou", title: "길을 물어보는 중", seconds: 3.4...3.9,
              occasion: .poked, facesViewer: true, room: 0.8, headroom: 1.05, energy: 0...1),
        Antic("dismount", title: "스쿠터에서 내려 몸 푸는 중", seconds: GamstCues.dismount...GamstCues.dismount,
              weight: 1.0, room: 1.0, headroom: 1.3, energy: 0...1, reach: GamstCues.reach["dismount"]),
        Antic("shotgun", title: "심심해서 샷건 치는 중", seconds: GamstCues.shotgun...GamstCues.shotgun,
              weight: 1.0, room: 1.7, headroom: 1.3, energy: 0...1, reach: GamstCues.reach["shotgun"]),
        Antic("peach", title: "황도 한 조각을 통째로 먹는 중", seconds: GamstCues.peach...GamstCues.peach,
              weight: 0.9, room: 1.7, headroom: 1.3, energy: 0...1, reach: GamstCues.reach["peach"]),
        Antic("crash", title: "스쿠터에서 넘어지는 중", seconds: GamstCues.crash...GamstCues.crash,
              weight: 0.35, room: 2.0, headroom: 1.2, energy: 0...1, reach: GamstCues.reach["crash"]),
    ], eagerness: 0.65, lull: 7...14, answers: 0.85)
}

/// When things happen in his turns, in seconds from each turn's start:
/// shared by the drawing (GamstActs) and the app's voice (GamstVoice).
package enum GamstCues {
    /// How long each turn of his off the scooter lasts.
    package static let dismount: Double = 6.35
    package static let shotgun: Double = 15.64
    package static let peach: Double = 15.21
    package static let crash: Double = 8.93

    /// Getting off to stretch: he asks the way, turned to the viewer.
    package static let dismountLine: Double = 3.3
    /// shotgun.m4a starts here, seated with his hands on his head, and
    /// these are its twelve thumps, in seconds of the file (measured on
    /// the cut, Scripts/GamstModel/README.md): a fist comes down on each.
    package static let shotgunLine: Double = 3.3
    package static let shotgunThumps: [Double] = [
        2.584, 2.879, 3.166, 3.454, 3.744, 4.036, 4.324, 4.623, 4.916, 5.223, 5.536, 5.841,
    ]
    /// "뽀또 개 레전드" once the peach is chewed and swallowed.
    package static let peachLine: Double = 8.85
    /// "아유" as he lands on his face; "아유 씨발", when rude turns are
    /// allowed, as he stands rubbing his back.
    package static let crashGroan: Double = 1.0
    package static let crashSwear: Double = 3.75

    /// The turns that are scripted to these moments.
    package static let scripted: Set<String> = ["dismount", "shotgun", "peach", "crash"]

    /// How far each is drawn ahead of his feet and behind them, in body
    /// lengths, as measured on the drawing (GamstActsTests) and a little
    /// more: the chair and the peach ahead, and over the handlebar further
    /// still; the scooter's back wheel behind. Riding is drawn 0.34 ahead
    /// and 0.27 behind.
    package static let reach: [String: Antic.Reach] = [
        "dismount": Antic.Reach(ahead: 0.4, behind: 0.33),
        "shotgun": Antic.Reach(ahead: 0.9, behind: 0.33),
        "peach": Antic.Reach(ahead: 0.9, behind: 0.33),
        "crash": Antic.Reach(ahead: 1.13, behind: 0.33),
    ]

    /// Before a hard landing turns into a crash: at least this fast down,
    /// in body heights a second. That is a drop of about one and a half of
    /// him at the play's gravity (Ability.gravity, 13.4 body heights a
    /// second squared): √(2 × 13.4 × 1.5) ≈ 6.3. Falls are no faster than
    /// 8.6 (PlaySimulation), so a threshold near that would take a drop of
    /// nearly three of him, higher than most windows he rides off.
    package static let crashImpact: CGFloat = 6.3
    package static let crashChance: CGFloat = 0.5
    /// Seconds before another one.
    package static let crashRest: ClosedRange<Double> = 40...70
}
