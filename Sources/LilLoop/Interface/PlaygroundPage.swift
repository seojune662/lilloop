import SwiftUI
import LoopCore
import LoopArt

/// Switching focus changes only the next goal. Keep the current stride,
/// contacts and momentum, even when the playground window is closed.
struct ExplorationPicker: View {
    @Environment(Model.self) private var model

    var body: some View {
        Picker(
            "탐색 방식",
            selection: Binding(
                get: { model.space.followsCursor },
                set: { model.space(\.followsCursor, $0) })
        ) {
            Text("커서 따라가기").tag(true)
            Text("스스로 탐색").tag(false)
        }
        .labelsHidden().pickerStyle(.menu).controlSize(.small).fixedSize()
        .help("커서를 따라가다 주변에서 놀거나 화면 전체를 스스로 탐색합니다.")
    }
}

struct PlaygroundPage: View {
    @Environment(Model.self) private var model
    @State private var actor = DesktopActor.tabby
    @State private var replay = 0
    @State private var live = true
    @State private var closeLive = false
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 7), count: 7)
    private var applied: Bool { model.space.character == actor }

    var body: some View {
        @Bindable var settings = model
        let course = model.practiceCourse
        ScrollView {
            VStack(spacing: 7) {
                HStack {
                    Text(actor.title).font(.title2.bold()).lineLimit(1).minimumScaleFactor(0.79)
                    Spacer(minLength: 4)
                    Picker("코스", selection: $settings.practiceCourse) {
                        ForEach(Course.allCases, id: \.self) { Text($0.rawValue) }
                    }
                    .labelsHidden().pickerStyle(.segmented).fixedSize()
                    Spacer(minLength: 4)
                    Button {
                        model.update { game in
                            game.preferences.desktop.character = actor
                            game.preferences.showCompanion = true
                        }
                    } label: {
                        if applied && model.prefs.showCompanion {
                            Label("적용 중", systemImage: "checkmark")
                        } else {
                            Text("데스크톱에 적용")
                        }
                    }
                    .disabled(applied && model.prefs.showCompanion)
                    if applied && model.playStatus != nil && model.playsFreely {
                        Button {
                            model.pausePlay()
                        } label: {
                            Label("놀이 멈추기", systemImage: "pause.fill")
                        }
                    } else {
                        Button {
                            model.onFreePlay?(actor)
                        } label: {
                            Label("화면에서 놀기", systemImage: "play.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(
                            !model.playAvailable || (actor == .original && model.photos.desktop(model.stage) != nil)
                        )
                        .help("선택한 캐릭터로 벽면 시점과 드래그, 발판을 켜고 고정을 풉니다.")
                    }
                }
                if let run = course.run() {
                    CoursePlayer(
                        course: course, run: run, actor: actor, live: $live,
                        close: live ? $closeLive : $settings.followRunner
                    )
                    .id("\(course.rawValue)-\(actor.rawValue)-\(replay)")
                }
                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(DesktopActor.allCases) { choice in
                        Button {
                            actor = choice
                            replay += 1
                        } label: {
                            tile(choice)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(choice.title)
                        .accessibilityAddTraits(actor == choice ? .isSelected : [])
                        .help("미리보기 · \(choice.title)")
                    }
                }
                HStack(spacing: 6) {
                    if model.playsFreely, let summary = model.playStatus {
                        Image(systemName: "figure.run").foregroundStyle(Color.accentColor)
                        Text("\(model.space.character.title) · \(summary)").lineLimit(1).minimumScaleFactor(0.84)
                    } else if !model.playAvailable {
                        Text("집중 타이머나 동작 줄이기가 켜져 있어 자유 놀이를 쉬고 있어요.")
                    } else if actor == .original && model.photos.desktop(model.stage) != nil {
                        Text("내 사진은 그대로 유지돼요. 움직일 캐릭터를 골라 주세요.")
                    } else {
                        Text("화면에서 놀기를 누르면 창과 보이는 요소를 딛고 움직입니다.")
                            .lineLimit(1).minimumScaleFactor(0.84)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up.left.and.arrow.down.right").imageScale(.small)
                        .accessibilityHidden(true)
                    SizeSlider(width: 96).controlSize(.small)
                        .help("데스크톱 캐릭터의 크기입니다. 캐릭터를 우클릭하거나 트랙패드에서 두 손가락을 벌려도 바뀝니다.")
                    ExplorationPicker()
                    if model.playsFreely && !model.privacy.paused {
                        if model.hasBoxes, let details = model.onBoxDetails {
                            Button(model.boxDetails, action: details).buttonStyle(.link).fixedSize()
                        } else if let enable = model.onBoxes {
                            Button(model.boxAction, action: enable).buttonStyle(.link).fixedSize()
                                .disabled(model.windowStudyStatus != nil)
                                .help("화면 기록을 허용하면 보이는 창의 글줄과 버튼, 카드도 발판으로 씁니다.")
                        }
                    }
                }
                .font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                if !model.space.usesPlatforms || model.space.pin || model.prefs.reduceMotion {
                    Button("발판과 움직임 설정 열기…") { model.openSettings?(.desktop) }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 6)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .onAppear {
            if model.space.character != .original { actor = model.space.character }
            #if DEBUG
            if CommandLine.arguments.contains("--live-check") && model.followRunner { live = false }
            #endif
        }
    }

    private func tile(_ choice: DesktopActor) -> some View {
        let selected = actor == choice
        let current = model.space.character == choice
        let image =
            choice == .original
            ? (model.photos.desktop(model.stage) ?? Images.get(.portrait(model.stage.id), look: model.look))
            : Studio.shared.draw(PortraitPose(), actor: choice, pixels: 192)?.image
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return VStack(spacing: 3) {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable().interpolation(.high).scaledToFit()
                    .frame(height: 40)
                    .shadow(color: .black.opacity(0.12), radius: 1.5, y: 1)
            }
            Text(choice.title)
                .font(.system(size: 11, weight: selected ? .semibold : .regular))
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .background(selected ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.045), in: shape)
        .overlay(
            shape.strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.08), lineWidth: selected ? 2 : 1)
        )
        .overlay(alignment: .topTrailing) {
            if current {
                Image(systemName: "checkmark.circle.fill")
                    .symbolRenderingMode(.palette).foregroundStyle(.white, Color.accentColor)
                    .padding(5).accessibilityLabel("데스크톱에 적용 중")
            }
        }
        .contentShape(shape)
    }
}

private struct CoursePlayer: View {
    @Environment(Model.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduced
    let course: Course
    let run: Course.Run
    let actor: DesktopActor
    @Binding var live: Bool
    @Binding var close: Bool
    @State private var time = 0.0
    @State private var reset = 0
    @State private var playing = false
    private var length: Double { run.end + 1 }
    private var magnifier: some View {
        Button {
            close.toggle()
        } label: {
            Image(systemName: close ? "minus.magnifyingglass" : "plus.magnifyingglass").frame(width: 15)
        }
        .accessibilityLabel(close ? "코스 전체 보기" : "캐릭터 확대 보기")
        .help(close ? "코스 전체 보기" : "캐릭터를 따라 1.7배로 확대합니다.")
    }
    var body: some View {
        VStack(spacing: 6) {
            Color.clear
                .aspectRatio(Course.viewport.width / Course.viewport.height, contentMode: .fit)
                .overlay {
                    PracticeView(
                        course: course, run: run, actor: actor, stage: model.stage, look: model.look, live: live,
                        close: close, playing: playing, time: time, reset: reset
                    ) { t, finished in
                        time = t
                        if finished { playing = false }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(actor.title) · \(course.rawValue) \(live ? "자유 놀이":"코스 연습")")
            HStack(spacing: 8) {
                Picker("미리보기 모드", selection: $live) {
                    Text("자유 놀이").tag(true)
                    Text("코스 연습").tag(false)
                }
                .labelsHidden().pickerStyle(.segmented).fixedSize()
                .onChange(of: live) { _, _ in
                    time = 0; playing = !reduced && !model.prefs.reduceMotion
                }
                Button {
                    if time >= length { time = 0 }
                    playing.toggle()
                } label: {
                    Image(
                        systemName: playing
                            ? "pause.fill" : (!live && time >= length ? "arrow.counterclockwise" : "play.fill")
                    ).frame(width: 15)
                }
                .help(playing ? "일시 정지" : "재생")
                .accessibilityLabel(playing ? "일시 정지" : "재생")
                if live {
                    magnifier
                    Text("장애물 끌기 · 빈 곳 클릭으로 부르기 · 두 번 클릭해 점프")
                        .font(.callout).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                        .help("빈 곳을 누른 채 움직이면 파란 점을 따라옵니다. 놓으면 잠시 후 스스로 놉니다.")
                    Spacer(minLength: 2)
                    Button {
                        reset += 1
                    } label: {
                        Label("원래 배치", systemImage: "arrow.counterclockwise")
                    }
                } else {
                    Slider(
                        value: Binding(
                            get: { time },
                            set: {
                                playing = false; time = $0
                            }), in: 0...length
                    )
                    .accessibilityLabel("동작 미리보기")
                    magnifier
                    Button("뛰어넘기") {
                        time = run.jump.start; playing = true
                    }
                    Button("벽 오르기") {
                        time = run.climb.start; playing = true
                    }
                    Button {
                        playing = false; model.onCourse?(course, actor)
                    } label: {
                        Label("코스 실행", systemImage: "desktopcomputer")
                    }
                    .help("선택한 코스를 데스크톱에서 한 번 달린 뒤 원래 자리로 돌아갑니다.")
                }
            }
            .controlSize(.small)
        }
        .onAppear {
            playing = !(model.prefs.reduceMotion || reduced)
        }
        .onChange(of: model.prefs.reduceMotion || reduced) { _, quiet in if quiet { playing = false } }
    }
}

/// Local scene coordinates with the Y axis pointing up, as on the desktop.
struct CourseSprite {
    let image: CGImage
    let rect: CGRect
    let shadow: FootShadow?
    init?(_ frame: CompanionPanel.Frame, actor: DesktopActor, look: Look, pixels: Int = 320) {
        guard let pose = frame.figure else { return nil }
        let bounds: CGRect
        if let live = frame.live,
            let figure = Kinetic.shared.draw(live, actor: actor, stage: pose.stage, look: look, pixels: pixels)
        {
            image = figure.image
            bounds = figure.rect
        } else if actor != .original, let sculpt = Studio.shared.draw(pose, actor: actor, jump: frame.jump) {
            image = sculpt.image
            bounds = sculpt.rect
        } else if let picture = Art.photo(pose, look: look) {
            image = picture.image
            bounds = picture.rect
        } else {
            return nil
        }
        let h = frame.height
        let p = frame.visualFoot
        rect = CGRect(
            x: p.x + h * bounds.minX, y: p.y + h * bounds.minY, width: bounds.width * h, height: bounds.height * h)
        shadow = FootShadow(frame, actor: actor, width: rect.width)
    }
}
