import SwiftUI
import LoopCore
import LoopArt

/// 사용자 결정(2026-12-18): 놀이터가 아니라 스토어다. 캐릭터를 하나씩 값을 매겨 팔
/// 자리이고, 값은 아직 없다. 값이 없는 동안에는 ‘받기’로 바로 받는다.
struct StorePage: View {
    @Environment(Model.self) private var model
    @State private var actor = DesktopActor.tabby
    @State private var category: DesktopActor.Shelf?
    private var shelves: [DesktopActor.Shelf] {
        category.map { [$0] } ?? DesktopActor.Shelf.allCases
    }
    @State private var replay = 0
    @State private var live = true
    @State private var closeLive = false
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 7), count: 7)
    private var owned: Bool { model.game.owns(actor) }
    private var inUse: Bool { owned && model.actor == actor && model.prefs.showCompanion }

    var body: some View {
        @Bindable var settings = model
        let course = model.practiceCourse
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 9) {
                    HStack(alignment: .center, spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(actor.title).font(.title2.bold()).lineLimit(1).minimumScaleFactor(0.79)
                            Text(note).caption().lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        if actor.playsBall { UniformButton(actor: actor) }
                        Picker("미리보기 배경", selection: $settings.practiceCourse) {
                            ForEach(Course.allCases, id: \.self) { Text($0.rawValue) }
                        }
                        .labelsHidden().pickerStyle(.menu).fixedSize().help("미리보기 배경")
                        if !owned {
                            Button(StoreLabel.price(actor) ?? "받기") { model.acquire(actor) }
                                .buttonStyle(.borderedProminent)
                                .disabled(actor.price != nil)
                                .help(actor.price == nil ? "내 캐릭터에 추가" : "구입은 아직 준비 중입니다.")
                        } else if inUse {
                            Label("사용 중", systemImage: "checkmark").foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                        } else {
                            Button("데스크톱에서 사용") { model.use(actor) }.buttonStyle(.borderedProminent)
                        }
                    }
                    .id("showcase")
                    if let run = course.run() {
                        CoursePlayer(
                            course: course, run: run, actor: actor, owned: owned, live: $live,
                            close: live ? $closeLive : $settings.followRunner
                        )
                        .id("\(course.rawValue)-\(actor.rawValue)-\(replay)")
                    }
                    Picker("캐릭터 종류", selection: $category) {
                        Text("전체").tag(DesktopActor.Shelf?.none)
                        ForEach(DesktopActor.Shelf.allCases, id: \.self) { shelf in
                            Text(shelf.rawValue).tag(Optional(shelf))
                        }
                    }
                    .labelsHidden().pickerStyle(.segmented).padding(.top, 4)
                    ForEach(shelves, id: \.self) { shelf in
                        VStack(alignment: .leading, spacing: 5) {
                            if category == nil {
                                Text(shelf.rawValue).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                            }
                            LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                                ForEach(DesktopActor.allCases.filter { $0.shelf == shelf }) { choice in
                                    Button {
                                        actor = choice
                                        replay += 1
                                        proxy.scrollTo("showcase", anchor: .top)
                                    } label: {
                                        ActorTile(
                                            actor: choice, selected: actor == choice,
                                            status: model.game.owns(choice) ? "보유" : StoreLabel.price(choice) ?? "받기",
                                            inUse: model.actor == choice && model.game.owns(choice))
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(choice.title)
                                    .accessibilityAddTraits(actor == choice ? .isSelected : [])
                                    .help("미리보기 · \(choice.title)")
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 3)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 8)
                .frame(maxWidth: 900)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .onAppear {
            actor = model.actor
            category = actor.playsBall ? .sports : nil
            #if DEBUG
            if CommandLine.arguments.contains("--live-check") && model.followRunner { live = false }
            #endif
        }
    }

    private var note: String {
        if actor.playsBall {
            let kit = model.prefs.uniform(for: actor)
            if let team = kit.team(for: actor) {
                return "\(team.title) · \(kit.away ? "원정" : "홈") · #\(kit.number)"
            }
        }
        let shelf = actor.shelf.rawValue
        if owned { return "\(shelf) · 보유 중" }
        if let price = StoreLabel.price(actor) { return "\(shelf) · \(price)" }
        return actor.isStarter ? "\(shelf) · 무료로 시작할 수 있는 캐릭터" : "\(shelf) · 가격 미정"
    }
}

enum StoreLabel {
    /// Nil while the character has no price.
    static func price(_ actor: DesktopActor) -> String? {
        actor.price.map { "₩\($0.formatted(.number.grouping(.automatic)))" }
    }
}

/// One character in a grid: the store's shelves and the player's own row.
struct ActorTile: View {
    @Environment(Model.self) private var model
    let actor: DesktopActor
    let selected: Bool
    /// The store names what it sells; the player's own row names who it is.
    var title: String? = nil
    var status: String? = nil
    var inUse = false
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        VStack(spacing: 2) {
            ActorPicture(
                actor: actor, stage: model.stage, look: model.look,
                personal: actor == .original ? model.photos.desktop(model.stage) : nil, kit: model.prefs.uniform(for: actor)
            )
            .frame(height: 40)
            .shadow(color: .black.opacity(0.12), radius: 1.5, y: 1)
            Text(title ?? actor.title)
                .font(.system(size: 11, weight: selected ? .semibold : .regular))
                .lineLimit(1).minimumScaleFactor(0.8)
            if let status {
                Text(status).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .padding(.vertical, 5).padding(.horizontal, 3)
        .frame(maxWidth: .infinity)
        .background(selected ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.045), in: shape)
        .overlay(
            shape.strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.08), lineWidth: selected ? 2 : 1)
        )
        .overlay(alignment: .topTrailing) {
            if inUse {
                Image(systemName: "checkmark.circle.fill")
                    .symbolRenderingMode(.palette).foregroundStyle(.white, Color.accentColor)
                    .padding(5).accessibilityLabel("데스크톱에서 사용 중")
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
    /// A course on the real desktop is for a character the player has.
    let owned: Bool
    @Binding var live: Bool
    @Binding var close: Bool
    @State private var time = 0.0
    @State private var reset = 0
    @State private var playing = false
    @State private var request: PlayRequest?
    @State private var cue = 0
    private func ask(_ trick: PlayRequest) {
        request = trick
        cue += 1
        playing = true
    }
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
                        close: close, playing: playing, time: time, reset: reset,
                        kit: model.prefs.uniform(for: actor), trick: request, cue: cue, cheeky: model.prefs.cheeky
                    ) { t, finished in
                        time = t
                        if finished { playing = false }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(actor.title) · \(course.rawValue) \(live ? "자유롭게" : "코스 달리기")")
            HStack(spacing: 8) {
                Picker("미리보기 모드", selection: $live) {
                    Text("자유롭게").tag(true)
                    Text("코스 달리기").tag(false)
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
                    TrickMenu(actor: actor, preview: ask)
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
                    .disabled(!owned)
                    .help("선택한 코스를 데스크톱에서 한 번 달린 뒤 원래 자리로 돌아갑니다.")
                }
            }
            .controlSize(.small)
            if live {
                HStack(spacing: 7) {
                    if actor == .silk {
                        Button("줄 타기") { ask(.swing) }
                    } else if actor == .jet {
                        Button("추진 비행") { ask(.boost) }
                    }
                    Button(actor.throwTitle) { ask(.toss) }
                    if actor.playsBall, let bank = actor.bankTitle {
                        Button(bank) { ask(.bank) }
                    }
                    if actor.canRide(stage: model.stage) {
                        Button("폴 타기") { ask(.pole) }
                    }
                    Spacer(minLength: 0)
                    Text(actor == .soccer ? "폴 끌어 이동 · 우클릭으로 슛" : "폴 끌어 이동 · 우클릭으로 던지기")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.76)
                        .help("우클릭한 채로 끌면 궤적을 볼 수 있습니다. 장애물과 폴은 끌어서 옮기세요. 빈 곳을 누르면 부르고, 두 번 클릭하면 뜁니다.")
                }
                .controlSize(.small)
            }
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
    init?(
        _ frame: CompanionPanel.Frame, actor: DesktopActor, look: Look, pixels: Int = 320,
        kit: SportsKit? = nil, prepared: Kinetic.Prepared? = nil
    ) {
        guard let pose = frame.figure else { return nil }
        let bounds: CGRect
        var liveFigure: RenderedFigure?
        if let live = frame.live,
            let figure = prepared?.draw(live, pixels: pixels) ?? Kinetic.shared.draw(
                live, actor: actor, stage: pose.stage, look: look, pixels: pixels, kit: kit ?? SportsKit())
        {
            liveFigure = figure
            image = figure.image
            bounds = figure.rect
        } else if actor != .original, let sculpt = Studio.shared.draw(pose, actor: actor, jump: frame.jump, kit: kit) {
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
        shadow = FootShadow(frame, actor: actor, width: rect.width, figure: liveFigure)
    }
}
