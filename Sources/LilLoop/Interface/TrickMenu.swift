import SwiftUI
import LoopCore

/// Shared by the preview, menu bar and the desktop context menu.
struct TrickChoice: Identifiable {
    let title: String
    let action: PlayRequest
    var id: String { title }
    static func choices(for actor: DesktopActor, stage: Stage, cheeky: Bool) -> [Self] {
        var choices: [Self] = []
        if actor == .silk { choices.append(Self(title: "줄 타고 건너기", action: .swing)) }
        if actor == .jet { choices.append(Self(title: "추진 비행", action: .boost)) }
        // A rider keeps his hands on the grips (DesktopActor.onWheels).
        if !actor.onWheels { choices.append(Self(title: actor.throwTitle, action: .toss)) }
        if let title = actor.bankTitle { choices.append(Self(title: title, action: .bank)) }
        if actor.canRide(stage: stage) { choices.append(Self(title: "폴 오르내리기", action: .pole)) }
        for turn in Repertoire.of(actor, stage: stage).antics {
            if turn.cheeky && (!cheeky || (actor == .original && !stage.isAdult)) { continue }
            let title = TrickLabels.title(actor, name: turn.name) ?? turn.title
            choices.append(Self(title: title, action: .turn(turn.name)))
        }
        return choices
    }
}

extension Model {
    var tricks: [TrickChoice] { TrickChoice.choices(for: actor, stage: stage, cheeky: prefs.cheeky) }
    /// Why the tricks wait just now. Nil when they can be played: they need
    /// the footholds free play runs between, not only the 돌아다니기 switch.
    var trickNote: String? {
        if explores { return nil }
        if !roams { return roamingNote ?? "돌아다니기를 켜면 함께 놀 수 있습니다." }
        return "창 위를 돌아다니는 동안에만 할 수 있습니다."
    }
}

struct TrickMenu: View {
    @Environment(Model.self) private var model
    let actor: DesktopActor
    var preview: ((PlayRequest) -> Void)? = nil
    var body: some View {
        Menu {
            if preview == nil, let note = model.trickNote {
                Text(note)
                if !model.roams && model.roamingNote == nil {
                    Button("돌아다니기 켜기") { model.setRoaming(true) }
                }
                Divider()
            }
            ForEach(TrickChoice.choices(for: actor, stage: model.stage, cheeky: model.prefs.cheeky)) { choice in
                Button(choice.title) {
                    if let preview { preview(choice.action) } else { model.onTrick?(choice.action) }
                }
                .disabled(preview == nil && !model.explores)
            }
        } label: {
            Label("개인기", systemImage: "figure.play")
        }
        .fixedSize()
        .help(preview != nil ? "미리보기에서 할 놀이 선택" : actor.onWheels ? "" : "캐릭터가 땅에 있을 때 ⌥ 키를 누르고 끌어 목표 지점을 정할 수 있습니다.")
    }
}
